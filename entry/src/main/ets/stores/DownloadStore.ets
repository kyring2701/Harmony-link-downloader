import { SubFile } from '../models/AppModels';
import {
  DownloadTask,
  DownloadTaskPatch,
  DownloadTaskSource,
  DownloadTaskState
} from '../models/DownloadTask';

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
  error?: string;
  tempFiles?: string[];
  createdAt?: number;
  completedAt?: number;
  paused?: boolean;
  resumable?: boolean;
  sourceUrl?: string;
  parseKey?: string;
  optionIndex?: number;
  optionTag?: string;
  choice?: string;
  outDir?: string;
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

function parseState(value: string | undefined, status: string): DownloadTaskState {
  switch (value) {
    case 'created':
      return DownloadTaskState.Created;
    case 'resolving':
      return DownloadTaskState.Resolving;
    case 'queued':
      return DownloadTaskState.Queued;
    case 'downloading':
      return DownloadTaskState.Downloading;
    case 'paused':
      return DownloadTaskState.Paused;
    case 'merging':
      return DownloadTaskState.Merging;
    case 'exporting':
      return DownloadTaskState.Exporting;
    case 'completed':
      return DownloadTaskState.Completed;
    case 'failed':
      return DownloadTaskState.Failed;
    case 'cancelled':
      return DownloadTaskState.Cancelled;
    default:
      break;
  }
  if (status.indexOf('取消') >= 0) {
    return DownloadTaskState.Cancelled;
  }
  if (status.indexOf('失败') >= 0 || status.indexOf('异常') >= 0) {
    return DownloadTaskState.Failed;
  }
  if (status.indexOf('下载中') >= 0 || status.indexOf('下载') === 0) {
    return DownloadTaskState.Downloading;
  }
  return DownloadTaskState.Completed;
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
    error: raw.error ?? '',
    tempFiles: raw.tempFiles ?? [],
    createdAt: raw.createdAt ?? time,
    completedAt: raw.completedAt ?? (state === DownloadTaskState.Completed || state === DownloadTaskState.Failed ||
      state === DownloadTaskState.Cancelled ? time : 0),
    paused: raw.paused ?? false,
    resumable: raw.resumable ?? false,
    sourceUrl: raw.sourceUrl ?? '',
    parseKey: raw.parseKey ?? '',
    optionIndex: raw.optionIndex ?? 0,
    optionTag: raw.optionTag ?? '',
    choice: raw.choice ?? '',
    outDir: raw.outDir ?? ''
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
    error: patch.error ?? task.error,
    tempFiles: patch.tempFiles ?? task.tempFiles,
    createdAt: task.createdAt,
    completedAt: patch.completedAt ?? task.completedAt,
    paused: patch.paused ?? task.paused,
    resumable: patch.resumable ?? task.resumable,
    sourceUrl: patch.sourceUrl ?? task.sourceUrl,
    parseKey: patch.parseKey ?? task.parseKey,
    optionIndex: patch.optionIndex ?? task.optionIndex,
    optionTag: patch.optionTag ?? task.optionTag,
    choice: patch.choice ?? task.choice,
    outDir: patch.outDir ?? task.outDir
  };
}

/**
 * 任务持久化存储（纯内存 + JSON 序列化，不依赖页面生命周期）。
 * 列表按最新在前排序，最多保留 100 条；更新返回新对象以便 ArkUI 感知状态变化。
 */
export class DownloadStore {
  private tasks: DownloadTask[] = [];

  load(text: string): DownloadTask[] {
    if (text.length === 0) {
      this.tasks = [];
      return [];
    }
    try {
      const raw = JSON.parse(text) as RawTask[];
      const list: DownloadTask[] = [];
      if (Array.isArray(raw)) {
        for (let i = 0; i < raw.length; i++) {
          list.push(normalize(raw[i], i));
        }
      }
      this.tasks = list;
    } catch (e) {
      this.tasks = [];
    }
    return this.list();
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
      this.tasks.pop();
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
   * 进程重启后，上次未结束的任务已没有执行者；显式标记失败，
   * 避免任务列表永久显示“下载中/排队中”。返回是否有记录被修改。
   */
  markInterrupted(message: string): boolean {
    let changed = false;
    const now = Date.now();
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (t.state !== DownloadTaskState.Completed && t.state !== DownloadTaskState.Failed &&
        t.state !== DownloadTaskState.Cancelled && t.state !== DownloadTaskState.Paused) {
        this.tasks.splice(i, 1, applyPatch(t, {
          state: DownloadTaskState.Failed,
          status: '已中断（应用重启）',
          error: message,
          speedBps: 0,
          resumable: t.sourceUrl.length > 0,
          completedAt: now
        }));
        changed = true;
      }
    }
    return changed;
  }

  serialize(): string {
    return JSON.stringify(this.tasks);
  }
}
