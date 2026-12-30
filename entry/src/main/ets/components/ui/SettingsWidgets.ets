import { Radius, Space, Type } from '../../design/Tokens';
import { AppIcon } from './Icon';
import { RoundIconButton } from './Controls';
import { accentPrimary, accentPrimaryText, accentSelectedBg, themeCardBg, themeChipBg } from '../../utils/Theme';

@Component
export struct SettingRow {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop caption: string = '';
  @Prop value: string = '';
  @Prop showArrow: boolean = true;
  @Prop danger: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      if (this.icon.length > 0) {
        Stack() {
          AppIcon({ name: this.icon, glyphSize: 19, tint: this.danger ? $r('app.color.ds_error_text') : $r('app.color.ds_text_secondary') })
        }
        .width(34)
        .height(34)
        .borderRadius(10)
        .backgroundColor(this.danger ? $r('app.color.ds_error_bg_soft') : $r('app.color.ds_chip_bg'))
      }
      Column({ space: 2 }) {
        Text(this.label)
          .fontSize(Type.cardTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.danger ? $r('app.color.ds_error_text') : $r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.caption.length > 0) {
          Text(this.caption)
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      if (this.value.length > 0) {
        Text(this.value)
          .fontSize(Type.small)
          .fontColor($r('app.color.ds_text_body'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 130 })
      }
      if (this.showArrow) {
        AppIcon({ name: 'next', glyphSize: 15, tint: $r('app.color.ds_text_muted') })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ top: 6, bottom: 6, left: 4, right: 4 })
    .onClick(() => {
      this.onTap();
    })
    .accessibilityGroup(true)
    .accessibilityText(this.label + (this.caption.length > 0 ? '，' + this.caption : '') +
      (this.value.length > 0 ? '，当前' + this.value : ''))
  }
}

@Component
export struct ToggleSettingRow {
  @Prop label: string = '';
  @Prop caption: string = '';
  @Prop icon: string = '';
  @Prop isOn: boolean = false;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('systemDark') systemDark: boolean = false;
  onToggle: (value: boolean) => void = (value: boolean) => {};

  build() {
    Row({ space: 12 }) {
      if (this.icon.length > 0) {
        Stack() {
          AppIcon({ name: this.icon, glyphSize: 19, tint: $r('app.color.ds_text_secondary') })
        }
        .width(34)
        .height(34)
        .borderRadius(10)
        .backgroundColor($r('app.color.ds_chip_bg'))
      }
      Column({ space: 2 }) {
        Text(this.label)
          .fontSize(Type.cardTitle)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
        if (this.caption.length > 0) {
          Text(this.caption)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(2)
            .lineHeight(16)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.isOn })
        .selectedColor(accentPrimary(this.uiAccentColor, this.uiThemeMode))
        .switchPointColor($r('app.color.ds_on_primary'))
        .onChange((value: boolean) => {
          this.onToggle(value);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ top: 6, bottom: 6, left: 4, right: 4 })
    .accessibilityGroup(true)
    .accessibilityText(this.label + (this.caption.length > 0 ? '，' + this.caption : ''))
  }
}

@Component
export struct SettingGroup {
  @Prop title: string = '';
  @Prop caption: string = '';
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('systemDark') systemDark: boolean = false;
  @BuilderParam content: () => void = this.empty;

  @Builder
  empty() {}

  build() {
    Column({ space: 8 }) {
      if (this.title.length > 0) {
        Text(this.title)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_body'))
          .padding({ left: 4 })
          .width('100%')
      }
      Column() {
        this.content()
      }
      .width('100%')
      .padding({ left: 14, right: 10, top: 4, bottom: 4 })
      .borderRadius(18)
      .backgroundColor(themeCardBg(this.uiThemeMode))
      if (this.caption.length > 0) {
        Text(this.caption)
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .lineHeight(16)
          .padding({ left: 6, right: 6 })
          .width('100%')
      }
    }
    .width('100%')
  }
}

export interface ChipChoice {
  value: string;
  label: string;
}

@Component
export struct ChoiceChips {
  @Prop choices: ChipChoice[] = [];
  @Prop selected: string = '';
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('systemDark') systemDark: boolean = false;
  onChoose: (value: string) => void = (value: string) => {};

  build() {
    Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
      ForEach(this.choices, (choice: ChipChoice) => {
        Text(choice.label)
          .fontSize(Type.caption)
          .fontWeight(this.selected === choice.value ? FontWeight.Bold : FontWeight.Regular)
          .fontColor(this.selected === choice.value ?
            accentPrimaryText(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_text_secondary'))
          .backgroundColor(this.selected === choice.value ?
            accentSelectedBg(this.uiAccentColor, this.uiThemeMode) : themeChipBg(this.uiThemeMode))
          .border({ width: 1, color: this.selected === choice.value ?
            accentPrimary(this.uiAccentColor, this.uiThemeMode) : Color.Transparent })
          .borderRadius(12)
          .padding({ left: 12, right: 12, top: 7, bottom: 7 })
          .margin({ right: 8, bottom: 8 })
          .onClick(() => {
            this.onChoose(choice.value);
          })
          .accessibilityText(choice.label)
      }, (choice: ChipChoice) => choice.value)
    }
    .width('100%')
  }
}

@Component
export struct PageHeading {
  @Prop title: string = '';
  @Prop subtitle: string = '';

  build() {
    Column({ space: 4 }) {
      Text(this.title)
        .fontSize(Type.display)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ds_text_primary'))
        .width('100%')
      if (this.subtitle.length > 0) {
        Text(this.subtitle)
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
      }
    }
    .width('100%')
    .padding({ top: 12, bottom: 4, left: 2 })
  }
}

@Component
export struct SubPageHeader {
  @Prop title: string = '';
  @Prop subtitle: string = '';
  onBack: () => void = () => {};

  build() {
    Row({ space: 10 }) {
      RoundIconButton({ icon: 'back', label: '返回上一页', plain: true, diameter: 42, onPress: () => {
        this.onBack();
      } })
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(Type.title)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }
}
