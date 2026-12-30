import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, isTaskActive, taskStateText } from '../../design/Format';
import { Capabilities } from '../../services/Capabilities';
import { AppIcon } from './Icon';

@Component
export struct TaskCard {
  @Prop task: DownloadTask = {} as DownloadTask;
  @Prop activeTaskId: string = '';
  @Prop busy: boolean = false;
  @Prop selectMode: boolean = false;
  @Prop selected: boolean = false;
  @Prop compact: boolean = false;
  @State pressed: boolean = false;
  onOpen: () => void = () => {};
  onLongPress: () => void = () => {};
  onToggleSelect: () => void = () => {};
  onPause: () => void = () => {};
  onCancel: () => void = () => {};
  onCancelQueued: () => void = () => {};
  onResume: () => void = () => {};
  onOpenFile: () => void = () => {};
  onShare: () => void = () => {};
  onSaveAs: () => void = () => {};
  onRemove: () => void = () => {};

  private isActive(): boolean {
    return isTaskActive(this.task.state) || (this.task.id === this.activeTaskId && this.busy);
  }

  private canResume(): boolean {
    if (this.task.state !== DownloadTaskState.Paused && this.task.state !== DownloadTaskState.Failed &&
      this.task.state !== DownloadTaskState.Cancelled) {
      return false;
    }
    const action = this.task.state === DownloadTaskState.Paused ? 'resume' : 'retry';
    return Capabilities.taskActionAllowed('python', action) &&
      (this.task.sourceUrl.length > 0 || this.task.parseKey.length > 0);
  }

  private statusColor(): ResourceColor {
    if (this.task.state === DownloadTaskState.Failed) {
      return $r('app.color.ds_error_text');
    }
    if (this.task.state === DownloadTaskState.Completed) {
      return $r('app.color.ds_success_text');
    }
    return $r('app.color.ds_text_secondary');
  }

  private statusIcon(): string {
    if (this.task.state === DownloadTaskState.Failed) {
      return 'warning';
    }
    if (this.task.state === DownloadTaskState.Completed) {
      return 'check';
    }
    if (this.task.state === DownloadTaskState.Paused) {
      return 'pause';
    }
    if (this.task.state === DownloadTaskState.Queued) {
      return 'cloud';
    }
    return this.task.contentType === 'audio' ? 'play' : 'download';
  }

  private hasProgress(): boolean {
    return this.task.state === DownloadTaskState.Downloading || this.task.state === DownloadTaskState.Paused ||
      this.task.state === DownloadTaskState.Resolving || this.task.state === DownloadTaskState.Merging ||
      this.task.state === DownloadTaskState.Exporting;
  }

  private timeLabel(): string {
    const ms = this.task.time > 0 ? this.task.time : this.task.createdAt;
    const date = new Date(ms);
    return (date.getMonth() + 1).toString() + '月' + date.getDate().toString() + '日';
  }

  private progressValue(): number {
    return Math.max(0, Math.min(100, this.task.progress ?? 0));
  }

  private sizeSummary(): string {
    if (this.task.totalBytes > 0) {
      return formatBytes(this.task.totalBytes);
    }
    if (this.task.downloadedBytes > 0) {
      return formatBytes(this.task.downloadedBytes);
    }
    return '';
  }

  private progressMeta(): string {
    const parts: string[] = [taskStateText(this.task.state)];
    if (this.task.progress > 0) {
      parts.push(Math.round(this.progressValue()).toString() + '%');
    }
    const size = this.sizeSummary();
    if (size.length > 0) {
      parts.push(size);
    }
    return parts.join(' · ');
  }

  private stateLine(): string {
    if (this.task.state === DownloadTaskState.Queued) {
      return '等待当前任务完成后开始';
    }
    if (this.task.state === DownloadTaskState.Failed) {
      return this.task.error.length > 0 ? this.task.error : '下载失败，可重试';
    }
    if (this.task.state === DownloadTaskState.Completed) {
      const size = this.sizeSummary();
      return '已完成' + (size.length > 0 ? ' · ' + size : '') + ' · ' + this.timeLabel();
    }
    if (this.task.state === DownloadTaskState.Cancelled) {
      return '已取消';
    }
    return taskStateText(this.task.state);
  }

  private mainActionIcon(): string {
    if ((this.task.state === DownloadTaskState.Downloading || this.task.state === DownloadTaskState.Resolving ||
      this.task.state === DownloadTaskState.Merging || this.task.state === DownloadTaskState.Exporting) &&
      Capabilities.taskActionAllowed('python', 'pause')) {
      return 'pause';
    }
    if (this.task.state === DownloadTaskState.Queued && Capabilities.taskActionAllowed('python', 'cancelQueued')) {
      return 'close';
    }
    if (this.canResume()) {
      return this.task.state === DownloadTaskState.Paused ? 'play' : 'refresh';
    }
    if (this.task.state === DownloadTaskState.Completed && this.task.path.length > 0) {
      return 'play';
    }
    return '';
  }

  private mainActionLabel(): string {
    const icon = this.mainActionIcon();
    if (icon === 'pause') {
      return '暂停下载';
    }
    if (icon === 'refresh') {
      return '重试下载';
    }
    if (icon === 'play') {
      return this.task.state === DownloadTaskState.Completed ? '打开文件' : '继续下载';
    }
    if (icon === 'close') {
      return '取消排队';
    }
    return '';
  }

  private triggerMainAction(): void {
    const icon = this.mainActionIcon();
    if (icon === 'pause') {
      this.onPause();
    } else if (icon === 'close') {
      this.onCancelQueued();
    } else if (icon === 'refresh' || icon === 'play') {
      if (this.task.state === DownloadTaskState.Completed) {
        this.onOpenFile();
      } else {
        this.onResume();
      }
    }
  }

  private menuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    if (this.isActive() && Capabilities.taskActionAllowed('python', 'cancel')) {
      items.push({ value: '取消下载', action: () => {
        this.onCancel();
      } });
    }
    if (this.task.state === DownloadTaskState.Queued && Capabilities.taskActionAllowed('python', 'cancelQueued')) {
      items.push({ value: '取消排队', action: () => {
        this.onCancelQueued();
      } });
    }
    if (this.task.state === DownloadTaskState.Completed && this.task.path.length > 0) {
      items.push({ value: '分享', action: () => {
        this.onShare();
      } });
      items.push({ value: '另存为', action: () => {
        this.onSaveAs();
      } });
    }
    items.push({ value: '移除记录', action: () => {
      this.onRemove();
    } });
    return items;
  }

  private rowBackground(): ResourceColor {
    if (this.selected) {
      return $r('app.color.ds_selected_bg');
    }
    if (this.pressed) {
      return $r('app.color.ds_chip_bg');
    }
    return Color.Transparent;
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        if (this.selectMode) {
          Stack() {
            if (this.selected) {
              AppIcon({ name: 'check', glyphSize: 15, tint: $r('app.color.ds_on_primary') })
            }
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(this.selected ? $r('app.color.ds_primary') : Color.Transparent)
          .border({ width: 1.5, color: this.selected ? $r('app.color.ds_primary') : $r('app.color.ds_text_body') })
        }
        Stack() {
          AppIcon({
            name: this.statusIcon(),
            glyphSize: 20,
            tint: this.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') : $r('app.color.ds_text_secondary')
          })
        }
        .width(42)
        .height(42)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_chip_bg'))

        Column({ space: 3 }) {
          Text(this.task.title.length > 0 ? this.task.title : this.task.filename)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(this.compact ? 1 : 2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(20)
            .width('100%')

          if (this.hasProgress()) {
            Row({ space: 6 }) {
              Progress({ value: this.progressValue(), total: 100, type: ProgressType.Linear })
                .layoutWeight(1)
                .height(3)
                .color(this.task.state === DownloadTaskState.Paused ? $r('app.color.ds_text_body') : $r('app.color.ds_primary'))
                .backgroundColor($r('app.color.ds_chip_bg'))
                .style({ strokeWidth: 3, enableSmoothEffect: true })
              if (this.task.state === DownloadTaskState.Downloading && this.task.speedBps > 0) {
                Text(formatSpeed(this.task.speedBps))
                  .fontSize(Type.caption)
                  .fontColor($r('app.color.ds_text_body'))
              }
            }
            .width('100%')
            .margin({ top: 4 })
            Text(this.progressMeta())
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          } else {
            Text(this.stateLine())
              .fontSize(Type.caption)
              .fontColor(this.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') :
                (this.task.state === DownloadTaskState.Completed ? $r('app.color.ds_success_text') : $r('app.color.ds_text_body')))
              .maxLines(this.task.state === DownloadTaskState.Failed ? 2 : 1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .lineHeight(17)
              .width('100%')
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        if (!this.selectMode && this.mainActionIcon().length > 0) {
          Stack() {
            AppIcon({
              name: this.mainActionIcon(),
              glyphSize: 18,
              tint: $r('app.color.ds_text_primary')
            })
          }
          .width(38)
          .height(38)
          .borderRadius(19)
          .backgroundColor($r('app.color.ds_chip_bg'))
          .onClick(() => {
            this.triggerMainAction();
          })
          .accessibilityText(this.mainActionLabel())
        }
        if (!this.selectMode) {
          Stack() {
            AppIcon({ name: 'more', glyphSize: 18, tint: $r('app.color.ds_text_body') })
          }
          .width(28)
          .height(38)
          .borderRadius(14)
          .bindMenu(this.menuItems())
          .accessibilityText('更多操作')
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 4, right: 0, top: 11, bottom: 11 })
    .backgroundColor(this.rowBackground())
    .border({ width: { bottom: 1 }, color: $r('app.color.ds_divider_soft') })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (this.selectMode) {
        this.onToggleSelect();
      } else {
        this.onOpen();
      }
    })
    .gesture(LongPressGesture({ repeat: false }).onAction(() => {
      this.onLongPress();
    }))
    .accessibilityText((this.task.title.length > 0 ? this.task.title : this.task.filename) + '，' +
      taskStateText(this.task.state) + (this.selected ? '，已选中' : ''))
  }
}
