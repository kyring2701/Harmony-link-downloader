import { OptionItem, VideoInfo } from '../../models/AppModels';
import { formatClock } from '../../design/Format';
import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard, PillTag } from './Surfaces';
import { QButton } from './Controls';
import { AppIcon } from './Icon';

@Component
export struct VideoCard {
  @Prop info: VideoInfo = {};
  @Prop cardIndex: number = 0;
  @Prop selectedOption: number = 0;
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

  private subtitle(): string {
    let out = this.info.platform ?? '';
    if ((this.info.uploader ?? '').length > 0) {
      out = (out.length > 0 ? out + ' · ' : '') + (this.info.uploader ?? '');
    }
    if ((this.info.duration ?? 0) > 0) {
      out = (out.length > 0 ? out + ' · ' : '') + formatClock(this.info.duration);
    }
    return out.length > 0 ? out : '已解析视频';
  }

  @Builder
  metaAction(icon: string, label: string, tap: () => void) {
    Row({ space: 4 }) {
      AppIcon({ name: icon, glyphSize: 14, tint: $r('app.color.ds_text_secondary') })
      Text(label)
        .fontSize(12)
        .fontColor($r('app.color.ds_text_secondary'))
    }
    .padding({ left: 8, right: 8, top: 5, bottom: 5 })
    .borderRadius(Radius.tiny)
    .backgroundColor($r('app.color.ds_chip_bg'))
    .onClick(() => {
      tap();
    })
  }

  build() {
    AppCard({ radius: Radius.card, pad: 14, elevated: true }) {
      Row({ space: 12 }) {
        Stack({ alignContent: Alignment.Center }) {
          if ((this.info.thumbnail ?? '').length > 0) {
            Image(this.info.thumbnail)
              .width(116)
              .height(74)
              .objectFit(ImageFit.Cover)
              .borderRadius(14)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .onClick(() => {
                this.onPreview();
              })
          } else {
            Column()
              .width(116)
              .height(74)
              .borderRadius(14)
              .linearGradient({
                angle: 135,
                colors: [[$r('app.color.ds_selected_bg'), 0], [$r('app.color.ds_chip_bg'), 1]]
              })
          }
          Stack() {
            AppIcon({ name: 'play', glyphSize: 15, tint: Color.White })
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor('#66000000')
          .onClick(() => {
            this.onPreview();
          })
          if ((this.info.duration ?? 0) > 0) {
            Text(formatClock(this.info.duration))
              .fontSize(10)
              .fontColor(Color.White)
              .backgroundColor('#99000000')
              .borderRadius(6)
              .padding({ left: 5, right: 5, top: 2, bottom: 2 })
              .position({ x: 62, y: 48 })
          }
        }
        .width(116)
        .height(74)

        Column({ space: 6 }) {
          Text((this.info.title ?? '').length > 0 ? (this.info.title ?? '') : '未命名视频')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .lineHeight(21)
          Text(this.subtitle())
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: 6 }) {
            PillTag({ text: this.currentOption().label ?? '默认清晰度' })
            if ((this.currentOption().format ?? '').length > 0) {
              PillTag({
                text: (this.currentOption().format ?? '').toUpperCase(),
                foreground: $r('app.color.ds_text_secondary'),
                surfaceColor: $r('app.color.ds_chip_bg')
              })
            }
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')

      if ((this.info.notice ?? '').length > 0) {
        Text(this.info.notice)
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_warning_text'))
          .backgroundColor($r('app.color.ds_warning_bg'))
          .borderRadius(10)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .margin({ top: 10 })
          .width('100%')
      }

      if ((this.info.subs ?? []).length > 0) {
        Text('可用字幕 ' + (this.info.subs ?? []).length.toString() + ' 条')
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_success_text'))
          .margin({ top: 8 })
      }

      Row({ space: 8 }) {
        Row({ space: 6 }) {
          AppIcon({ name: 'media', glyphSize: 16, tint: $r('app.color.ds_primary_text') })
          Text(this.currentOption().label ?? '选择清晰度')
            .fontSize(Type.small)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_primary_text'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          AppIcon({ name: 'next', glyphSize: 13, tint: $r('app.color.ds_primary_text') })
        }
        .layoutWeight(1)
        .height(40)
        .padding({ left: 12, right: 10 })
        .borderRadius(Radius.pill)
        .backgroundColor($r('app.color.ds_selected_bg'))
        .onClick(() => {
          this.onOpenOptions();
        })
        .accessibilityText('选择清晰度')
        QButton({ label: '下载', icon: 'download', primary: true, compact: true, onPress: () => {
          this.onDownload();
        } })
      }
      .width('100%')
      .margin({ top: 12 })

      if ((this.info.vd_gallery ?? []).length > 0 || this.info.collection !== undefined ||
        (this.info.comment_count ?? 0) > 0 || this.info.danmaku === true ||
        (this.info.platform ?? '').indexOf('微信') >= 0) {
        Scroll() {
          Row({ space: 6 }) {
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
            this.metaAction('download', '保存封面', () => {
              this.onSaveCover();
            })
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
        .margin({ top: 9 })
      }
    }
  }
}
