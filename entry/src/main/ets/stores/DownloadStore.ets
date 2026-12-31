import { SubFile } from '../models/AppModels';
import {
  DownloadTask,
  DownloadTaskPatch,
  DownloadTaskSource,
  DownloadTaskState,
  isTerminalState
} from '../models/DownloadTask';
import { mapPythonTaskState } from '../services/TaskCompat';

interface RawTask {
  title?: string;
  path?: string;
  status?: string;
  time?: number;
  subs?: SubFile[];
  id?: string;
  source?: string;
  state?: string;
  contentType?: string;
  filename?: string;
  downloadedBytes?: number;
  totalBytes?: number;
  progress?: number;
  speedBps?: number;
  savePath?: string;
  exportPath?: string;
  error?: string;
  tempFiles?: string[];
  createdAt?: number;
  completedAt?: number;
  paused?: boolean;
  autoPaused?: boolean;
  pauseReason?: string;
  resumable?: boolean;
  sourceUrl?: string;
  parseKey?: string;
  optionIndex?: number;
  optionTag?: string;
  choice?: string;
  pick?: string;
  artifactGallery?: boolean;
  galleryNumbers?: number[];
  galleryCount?: number;
  imageCount?: number;
  artifactExt?: string;
  wantSubs?: boolean;
  videoKey?: string;
  platform?: string;
  uploader?: string;
  duration?: number;
  outDir?: string;
  resumeToken?: string;
  resumeMode?: string;
}

function firstPath(path: string): string {
  const lines = path.split('\n');
  for (let i = 0; i < lines.length; i++) {
    if (lines[i].length > 0) {
      return lines[i];
    }
  }
  return '';
}

function baseName(path: string): string {
  const p = firstPath(path);
  const slash = p.lastIndexOf('/');
  return slash >= 0 ? p.substring(slash + 1) : p;
}

export const DOWNLOAD_STORE_SCHEMA_VERSION: number = 2;

interface StoreEnvelope {
  schemaVersion?: number;
  tasks?: RawTask[];
}

function parseState(value: string | undefined, status: string): DownloadTaskState {
  return mapPythonTaskState(value, status);
}

function parseSource(value: string | undefined): DownloadTaskSource {
  if (value === 'go') {
    return DownloadTaskSource.Go;
  }
  if (value === 'system') {
    return DownloadTaskSource.System;
  }
  return DownloadTaskSource.Python;
}

/** 将旧版 tasks.json 记录补齐为统一下载任务结构。 */
function normalize(raw: RawTask, index: number): DownloadTask {
  const path = raw.path ?? '';
  const status = raw.status ?? '';
  const time = raw.time ?? 0;
  const state = parseState(raw.state, status);
  const savePath = (raw.savePath && raw.savePath.length > 0) ? raw.savePath : firstPath(path);
  const done = raw.downloadedBytes ?? 0;
  const total = raw.totalBytes ?? 0;
  const progress = raw.progress ?? (state === DownloadTaskState.Completed ? 100 :
    (total > 0 ? Math.min(100, Math.floor(done * 100 / total)) : 0));
  return {
    id: (raw.id && raw.id.length > 0) ? raw.id : ('legacy-' + time.toString() + '-' + index.toString()),
    source: parseSource(raw.source),
    state: state,
    title: raw.title ?? '未命名',
    path: path,
    status: status,
    time: time,
    subs: raw.subs ?? [],
    contentType: raw.contentType ?? 'video',
    filename: (raw.filename && raw.filename.length > 0) ? raw.filename : baseName(path),
    downloadedBytes: done,
    totalBytes: total,
    progress: progress,
    speedBps: raw.speedBps ?? 0,
    savePath: savePath,
    exportPath: raw.exportPath ?? '',
    error: raw.error ?? '',
    tempFiles: raw.tempFiles ?? [],
    createdAt: raw.createdAt ?? time,
    completedAt: raw.completedAt ?? (state === DownloadTaskState.Completed || state === DownloadTaskState.Failed ||
      state === DownloadTaskState.Cancelled ? time : 0),
    paused: raw.paused ?? false,
    autoPaused: raw.autoPaused ?? false,
    pauseReason: raw.pauseReason === 'network' || raw.pauseReason === 'user' ? raw.pauseReason : '',
    resumable: raw.resumable ?? false,
    sourceUrl: raw.sourceUrl ?? '',
    parseKey: raw.parseKey ?? '',
    optionIndex: raw.optionIndex ?? 0,
    optionTag: raw.optionTag ?? '',
    choice: raw.choice ?? '',
    pick: raw.pick ?? '',
    artifactGallery: raw.artifactGallery ?? false,
    galleryNumbers: raw.galleryNumbers ?? [],
    galleryCount: raw.galleryCount ?? 0,
    imageCount: raw.imageCount ?? 0,
    artifactExt: raw.artifactExt ?? '',
    wantSubs: raw.wantSubs,
    videoKey: raw.videoKey ?? '',
    platform: raw.platform ?? '',
    uploader: raw.uploader ?? '',
    duration: raw.duration ?? 0,
    outDir: raw.outDir ?? '',
    resumeToken: raw.resumeToken ?? '',
    resumeMode: raw.resumeMode ?? ''
  };
}

function applyPatch(task: DownloadTask, patch: DownloadTaskPatch): DownloadTask {
  return {
    id: task.id,
    source: task.source,
    state: patch.state ?? task.state,
    title: patch.title ?? task.title,
    path: patch.path ?? task.path,
    status: patch.status ?? task.status,
    time: patch.time ?? task.time,
    subs: patch.subs ?? task.subs,
    contentType: patch.contentType ?? task.contentType,
    filename: patch.filename ?? task.filename,
    downloadedBytes: patch.downloadedBytes ?? task.downloadedBytes,
    totalBytes: patch.totalBytes ?? task.totalBytes,
    progress: patch.progress ?? task.progress,
    speedBps: patch.speedBps ?? task.speedBps,
    savePath: patch.savePath ?? task.savePath,
    exportPath: patch.exportPath ?? task.exportPath ?? '',
    error: patch.error ?? task.error,
    tempFiles: patch.tempFiles ?? task.tempFiles,
    createdAt: task.createdAt,
    completedAt: patch.completedAt ?? task.completedAt,
    paused: patch.paused ?? task.paused,
    autoPaused: patch.autoPaused ?? task.autoPaused ?? false,
    pauseReason: patch.pauseReason ?? task.pauseReason ?? '',
    resumable: patch.resumable ?? task.resumable,
    sourceUrl: patch.sourceUrl ?? task.sourceUrl,
    parseKey: patch.parseKey ?? task.parseKey,
    optionIndex: patch.optionIndex ?? task.optionIndex,
    optionTag: patch.optionTag ?? task.optionTag,
    choice: patch.choice ?? task.choice,
    pick: patch.pick ?? task.pick ?? '',
    artifactGallery: patch.artifactGallery ?? task.artifactGallery ?? false,
    galleryNumbers: patch.galleryNumbers ?? task.galleryNumbers ?? [],
    galleryCount: patch.galleryCount ?? task.galleryCount ?? 0,
    imageCount: patch.imageCount ?? task.imageCount ?? 0,
    artifactExt: patch.artifactExt ?? task.artifactExt ?? '',
    wantSubs: patch.wantSubs ?? task.wantSubs,
    videoKey: patch.videoKey ?? task.videoKey ?? '',
    platform: patch.platform ?? task.platform ?? '',
    uploader: patch.uploader ?? task.uploader ?? '',
    duration: patch.duration ?? task.duration ?? 0,
    outDir: patch.outDir ?? task.outDir,
    resumeToken: patch.resumeToken ?? task.resumeToken ?? '',
    resumeMode: patch.resumeMode ?? task.resumeMode ?? ''
  };
}

/**
 * 任务持久化存储（纯内存 + JSON 序列化，不依赖页面生命周期）。
 * 列表按最新在前排序，最多保留 100 条；更新返回新对象以便 ArkUI 感知状态变化。
 */
export class DownloadStore {
  private tasks: DownloadTask[] = [];
  /** 未知较新版本或解析失败时的原始文本；serialize 原样返回，绝不覆盖。 */
  private preservedText: string = '';
  private migratedFrom: number = DOWNLOAD_STORE_SCHEMA_VERSION;

  /**
   * 兼容旧版 tasks.json 数组与 schemaVersion 包装；迁移幂等。
   * 未知较新版本 / 解析失败保留原文，返回空列表供 UI 安全展示。
   */
  load(text: string): DownloadTask[] {
    this.preservedText = '';
    this.migratedFrom = DOWNLOAD_STORE_SCHEMA_VERSION;
    this.tasks = [];
    if (text.length === 0) {
      return [];
    }
    try {
      const parsed = JSON.parse(text) as Object;
      if (Array.isArray(parsed)) {
        const raw = parsed as RawTask[];
        for (let i = 0; i < raw.length; i++) {
          this.tasks.push(normalize(raw[i], i));
        }
        this.migratedFrom = 1;
        return this.list();
      }
      const env = parsed as StoreEnvelope;
      const ver = env.schemaVersion;
      if (typeof ver !== 'number' || ver > DOWNLOAD_STORE_SCHEMA_VERSION || !Array.isArray(env.tasks)) {
        this.preservedText = text;
        return [];
      }
      const rows = env.tasks as RawTask[];
      for (let i = 0; i < rows.length; i++) {
        this.tasks.push(normalize(rows[i], i));
      }
      this.migratedFrom = ver;
      return this.list();
    } catch (e) {
      this.preservedText = text;
      return [];
    }
  }

  /** 幂等迁移入口：返回规范文本；不改变当前内存列表。未知较新版本原样返回。 */
  migrate(text: string): string {
    const oldTasks = this.tasks;
    const oldPreserved = this.preservedText;
    const oldFrom = this.migratedFrom;
    this.load(text);
    const out = this.serialize();
    this.tasks = oldTasks;
    this.preservedText = oldPreserved;
    this.migratedFrom = oldFrom;
    return out;
  }

  isPreservingUnknownData(): boolean {
    return this.preservedText.length > 0;
  }

  migrationSourceVersion(): number {
    return this.migratedFrom;
  }

  list(): DownloadTask[] {
    return this.tasks.slice();
  }

  recent(limit: number): DownloadTask[] {
    return this.tasks.slice(0, limit);
  }

  count(): number {
    return this.tasks.length;
  }

  get(id: string): DownloadTask | null {
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].id === id) {
        return this.tasks[i];
      }
    }
    return null;
  }

  add(task: DownloadTask): void {
    this.tasks.unshift(task);
    while (this.tasks.length > 100) {
      // 只淘汰最旧的历史终态任务；活跃、暂停、排队和可恢复任务永不因上限被删。
      let victim = -1;
      for (let i = this.tasks.length - 1; i >= 0; i--) {
        const t = this.tasks[i];
        if (t.id === task.id) {
          continue;
        }
        if (isTerminalState(t.state) && !t.resumable && !t.paused) {
          victim = i;
          break;
        }
      }
      if (victim < 0) {
        break;
      }
      this.tasks.splice(victim, 1);
    }
  }

  update(id: string, patch: DownloadTaskPatch): DownloadTask | null {
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].id === id) {
        const next = applyPatch(this.tasks[i], patch);
        this.tasks.splice(i, 1, next);
        return next;
      }
    }
    return null;
  }

  removeAt(index: number): void {
    if (index >= 0 && index < this.tasks.length) {
      this.tasks.splice(index, 1);
    }
  }

  clear(): void {
    this.tasks = [];
  }

  /**
   * 进程重启后恢复任务状态：排队任务保持原状态与顺序（由 DownloadService
   * 重新调度），暂停任务保持暂停；只有确实没有执行者的进行中任务标记为
   * 可恢复的中断失败。返回是否有记录被修改。
   */
  markInterrupted(message: string): boolean {
    let changed = false;
    const now = Date.now();
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (t.state === DownloadTaskState.Queued || t.state === DownloadTaskState.Paused ||
        isTerminalState(t.state)) {
        continue;
      }
      this.tasks.splice(i, 1, applyPatch(t, {
        state: DownloadTaskState.Failed,
        status: '已中断（应用重启）',
        error: message,
        speedBps: 0,
        paused: false,
        resumable: t.sourceUrl.length > 0,
        completedAt: now
      }));
      changed = true;
    }
    return changed;
  }

  serialize(): string {
    if (this.preservedText.length > 0) {
      return this.preservedText;
    }
    const env: StoreEnvelope = {
      schemaVersion: DOWNLOAD_STORE_SCHEMA_VERSION,
      tasks: JSON.parse(JSON.stringify(this.tasks)) as RawTask[]
    };
    return JSON.stringify(env);
  }
}
