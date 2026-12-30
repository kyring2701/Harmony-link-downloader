import {
  ACCENT_CHOICES, AccentChoice, THEME_CHOICES, ThemeChoice, accentColor, accentKey, accentLabel, accentPrimary,
  accentPrimaryText, accentSelectedBg, isDarkAppearance, normalizeAccent, themePageBg
} from '../../utils/Theme';
import { FONT_SCALE_CHOICES, FontScaleChoice } from '../../utils/Appearance';
import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { ChipChoice, ChoiceChips, SettingGroup, SubPageHeader, ToggleSettingRow } from '../../components/ui/SettingsWidgets';

@Component
export struct AppearancePage {
  @Prop themeMode: string = 'system';
  @Prop fontScale: number = 1.0;
  @Prop glassEnabled: boolean = true;
  @Prop accentColor: string = 'deepblue';
  @Prop reduceMotion: boolean = false;
  @StorageProp('systemDark') systemDark: boolean = false;
  @State private accents: AccentChoice[] = ACCENT_CHOICES;
  @State private fontChoices: ChipChoice[] = FONT_SCALE_CHOICES.map((item: FontScaleChoice): ChipChoice => {
    return { value: item.value.toString(), label: item.label };
  });
  onBack: () => void = () => {};
  onTheme: (mode: string) => void = (mode: string) => {};
  onFontScale: (scale: number) => void = (scale: number) => {};
  onAccent: (value: string) => void = (value: string) => {};
  onGlassChange: (value: boolean) => void = (value: boolean) => {};
  onReduceMotionChange: (value: boolean) => void = (value: boolean) => {};

  private selectedAccent(): string {
    return normalizeAccent(this.accentColor);
  }

  private surfaceColor(): string {
    if (this.themeMode === 'oled') {
      return '#0B0C0F';
    }
    return isDarkAppearance(this.themeMode) ? '#1B1D23' : '#FFFFFF';
  }

  private mutedSurface(): string {
    if (this.themeMode === 'oled') {
      return '#14161B';
    }
    return isDarkAppearance(this.themeMode) ? '#242832' : '#EEF0F4';
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        SubPageHeader({ title: '外观与主题', subtitle: '主题色、动效与材质即时生效', onBack: () => {
          this.onBack();
        } })

        SettingGroup({ title: '主题模式', caption: '浅色、深色、OLED 纯黑或跟随系统；不会清空任务与历史。' }) {
          ChoiceChips({ choices: THEME_CHOICES.map((item: ThemeChoice): ChipChoice => {
            return { value: item.value, label: item.label };
          }), selected: this.themeMode, onChoose: (value: string) => {
            this.onTheme(value);
          } })
            .padding({ top: 6, bottom: 6 })
        }

        SettingGroup({ title: '主题颜色', caption: 'DeepSeek 蓝是默认品牌色；当前：' + accentLabel(this.accentColor) }) {
          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start }) {
            ForEach(this.accents, (item: AccentChoice) => {
              Column({ space: 6 }) {
                Stack() {
                  Circle()
                    .width(40)
                    .height(40)
                    .fill(item.color)
                  if (this.selectedAccent() === item.value) {
                    Image($r('app.media.ic_check_white'))
                      .width(20)
                      .height(20)
                      .objectFit(ImageFit.Contain)
                      .draggable(false)
                  }
                }
                .width(52)
                .height(52)
                .borderRadius(26)
                .backgroundColor(this.selectedAccent() === item.value ?
                  accentSelectedBg(this.accentColor, this.themeMode) : Color.Transparent)
                .border({
                  width: this.selectedAccent() === item.value ? 2 : 0,
                  color: this.selectedAccent() === item.value ? item.color : Color.Transparent
                })
                .onClick(() => {
                  this.onAccent(item.value);
                })
                .accessibilityText(item.label + (this.selectedAccent() === item.value ? '，已选中' : ''))
                Text(item.label)
                  .fontSize(12)
                  .fontWeight(this.selectedAccent() === item.value ? FontWeight.Bold : FontWeight.Normal)
                  .fontColor($r('app.color.ds_text_secondary'))
              }
              .width('25%')
              .padding({ top: 8, bottom: 8 })
            }, (item: AccentChoice) => item.value)
          }
          .width('100%')
        }

        SettingGroup({ title: '真实界面预览', caption: '导航、主按钮、进度条与开关都会跟随当前主题色。' }) {
          Column({ space: 12 }) {
            Row({ space: 4 }) {
              ForEach(['download', 'tasks', 'files', 'user'], (name: string, index: number) => {
                Column({ space: 3 }) {
                  AppIcon({
                    name: index === 0 ? (accentKey(this.accentColor) === 'deepblue' ?
                      name + '_active' : name + '_active_' + accentKey(this.accentColor)) : name,
                    glyphSize: 22,
                    tint: index === 0 ? accentPrimaryText(this.accentColor, this.themeMode) : $r('app.color.ds_text_secondary')
                  })
                  Text(['下载', '任务', '文件', '我的'][index])
                    .fontSize(10)
                    .fontColor(index === 0 ? accentPrimaryText(this.accentColor, this.themeMode) : $r('app.color.ds_text_secondary'))
                }
                .layoutWeight(1)
                .height(52)
                .justifyContent(FlexAlign.Center)
                .borderRadius(18)
                .backgroundColor(index === 0 ? accentSelectedBg(this.accentColor, this.themeMode) : Color.Transparent)
              }, (name: string) => name)
            }
            .width('100%')
            .padding(4)
            .borderRadius(Radius.pill)
            .backgroundColor(this.mutedSurface())

            Row({ space: 10 }) {
              Button('解析')
                .height(38)
                .layoutWeight(1)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .backgroundColor(accentPrimary(this.accentColor, this.themeMode))
                .fontColor('#FFFFFF')
              Button('下载')
                .height(38)
                .layoutWeight(1)
                .fontSize(13)
                .fontWeight(FontWeight.Medium)
                .backgroundColor(accentSelectedBg(this.accentColor, this.themeMode))
                .fontColor(accentPrimaryText(this.accentColor, this.themeMode))
            }
            .width('100%')

            Row({ space: 10 }) {
              Progress({ value: 62, total: 100, type: ProgressType.Linear })
                .layoutWeight(1)
                .height(5)
                .color(accentPrimary(this.accentColor, this.themeMode))
                .backgroundColor(this.mutedSurface())
                .style({ strokeWidth: 5, enableSmoothEffect: !this.reduceMotion })
              Text('62%')
                .fontSize(12)
                .fontColor(accentPrimaryText(this.accentColor, this.themeMode))
              Toggle({ type: ToggleType.Switch, isOn: true })
                .selectedColor(accentPrimary(this.accentColor, this.themeMode))
                .enabled(false)
            }
            .width('100%')

            Column({ space: 4 }) {
              Text('下载完成 · 标题文字示例')
                .fontSize(Math.min(22, 16 * this.fontScale))
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
              Text('正文与辅助说明会随字号缩放，深色与 OLED 保持清晰的文字层级。')
                .fontSize(Math.min(20, 12 * this.fontScale))
                .lineHeight(18)
                .fontColor($r('app.color.ds_text_body'))
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .padding(12)
          .borderRadius(20)
          .backgroundColor(this.surfaceColor())
        }

        SettingGroup({ title: '界面字号', caption: '同步调整标题、正文与辅助信息的显示比例。' }) {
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
            .padding({ top: 6, bottom: 6 })
        }

        SettingGroup({ title: '动效与材质', caption: '低端设备或省电场景可关闭玻璃与弹性动效。' }) {
          Column() {
            ToggleSettingRow({
              icon: 'appearance',
              label: '玻璃效果',
              caption: '导航、迷你任务条与浮层使用系统原生模糊。',
              isOn: this.glassEnabled,
              onToggle: (value: boolean) => {
                this.onGlassChange(value);
              }
            })
            Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
            ToggleSettingRow({
              icon: 'refresh',
              label: '减少动态效果',
              caption: '关闭弹性位移与连续过渡，保留即时状态反馈。',
              isOn: this.reduceMotion,
              onToggle: (value: boolean) => {
                this.onReduceMotionChange(value);
              }
            })
          }
          .width('100%')
        }
        Column().height(40)
      }
      .width('100%')
      .padding({ left: Space.page, right: Space.page, top: 14 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(themePageBg(this.themeMode))
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
