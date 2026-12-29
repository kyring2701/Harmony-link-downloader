import { SubFile, TaskRec } from './AppModels';

/** 统一下载任务状态；Python / Go / 系统下载器共用。 */
export enum DownloadTaskState {
  Created = 'created',
  Resolving = 'resolving',
  Queued = 'queued',
  Downloading = 'downloading',
  Paused = 'paused',
  Merging = 'merging',
  Exporting = 'exporting',
  Completed = 'completed',
  Failed = 'failed',
  Cancelled = 'cancelled'
}

export enum DownloadTaskSource {
  Python = 'python',
  Go = 'go',
  System = 'system'
}

/**
 * 统一任务模型。保留 TaskRec 的 title/path/status/time/subs 字段，
 * 兼容已有 tasks.json 与任务页面；其余字段为跨引擎统一接口。
 */
export interface DownloadTask extends TaskRec {
  id: string;
  source: DownloadTaskSource;
  state: DownloadTaskState;
  contentType: string;
  filename: string;
  downloadedBytes: number;
  totalBytes: number;
  progress: number;
  speedBps: number;
  savePath: string;
  exportPath?: string;
  error: string;
  tempFiles: string[];
  createdAt: number;
  completedAt: number;
  paused: boolean;
  resumable: boolean;
  sourceUrl: string;
  parseKey: string;
  optionIndex: number;
  optionTag: string;
  choice: string;
  outDir: string;
}

export interface DownloadTaskPatch {
  title?: string;
  path?: string;
  status?: string;
  time?: number;
  subs?: SubFile[];
  state?: DownloadTaskState;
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

export function taskStateLabel(state: DownloadTaskState): string {
  switch (state) {
    case DownloadTaskState.Created:
      return '已创建';
    case DownloadTaskState.Resolving:
      return '解析中';
    case DownloadTaskState.Queued:
      return '排队中';
    case DownloadTaskState.Downloading:
      return '下载中';
    case DownloadTaskState.Paused:
      return '已暂停';
    case DownloadTaskState.Merging:
      return '合流中';
    case DownloadTaskState.Exporting:
      return '导出中';
    case DownloadTaskState.Completed:
      return '已完成';
    case DownloadTaskState.Failed:
      return '失败';
    case DownloadTaskState.Cancelled:
      return '已取消';
    default:
      return '未知';
  }
}

export function isTerminalState(state: DownloadTaskState): boolean {
  return state === DownloadTaskState.Completed || state === DownloadTaskState.Failed ||
    state === DownloadTaskState.Cancelled;
}

/** 迟到进度事件是否仍可写入任务：终态与已暂停任务均不接受下载进度覆盖。 */
export function shouldAcceptDownloadProgress(state: DownloadTaskState): boolean {
  return !isTerminalState(state) && state !== DownloadTaskState.Paused;
}
