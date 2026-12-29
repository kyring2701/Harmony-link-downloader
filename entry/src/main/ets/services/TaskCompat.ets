import { PanTaskView, PanOutputFile } from '../models/PanModels';
import { DownloadTaskState } from '../models/DownloadTask';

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
  state: DownloadTaskState;
  status: string;
  progress: number;
  files: TaskFileRef[];
  error: string;
  needsLogin: boolean;
  retryAt: number;
  retryable: boolean;
  mediaFormat: string;
  warnings: string[];
}

export interface PanTaskNormalizeResult {
  valid: boolean;
  errors: string[];
  task: PanTaskView | null;
  boundary: TaskBoundary | null;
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
    state: mapGoTaskState(status),
    status: status,
    progress: progress,
    files: files,
    error: raw.error,
    needsLogin: needsLogin,
    retryAt: raw.retryAt,
    retryable: retryable,
    mediaFormat: mediaFormat,
    warnings: warnings
  };
  return { valid: true, errors: [], task: raw, boundary: boundary };
}
