import { curves } from '@kit.ArkUI';
import { OptionItem, VideoInfo } from '../../models/AppModels';
import { formatBytes, formatClock } from '../../design/Format';
import { Motion, Type } from '../../design/Tokens';
import { AppIcon } from './Icon';

@Component
export struct VideoCard {
  @Prop info: VideoInfo = {};
  @Prop cardIndex: number = 0;
  @Prop selectedOption: number = 0;
  @State pressed: boolean = false;
  onDownload: () => void = () => {};
  onOpenOptions: () => void = () => {};
  onGallery: () => void = () => {};
  onCollection: () => void = () => {};
  onComments: () => void = () => {};
  onDanmaku: () => void = () => {};
  onSaveCover: () => void = () => {};
  onLogin: () => void = () => {};
  onPreview: () => void = () => {};

  private currentOption(): OptionItem {
    const opts = this.info.options ?? [];
    if (opts.length === 0) {
      return {};
    }
    const idx = this.selectedOption >= 0 && this.selectedOption < opts.length ? this.selectedOption : 0;
    return opts[idx];
  }

  private metaLine(): string {
    let out = this.info.platform ?? '';
    if ((this.info.uploader ?? '').length > 0) {
      out = (out.length > 0 ? out + ' · ' : '') + (this.info.uploader ?? '');
    }
    if ((this.info.duration ?? 0) > 0) {
      out = (out.length > 0 ? out + ' · ' : '') + formatClock(this.info.duration ?? 0);
    }
    return out;
  }

  private optionValue(): string {
    const opt = this.currentOption();
    const label = (opt.label ?? '').length > 0 ? (opt.label ?? '') : '默认清晰度';
    const parts: string[] = [label];
    if ((opt.format ?? '').length > 0) {
      parts.push((opt.format ?? '').toUpperCase());
    }
    if ((opt.size ?? 0) > 0) {
      parts.push(formatBytes(opt.size ?? 0));
    }
    if (opt.kind === 'audio') {
      parts.push('仅音频');
    }
    return parts.join(' · ');
  }

  private hasMetaActions(): boolean {
    return (this.info.vd_gallery ?? []).length > 0 || this.info.collection !== undefined ||
      (this.info.comment_count ?? 0) > 0 || this.info.danmaku === true ||
      (this.info.platform ?? '').indexOf('微信') >= 0 || (this.info.thumbnail ?? '').length > 0;
  }

  @Builder
  metaAction(icon: string, label: string, tap: () => void) {
    Row({ space: 4 }) {
      AppIcon({ name: icon, glyphSize: 14, tint: $r('app.color.ds_text_body') })
      Text(label)
        .fontSize(Type.caption)
        .fontColor($r('app.color.ds_text_body'))
    }
    .height(34)
    .padding({ left: 7, right: 9 })
    .borderRadius(10)
    .onClick(() => {
      tap();
    })
    .accessibilityText(label)
  }

  build() {
    Column() {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          if ((this.info.thumbnail ?? '').length > 0) {
            Image(this.info.thumbnail)
              .width(112)
              .height(72)
              .objectFit(ImageFit.Cover)
              .borderRadius(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .onClick(() => {
                this.onPreview();
              })
          } else {
            Column() {
              AppIcon({ name: 'media', glyphSize: 24, tint: $r('app.color.ds_text_body') })
            }
            .width(112)
            .height(72)
            .borderRadius(12)
            .justifyContent(FlexAlign.Center)
            .backgroundColor($r('app.color.ds_chip_bg'))
          }
          if ((this.info.duration ?? 0) > 0) {
            Text(formatClock(this.info.duration ?? 0))
              .fontSize(10)
              .fontColor(Color.White)
              .backgroundColor('#99000000')
              .borderRadius(5)
              .padding({ left: 5, right: 5, top: 2, bottom: 2 })
              .margin({ right: 5, bottom: 5 })
          }
        }
        .width(112)
        .height(72)

        Column({ space: 5 }) {
          Text((this.info.title ?? '').length > 0 ? (this.info.title ?? '') : '未命名内容')
            .fontSize(Type.cardTitle)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(21)
            .width('100%')
          if (this.metaLine().length > 0) {
            Text(this.metaLine())
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          if ((this.info.subs ?? []).length > 0) {
            Text('含 ' + (this.info.subs ?? []).length.toString() + ' 条字幕')
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_body'))
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      if ((this.info.notice ?? '').length > 0) {
        Row({ space: 6 }) {
          AppIcon({ name: 'warning', glyphSize: 15, tint: $r('app.color.ds_warning_text') })
          Text(this.info.notice)
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_warning_text'))
            .lineHeight(18)
            .layoutWeight(1)
        }
        .width('100%')
        .margin({ top: 10 })
      }

      // One quiet selector row; advanced parameters stay in the options sheet.
      Row({ space: 10 }) {
        AppIcon({ name: 'media', glyphSize: 19, tint: $r('app.color.ds_text_secondary') })
        Column({ space: 1 }) {
          Text('清晰度与格式')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
          Text(this.optionValue())
            .fontSize(Type.small)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        AppIcon({ name: 'next', glyphSize: 14, tint: $r('app.color.ds_text_body') })
      }
      .width('100%')
      .height(50)
      .padding({ left: 12, right: 12 })
      .margin({ top: 12 })
      .borderRadius(14)
      .backgroundColor($r('app.color.ds_page_bg'))
      .onClick(() => {
        this.onOpenOptions();
      })
      .accessibilityText('选择清晰度，当前 ' + this.optionValue())

      Row({ space: 8 }) {
        AppIcon({ name: 'download', glyphSize: 18, tint: $r('app.color.ds_on_primary') })
        Text('下载')
          .fontSize(Type.body)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_on_primary'))
      }
      .width('100%')
      .height(48)
      .justifyContent(FlexAlign.Center)
      .borderRadius(24)
      .backgroundColor($r('app.color.ds_button'))
      .margin({ top: 10 })
      .scale({ x: this.pressed ? 0.975 : 1, y: this.pressed ? 0.975 : 1 })
      .animation({ duration: Motion.press, curve: curves.springMotion(0.24, 0.74, 0.16) })
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressed = false;
        }
      })
      .onClick(() => {
        this.onDownload();
      })
      .accessibilityText('下载 ' + this.optionValue())

      if (this.hasMetaActions()) {
        Scroll() {
          Row({ space: 2 }) {
            if ((this.info.vd_gallery ?? []).length > 0) {
              this.metaAction('files', '选图 ' + (this.info.vd_gallery ?? []).length.toString(), () => {
                this.onGallery();
              })
            }
            if (this.info.collection !== undefined) {
              this.metaAction('entries', '选集', () => {
                this.onCollection();
              })
            }
            if ((this.info.comment_count ?? 0) > 0) {
              this.metaAction('comment', '评论', () => {
                this.onComments();
              })
            }
            if (this.info.danmaku === true) {
              this.metaAction('media', '弹幕', () => {
                this.onDanmaku();
              })
            }
            if ((this.info.thumbnail ?? '').length > 0) {
              this.metaAction('download', '保存封面', () => {
                this.onSaveCover();
              })
            }
            if ((this.info.platform ?? '').indexOf('微信') >= 0) {
              this.metaAction('account', '微信登录', () => {
                this.onLogin();
              })
            }
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .margin({ top: 4 })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(20)
    .backgroundColor($r('app.color.ds_card_bg'))
  }
}
