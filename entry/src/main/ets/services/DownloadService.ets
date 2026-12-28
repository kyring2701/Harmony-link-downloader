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
  isTerminalState
} from '../models/DownloadTask';
import { DownloadStore } from '../stores/DownloadStore';
import { PythonBridge } from './PythonBridge';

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
  filesDir: string = '';
  wantSubs: boolean = true;
  saveDir: string = '';

  onTasksChanged: () => void = () => {};
  onActiveChanged: () => void = () => {};
  onStatus: (text: string) => void = () => {};
  onParsed: (ev: PortEvent) => void = () => {};
  onParseError: (ev: PortEvent) => void = () => {};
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
  }

  attachContext(ctx: common.UIAbilityContext): void {
    this.ctx = ctx;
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
        if (t.sourceUrl.length > 0) {
          this.restartedTaskIds.push(t.id);
          this.queue.push(t.id);
          this.store.update(t.id, {
            parseKey: '',
            status: '排队中（等待恢复）',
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
        if (t.sourceUrl.length > 0) {
          this.restartedTaskIds.push(t.id);
          this.store.update(t.id, { parseKey: '', resumable: true, paused: true });
        } else {
          this.store.update(t.id, { resumable: false });
        }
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
      const reply = this.bridge.poll();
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

  private handleEvent(ev: PortEvent): void {
    if (ev.event === 'parsed') {
      this.onParsed(ev);
    } else if (ev.event === 'progress') {
      this.handleProgress(ev);
    } else if (ev.event === 'paused') {
      this.handlePaused(ev.data ?? {}, ev.task_id ?? '');
    } else if (ev.event === 'download_done') {
      this.handleDownload(ev.data ?? {}, ev.task_id ?? '');
      this.onHistoryChanged();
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
    if (id.length > 0) {
      const dir = data.task_dir ?? '';
      this.store.update(id, {
        state: DownloadTaskState.Paused,
        status: '已暂停',
        error: '',
        speedBps: 0,
        paused: true,
        resumable: task !== null && task.sourceUrl.length > 0,
        parseKey: data.key ?? (task ? task.parseKey : ''),
        optionIndex: typeof data.index === 'number' ? data.index : (task ? task.optionIndex : 0),
        tempFiles: dir.length > 0 ? [dir] : (task ? task.tempFiles : [])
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

  private handleDownload(data: PortData, taskId: string): void {
    const id = taskId.length > 0 ? taskId : this.activeTaskId;
    const task = id.length > 0 ? this.store.get(id) : null;
    if (data.error) {
      const message = data.error;
      const cancelled = data.cancelled === true;
      const resumable = task !== null && task.sourceUrl.length > 0;
      if (id.length > 0) {
        this.store.update(id, {
          state: cancelled ? DownloadTaskState.Cancelled : DownloadTaskState.Failed,
          status: cancelled ? '已取消' : '下载失败: ' + message,
          error: cancelled ? '' : message,
          speedBps: 0,
          paused: false,
          resumable: resumable,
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
      if (id === this.activeTaskId) {
        this.clearActive();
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
    const title = data.title ?? (task ? task.title : (this.activeTitle.length > 0 ? this.activeTitle : '未命名'));
    const rawSubs = data.subs as Object[] | undefined;
    const parsedSubs: SubFile[] = [];
    if (rawSubs) {
      for (let i = 0; i < rawSubs.length; i++) {
        const sub = rawSubs[i] as SubFile;
        if (sub.path) {
          parsedSubs.push(sub);
        }
      }
    }
    let files = data.files ?? [];
    const note = data.note ?? '';
    let taskStatus = '已完成';
    let taskState = DownloadTaskState.Completed;
    let taskError = '';
    let merged = false;
    let mergeError = '';
    if (files.length > 1) {
      const dir = data.task_dir ?? (task ? task.outDir : '');
      if (id.length > 0) {
        this.store.update(id, { state: DownloadTaskState.Merging, status: '正在无损合并音视频…', speedBps: 0 });
        this.onTasksChanged();
      }
      try {
        const result = this.bridge.remux(files[0], files[1], dir + '/merged.mp4');
        if (result === 'OK') {
          files = [dir + '/merged.mp4'];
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
    if (taskState !== DownloadTaskState.Failed && this.saveDir.length > 0 && files.length > 0) {
      const exported = this.exportFiles(files, parsedSubs, title);
      if (exported.error.length > 0) {
        exportNote = '；自定义目录保存失败: ' + exported.error;
        taskStatus = taskStatus + '（导出失败）';
      } else {
        exportPath = exported.paths;
        taskStatus = taskStatus + '，已保存到所选目录';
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
        parseKey: key,
        optionIndex: optIndex,
        optionTag: data.tag ?? (task ? task.optionTag : ''),
        outDir: data.task_dir ?? (task ? task.outDir : ''),
        tempFiles: []
      });
      try {
        this.bridge.unpinKey(id);
      } catch (e) {
      }
      if (task) {
        this.notifyTask(task, taskState === DownloadTaskState.Failed ? '合并失败：' + title : '下载完成：' + title,
          taskState === DownloadTaskState.Failed ? taskError :
            (exportNote.length > 0 ? exportNote : (files.length > 0 ? filename : '下载完成')));
      }
    }
    if (id === this.activeTaskId) {
      this.clearActive();
      this.onStatus(taskState === DownloadTaskState.Failed ? '下载完成，但合流失败: ' + mergeError : '下载完成');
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
    if (id.length > 0) {
      this.failTask(id, '下载失败: ' + message, message, task !== null && task.sourceUrl.length > 0);
      if (task) {
        this.notifyTask(task, '下载失败：' + task.title, message);
      }
    }
    if (id === this.activeTaskId) {
      this.clearActive();
      this.onStatus('下载失败: ' + message);
    }
    this.persistTasks();
    this.onTasksChanged();
    this.pump();
    this.syncContinuous();
  }

  /** 新建任务并加入统一队列。 */
  enqueue(info: VideoInfo, optIndex: number, fallbackUrl: string): string {
    const now = Date.now();
    const id = 'py-' + now.toString(36) + '-' + Math.floor(Math.random() * 46656).toString(36);
    const opts = info.options ?? [];
    let optionTag = '';
    let contentType = 'video';
    let choice = '';
    if (opts.length > 0) {
      const chosen = opts[Math.min(optIndex, opts.length - 1)];
      optionTag = chosen.tag ?? '';
      choice = chosen.choice ?? '';
      if (chosen.kind === 'audio') {
        contentType = 'audio';
      } else if (chosen.kind === 'image') {
        contentType = 'image';
      } else if (chosen.kind === 'text') {
        contentType = 'text';
      }
    }
    const sourceUrl = (info.url && info.url.length > 0) ? info.url : fallbackUrl;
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
      outDir: this.filesDir + '/downloads/task-' + id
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

  private startTask(task: DownloadTask): boolean {
    if (task.parseKey.length === 0) {
      this.failTask(task.id, '解析结果已失效，请重新解析', '缺少解析结果', task.sourceUrl.length > 0);
      this.onStatus('下载启动失败: 缺少解析结果');
      return false;
    }
    const ack = this.bridge.download(task.parseKey, task.optionIndex, this.wantSubs, task.outDir, task.id, task.optionTag);
    if (!ack.ok) {
      this.failTask(task.id, '启动失败: ' + (ack.error ?? '未知错误'), ack.error ?? '未知错误', task.sourceUrl.length > 0);
      this.onStatus('下载启动失败: ' + (ack.error ?? '未知错误'));
      return false;
    }
    this.setActive(task, DownloadTaskState.Queued, '准备下载…');
    this.onStatus('准备下载…');
    this.ensureNotificationPermission();
    this.notifyTask(task, '开始下载：' + task.title, '正在准备下载任务');
    this.persistTasks();
    this.syncContinuous();
    return true;
  }

  private startRestartTask(task: DownloadTask): boolean {
    if (task.sourceUrl.length === 0) {
      this.failTask(task.id, '缺少原链接，请重新解析', '缺少原链接', false);
      this.onStatus('无法续传：缺少原链接，请重新解析');
      return false;
    }
    const ack = this.bridge.restartDownload(task.sourceUrl, task.optionIndex, task.optionTag,
      this.wantSubs, task.outDir, task.id);
    if (!ack.ok) {
      this.failTask(task.id, '启动失败: ' + (ack.error ?? '未知错误'), ack.error ?? '未知错误', true);
      this.onStatus('续传启动失败: ' + (ack.error ?? '未知错误'));
      return false;
    }
    this.setActive(task, DownloadTaskState.Resolving, '重新解析原链接…');
    this.onStatus('重新解析原链接…');
    this.ensureNotificationPermission();
    this.notifyTask(task, '开始下载：' + task.title, '正在恢复下载任务');
    this.persistTasks();
    this.syncContinuous();
    return true;
  }

  /** 队列调度：一次只运行一个 Python 下载任务。 */
  pump(): void {
    if (this.busy) {
      return;
    }
    if (this.queuePausedAll) {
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
      if (this.restartedTaskIds.indexOf(id) >= 0 || task.parseKey.length === 0) {
        if (this.startRestartTask(task)) {
          return;
        }
      } else if (this.startTask(task)) {
        return;
      }
    }
    this.syncContinuous();
  }

  pauseActive(): void {
    if (!this.busy) {
      return;
    }
    try {
      this.bridge.pause();
      this.onStatus('正在暂停…');
      if (this.activeTaskId.length > 0) {
        this.store.update(this.activeTaskId, { status: '正在暂停…', speedBps: 0 });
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
    const task = this.store.get(taskId);
    if (!task) {
      return;
    }
    if (task.state === DownloadTaskState.Completed) {
      return;
    }
    if (task.parseKey.length === 0 && task.sourceUrl.length === 0) {
      this.onStatus('缺少原链接或解析结果，请重新解析');
      return;
    }
    const useRestart = this.restartedTaskIds.indexOf(task.id) >= 0 || task.parseKey.length === 0 ||
      ((task.state === DownloadTaskState.Failed || task.state === DownloadTaskState.Cancelled) &&
        task.sourceUrl.length > 0);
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
      status: this.busy ? '排队中（等待续传）' : (useRestart ? '重新解析原链接…' : '准备继续…'),
      error: '',
      paused: false,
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
        speedBps: 0,
        resumable: task.sourceUrl.length > 0,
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
    if (t.id === this.activeTaskId) {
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
    this.store.removeAt(index);
    this.persistTasks();
    this.onTasksChanged();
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
  }

  /** 全部暂停：当前任务发送暂停，队列暂不自动开始下一项。 */
  pauseAll(): void {
    this.queuePausedAll = true;
    const list = this.store.list();
    for (let i = 0; i < list.length; i++) {
      const t = list[i];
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

  /** 将完成文件与字幕复制到用户通过系统目录选择器授权的保存目录。 */
  private exportFiles(files: string[], subs: SubFile[], title: string): ExportedPaths {
    const result: ExportedPaths = { paths: '', error: '' };
    const baseDir = this.saveDir.endsWith('/') ? this.saveDir.substring(0, this.saveDir.length - 1) : this.saveDir;
    const exported: string[] = [];
    for (let i = 0; i < files.length; i++) {
      const src = files[i];
      const slash = src.lastIndexOf('/');
      let name = slash >= 0 ? src.substring(slash + 1) : src;
      if (i === 0 && title.length > 0 && files.length === 1) {
        const dot = name.lastIndexOf('.');
        const ext = dot >= 0 ? name.substring(dot) : '';
        let safe = title.replace(/[\\/:*?"<>|]/g, '_').trim();
        if (safe.length > 60) {
          safe = safe.substring(0, 60);
        }
        if (safe.length > 0) {
          name = safe + ext;
        }
      }
      const dst = baseDir + '/' + encodeURIComponent(this.uniqueExportName(baseDir, name));
      try {
        this.copyFileSync(src, dst);
        exported.push(dst);
      } catch (e) {
        const err = e as BusinessError;
        result.error = (err.message ?? String(e)) + '（' + name + '）';
        result.paths = exported.join('\n');
        return result;
      }
    }
    for (let i = 0; i < subs.length; i++) {
      const sub = subs[i];
      if (!sub.path) {
        continue;
      }
      const slash = sub.path.lastIndexOf('/');
      const name = slash >= 0 ? sub.path.substring(slash + 1) : sub.path;
      const dst = baseDir + '/' + encodeURIComponent(this.uniqueExportName(baseDir, name));
      try {
        this.copyFileSync(sub.path, dst);
        exported.push(dst);
      } catch (e) {
        // 字幕导出失败不阻断主文件已完成状态，仅记录
        const err = e as BusinessError;
        result.error = '字幕 ' + name + ': ' + (err.message ?? String(e));
      }
    }
    result.paths = exported.join('\n');
    return result;
  }

  /** 目标目录已有同名文件时自动追加 (1)/(2)…，避免导出覆盖用户文件。 */
  private uniqueExportName(baseDir: string, name: string): string {
    if (!this.pathExists(baseDir + '/' + encodeURIComponent(name))) {
      return name;
    }
    const dot = name.lastIndexOf('.');
    const stem = dot > 0 ? name.substring(0, dot) : name;
    const ext = dot > 0 ? name.substring(dot) : '';
    for (let i = 1; i < 1000; i++) {
      const candidate = stem + ' (' + i.toString() + ')' + ext;
      if (!this.pathExists(baseDir + '/' + encodeURIComponent(candidate))) {
        return candidate;
      }
    }
    return stem + ' (' + Date.now().toString() + ')' + ext;
  }

  private pathExists(path: string): boolean {
    try {
      fs.accessSync(path);
      return true;
    } catch (e) {
      return false;
    }
  }

  private copyFileSync(srcPath: string, dstUri: string): void {
    // dstUri 由 uniqueExportName 选择的全新名称构造，不存在同名用户文件；TRUNC 仅用于确保新文件为空。
    const src = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
    let dstFile: fs.File | null = null;
    try {
      dstFile = fs.openSync(dstUri, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      const buf = new ArrayBuffer(1048576);
      while (true) {
        const n = fs.readSync(src.fd, buf);
        if (n <= 0) {
          break;
        }
        if (n === buf.byteLength) {
          fs.writeSync(dstFile.fd, buf);
        } else {
          const part = buf.slice(0, n);
          fs.writeSync(dstFile.fd, part);
        }
      }
    } finally {
      fs.closeSync(src);
      if (dstFile !== null) {
        fs.closeSync(dstFile);
      }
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

interface ExportedPaths {
  paths: string;
  error: string;
}
