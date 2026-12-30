import { DownloadTask } from '../../models/DownloadTask';

/**
 * 任务行可观察包装：ForEach 必须用稳定任务 ID 作为 key，
 * 因此不能再靠“进度/状态变化 -> key 变化”触发重建；改为由服务更新
 * row.task 引用，@ObjectLink 子组件据此精确刷新，同时不重放入场动画。
 */
@Observed
export class TaskRow {
  id: string;
  task: DownloadTask;
  index: number;

  constructor(task: DownloadTask, index: number) {
    this.id = task.id;
    this.task = task;
    this.index = index;
  }
}
