import { zlib, BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { fileIo as fs, picker, fileUri } from '@kit.CoreFileKit';
import { applyThemeMode, normalizeThemeMode, THEME_CHOICES, ThemeChoice, THEME_SYSTEM } from '../utils/Theme';
import { PY_REV } from '../generated/PythonRev';

import {
  OptionItem,
  VideoInfo,
  CollectionInfo,
  CollectionEntry,
  CollectionData,
  PlaylistInfo,
  PostsState,
  CollectionMore,
  BiliStatus,
  QrReply,
  CoverReply,
  PortData,
  PortEvent,
  PollReply,
  Ack,
  CallReply,
  HistoryRec,
  ParseRec,
  SectionRec,
  CountRec,
  SubFile,
  SettingsRec
} from '../models/AppModels';
import {
  DownloadTask,
  DownloadTaskSource,
  DownloadTaskState
} from '../models/DownloadTask';
import { PythonBridge } from '../services/PythonBridge';
import { DownloadStore } from '../stores/DownloadStore';

@Entry
@Component
struct Index {
  @State url: string = '';
  @State status: string = '正在启动…';
  @State ready: boolean = false;
  @State busy: boolean = false;
  @State parsing: boolean = false;
  @State taskType: string = '';
  @State cards: VideoInfo[] = [];
  @State selIndices: number[] = [];
  @State progress: number = 0;
  @State progressText: string = '';
  @State files: string[] = [];
  @State subtitleFiles: SubFile[] = [];
  @State note: string = '';
  @State lastTitle: string = '';
  @State exportMsg: string = '';
  @State playingUri: string = '';
  @State playingTitle: string = '';
  @State collectionOpen: boolean = false;
  @State collectionTitle: string = '';
  @State collectionKind: string = '';
  @State collectionCurrent: number = -1;
  @State collectionEntries: CollectionEntry[] = [];
  @State collectionKey: string = '';
  @State collectionSource: string = '';
  @State collectionPosts: PostsState | null = null;
  @State collectionLoading: boolean = false;
  @State collectionNote: string = '';
  @State playlistData: PlaylistInfo | null = null;
  @StorageLink('sharedText') @Watch('onSharedChanged') sharedText: string = '';
  @State activeTitle: string = '';
  @State page: string = 'home';
  @State drawerOpen: boolean = false;
  @State historyMode: string = 'parses';
  @State historySearch: string = '';
  @State historySection: number = -1;
  @State historyRecords: HistoryRec[] = [];
  @State parseRecords: ParseRec[] = [];
  @State sections: SectionRec[] = [];
  @State counts: CountRec = { all: 0, video: 0, pan: 0, downloads: 0 };
  @State tasks: DownloadTask[] = [];
  @State connections: number = 8;
  @State codecPref: string = 'compat';
  @State showHdr: boolean = true;
  @State wantSubs: boolean = true;
  @State themeMode: string = THEME_SYSTEM;
  @State biliLoggedIn: boolean = false;
  @State biliName: string = '';
  @State biliVip: string = '';
  @State biliOffline: boolean = false;
  @State biliExpired: boolean = false;
  @State qrUri: string = '';
  @State qrMsg: string = '';
  private timer: number = -1;
  private qrTimer: number = -1;
  private activeKey: string = '';
  private bridge: PythonBridge = new PythonBridge();
  private activeIndex: number = 0;
  private connOptions: number[] = [1, 4, 8, 16];
  private codecLabels: string[] = ['兼容', '体积', '画质', 'H.264', 'H.265', 'AV1', 'VP9'];
  private codecValues: string[] = ['compat', 'quality', 'best', 'h264', 'h265', 'av1', 'vp9'];
  private store: DownloadStore = new DownloadStore();
  private activeTaskId: string = '';
  private lastTaskPersist: number = 0;
  private queue: string[] = [];
  private restartedTaskIds: string[] = [];
  private parseRequestId: string = '';
  private parseCounter: number = 0;
  private filesDirPath: string = '';

  aboutToAppear(): void {
    this.timer = setInterval(() => {
      this.poll();
    }, 400);
    this.boot();
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
    }
    this.stopQrTimer();
  }

  private async boot(): Promise<void> {
    try {
      this.loadSettings();
      applyThemeMode(getContext(this), this.themeMode);
      this.loadTasks();
      const ctx = getContext(this);
      const filesDir = ctx.filesDir;
      this.filesDirPath = filesDir;
      const pyHome = filesDir + '/python';
      const zipPath = filesDir + '/python312.zip';
      const marker = pyHome + '/.rev_' + PY_REV;
      if (!fs.accessSync(marker)) {
        this.status = '复制 Python 运行时…';
        const data = await ctx.resourceManager.getRawFileContent('python312.zip');
        const zipFile = fs.openSync(zipPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        fs.writeSync(zipFile.fd, data.buffer as ArrayBuffer);
        fs.closeSync(zipFile.fd);
        if (fs.accessSync(pyHome)) {
          fs.rmdirSync(pyHome);
        }
        fs.mkdirSync(pyHome, true);
        this.status = '首次解压 Python 运行时与解析内核…';
        await zlib.decompressFile(zipPath, pyHome);
        const markFile = fs.openSync(marker, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        fs.writeSync(markFile.fd, 'ok');
        fs.closeSync(markFile.fd);
      }

      this.status = '启动内嵌 CPython 与解析内核…';
      const initRes = this.bridge.initRuntime(pyHome);
      if (initRes !== 'OK') {
        throw new Error(initRes);
      }
      const initAck = this.bridge.initCore(filesDir, ctx.cacheDir, this.connections, this.codecPref, this.showHdr);
      if (!initAck.ok) {
        throw new Error(initAck.error ?? '解析内核初始化失败');
      }
      this.ready = true;
      this.status = '就绪，粘贴链接开始解析';
      this.loadHistory();
      this.refreshBiliStatus();
      this.consumeShared();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '初始化失败: ' + (err.message ?? String(e));
    }
  }

  private onSharedChanged(): void {
    this.consumeShared();
  }

  private consumeShared(): void {
    if (!this.ready || this.sharedText.length === 0) {
      return;
    }
    const text = this.sharedText;
    this.sharedText = '';
    const match = text.match(/https?:\/\/[^\s，。；！？、）】》"'<>()\[\]]+/);
    if (!match) {
      this.status = '分享内容中没有找到链接';
      return;
    }
    this.url = match[0];
    this.page = 'home';
    this.drawerOpen = false;
    if (this.parsing) {
      this.status = '已接收分享链接，当前解析完成后会自动继续';
      return;
    }
    this.status = '已接收分享链接，正在解析…';
    this.extract();
  }

  private poll(): void {
    if (!this.ready) {
      return;
    }
    try {
      const reply = this.bridge.poll();
      if (!reply.ok) {
        this.status = '轮询失败: ' + (reply.error ?? '未知错误');
        return;
      }
      const events = reply.events ?? [];
      for (const ev of events) {
        this.handleEvent(ev);
      }
    } catch (e) {
      const err = e as BusinessError;
      this.status = '桥接错误: ' + (err.message ?? String(e));
    }
  }

  private clearActive(): void {
    this.activeTaskId = '';
    this.activeKey = '';
    this.activeIndex = 0;
    this.activeTitle = '';
    this.busy = false;
    this.taskType = '';
  }

  private handleEvent(ev: PortEvent): void {
    if (ev.event === 'progress') {
      this.handleProgress(ev);
    } else if (ev.event === 'parsed') {
      if (ev.request_id && ev.request_id.length > 0 && ev.request_id !== this.parseRequestId) {
        return;
      }
      this.parseRequestId = '';
      this.parsing = false;
      this.handleParsed(ev.data ?? {});
      this.loadHistory();
    } else if (ev.event === 'paused') {
      this.handlePaused(ev.data ?? {}, ev.task_id ?? '');
    } else if (ev.event === 'download_done') {
      this.handleDownload(ev.data ?? {}, ev.task_id ?? '');
      this.loadHistory();
    } else if (ev.event === 'error') {
      this.handleWorkerError(ev);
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
    const resolving = stage.indexOf('重新解析') >= 0 || stage.indexOf('核对原链接') >= 0;
    const merging = stage.indexOf('合并') >= 0 || stage.indexOf('合流') >= 0;
    let state = DownloadTaskState.Downloading;
    let status = '下载中';
    if (resolving) {
      state = DownloadTaskState.Resolving;
      status = stage;
    }
    if (merging) {
      state = DownloadTaskState.Merging;
      status = '正在无损合流…';
    }
    const percent = total > 0 ? Math.min(100, Math.floor(done * 100 / total)) : task.progress;
    const prevState = task.state;
    const updated = this.store.update(taskId, {
      state: state,
      status: status,
      downloadedBytes: done,
      totalBytes: total,
      progress: percent,
      speedBps: speed,
      error: '',
      paused: false,
      resumable: true
    });
    if (!updated) {
      return;
    }
    if (taskId === this.activeTaskId) {
      this.progress = percent;
      if (resolving && done === 0) {
        this.progressText = stage;
      } else {
        this.progressText = (done / 1048576).toFixed(1) + ' MB' +
          (total > 0 ? ' / ' + (total / 1048576).toFixed(1) + ' MB' : '') +
          (speed > 0 ? ' · ' + (speed / 1048576).toFixed(2) + ' MB/s' : '') +
          (stage.length > 0 ? ' · ' + stage : '');
      }
      this.status = status;
    }
    if (prevState !== state || state === DownloadTaskState.Merging) {
      this.tasks = this.store.list();
      this.persistTasks();
    } else {
      const now = Date.now();
      if (now - this.lastTaskPersist >= 1500) {
        this.lastTaskPersist = now;
        this.tasks = this.store.list();
        this.persistTasks();
      }
    }
  }

  private handleParsed(data: PortData): void {
    if (data.error) {
      this.cards = [];
      this.selIndices = [];
      this.note = data.body ?? '';
      this.status = '解析失败: ' + data.error;
      return;
    }
    let list: VideoInfo[] = [];
    if (data.videos && data.videos.length > 0) {
      list = data.videos;
    } else if (data.key) {
      list = [data];
    }
    this.cards = list;
    const picked: number[] = [];
    for (let i = 0; i < list.length; i++) {
      picked.push(0);
    }
    this.selIndices = picked;
    this.note = data.notice ?? '';
    const pl = data.playlist;
    if (pl) {
      this.playlistData = pl;
      if (list.length === 0) {
        if (this.openPlaylist(pl)) {
          this.status = '这是一个播放列表，请选择要解析的视频';
        }
        return;
      }
    }
    if (list.length === 0) {
      this.status = data.playlist ? '这是一个合集/播放列表' : '没有解析出可下载的内容';
    } else {
      this.status = '解析成功，共 ' + list.length + ' 个视频，请选择清晰度' +
        (pl ? '（另有播放列表）' : '');
    }
  }

  private handlePaused(data: PortData, taskId: string): void {
    const id = taskId.length > 0 ? taskId : this.activeTaskId;
    const task = id.length > 0 ? this.store.get(id) : null;
    if (id.length > 0) {
      const dir = data.task_dir ?? '';
      const updated = this.store.update(id, {
        state: DownloadTaskState.Paused,
        status: '已暂停',
        error: '',
        speedBps: 0,
        paused: true,
        resumable: true,
        parseKey: data.key ?? (task ? task.parseKey : ''),
        optionIndex: typeof data.index === 'number' ? data.index : (task ? task.optionIndex : 0),
        tempFiles: dir.length > 0 ? [dir] : []
      });
      if (updated) {
        this.tasks = this.store.list();
      }
    }
    if (id === this.activeTaskId) {
      this.clearActive();
      this.progressText = '';
      this.status = '已暂停，可在「任务」页继续';
    }
    this.persistTasks();
    this.pumpQueue();
  }

  private handleDownload(data: PortData, taskId: string = ''): void {
    const id = taskId.length > 0 ? taskId : this.activeTaskId;
    const task = id.length > 0 ? this.store.get(id) : null;
    if (data.error) {
      const message = data.error;
      const cancelled = data.cancelled === true;
      const resumable = task !== null && (task.sourceUrl.length > 0 || task.parseKey.length > 0);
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
        this.tasks = this.store.list();
      }
      if (id === this.activeTaskId) {
        this.clearActive();
        this.progressText = '';
        this.status = cancelled ? '已取消下载' : '下载失败: ' + message;
      }
      this.persistTasks();
      this.pumpQueue();
      return;
    }
    const key = data.key ?? (task ? task.parseKey : '');
    const optIndex = typeof data.index === 'number' ? data.index : (task ? task.optionIndex : 0);
    const title = data.title ?? (task ? task.title : (this.activeTitle.length > 0 ? this.activeTitle : '未命名'));
    this.progress = 100;
    this.files = data.files ?? [];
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
    this.subtitleFiles = parsedSubs;
    this.note = data.note ?? '';
    this.lastTitle = title;
    let taskStatus = '已完成';
    let taskState = DownloadTaskState.Completed;
    let taskError = '';
    if (this.files.length > 1) {
      const dir = data.task_dir ?? (task ? task.outDir : '');
      const merged = dir + '/merged.mp4';
      this.status = '正在无损合并音视频…';
      if (id.length > 0) {
        const merging = this.store.update(id, {
          state: DownloadTaskState.Merging,
          status: '正在无损合并音视频…',
          speedBps: 0
        });
        if (merging) {
          this.tasks = this.store.list();
          this.persistTasks();
        }
      }
      try {
        const result = this.bridge.remux(this.files[0], this.files[1], merged);
        if (result === 'OK') {
          this.files = [merged];
          this.status = '下载完成（已无损合并音视频）';
          taskStatus = '已合并音视频';
        } else {
          this.status = '下载完成，但合流失败: ' + result;
          taskStatus = '已下载（合流失败）';
          taskState = DownloadTaskState.Failed;
          taskError = '合流失败: ' + result;
        }
      } catch (e) {
        const err = e as BusinessError;
        this.status = '下载完成，但合流异常: ' + (err.message ?? String(e));
        taskStatus = '已下载（合流异常）';
        taskState = DownloadTaskState.Failed;
        taskError = '合流异常: ' + (err.message ?? String(e));
      }
    } else {
      this.status = '下载完成';
    }
    const savePath = this.files.length > 0 ? this.files[0] : '';
    const slash = savePath.lastIndexOf('/');
    const filename = slash >= 0 ? savePath.substring(slash + 1) : savePath;
    if (id.length > 0) {
      const updated = this.store.update(id, {
        state: taskState,
        status: taskStatus,
        error: taskError,
        path: this.files.join('\n'),
        subs: this.subtitleFiles.slice(),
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
      if (updated) {
        this.tasks = this.store.list();
      }
    }
    if (id === this.activeTaskId) {
      this.clearActive();
      this.progressText = '';
    }
    this.persistTasks();
    if (this.files.length > 0 && key.length > 0) {
      try {
        let size = 0;
        try {
          size = fs.statSync(this.files[0]).size;
        } catch (e) {
          size = 0;
        }
        this.callBridge('history_add', '{"key":' + JSON.stringify(key) +
          ',"index":' + optIndex +
          ',"uri":' + JSON.stringify(this.files[0]) + ',"size":' + size + '}');
      } catch (e) {
      }
    }
    this.pumpQueue();
  }

  private handleWorkerError(ev: PortEvent): void {
    if (ev.phase === 'parse' || (ev.phase !== 'download' && ev.task_id === undefined)) {
      if (ev.request_id && this.parseRequestId && ev.request_id !== this.parseRequestId) {
        return;
      }
      this.parsing = false;
      this.parseRequestId = '';
      this.status = '失败: ' + (ev.message ?? '未知错误');
      return;
    }
    const id = (ev.task_id && ev.task_id.length > 0) ? ev.task_id : this.activeTaskId;
    const message = ev.message ?? '未知错误';
    const task = id.length > 0 ? this.store.get(id) : null;
    if (id.length > 0) {
      this.store.update(id, {
        state: DownloadTaskState.Failed,
        status: '下载失败: ' + message,
        error: message,
        speedBps: 0,
        paused: false,
        resumable: task !== null && task.sourceUrl.length > 0,
        completedAt: Date.now()
      });
      this.tasks = this.store.list();
    }
    if (id === this.activeTaskId) {
      this.clearActive();
      this.progressText = '';
      this.status = '下载失败: ' + message;
    }
    this.persistTasks();
    this.pumpQueue();
  }

  private extract(): void {
    if (this.parsing) {
      return;
    }
    if (!this.ready) {
      this.status = '内核尚未就绪，请稍候';
      return;
    }
    if (this.url.trim().length === 0) {
      this.status = '请先输入链接';
      return;
    }
    this.parseCounter += 1;
    const requestId = 'req-' + Date.now().toString(36) + '-' + this.parseCounter.toString();
    try {
      const ack = this.bridge.parse(this.url.trim(), requestId);
      if (!ack.ok) {
        this.status = '解析启动失败: ' + (ack.error ?? '未知错误');
        return;
      }
      this.parseRequestId = requestId;
      this.cards = [];
      this.selIndices = [];
      this.files = [];
      this.subtitleFiles = [];
      this.note = '';
      this.lastTitle = '';
      this.playlistData = null;
      this.collectionOpen = false;
      if (!this.busy) {
        this.progress = 0;
        this.progressText = '';
      }
      this.parsing = true;
      this.status = this.busy ? '解析中…（后台继续下载）' : '解析中…';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '桥接错误: ' + (err.message ?? String(e));
    }
  }

  private startDownload(info: VideoInfo, optIndex: number): void {
    if (!this.ready) {
      return;
    }
    if (this.parsing) {
      this.status = '正在解析新链接，请稍候';
      return;
    }
    const now = Date.now();
    const id = 'py-' + now.toString(36) + '-' + Math.floor(Math.random() * 46656).toString(36);
    const opts = info.options ?? [];
    let optionTag = '';
    let contentType = 'video';
    if (opts.length > 0) {
      const chosen = opts[Math.min(optIndex, opts.length - 1)];
      optionTag = chosen.tag ?? '';
      if (chosen.kind === 'audio') {
        contentType = 'audio';
      }
    }
    const sourceUrl = (info.url && info.url.length > 0) ? info.url : this.url.trim();
    const filesDir = this.filesDirPath.length > 0 ? this.filesDirPath : getContext(this).filesDir;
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
      choice: '',
      outDir: filesDir + '/downloads/task-' + id
    };
    this.store.add(task);
    this.tasks = this.store.list();
    this.persistTasks();
    if (this.busy) {
      this.queue.push(id);
      this.status = '已加入下载队列（排队 ' + this.queue.length.toString() + ' 个）';
      return;
    }
    this.startTask(task);
  }

  private startTask(task: DownloadTask): void {
    if (task.parseKey.length === 0) {
      this.store.update(task.id, {
        state: DownloadTaskState.Failed,
        status: '解析结果已失效，请重新解析',
        error: '缺少解析结果',
        speedBps: 0,
        completedAt: Date.now()
      });
      this.tasks = this.store.list();
      this.persistTasks();
      this.status = '下载启动失败: 缺少解析结果';
      this.pumpQueue();
      return;
    }
    const ack = this.bridge.download(task.parseKey, task.optionIndex, this.wantSubs, task.outDir, task.id, task.optionTag);
    if (!ack.ok) {
      this.store.update(task.id, {
        state: DownloadTaskState.Failed,
        status: '启动失败: ' + (ack.error ?? '未知错误'),
        error: ack.error ?? '未知错误',
        speedBps: 0,
        completedAt: Date.now()
      });
      this.tasks = this.store.list();
      this.persistTasks();
      this.status = '下载启动失败: ' + (ack.error ?? '未知错误');
      this.pumpQueue();
      return;
    }
    this.activeTaskId = task.id;
    this.activeKey = task.parseKey;
    this.activeIndex = task.optionIndex;
    this.activeTitle = task.title;
    this.busy = true;
    this.taskType = 'download';
    this.progress = task.progress;
    this.progressText = '';
    this.status = '准备下载…';
    this.store.update(task.id, {
      state: DownloadTaskState.Queued,
      status: '准备下载…',
      error: '',
      paused: false
    });
    this.tasks = this.store.list();
    this.persistTasks();
  }

  private startRestartTask(task: DownloadTask): void {
    if (task.sourceUrl.length === 0) {
      this.store.update(task.id, {
        state: DownloadTaskState.Failed,
        status: '缺少原链接，请重新解析',
        error: '缺少原链接',
        completedAt: Date.now()
      });
      this.tasks = this.store.list();
      this.persistTasks();
      this.status = '无法续传：缺少原链接，请重新解析';
      return;
    }
    const ack = this.bridge.restartDownload(task.sourceUrl, task.optionIndex, task.optionTag,
      this.wantSubs, task.outDir, task.id);
    if (!ack.ok) {
      this.store.update(task.id, {
        state: DownloadTaskState.Failed,
        status: '启动失败: ' + (ack.error ?? '未知错误'),
        error: ack.error ?? '未知错误',
        speedBps: 0,
        completedAt: Date.now()
      });
      this.tasks = this.store.list();
      this.persistTasks();
      this.status = '续传启动失败: ' + (ack.error ?? '未知错误');
      this.pumpQueue();
      return;
    }
    this.activeTaskId = task.id;
    this.activeKey = task.parseKey;
    this.activeIndex = task.optionIndex;
    this.activeTitle = task.title;
    this.busy = true;
    this.taskType = 'download';
    this.progress = task.progress;
    this.progressText = '';
    this.status = '重新解析原链接…';
    this.store.update(task.id, {
      state: DownloadTaskState.Resolving,
      status: '重新解析原链接…',
      error: '',
      paused: false
    });
    this.tasks = this.store.list();
    this.persistTasks();
  }

  private pumpQueue(): void {
    if (this.busy) {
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
        this.startRestartTask(task);
      } else {
        this.startTask(task);
      }
      return;
    }
  }

  private pauseTask(): void {
    if (!this.busy) {
      return;
    }
    try {
      this.bridge.pause();
      this.status = '正在暂停…';
      if (this.activeTaskId.length > 0) {
        const updated = this.store.update(this.activeTaskId, { status: '正在暂停…', speedBps: 0 });
        if (updated) {
          this.tasks = this.store.list();
          this.persistTasks();
        }
      }
    } catch (e) {
      const err = e as BusinessError;
      this.status = '暂停失败: ' + (err.message ?? String(e));
    }
  }

  private cancelTask(): void {
    if (!this.busy) {
      return;
    }
    try {
      this.bridge.cancel();
      this.status = '正在取消…';
      if (this.activeTaskId.length > 0) {
        const updated = this.store.update(this.activeTaskId, { status: '正在取消…', speedBps: 0 });
        if (updated) {
          this.tasks = this.store.list();
          this.persistTasks();
        }
      }
    } catch (e) {
      const err = e as BusinessError;
      this.status = '取消失败: ' + (err.message ?? String(e));
    }
  }

  private resumeTask(task: DownloadTask): void {
    if (!this.ready) {
      this.status = '内核尚未就绪，请稍候';
      return;
    }
    if (task.parseKey.length === 0 && task.sourceUrl.length === 0) {
      this.status = '缺少原链接或解析结果，请重新解析';
      return;
    }
    const useRestart = this.restartedTaskIds.indexOf(task.id) >= 0 || task.parseKey.length === 0 ||
      ((task.state === DownloadTaskState.Failed || task.state === DownloadTaskState.Cancelled) &&
        task.sourceUrl.length > 0);
    if (useRestart && this.restartedTaskIds.indexOf(task.id) < 0) {
      this.restartedTaskIds.push(task.id);
    }
    if (this.busy) {
      this.store.update(task.id, {
        state: DownloadTaskState.Queued,
        status: '排队中（等待续传）',
        error: '',
        paused: false,
        resumable: true,
        speedBps: 0
      });
      if (this.queue.indexOf(task.id) < 0) {
        this.queue.push(task.id);
      }
      this.tasks = this.store.list();
      this.persistTasks();
      this.status = '已加入续传队列（排队 ' + this.queue.length.toString() + ' 个）';
      return;
    }
    this.store.update(task.id, {
      state: DownloadTaskState.Queued,
      status: useRestart ? '重新解析原链接…' : '准备继续…',
      error: '',
      paused: false,
      resumable: true
    });
    this.tasks = this.store.list();
    const fresh = this.store.get(task.id);
    if (!fresh) {
      return;
    }
    if (useRestart) {
      this.startRestartTask(fresh);
    } else {
      this.startTask(fresh);
    }
  }

  private cancelQueuedTask(task: DownloadTask): void {
    if (task.id === this.activeTaskId) {
      this.cancelTask();
      return;
    }
    const qi = this.queue.indexOf(task.id);
    if (qi >= 0) {
      this.queue.splice(qi, 1);
    }
    if (task.state === DownloadTaskState.Queued) {
      this.store.update(task.id, {
        state: DownloadTaskState.Cancelled,
        status: '已取消排队',
        error: '',
        completedAt: Date.now()
      });
      this.tasks = this.store.list();
      this.persistTasks();
    }
  }

  private removeTask(index: number): void {
    const t = this.tasks[index];
    if (!t) {
      return;
    }
    if (t.id === this.activeTaskId) {
      this.status = '请先暂停或取消当前下载，再删除该任务';
      return;
    }
    const qi = this.queue.indexOf(t.id);
    if (qi >= 0) {
      this.queue.splice(qi, 1);
    }
    this.store.removeAt(index);
    this.tasks = this.store.list();
    this.persistTasks();
  }

  private clearTasks(): void {
    if (this.busy) {
      this.status = '请先暂停或取消当前下载，再清空任务记录';
      return;
    }
    this.queue = [];
    this.restartedTaskIds = [];
    this.store.clear();
    this.tasks = [];
    this.persistTasks();
  }

  private queuedCount(): number {
    return this.queue.length;
  }

  private pasteAndParse(): void {
    if (this.parsing) {
      return;
    }
    try {
      const data = pasteboard.getSystemPasteboard().getDataSync();
      const text = data.getPrimaryText();
      if (!text || text.length === 0) {
        this.status = '剪贴板里没有文字，先去 App 里复制链接';
        return;
      }
      this.url = text;
      this.extract();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '读取剪贴板失败: ' + (err.message ?? String(e));
    }
  }

  private newSession(): void {
    if (this.parsing) {
      return;
    }
    this.page = 'home';
    this.drawerOpen = false;
    this.url = '';
    this.cards = [];
    this.selIndices = [];
    this.files = [];
    this.subtitleFiles = [];
    this.note = '';
    this.lastTitle = '';
    if (!this.busy) {
      this.progress = 0;
      this.progressText = '';
      this.status = '就绪，粘贴链接开始解析';
    } else {
      this.status = '下载任务仍在后台进行，可在「任务」页查看';
    }
  }

  private optionSelects(info: VideoInfo): SelectOption[] {
    const arr: SelectOption[] = [];
    const opts = info.options ?? [];
    for (let i = 0; i < opts.length; i++) {
      arr.push({ value: opts[i].label ?? opts[i].tag ?? '下载' });
    }
    return arr;
  }

  private selectedLabel(info: VideoInfo, cardIndex: number): string {
    const opts = info.options ?? [];
    if (opts.length === 0) {
      return '没有可用格式';
    }
    let idx = this.selIndices[cardIndex] ?? 0;
    if (idx >= opts.length) {
      idx = 0;
    }
    return opts[idx].label ?? opts[idx].tag ?? '下载';
  }

  private selectOption(cardIndex: number, optIndex: number): void {
    const next = this.selIndices.slice();
    while (next.length <= cardIndex) {
      next.push(0);
    }
    next[cardIndex] = optIndex;
    this.selIndices = next;
  }

  private formatDuration(sec: number): string {
    const s = Math.floor(sec);
    if (s <= 0) {
      return '';
    }
    if (s >= 3600) {
      return Math.floor(s / 3600) + ':' + Math.floor(s / 60 % 60).toString().padStart(2, '0') + ':' +
        Math.floor(s % 60).toString().padStart(2, '0');
    }
    return Math.floor(s / 60) + ':' + Math.floor(s % 60).toString().padStart(2, '0');
  }

  private formatSize(n: number): string {
    if (!n || n <= 0) {
      return '大小未知';
    }
    if (n >= 1073741824) {
      return (n / 1073741824).toFixed(2) + ' GB';
    }
    if (n >= 1048576) {
      return (n / 1048576).toFixed(1) + ' MB';
    }
    return Math.max(1, Math.round(n / 1024)) + ' KB';
  }

  private baseName(path: string): string {
    const i = path.lastIndexOf('/');
    return i >= 0 ? path.substring(i + 1) : path;
  }

  private playFile(path: string, title: string): void {
    try {
      if (!fs.accessSync(path)) {
        this.exportMsg = '文件不存在，无法播放';
        return;
      }
      this.playingUri = fileUri.getUriFromPath(path);
      this.playingTitle = title.length > 0 ? title : this.baseName(path);
    } catch (e) {
      this.exportMsg = '文件不存在，无法播放';
    }
  }

  private collectionSummary(info: VideoInfo): string {
    const c = info.collection;
    if (!c) {
      return '';
    }
    const kind = c.kind ?? '合集';
    if ((c.pos ?? '').length > 0) {
      return kind + ' ' + (c.pos ?? '');
    }
    if ((c.count ?? -1) > 0) {
      return kind + ' ' + (c.count ?? 0) + ' 个';
    }
    return kind;
  }

  private showCollectionEntries(title: string, kind: string, current: number, entries: CollectionEntry[]): boolean {
    if (entries.length === 0) {
      this.status = '这个选集暂无可用视频';
      return false;
    }
    this.collectionKey = '';
    this.collectionSource = '';
    this.collectionPosts = null;
    this.collectionLoading = false;
    this.collectionNote = '';
    this.collectionEntries = entries;
    this.collectionTitle = title.length > 0 ? title : '选集';
    this.collectionKind = kind;
    this.collectionCurrent = current;
    this.collectionOpen = true;
    return true;
  }

  private openCollection(info: VideoInfo): void {
    const c = info.collection;
    if (!c) {
      return;
    }
    try {
      const raw = this.callBridge('collection_entries', '{"key":' + JSON.stringify(info.key ?? '') + '}');
      const data = JSON.parse(raw) as CollectionData;
      if ((data.error ?? '').length > 0) {
        this.status = '读取选集失败: ' + (data.error ?? '');
        return;
      }
      this.showCollectionEntries(data.title ?? c.title ?? '选集', data.kind ?? c.kind ?? '',
        data.current ?? c.current ?? -1, data.entries ?? []);
    } catch (e) {
      const err = e as BusinessError;
      this.status = '读取选集失败: ' + (err.message ?? String(e));
    }
  }

  private openPlaylist(pl: PlaylistInfo): boolean {
    const title = pl.title ?? pl.kind ?? '播放列表';
    const kind = pl.label ?? pl.kind ?? '';
    const current = pl.current ?? -1;
    let entries: CollectionEntry[] = pl.entries ?? [];
    let finalTitle = title;
    let finalKind = kind;
    let finalCurrent = current;
    this.collectionKey = pl.key ?? '';
    this.collectionSource = pl.source ?? '';
    this.collectionPosts = pl.posts ?? null;
    this.collectionLoading = false;
    this.collectionNote = (pl.posts && pl.posts.note) ? pl.posts.note : '';
    if ((pl.key ?? '').length > 0) {
      try {
        const raw = this.callBridge('collection_entries', '{"key":' + JSON.stringify(pl.key ?? '') + '}');
        const data = JSON.parse(raw) as CollectionData;
        if ((data.error ?? '').length > 0) {
          this.status = '读取播放列表失败: ' + (data.error ?? '');
          return false;
        }
        entries = data.entries ?? [];
        finalTitle = data.title ?? title;
        finalKind = data.kind ?? kind;
        finalCurrent = data.current ?? current;
      } catch (e) {
        const err = e as BusinessError;
        this.status = '读取播放列表失败: ' + (err.message ?? String(e));
        return false;
      }
    }
    const hasMore = this.collectionPosts !== null && (this.collectionPosts.next ?? 0) > 0 &&
      this.collectionSource.length > 0 && this.collectionKey.length > 0;
    if (entries.length === 0 && !hasMore) {
      this.status = '这个选集暂无可用视频';
      return false;
    }
    this.collectionEntries = entries;
    this.collectionTitle = finalTitle.length > 0 ? finalTitle : '选集';
    this.collectionKind = finalKind;
    this.collectionCurrent = finalCurrent;
    this.collectionOpen = true;
    return true;
  }

  private collectionSummaryText(): string {
    const total = this.collectionPosts !== null ? (this.collectionPosts.total ?? 0) : 0;
    const countText = total > 0 ? ('已加载 ' + this.collectionEntries.length + ' / 共 ' + total + ' 个')
      : ('共 ' + this.collectionEntries.length + ' 个');
    return (this.collectionKind.length > 0 ? this.collectionKind + ' · ' : '') + countText +
      '，点击“解析”打开对应视频';
  }

  private loadMorePlaylist(): void {
    if (this.collectionLoading) {
      return;
    }
    const posts = this.collectionPosts;
    if (posts === null || (posts.next ?? 0) <= 0 || this.collectionKey.length === 0 ||
      this.collectionSource.length === 0) {
      return;
    }
    this.collectionLoading = true;
    const seen: string[] = [];
    for (let i = 0; i < this.collectionEntries.length; i++) {
      const u = this.collectionEntries[i].url ?? '';
      if (u.length > 0) {
        seen.push(u);
      }
    }
    try {
      const raw = this.callBridge('collection_more', JSON.stringify({
        key: this.collectionKey,
        source: this.collectionSource,
        cursor: JSON.stringify(posts),
        urls: seen.join('\n')
      }));
      const data = JSON.parse(raw) as CollectionMore;
      if ((data.error ?? '').length > 0) {
        this.collectionNote = '加载更多失败: ' + (data.error ?? '');
        this.status = this.collectionNote;
        return;
      }
      const page = data.entries ?? [];
      const merged: CollectionEntry[] = [];
      for (let i = 0; i < this.collectionEntries.length; i++) {
        merged.push(this.collectionEntries[i]);
      }
      for (let i = 0; i < page.length; i++) {
        merged.push(page[i]);
      }
      this.collectionEntries = merged;
      const state = data.posts ?? null;
      if (state !== null) {
        this.collectionPosts = state;
      }
      this.collectionNote = state !== null ? (state.note ?? '') : '';
      if (page.length === 0 && this.collectionNote.length === 0) {
        this.collectionNote = '这一页没有读到新的视频';
      }
      this.status = '已加载 ' + this.collectionEntries.length + ' 个视频' +
        ((state !== null && (state.total ?? 0) > 0) ? '，共 ' + (state?.total ?? 0) + ' 个' : '');
    } catch (e) {
      const err = e as BusinessError;
      this.collectionNote = '加载更多失败: ' + (err.message ?? String(e));
      this.status = this.collectionNote;
    } finally {
      this.collectionLoading = false;
    }
  }

  private pickCollectionEntry(entry: CollectionEntry): void {
    this.collectionOpen = false;
    if ((entry.url ?? '').length === 0) {
      this.status = '这个条目没有可用链接';
      return;
    }
    if (this.parsing) {
      this.status = '当前链接仍在解析，请稍候再试';
      return;
    }
    this.page = 'home';
    this.url = entry.url ?? '';
    this.extract();
  }

  private async saveAs(path: string, title: string): Promise<void> {
    try {
      let name = title.trim().length > 0 ? title.trim() : this.baseName(path);
      name = name.replace(/[\\/:*?"<>|]/g, '_');
      if (name.length > 80) {
        name = name.substring(0, 80);
      }
      const dot = path.lastIndexOf('.');
      const ext = dot >= 0 ? path.substring(dot) : '';
      if (ext.length > 0 && !name.toLowerCase().endsWith(ext.toLowerCase())) {
        name += ext;
      }
      const opts = new picker.DocumentSaveOptions();
      opts.newFileNames = [name];
      const uris = await new picker.DocumentViewPicker(getContext(this)).save(opts);
      if (!uris || uris.length === 0) {
        this.exportMsg = '已取消导出';
        return;
      }
      const src = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const dst = fs.openSync(uris[0], fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.copyFileSync(src.fd, dst.fd);
      fs.closeSync(src);
      fs.closeSync(dst);
      this.exportMsg = '已导出：' + name;
    } catch (e) {
      this.exportMsg = '导出未完成，请重试';
    }
  }

  private async saveCover(info: VideoInfo): Promise<void> {
    try {
      const dir = getContext(this).filesDir + '/covers';
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const raw = this.callBridge('cover', JSON.stringify({ key: info.key ?? '', out_dir: dir }));
      const res = JSON.parse(raw) as CoverReply;
      if ((res.error ?? '').length > 0 || !res.path) {
        this.status = '封面获取失败: ' + (res.error ?? '未返回封面路径');
        return;
      }
      this.status = '封面已获取，请选择保存位置…';
      await this.saveAs(res.path, (info.title ?? 'cover') + ' 封面');
      this.status = this.exportMsg;
    } catch (e) {
      const err = e as BusinessError;
      this.status = '封面获取失败: ' + (err.message ?? String(e));
    }
  }

  private recordTime(ts: number): string {
    if (!ts) {
      return '';
    }
    const d = new Date(ts * 1000);
    const mm = (d.getMonth() + 1).toString().padStart(2, '0');
    const dd = d.getDate().toString().padStart(2, '0');
    const hh = d.getHours().toString().padStart(2, '0');
    const mi = d.getMinutes().toString().padStart(2, '0');
    return d.getFullYear() + '-' + mm + '-' + dd + ' ' + hh + ':' + mi;
  }

  private greeting(): string {
    const h = new Date().getHours();
    if (h < 6) {
      return '夜深了，想下载点什么？';
    }
    if (h < 12) {
      return '上午好，想下载点什么？';
    }
    if (h < 18) {
      return '下午好，想下载点什么？';
    }
    return '晚上好，想下载点什么？';
  }

  private pageTitle(): string {
    if (this.page === 'tasks') {
      return '下载任务';
    }
    if (this.page === 'history') {
      return '历史记录';
    }
    if (this.page === 'settings') {
      return '设置';
    }
    if (this.page === 'help') {
      return '新手帮助';
    }
    return '链接解析下载器';
  }

  private readText(name: string): string {
    try {
      const ctx = getContext(this);
      const path = ctx.filesDir + '/' + name;
      if (!fs.accessSync(path)) {
        return '';
      }
      return fs.readTextSync(path);
    } catch (e) {
      return '';
    }
  }

  private writeText(name: string, text: string): void {
    try {
      const ctx = getContext(this);
      const path = ctx.filesDir + '/' + name;
      const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, text);
      fs.closeSync(f.fd);
    } catch (e) {
    }
  }

  private loadSettings(): void {
    const txt = this.readText('settings.json');
    if (txt.length === 0) {
      return;
    }
    try {
      const s = JSON.parse(txt) as SettingsRec;
      if (s.connections !== undefined && this.connOptions.indexOf(s.connections) >= 0) {
        this.connections = s.connections;
      }
      if (s.codecPref !== undefined && this.codecValues.indexOf(s.codecPref) >= 0) {
        this.codecPref = s.codecPref;
      }
      if (s.showHdr !== undefined) {
        this.showHdr = s.showHdr;
      }
      if (s.wantSubs !== undefined) {
        this.wantSubs = s.wantSubs;
      }
      if (s.themeMode !== undefined) {
        this.themeMode = normalizeThemeMode(s.themeMode);
      }
    } catch (e) {
    }
  }

  private persistSettings(): void {
    const s: SettingsRec = {
      connections: this.connections,
      codecPref: this.codecPref,
      showHdr: this.showHdr,
      wantSubs: this.wantSubs,
      themeMode: this.themeMode,
    };
    this.writeText('settings.json', JSON.stringify(s));
  }

  private changeTheme(mode: string): void {
    this.themeMode = normalizeThemeMode(mode);
    try {
      applyThemeMode(getContext(this), this.themeMode);
    } catch (e) {
    }
    this.persistSettings();
  }

  private loadTasks(): void {
    const txt = this.readText('tasks.json');
    this.tasks = this.store.load(txt);
    if (this.store.markInterrupted('应用重启时下载进程已结束')) {
      this.tasks = this.store.list();
      this.persistTasks();
    }
    this.queue = [];
    this.restartedTaskIds = [];
    this.activeTaskId = '';
    this.busy = false;
    this.taskType = '';
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (t.state === DownloadTaskState.Paused || t.status.indexOf('已中断（应用重启）') >= 0) {
        this.restartedTaskIds.push(t.id);
      }
    }
  }

  private persistTasks(): void {
    this.writeText('tasks.json', this.store.serialize());
  }

  private callBridge(name: string, argsJson: string): string {
    return this.bridge.callText(name, argsJson);
  }

  private loadHistory(): void {
    if (!this.ready) {
      return;
    }
    try {
      const q = JSON.stringify(this.historySearch);
      const parses = this.callBridge('parse_list',
        '{"search":' + q + ',"kind":"","section":' + this.historySection + ',"limit":100}');
      const dl = this.callBridge('history_list',
        '{"search":' + q + ',"section":' + this.historySection + ',"limit":100}');
      this.parseRecords = JSON.parse(parses) as ParseRec[];
      this.historyRecords = JSON.parse(dl) as HistoryRec[];
      this.sections = JSON.parse(this.callBridge('history_sections', '{}')) as SectionRec[];
      this.counts = JSON.parse(this.callBridge('parse_counts', '{}')) as CountRec;
    } catch (e) {
      const err = e as BusinessError;
      this.status = '读取历史失败: ' + (err.message ?? String(e));
    }
  }

  private searchHistory(): void {
    this.loadHistory();
  }

  private openSection(id: number, kind: string): void {
    this.historySection = id;
    this.historyMode = kind === 'pan' ? 'parses' : 'downloads';
    this.page = 'history';
    this.drawerOpen = false;
    this.loadHistory();
  }

  private openAllHistory(): void {
    this.historySection = -1;
    this.historyMode = 'parses';
    this.page = 'history';
    this.drawerOpen = false;
    this.loadHistory();
  }

  private reparseRecord(rec: ParseRec): void {
    if (this.parsing) {
      this.status = '当前链接仍在解析，请稍候再试';
      this.page = 'home';
      return;
    }
    this.page = 'home';
    this.url = rec.url ?? '';
    this.extract();
  }

  private showHistoryDetail(rec: HistoryRec): void {
    let exists = false;
    try {
      exists = fs.accessSync(rec.filepath ?? '');
    } catch (e) {
      exists = false;
    }
    const msg = '清晰度：' + (rec.quality ?? '未知') +
      '\n平台：' + (rec.platform ?? '未知') +
      '\n大小：' + this.formatSize(rec.size ?? 0) +
      '\n状态：' + (exists ? '文件存在' : '文件已不在沙箱') +
      '\n位置：' + (rec.filepath ?? '');
    if (exists) {
      AlertDialog.show({
        title: rec.title ?? '下载记录',
        message: msg,
        primaryButton: { value: '关闭', action: () => {} },
        secondaryButton: {
          value: '播放',
          action: () => {
            this.playFile(rec.filepath ?? '', rec.title ?? '');
          },
        },
      });
    } else {
      AlertDialog.show({
        title: rec.title ?? '下载记录',
        message: msg,
        confirm: { value: '关闭', action: () => {} },
      });
    }
  }

  private confirmDelete(isParse: boolean, id: number, title: string): void {
    AlertDialog.show({
      title: '删除记录',
      message: '确定删除“' + title + '”？',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        action: () => {
          this.doDelete(isParse, id);
        },
      },
    });
  }

  private doDelete(isParse: boolean, id: number): void {
    try {
      if (isParse) {
        this.callBridge('parse_delete', '{"row_id":' + id + '}');
      } else {
        this.callBridge('history_delete', '{"row_id":' + id + '}');
      }
      this.loadHistory();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '删除失败: ' + (err.message ?? String(e));
    }
  }

  private clearHistory(): void {
    try {
      if (this.historyMode === 'parses') {
        this.callBridge('parse_clear', '{"kind":""}');
      } else {
        this.callBridge('history_clear', '{}');
      }
      this.loadHistory();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '清空失败: ' + (err.message ?? String(e));
    }
  }

  private changeConnections(n: number): void {
    this.connections = n;
    this.persistSettings();
    if (this.ready) {
      try {
        this.callBridge('set_connections', '{"n":' + n + '}');
        this.status = '已设置每个文件的连接数为 ' + n;
      } catch (e) {
        const err = e as BusinessError;
        this.status = '设置连接数失败: ' + (err.message ?? String(e));
      }
    }
  }

  private changeCodec(v: string): void {
    this.codecPref = v;
    this.persistSettings();
    if (this.ready) {
      try {
        this.callBridge('set_codec_pref', '{"pref":' + JSON.stringify(v) + '}');
        this.status = '编码偏好已保存，可重新解析链接后生效';
      } catch (e) {
        const err = e as BusinessError;
        this.status = '设置编码偏好失败: ' + (err.message ?? String(e));
      }
    }
  }

  private changeShowHdr(on: boolean): void {
    this.showHdr = on;
    this.persistSettings();
    if (this.ready) {
      try {
        this.callBridge('set_show_hdr', '{"on":' + (on ? 'true' : 'false') + '}');
        this.status = 'HDR 显示设置已保存，可重新解析链接后生效';
      } catch (e) {
        const err = e as BusinessError;
        this.status = '设置 HDR 显示失败: ' + (err.message ?? String(e));
      }
    }
  }

  private changeWantSubs(on: boolean): void {
    this.wantSubs = on;
    this.persistSettings();
  }

  private visibleSections(kind: string): SectionRec[] {
    const arr: SectionRec[] = [];
    for (let i = 0; i < this.sections.length; i++) {
      const s = this.sections[i];
      if ((s.kind ?? 'video') === kind && !s.hidden) {
        arr.push(s);
      }
    }
    return arr;
  }

  private recentTasks(): DownloadTask[] {
    return this.store.recent(6);
  }

  private metaLine(info: VideoInfo): string {
    return (info.platform ?? '') +
      ((info.uploader ?? '').length > 0 ? ' · ' + info.uploader : '') +
      (info.duration ? ' · ' + this.formatDuration(info.duration) : '') +
      ((info.gallery ?? '').length > 0 ? ' · ' + info.gallery : '') +
      ((info.novel ?? '').length > 0 ? ' · ' + info.novel : '');
  }

  @Builder
  topBar() {
    Row() {
      Text(this.page === 'home' ? '☰' : '‹')
        .fontSize(26)
        .fontColor($r('app.color.ds_text_secondary'))
        .width(44)
        .height(44)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          if (this.page === 'home') {
            this.drawerOpen = true;
          } else {
            this.page = 'home';
          }
        })
      Text(this.pageTitle())
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ds_text_primary'))
        .layoutWeight(1)
        .maxLines(1)
      if (this.page === 'home') {
        Row({ space: 4 }) {
          if (this.busy || this.parsing || this.queuedCount() > 0) {
            Text('●')
              .fontSize(9)
              .fontColor($r('app.color.ds_warning_text'))
          }
          Text('任务')
            .fontSize(13)
            .fontColor($r('app.color.ds_text_secondary'))
            .padding({ left: 10, right: 4, top: 8, bottom: 8 })
            .onClick(() => {
              this.page = 'tasks';
            })
        }
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 8, right: 12 })
    .backgroundColor($r('app.color.ds_card_bg'))
  }

  @Builder
  drawerItem(label: string, target: string) {
    Text(label)
      .fontSize(15)
      .fontWeight(this.page === target ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.page === target ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_primary'))
      .backgroundColor(this.page === target ? $r('app.color.ds_selected_bg') : $r('app.color.ds_card_bg'))
      .borderRadius(10)
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .width('100%')
      .onClick(() => {
        this.page = target;
        this.drawerOpen = false;
        if (target === 'history') {
          this.loadHistory();
        }
      })
  }

  @Builder
  drawer() {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text('链接解析下载器')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .layoutWeight(1)
        Text('搜索')
          .fontSize(12)
          .fontColor($r('app.color.ds_text_body'))
          .padding(6)
          .onClick(() => {
            this.page = 'history';
            this.drawerOpen = false;
            this.loadHistory();
          })
      }
      .width('100%')
      .padding({ bottom: 10 })

      Scroll() {
        Column({ space: 4 }) {
          this.drawerItem('下载', 'home')
          this.drawerItem('历史记录', 'history')
          this.drawerItem('设置', 'settings')
          this.drawerItem('新手帮助', 'help')

          Divider().margin({ top: 6, bottom: 6 })
          if (this.visibleSections('video').length > 0) {
            Text('视频分区')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ left: 8, top: 4, bottom: 4 })
            ForEach(this.visibleSections('video'), (s: SectionRec) => {
              Row() {
                Text(s.name ?? '未命名分区')
                  .fontSize(14)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .layoutWeight(1)
                  .maxLines(1)
                Text((s.count ?? 0).toString())
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(8)
              .onClick(() => {
                this.openSection(s.id, 'video');
              })
            }, (s: SectionRec) => 'ds' + s.id)
          }
          if (this.visibleSections('pan').length > 0) {
            Text('网盘分区')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ left: 8, top: 4, bottom: 4 })
            ForEach(this.visibleSections('pan'), (s: SectionRec) => {
              Row() {
                Text(s.name ?? '未命名分区')
                  .fontSize(14)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .layoutWeight(1)
                  .maxLines(1)
                Text((s.count ?? 0).toString())
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(8)
              .onClick(() => {
                this.openSection(s.id, 'pan');
              })
            }, (s: SectionRec) => 'dp' + s.id)
          }
          Divider().margin({ top: 6, bottom: 6 })
          Text('最近下载')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
            .padding({ left: 8, bottom: 4 })
          if (this.tasks.length === 0) {
            Text('下载好的视频会出现在这里')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ left: 12, top: 6, bottom: 6 })
          }
          ForEach(this.recentTasks(), (t: DownloadTask) => {
            Text(t.title)
              .fontSize(13)
              .fontColor($r('app.color.ds_text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .onClick(() => {
                this.lastTitle = t.title;
                this.files = t.path.length > 0 ? [t.path] : [];
                this.page = 'home';
                this.drawerOpen = false;
                this.status = '最近下载：' + t.title;
              })
          }, (t: DownloadTask) => t.id)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      Button('解析新链接')
        .width('100%')
        .height(44)
        .backgroundColor($r('app.color.ds_button'))
        .enabled(!this.parsing)
        .onClick(() => {
          this.newSession();
        })
    }
    .width('84%')
    .height('100%')
    .backgroundColor($r('app.color.ds_card_bg'))
    .padding({ left: 14, right: 14, top: 24, bottom: 14 })
  }

  @Builder
  videoCard(info: VideoInfo, cardIndex: number) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        if ((info.thumbnail ?? '').length > 0) {
          Image(info.thumbnail)
            .width(112)
            .height(64)
            .objectFit(ImageFit.Cover)
            .borderRadius(8)
            .backgroundColor($r('app.color.ds_chip_bg'))
        }
        Column({ space: 5 }) {
          Text(info.title ?? '未命名')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.metaLine(info))
            .fontSize(12)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .maxLines(2)
        }
        .layoutWeight(1)
      }
      .width('100%')

      if ((info.notice ?? '').length > 0) {
        Text(info.notice ?? '')
          .fontSize(11)
          .fontColor($r('app.color.ds_warning_text'))
          .width('100%')
      }
      if ((info.subs ?? []).length > 0) {
        Text('字幕：' + (info.subs ?? []).join('、'))
          .fontSize(11)
          .fontColor($r('app.color.ds_primary_text'))
          .width('100%')
      }
      if (info.collection || (info.thumbnail ?? '').length > 0) {
        Row({ space: 8 }) {
          if ((info.thumbnail ?? '').length > 0) {
            Button('保存封面')
              .height(32)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.saveCover(info);
              })
          }
          if (info.collection) {
            Button('选集：' + this.collectionSummary(info))
              .height(32)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.openCollection(info);
              })
          }
        }
        .width('100%')
      }
      Row({ space: 8 }) {
        Select(this.optionSelects(info))
          .selected(this.selIndices[cardIndex] ?? 0)
          .value(this.selectedLabel(info, cardIndex))
          .font({ size: 13 })
          .layoutWeight(1)
          .onSelect((index: number) => {
            this.selectOption(cardIndex, index);
          })
        Button('下载')
          .height(40)
          .fontSize(14)
          .backgroundColor($r('app.color.ds_button'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.startDownload(info, this.selIndices[cardIndex] ?? 0);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.ds_card_bg'))
  }

  @Builder
  homeContent() {
    if (this.cards.length === 0) {
      Column({ space: 8 }) {
        Text(this.greeting())
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
          .padding({ top: 24 })
        Text('粘贴视频、网盘或分享链接，解析后选择清晰度下载。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
      }
      .width('100%')
      .padding({ bottom: 6 })
    }

    Column({ space: 6 }) {
      Text(this.status)
        .fontSize(13)
        .fontColor($r('app.color.ds_text_secondary'))
        .width('100%')
      if (this.progressText.length > 0 && this.busy) {
        Text(this.progressText)
          .fontSize(11)
          .fontColor($r('app.color.ds_text_tertiary'))
          .width('100%')
      }
      if (this.busy && this.taskType === 'download') {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .color($r('app.color.ds_primary'))
      }
      if (this.note.length > 0) {
        Text('说明：' + this.note)
          .fontSize(11)
          .fontColor($r('app.color.ds_warning_text'))
          .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor($r('app.color.ds_card_bg'))

    if (this.playlistData) {
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text('播放列表：' + (this.playlistData.title ?? this.playlistData.kind ?? '未命名'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
            .maxLines(2)
          Text((this.playlistData.platform ?? '') +
            ((this.playlistData.uploader ?? '').length > 0 ? ' · ' + (this.playlistData.uploader ?? '') : '') +
            ' · ' + ((this.playlistData.entries ?? []).length) + ' 个')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
        }
        .layoutWeight(1)
        Button('选择视频')
          .height(36)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_button'))
          .fontColor($r('app.color.ds_on_primary'))
          .onClick(() => {
            const p = this.playlistData;
            if (p) {
              this.openPlaylist(p);
            }
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_selected_bg'))
    }

    if (this.cards.length > 0) {
      Text('解析结果')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ds_text_primary'))
        .width('100%')
      ForEach(this.cards, (info: VideoInfo, cardIndex: number) => {
        this.videoCard(info, cardIndex)
      }, (info: VideoInfo, cardIndex: number) => (info.key ?? 'card') + cardIndex)
    }

    if (this.files.length > 0) {
      Column({ space: 6 }) {
        Text((this.lastTitle.length > 0 ? this.lastTitle : '下载结果'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('保存位置：')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
        ForEach(this.files, (path: string) => {
          Text(path)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_tertiary'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }, (path: string, i: number) => path + i)
        if (this.subtitleFiles.length > 0) {
          Text('字幕文件：')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
          ForEach(this.subtitleFiles, (sub: SubFile, subIndex: number) => {
            Row({ space: 6 }) {
              Text((sub.name ?? '字幕') + ' · ' + (sub.path ?? ''))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_tertiary'))
                .layoutWeight(1)
                .copyOption(CopyOptions.LocalDevice)
              Button('导出字幕')
                .height(30)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.saveAs(sub.path ?? '',
                    this.lastTitle + ' ' + (sub.name ?? ('字幕 ' + (subIndex + 1).toString())));
                })
            }
            .width('100%')
          }, (sub: SubFile, subIndex: number) => (sub.path ?? '') + subIndex)
        }
        Row({ space: 8 }) {
          Button('播放')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_button'))
            .fontColor($r('app.color.ds_on_primary'))
            .onClick(() => {
              this.playFile(this.files[0], this.lastTitle);
            })
          Button('导出 / 另存为')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.saveAs(this.files[0], this.lastTitle);
            })
        }
        if (this.exportMsg.length > 0) {
          Text(this.exportMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_secondary'))
            .width('100%')
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }

    if (this.page === 'home') {
      Text('当前为功能迭代版：已接入解析下载、无损音视频合流、任务记录、历史记录、分享接收、设置与帮助页。网盘/Telegram/BT/登录/剪辑等能力仍在继续移植。')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
        .padding({ top: 4, bottom: 8 })
    }
  }

  @Builder
  composer() {
    Column({ space: 8 }) {
      TextInput({ placeholder: '粘贴视频、网盘或 Telegram 链接…', text: this.url })
      .caretColor($r('app.color.ds_primary'))
        .height(48)
        .borderRadius(14)
        .backgroundColor($r('app.color.ds_page_bg'))
        .border({ width: 1, color: $r('app.color.ds_divider') })
        .enabled(!this.parsing)
        .onChange((value: string) => {
          this.url = value;
        })
      Row({ space: 6 }) {
        Button('粘贴')
          .height(36)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_chip_bg'))
          .fontColor($r('app.color.ds_text_secondary'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.pasteAndParse();
          })
        Toggle({ type: ToggleType.Switch, isOn: this.wantSubs })
        .selectedColor($r('app.color.ds_primary'))
        .switchPointColor($r('app.color.ds_on_primary'))
          .width(40)
          .height(24)
          .onChange((isOn: boolean) => {
            this.changeWantSubs(isOn);
          })
        Text('字幕')
          .fontSize(12)
          .fontColor($r('app.color.ds_text_body'))
        Blank()
        if (this.busy) {
          Button('暂停')
            .height(36)
            .fontSize(12)
            .padding({ left: 10, right: 10 })
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.pauseTask();
            })
          Button('取消')
            .height(36)
            .fontSize(12)
            .padding({ left: 10, right: 10 })
            .backgroundColor($r('app.color.ds_error_form'))
            .onClick(() => {
              this.cancelTask();
            })
        }
        Button(this.parsing ? '解析中…' : '解析')
          .height(40)
          .fontSize(14)
          .padding({ left: 16, right: 16 })
          .backgroundColor($r('app.color.ds_button'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.extract();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 12 })
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: { top: 1 }, color: $r('app.color.ds_divider_soft') })
  }

  @Builder
  historyPage() {
    Row({ space: 8 }) {
      TextInput({ placeholder: '搜索标题或平台', text: this.historySearch })
      .caretColor($r('app.color.ds_primary'))
        .height(42)
        .borderRadius(10)
        .backgroundColor($r('app.color.ds_card_bg'))
        .layoutWeight(1)
        .onChange((value: string) => {
          this.historySearch = value;
        })
        .onSubmit(() => {
          this.searchHistory();
        })
      Button('搜索')
        .height(42)
        .fontSize(13)
        .backgroundColor($r('app.color.ds_button'))
        .onClick(() => {
          this.searchHistory();
        })
    }
    .width('100%')

    Row({ space: 8 }) {
      Text('解析记录 ' + this.counts.all)
        .fontSize(13)
        .fontColor(this.historyMode === 'parses' ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))
        .fontWeight(this.historyMode === 'parses' ? FontWeight.Medium : FontWeight.Normal)
        .padding({ top: 8, bottom: 8, left: 4, right: 8 })
        .onClick(() => {
          this.historyMode = 'parses';
          this.loadHistory();
        })
      Text('已下载 ' + this.counts.downloads)
        .fontSize(13)
        .fontColor(this.historyMode === 'downloads' ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))
        .fontWeight(this.historyMode === 'downloads' ? FontWeight.Medium : FontWeight.Normal)
        .padding({ top: 8, bottom: 8, left: 8, right: 8 })
        .onClick(() => {
          this.historyMode = 'downloads';
          this.loadHistory();
        })
      Blank()
      if (this.historySection >= 0) {
        Text('全部')
          .fontSize(12)
          .fontColor($r('app.color.ds_primary_text'))
          .padding(8)
          .onClick(() => {
            this.historySection = -1;
            this.loadHistory();
          })
      }
      Text('清空')
        .fontSize(12)
        .fontColor($r('app.color.ds_error_text'))
        .padding(8)
        .onClick(() => {
          AlertDialog.show({
            title: '清空记录',
            message: this.historyMode === 'parses' ? '确定清空所有解析记录？' : '确定清空所有已下载记录？文件本身不会被删除。',
            primaryButton: { value: '取消', action: () => {} },
            secondaryButton: {
              value: '清空',
              action: () => {
                this.clearHistory();
              },
            },
          });
        })
    }
    .width('100%')

    if (this.historyMode === 'parses') {
      if (this.parseRecords.length === 0) {
        Text('还没有解析记录')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
          .padding({ top: 30 })
          .textAlign(TextAlign.Center)
      }
      ForEach(this.parseRecords, (rec: ParseRec) => {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(rec.title ?? '未命名')
              .fontSize(14)
              .fontColor($r('app.color.ds_text_primary'))
              .fontWeight(FontWeight.Medium)
              .layoutWeight(1)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('删除')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .onClick(() => {
                this.confirmDelete(true, rec.id, rec.title ?? '未命名');
              })
          }
          Text((rec.kind === 'pan' ? '网盘分享' : '视频') +
            ((rec.platform ?? '').length > 0 ? ' · ' + rec.platform : '') +
            ((rec.ts ?? 0) > 0 ? ' · ' + this.recordTime(rec.ts ?? 0) : ''))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
        .onClick(() => {
          this.reparseRecord(rec);
        })
      }, (rec: ParseRec) => 'pr' + rec.id)
    } else {
      if (this.historyRecords.length === 0) {
        Text('还没有下载完成的视频')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
          .padding({ top: 30 })
          .textAlign(TextAlign.Center)
      }
      ForEach(this.historyRecords, (rec: HistoryRec) => {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(rec.title ?? '未命名')
              .fontSize(14)
              .fontColor($r('app.color.ds_text_primary'))
              .fontWeight(FontWeight.Medium)
              .layoutWeight(1)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('删除')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .onClick(() => {
                this.confirmDelete(false, rec.id, rec.title ?? '未命名');
              })
          }
          Text(((rec.platform ?? '').length > 0 ? rec.platform + ' · ' : '') +
            ((rec.quality ?? '').length > 0 ? rec.quality + ' · ' : '') +
            this.formatSize(rec.size ?? 0) +
            ((rec.ts ?? 0) > 0 ? ' · ' + this.recordTime(rec.ts ?? 0) : ''))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
        .onClick(() => {
          this.showHistoryDetail(rec);
        })
      }, (rec: HistoryRec) => 'hr' + rec.id)
    }
  }

  @Builder
  tasksPage() {
    if (this.tasks.length === 0 && !this.busy) {
      Text('还没有下载任务')
        .fontSize(13)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
        .padding({ top: 30 })
        .textAlign(TextAlign.Center)
    }
    if (this.busy) {
      Column({ space: 6 }) {
        Text('正在下载：' + (this.activeTitle.length > 0 ? this.activeTitle : '任务'))
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .color($r('app.color.ds_primary'))
        if (this.progressText.length > 0) {
          Text(this.progressText)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
        }
        Row({ space: 8 }) {
          Button('暂停')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.pauseTask();
            })
          Button('取消')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_error_form'))
            .onClick(() => {
              this.cancelTask();
            })
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }
    if (this.parsing) {
      Text('正在解析新链接…（不影响后台下载）')
        .fontSize(12)
        .fontColor($r('app.color.ds_primary_text'))
        .width('100%')
        .padding(10)
        .borderRadius(10)
        .backgroundColor($r('app.color.ds_selected_bg'))
    }
    if (this.queuedCount() > 0) {
      Text('队列中还有 ' + this.queuedCount().toString() + ' 个任务等待开始')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_secondary'))
        .width('100%')
    }
    if (this.exportMsg.length > 0) {
      Text(this.exportMsg)
        .fontSize(11)
        .fontColor($r('app.color.ds_text_secondary'))
        .width('100%')
    }
    ForEach(this.tasks, (t: DownloadTask, i: number) => {
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(t.title)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .layoutWeight(1)
            .maxLines(2)
          Text(t.status)
            .fontSize(11)
            .fontColor(t.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') :
              (t.state === DownloadTaskState.Completed ? $r('app.color.ds_success') :
                $r('app.color.ds_primary_text')))
        }
        if (t.state !== DownloadTaskState.Completed && t.state !== DownloadTaskState.Failed &&
          t.state !== DownloadTaskState.Cancelled) {
          Progress({ value: t.progress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .color($r('app.color.ds_primary'))
          Text(t.downloadedBytes > 0 ?
            (t.downloadedBytes / 1048576).toFixed(1) + ' MB' +
              (t.totalBytes > 0 ? ' / ' + (t.totalBytes / 1048576).toFixed(1) + ' MB' : '') :
            '等待开始')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
        }
        Text(t.path)
          .fontSize(11)
          .fontColor($r('app.color.ds_text_tertiary'))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
        Text(this.recordTime(t.time / 1000))
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Row({ space: 8 }) {
          if (t.id === this.activeTaskId && this.busy) {
            Button('暂停')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.pauseTask();
              })
            Button('取消')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_error_form'))
              .onClick(() => {
                this.cancelTask();
              })
          } else if (t.state === DownloadTaskState.Queued) {
            Button('取消排队')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_error_form'))
              .onClick(() => {
                this.cancelQueuedTask(t);
              })
          } else if ((t.state === DownloadTaskState.Paused || t.state === DownloadTaskState.Failed ||
            t.state === DownloadTaskState.Cancelled) &&
            (t.sourceUrl.length > 0 || t.parseKey.length > 0)) {
            Button(t.state === DownloadTaskState.Paused ? '继续' : '重试')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.resumeTask(t);
              })
          }
          if (t.path.length > 0) {
            Button('播放')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.playFile(t.path, t.title);
              })
            Button('导出 / 另存为')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.saveAs(t.path, t.title);
              })
          }
          Button('删除')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_error_bg_soft'))
            .fontColor($r('app.color.ds_error_text'))
            .onClick(() => {
              this.removeTask(i);
            })
        }
        if (t.subs && t.subs.length > 0) {
          ForEach(t.subs, (sub: SubFile, si: number) => {
            Row({ space: 6 }) {
              Text('字幕 · ' + (sub.name ?? sub.lang ?? '字幕'))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .layoutWeight(1)
              Button('导出字幕')
                .height(28)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.saveAs(sub.path ?? '', t.title + ' ' + (sub.name ?? ('字幕 ' + (si + 1).toString())));
                })
            }
            .width('100%')
          }, (sub: SubFile, si: number) => (sub.path ?? '') + si)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }, (t: DownloadTask, i: number) => t.id + '|' + t.state + '|' + t.progress + '|' + t.status + '|' + t.downloadedBytes)
    if (this.tasks.length > 0) {
      Button('清空任务记录')
        .height(38)
        .fontSize(12)
        .backgroundColor($r('app.color.ds_chip_bg'))
        .fontColor($r('app.color.ds_text_secondary'))
        .onClick(() => {
          this.clearTasks();
        })
    }
  }

  private applyBiliStatus(res: BiliStatus): void {
    this.biliLoggedIn = res.logged_in === true;
    this.biliName = res.name ?? '';
    this.biliVip = res.vip_label ?? '';
    this.biliOffline = res.offline === true;
    this.biliExpired = res.expired === true;
  }

  private refreshBiliStatus(): void {
    if (!this.ready) {
      return;
    }
    try {
      const res = JSON.parse(this.callBridge('bili_status', '{}')) as BiliStatus;
      this.applyBiliStatus(res);
    } catch (e) {
      // 状态查询失败不阻塞其他功能
    }
  }

  private stopQrTimer(): void {
    if (this.qrTimer >= 0) {
      clearInterval(this.qrTimer);
      this.qrTimer = -1;
    }
  }

  private cancelQrLogin(): void {
    this.stopQrTimer();
    this.qrUri = '';
    this.qrMsg = '';
  }

  private startBiliQr(): void {
    if (!this.ready) {
      this.qrMsg = '内核尚未初始化';
      return;
    }
    this.stopQrTimer();
    try {
      const dir = getContext(this).filesDir + '/qr';
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const path = dir + '/bili_qr_' + Date.now().toString() + '.png';
      const raw = this.callBridge('qr_start', JSON.stringify({ out_png: path }));
      const reply = JSON.parse(raw) as QrReply;
      if ((reply.error ?? '').length > 0) {
        this.qrUri = '';
        this.qrMsg = reply.error ?? '二维码生成失败';
        this.status = 'B站登录二维码生成失败: ' + this.qrMsg;
        return;
      }
      this.qrUri = fileUri.getUriFromPath(path);
      this.qrMsg = '等待扫码… 可用另一台设备扫码，或截图后在 B站 App「扫一扫 → 相册」识别';
      this.qrTimer = setInterval(() => {
        this.pollBiliQr();
      }, 3000);
    } catch (e) {
      const err = e as BusinessError;
      this.qrUri = '';
      this.qrMsg = '二维码生成失败: ' + (err.message ?? String(e));
    }
  }

  private pollBiliQr(): void {
    try {
      const reply = JSON.parse(this.callBridge('qr_poll', '{}')) as QrReply;
      const state = reply.status ?? 'error';
      if (state === 'success') {
        this.stopQrTimer();
        this.qrUri = '';
        this.qrMsg = '登录成功';
        const st: BiliStatus = {
          logged_in: reply.logged_in,
          name: reply.name,
          vip_label: reply.vip_label
        };
        this.applyBiliStatus(st);
        this.status = 'B站登录成功' + (this.biliName.length > 0 ? '：' + this.biliName : '');
      } else if (state === 'waiting') {
        this.qrMsg = '等待扫码… 可用另一台设备扫码，或截图后在 B站 App「扫一扫 → 相册」识别';
      } else if (state === 'scanned') {
        this.qrMsg = '已扫码，请在手机上确认登录…';
      } else if (state === 'expired') {
        this.stopQrTimer();
        this.qrMsg = '二维码已过期，请点击“刷新二维码”';
      } else {
        this.qrMsg = '查询登录状态失败: ' + (reply.msg ?? '请稍后重试');
      }
    } catch (e) {
      const err = e as BusinessError;
      this.stopQrTimer();
      this.qrMsg = '查询登录状态失败: ' + (err.message ?? String(e));
    }
  }

  private logoutBili(): void {
    try {
      const res = JSON.parse(this.callBridge('bili_logout', '{}')) as BiliStatus;
      this.applyBiliStatus(res);
      this.cancelQrLogin();
      this.status = '已退出 B站登录';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '退出登录失败: ' + (err.message ?? String(e));
    }
  }

  @Builder
  private settingsPage() {
    Column({ space: 10 }) {
      Column({ space: 8 }) {
        Text('B站登录（扫码）')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        if (this.biliLoggedIn) {
          Text('已登录' + (this.biliName.length > 0 ? '：' + this.biliName : '') +
            (this.biliVip.length > 0 ? '（' + this.biliVip + '）' : '') +
            (this.biliOffline ? ' · 当前网络查询失败，暂按已登录处理' : ''))
            .fontSize(12)
            .fontColor($r('app.color.ds_success_text'))
            .width('100%')
          Button('退出 B站登录')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_error_bg_soft'))
            .fontColor($r('app.color.ds_error_text'))
            .onClick(() => {
              this.logoutBili();
            })
        } else {
          Text(this.biliExpired ? 'B站登录已过期，请重新扫码。' :
            '扫码登录后可读取 UP 主投稿、收藏夹等需要账号的内容；二维码约几分钟内有效。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
          if (this.qrUri.length > 0) {
            Image(this.qrUri)
              .width(220)
              .height(220)
              .objectFit(ImageFit.Contain)
              .backgroundColor($r('app.color.ds_card_bg'))
          }
          if (this.qrMsg.length > 0) {
            Text(this.qrMsg)
              .fontSize(12)
              .fontColor($r('app.color.ds_text_secondary'))
              .width('100%')
          }
          Row({ space: 8 }) {
            Button(this.qrUri.length > 0 ? '刷新二维码' : '生成登录二维码')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.startBiliQr();
              })
            if (this.qrUri.length > 0) {
              Button('取消')
                .height(34)
                .fontSize(12)
                .backgroundColor($r('app.color.ds_chip_bg'))
                .fontColor($r('app.color.ds_text_secondary'))
                .onClick(() => {
                  this.cancelQrLogin();
                })
            }
          }
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
      Column({ space: 10 }) {
        Text('每个文件连接数')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('下载视频时同时用几条连接分段下载；越多一般越快，网络差或经常失败时调小。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.connOptions, (n: number) => {
            Text(n.toString())
              .fontSize(12)
              .fontColor(this.connections === n ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.connections === n ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .margin({ right: 6, bottom: 4 })
              .onClick(() => {
                this.changeConnections(n);
              })
          }, (n: number) => 'c' + n)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 10 }) {
        Text('编码偏好')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('兼容优先 H.264；体积优先 AV1 / H.265；画质优先码率；也可以指定编码。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.codecLabels, (label: string, idx: number) => {
            Text(label)
              .fontSize(12)
              .fontColor(this.codecPref === this.codecValues[idx] ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.codecPref === this.codecValues[idx] ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .margin({ right: 6, bottom: 4 })
              .onClick(() => {
                this.changeCodec(this.codecValues[idx]);
              })
          }, (label: string, idx: number) => 'k' + idx)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Text('显示 HDR / 杜比视界版本')
            .fontSize(14)
            .fontColor($r('app.color.ds_text_primary'))
          Text('开启后清晰度列表会多出 HDR 等版本；对支持 HDR 的屏幕显示更鲜艳。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
        }
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.showHdr })
        .selectedColor($r('app.color.ds_primary'))
        .switchPointColor($r('app.color.ds_on_primary'))
          .onChange((isOn: boolean) => {
            this.changeShowHdr(isOn);
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Text('同时下载字幕')
            .fontSize(14)
            .fontColor($r('app.color.ds_text_primary'))
          Text('视频有中文或原语言字幕、歌曲有歌词时一起下载，存在「字幕」文件夹里。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
        }
        .layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.wantSubs })
        .selectedColor($r('app.color.ds_primary'))
        .switchPointColor($r('app.color.ds_on_primary'))
          .onChange((isOn: boolean) => {
            this.changeWantSubs(isOn);
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 10 }) {
        Text('外观')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('选择浅色、深色，或跟随系统外观自动切换。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(THEME_CHOICES, (item: ThemeChoice) => {
            Text(item.label)
              .fontSize(12)
              .fontColor(this.themeMode === item.value ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.themeMode === item.value ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .margin({ right: 6, bottom: 4 })
              .onClick(() => {
                this.changeTheme(item.value);
              })
          }, (item: ThemeChoice) => 'theme-' + item.value)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Text('原版的默认清晰度、仅音频、封面保存、弹幕版、字号、文件保存目录、其他站点登录信息、内核更新、网盘与 Telegram 等设置仍在继续移植。')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
        .padding({ top: 4, bottom: 12 })
    }
    .width('100%')
  }

  @Builder
  helpPage() {
    Column({ space: 10 }) {
      Column({ space: 6 }) {
        Text('基本使用')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('1. 在首页粘贴视频或分享链接（或点「粘贴」读取剪贴板并解析）。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('2. 解析完成后，在卡片中通过清晰度下拉框选择视频/音频格式。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('3. 点击「下载」。分离的视频流和音频流会自动无损合并为 MP4。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('4. 下载完成的文件保存在应用沙箱中，可在「任务」或「历史记录」查看路径。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 6 }) {
        Text('当前移植说明')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('本版本是 HarmonyOS NEXT 原生应用，复用原版 Python 解析内核和 yt-dlp，界面使用 ArkUI 重写。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('已支持：链接解析、多清晰度选择、下载进度与取消、音视频无损合流、任务记录、历史记录、分区入口、设置、剪贴板解析。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('仍在移植：文件导出到相册/公共目录、网盘、Telegram、BT/磁力、站点登录与 Cookie 导入、评论/弹幕、剪辑/GIF、图文/小说/合集选集、封面、主题字号、内核更新与后台下载。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.topBar()
        if (this.page === 'home') {
          Scroll() {
            Column({ space: 12 }) {
              this.homeContent()
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          this.composer()
        } else if (this.page === 'history') {
          Scroll() {
            Column({ space: 12 }) {
              this.historyPage()
            }
            .width('100%')
            .padding(16)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        } else if (this.page === 'tasks') {
          Scroll() {
            Column({ space: 12 }) {
              this.tasksPage()
            }
            .width('100%')
            .padding(16)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        } else if (this.page === 'settings') {
          Scroll() {
            Column({ space: 12 }) {
              this.settingsPage()
            }
            .width('100%')
            .padding(16)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        } else {
          Scroll() {
            Column({ space: 12 }) {
              this.helpPage()
            }
            .width('100%')
            .padding(16)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.ds_page_bg'))

      if (this.drawerOpen) {
        Row() {
          this.drawer()
          Row()
            .layoutWeight(1)
            .height('100%')
            .onClick(() => {
              this.drawerOpen = false;
            })
        }
        .width('100%')
        .height('100%')
      }

      if (this.playingUri.length > 0) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Text(this.playingTitle)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_on_primary'))
              .layoutWeight(1)
              .maxLines(2)
            Button('关闭播放')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_card_bg'))
              .fontColor($r('app.color.ds_text_primary'))
              .onClick(() => {
                this.playingUri = '';
                this.playingTitle = '';
              })
          }
          .width('100%')
          Video({ src: this.playingUri })
            .width('100%')
            .height(240)
            .controls(true)
            .autoPlay(true)
            .objectFit(ImageFit.Contain)
            .backgroundColor(Color.Black)
          Text('正在播放沙箱文件')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_disabled'))
            .width('100%')
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 64, bottom: 16 })
        .backgroundColor($r('app.color.ds_scrim'))
      }

      if (this.collectionOpen) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(this.collectionTitle)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
                .width('100%')
                .maxLines(2)
              Text(this.collectionSummaryText())
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
            }
            .layoutWeight(1)
            Button('关闭')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.collectionOpen = false;
                this.collectionPosts = null;
                this.collectionSource = '';
                this.collectionKey = '';
                this.collectionNote = '';
                this.collectionLoading = false;
              })
          }
          .width('100%')
          List({ space: 8 }) {
            ForEach(this.collectionEntries, (entry: CollectionEntry, idx: number) => {
              ListItem() {
                Row({ space: 8 }) {
                  Column({ space: 3 }) {
                    Text((idx + 1) + '. ' + (entry.title ?? '未命名') +
                      ((idx === this.collectionCurrent) ? '（当前）' : ''))
                      .fontSize(13)
                      .fontColor($r('app.color.ds_text_primary'))
                      .width('100%')
                      .maxLines(2)
                    Text((entry.duration ?? 0) > 0 ? this.formatDuration(entry.duration ?? 0) : '时长未知')
                      .fontSize(11)
                      .fontColor($r('app.color.ds_text_muted'))
                      .width('100%')
                  }
                  .layoutWeight(1)
                  Button('解析')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor($r('app.color.ds_button'))
                    .fontColor($r('app.color.ds_on_primary'))
                    .onClick(() => {
                      this.pickCollectionEntry(entry);
                    })
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor($r('app.color.ds_card_bg'))
              }
            }, (entry: CollectionEntry, idx: number) => (entry.url ?? '') + idx)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          if (this.collectionNote.length > 0) {
            Text(this.collectionNote)
              .fontSize(12)
              .fontColor($r('app.color.ds_text_tertiary'))
              .width('100%')
          }
          if (this.collectionPosts !== null && (this.collectionPosts.next ?? 0) > 0 &&
            this.collectionKey.length > 0 && this.collectionSource.length > 0) {
            Button(this.collectionLoading ? '正在加载更多…' : '加载更多')
              .height(40)
              .fontSize(13)
              .width('100%')
              .backgroundColor(this.collectionLoading ? $r('app.color.ds_disabled_bg') : $r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .enabled(!this.collectionLoading)
              .onClick(() => {
                this.loadMorePlaylist();
              })
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 64, bottom: 16 })
        .backgroundColor($r('app.color.ds_page_bg'))
      }
    }
    .width('100%')
    .height('100%')
  }
}
