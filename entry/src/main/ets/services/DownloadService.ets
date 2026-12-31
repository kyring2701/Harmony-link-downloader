import { common, wantAgent } from '@kit.AbilityKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { VideoInfo, PortEvent, PortData, SubFile } from '../models/AppModels';
import {
  DownloadTask,
  DownloadTaskState,
  DownloadTaskSource,
  isTerminalState, shouldAcceptDownloadProgress
} from '../models/DownloadTask';
import { DownloadStore } from '../stores/DownloadStore';
import { PythonBridge } from './PythonBridge';
import { ExportService } from './ExportService';
import { MediaService } from './MediaService';
import { Capabilities } from './Capabilities';
import { normalizePythonPollReply, normalizePythonEvent, normalizePythonDownload } from './RuntimeCompat';
import { TaskBoundary, normalizePythonTaskView } from './TaskCompat';
import { ClipService } from './ClipService';
import {
  RecoveryAction, RecoveryTaskLike, StartOutcome, recoveryPlan, classifyStartAck, planResumeFailure, resolveResumeMode
} from './ResumePolicy';
import { canRemoveTaskRecord } from './TaskLifecycle';
import { planDownloadArtifacts, artifactPreservesNames } from './ArtifactPolicy';

export interface DownloadResult {
  taskId: string;
  title: string;
  files: string[];
  subs: SubFile[];
  note: string;
  merged: boolean;
  status: string;
  error: string;
}

/** 下载任务调度、Python 事件处理、通知与后台连续任务。 */
export class DownloadService {
  bridge: PythonBridge;
  store: DownloadStore;
  /** 原版片段接口服务：prepare/read/error/close 生命周期与事件转发。 */
  clip: ClipService;
  filesDir: string = '';
  wantSubs: boolean = true;
  saveDir: string = '';
  private mediaBusy: boolean = false;
  private mediaCancel: boolean = false;
  /** 仅 Wi-Fi / 省流量策略阻断新任务启动；连接恢复 Wi-Fi 后恢复调度。 */
  private networkBlocked: boolean = false;
  private networkNotice: string = '';

  setNetworkBlocked(blocked: boolean, notice: string = ''): void {
    const changed = this.networkBlocked !== blocked;
    this.networkBlocked = blocked;
    this.networkNotice = notice;
    if (blocked) {
      if (changed && this.busy) {
        if (this.activeTaskId.length > 0) {
          this.store.update(this.activeTaskId, { autoPaused: true, pauseReason: 'network' });
        }
        this.pauseActive('network');
        this.onStatus(notice.length > 0 ? notice : '当前网络策略已暂停下载，等待 Wi-Fi / 有线');
      }
      return;
    }
    if (changed) {
      const autoIds: string[] = [];
      if (!this.queuePausedAll) {
        const list = this.store.list();
        for (let i = 0; i < list.length; i++) {
          const t = list[i];
          if (t.autoPaused === true && t.state === DownloadTaskState.Paused) {
            autoIds.push(t.id);
          }
        }
      }
      if (autoIds.length > 0) {
        for (let i = 0; i < autoIds.length; i++) {
          this.resumeTask(autoIds[i]);
          this.store.update(autoIds[i], { autoPaused: false, pauseReason: '' });
        }
        this.onStatus('网络已恢复，已继续 ' + autoIds.length.toString() + ' 个因网络策略暂停的任务');
      } else {
        this.onStatus(this.networkNotice.length > 0 ? '已连接 Wi-Fi，继续下载队列' : '网络已恢复，继续下载队列');
        this.pump();
      }
    }
  }

  isNetworkBlocked(): boolean {
    return this.networkBlocked;
  }

  onTasksChanged: () => void = () => {};
  onActiveChanged: () => void = () => {};
  onStatus: (text: string) => void = () => {};
  onParsed: (ev: PortEvent) => void = () => {};
  onParseError: (ev: PortEvent) => void = () => {};
  onClipEvent: (ev: PortEvent) => void = () => {};
  onResult: (res: DownloadResult) => void = () => {};
  onHistoryChanged: () => void = () => {};
  persistTasks: () => void = () => {};
  /** 外部内核（Go 网盘引擎）是否仍有活动任务，用于共用后台连续任务。 */
  externalActive: () => boolean = () => false;

  activeTaskId: string = '';
  activeTitle: string = '';
  activeKey: string = '';
  activeIndex: number = 0;
  busy: boolean = false;
  progress: number = 0;
  progressText: string = '';
  backgroundError: string = '';
  notificationError: string = '';
  exportError: string = '';

  private queue: string[] = [];
  private restartedTaskIds: string[] = [];
  private queuePausedAll: boolean = false;
  private ctx: common.UIAbilityContext | null = null;
  private bgRunning: boolean = false;
  private bgStarting: boolean = false;
  private notifyTimes: Map<string, number> = new Map<string, number>();
  private lastPersistAt: number = 0;
  private lastUiAt: number = 0;
  private notificationRequested: boolean = false;

  constructor(bridge: PythonBridge, store: DownloadStore) {
    this.bridge = bridge;
    this.store = store;
    this.clip = new ClipService(bridge);
  }

  attachContext(ctx: common.UIAbilityContext): void {
    this.ctx = ctx;
  }

  /** 统一任务边界视图（元数据/可执行动作），供跨引擎任务协调读取；不重复调度。 */
  taskBoundaries(): TaskBoundary[] {
    const out: TaskBoundary[] = [];
    const list = this.store.list();
    for (let i = 0; i < list.length; i++) {
      const norm = normalizePythonTaskView(list[i]);
      if (norm.boundary !== null) {
        out.push(norm.boundary);
      }
    }
    return out;
  }

  /** 初始化/重启后：保留暂停与排队任务，旧进程的解析 key 已失效。 */
  restore(): void {
    this.queue = [];
    this.restartedTaskIds = [];
    this.queuePausedAll = false;
    const list = this.store.list();
    for (let i = 0; i < list.length; i++) {
      const t = list[i];
      if (t.state === DownloadTaskState.Queued) {
        const hasToken = typeof t.resumeToken === 'string' && t.resumeToken.length > 0;
        if (t.sourceUrl.length > 0 || hasToken) {
          if (!hasToken) {
            this.restartedTaskIds.push(t.id);
          }
          this.queue.push(t.id);
          this.store.update(t.id, {
            parseKey: '',
            status: hasToken ? '排队中（待核对恢复凭据）' : '排队中（等待恢复）',
            error: '',
            paused: false,
            resumable: true
          });
        } else {
          this.store.update(t.id, {
            state: DownloadTaskState.Failed,
            status: '缺少原链接，请重新解析',
            error: '缺少原链接',
            resumable: false,
            speedBps: 0,
            completedAt: Date.now()
          });
        }
      } else if (t.state === DownloadTaskState.Paused) {
        const hasToken = typeof t.resumeToken === 'string' && t.resumeToken.length > 0;
        if (t.sourceUrl.length > 0 || hasToken) {
          if (!hasToken) {
            this.restartedTaskIds.push(t.id);
          }
          this.store.update(t.id, { parseKey: '', resumable: true, paused: true });
        } else {
          this.store.update(t.id, { resumable: false });
        }
      } else if (t.state === DownloadTaskState.Exporting) {
        this.store.update(t.id, {
          state: DownloadTaskState.Completed,
          status: '下载已完成（上次导出中断，可在任务页重新另存）',
          error: '上次导出被中断，原下载文件仍保留',
          speedBps: 0,
          paused: false,
          resumable: false,
          completedAt: t.completedAt > 0 ? t.completedAt : Date.now()
        });
      }
    }
    // store 按新到旧排列，队列应从旧到新执行
    const recent = this.store.list();
    const ordered: string[] = [];
    for (let i = 0; i < recent.length; i++) {
      if (this.queue.indexOf(recent[i].id) >= 0) {
        ordered.push(recent[i].id);
      }
    }
    this.queue = [];
    for (let i = ordered.length - 1; i >= 0; i--) {
      this.queue.push(ordered[i]);
    }
    this.onTasksChanged();
    this.persistTasks();
    this.pump();
  }

  /** 轮询桥接事件：解析事件交回 UI，下载事件由服务消费。 */
  pollEvents(): void {
    try {
      const reply = normalizePythonPollReply(this.bridge.poll() as Object);
      if (!reply.ok) {
        this.onStatus('轮询失败: ' + (reply.error ?? '未知错误'));
        return;
      }
      const events = reply.events ?? [];
      for (let i = 0; i < events.length; i++) {
        this.handleEvent(events[i]);
      }
    } catch (e) {
      const err = e as BusinessError;
      this.onStatus('桥接错误: ' + (err.message ?? String(e)));
    }
  }

  private handleEvent(raw: PortEvent): void {
    const norm = normalizePythonEvent(raw as Object);
    if (!norm.valid || norm.event === null) {
      this.onStatus('事件协议错误: ' + norm.error);
      return;
    }
    const ev = norm.event;
    if (ev.event === 'parsed') {
      this.onParsed(ev);
    } else if (ev.event === 'clip_ready') {
      this.clip.onEvent(ev);
      this.onClipEvent(ev);
    } else if (ev.event === 'progress') {
      this.handleProgress(ev);
    } else if (ev.event === 'paused') {
      this.handlePaused(ev.data ?? {}, ev.task_id ?? '');
    } else if (ev.event === 'download_done') {
      this.handleDownload(ev.data ?? {}, ev.task_id ?? '');
    } else if (ev.event === 'error') {
      this.handleError(ev);
    }
  }

  private setActive(task: DownloadTask, state: DownloadTaskState, status: string): void {
    this.activeTaskId = task.id;
    this.activeKey = task.parseKey;
    this.activeIndex = task.optionIndex;
    this.activeTitle = task.title;
    this.busy = true;
    this.progress = task.progress;
    this.progressText = '';
    this.store.update(task.id, { state: state, status: status, error: '', paused: false, speedBps: 0 });
    this.onActiveChanged();
    this.onTasksChanged();
  }

  private clearActive(): void {
    this.activeTaskId = '';
    this.activeKey = '';
    this.activeIndex = 0;
    this.activeTitle = '';
    this.busy = false;
    this.progress = 0;
    this.progressText = '';
    this.onActiveChanged();
  }

  /** 只释放与任务 id 对应的活动槽，避免迟到事件清掉另一个正在运行的任务。 */
  private clearActiveFor(id: string): boolean {
    if (id.length === 0 || id !== this.activeTaskId) {
      return false;
    }
    this.clearActive();
    return true;
  }

  private failTask(id: string, status: string, error: string, resumable: boolean): void {
    if (id.length === 0) {
      return;
    }
    this.store.update(id, {
      state: DownloadTaskState.Failed,
      status: status,
      error: error,
      speedBps: 0,
      paused: false,
      resumable: resumable,
      completedAt: Date.now()
    });
    try {
      this.bridge.unpinKey(id);
    } catch (e) {
    }
    // 任何失败路径都必须释放该任务独占的活动槽；否则失败记录会被锁死，既不能重试也不能移除。
    this.clearActiveFor(id);
  }

  private handleProgress(ev: PortEvent): void {
    const taskId = (ev.task_id && ev.task_id.length > 0) ? ev.task_id : this.activeTaskId;
    if (taskId.length === 0) {
      return;
    }
    const task = this.store.get(taskId);
    if (!task) {
      return;
    }
    // 终态/已暂停任务不接受迟到的进度事件，防止已完成/已取消任务被覆盖回下载中。
    if (!shouldAcceptDownloadProgress(task.state)) {
      return;
    }
    const done = ev.done ?? 0;
    const total = ev.total ?? 0;
    const speed = ev.speed ?? 0;
    const stage = ev.stage ?? '';
    const pct = total > 0 ? Math.min(99.9, Math.max(0, done * 100 / total)) : (ev.total !== undefined ? 0 : task.progress);
    const text = this.progressLine(stage, done, total, speed);
    this.store.update(taskId, {
      state: DownloadTaskState.Downloading,
      status: stage.length > 0 ? stage + ' ' + text : '下载中 ' + text,
      downloadedBytes: done,
      totalBytes: total,
      progress: total > 0 ? Math.round(pct * 10) / 10 : task.progress,
      speedBps: speed,
      error: '',
      paused: false,
      resumable: true
    });
    const now = Date.now();
    if (taskId === this.activeTaskId) {
      this.progress = total > 0 ? Math.min(99.9, done * 100 / total) : task.progress;
      this.progressText = text;
      if (now - this.lastUiAt > 300) {
        this.lastUiAt = now;
        this.onStatus(stage.length > 0 ? stage : '下载中…');
        this.onActiveChanged();
        this.onTasksChanged();
      }
    }
    const last = this.notifyTimes.get(taskId) ?? 0;
    const pctInt = Math.floor((total > 0 ? done * 100 / total : 0) / 5);
    const lastPct = Math.floor((this.lastPct(taskId)) / 5);
    if (now - last > 2000 || pctInt !== lastPct) {
      this.notifyTimes.set(taskId, now);
      this.notifyPct.set(taskId, total > 0 ? done * 100 / total : 0);
      this.notifyTask(task, '正在下载：' + task.title, text);
    }
    if (now - this.lastPersistAt > 1000) {
      this.lastPersistAt = now;
      this.persistTasks();
    }
  }

  private notifyPct: Map<string, number> = new Map<string, number>();

  private lastPct(taskId: string): number {
    return this.notifyPct.get(taskId) ?? -100;
  }

  private progressLine(stage: string, done: number, total: number, speed: number): string {
    const bytes = this.formatBytes(done) + (total > 0 ? ' / ' + this.formatBytes(total) : '');
    const sp = speed > 0 ? ' · ' + this.formatBytes(speed) + '/s' : '';
    return bytes + sp;
  }

  private formatBytes(n: number): string {
    if (n >= 1073741824) {
      return (n / 1073741824).toFixed(2) + ' GB';
    }
    if (n >= 1048576) {
      return (n / 1048576).toFixed(1) + ' MB';
    }
    if (n >= 1024) {
      return (n / 1024).toFixed(0) + ' KB';
    }
    return n.toFixed(0) + ' B';
  }

  private handlePaused(data: PortData, taskId: string): void {
    const id = taskId.length > 0 ? taskId : this.activeTaskId;
    const task = id.length > 0 ? this.store.get(id) : null;
    if (taskId.length > 0 && task === null) {
      return;
    }
    if (task && isTerminalState(task.state)) {
      return;
    }
    if (id.length > 0) {
      const dir = data.task_dir ?? '';
      this.store.update(id, {
        state: DownloadTaskState.Paused,
        status: (task && task.pauseReason === 'network') ? '网络策略已暂停，等待 Wi-Fi / 有线' : '已暂停',
        error: '',
        speedBps: 0,
        paused: true,
        autoPaused: task !== null && task.autoPaused === true,
        pauseReason: task !== null && (task.pauseReason ?? '').length > 0 ? task.pauseReason : 'user',
        resumable: task !== null && (task.sourceUrl.length > 0 || task.resumeToken.length > 0),
        parseKey: data.key ?? (task ? task.parseKey : ''),
        optionIndex: typeof data.index === 'number' ? data.index : (task ? task.optionIndex : 0),
        choice: (typeof data.choice === 'string' && data.choice.length > 0) ? data.choice : (task ? task.choice : ''),
        tempFiles: dir.length > 0 ? [dir] : (task ? task.tempFiles : []),
        resumeMode: (data.resumeMode === 'cancelled') ? 'cancelled' :
          (task && task.resumeMode !== undefined ? task.resumeMode : 'unknown')
      });
      if (task) {
        this.notifyTask(task, '已暂停：' + task.title, '点击应用继续下载');
      }
    }
    if (id === this.activeTaskId) {
      this.clearActive();
      this.onStatus('已暂停，可在「任务」页继续');
    }
    this.persistTasks();
    this.onTasksChanged();
    this.pump();
    this.syncContinuous();
  }

  /** 从原版选项 choice JSON 中取转换目标（[kind, format, streams, convert, limit]）。 */
  private convertOf(choice: string): string {
    if (choice.length === 0) {
      return '';
    }
    try {
      const parsed = JSON.parse(choice) as Object[];
      if (parsed.length >= 4 && typeof parsed[3] === 'string') {
        return parsed[3] as string;
      }
    } catch (e) {
    }
    return '';
  }

  private async handleDownload(raw: PortData, taskId: string): Promise<void> {
    const id = taskId.length > 0 ? taskId : this.activeTaskId;
    const task = id.length > 0 ? this.store.get(id) : null;
    const wasActive = id.length > 0 && id === this.activeTaskId;
    if (taskId.length > 0 && task === null) {
      return;
    }
    if (task && isTerminalState(task.state)) {
      if (this.clearActiveFor(id)) {
        this.pump();
        this.syncContinuous();
      }
      return;
    }
    const normalized = normalizePythonDownload(raw as Object);
    const data: PortData = (normalized.valid && normalized.data !== null) ? normalized.data :
      { error: '协议不兼容: ' + normalized.error };
    if (data.error) {
      const message = data.error;
      const cancelled = data.cancelled === true;
      const resumable = task !== null && (task.sourceUrl.length > 0 || task.resumeToken.length > 0);
      if (id.length > 0) {
        this.store.update(id, {
          state: cancelled ? DownloadTaskState.Cancelled : DownloadTaskState.Failed,
          status: cancelled ? '已取消' : '下载失败: ' + message,
          error: cancelled ? '' : message,
          speedBps: 0,
          paused: false,
          resumable: resumable,
          resumeMode: cancelled ? 'cancelled' : 'failed',
          completedAt: Date.now()
        });
        try {
          this.bridge.unpinKey(id);
        } catch (e) {
        }
        if (task) {
          this.notifyTask(task, (cancelled ? '已取消：' : '下载失败：') + task.title, message);
        }
      }
      if (wasActive) {
        this.clearActiveFor(id);
        this.onStatus(cancelled ? '已取消下载' : '下载失败: ' + message);
      }
      this.persistTasks();
      this.onTasksChanged();
      this.pump();
      this.syncContinuous();
      return;
    }
    const key = data.key ?? (task ? task.parseKey : '');
    const optIndex = typeof data.index === 'number' ? data.index : (task ? task.optionIndex : 0);
    const choice = (typeof data.choice === 'string' && data.choice.length > 0) ? data.choice : (task ? task.choice : '');
    const title = data.title ?? (task ? task.title : (this.activeTitle.length > 0 ? this.activeTitle : '未命名'));
    const parsedSubs: SubFile[] = data.subFiles ?? [];
    const artifactPlan = planDownloadArtifacts({
      files: data.files ?? [],
      choice: (typeof data.choice === 'string' && data.choice.length > 0) ? data.choice : (task ? task.choice : ''),
      gallery: data.artifactGallery === true
    }, parsedSubs);
    let files = artifactPlan.files;
    const note = data.note ?? '';
    let taskStatus = '已完成';
    let taskState = DownloadTaskState.Completed;
    let taskError = '';
    let merged = false;
    let mergeError = '';
    const convert = this.convertOf(choice);
    if (files.length === 1 && (convert === 'm4a' || convert === 'mp3' || convert === 'flac') && Capabilities.mediaAudioAllowed()) {
      const source = files[0];
      const dir = data.task_dir ?? (task ? task.outDir : '');
      if (id.length > 0) {
        this.store.update(id, { state: DownloadTaskState.Merging, status: '正在处理音频…', speedBps: 0 });
        this.onTasksChanged();
      }
      const info = MediaService.probe(source);
      let codec = MediaService.audioCodecFor(convert, info);
      if (convert === 'm4a' && codec.length === 0) {
        taskStatus = '已下载（无法无损提取）';
        taskState = DownloadTaskState.Failed;
        taskError = '原音轨不是 AAC，无法无损提取为 M4A；原始文件已保留';
        mergeError = taskError;
      } else if (codec === 'libmp3lame' && MediaService.version().length === 0) {
        taskStatus = '已下载（转换失败）';
        taskState = DownloadTaskState.Failed;
        taskError = '缺少音频编码器，原始文件已保留';
        mergeError = taskError;
      } else {
        const slashPos = source.lastIndexOf('/');
        let base = slashPos >= 0 ? source.substring(slashPos + 1) : source;
        const dot = base.lastIndexOf('.');
        if (dot > 0) {
          base = base.substring(0, dot);
        }
        let output = dir + '/' + base + '.' + convert;
        let ordinal = 1;
        while (fs.accessSync(output)) {
          output = dir + '/' + base + ' (' + ordinal.toString() + ').' + convert;
          ordinal++;
        }
        this.mediaBusy = true;
        this.mediaCancel = false;
        const timer = setInterval(() => {
          const p = MediaService.progress();
          if (p.totalMs > 0 && id.length > 0) {
            const pct = Math.max(0, Math.min(100, Math.round(p.doneMs * 100 / p.totalMs)));
            this.store.update(id, { progress: pct, status: '正在处理音频 ' + pct.toString() + '%' });
            this.onTasksChanged();
          }
        }, 400);
        const result = await MediaService.process({
          inputs: [source],
          output: output,
          audioOnly: true,
          audioCodec: codec,
          audioBitrate: convert === 'mp3' ? 192000 : 0,
          start: 0,
          duration: 0,
          title: title
        });
        clearInterval(timer);
        this.mediaBusy = false;
        if (result.ok) {
          files = [output];
          taskStatus = convert === 'm4a' ? '已提取音频' : '已转换音频';
          merged = true;
          try {
            fs.unlinkSync(source);
          } catch (e) {
          }
        } else if (this.mediaCancel) {
          taskStatus = '已取消处理';
          taskState = DownloadTaskState.Cancelled;
          taskError = '';
          files = [source];
          mergeError = '已取消';
        } else {
          taskStatus = '已下载（音频处理失败）';
          taskState = DownloadTaskState.Failed;
          taskError = '音频处理失败: ' + (result.error.length > 0 ? result.error : '未知错误') + '；原始文件已保留';
          mergeError = taskError;
          files = [source];
        }
        this.mediaCancel = false;
      }
    } else if (artifactPlan.mergeInputs.length === 2) {
      const dir = data.task_dir ?? (task ? task.outDir : '');
      if (id.length > 0) {
        this.store.update(id, { state: DownloadTaskState.Merging, status: '正在无损合并音视频…', speedBps: 0 });
        this.onTasksChanged();
      }
      try {
        let safe = (title.length > 0 ? title : 'merged').replace(/[\\/:*?"<>|]/g, '_').trim();
        if (safe.length > 60) {
          safe = safe.substring(0, 60);
        }
        if (safe.length === 0) {
          safe = 'merged';
        }
        let mergedPath = dir + '/' + safe + '.mp4';
        let ordinal = 1;
        while (fs.accessSync(mergedPath)) {
          mergedPath = dir + '/' + safe + ' (' + ordinal.toString() + ').mp4';
          ordinal++;
        }
        const result = this.bridge.remux(artifactPlan.mergeInputs[0], artifactPlan.mergeInputs[1], mergedPath);
        if (result === 'OK') {
          files = [mergedPath];
          taskStatus = '已合并音视频';
          merged = true;
        } else {
          taskStatus = '已下载（合流失败）';
          taskState = DownloadTaskState.Failed;
          taskError = '合流失败: ' + result;
          mergeError = taskError;
        }
      } catch (e) {
        const err = e as BusinessError;
        const msg = '合流异常: ' + (err.message ?? String(e));
        taskStatus = '已下载（合流异常）';
        taskState = DownloadTaskState.Failed;
        taskError = msg;
        mergeError = msg;
      }
    }
    const savePath = files.length > 0 ? files[0] : '';
    const slash = savePath.lastIndexOf('/');
    const filename = slash >= 0 ? savePath.substring(slash + 1) : savePath;
    let exportPath = '';
    let exportNote = '';
    if (taskState !== DownloadTaskState.Failed && taskState !== DownloadTaskState.Cancelled && this.saveDir.length > 0 && files.length > 0) {
      if (id.length > 0) {
        this.store.update(id, {
          state: DownloadTaskState.Exporting,
          status: '正在保存到所选目录…',
          path: files.join('\n'),
          savePath: savePath,
          filename: filename,
          completedAt: Date.now()
        });
        this.onTasksChanged();
      }
      const exported = await ExportService.exportFiles(files, parsedSubs, title, this.saveDir,
        artifactPreservesNames(artifactPlan));
      if (exported.error.length > 0) {
        exportNote = '；自定义目录保存失败: ' + exported.error;
        taskStatus = taskStatus + '（导出失败）';
        this.exportError = '导出失败，原下载文件仍保留：' + exported.error;
      } else {
        exportPath = exported.paths;
        taskStatus = taskStatus + '，已保存到所选目录';
        this.exportError = '';
      }
    }
    if (id.length > 0) {
      this.store.update(id, {
        state: taskState,
        status: taskStatus,
        error: taskError.length > 0 ? taskError : exportNote,
        path: files.join('\n'),
        exportPath: exportPath,
        subs: parsedSubs.slice(),
        progress: 100,
        speedBps: 0,
        savePath: savePath,
        filename: filename,
        completedAt: Date.now(),
        paused: false,
        resumable: false,
        artifactGallery: data.artifactGallery === true || artifactPlan.role === 'gallery',
        galleryNumbers: data.galleryNumbers ?? [],
        galleryCount: data.galleryCount ?? 0,
        imageCount: data.imageCount ?? files.length,
        artifactExt: data.artifactExt ?? '',
        parseKey: key,
        optionIndex: optIndex,
        optionTag: data.tag ?? (task ? task.optionTag : ''),
        choice: choice,
        outDir: data.task_dir ?? (task ? task.outDir : ''),
        tempFiles: [],
        resumeMode: resolveResumeMode(
          taskState === DownloadTaskState.Cancelled ? 'cancelled' :
            (taskState === DownloadTaskState.Failed && (data.resumeMode ?? '').length === 0 ? 'failed' :
              (data.resumeMode ?? '')),
          task !== null && task.resumeMode !== undefined ? task.resumeMode : '')
      });
      try {
        this.bridge.unpinKey(id);
      } catch (e) {
      }
      if (task) {
        const doneText = taskState === DownloadTaskState.Failed ? '合并失败：' + title :
          (taskState === DownloadTaskState.Cancelled ? '已取消处理：' + title : '下载完成：' + title);
        this.notifyTask(task, doneText,
          taskState === DownloadTaskState.Failed ? taskError :
            (exportNote.length > 0 ? exportNote : (files.length > 0 ? filename : '下载完成')));
      }
    }
    if (wasActive) {
      this.clearActiveFor(id);
      this.onStatus(taskState === DownloadTaskState.Failed ? '下载完成，但合流失败: ' + mergeError :
        (exportNote.length > 0 ? '下载完成，但导出失败；可在任务页重试另存' : '下载完成'));
    }
    this.progress = 100;
    this.persistTasks();
    this.onTasksChanged();
    if (savePath.length > 0 && key.length > 0) {
      try {
        let size = 0;
        try {
          size = fs.statSync(savePath).size;
        } catch (e) {
          size = 0;
        }
        this.bridge.callText('history_add', JSON.stringify({
          key: key,
          index: optIndex,
          uri: savePath,
          size: size
        }));
      } catch (e) {
      }
    }
    this.onHistoryChanged();
    this.onResult({
      taskId: id,
      title: title,
      files: files,
      subs: parsedSubs,
      note: note,
      merged: merged,
      status: taskStatus,
      error: taskError.length > 0 ? taskError : exportNote
    });
    this.pump();
    this.syncContinuous();
  }

  private handleError(ev: PortEvent): void {
    if (ev.phase === 'parse' || (ev.phase !== 'download' && ev.task_id === undefined)) {
      this.onParseError(ev);
      return;
    }
    const id = (ev.task_id && ev.task_id.length > 0) ? ev.task_id : this.activeTaskId;
    const message = ev.message ?? '未知错误';
    const task = id.length > 0 ? this.store.get(id) : null;
    const wasActive = id.length > 0 && id === this.activeTaskId;
    if (ev.task_id !== undefined && ev.task_id.length > 0 && task === null) {
      return;
    }
    if (task !== null && isTerminalState(task.state)) {
      if (this.clearActiveFor(id)) {
        this.pump();
        this.syncContinuous();
      }
      return;
    }
    if (ev.reselect === true) {
      if (id.length > 0 && task !== null) {
        this.failTask(id, '需要重新选择：' + message, message, false);
        this.notifyTask(task, '需要重新选择：' + task.title, message);
      }
      if (wasActive) {
        this.clearActiveFor(id);
        this.onStatus('需要重新选择：' + message);
      }
      this.persistTasks();
      this.onTasksChanged();
      this.pump();
      this.syncContinuous();
      return;
    }
    // 原版恢复凭据/缓存不可安全续用时的明确降级：保留旧临时文件，改用原链接重新解析。
    // 缓存冲突（restart=true）必须换新目录，防止重复写入或覆盖已有成品。
    if (ev.phase === 'resume' && id.length > 0 && task !== null && task.sourceUrl.length > 0) {
      if (task.resumeToken.length === 0 && task.resumeMode === 'reparse') {
        return;
      }
      const plan = planResumeFailure(task.outDir, ev.restart === true, Date.now());
      if (this.restartedTaskIds.indexOf(id) < 0) {
        this.restartedTaskIds.push(id);
      }
      this.store.update(id, {
        state: DownloadTaskState.Queued,
        status: plan.status,
        error: message,
        speedBps: 0,
        paused: false,
        resumable: true,
        resumeToken: '',
        resumeMode: 'reparse',
        outDir: plan.outDir
      });
      if (this.queue.indexOf(id) < 0) {
        this.queue.unshift(id);
      }
      if (wasActive) {
        this.clearActiveFor(id);
        this.onStatus(plan.toStatus);
      }
      this.persistTasks();
      this.onTasksChanged();
      this.pump();
      this.syncContinuous();
      return;
    }
    if (id.length > 0) {
      if (task !== null) {
        this.store.update(id, { resumeMode: 'failed' });
      }
      this.failTask(id, '下载失败: ' + message, message,
        task !== null && (task.sourceUrl.length > 0 || task.resumeToken.length > 0));
      if (task) {
        this.notifyTask(task, '下载失败：' + task.title, message);
      }
    }
    if (wasActive) {
      this.clearActiveFor(id);
      this.onStatus('下载失败: ' + message);
    }
    this.persistTasks();
    this.onTasksChanged();
    this.pump();
    this.syncContinuous();
  }

  /** 新建任务并加入统一队列。 */
  enqueue(info: VideoInfo, optIndex: number, fallbackUrl: string, pick: string = ''): string {
    const now = Date.now();
    const id = 'py-' + now.toString(36) + '-' + Math.floor(Math.random() * 46656).toString(36);
    const opts = info.options ?? [];
    if (optIndex < 0 || (opts.length > 0 && optIndex >= opts.length) || (opts.length === 0 && optIndex !== 0)) {
      this.onStatus('所选清晰度/格式在该视频中不可用，请重新解析并选择');
      return '';
    }
    let optionTag = '';
    let contentType = 'video';
    let choice = '';
    if (opts.length > 0) {
      const chosen = opts[optIndex];
      optionTag = chosen.tag ?? '';
      choice = chosen.choice ?? '';
      if (chosen.kind === 'audio') {
        contentType = 'audio';
      } else if (chosen.kind === 'image') {
        contentType = 'image';
      } else if (chosen.kind === 'text') {
        contentType = 'text';
      } else if (chosen.kind === 'gallery') {
        contentType = 'gallery';
      }
    }
    const sourceUrl = (info.url && info.url.length > 0) ? info.url : fallbackUrl;
    let resumeToken = '';
    if ((info.key ?? '').length > 0 && choice.length > 0) {
      const tokenReply = this.bridge.resumeToken(info.key ?? '', choice);
      if (tokenReply.ok && typeof tokenReply.token === 'string') {
        resumeToken = tokenReply.token;
      }
    }
    const task: DownloadTask = {
      id: id,
      source: DownloadTaskSource.Python,
      state: DownloadTaskState.Queued,
      title: info.title ?? '未命名',
      path: '',
      status: this.busy ? '排队中' : '准备下载…',
      time: now,
      subs: [],
      contentType: contentType,
      filename: '',
      downloadedBytes: 0,
      totalBytes: 0,
      progress: 0,
      speedBps: 0,
      savePath: '',
      error: '',
      tempFiles: [],
      createdAt: now,
      completedAt: 0,
      paused: false,
      resumable: true,
      sourceUrl: sourceUrl,
      parseKey: info.key ?? '',
      optionIndex: optIndex,
      optionTag: optionTag,
      choice: choice,
      pick: pick,
      wantSubs: this.wantSubs,
      videoKey: info.video_key ?? '',
      platform: info.platform ?? '',
      uploader: info.uploader ?? '',
      duration: info.duration ?? 0,
      outDir: this.filesDir + '/downloads/task-' + id,
      resumeMode: 'fresh',
      resumeToken: resumeToken
    };
    this.store.add(task);
    if (task.parseKey.length > 0) {
      try {
        this.bridge.pinKey(task.id, task.parseKey);
      } catch (e) {
      }
    }
    const waiting = this.busy || this.queue.length > 0 || this.queuePausedAll;
    if (this.queue.indexOf(id) < 0) {
      this.queue.push(id);
    }
    if (waiting) {
      this.onStatus('已加入下载队列（排队 ' + this.queue.length.toString() + ' 个）');
    }
    this.persistTasks();
    this.onTasksChanged();
    this.pump();
    return id;
  }

  private startTask(task: DownloadTask): StartOutcome {
    if (task.parseKey.length === 0) {
      this.failTask(task.id, '解析结果已失效，请重新解析', '缺少解析结果',
        task.sourceUrl.length > 0 || task.resumeToken.length > 0);
      this.onStatus('下载启动失败: 缺少解析结果');
      return 'rejected';
    }
    if (task.resumeToken.length === 0 && task.choice.length > 0) {
      const tokenReply = this.bridge.resumeToken(task.parseKey, task.choice);
      if (tokenReply.ok && typeof tokenReply.token === 'string' && tokenReply.token.length > 0) {
        task.resumeToken = tokenReply.token;
        this.store.update(task.id, { resumeToken: tokenReply.token });
      }
    }
    const wantSubs = task.wantSubs !== undefined ? task.wantSubs : this.wantSubs;
    const ack = this.bridge.download(task.parseKey, task.optionIndex, wantSubs, task.outDir, task.id,
      task.optionTag, task.choice, task.pick ?? '');
    const outcome = classifyStartAck(ack.ok, ack.error ?? '');
    if (outcome !== 'started') {
      if (outcome === 'rejected') {
        this.failTask(task.id, '启动失败: ' + (ack.error ?? '未知错误'), ack.error ?? '未知错误',
          task.sourceUrl.length > 0 || task.resumeToken.length > 0);
        this.onStatus('下载启动失败: ' + (ack.error ?? '未知错误'));
      }
      return outcome;
    }
    this.setActive(task, DownloadTaskState.Queued, '准备下载…');
    this.onStatus('准备下载…');
    this.ensureNotificationPermission();
    this.notifyTask(task, '开始下载：' + task.title, '正在准备下载任务');
    this.persistTasks();
    this.syncContinuous();
    return 'started';
  }

  /** 优先使用原版 video_resume 真实续传；失败只报告结果，由 pump 的唯一计划决定下一步。 */
  private startResumeTask(task: DownloadTask): StartOutcome {
    if (task.resumeToken.length === 0) {
      return 'rejected';
    }
    const wantSubs = task.wantSubs !== undefined ? task.wantSubs : this.wantSubs;
    const ack = this.bridge.resumeDownload(task.resumeToken, task.outDir, task.id, wantSubs,
      task.choice, task.optionIndex, '');
    const outcome = classifyStartAck(ack.ok, ack.error ?? '');
    if (outcome !== 'started') {
      if (outcome === 'rejected' && task.sourceUrl.length === 0) {
        this.failTask(task.id, '恢复启动失败: ' + (ack.error ?? '未知错误'), ack.error ?? '未知错误',
          task.resumeToken.length > 0);
      }
      return outcome;
    }
    this.store.update(task.id, { resumeMode: 'resuming' });
    this.setActive(task, DownloadTaskState.Resolving, '正在核对原版恢复凭据…');
    this.onStatus('正在核对原版恢复凭据…');
    this.ensureNotificationPermission();
    this.notifyTask(task, '正在恢复：' + task.title, '正在校验原版恢复凭据与已下载片段');
    this.persistTasks();
    this.syncContinuous();
    return 'started';
  }

  private startRestartTask(task: DownloadTask): StartOutcome {
    if (task.sourceUrl.length === 0) {
      this.failTask(task.id, '缺少原链接，请重新解析', '缺少原链接', false);
      this.onStatus('无法续传：缺少原链接，请重新解析');
      return 'rejected';
    }
    const wantSubs = task.wantSubs !== undefined ? task.wantSubs : this.wantSubs;
    const ack = this.bridge.restartDownload(task.sourceUrl, task.optionIndex, task.optionTag,
      wantSubs, task.outDir, task.id, task.choice, task.videoKey ?? '', task.title,
      task.platform ?? '', task.uploader ?? '', task.duration ?? 0, task.pick ?? '');
    const outcome = classifyStartAck(ack.ok, ack.error ?? '');
    if (outcome !== 'started') {
      if (outcome === 'rejected') {
        this.failTask(task.id, '启动失败: ' + (ack.error ?? '未知错误'), ack.error ?? '未知错误', true);
        this.onStatus('续传启动失败: ' + (ack.error ?? '未知错误'));
      }
      return outcome;
    }
    this.setActive(task, DownloadTaskState.Resolving, '重新解析原链接…');
    this.store.update(task.id, { resumeMode: 'reparse' });
    this.onStatus('重新解析原链接…');
    this.ensureNotificationPermission();
    this.notifyTask(task, '开始下载：' + task.title, '正在恢复下载任务');
    this.persistTasks();
    this.syncContinuous();
    return 'started';
  }

  private attemptRecovery(task: DownloadTask, action: RecoveryAction): StartOutcome {
    if (action === 'resume') {
      return this.startResumeTask(task);
    }
    if (action === 'restart') {
      return this.startRestartTask(task);
    }
    return this.startTask(task);
  }

  /** 队列调度：一次只运行一个 Python 下载任务；回退按唯一计划执行，每个动作最多一次。 */
  pump(): void {
    if (this.busy) {
      return;
    }
    if (this.queuePausedAll) {
      return;
    }
    if (this.networkBlocked) {
      return;
    }
    while (this.queue.length > 0) {
      const id = this.queue.shift();
      if (!id) {
        continue;
      }
      const task = this.store.get(id);
      if (!task || task.state !== DownloadTaskState.Queued) {
        continue;
      }
      const view: RecoveryTaskLike = {
        parseKey: task.parseKey,
        resumeToken: task.resumeToken,
        sourceUrl: task.sourceUrl
      };
      const actions = recoveryPlan(view, this.restartedTaskIds.indexOf(id) >= 0);
      let wait = false;
      for (let i = 0; i < actions.length; i++) {
        const outcome = this.attemptRecovery(task, actions[i]);
        if (outcome === 'started') {
          return;
        }
        if (outcome === 'busy') {
          wait = true;
          break;
        }
      }
      if (wait) {
        if (this.queue.indexOf(id) < 0) {
          this.queue.unshift(id);
        }
        return;
      }
    }
    this.syncContinuous();
  }

  pauseActive(reason: string = 'user'): void {
    if (!this.busy) {
      return;
    }
    try {
      this.store.update(this.activeTaskId, {
        status: '正在暂停…', speedBps: 0, autoPaused: reason === 'network', pauseReason: reason
      });
      this.bridge.pause();
      this.onStatus('正在暂停…');
      if (this.activeTaskId.length > 0) {
        this.persistTasks();
        this.onTasksChanged();
      }
    } catch (e) {
      const err = e as BusinessError;
      this.onStatus('暂停失败: ' + (err.message ?? String(e)));
    }
  }

  cancelActive(): void {
    if (!this.busy) {
      return;
    }
    try {
      this.clip.closeAll();
      if (this.mediaBusy) {
        this.mediaCancel = true;
        MediaService.cancel();
        this.onStatus('正在取消处理…');
        if (this.activeTaskId.length > 0) {
          this.store.update(this.activeTaskId, { status: '正在取消处理…', speedBps: 0 });
          this.persistTasks();
          this.onTasksChanged();
        }
        return;
      }
      this.bridge.cancel();
      this.onStatus('正在取消…');
      if (this.activeTaskId.length > 0) {
        this.store.update(this.activeTaskId, { status: '正在取消…', speedBps: 0 });
        this.persistTasks();
        this.onTasksChanged();
      }
    } catch (e) {
      const err = e as BusinessError;
      this.onStatus('取消失败: ' + (err.message ?? String(e)));
    }
  }

  resumeTask(taskId: string): void {
    if (this.networkBlocked) {
      this.onStatus((this.networkNotice.length > 0 ? this.networkNotice : '当前网络策略受限，') +
        '；等待 Wi-Fi / 有线后再继续');
      return;
    }
    const task = this.store.get(taskId);
    if (!task) {
      return;
    }
    if (task.state === DownloadTaskState.Completed) {
      return;
    }
    if (task.parseKey.length === 0 && task.sourceUrl.length === 0 && task.resumeToken.length === 0) {
      this.onStatus('缺少原链接或解析结果，请重新解析');
      return;
    }
    const hasToken = task.parseKey.length === 0 && task.resumeToken.length > 0;
    const useRestart = !hasToken && (this.restartedTaskIds.indexOf(task.id) >= 0 || task.parseKey.length === 0 ||
      ((task.state === DownloadTaskState.Failed || task.state === DownloadTaskState.Cancelled) &&
        task.sourceUrl.length > 0));
    if (useRestart && this.restartedTaskIds.indexOf(task.id) < 0) {
      this.restartedTaskIds.push(task.id);
    }
    if (this.activeTaskId === task.id) {
      return;
    }
    const qi = this.queue.indexOf(task.id);
    if (qi >= 0) {
      this.queue.splice(qi, 1);
    }
    this.store.update(task.id, {
      state: DownloadTaskState.Queued,
      status: this.busy ? '排队中（等待续传）' :
        (hasToken ? '准备核对恢复凭据…' : (useRestart ? '重新解析原链接…' : '准备继续…')),
      error: '',
      paused: false,
      autoPaused: false,
      pauseReason: '',
      resumable: true,
      speedBps: 0
    });
    this.queue.push(task.id);
    this.queuePausedAll = false;
    this.persistTasks();
    this.onTasksChanged();
    if (this.busy) {
      this.onStatus('已加入续传队列（排队 ' + this.queue.length.toString() + ' 个）');
      return;
    }
    this.pump();
  }

  cancelQueuedTask(taskId: string): void {
    if (taskId === this.activeTaskId) {
      this.cancelActive();
      return;
    }
    const qi = this.queue.indexOf(taskId);
    if (qi >= 0) {
      this.queue.splice(qi, 1);
    }
    const task = this.store.get(taskId);
    if (task && (task.state === DownloadTaskState.Queued || task.state === DownloadTaskState.Paused)) {
      this.store.update(taskId, {
        state: DownloadTaskState.Cancelled,
        status: '已取消',
        error: '',
        paused: false,
        autoPaused: false,
        speedBps: 0,
        resumable: task.sourceUrl.length > 0 || task.resumeToken.length > 0,
        completedAt: Date.now()
      });
      try {
        this.bridge.unpinKey(taskId);
      } catch (e) {
      }
      this.persistTasks();
      this.onTasksChanged();
    }
  }

  removeTask(index: number): void {
    const t = this.store.list()[index];
    if (!t) {
      return;
    }
    if (!canRemoveTaskRecord(t, this.activeTaskId, this.busy)) {
      this.onStatus('请先暂停或取消当前下载，再删除该任务');
      return;
    }
    const qi = this.queue.indexOf(t.id);
    if (qi >= 0) {
      this.queue.splice(qi, 1);
    }
    const ri = this.restartedTaskIds.indexOf(t.id);
    if (ri >= 0) {
      this.restartedTaskIds.splice(ri, 1);
    }
    try {
      this.bridge.unpinKey(t.id);
    } catch (e) {
    }
    const wasActive = this.clearActiveFor(t.id);
    this.store.removeAt(index);
    this.persistTasks();
    this.onTasksChanged();
    this.onStatus('已删除任务记录（沙盒下载文件与已导出副本仍保留）');
    if (wasActive) {
      this.pump();
      this.syncContinuous();
    }
  }

  /** 批量暂停：当前活动任务走原生暂停；排队任务安全移出队列并标记暂停，可随后继续。 */
  pauseTasks(ids: string[]): void {
    let activeToPause = false;
    let changed = false;
    for (let i = 0; i < ids.length; i++) {
      const id = ids[i];
      if (id === this.activeTaskId) {
        if (this.busy) {
          activeToPause = true;
        }
        continue;
      }
      const qi = this.queue.indexOf(id);
      const task = this.store.get(id);
      if (!task) {
        continue;
      }
      if (task.state === DownloadTaskState.Queued || task.state === DownloadTaskState.Resolving) {
        if (qi >= 0) {
          this.queue.splice(qi, 1);
        }
        this.store.update(id, {
          state: DownloadTaskState.Paused,
          status: '已暂停',
          paused: true,
          autoPaused: false,
          pauseReason: 'user',
          speedBps: 0
        });
        changed = true;
      }
    }
    if (changed) {
      this.persistTasks();
      this.onTasksChanged();
    }
    if (activeToPause) {
      this.pauseActive();
    } else if (changed) {
      this.onStatus('已暂停 ' + ids.length.toString() + ' 个任务');
    }
  }

  resumeTasks(ids: string[]): void {
    for (let i = 0; i < ids.length; i++) {
      this.resumeTask(ids[i]);
    }
  }

  /** 批量删除仅移除任务记录；不删除沙盒下载文件或已导出副本；活动任务需先暂停或取消。 */
  removeTasks(ids: string[]): void {
    const list = this.store.list();
    const indices: number[] = [];
    let releasedActive = false;
    for (let i = 0; i < ids.length; i++) {
      const id = ids[i];
      let target: DownloadTask | null = null;
      for (let j = 0; j < list.length; j++) {
        if (list[j].id === id) {
          target = list[j];
          break;
        }
      }
      if (target === null || !canRemoveTaskRecord(target, this.activeTaskId, this.busy)) {
        continue;
      }
      for (let j = 0; j < list.length; j++) {
        if (list[j].id === id) {
          indices.push(j);
          break;
        }
      }
      const qi = this.queue.indexOf(id);
      if (qi >= 0) {
        this.queue.splice(qi, 1);
      }
      const ri = this.restartedTaskIds.indexOf(id);
      if (ri >= 0) {
        this.restartedTaskIds.splice(ri, 1);
      }
      try {
        this.bridge.unpinKey(id);
      } catch (e) {
      }
      if (this.clearActiveFor(id)) {
        releasedActive = true;
      }
    }
    indices.sort((a: number, b: number) => b - a);
    for (let i = 0; i < indices.length; i++) {
      this.store.removeAt(indices[i]);
    }
    this.persistTasks();
    this.onTasksChanged();
    this.onStatus('已删除 ' + indices.length.toString() + ' 条任务记录（磁盘文件保留）');
    if (releasedActive) {
      this.pump();
      this.syncContinuous();
    }
  }

  /** 清理终态记录；活动、排队、暂停及可恢复任务保留。 */
  clearTasks(): void {
    const list = this.store.list();
    for (let i = list.length - 1; i >= 0; i--) {
      const t = list[i];
      if (isTerminalState(t.state) && !t.paused && !t.resumable) {
        this.store.removeAt(i);
      }
    }
    this.persistTasks();
    this.onTasksChanged();
    this.onStatus('已清理终态任务记录（沙盒下载文件与已导出副本仍保留）');
  }

  /** 全部暂停：当前任务发送暂停，队列暂不自动开始下一项。 */
  pauseAll(): void {
    this.queuePausedAll = true;
    const list = this.store.list();
    for (let i = 0; i < list.length; i++) {
      const t = list[i];
      if (t.autoPaused === true || t.pauseReason === 'network') {
        this.store.update(t.id, { autoPaused: false, pauseReason: 'user' });
      }
      if (t.state === DownloadTaskState.Queued && t.id !== this.activeTaskId) {
        this.store.update(t.id, { status: '排队中（已全部暂停）' });
      }
    }
    this.persistTasks();
    this.onTasksChanged();
    if (this.busy) {
      this.pauseActive();
    } else {
      this.onStatus('队列已全部暂停');
    }
  }

  /** 全部继续：按创建顺序恢复暂停任务，再加入现有队列。 */
  resumeAll(): void {
    if (this.networkBlocked) {
      this.onStatus((this.networkNotice.length > 0 ? this.networkNotice : '当前网络策略受限，') +
        '；等待 Wi-Fi / 有线后再继续');
      return;
    }
    this.queuePausedAll = false;
    const paused: DownloadTask[] = [];
    const list = this.store.list();
    for (let i = 0; i < list.length; i++) {
      if (list[i].state === DownloadTaskState.Paused && list[i].id !== this.activeTaskId) {
        paused.push(list[i]);
      }
    }
    paused.sort((a: DownloadTask, b: DownloadTask) => a.createdAt - b.createdAt);
    for (let i = 0; i < paused.length; i++) {
      this.resumeTask(paused[i].id);
    }
    if (paused.length === 0) {
      this.pump();
      this.onStatus('队列已继续');
    } else {
      this.onStatus('已继续 ' + paused.length.toString() + ' 个暂停任务');
    }
  }

  queuedCount(): number {
    return this.queue.length;
  }

  isQueuePausedAll(): boolean {
    return this.queuePausedAll;
  }

  /** Go 等外部内核任务状态变化后重新评估后台连续任务。 */
  refreshBackground(): void {
    this.syncContinuous();
  }

  /** 发布外部内核（Go）任务完成通知，ID 加 go: 前缀避免与 Python 任务冲突。 */
  notifyExternal(taskId: string, title: string, text: string): void {
    this.ensureNotificationPermission();
    const request: notificationManager.NotificationRequest = {
      id: this.notifyId('go:' + taskId),
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: { title: title, text: text.length > 0 ? text : title }
      }
    };
    try {
      notificationManager.publish(request).then(() => {
        this.notificationError = '';
      }).catch((err: BusinessError) => {
        this.notificationError = '通知发布失败: ' + (err.code ?? '') + ' ' + (err.message ?? String(err));
      });
    } catch (e) {
      const err = e as BusinessError;
      this.notificationError = '通知发布异常: ' + (err.message ?? String(e));
    }
  }

  hasRunning(): boolean {
    return this.busy || this.externalActive();
  }

  // ---------------- 系统通知 / 后台连续任务 ----------------

  private notifyId(taskId: string): number {
    let h = 0;
    for (let i = 0; i < taskId.length; i++) {
      h = (h * 31 + taskId.charCodeAt(i)) & 0x3fffffff;
    }
    return 2000 + (h % 1000000);
  }

  /** 首次下载时向用户申请通知授权；Android/HarmonyOS 均需用户允许后才能发布进度与完成通知。 */
  private ensureNotificationPermission(): void {
    if (this.notificationRequested || !this.ctx) {
      return;
    }
    this.notificationRequested = true;
    try {
      notificationManager.requestEnableNotification(this.ctx).then(() => {
        this.notificationError = '';
        if (this.busy) {
          const task = this.store.get(this.activeTaskId);
          if (task) {
            this.notifyTask(task, '正在下载：' + task.title, task.status);
          }
        }
      }).catch((err: BusinessError) => {
        this.notificationError = '通知权限未开启: ' + (err.code ?? '') + ' ' + (err.message ?? String(err));
      });
    } catch (e) {
      const err = e as BusinessError;
      this.notificationError = '通知权限申请异常: ' + (err.message ?? String(e));
    }
  }

  private notifyTask(task: DownloadTask, title: string, text: string): void {
    try {
      const request: notificationManager.NotificationRequest = {
        id: this.notifyId(task.id),
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: title,
            text: text.length > 0 ? text : task.title
          }
        }
      };
      notificationManager.publish(request).then(() => {
        this.notificationError = '';
      }).catch((err: BusinessError) => {
        this.notificationError = '通知发布失败: ' + (err.code ?? '') + ' ' + (err.message ?? String(err));
      });
    } catch (e) {
      const err = e as BusinessError;
      this.notificationError = '通知发布异常: ' + (err.message ?? String(e));
    }
  }

  private syncContinuous(): void {
    if (this.hasRunning()) {
      this.startContinuous();
    } else {
      this.stopContinuous();
    }
  }

  private async startContinuous(): Promise<void> {
    if (this.bgRunning || this.bgStarting || !this.ctx) {
      return;
    }
    this.bgStarting = true;
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: 'com.videodl.app',
          abilityName: 'EntryAbility'
        }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 1
      };
      const agent = await wantAgent.getWantAgent(info);
      if (!this.hasRunning()) {
        this.bgStarting = false;
        return;
      }
      await backgroundTaskManager.startBackgroundRunning(
        this.ctx, backgroundTaskManager.BackgroundMode.DATA_TRANSFER, agent);
      this.bgRunning = true;
      this.backgroundError = '';
    } catch (e) {
      const err = e as BusinessError;
      this.backgroundError = '后台任务申请失败: ' + (err.code ?? '') + ' ' + (err.message ?? String(e));
    } finally {
      this.bgStarting = false;
    }
    if (!this.hasRunning() && this.bgRunning) {
      this.stopContinuous();
    }
  }

  private stopContinuous(): void {
    if (!this.bgRunning || !this.ctx) {
      return;
    }
    const ctx = this.ctx;
    this.bgRunning = false;
    try {
      backgroundTaskManager.stopBackgroundRunning(ctx).catch((err: BusinessError) => {
        this.backgroundError = '后台任务释放失败: ' + (err.code ?? '') + ' ' + (err.message ?? String(err));
      });
    } catch (e) {
      const err = e as BusinessError;
      this.backgroundError = '后台任务释放异常: ' + (err.message ?? String(e));
    }
  }
}
