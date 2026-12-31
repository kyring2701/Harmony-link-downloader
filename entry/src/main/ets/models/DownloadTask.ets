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
  /** 因网络策略由系统暂停；仅此类任务在恢复 Wi-Fi 后自动继续。 */
  autoPaused?: boolean;
  pauseReason?: string;
  resumable: boolean;
  sourceUrl: string;
  parseKey: string;
  optionIndex: number;
  optionTag: string;
  choice: string;
  /** 图文帖选图（逗号分隔的 1 基序号；空 = 全部）。 */
  pick?: string;
  /** 已完成产物的显式角色与图集序号，重启后仍能区分多图与音视频配对。 */
  artifactGallery?: boolean;
  galleryNumbers?: number[];
  galleryCount?: number;
  imageCount?: number;
  artifactExt?: string;
  /** 入队时记录的下载偏好：恢复/重新解析时沿用，不因之后修改全局开关而漂移。 */
  wantSubs?: boolean;
  /** 稳定作品标识与元数据：重新解析后核对仍是原视频，禁止静默换成其它视频。 */
  videoKey?: string;
  platform?: string;
  uploader?: string;
  duration?: number;
  outDir: string;
  /** 任务是否需要重新登录（统一任务边界用；由错误/状态推断时可不填）。 */
  needsLogin?: boolean;
  /** 恢复方式：token=原版真实续传核验，reparse=重新解析降级，fresh=新下载。 */
  resumeMode?: string;
  /** 原版恢复凭据（仅本机应用私有任务记录，不显示、不写日志）。 */
  resumeToken: string;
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
  resumeMode?: string;
  resumeToken?: string;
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
