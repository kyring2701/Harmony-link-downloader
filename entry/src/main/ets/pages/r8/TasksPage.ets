import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { PanTaskView } from '../../models/PanModels';
import { panStatusLabel } from '../../services/PanService';
import { Capabilities } from '../../services/Capabilities';
import { Radius, Space, Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, isTaskActive } from '../../design/Format';
import { AppCard, EmptyState, PillTag, SectionTitle } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { FilterTabs, QButton } from '../../components/ui/Controls';
import { PageHeading } from '../../components/ui/SettingsWidgets';
import { TaskCard } from '../../components/ui/TaskCard';

interface TaskEntry {
  task: DownloadTask;
  index: number;
}

@Component
export struct TasksPage {
  @Prop tasks: DownloadTask[] = [];
  @Prop panTasks: PanTaskView[] = [];
  @Prop activeTaskId: string = '';
  @Prop busy: boolean = false;
  @Prop queued: number = 0;
  @Prop activeTitle: string = '';
  @Prop parsing: boolean = false;
  @Prop exportMessage: string = '';
  @Prop exportError: string = '';
  @Prop panStarting: boolean = false;
  @Prop glassEnabled: boolean = true;
  onOpenTask: (index: number) => void = (index: number) => {};
  onPause: () => void = () => {};
  onCancel: () => void = () => {};
  onPauseAll: () => void = () => {};
  onResumeAll: () => void = () => {};
  onClearTasks: () => void = () => {};
  onResumeTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onCancelQueuedTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onRemoveTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onOpenFile: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onShareTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onSaveAs: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onBatchPause: (ids: string[]) => void = (ids: string[]) => {};
  onBatchResume: (ids: string[]) => void = (ids: string[]) => {};
  onBatchRemove: (ids: string[]) => void = (ids: string[]) => {};
  onPanPause: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanResume: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanRemove: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanRetry: () => void = () => {};
  onPanClear: () => void = () => {};
  onOpenSpeed: () => void = () => {};
  onOpenPan: () => void = () => {};
  @State filterIndex: number = 0;
  @State selectMode: boolean = false;
  @State selectedIds: string[] = [];

  private entries(): TaskEntry[] {
    const out: TaskEntry[] = [];
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (this.matches(t)) {
        out.push({ task: t, index: i });
      }
    }
    return out;
  }

  private matches(t: DownloadTask): boolean {
    if (this.filterIndex === 0) {
      return t.state !== DownloadTaskState.Cancelled;
    }
    if (this.filterIndex === 1) {
      return isTaskActive(t.state) || t.state === DownloadTaskState.Queued;
    }
    if (this.filterIndex === 2) {
      return t.state === DownloadTaskState.Paused;
    }
    if (this.filterIndex === 3) {
      return t.state === DownloadTaskState.Completed;
    }
    if (this.filterIndex === 4) {
      return t.state === DownloadTaskState.Failed;
    }
    return true;
  }

  private activeCount(): number {
    let n = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (isTaskActive(this.tasks[i].state)) {
        n++;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        n++;
      }
    }
    return n;
  }

  private totalSpeed(): number {
    let bps = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].state === DownloadTaskState.Downloading) {
        bps += this.tasks[i].speedBps;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        bps += this.panTasks[i].speed;
      }
    }
    return bps;
  }

  private anyPaused(): boolean {
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].state === DownloadTaskState.Paused) {
        return true;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'paused') {
        return true;
      }
    }
    return false;
  }

  private isSelected(id: string): boolean {
    return this.selectedIds.indexOf(id) >= 0;
  }

  private toggleSelect(id: string): void {
    if (this.isSelected(id)) {
      this.selectedIds = this.selectedIds.filter((item: string) => item !== id);
    } else {
      this.selectedIds = [...this.selectedIds, id];
    }
  }

  private enterSelect(id: string): void {
    this.selectMode = true;
    if (!this.isSelected(id)) {
      this.selectedIds = [...this.selectedIds, id];
    }
  }

  private exitSelect(): void {
    this.selectMode = false;
    this.selectedIds = [];
  }

  private selectAllVisible(): void {
    const all: string[] = [];
    const list = this.entries();
    for (let i = 0; i < list.length; i++) {
      all.push(list[i].task.id);
    }
    this.selectedIds = all;
  }

  private removeSelected(): void {
    const ids = this.selectedIds;
    this.exitSelect();
    this.onBatchRemove(ids);
  }

  private panActiveText(t: PanTaskView): string {
    return t.status === 'running' && t.phase.length > 0 ? t.phase : panStatusLabel(t.status);
  }

  private panPercent(t: PanTaskView): number {
    if (t.status === 'completed') {
      return 100;
    }
    if (t.size <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(100, Math.floor(t.downloaded * 100 / t.size)));
  }

  private panMeta(t: PanTaskView): string {
    let text = formatBytes(t.downloaded);
    if (t.size > 0) {
      text += ' / ' + formatBytes(t.size);
    }
    if (t.speed > 0) {
      text += ' · ' + formatSpeed(t.speed);
    }
    if (t.eta > 0 && t.status === 'running') {
      text += ' · 剩余 ' + this.etaLabel(t.eta);
    }
    return text;
  }

  private etaLabel(sec: number): string {
    if (sec >= 3600) {
      return Math.floor(sec / 3600).toString() + ' 小时 ' + Math.floor(sec % 3600 / 60).toString() + ' 分';
    }
    if (sec >= 60) {
      return Math.floor(sec / 60).toString() + ' 分';
    }
    return sec.toString() + ' 秒';
  }

  @Builder
  summary() {
    AppCard({ radius: Radius.hero, pad: 16, glass: this.glassEnabled, elevated: true }) {
      Row() {
        Column({ space: 4 }) {
          Text('当前总速度')
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
          Text(formatSpeed(this.totalSpeed()).length > 0 ? formatSpeed(this.totalSpeed()) : '0 KB/s')
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Column({ space: 4 }) {
          Text(this.activeCount().toString() + ' 个活动中')
            .fontSize(Type.small)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_primary_text'))
          Text('队列 ' + this.queued.toString())
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      Row({ space: 8 }) {
        QButton({
          label: this.anyPaused() ? '全部继续' : '全部暂停',
          icon: this.anyPaused() ? 'play' : 'pause',
          compact: true,
          primary: true,
          disabled: this.tasks.length === 0 && this.panTasks.length === 0,
          onPress: () => {
            if (this.anyPaused()) {
              this.onResumeAll();
            } else {
              this.onPauseAll();
            }
          }
        })
        QButton({ label: '全局限速', icon: 'settings', compact: true, primary: false, onPress: () => {
          this.onOpenSpeed();
        } })
        Blank()
        if (this.tasks.length > 0) {
          Text(this.selectMode ? '完成' : '多选')
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_primary_text'))
            .padding({ left: 8, right: 2, top: 8, bottom: 8 })
            .onClick(() => {
              if (this.selectMode) {
                this.exitSelect();
              } else {
                this.selectMode = true;
              }
            })
        }
      }
      .width('100%')
      .margin({ top: 12 })
    }
  }

  @Builder
  panCard(t: PanTaskView) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Stack() {
          AppIcon({ name: 'cloud', glyphSize: 18, tint: $r('app.color.ds_primary_text') })
        }
        .width(38)
        .height(38)
        .borderRadius(13)
        .backgroundColor($r('app.color.ds_selected_bg'))
        Column({ space: 2 }) {
          Text(t.name.length > 0 ? t.name : '网盘任务')
            .fontSize(Type.small)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.panMeta(t))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        PillTag({
          text: this.panActiveText(t),
          foreground: t.status === 'failed' ? $r('app.color.ds_error_text') :
            (t.status === 'completed' ? $r('app.color.ds_success_text') : $r('app.color.ds_primary_text')),
          surfaceColor: t.status === 'failed' ? $r('app.color.ds_error_bg_soft') : $r('app.color.ds_selected_bg')
        })
      }
      .width('100%')
      if (t.status !== 'completed' && t.status !== 'failed') {
        Progress({ value: this.panPercent(t), total: 100, type: ProgressType.Linear })
          .width('100%')
          .height(5)
          .color($r('app.color.ds_primary'))
          .backgroundColor($r('app.color.ds_chip_bg'))
          .style({ strokeWidth: 5, enableSmoothEffect: true })
      }
      if (t.error.length > 0) {
        Text(t.error)
          .fontSize(11)
          .fontColor($r('app.color.ds_error_text'))
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      Row({ space: 8 }) {
        if (t.status === 'running') {
          QButton({ label: '暂停', icon: 'pause', compact: true, primary: false, onPress: () => {
            this.onPanPause(t);
          } })
        }
        if (t.status === 'paused' || t.status === 'failed') {
          QButton({ label: t.status === 'failed' ? '重试' : '继续', icon: 'play', compact: true, primary: true, onPress: () => {
            this.onPanResume(t);
          } })
        }
        QButton({ label: '移除', icon: 'trash', compact: true, primary: false, danger: true, onPress: () => {
          this.onPanRemove(t);
        } })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(Radius.card)
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: 1, color: $r('app.color.ds_divider') })
  }

  @Builder
  selectionBar() {
    Row({ space: 8 }) {
      Column({ space: 1 }) {
        Text('已选 ' + this.selectedIds.length.toString() + ' 项')
          .fontSize(Type.small)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
        Text('长按进入多选')
          .fontSize(10)
          .fontColor($r('app.color.ds_text_muted'))
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
      QButton({ label: '全选', compact: true, primary: false, onPress: () => {
        this.selectAllVisible();
      } })
      QButton({ label: '暂停', icon: 'pause', compact: true, primary: false, disabled: this.selectedIds.length === 0, onPress: () => {
        this.onBatchPause(this.selectedIds);
      } })
      QButton({ label: '继续', icon: 'play', compact: true, primary: false, disabled: this.selectedIds.length === 0, onPress: () => {
        this.onBatchResume(this.selectedIds);
      } })
      QButton({ label: '删除', icon: 'trash', compact: true, primary: false, danger: true, disabled: this.selectedIds.length === 0, onPress: () => {
        this.removeSelected();
      } })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 12 })
    .backgroundColor($r('app.color.ds_surface_elevated'))
    .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE)
    .border({ width: { top: 1 }, color: $r('app.color.ds_glass_stroke') })
    .shadow({ radius: 24, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: -6 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column({ space: 16 }) {
          PageHeading({ title: '任务', subtitle: '速度、进度与队列，一眼掌握' })
          this.summary()
          if (this.busy) {
            AppCard({ radius: 18, pad: 12, accent: true }) {
              Row({ space: 10 }) {
                LoadingProgress().width(18).height(18).color($r('app.color.ds_primary'))
                Column({ space: 2 }) {
                  Text('正在下载：' + (this.activeTitle.length > 0 ? this.activeTitle : '任务'))
                    .fontSize(Type.caption)
                    .fontColor($r('app.color.ds_text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text('可在任务卡片中暂停或取消，离开页面不会中断任务')
                    .fontSize(11)
                    .fontColor($r('app.color.ds_text_body'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
            }
          }
          if (this.parsing) {
            Text('正在解析新链接…后台下载不受影响')
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
              .width('100%')
              .padding(10)
              .borderRadius(12)
              .backgroundColor($r('app.color.ds_selected_bg'))
          }
          if (this.exportMessage.length > 0) {
            Text(this.exportMessage)
              .fontSize(11)
              .fontColor($r('app.color.ds_success_text'))
              .width('100%')
          }
          if (this.exportError.length > 0) {
            Text(this.exportError)
              .fontSize(11)
              .fontColor($r('app.color.ds_error_text'))
              .width('100%')
          }
          FilterTabs({
            selected: this.filterIndex,
            labels: ['全部', '下载中', '已暂停', '已完成', '失败'],
            onChange: (index: number) => { this.filterIndex = index; }
          })
          if (this.entries().length > 0) {
            ForEach(this.entries(), (entry: TaskEntry) => {
              TaskCard({
                task: entry.task,
                activeTaskId: this.activeTaskId,
                busy: this.busy,
                selectMode: this.selectMode,
                selected: this.isSelected(entry.task.id),
                onOpen: () => {
                  this.onOpenTask(entry.index);
                },
                onLongPress: () => {
                  this.enterSelect(entry.task.id);
                },
                onToggleSelect: () => {
                  this.toggleSelect(entry.task.id);
                },
                onPause: () => {
                  this.onPause();
                },
                onCancel: () => {
                  this.onCancel();
                },
                onCancelQueued: () => {
                  this.onCancelQueuedTask(entry.task);
                },
                onResume: () => {
                  this.onResumeTask(entry.task);
                },
                onOpenFile: () => {
                  this.onOpenFile(entry.task);
                },
                onShare: () => {
                  this.onShareTask(entry.task);
                },
                onSaveAs: () => {
                  this.onSaveAs(entry.task);
                },
                onRemove: () => {
                  this.onRemoveTask(entry.task);
                }
              })
            }, (entry: TaskEntry) => entry.task.id + '|' + entry.task.state + '|' +
              entry.task.downloadedBytes.toString() + '|' + entry.task.totalBytes.toString() + '|' +
              entry.task.speedBps.toString() + '|' + entry.task.status + '|' + entry.task.error)
          } else if (this.panTasks.length === 0 && !this.busy) {
            EmptyState({
              icon: 'tasks',
              title: '还没有下载任务',
              description: '在首页解析链接后选择清晰度，任务会出现在这里并持续在后台下载。',
              actionText: '去看看网盘',
              onAction: () => {
                this.onOpenPan();
              }
            })
          }
          if (this.panTasks.length > 0 || this.panStarting) {
            Row() {
              SectionTitle({ title: '网盘与磁力', caption: this.panTasks.length.toString() + ' 个任务' })
              if (Capabilities.goCommandSupported('clearCompleted', null)) {
                Text('清理终态')
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
                  .padding(6)
                  .onClick(() => {
                    this.onPanClear();
                  })
              }
            }
            .width('100%')
            ForEach(this.panTasks, (t: PanTaskView) => {
              this.panCard(t)
            }, (t: PanTaskView) => t.id + '|' + t.status + '|' + t.phase + '|' +
              t.downloaded.toString() + '|' + t.speed.toString() + '|' + t.error)
          }
          if (this.tasks.length > 0 || this.panTasks.length > 0) {
            AppCard({ radius: 18, pad: 12 }) {
              Row({ space: 10 }) {
                AppIcon({ name: 'more', glyphSize: 17, tint: $r('app.color.ds_text_body') })
                Text('移除任务记录不会删除已下载的文件或另存副本；进行中的任务需先暂停或取消。')
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
                  .lineHeight(16)
                  .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            }
            QButton({ label: '清理已结束的任务记录', primary: false, compact: true, onPress: () => {
              this.onClearTasks();
            } })
          }
          Column().height(112)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 14 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (this.selectMode) {
        this.selectionBar()
      }
    }
    .width('100%')
    .height('100%')
  }
}
