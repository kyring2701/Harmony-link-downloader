import { curves } from '@kit.ArkUI';
import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { PanTaskView } from '../../models/PanModels';
import { formatSpeed, isTaskActive } from '../../design/Format';
import { Motion, Type } from '../../design/Tokens';
import { AppIcon } from '../ui/Icon';

/**
 * Lightweight download mini control shown above the floating navigation while a
 * transfer is actually running outside the Tasks page. It reads the existing
 * task snapshots; it never starts a timer or a second polling loop.
 */
@Component
export struct MiniTaskBar {
  @Prop tasks: DownloadTask[] = [];
  @Prop panTasks: PanTaskView[] = [];
  @Prop glassEnabled: boolean = true;
  @State pressed: boolean = false;
  onOpenTasks: () => void = () => {};
  onPause: () => void = () => {};

  private runningTasks(): DownloadTask[] {
    const out: DownloadTask[] = [];
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (t.state === DownloadTaskState.Downloading || t.state === DownloadTaskState.Resolving ||
        t.state === DownloadTaskState.Merging || t.state === DownloadTaskState.Exporting) {
        out.push(t);
      }
    }
    return out;
  }

  private runningPanCount(): number {
    let n = 0;
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        n++;
      }
    }
    return n;
  }

  private runningCount(): number {
    return this.runningTasks().length + this.runningPanCount();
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

  private single(): DownloadTask | null {
    const list = this.runningTasks();
    if (list.length === 1 && this.runningPanCount() === 0) {
      return list[0];
    }
    return null;
  }

  private singlePan(): PanTaskView | null {
    if (this.runningTasks().length > 0) {
      return null;
    }
    let found: PanTaskView | null = null;
    let count = 0;
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        found = this.panTasks[i];
        count++;
      }
    }
    return count === 1 ? found : null;
  }

  private pythonProgress(task: DownloadTask): number {
    if (task.progress > 0) {
      return Math.max(0, Math.min(100, task.progress));
    }
    if (task.totalBytes > 0) {
      return Math.max(0, Math.min(100, task.downloadedBytes * 100 / task.totalBytes));
    }
    return 0;
  }

  private panProgress(task: PanTaskView): number {
    if (task.size <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(100, task.downloaded * 100 / task.size));
  }

  @Builder
  singleBody(task: DownloadTask) {
    Row({ space: 10 }) {
      Stack() {
        AppIcon({ name: 'download', glyphSize: 18, tint: $r('app.color.ds_primary') })
      }
      .width(36)
      .height(36)
      .borderRadius(11)
      .backgroundColor($r('app.color.ds_chip_bg'))
      Column({ space: 4 }) {
        Text(task.title.length > 0 ? task.title : task.filename)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Progress({
          value: this.pythonProgress(task),
          total: 100,
          type: ProgressType.Linear
        })
          .width('100%')
          .height(4)
          .color($r('app.color.ds_primary'))
          .backgroundColor($r('app.color.ds_chip_bg'))
          .style({ strokeWidth: 3, enableSmoothEffect: true })
        Row() {
          Text(formatSpeed(task.speedBps))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
          Blank()
          Text(Math.round(this.pythonProgress(task)).toString() + '%')
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_body'))
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .height('100%')
    .onClick(() => {
      this.onOpenTasks();
    })
    .accessibilityText('正在下载，' + (task.title.length > 0 ? task.title : task.filename))
  }

  @Builder
  panSingleBody(task: PanTaskView) {
    Row({ space: 10 }) {
      Stack() {
        AppIcon({ name: 'cloud', glyphSize: 18, tint: $r('app.color.ds_primary') })
      }
      .width(36)
      .height(36)
      .borderRadius(11)
      .backgroundColor($r('app.color.ds_chip_bg'))
      Column({ space: 4 }) {
        Text(task.name.length > 0 ? task.name : '网盘任务')
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Progress({
          value: this.panProgress(task),
          total: 100,
          type: ProgressType.Linear
        })
          .width('100%')
          .height(4)
          .color($r('app.color.ds_primary'))
          .backgroundColor($r('app.color.ds_chip_bg'))
          .style({ strokeWidth: 3, enableSmoothEffect: true })
        Row() {
          Text(formatSpeed(task.speed))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
          Blank()
          Text(Math.round(this.panProgress(task)).toString() + '%')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .height('100%')
    .onClick(() => {
      this.onOpenTasks();
    })
    .accessibilityText('正在下载，' + (task.name.length > 0 ? task.name : '网盘任务'))
  }

  build() {
    if (this.runningCount() > 0) {
      Row({ space: 8 }) {
        if (this.single() !== null) {
          this.singleBody(this.single() as DownloadTask)
          Stack() {
            AppIcon({ name: 'pause', glyphSize: 17, tint: $r('app.color.ds_text_primary') })
          }
          .width(38)
          .height(38)
          .borderRadius(19)
          .backgroundColor($r('app.color.ds_chip_bg'))
          .scale({ x: this.pressed ? 0.92 : 1, y: this.pressed ? 0.92 : 1 })
          .animation({ duration: Motion.press, curve: curves.springMotion(0.24, 0.7, 0.15) })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.pressed = true;
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.pressed = false;
            }
          })
          .onClick(() => {
            this.onPause();
          })
          .accessibilityText('暂停下载')
        } else if (this.singlePan() !== null) {
          this.panSingleBody(this.singlePan() as PanTaskView)
          AppIcon({ name: 'next', glyphSize: 16, tint: $r('app.color.ds_text_body') })
            .margin({ right: 8 })
        } else {
          Row({ space: 10 }) {
            Stack() {
              AppIcon({ name: 'tasks', glyphSize: 18, tint: $r('app.color.ds_primary') })
            }
            .width(36)
            .height(36)
            .borderRadius(11)
            .backgroundColor($r('app.color.ds_chip_bg'))
            Column({ space: 2 }) {
              Text(this.runningCount().toString() + ' 个任务下载中')
                .fontSize(Type.small)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
              Text('总速度 ' + formatSpeed(this.totalSpeed()))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            AppIcon({ name: 'next', glyphSize: 16, tint: $r('app.color.ds_text_body') })
          }
          .layoutWeight(1)
          .height('100%')
          .onClick(() => {
            this.onOpenTasks();
          })
          .accessibilityText(this.runningCount().toString() + ' 个任务下载中，查看任务')
        }
      }
      .width('100%')
      .height(52)
      .padding({ left: 10, right: 8 })
      .borderRadius(20)
      .backgroundColor(this.glassEnabled ? $r('app.color.ds_glass_tint') : $r('app.color.ds_surface_elevated'))
      .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1
      })
      .border({ width: 1, color: $r('app.color.ds_glass_stroke') })
      .shadow({ radius: 16, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: 4 })
    }
  }
}
