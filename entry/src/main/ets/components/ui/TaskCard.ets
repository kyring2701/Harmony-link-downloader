import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { Radius, Type } from '../../design/Tokens';
import { formatBytes, formatClock, formatSpeed, isTaskActive, taskStateText } from '../../design/Format';
import { Capabilities } from '../../services/Capabilities';
import { AppIcon } from './Icon';
import { QButton } from './Controls';
import { PillTag } from './Surfaces';

@Component
export struct TaskCard {
  @Prop task: DownloadTask = {} as DownloadTask;
  @Prop activeTaskId: string = '';
  @Prop busy: boolean = false;
  @Prop selectMode: boolean = false;
  @Prop selected: boolean = false;
  @Prop compact: boolean = false;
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

  private statusColor(): ResourceColor {
    if (this.task.state === DownloadTaskState.Failed) {
      return $r('app.color.ds_error_text');
    }
    if (this.task.state === DownloadTaskState.Completed) {
      return $r('app.color.ds_success_text');
    }
    if (this.task.state === DownloadTaskState.Paused || this.task.state === DownloadTaskState.Queued) {
      return $r('app.color.ds_text_body');
    }
    return $r('app.color.ds_primary_text');
  }

  private statusIcon(): string {
    if (this.task.state === DownloadTaskState.Failed) {
      return 'close';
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
    return 'download';
  }

  private hasProgress(): boolean {
    return this.task.state !== DownloadTaskState.Completed && this.task.state !== DownloadTaskState.Failed &&
      this.task.state !== DownloadTaskState.Cancelled && this.task.state !== DownloadTaskState.Created &&
      this.task.state !== DownloadTaskState.Queued;
  }

  private timeLabel(): string {
    const ms = this.task.time > 0 ? this.task.time : this.task.createdAt;
    const date = new Date(ms);
    const month = (date.getMonth() + 1).toString();
    const day = date.getDate().toString();
    const hour = date.getHours().toString().padStart(2, '0');
    const minute = date.getMinutes().toString().padStart(2, '0');
    return month + '月' + day + '日 ' + hour + ':' + minute;
  }

  private progressValue(): number {
    return Math.max(0, Math.min(100, this.task.progress ?? 0));
  }

  private sizeLine(): string {
    if (this.task.state === DownloadTaskState.Queued) {
      return '等待当前任务完成后开始';
    }
    if (this.task.downloadedBytes > 0) {
      let text = formatBytes(this.task.downloadedBytes);
      if (this.task.totalBytes > 0) {
        text += ' / ' + formatBytes(this.task.totalBytes);
      }
      if (this.task.state === DownloadTaskState.Downloading && this.task.speedBps > 0) {
        text += ' · ' + formatSpeed(this.task.speedBps);
      }
      return text;
    }
    if (this.task.totalBytes > 0) {
      return '总大小 ' + formatBytes(this.task.totalBytes);
    }
    return '等待传输数据';
  }

  @Builder
  actionArea() {
    Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      if (this.isActive() && Capabilities.taskActionAllowed('python', 'pause')) {
        QButton({ label: '暂停', icon: 'pause', compact: true, primary: false, onPress: () => {
          this.onPause();
        } })
      }
      if (this.isActive() && Capabilities.taskActionAllowed('python', 'cancel')) {
        QButton({ label: '取消', icon: 'close', compact: true, primary: false, danger: true, onPress: () => {
          this.onCancel();
        } })
      }
      if (this.task.state === DownloadTaskState.Queued && Capabilities.taskActionAllowed('python', 'cancelQueued')) {
        QButton({ label: '取消排队', compact: true, primary: false, danger: true, onPress: () => {
          this.onCancelQueued();
        } })
      }
      if ((this.task.state === DownloadTaskState.Paused || this.task.state === DownloadTaskState.Failed ||
        this.task.state === DownloadTaskState.Cancelled) &&
        Capabilities.taskActionAllowed('python', this.task.state === DownloadTaskState.Paused ? 'resume' : 'retry') &&
        (this.task.sourceUrl.length > 0 || this.task.parseKey.length > 0)) {
        QButton({
          label: this.task.state === DownloadTaskState.Paused ? '继续' : '重试',
          icon: 'refresh', compact: true, primary: true, onPress: () => {
            this.onResume();
          }
        })
      }
      if (this.task.path.length > 0) {
        QButton({ label: '打开', icon: 'play', compact: true, primary: false, onPress: () => {
          this.onOpenFile();
        } })
        QButton({ label: '另存', icon: 'download', compact: true, primary: false, onPress: () => {
          this.onSaveAs();
        } })
      }
      QButton({ label: '移除记录', icon: 'trash', compact: true, primary: false, danger: true, onPress: () => {
        this.onRemove();
      } })
    }
    .margin({ top: 8 })
    .width('100%')
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        if (this.selectMode) {
          Stack() {
            if (this.selected) {
              AppIcon({ name: 'check', glyphSize: 16, tint: $r('app.color.ds_on_primary') })
            }
          }
          .width(24)
          .height(24)
          .borderRadius(12)
          .backgroundColor(this.selected ? $r('app.color.ds_primary') : $r('app.color.ds_chip_bg'))
          .border({ width: 1, color: this.selected ? $r('app.color.ds_primary') : $r('app.color.ds_divider') })
        }
        Stack() {
          AppIcon({ name: this.statusIcon(), glyphSize: 21, tint: this.statusColor() })
        }
        .width(44)
        .height(44)
        .borderRadius(15)
        .backgroundColor(this.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_bg_soft') :
          (this.isActive() ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg')))
        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Text(this.task.title.length > 0 ? this.task.title : this.task.filename)
              .fontSize(Type.small)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_text_primary'))
              .maxLines(this.compact ? 1 : 2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            PillTag({
              text: taskStateText(this.task.state),
              foreground: this.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') :
                (this.task.state === DownloadTaskState.Completed ? $r('app.color.ds_success_text') :
                  (this.isActive() ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))),
              surfaceColor: this.task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_bg_soft') :
                (this.isActive() ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
            })
          }
          .width('100%')
          if (!this.compact) {
            Text(this.sizeLine())
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      if (!this.compact) {
        if (this.hasProgress()) {
          Progress({ value: this.progressValue(), total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(5)
            .color(this.task.state === DownloadTaskState.Paused ? $r('app.color.ds_text_muted') : $r('app.color.ds_primary'))
            .backgroundColor($r('app.color.ds_chip_bg'))
            .style({ strokeWidth: 5, enableSmoothEffect: true })
            .margin({ top: 10 })
            .accessibilityText('下载进度 ' + Math.round(this.progressValue()).toString() + '%')
          Row() {
            Text(this.task.progress > 0 ? Math.round(this.progressValue()).toString() + '%' : '准备中')
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_primary_text'))
            Blank()
            Text(this.timeLabel())
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
          .width('100%')
          .margin({ top: 5 })
        }
        if (this.task.state === DownloadTaskState.Failed && this.task.error.length > 0) {
          Text(this.task.error)
            .fontSize(11)
            .fontColor($r('app.color.ds_error_text'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
            .margin({ top: 8 })
            .padding(8)
            .borderRadius(10)
            .backgroundColor($r('app.color.ds_error_bg_soft'))
        }
        if ((this.task.exportPath ?? '').length > 0) {
          Text('已另存到所选目录')
            .fontSize(11)
            .fontColor($r('app.color.ds_success_text'))
            .width('100%')
            .margin({ top: 6 })
        }
        if (this.task.subs && this.task.subs.length > 0) {
          Text('字幕 ' + this.task.subs.length.toString() + ' 条')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .margin({ top: 6 })
        }
        if (!this.selectMode) {
          this.actionArea()
        }
      }
    }
    .width('100%')
    .padding(this.compact ? 12 : 14)
    .borderRadius(Radius.card)
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: 1, color: this.selected ? $r('app.color.ds_primary') : $r('app.color.ds_divider') })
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
  }
}
