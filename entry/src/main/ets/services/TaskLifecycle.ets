import { DownloadTask, DownloadTaskState } from '../models/DownloadTask';

/**
 * 任务生命周期判定唯一入口，避免 UI 与服务层各自用 "state" 或
 * "activeTaskId" 单独推断导致状态撕裂。
 */
export function isRunningTaskState(state: DownloadTaskState): boolean {
  return state === DownloadTaskState.Created || state === DownloadTaskState.Resolving ||
    state === DownloadTaskState.Queued || state === DownloadTaskState.Downloading ||
    state === DownloadTaskState.Merging || state === DownloadTaskState.Exporting;
}

/** 任务卡是否应展示运行中操作；终态永远优先于可能迟到的 activeTaskId。 */
export function isTaskActivelyRunning(task: DownloadTask, activeTaskId: string, busy: boolean): boolean {
  return busy && activeTaskId === task.id && isRunningTaskState(task.state);
}

/** 活动中的下载需先暂停/取消；失败、取消、已完成以及已暂停记录允许直接移除。 */
export function canRemoveTaskRecord(task: DownloadTask, activeTaskId: string, busy: boolean): boolean {
  return !isTaskActivelyRunning(task, activeTaskId, busy);
}
