import { DownloadTaskState } from '../../models/DownloadTask';
import { Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, taskStateText } from '../../design/Format';
import { Capabilities } from '../../services/Capabilities';
import { isTaskActivelyRunning } from '../../services/TaskLifecycle';
import { TaskRow } from '../../pages/r8/TaskRow';
import { AppIcon } from './Icon';
import { accentPrimary, accentSelectedBg } from '../../utils/Theme';

@Component
export struct TaskCard {
  @ObjectLink row: TaskRow;
  @Prop activeTaskId: string = '';
  @Prop busy: boolean = false;
  @Prop selectMode: boolean = false;
  @Prop selected: boolean = false;
  @Prop compact: boolean = false;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('systemDark') systemDark: boolean = false;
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
    // 终态优先：失败/取消任务即使遇到迟到的 activeTaskId 也不能显示为下载中。
    return isTaskActivelyRunning(this.row.task, this.activeTaskId, this.busy);
  }

  private canResume(): boolean {
    if (this.row.task.state !== DownloadTaskState.Paused && this.row.task.state !== DownloadTaskState.Failed &&
      this.row.task.state !== DownloadTaskState.Cancelled) {
      return false;
    }
    const action = this.row.task.state === DownloadTaskState.Paused ? 'resume' : 'retry';
    return Capabilities.taskActionAllowed('python', action) &&
      (this.row.task.sourceUrl.length > 0 || this.row.task.parseKey.length > 0);
  }

  private statusColor(): ResourceColor {
    if (this.row.task.state === DownloadTaskState.Failed) {
      return $r('app.color.ds_error_text');
    }
    if (this.row.task.state === DownloadTaskState.Completed) {
      return $r('app.color.ds_success_text');
    }
    return $r('app.color.ds_text_secondary');
  }

  private statusIcon(): string {
    if (this.row.task.state === DownloadTaskState.Failed) {
      return 'warning';
    }
    if (this.row.task.state === DownloadTaskState.Completed) {
      return 'check';
    }
    if (this.row.task.state === DownloadTaskState.Paused) {
      return 'pause';
    }
    if (this.row.task.state === DownloadTaskState.Queued) {
      return 'cloud';
    }
    return this.row.task.contentType === 'audio' ? 'play' : 'download';
  }

  private hasProgress(): boolean {
    return this.row.task.state === DownloadTaskState.Downloading || this.row.task.state === DownloadTaskState.Paused ||
      this.row.task.state === DownloadTaskState.Resolving || this.row.task.state === DownloadTaskState.Merging ||
      this.row.task.state === DownloadTaskState.Exporting;
  }

  private timeLabel(): string {
    const ms = this.row.task.time > 0 ? this.row.task.time : this.row.task.createdAt;
    const date = new Date(ms);
    return (date.getMonth() + 1).toString() + '月' + date.getDate().toString() + '日';
  }

  private progressValue(): number {
    return Math.max(0, Math.min(100, this.row.task.progress ?? 0));
  }

  private sizeSummary(): string {
    if (this.row.task.totalBytes > 0) {
      return formatBytes(this.row.task.totalBytes);
    }
    if (this.row.task.downloadedBytes > 0) {
      return formatBytes(this.row.task.downloadedBytes);
    }
    return '';
  }

  private progressMeta(): string {
    const parts: string[] = [taskStateText(this.row.task.state)];
    if (this.row.task.progress > 0) {
      parts.push(Math.round(this.progressValue()).toString() + '%');
    }
    const size = this.sizeSummary();
    if (size.length > 0) {
      parts.push(size);
    }
    return parts.join(' · ');
  }

  private stateLine(): string {
    if (this.row.task.state === DownloadTaskState.Queued) {
      return '等待当前任务完成后开始';
    }
    if (this.row.task.state === DownloadTaskState.Failed) {
      return this.row.task.error.length > 0 ? this.row.task.error : '下载失败，可重试';
    }
    if (this.row.task.state === DownloadTaskState.Paused) {
      if (this.row.task.pauseReason === 'network' || this.row.task.autoPaused === true) {
        return '网络策略已暂停 · 等待 Wi-Fi / 有线恢复';
      }
      if (this.row.task.pauseReason === 'user') {
        return '已手动暂停';
      }
    }
    if (this.row.task.state === DownloadTaskState.Completed) {
      const size = this.sizeSummary();
      return '已完成' + (size.length > 0 ? ' · ' + size : '') + ' · ' + this.timeLabel();
    }
    if (this.row.task.state === DownloadTaskState.Cancelled) {
      return '已取消';
    }
    return taskStateText(this.row.task.state);
  }

  private mainActionIcon(): string {
    if ((this.row.task.state === DownloadTaskState.Downloading || this.row.task.state === DownloadTaskState.Resolving ||
      this.row.task.state === DownloadTaskState.Merging || this.row.task.state === DownloadTaskState.Exporting) &&
      Capabilities.taskActionAllowed('python', 'pause')) {
      return 'pause';
    }
    if (this.row.task.state === DownloadTaskState.Queued && Capabilities.taskActionAllowed('python', 'cancelQueued')) {
      return 'close';
    }
    if (this.canResume()) {
      return this.row.task.state === DownloadTaskState.Paused ? 'play' : 'refresh';
    }
    if (this.row.task.state === DownloadTaskState.Completed && this.row.task.path.length > 0) {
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
      return this.row.task.state === DownloadTaskState.Completed ? '打开文件' : '继续下载';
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
      if (this.row.task.state === DownloadTaskState.Completed) {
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
    if (this.row.task.state === DownloadTaskState.Queued && Capabilities.taskActionAllowed('python', 'cancelQueued')) {
      items.push({ value: '取消排队', action: () => {
        this.onCancelQueued();
      } });
    }
    if (this.row.task.state === DownloadTaskState.Completed && this.row.task.path.length > 0) {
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
      return accentSelectedBg(this.uiAccentColor, this.uiThemeMode);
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
          .backgroundColor(this.selected ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : Color.Transparent)
          .border({ width: 1.5, color: this.selected ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_text_body') })
        }
        Stack() {
          AppIcon({
            name: this.statusIcon(),
            glyphSize: 20,
            tint: this.row.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') : $r('app.color.ds_text_secondary')
          })
        }
        .width(42)
        .height(42)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_chip_bg'))

        Column({ space: 3 }) {
          Text(this.row.task.title.length > 0 ? this.row.task.title : this.row.task.filename)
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
                .color(this.row.task.state === DownloadTaskState.Paused ? $r('app.color.ds_text_body') :
                  accentPrimary(this.uiAccentColor, this.uiThemeMode))
                .backgroundColor($r('app.color.ds_chip_bg'))
                .style({ strokeWidth: 3, enableSmoothEffect: true })
              if (this.row.task.state === DownloadTaskState.Downloading && this.row.task.speedBps > 0) {
                Text(formatSpeed(this.row.task.speedBps))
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
              .fontColor(this.row.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') :
                (this.row.task.state === DownloadTaskState.Completed ? $r('app.color.ds_success_text') : $r('app.color.ds_text_body')))
              .maxLines(this.row.task.state === DownloadTaskState.Failed ? 2 : 1)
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
    .accessibilityText((this.row.task.title.length > 0 ? this.row.task.title : this.row.task.filename) + '，' +
      taskStateText(this.row.task.state) + (this.selected ? '，已选中' : ''))
  }
}
