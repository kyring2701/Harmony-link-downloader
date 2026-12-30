import { Radius, Space, Type } from '../../design/Tokens';
import { AppIcon } from './Icon';
import { accentSelectedBg, themeCardBg, themeChipBg } from '../../utils/Theme';

/** Consistent surface hierarchy: flat cards for dense content, restrained glass for chrome/sheets. */
@Component
export struct AppCard {
  @Prop radius: number = Radius.card;
  @Prop pad: number = Space.lg;
  @Prop glass: boolean = false;
  @Prop elevated: boolean = false;
  @Prop accent: boolean = false;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('uiGlassEnabled') uiGlassEnabled: boolean = true;
  @StorageProp('systemDark') systemDark: boolean = false;
  @BuilderParam content: () => void = this.emptyContent;

  @Builder
  emptyContent() {
  }

  build() {
    Column() {
      this.content()
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(this.pad)
    .borderRadius(this.radius)
    .backgroundColor(this.accent ? accentSelectedBg(this.uiAccentColor, this.uiThemeMode) :
      (this.elevated ? themeChipBg(this.uiThemeMode) : themeCardBg(this.uiThemeMode)))
    .border({
      width: this.glass && this.uiGlassEnabled ? 1 : 0,
      color: this.glass ? $r('app.color.ds_glass_stroke') : Color.Transparent
    })
    .backgroundBlurStyle(this.glass && this.uiGlassEnabled ? BlurStyle.Thin : BlurStyle.NONE, {
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1
    })
    .shadow({
      radius: this.elevated ? 18 : 10,
      color: $r('app.color.ds_shadow'),
      offsetX: 0,
      offsetY: this.elevated ? 8 : 3
    })
  }
}

@Component
export struct SectionTitle {
  @Prop title: string = '';
  @Prop caption: string = '';
  @Prop actionText: string = '';
  onAction: () => void = () => {};

  build() {
    Row() {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(Type.card)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
        if (this.caption.length > 0) {
          Text(this.caption)
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.actionText.length > 0) {
        Text(this.actionText)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_primary_text'))
          .padding({ left: 8, right: 2, top: 8, bottom: 8 })
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
  }
}

@Component
export struct PillTag {
  @Prop text: string = '';
  @Prop foreground: ResourceColor = $r('app.color.ds_primary_text');
  @Prop surfaceColor: ResourceColor = $r('app.color.ds_selected_bg');

  build() {
    Text(this.text)
      .fontSize(Type.caption)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.foreground)
      .backgroundColor(this.surfaceColor)
      .padding({ left: 9, right: 9, top: 4, bottom: 4 })
      .borderRadius(Radius.tiny)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }
}

@Component
export struct EmptyState {
  @Prop icon: string = 'files';
  @Prop title: string = '';
  @Prop description: string = '';
  @Prop actionText: string = '';
  onAction: () => void = () => {};

  build() {
    Column({ space: 10 }) {
      Stack() {
        Circle()
          .width(64)
          .height(64)
          .fill($r('app.color.ds_selected_bg'))
        AppIcon({ name: this.icon, glyphSize: 28, tint: $r('app.color.ds_primary') })
      }
      .width(64)
      .height(64)
      Text(this.title)
        .fontSize(Type.card)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ds_text_primary'))
        .textAlign(TextAlign.Center)
      if (this.description.length > 0) {
        Text(this.description)
          .fontSize(Type.small)
          .fontColor($r('app.color.ds_text_body'))
          .textAlign(TextAlign.Center)
          .lineHeight(19)
          .constraintSize({ maxWidth: 290 })
      }
      if (this.actionText.length > 0) {
        Text(this.actionText)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_primary_text'))
          .backgroundColor($r('app.color.ds_selected_bg'))
          .borderRadius(Radius.pill)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ top: 4 })
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .padding({ top: 36, bottom: 32, left: 20, right: 20 })
    .alignItems(HorizontalAlign.Center)
  }
}

@Component
export struct StatusNotice {
  @Prop icon: string = 'cloud';
  @Prop text: string = '';
  @Prop color: ResourceColor = $r('app.color.ds_text_secondary');
  @Prop surfaceColor: ResourceColor = $r('app.color.ds_chip_bg');

  build() {
    Row({ space: 8 }) {
      AppIcon({ name: this.icon, glyphSize: 18, tint: this.color })
      Text(this.text)
        .fontSize(Type.small)
        .fontColor(this.color)
        .lineHeight(18)
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .backgroundColor(this.surfaceColor)
    .borderRadius(14)
  }
}

@Component
export struct TopBar {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  @Prop showBack: boolean = false;
  onBack: () => void = () => {};
  @BuilderParam trailing: () => void = this.noneTrailing;

  @Builder
  noneTrailing() {
  }

  build() {
    Row({ space: 10 }) {
      if (this.showBack) {
        Stack() {
          AppIcon({ name: 'back', glyphSize: 20 })
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor($r('app.color.ds_chip_bg'))
        .onClick(() => {
          this.onBack();
        })
        .accessibilityText('返回')
      }
      Column({ space: 1 }) {
        Text(this.title)
          .fontSize(this.showBack ? Type.card : Type.title)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      this.trailing()
    }
    .width('100%')
    .height(56)
    .padding({ left: Space.page, right: Space.page })
    .alignItems(VerticalAlign.Center)
  }
}
