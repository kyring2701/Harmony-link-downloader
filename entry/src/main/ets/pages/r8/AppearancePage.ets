import { THEME_CHOICES, ThemeChoice } from '../../utils/Theme';
import { FONT_SCALE_CHOICES, FontScaleChoice } from '../../utils/Appearance';
import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { ChipChoice, ChoiceChips, SettingGroup, SubPageHeader } from '../../components/ui/SettingsWidgets';

@Component
export struct AppearancePage {
  @Prop themeMode: string = 'system';
  @Prop fontScale: number = 1.0;
  @Prop glassEnabled: boolean = true;
  @State private themeChoices: ChipChoice[] = THEME_CHOICES.map((item: ThemeChoice): ChipChoice => {
    return { value: item.value, label: item.label };
  });
  @State private fontChoices: ChipChoice[] = FONT_SCALE_CHOICES.map((item: FontScaleChoice): ChipChoice => {
    return { value: item.value.toString(), label: item.label };
  });
  onBack: () => void = () => {};
  onTheme: (mode: string) => void = (mode: string) => {};
  onFontScale: (scale: number) => void = (scale: number) => {};

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '外观与字号', subtitle: '界面观感按你的环境自然适配', onBack: () => {
          this.onBack();
        } })
        AppCard({ radius: Radius.hero, pad: 18, glass: this.glassEnabled, elevated: true }) {
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              Stack() {
                AppIcon({ name: 'spark', glyphSize: 24, tint: $r('app.color.ds_primary_text') })
              }
              .width(48)
              .height(48)
              .borderRadius(17)
              .backgroundColor($r('app.color.ds_selected_bg'))
              Column({ space: 2 }) {
                Text('预览 · ' + this.themeLabel())
                  .fontSize(Type.cardTitle)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ds_text_primary'))
                Text('字号 ' + Math.round(this.fontScale * 100).toString() + '%')
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            Row({ space: 8 }) {
              Column().height(42).layoutWeight(1).borderRadius(14).backgroundColor($r('app.color.ds_primary'))
              Column().height(42).layoutWeight(1).borderRadius(14).backgroundColor($r('app.color.ds_selected_bg'))
                .border({ width: 1, color: $r('app.color.ds_divider') })
              Column().height(42).layoutWeight(1).borderRadius(14).backgroundColor($r('app.color.ds_card_bg'))
                .border({ width: 1, color: $r('app.color.ds_divider') })
              Column().height(42).layoutWeight(1).borderRadius(14).backgroundColor($r('app.color.ds_page_bg'))
                .border({ width: 1, color: $r('app.color.ds_divider') })
            }
            .width('100%')
            Text('标题与正文示例 · 下载完成后会自动保存到本机')
              .fontSize(Math.min(22, Type.small * this.fontScale))
              .fontColor($r('app.color.ds_text_primary'))
              .width('100%')
              .lineHeight(24)
            Text('浅色清澈通透，深色沉静专注，OLED 模式使用纯黑背景节省电量；跟随系统会随系统深浅外观自动切换。')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_body'))
              .lineHeight(18)
              .width('100%')
          }
          .width('100%')
        }
        SettingGroup({ title: '主题模式', caption: '切换即时生效，不会清空任务、输入或历史记录。' }) {
          Column({ space: 10 }) {
            ChoiceChips({ choices: this.themeChoices, selected: this.themeMode, onChoose: (value: string) => {
              this.onTheme(value);
            } })
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
        }
        SettingGroup({ title: '界面字号', caption: '同步调整标题、正文与辅助信息的显示比例；关键按钮会随字号自动扩展高度。' }) {
          Column({ space: 10 }) {
            ChoiceChips({
              choices: this.fontChoices,
              selected: this.fontScale.toString(),
              onChoose: (value: string) => {
                const parsed = parseFloat(value);
                if (!isNaN(parsed)) {
                  this.onFontScale(parsed);
                }
              }
            })
          }
          .width('100%')
          .padding({ top: 8, bottom: 8 })
        }
        Column().height(40)
      }
      .width('100%')
      .padding({ left: Space.page, right: Space.page, top: 14 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  private themeLabel(): string {
    for (let i = 0; i < THEME_CHOICES.length; i++) {
      if (THEME_CHOICES[i].value === this.themeMode) {
        return THEME_CHOICES[i].label;
      }
    }
    return '跟随系统';
  }
}
