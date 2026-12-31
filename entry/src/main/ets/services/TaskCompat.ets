import { PanTaskView, PanOutputFile } from '../models/PanModels';
import { DownloadTask, DownloadTaskState } from '../models/DownloadTask';

/** 统一任务文件引用；只在服务边界由真实返回字段转换，不猜别名。 */
export interface TaskFileRef {
  path: string;
  name: string;
  size: number;
}

/** 统一任务边界视图：Python 旧记录 / Go 任务都归一到 DownloadTask 状态枚举。 */
export interface TaskBoundary {
  id: string;
  engine: string;
  taskType: string;
  state: DownloadTaskState;
  status: string;
  progress: number;
  totalBytes: number;
  completedBytes: number;
  speedBps: number;
  files: TaskFileRef[];
  outputs: string[];
  error: string;
  needsLogin: boolean;
  retryAt: number;
  retryable: boolean;
  actions: string[];
  mediaFormat: string;
  warnings: string[];
}

export interface PanTaskNormalizeResult {
  valid: boolean;
  errors: string[];
  task: PanTaskView | null;
  boundary: TaskBoundary | null;
}

export interface TaskNormalizeResult {
  valid: boolean;
  errors: string[];
  boundary: TaskBoundary | null;
}

export interface PythonTaskSubRef {
  path?: string;
}

/** 与 DownloadTask 兼容的最小 Python 任务视图（避免服务层反向依赖 store）。 */
export interface PythonTaskLike {
  id?: string;
  title?: string;
  state?: string;
  status?: string;
  contentType?: string;
  path?: string;
  exportPath?: string;
  downloadedBytes?: number;
  totalBytes?: number;
  progress?: number;
  speedBps?: number;
  error?: string;
  resumable?: boolean;
  sourceUrl?: string;
  needsLogin?: boolean;
  subs?: PythonTaskSubRef[];
}

/** 统一任务可执行操作（只列出服务层真实能执行的动作，不暴露未实现入口）。 */
export function taskActionsFor(engine: string, state: DownloadTaskState, needsLogin: boolean,
  retryable: boolean, resumable: boolean): string[] {
  if (state === DownloadTaskState.Queued || state === DownloadTaskState.Downloading ||
    state === DownloadTaskState.Resolving || state === DownloadTaskState.Merging ||
    state === DownloadTaskState.Exporting) {
    return engine === 'go' ? ['pause', 'cancel'] : ['pause', 'cancel'];
  }
  if (state === DownloadTaskState.Paused) {
    return resumable ? ['resume', 'cancel'] : ['cancel'];
  }
  if (state === DownloadTaskState.Failed || state === DownloadTaskState.Cancelled) {
    return retryable ? ['retry'] : [];
  }
  if (state === DownloadTaskState.Completed) {
    return ['open', 'export'];
  }
  return resumable && !needsLogin ? ['resume'] : [];
}

/** Python TaskRec 旧字段（state/status 文本）到统一状态；规则与原 DownloadStore 一致。 */
export function mapPythonTaskState(value: string | undefined, status: string): DownloadTaskState {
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

/** Go 任务状态（queue/types.go 证据）到统一状态；未知值保守映射 Created 并给出 warning。 */
export function mapGoTaskState(status: string): DownloadTaskState {
  switch (status) {
    case 'queued':
      return DownloadTaskState.Queued;
    case 'running':
      return DownloadTaskState.Downloading;
    case 'paused':
      return DownloadTaskState.Paused;
    case 'completed':
      return DownloadTaskState.Completed;
    case 'failed':
      return DownloadTaskState.Failed;
    case 'cancelled':
    case 'canceled':
      return DownloadTaskState.Cancelled;
    default:
      return DownloadTaskState.Created;
  }
}

export function mediaFormatOfFile(path: string): string {
  const slash = path.lastIndexOf('/');
  const base = slash >= 0 ? path.substring(slash + 1) : path;
  const dot = base.lastIndexOf('.');
  if (dot < 0 || dot === base.length - 1) {
    return '';
  }
  return base.substring(dot + 1).toLowerCase();
}

function safeString(value: string | undefined): string {
  return typeof value === 'string' ? value : '';
}

function safeNumber(value: number | undefined): number {
  return typeof value === 'number' && isFinite(value) ? value : 0;
}


/** Go 任务终态（含旧拼写 canceled）：迟到进度/暂停事件不得覆盖。 */
export function isTerminalGoStatus(status: string): boolean {
  return status === 'completed' || status === 'failed' || status === 'cancelled' || status === 'canceled';
}

/** Go 进度事件是否仍应被接受；未知状态保守允许更新，但不改变终态数据。 */
export function shouldAcceptGoProgress(status: string): boolean {
  return !isTerminalGoStatus(status);
}

/**
 * Go tasks 事件 / listTasks 返回在进入 PanService 地图前的统一转换：
 * 必需字段缺失或类型变化明确报错；缺失可选字段补安全默认值；未知可选字段保留忽略。
 */
export function normalizePanTask(raw: PanTaskView | null): PanTaskNormalizeResult {
  const errors: string[] = [];
  if (raw === null || raw === undefined) {
    return { valid: false, errors: ['任务为空'], task: null, boundary: null };
  }
  if (typeof raw.id !== 'string' || raw.id.length === 0) {
    errors.push('缺少必需字段: id');
  }
  if (typeof raw.provider !== 'string') {
    errors.push('缺少必需字段或类型错误: provider');
  }
  if (typeof raw.name !== 'string') {
    errors.push('缺少必需字段或类型错误: name');
  }
  if (typeof raw.status !== 'string' || raw.status.length === 0) {
    errors.push('缺少必需字段: status');
  }
  if (errors.length > 0) {
    return { valid: false, errors: errors, task: null, boundary: null };
  }
  const warnings: string[] = [];
  let status = raw.status;
  if (status === 'canceled') {
    status = 'cancelled';
  }
  const known = status === 'queued' || status === 'running' || status === 'paused' ||
    status === 'completed' || status === 'failed' || status === 'cancelled';
  if (!known) {
    warnings.push('未知任务状态: ' + status);
  }
  // 必需字段 id/provider/name/status 已校验字符串；数值/文本可选字段补默认值。
  raw.status = status;
  raw.saveDir = safeString(raw.saveDir);
  raw.filePath = safeString(raw.filePath);
  raw.phase = safeString(raw.phase);
  raw.error = safeString(raw.error);
  raw.verified = safeString(raw.verified);
  raw.size = safeNumber(raw.size);
  raw.downloaded = safeNumber(raw.downloaded);
  raw.speed = safeNumber(raw.speed);
  raw.eta = safeNumber(raw.eta);
  raw.conns = safeNumber(raw.conns);
  raw.createdAt = safeNumber(raw.createdAt);
  raw.finishedAt = safeNumber(raw.finishedAt);
  raw.retryAt = safeNumber(raw.retryAt);
  raw.pauseReason = raw.pauseReason === 'network' || raw.pauseReason === 'user' ? raw.pauseReason : '';
  const rawTrackers = raw.trackers;
  const trackers: string[] = [];
  if (Array.isArray(rawTrackers)) {
    for (let i = 0; i < rawTrackers.length; i++) {
      const tr = rawTrackers[i];
      if (typeof tr === 'string' && tr.length > 0 && trackers.indexOf(tr) < 0) {
        trackers.push(tr);
      }
    }
  }
  raw.trackers = trackers;
  const rawOutputs = raw.outputs;
  const outputs: PanOutputFile[] = [];
  if (Array.isArray(rawOutputs)) {
    for (let i = 0; i < rawOutputs.length; i++) {
      const f = rawOutputs[i];
      if (f !== null && f !== undefined && typeof f.relative === 'string') {
        outputs.push({
          relative: f.relative,
          id: safeString(f.id),
          size: safeNumber(f.size),
          modified: f.modified
        });
      }
    }
  }
  raw.outputs = outputs;

  let downloaded = raw.downloaded;
  let size = raw.size;
  if (downloaded < 0) {
    downloaded = 0;
    raw.downloaded = 0;
  }
  if (size < 0) {
    size = 0;
    raw.size = 0;
  }
  let progress = 0;
  if (status === 'completed') {
    progress = 100;
  } else if (size > 0) {
    progress = Math.min(100, Math.max(0, downloaded * 100 / size));
  }
  const files: TaskFileRef[] = [];
  for (let i = 0; i < outputs.length; i++) {
    const rel = outputs[i].relative;
    const slash = rel.lastIndexOf('/');
    files.push({ path: rel, name: slash >= 0 ? rel.substring(slash + 1) : rel, size: outputs[i].size });
  }
  if (files.length === 0 && raw.filePath.length > 0) {
    const slash = raw.filePath.lastIndexOf('/');
    files.push({
      path: raw.filePath,
      name: slash >= 0 ? raw.filePath.substring(slash + 1) : raw.filePath,
      size: raw.size
    });
  }
  const needsLogin = raw.needLogin === true || raw.code === 'login_expired' || raw.code === 'session_expired';
  const retryable = status === 'failed' && !needsLogin;
  let mediaFormat = '';
  if (files.length > 0) {
    mediaFormat = mediaFormatOfFile(files[0].path);
  }
  if (mediaFormat.length === 0 && raw.filePath.length > 0) {
    mediaFormat = mediaFormatOfFile(raw.filePath);
  }
  const boundary: TaskBoundary = {
    id: raw.id,
    engine: 'go',
    taskType: raw.provider,
    state: mapGoTaskState(status),
    status: status,
    progress: progress,
    totalBytes: size,
    completedBytes: downloaded,
    speedBps: raw.speed,
    files: files,
    outputs: files.map((f: TaskFileRef) => f.path),
    error: raw.error,
    needsLogin: needsLogin,
    retryAt: raw.retryAt,
    retryable: retryable,
    actions: taskActionsFor('go', mapGoTaskState(status), needsLogin, retryable, status === 'paused' || status === 'failed'),
    mediaFormat: mediaFormat,
    warnings: warnings
  };
  return { valid: true, errors: [], task: raw, boundary: boundary };
}

/** Python/系统任务记录（任务页 DownloadTask）→ 同一对外任务边界。 */
export function normalizePythonTaskView(raw: DownloadTask | PythonTaskLike | null | undefined): TaskNormalizeResult {
  if (raw === null || raw === undefined) {
    return { valid: false, errors: ['任务为空'], boundary: null };
  }
  const errors: string[] = [];
  if (typeof raw.id !== 'string' || raw.id.length === 0) {
    errors.push('缺少必需字段: id');
  }
  if (raw.state !== undefined && typeof raw.state !== 'string') {
    errors.push('任务状态类型错误: state');
  }
  if (raw.status !== undefined && typeof raw.status !== 'string') {
    errors.push('任务状态类型错误: status');
  }
  if (errors.length > 0) {
    return { valid: false, errors: errors, boundary: null };
  }
  const stateText = typeof raw.state === 'string' ? raw.state : '';
  const statusText = typeof raw.status === 'string' ? raw.status : '';
  const state = mapPythonTaskState(stateText, statusText);
  const total = typeof raw.totalBytes === 'number' && isFinite(raw.totalBytes) ? Math.max(0, raw.totalBytes) : 0;
  const done = typeof raw.downloadedBytes === 'number' && isFinite(raw.downloadedBytes) ? Math.max(0, raw.downloadedBytes) : 0;
  const speed = typeof raw.speedBps === 'number' && isFinite(raw.speedBps) ? Math.max(0, raw.speedBps) : 0;
  const progress = total > 0 ? Math.min(100, Math.max(0, typeof raw.progress === 'number' && isFinite(raw.progress) ? raw.progress : done * 100 / total)) :
    (state === DownloadTaskState.Completed ? 100 : (typeof raw.progress === 'number' && isFinite(raw.progress) ? Math.max(0, Math.min(99.9, raw.progress)) : 0));
  const outputs: string[] = [];
  const files: TaskFileRef[] = [];
  if (typeof raw.path === 'string' && raw.path.length > 0) {
    outputs.push(raw.path);
    const slash = raw.path.lastIndexOf('/');
    files.push({ path: raw.path, name: slash >= 0 ? raw.path.substring(slash + 1) : raw.path, size: total });
  }
  if (typeof raw.exportPath === 'string' && raw.exportPath.length > 0) {
    outputs.push(raw.exportPath);
  }
  const subs = raw.subs ?? [];
  for (let i = 0; i < subs.length; i++) {
    const p = subs[i]?.path;
    if (typeof p === 'string' && p.length > 0) {
      const slash = p.lastIndexOf('/');
      files.push({ path: p, name: slash >= 0 ? p.substring(slash + 1) : p, size: 0 });
    }
  }
  const needsLogin = raw.needsLogin === true || statusText.indexOf('登录') >= 0 || (raw.error ?? '').indexOf('登录') >= 0;
  const resumable = raw.resumable !== false && typeof raw.sourceUrl === 'string' && raw.sourceUrl.length > 0;
  const retryable = (state === DownloadTaskState.Failed || state === DownloadTaskState.Cancelled) && resumable && !needsLogin;
  const mediaFormat = files.length > 0 ? mediaFormatOfFile(files[0].path) :
    (typeof raw.path === 'string' ? mediaFormatOfFile(raw.path) : '');
  const title = typeof raw.title === 'string' && raw.title.length > 0 ? raw.title : raw.id as string;
  const boundary: TaskBoundary = {
    id: raw.id as string,
    engine: 'python',
    taskType: typeof raw.contentType === 'string' && raw.contentType.length > 0 ? raw.contentType : 'video',
    state: state,
    status: statusText.length > 0 ? statusText : title,
    progress: progress,
    totalBytes: total,
    completedBytes: done,
    speedBps: speed,
    files: files,
    outputs: outputs,
    error: typeof raw.error === 'string' ? raw.error : '',
    needsLogin: needsLogin,
    retryAt: 0,
    retryable: retryable,
    actions: taskActionsFor('python', state, needsLogin, retryable, resumable),
    mediaFormat: mediaFormat,
    warnings: []
  };
  return { valid: true, errors: [], boundary: boundary };
}
