import { pasteboard, BusinessError } from '@kit.BasicServicesKit';
import { VideoInfo, SubFile } from '../../models/AppModels';
import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { Space, Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, taskStateText } from '../../design/Format';
import { QButton, RoundIconButton } from '../../components/ui/Controls';
import { AppIcon } from '../../components/ui/Icon';
import { VideoCard } from '../../components/ui/VideoCard';
import { accentPrimary, accentPrimaryText, themeChipBg, themePageBg } from '../../utils/Theme';

export interface HomeActions {
  onParse: () => void;
  onCancel: () => void;
  onPasteParse: () => void;
  onBatchParse: () => void;
  onStartDownload: (cardIndex: number, optIndex: number) => void;
  onSelectOption: (cardIndex: number, optIndex: number) => void;
  onOpenGallery: (cardIndex: number) => void;
  onOpenCollection: (cardIndex: number) => void;
  onOpenComments: (cardIndex: number) => void;
  onDanmaku: (cardIndex: number) => void;
  onSaveCover: (cardIndex: number) => void;
  onLoginSite: () => void;
  onOpen: (target: string) => void;
  onOpenTask: (index: number) => void;
  onClearResults: () => void;
}

@Component
export struct HomePage {
  @Link url: string;
  @Link status: string;
  @Prop ready: boolean = false;
  @Link parsing: boolean;
  @Link cards: VideoInfo[];
  @Link selIndices: number[];
  @Link progress: number;
  @Link progressText: string;
  @Link files: string[];
  @Link subtitleFiles: SubFile[];
  @Link note: string;
  @Link batchOpen: boolean;
  @Link batchUrls: string;
  @Link optionCard: number;
  @Prop recent: DownloadTask[] = [];
  @Prop busy: boolean = false;
  @Prop glassEnabled: boolean = true;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('systemDark') systemDark: boolean = false;
  actions: HomeActions = {
    onParse: () => {}, onCancel: () => {}, onPasteParse: () => {}, onBatchParse: () => {},
    onStartDownload: (_cardIndex: number, _optIndex: number) => {},
    onSelectOption: (_cardIndex: number, _optIndex: number) => {},
    onOpenGallery: (_cardIndex: number) => {}, onOpenCollection: (_cardIndex: number) => {},
    onOpenComments: (_cardIndex: number) => {}, onDanmaku: (_cardIndex: number) => {},
    onSaveCover: (_cardIndex: number) => {}, onLoginSite: () => {},
    onOpen: (_target: string) => {}, onOpenTask: (_index: number) => {},
    onClearResults: () => {}
  };
  @State magnetMode: boolean = false;
  @State pasteHint: string = '';
  @State focused: boolean = false;

  private pasteFromBoard(): void {
    try {
      const data = pasteboard.getSystemPasteboard().getDataSync();
      const text = data.getPrimaryText();
      if (!text || text.length === 0) {
        this.pasteHint = '剪贴板里没有文字';
        return;
      }
      this.url = text;
      this.pasteHint = '已粘贴，点击解析即可开始';
    } catch (e) {
      const err = e as BusinessError;
      this.pasteHint = '读取剪贴板失败：' + (err.message ?? '请检查系统权限');
    }
  }

  private placeholder(): string {
    return this.magnetMode ? '粘贴磁力链接或种子内容' : '粘贴链接或分享内容';
  }

  /** 聚焦编辑时随内容自然增高（最多 5 行），离开编辑后收起为紧凑单行。 */
  private inputHeight(): number {
    if (!this.focused) {
      return 50;
    }
    const newlines = this.url.split('\n').length - 1;
    const lines = Math.max(1, Math.min(5, Math.ceil(this.url.length / 40) + newlines));
    return 50 + (lines - 1) * 22;
  }

  private quickSelect(key: string): void {
    if (key === 'batch') {
      this.magnetMode = false;
      this.pasteHint = '';
      this.batchOpen = !this.batchOpen;
    } else if (key === 'magnet') {
      this.magnetMode = true;
      this.batchOpen = false;
      this.pasteHint = '粘贴磁力链接或种子内容后点击解析';
    } else if (key === 'pan') {
      this.magnetMode = false;
      this.batchOpen = false;
      this.pasteHint = '';
      this.actions.onOpen('pan');
    }
  }

  private selectedOptionIndex(cardIndex: number): number {
    const idx = cardIndex < this.selIndices.length ? this.selIndices[cardIndex] : 0;
    if (cardIndex < 0 || cardIndex >= this.cards.length) {
      return 0;
    }
    const count = (this.cards[cardIndex].options ?? []).length;
    return idx >= 0 && idx < count ? idx : 0;
  }

  private isErrorStatus(): boolean {
    const s = this.status;
    return s.indexOf('失败') >= 0 || s.indexOf('错误') >= 0 || s.indexOf('无法') >= 0 ||
      s.indexOf('异常') >= 0 || s.indexOf('尚未就绪') >= 0 || s.indexOf('不可用') >= 0;
  }

  private showStatus(): boolean {
    return !this.parsing && this.ready && this.status.length > 0 &&
      this.status !== '就绪，粘贴链接开始解析' && this.status !== '正在准备下载功能…';
  }

  private fileName(path: string): string {
    const parts = path.split('/');
    return parts.length > 0 ? parts[parts.length - 1] : path;
  }

  private recentIcon(task: DownloadTask): string {
    if (task.state === DownloadTaskState.Completed) {
      return 'check';
    }
    if (task.state === DownloadTaskState.Downloading || task.state === DownloadTaskState.Resolving ||
      task.state === DownloadTaskState.Merging || task.state === DownloadTaskState.Exporting || task.state === DownloadTaskState.Paused) {
      return 'download';
    }
    return 'warning';
  }

  @Builder
  quickAction(key: string, icon: string, label: string) {
    Row({ space: 7 }) {
      AppIcon({
        name: icon,
        glyphSize: 19,
        tint: this.magnetMode && key === 'magnet' || key === 'batch' && this.batchOpen ?
          accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_text_secondary')
      })
      Text(label)
        .fontSize(Type.small)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.magnetMode && key === 'magnet' || key === 'batch' && this.batchOpen ?
          accentPrimaryText(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_text_secondary'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(Color.Transparent)
    .stateStyles({
      pressed: { .backgroundColor($r('app.color.ds_chip_bg')) },
      normal: { .backgroundColor(Color.Transparent) }
    })
    .borderRadius(14)
    .onClick(() => {
      this.quickSelect(key);
    })
    .accessibilityText(label)
  }

  @Builder
  recentRow(task: DownloadTask) {
    Row({ space: 12 }) {
      Stack() {
        AppIcon({ name: this.recentIcon(task), glyphSize: 18, tint: $r('app.color.ds_text_secondary') })
      }
      .width(38)
      .height(38)
      .borderRadius(10)
      .backgroundColor($r('app.color.ds_chip_bg'))
      Column({ space: 3 }) {
        Text(task.title.length > 0 ? task.title : task.filename)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 6 }) {
          Text(taskStateText(task.state))
            .fontSize(Type.caption)
            .fontColor(task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') : $r('app.color.ds_text_body'))
          if (task.state === DownloadTaskState.Downloading) {
            Text(formatSpeed(task.speedBps))
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
          } else if (task.totalBytes > 0) {
            Text(formatBytes(task.totalBytes))
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      AppIcon({ name: 'next', glyphSize: 14, tint: $r('app.color.ds_text_body') })
    }
    .width('100%')
    .height(60)
    .onClick(() => {
      this.actions.onOpen('tasks');
    })
    .accessibilityText(task.title + '，' + taskStateText(task.state))
  }

  @Builder
  batchPanel() {
    Column({ space: 10 }) {
      Row() {
        Text('批量解析')
          .fontSize(Type.cardTitle)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
        Blank()
        Text('每行一个链接')
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_body'))
      }
      .width('100%')
      TextArea({ text: this.batchUrls, placeholder: '一次粘贴多条链接或分享文案' })
        .width('100%')
        .height(104)
        .fontSize(Type.body)
        .fontColor($r('app.color.ds_text_primary'))
        .placeholderColor($r('app.color.ds_text_body'))
        .backgroundColor(themePageBg(this.uiThemeMode))
        .borderRadius(14)
        .padding(12)
        .onChange((value: string) => {
          this.batchUrls = value;
        })
      Row({ space: 8 }) {
        Blank()
        QButton({ label: '收起', primary: false, compact: true, onPress: () => {
          this.batchOpen = false;
        } })
        QButton({ label: '开始解析', icon: 'download', primary: true, compact: true,
          disabled: this.batchUrls.trim().length === 0 || this.parsing || !this.ready,
          onPress: () => {
            this.actions.onBatchParse();
          } })
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .borderRadius(20)
    .backgroundColor($r('app.color.ds_card_bg'))
  }

  build() {
    Scroll() {
      Column() {
        // Single page title, no duplicate app bar, no greeting or engine status badges.
        Row() {
          Text('下载')
            .fontSize(Type.display)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
          Blank()
          Text('历史')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_secondary'))
            .padding({ left: 14, right: 6, top: 10, bottom: 10 })
            .onClick(() => {
              this.actions.onOpen('history');
            })
            .accessibilityText('解析历史')
        }
        .width('100%')
        .padding({ top: 8, bottom: 14 })

        // Primary input surface. Only the parse action is filled brand blue.
        Column() {
          TextArea({ text: this.url, placeholder: this.placeholder() })
            .width('100%')
            .height(this.inputHeight())
            .fontSize(16)
            .fontColor($r('app.color.ds_text_primary'))
            .placeholderColor($r('app.color.ds_text_body'))
            .backgroundColor(Color.Transparent)
            .padding({ left: 14, right: 14, top: 12, bottom: 4 })
            .onFocus(() => {
              this.focused = true;
            })
            .onBlur(() => {
              this.focused = false;
            })
            .onChange((value: string) => {
              this.url = value;
            })
          Row({ space: 4 }) {
            QButton({ label: '粘贴', icon: 'paste', primary: false, compact: true, onPress: () => {
              this.pasteFromBoard();
            } })
            if (this.url.length > 0) {
              RoundIconButton({ icon: 'close', label: '清空输入', plain: true, diameter: 38, onPress: () => {
                this.url = '';
                this.pasteHint = '';
              } })
            }
            Blank()
            if (this.parsing) {
              QButton({ label: '取消', icon: 'close', primary: false, compact: true, onPress: () => {
                this.actions.onCancel();
              } })
            } else {
              QButton({ label: '解析', icon: 'next', primary: true, compact: true,
                disabled: !this.ready || this.url.trim().length === 0,
                onPress: () => {
                  this.actions.onParse();
                } })
            }
          }
          .width('100%')
          .padding({ left: 8, right: 8, top: 2, bottom: 8 })
        }
        .width('100%')
        .borderRadius(22)
        .backgroundColor($r('app.color.ds_card_bg'))
        .border({ width: 1, color: this.focused ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_divider') })

        // Contextual feedback stays inline, so parsing never shifts the whole page.
        if (this.parsing) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
              Text(this.status.length > 0 ? this.status : '正在解析…')
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_secondary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              if (this.progress > 0) {
                Text(Math.round(this.progress).toString() + '%')
                  .fontSize(Type.caption)
                  .fontColor($r('app.color.ds_text_body'))
              }
            }
            .width('100%')
            Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
              .width('100%')
              .height(3)
              .color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
              .backgroundColor(themeChipBg(this.uiThemeMode))
              .style({ strokeWidth: 2, enableSmoothEffect: true })
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12 })
        } else if (!this.ready) {
          Row({ space: 8 }) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color($r('app.color.ds_text_body'))
            Text('正在准备解析功能…')
              .fontSize(Type.small)
              .fontColor($r('app.color.ds_text_body'))
          }
          .width('100%')
          .padding({ left: 14, top: 12 })
        } else if (this.showStatus()) {
          Row({ space: 8 }) {
            AppIcon({
              name: this.isErrorStatus() ? 'warning' : 'info',
              glyphSize: 18,
              tint: this.isErrorStatus() ? $r('app.color.ds_error_text') : $r('app.color.ds_text_body')
            })
            Text(this.status)
              .fontSize(Type.small)
              .fontColor(this.isErrorStatus() ? $r('app.color.ds_error_text') : $r('app.color.ds_text_secondary'))
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 12 })
          .accessibilityText(this.status)
        } else if (this.pasteHint.length > 0) {
          Text(this.pasteHint)
            .fontSize(Type.small)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .padding({ left: 14, top: 12 })
        }

        // Three lightweight, neutral shortcuts on one line.
        Row({ space: 4 }) {
          this.quickAction('batch', 'plus', '批量')
          Column().width(1).height(18).backgroundColor($r('app.color.ds_divider'))
          this.quickAction('pan', 'cloud', '网盘')
          Column().width(1).height(18).backgroundColor($r('app.color.ds_divider'))
          this.quickAction('magnet', 'link', '磁力 / BT')
        }
        .width('100%')
        .padding({ top: 10, bottom: 6 })

        if (this.batchOpen) {
          Column() {
            this.batchPanel()
          }
          .width('100%')
          .padding({ top: 4, bottom: 8 })
        }

        if (this.cards.length > 0) {
          Row() {
            Text('解析结果')
              .fontSize(Type.card)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ds_text_primary'))
            if (this.cards.length > 1) {
              Text(' · ' + this.cards.length.toString())
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_body'))
            }
            Blank()
            Text('清空')
              .fontSize(Type.small)
              .fontColor($r('app.color.ds_text_body'))
              .padding({ left: 12, right: 4, top: 8, bottom: 8 })
              .onClick(() => {
                this.actions.onClearResults();
              })
              .accessibilityText('清空解析结果')
          }
          .width('100%')
          .padding({ top: 20, bottom: 10 })

          Column({ space: 12 }) {
            ForEach(this.cards, (info: VideoInfo, index: number) => {
              VideoCard({
                info: info,
                cardIndex: index,
                selectedOption: this.selectedOptionIndex(index),
                onDownload: () => {
                  this.actions.onStartDownload(index, this.selectedOptionIndex(index));
                },
                onOpenOptions: () => {
                  this.actions.onSelectOption(index, this.selectedOptionIndex(index));
                },
                onGallery: () => {
                  this.actions.onOpenGallery(index);
                },
                onCollection: () => {
                  this.actions.onOpenCollection(index);
                },
                onComments: () => {
                  this.actions.onOpenComments(index);
                },
                onDanmaku: () => {
                  this.actions.onDanmaku(index);
                },
                onSaveCover: () => {
                  this.actions.onSaveCover(index);
                },
                onLogin: () => {
                  this.actions.onLoginSite();
                },
                onPreview: () => {
                  this.actions.onOpenGallery(index);
                }
              })
            }, (info: VideoInfo, index: number) => (info.key ?? 'card') + '-' + index.toString())
          }
          .width('100%')
        }

        if (this.note.length > 0) {
          Text(this.note)
            .fontSize(Type.small)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .padding({ top: 10 })
        }

        if (this.files.length > 0) {
          Column({ space: 4 }) {
            Row() {
              Text('已保存到本地')
                .fontSize(Type.cardTitle)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Blank()
              Text('查看文件')
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_body'))
                .padding({ left: 12, top: 6, bottom: 6 })
                .onClick(() => {
                  this.actions.onOpen('files');
                })
            }
            .width('100%')
            .padding({ bottom: 4 })
            ForEach(this.files, (path: string) => {
              Row({ space: 8 }) {
                AppIcon({ name: 'check', glyphSize: 16, tint: $r('app.color.ds_success_text') })
                Text(this.fileName(path))
                  .fontSize(Type.small)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ top: 6, bottom: 6 })
            }, (path: string) => path)
          }
          .width('100%')
          .padding(14)
          .margin({ top: 14 })
          .borderRadius(18)
          .backgroundColor($r('app.color.ds_card_bg'))
        }

        // Recent items are transfer records, not saved files.
        Row() {
          Text('最近任务')
            .fontSize(Type.card)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
          Blank()
          if (this.recent.length > 0) {
            Row({ space: 2 }) {
              Text('全部')
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_body'))
              AppIcon({ name: 'next', glyphSize: 12, tint: $r('app.color.ds_text_body') })
            }
            .padding({ left: 12, top: 8, bottom: 8 })
            .onClick(() => {
              this.actions.onOpen('tasks');
            })
            .accessibilityText('查看全部任务')
          }
        }
        .width('100%')
        .padding({ top: 22, bottom: 4 })

        if (this.recent.length === 0) {
          Column({ space: 8 }) {
            AppIcon({ name: 'history', glyphSize: 24, tint: $r('app.color.ds_text_body') })
            Text('暂无最近任务')
              .fontSize(Type.small)
              .fontColor($r('app.color.ds_text_body'))
          }
          .width('100%')
          .padding({ top: 28, bottom: 24 })
          .justifyContent(FlexAlign.Center)
        } else {
          Column() {
            ForEach(this.recent.slice(0, 3), (task: DownloadTask) => {
              this.recentRow(task)
            }, (task: DownloadTask) => task.id)
          }
          .width('100%')
        }

        // Lets the last item scroll fully above the floating navigation and mini bar.
        Column().height(158)
      }
      .width('100%')
      .padding({ left: 18, right: 18 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
