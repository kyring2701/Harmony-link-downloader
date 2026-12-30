import { pasteboard, BusinessError } from '@kit.BasicServicesKit';
import { OptionItem, VideoInfo, SubFile } from '../../models/AppModels';
import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { Radius, Space, Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, formatClock, isTaskActive, taskStateText, greetingText } from '../../design/Format';
import { AppCard, EmptyState, PillTag, SectionTitle, StatusNotice } from '../../components/ui/Surfaces';
import { QButton, RoundIconButton } from '../../components/ui/Controls';
import { AppIcon } from '../../components/ui/Icon';
import { VideoCard } from '../../components/ui/VideoCard';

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
}

interface QuickEntry {
  key: string;
  label: string;
  hint: string;
  icon: string;
  tint: ResourceColor;
  bg: ResourceColor;
}

const QUICK_ENTRIES: QuickEntry[] = [
  { key: 'pan', label: '网盘', hint: '解析分享链接', icon: 'cloud', tint: $r('app.color.ds_primary_text'), bg: $r('app.color.ds_selected_bg') },
  { key: 'magnet', label: 'BT / 磁力', hint: '粘贴种子或磁力', icon: 'link', tint: $r('app.color.ds_success_text'), bg: $r('app.color.ds_chip_bg') },
  { key: 'history', label: '历史', hint: '找回解析记录', icon: 'history', tint: $r('app.color.ds_warning_text'), bg: $r('app.color.ds_chip_bg') },
  { key: 'media', label: '媒体工具', hint: '提取与合流', icon: 'media', tint: $r('app.color.ds_primary_text'), bg: $r('app.color.ds_chip_bg') },
  { key: 'favorites', label: '收藏夹', hint: '常看的内容', icon: 'star', tint: $r('app.color.ds_warning_text'), bg: $r('app.color.ds_chip_bg') }
];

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
  actions: HomeActions = {
    onParse: () => {}, onCancel: () => {}, onPasteParse: () => {}, onBatchParse: () => {},
    onStartDownload: (cardIndex: number, optIndex: number) => {},
    onSelectOption: (cardIndex: number, optIndex: number) => {},
    onOpenGallery: (cardIndex: number) => {}, onOpenCollection: (cardIndex: number) => {},
    onOpenComments: (cardIndex: number) => {}, onDanmaku: (cardIndex: number) => {},
    onSaveCover: (cardIndex: number) => {}, onLoginSite: () => {},
    onOpen: (target: string) => {}, onOpenTask: (index: number) => {}
  };
  @State magnetMode: boolean = false;
  @State pasteHint: string = '';

  private greeting(): string {
    return greetingText(new Date().getHours());
  }

  private pasteFromBoard(): void {
    try {
      const data = pasteboard.getSystemPasteboard().getDataSync();
      const text = data.getPrimaryText();
      if (!text || text.length === 0) {
        this.pasteHint = '剪贴板里没有文字，请先复制分享链接';
        return;
      }
      this.url = text;
      this.pasteHint = '已从剪贴板粘贴，可继续编辑或直接解析';
    } catch (e) {
      const err = e as BusinessError;
      this.pasteHint = '读取剪贴板失败：' + (err.message ?? '请检查系统权限');
    }
  }

  private optionOf(cardIndex: number): VideoInfo {
    if (cardIndex >= 0 && cardIndex < this.cards.length) {
      return this.cards[cardIndex];
    }
    return {};
  }

  private selectedOptionIndex(cardIndex: number): number {
    const idx = cardIndex < this.selIndices.length ? this.selIndices[cardIndex] : 0;
    const count = (this.optionOf(cardIndex).options ?? []).length;
    return idx >= 0 && idx < count ? idx : 0;
  }

  private optionTitle(opt: OptionItem): string {
    return (opt.label ?? '').length > 0 ? (opt.label ?? '默认清晰度') : '默认清晰度';
  }

  private optionDetail(opt: OptionItem): string {
    const parts: string[] = [];
    if ((opt.tag ?? '').length > 0) {
      parts.push(opt.tag ?? '');
    }
    if ((opt.format ?? '').length > 0) {
      parts.push((opt.format ?? '').toUpperCase());
    }
    if ((opt.size ?? 0) > 0) {
      parts.push(formatBytes(opt.size));
    }
    if (opt.kind === 'audio') {
      parts.push('仅音频');
    }
    return parts.join(' · ');
  }

  @Builder
  quickItem(item: QuickEntry) {
    Column({ space: 6 }) {
      Stack() {
        AppIcon({ name: item.icon, glyphSize: 21, tint: item.tint })
      }
      .width(46)
      .height(46)
      .borderRadius(16)
      .backgroundColor(item.bg)
      Text(item.label)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ds_text_secondary'))
        .maxLines(1)
    }
    .width(68)
    .padding({ top: 4, bottom: 4 })
    .onClick(() => {
      if (item.key === 'magnet') {
        this.magnetMode = true;
        this.pasteHint = '在输入框中粘贴磁力链接或种子内容后解析';
      } else {
        this.magnetMode = false;
        this.actions.onOpen(item.key);
      }
    })
    .accessibilityText(item.label)
  }

  @Builder
  recentRow(task: DownloadTask, index: number) {
    Row({ space: 11 }) {
      Stack() {
        AppIcon({
          name: task.state === DownloadTaskState.Completed ? 'check' : 'download',
          glyphSize: 18,
          tint: task.state === DownloadTaskState.Completed ? $r('app.color.ds_success_text') : $r('app.color.ds_primary_text')
        })
      }
      .width(38)
      .height(38)
      .borderRadius(13)
      .backgroundColor(task.state === DownloadTaskState.Completed ? $r('app.color.ds_chip_bg') : $r('app.color.ds_selected_bg'))
      Column({ space: 4 }) {
        Text(task.title.length > 0 ? task.title : task.filename)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row({ space: 6 }) {
          Text(taskStateText(task.state))
            .fontSize(11)
            .fontColor(task.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') : $r('app.color.ds_text_body'))
          if (task.state === DownloadTaskState.Downloading) {
            Text(formatSpeed(task.speedBps))
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
          } else if (task.totalBytes > 0) {
            Text(formatBytes(task.totalBytes))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (isTaskActive(task.state)) {
        Text(task.progress.toString() + '%')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_primary_text'))
      } else {
        AppIcon({ name: 'next', glyphSize: 16, tint: $r('app.color.ds_text_muted') })
      }
    }
    .width('100%')
    .padding({ top: 9, bottom: 9 })
    .onClick(() => {
      this.actions.onOpenTask(index);
    })
  }

  @Builder
  optionSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Row()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.optionCard = -1;
        })
      Column({ space: 12 }) {
        Column()
          .width(38)
          .height(4)
          .borderRadius(2)
          .backgroundColor($r('app.color.ds_divider'))
        Row() {
          Column({ space: 2 }) {
            Text('选择清晰度')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ds_text_primary'))
            Text(this.optionOf(this.optionCard).title ?? '解析结果')
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          RoundIconButton({ icon: 'close', label: '关闭清晰度选择', onPress: () => {
            this.optionCard = -1;
          } })
        }
        .width('100%')
        List({ space: 8 }) {
          ForEach(this.optionOf(this.optionCard).options ?? [], (opt: OptionItem, index: number) => {
            ListItem() {
              Row({ space: 10 }) {
                Stack() {
                  if (this.selectedOptionIndex(this.optionCard) === index) {
                    AppIcon({ name: 'check', glyphSize: 16, tint: $r('app.color.ds_on_primary') })
                  }
                }
                .width(24)
                .height(24)
                .borderRadius(12)
                .backgroundColor(this.selectedOptionIndex(this.optionCard) === index ?
                  $r('app.color.ds_button') : $r('app.color.ds_chip_bg'))
                Column({ space: 2 }) {
                  Text(this.optionTitle(opt))
                    .fontSize(Type.body)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.ds_text_primary'))
                    .maxLines(2)
                  if (this.optionDetail(opt).length > 0) {
                    Text(this.optionDetail(opt))
                      .fontSize(Type.caption)
                      .fontColor($r('app.color.ds_text_body'))
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (this.selectedOptionIndex(this.optionCard) === index) {
                  PillTag({ text: '当前' })
                }
              }
              .width('100%')
              .padding(14)
              .borderRadius(18)
              .backgroundColor(this.selectedOptionIndex(this.optionCard) === index ?
                $r('app.color.ds_selected_bg') : $r('app.color.ds_card_bg'))
              .onClick(() => {
                this.actions.onSelectOption(this.optionCard, index);
              })
            }
          }, (opt: OptionItem, index: number) => (opt.choice ?? '') + index.toString())
        }
        .width('100%')
        .constraintSize({ maxHeight: 360 })
        .scrollBar(BarState.Off)
        QButton({ label: '使用所选清晰度下载', icon: 'download', primary: true, disabled: (this.optionOf(this.optionCard).options ?? []).length === 0, onPress: () => {
          const card = this.optionCard;
          this.optionCard = -1;
          this.actions.onStartDownload(card, this.selectedOptionIndex(card));
        } })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 26 })
      .backgroundColor($r('app.color.ds_surface_elevated'))
      .backgroundBlurStyle(BlurStyle.Thin, {
        colorMode: ThemeColorMode.SYSTEM,
        adaptiveColor: AdaptiveColor.DEFAULT,
        scale: 1
      })
      .borderRadius({ topLeft: Radius.sheet, topRight: Radius.sheet })
      .border({ width: { top: 1 }, color: $r('app.color.ds_glass_stroke') })
      .shadow({ radius: 30, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: -8 })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column({ space: 18 }) {
          Row({ space: 12 }) {
            Stack() {
              AppIcon({ name: 'download', glyphSize: 24, tint: $r('app.color.ds_on_primary') })
            }
            .width(48)
            .height(48)
            .borderRadius(16)
            .linearGradient({ angle: 135, colors: [[$r('app.color.ds_primary'), 0], [$r('app.color.ds_button'), 1]] })
            .shadow({ radius: 16, color: $r('app.color.ds_ambient'), offsetX: 0, offsetY: 6 })
            Column({ space: 2 }) {
              Text('LinkDown')
                .fontSize(Type.display)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Text(this.greeting())
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_body'))
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Row({ space: 5 }) {
              Circle()
                .width(7)
                .height(7)
                .fill(this.ready ? $r('app.color.ds_success') : $r('app.color.ds_warning'))
              Text(this.ready ? '已就绪' : '启动中')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_secondary'))
            }
            .padding({ left: 9, right: 10, top: 6, bottom: 6 })
            .borderRadius(14)
            .backgroundColor($r('app.color.ds_glass_tint'))
            .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE)
          }
          .width('100%')
          .padding({ top: 10 })

          AppCard({ radius: Radius.hero, pad: 16, glass: true, elevated: true }) {
            Row() {
              Text(this.magnetMode ? '磁力 / BT 任务' : '粘贴分享链接')
                .fontSize(Type.caption)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_primary_text'))
              Blank()
              Text('支持多行与分享文案')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_muted'))
                .onClick(() => {
                  this.batchOpen = !this.batchOpen;
                })
            }
            .width('100%')
            TextArea({
              text: this.url,
              placeholder: this.magnetMode ? '粘贴 magnet:?xt=... 或种子输入' : '粘贴视频、图文或分享文本，自动识别链接…'
            })
              .fontSize(Type.body)
              .fontColor($r('app.color.ds_text_primary'))
              .placeholderColor($r('app.color.ds_text_muted'))
              .backgroundColor(Color.Transparent)
              .width('100%')
              .height(92)
              .padding({ left: 0, right: 0, top: 8, bottom: 4 })
              .onChange((value: string) => {
                this.url = value;
                this.pasteHint = '';
              })
            Row({ space: 8 }) {
              QButton({ label: '粘贴', icon: 'paste', primary: false, compact: true, onPress: () => {
                this.pasteFromBoard();
              } })
              QButton({ label: '清空', icon: 'close', primary: false, compact: true, disabled: this.url.length === 0, onPress: () => {
                this.url = '';
                this.pasteHint = '';
              } })
              Blank()
              Text('多链接').fontSize(12)
                .fontColor(this.batchOpen ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))
                .padding({ left: 6, right: 2, top: 7, bottom: 7 })
                .onClick(() => {
                  this.batchOpen = !this.batchOpen;
                })
              QButton({
                label: this.parsing ? '取消解析' : '解析',
                icon: this.parsing ? 'close' : 'cloud',
                primary: !this.parsing,
                compact: true,
                disabled: !this.ready && !this.parsing,
                onPress: () => {
                  if (this.parsing) {
                    this.actions.onCancel();
                  } else {
                    this.actions.onParse();
                  }
                }
              })
            }
            .width('100%')
            .margin({ top: 6 })
            if (this.pasteHint.length > 0) {
              Text(this.pasteHint)
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
                .margin({ top: 8 })
            }
          }

          Scroll() {
            Row({ space: 8 }) {
              ForEach(QUICK_ENTRIES, (item: QuickEntry) => {
                this.quickItem(item)
              }, (item: QuickEntry) => item.key)
            }
          }
          .scrollable(ScrollDirection.Horizontal)
          .scrollBar(BarState.Off)
          .width('100%')
          .padding({ left: 2, right: 2 })

          if (!this.ready || this.parsing || this.progressText.length > 0 || this.status.length > 0) {
            AppCard({ radius: 18, pad: 12 }) {
              Row({ space: 10 }) {
                if (this.parsing) {
                  LoadingProgress()
                    .width(18)
                    .height(18)
                    .color($r('app.color.ds_primary'))
                } else {
                  AppIcon({ name: 'cloud', glyphSize: 18, tint: $r('app.color.ds_text_secondary') })
                }
                Text(this.status.length > 0 ? this.status : '正在准备解析服务…')
                  .fontSize(Type.caption)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .lineHeight(18)
                  .layoutWeight(1)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                if (this.parsing) {
                  Text((this.progress >= 0 ? this.progress.toString() : '0') + '%')
                    .fontSize(Type.caption)
                    .fontWeight(FontWeight.Bold)
                    .fontColor($r('app.color.ds_primary_text'))
                }
              }
              if (this.parsing) {
                Progress({ value: Math.max(0, Math.min(100, this.progress)), total: 100, type: ProgressType.Linear })
                  .color($r('app.color.ds_primary'))
                  .backgroundColor($r('app.color.ds_chip_bg'))
                  .height(4)
                  .width('100%')
                  .margin({ top: 10 })
                  .style({ strokeWidth: 4 })
              }
            }
          }

          if (this.batchOpen) {
            AppCard({ radius: 20, pad: 14, accent: true }) {
              Text('批量解析')
                .fontSize(Type.body)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Text('每行一个链接；自动去重并依次解析，第一条直接进入下载。')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .margin({ top: 3, bottom: 8 })
              TextArea({ text: this.batchUrls, placeholder: '每行粘贴一个链接' })
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_primary'))
                .placeholderColor($r('app.color.ds_text_muted'))
                .backgroundColor($r('app.color.ds_input_bg'))
                .borderRadius(14)
                .height(92)
                .padding(10)
                .onChange((value: string) => {
                  this.batchUrls = value;
                })
              Row({ space: 8 }) {
                QButton({ label: '关闭', primary: false, compact: true, onPress: () => {
                  this.batchOpen = false;
                } })
                QButton({ label: '批量解析', icon: 'download', primary: true, compact: true, disabled: this.batchUrls.trim().length === 0 || this.parsing, onPress: () => {
                  this.actions.onBatchParse();
                } })
              }
              .justifyContent(FlexAlign.End)
              .width('100%')
              .margin({ top: 10 })
            }
          }

          if (this.cards.length > 0) {
            SectionTitle({ title: '解析结果', caption: this.cards.length.toString() + ' 个视频', actionText: '清空结果' })
            ForEach(this.cards, (info: VideoInfo, index: number) => {
              VideoCard({
                info: info,
                cardIndex: index,
                selectedOption: this.selectedOptionIndex(index),
                onDownload: () => {
                  const opt = this.selectedOptionIndex(index);
                  this.actions.onStartDownload(index, opt);
                },
                onOpenOptions: () => {
                  this.optionCard = index;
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
                }
              })
            }, (info: VideoInfo, index: number) => (info.video_key ?? info.url ?? '') + '|' + index.toString())
          } else if (this.ready && !this.parsing && this.status.length > 0) {
            StatusNotice({
              icon: 'link',
              text: '粘贴链接即可解析。B站分享文案、b23.tv 短链、多行链接都由现有解析服务处理。',
              color: $r('app.color.ds_text_secondary'),
              surfaceColor: $r('app.color.ds_chip_bg')
            })
          }

          if (this.files.length > 0 || this.subtitleFiles.length > 0) {
            AppCard({ radius: Radius.card, pad: 14, glass: this.glassEnabled }) {
              Row({ space: 8 }) {
                AppIcon({ name: 'check', glyphSize: 18, tint: $r('app.color.ds_success_text') })
                Text('已保存到本地')
                  .fontSize(Type.body)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ds_text_primary'))
                Blank()
                Text('查看文件')
                  .fontSize(Type.caption)
                  .fontColor($r('app.color.ds_primary_text'))
                  .onClick(() => {
                    this.actions.onOpen('files');
                  })
              }
              ForEach(this.files, (file: string) => {
                Text(file.split('/').pop() ?? file)
                  .fontSize(Type.caption)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 8 })
              }, (file: string) => file)
              if (this.note.length > 0) {
                Text(this.note)
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
                  .margin({ top: 8 })
              }
            }
          }

          if (this.recent.length > 0) {
            SectionTitle({ title: '最近任务', caption: '下载队列的实时状态', actionText: '全部任务' })
            AppCard({ radius: Radius.card, pad: 12 }) {
              ForEach(this.recent, (task: DownloadTask, index: number) => {
                this.recentRow(task, index)
              }, (task: DownloadTask) => task.id + '|' + task.state + '|' +
                task.downloadedBytes.toString() + '|' + task.totalBytes.toString() + '|' +
                task.speedBps.toString() + '|' + task.status)
            }
          } else if (this.cards.length === 0) {
            EmptyState({
              icon: 'download',
              title: '把喜欢的内容，留在本地',
              description: '视频、图文、网盘分享与磁力链接，都可以从上方开始。下载进度会在这里持续同步。'
            })
          }

          Column().width('100%').height(104)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (this.optionCard >= 0) {
        this.optionSheet()
      }
    }
    .width('100%')
    .height('100%')
  }
}
