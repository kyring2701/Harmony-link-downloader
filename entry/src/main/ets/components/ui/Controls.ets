import { curves } from '@kit.ArkUI';
import { Motion, Radius, Space, Type } from '../../design/Tokens';
import { AppIcon } from './Icon';
import { accentPrimary, themeChipBg } from '../../utils/Theme';

/** Primary/secondary action with a spring press response; cancellation and finger-out always restore. */
@Component
export struct QButton {
  @Prop label: string = '';
  @Prop icon: string = '';
  @Prop primary: boolean = true;
  @Prop disabled: boolean = false;
  @Prop loading: boolean = false;
  @Prop compact: boolean = false;
  @Prop danger: boolean = false;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('uiReduceMotion') uiReduceMotion: boolean = false;
  @StorageProp('systemDark') systemDark: boolean = false;
  @State pressed: boolean = false;
  onPress: () => void = () => {};

  build() {
    Row({ space: 7 }) {
      if (this.icon.length > 0) {
        AppIcon({
          name: this.icon,
          glyphSize: this.compact ? 16 : 19,
          tint: this.primary ? $r('app.color.ds_on_primary') :
            (this.danger ? $r('app.color.ds_error_text') : $r('app.color.ds_text_primary'))
        })
      }
      Text(this.loading ? (this.label.length > 0 ? this.label + '中…' : '处理中…') : this.label)
        .fontSize(this.compact ? Type.small : Type.body)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.primary ? $r('app.color.ds_on_primary') :
          (this.danger ? $r('app.color.ds_error_text') : $r('app.color.ds_text_primary')))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .justifyContent(FlexAlign.Center)
    .width(this.compact ? undefined : '100%')
    .height(this.compact ? 40 : 50)
    .padding({ left: this.compact ? 16 : 20, right: this.compact ? 16 : 20 })
    .borderRadius(Radius.pill)
    .backgroundColor(this.primary ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : themeChipBg(this.uiThemeMode))
    .opacity(this.disabled || this.loading ? 0.38 : 1)
    .scale({ x: this.pressed ? 0.96 : 1, y: this.pressed ? 0.96 : 1 })
    .animation({ curve: curves.springMotion(0.24, 0.72, 0.15), duration: this.uiReduceMotion ? 0 : Motion.press })
    .onTouch((event: TouchEvent) => {
      if (this.disabled || this.loading) {
        this.pressed = false;
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (!this.disabled && !this.loading) {
        this.onPress();
      }
    })
    .accessibilityGroup(true)
    .accessibilityText(this.label)
  }
}

@Component
export struct RoundIconButton {
  @Prop icon: string = 'more';
  @Prop diameter: number = 40;
  @Prop disabled: boolean = false;
  @Prop glass: boolean = false;
  @Prop plain: boolean = false;
  @Prop label: string = '';
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiReduceMotion') uiReduceMotion: boolean = false;
  @StorageProp('systemDark') systemDark: boolean = false;
  @State pressed: boolean = false;
  onPress: () => void = () => {};

  build() {
    Stack() {
      AppIcon({ name: this.icon, glyphSize: Math.round(this.diameter * 0.48) })
    }
    .width(this.diameter)
    .height(this.diameter)
    .borderRadius(this.diameter / 2)
    .backgroundColor(this.plain ? Color.Transparent : (this.glass ? $r('app.color.ds_glass_tint') : themeChipBg(this.uiThemeMode)))
    .border({ width: this.glass ? 1 : 0, color: this.glass ? $r('app.color.ds_glass_stroke') : Color.Transparent })
    .backgroundBlurStyle(this.glass ? BlurStyle.Thin : BlurStyle.NONE)
    .opacity(this.disabled ? 0.4 : 1)
    .scale({ x: this.pressed ? 0.92 : 1, y: this.pressed ? 0.92 : 1 })
    .animation({ curve: curves.springMotion(0.24, 0.7, 0.15), duration: this.uiReduceMotion ? 0 : Motion.press })
    .onTouch((event: TouchEvent) => {
      if (this.disabled) {
        this.pressed = false;
        return;
      }
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      if (!this.disabled) {
        this.onPress();
      }
    })
    .accessibilityText(this.label.length > 0 ? this.label : this.icon)
  }
}

@Component
export struct SearchField {
  @Link value: string;
  @Prop placeholder: string = '搜索';
  onSearch: (text: string) => void = (text: string) => {};

  build() {
    Row({ space: 8 }) {
      AppIcon({ name: 'search', glyphSize: 18, tint: $r('app.color.ds_text_muted') })
      TextInput({ text: this.value, placeholder: this.placeholder })
        .fontSize(Type.body)
        .fontColor($r('app.color.ds_text_primary'))
        .placeholderColor($r('app.color.ds_text_muted'))
        .backgroundColor(Color.Transparent)
        .height(44)
        .layoutWeight(1)
        .padding({ left: 0, right: 0 })
        .onChange((text: string) => {
          this.value = text;
          this.onSearch(text);
        })
      if (this.value.length > 0) {
        AppIcon({ name: 'close', glyphSize: 16, tint: $r('app.color.ds_text_muted') })
          .padding(6)
          .onClick(() => {
            this.value = '';
            this.onSearch('');
          })
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: 14, right: 10 })
    .backgroundColor($r('app.color.ds_input_bg'))
    .borderRadius(14)
  }
}

@Component
export struct FilterTabs {
  @Link selected: number;
  @Prop labels: string[] = [];
  onChange: (index: number) => void = (index: number) => {};

  build() {
    Scroll() {
      Row({ space: 2 }) {
        ForEach(this.labels, (label: string, index: number) => {
          Column({ space: 5 }) {
            Text(label)
              .fontSize(Type.body)
              .fontWeight(this.selected === index ? FontWeight.Bold : FontWeight.Regular)
              .fontColor(this.selected === index ? $r('app.color.ds_text_primary') : $r('app.color.ds_text_body'))
              .maxLines(1)
            Column()
              .width(18)
              .height(3)
              .borderRadius(2)
              .backgroundColor(this.selected === index ? $r('app.color.ds_primary') : Color.Transparent)
              .animation({ duration: Motion.fast, curve: curves.cubicBezierCurve(0.2, 0.8, 0.2, 1.0) })
          }
            .constraintSize({ minWidth: 48 })
            .height(42)
            .padding({ left: 10, right: 10 })
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              if (this.selected !== index) {
                this.selected = index;
                this.onChange(index);
              }
            })
            .accessibilityText(label + (this.selected === index ? '，已选中' : ''))
        }, (label: string, index: number) => index.toString() + label)
      }
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
  }
}
