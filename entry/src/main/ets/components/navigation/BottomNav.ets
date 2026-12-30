import { curves } from '@kit.ArkUI';
import { AppIcon } from '../ui/Icon';
import { Radius, Space, Type } from '../../design/Tokens';

interface NavItem {
  key: string;
  label: string;
  icon: string;
}

const NAV_ITEMS: NavItem[] = [
  { key: 'home', label: '首页', icon: 'home' },
  { key: 'tasks', label: '任务', icon: 'tasks' },
  { key: 'files', label: '文件', icon: 'files' },
  { key: 'me', label: '我的', icon: 'user' }
];

@Component
export struct BottomNav {
  @Prop active: string = 'home';
  @Prop glassEnabled: boolean = true;
  onSelect: (key: string) => void = (key: string) => {};

  build() {
    Row() {
      ForEach(NAV_ITEMS, (item: NavItem) => {
        Column({ space: 3 }) {
          Stack() {
            if (this.active === item.key) {
              Row()
                .width(46)
                .height(28)
                .borderRadius(14)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .transition(TransitionEffect.OPACITY.animation({ duration: 180 }))
            }
            AppIcon({
              name: item.icon,
              glyphSize: 21,
              tint: this.active === item.key ? $r('app.color.ds_primary') : $r('app.color.ds_text_muted')
            })
            .scale({
              x: this.active === item.key ? 1.06 : 1,
              y: this.active === item.key ? 1.06 : 1
            })
            .animation({ curve: curves.springMotion(0.32, 0.68, 0.2) })
          }
          .width(56)
          .height(30)
          Text(item.label)
            .fontSize(11)
            .fontWeight(this.active === item.key ? FontWeight.Bold : FontWeight.Regular)
            .fontColor(this.active === item.key ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_muted'))
        }
        .layoutWeight(1)
        .height(56)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.onSelect(item.key);
        })
        .accessibilityText(item.label)
      }, (item: NavItem) => item.key)
    }
    .width('100%')
    .height(62)
    .padding({ left: 8, right: 8, top: 3, bottom: 3 })
    .backgroundColor(this.glassEnabled ? $r('app.color.ds_nav_bg') : $r('app.color.ds_surface_elevated'))
    .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE, {
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1
    })
    .borderRadius(Radius.hero)
    .border({ width: 1, color: $r('app.color.ds_glass_stroke') })
    .shadow({ radius: 24, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: 8 })
  }
}

@Component
export struct AmbientWash {
  @Prop showAmbient: boolean = true;
  @Prop intensity: number = 1;

  build() {
    if (this.showAmbient) {
      Column()
        .width('100%')
        .height(360)
        .radialGradient({
          center: ['22%', '0%'],
          radius: 420,
          colors: [[$r('app.color.ds_ambient'), 0], [Color.Transparent, 1]]
        })
        .opacity(0.72 * this.intensity)
        .hitTestBehavior(HitTestMode.None)
    }
  }
}
