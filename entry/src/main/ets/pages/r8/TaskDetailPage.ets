import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { SubFile } from '../../models/AppModels';
import { Capabilities } from '../../services/Capabilities';
import { isTaskActivelyRunning } from '../../services/TaskLifecycle';
import { Radius, Space, Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, isTaskActive, taskStateText } from '../../design/Format';
import { AppCard, EmptyState, PillTag, TopBar } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup, SettingRow } from '../../components/ui/SettingsWidgets';

@Component
export struct TaskDetailPage {
  @Prop tasks: DownloadTask[] = [];
  @Prop taskId: string = '';
  @Prop activeTaskId: string = '';
  @Prop busy: boolean = false;
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  onPause: () => void = () => {};
  onCancel: () => void = () => {};
  onResume: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onCancelQueued: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onRemove: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onOpenFile: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onShare: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onSaveAs: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onExportSub: (path: string, title: string) => void = (path: string, title: string) => {};
  onReparse: (task: DownloadTask) => void = (task: DownloadTask) => {};

  private task(): DownloadTask | null {
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].id === this.taskId) {
        return this.tasks[i];
      }
    }
    return null;
  }

  private statusColor(t: DownloadTask): ResourceColor {
    if (t.state === DownloadTaskState.Failed) {
      return $r('app.color.ds_error_text');
    }
    if (t.state === DownloadTaskState.Completed) {
      return $r('app.color.ds_success_text');
    }
    return $r('app.color.ds_primary_text');
  }

  private timeText(ms: number): string {
    if (ms <= 0) {
      return '—';
    }
    const d = new Date(ms);
    const pad = (n: number): string => n.toString().padStart(2, '0');
    return d.getFullYear().toString() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' +
      pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  private eta(t: DownloadTask): string {
    if (t.state !== DownloadTaskState.Downloading || t.speedBps <= 0 || t.totalBytes <= t.downloadedBytes) {
      return '暂无可靠数据';
    }
    const sec = Math.ceil((t.totalBytes - t.downloadedBytes) / t.speedBps);
    if (sec >= 3600) {
      return Math.floor(sec / 3600).toString() + ' 小时 ' + Math.floor(sec % 3600 / 60).toString() + ' 分';
    }
    if (sec >= 60) {
      return Math.floor(sec / 60).toString() + ' 分 ' + (sec % 60).toString() + ' 秒';
    }
    return sec.toString() + ' 秒';
  }

  private sourceLabel(t: DownloadTask): string {
    if (t.platform && t.platform.length > 0) {
      return t.platform;
    }
    return t.source.toString();
  }

  private contentLabel(t: DownloadTask): string {
    return t.contentType.length > 0 ? t.contentType : '未识别类型';
  }

  private progressValue(t: DownloadTask): number {
    return Math.max(0, Math.min(100, t.progress ?? 0));
  }

  @Builder
  detailBody(t: DownloadTask) {
    Column({ space: 16 }) {
      AppCard({ radius: Radius.hero, pad: 18, glass: this.glassEnabled, elevated: true }) {
        Column({ space: 12 }) {
          Row({ space: 12 }) {
            Stack() {
              AppIcon({
                name: t.state === DownloadTaskState.Completed ? 'check' :
                  (t.state === DownloadTaskState.Failed ? 'close' :
                    (t.state === DownloadTaskState.Paused ? 'pause' : 'download')),
                glyphSize: 26,
                tint: this.statusColor(t)
              })
            }
            .width(54)
            .height(54)
            .borderRadius(18)
            .backgroundColor(t.state === DownloadTaskState.Failed ? $r('app.color.ds_error_bg_soft') :
              $r('app.color.ds_selected_bg'))
            Column({ space: 4 }) {
              PillTag({
                text: taskStateText(t.state),
                foreground: this.statusColor(t),
                surfaceColor: t.state === DownloadTaskState.Failed ? $r('app.color.ds_error_bg_soft') : $r('app.color.ds_selected_bg')
              })
              Text(this.sourceLabel(t) + ' · ' + this.contentLabel(t))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          Text(t.title.length > 0 ? t.title : t.filename)
            .fontSize(Type.title)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
          if (isTaskActive(t.state) || t.state === DownloadTaskState.Paused) {
            Progress({ value: this.progressValue(t), total: 100, type: ProgressType.Linear })
              .width('100%')
              .height(7)
              .color(t.state === DownloadTaskState.Paused ? $r('app.color.ds_text_muted') : $r('app.color.ds_primary'))
              .backgroundColor($r('app.color.ds_chip_bg'))
              .style({ strokeWidth: 7, enableSmoothEffect: true })
              .accessibilityText('下载进度 ' + Math.round(this.progressValue(t)).toString() + '%')
            Row() {
              Text(Math.round(this.progressValue(t)).toString() + '%')
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Blank()
              Column({ space: 1 }) {
                Text(formatSpeed(t.speedBps).length > 0 ? formatSpeed(t.speedBps) : (t.state === DownloadTaskState.Paused ? '已暂停' : '准备中'))
                  .fontSize(Type.small)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ds_primary_text'))
                Text('已下载 ' + formatBytes(t.downloadedBytes) +
                  (t.totalBytes > 0 ? ' / ' + formatBytes(t.totalBytes) : ''))
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
              }
              .alignItems(HorizontalAlign.End)
            }
            .width('100%')
          } else if (t.state === DownloadTaskState.Completed) {
            Text('文件已就绪')
              .fontSize(Type.body)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_success_text'))
              .width('100%')
          } else if (t.state === DownloadTaskState.Failed) {
            Text(t.error.length > 0 ? t.error : '下载失败，未返回具体错误信息')
              .fontSize(Type.small)
              .fontColor($r('app.color.ds_error_text'))
              .lineHeight(19)
              .width('100%')
              .padding(10)
              .borderRadius(12)
              .backgroundColor($r('app.color.ds_error_bg_soft'))
              .copyOption(CopyOptions.LocalDevice)
          } else if (t.state === DownloadTaskState.Queued) {
            Text('正在队列中等待前一个任务完成')
              .fontSize(Type.small)
              .fontColor($r('app.color.ds_text_body'))
              .width('100%')
          }
          Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            if (isTaskActivelyRunning(t, this.activeTaskId, this.busy) && Capabilities.taskActionAllowed('python', 'pause')) {
              QButton({ label: '暂停下载', icon: 'pause', compact: true, primary: true, onPress: () => {
                this.onPause();
              } })
            }
            if (isTaskActivelyRunning(t, this.activeTaskId, this.busy) && Capabilities.taskActionAllowed('python', 'cancel')) {
              QButton({ label: '取消', icon: 'close', compact: true, primary: false, danger: true, onPress: () => {
                this.onCancel();
              } })
            }
            if (t.state === DownloadTaskState.Queued && Capabilities.taskActionAllowed('python', 'cancelQueued')) {
              QButton({ label: '取消排队', compact: true, primary: false, danger: true, onPress: () => {
                this.onCancelQueued(t);
              } })
            }
            if (t.state === DownloadTaskState.Paused && Capabilities.taskActionAllowed('python', 'resume')) {
              QButton({ label: '继续下载', icon: 'play', compact: true, primary: true, onPress: () => {
                this.onResume(t);
              } })
            }
            if (t.state === DownloadTaskState.Failed || t.state === DownloadTaskState.Cancelled) {
              QButton({ label: '重试', icon: 'refresh', compact: true, primary: true, onPress: () => {
                this.onResume(t);
              } })
            }
            if (t.path.length > 0) {
              QButton({ label: '打开文件', icon: 'play', compact: true, primary: true, onPress: () => {
                this.onOpenFile(t);
              } })
              QButton({ label: '分享', compact: true, primary: false, onPress: () => {
                this.onShare(t);
              } })
              QButton({ label: '另存为', icon: 'download', compact: true, primary: false, onPress: () => {
                this.onSaveAs(t);
              } })
            }
            if (t.sourceUrl.length > 0) {
              QButton({ label: '重新解析', icon: 'refresh', compact: true, primary: false, onPress: () => {
                this.onReparse(t);
              } })
            }
            QButton({ label: '移除记录', icon: 'trash', compact: true, primary: false, danger: true, onPress: () => {
              this.onRemove(t);
            } })
          }
          .margin({ top: 4 })
        }
        .width('100%')
      }

      SettingGroup({ title: '任务信息' }) {
        SettingRow({ icon: 'download', label: '文件名', value: t.filename, showArrow: false })
        SettingRow({
          icon: 'media', label: '已选格式',
          value: t.optionTag.length > 0 ? t.optionTag : (t.choice.length > 0 ? t.choice : '默认格式'),
          caption: t.wantSubs ? '包含字幕下载' : '不下载字幕', showArrow: false
        })
        SettingRow({
          icon: 'clock', label: '预计剩余', value: this.eta(t),
          caption: t.state === DownloadTaskState.Downloading ? '按当前实时速度估算' : '下载进行中时提供', showArrow: false
        })
        SettingRow({ icon: 'history', label: '创建时间', value: this.timeText(t.createdAt > 0 ? t.createdAt : t.time), showArrow: false })
        if (t.completedAt > 0) {
          SettingRow({ icon: 'check', label: '完成时间', value: this.timeText(t.completedAt), showArrow: false })
        }
        if ((t.resumeMode ?? '').length > 0) {
          SettingRow({
            icon: 'refresh', label: '恢复方式',
            value: t.resumeMode === 'token' ? '断点续传已核验' : (t.resumeMode === 'reparse' ? '重新解析后恢复' : '重新下载'),
            caption: t.resumeMode === 'reparse' ? '未能证明断点续传，已降级处理' : '', showArrow: false
          })
        }
      }

      SettingGroup({ title: '保存位置与来源' }) {
        SettingRow({
          icon: 'files', label: '应用内文件',
          value: t.path.length > 0 ? t.path.split('/').pop() ?? t.path : '尚未生成',
          caption: '仅展示文件名；完整路径可在文件页复制', showArrow: false
        })
        if ((t.exportPath ?? '').length > 0) {
          SettingRow({
            icon: 'download', label: '另存副本',
            value: (t.exportPath ?? '').split('/').pop() ?? '已另存', caption: '保留应用内原始文件', showArrow: false
          })
        }
        if (t.sourceUrl.length > 0) {
          SettingRow({
            icon: 'link', label: '来源链接',
            value: t.sourceUrl.indexOf('magnet:') === 0 ? '磁力链接' : '分享链接',
            caption: '为避免泄露隐私，链接完整内容不在界面中展开', showArrow: false
          })
        }
      }

      if (t.subs && t.subs.length > 0) {
        SettingGroup({ title: '字幕' }) {
          ForEach(t.subs, (sub: SubFile, index: number) => {
            Row({ space: 10 }) {
              AppIcon({ name: 'files', glyphSize: 18, tint: $r('app.color.ds_primary_text') })
              Column({ space: 2 }) {
                Text(sub.name ?? sub.lang ?? ('字幕 ' + (index + 1).toString()))
                  .fontSize(Type.small)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ds_text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if ((sub.path ?? '').length > 0) {
                  Text((sub.path ?? '').split('/').pop() ?? '')
                    .fontSize(11)
                    .fontColor($r('app.color.ds_text_muted'))
                    .maxLines(1)
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              QButton({ label: '导出', icon: 'download', compact: true, primary: false, onPress: () => {
                this.onExportSub(sub.path ?? '', t.title + ' ' + (sub.name ?? ('字幕 ' + (index + 1).toString())));
              } })
            }
            .width('100%')
            .padding({ top: 6, bottom: 6 })
          }, (sub: SubFile, index: number) => (sub.path ?? '') + index.toString())
        }
      }
    }
    .width('100%')
  }

  build() {
    Column() {
      TopBar({ title: '任务详情', subtitle: '下载状态与文件信息', onBack: () => {
        this.onBack();
      } })
      Scroll() {
        Column({ space: 16 }) {
          if (this.task() !== null) {
            this.detailBody(this.task() as DownloadTask)
          } else {
            EmptyState({
              icon: 'tasks',
              title: '任务不存在',
              description: '这条任务记录可能已被移除，下载队列不受影响。',
              actionText: '返回任务列表',
              onAction: () => {
                this.onBack();
              }
            })
          }
          Column().height(32)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 10 })
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
  }
}
