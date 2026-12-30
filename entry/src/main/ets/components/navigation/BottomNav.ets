import { curves } from '@kit.ArkUI';
import { AppIcon } from '../ui/Icon';
import { Motion, Radius } from '../../design/Tokens';

interface NavItem {
  key: string;
  label: string;
  icon: string;
}

const NAV_ITEMS: NavItem[] = [
  { key: 'home', label: '下载', icon: 'download' },
  { key: 'tasks', label: '任务', icon: 'tasks' },
  { key: 'files', label: '文件', icon: 'files' },
  { key: 'me', label: '我的', icon: 'user' }
];

/**
 * One continuous floating capsule. Taps select immediately; dragging previews
 * the nearest destination and snaps to it on release, with cancellation safe.
 */
@Component
export struct BottomNav {
  @Prop @Watch('onActiveChanged') active: string = 'home';
  @Prop glassEnabled: boolean = true;
  @Prop hasActiveTask: boolean = false;
  @State selectedIndex: number = 0;
  @State navWidth: number = 0;
  @State dragging: boolean = false;
  @State dragStartX: number = 0;
  @State followX: number = 0;
  @State pressedIndex: number = -1;
  onSelect: (key: string) => void = (key: string) => {};

  aboutToAppear(): void {
    this.selectedIndex = this.indexOfActive();
  }

  private indexOfActive(): number {
    for (let i = 0; i < NAV_ITEMS.length; i++) {
      if (NAV_ITEMS[i].key === this.active) {
        return i;
      }
    }
    return 0;
  }

  private onActiveChanged(): void {
    if (!this.dragging) {
      this.selectedIndex = this.indexOfActive();
    }
  }

  private itemWidth(): number {
    return this.navWidth > 0 ? (this.navWidth - 12) / 4 : 0;
  }

  private indicatorPosition(): number {
    if (this.dragging) {
      return 6 + this.followX;
    }
    return 6 + this.selectedIndex * this.itemWidth();
  }

  private previewIndex(): number {
    const width = this.itemWidth();
    if (!this.dragging || width <= 0) {
      return this.selectedIndex;
    }
    const raw = Math.round(this.followX / width);
    return Math.max(0, Math.min(NAV_ITEMS.length - 1, raw));
  }

  private clampFollow(value: number): number {
    return Math.max(0, Math.min(3 * this.itemWidth(), value));
  }

  private selectIndex(index: number): void {
    const bounded = Math.max(0, Math.min(NAV_ITEMS.length - 1, index));
    this.selectedIndex = bounded;
    this.onSelect(NAV_ITEMS[bounded].key);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      // Soft moving selection field. It stretches slightly while following the finger.
      Column()
        .width(this.itemWidth())
        .height(this.dragging ? 46 : 50)
        .borderRadius(25)
        .backgroundColor($r('app.color.ds_nav_indicator'))
        .position({ x: this.indicatorPosition(), y: this.dragging ? 9 : 7 })
        .scale({ x: this.dragging ? 1.04 : 1, y: 1 })
        .animation({ duration: this.dragging ? 0 : 300, curve: curves.springMotion(0.34, 0.84, 0.2) })

      Row() {
        ForEach(NAV_ITEMS, (item: NavItem, index: number) => {
          Column({ space: 2 }) {
            Stack({ alignContent: Alignment.TopEnd }) {
              AppIcon({
                name: this.previewIndex() === index ? item.icon + '_active' : item.icon,
                glyphSize: 22
              })
              if (item.key === 'tasks' && this.hasActiveTask) {
                Circle()
                  .width(7)
                  .height(7)
                  .fill($r('app.color.ds_primary'))
                  .margin({ top: 1, right: 1 })
              }
            }
            .width(28)
            .height(22)
            Text(item.label)
              .fontSize(11)
              .fontWeight(this.previewIndex() === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.previewIndex() === index ?
                $r('app.color.ds_nav_active_text') : $r('app.color.ds_text_body'))
          }
          .layoutWeight(1)
          .height(52)
          .justifyContent(FlexAlign.Center)
          .scale({ x: this.pressedIndex === index ? 0.93 : 1, y: this.pressedIndex === index ? 0.93 : 1 })
          .animation({ curve: curves.springMotion(0.24, 0.72, 0.16), duration: Motion.press })
          .onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Down) {
              this.pressedIndex = index;
            } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
              this.pressedIndex = -1;
            }
          })
          .onClick(() => {
            this.selectIndex(index);
          })
          .accessibilityGroup(true)
          .accessibilityText(item.label)
          .accessibilityDescription(this.previewIndex() === index ? '当前页面' : '点击切换')
        }, (item: NavItem) => item.key)
      }
      .width('100%')
      .height(64)
      .padding({ left: 6, right: 6 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(64)
    .borderRadius(Radius.pill)
    .backgroundColor(this.glassEnabled ? $r('app.color.ds_nav_bg') : $r('app.color.ds_surface_elevated'))
    .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE, {
      colorMode: ThemeColorMode.SYSTEM,
      adaptiveColor: AdaptiveColor.DEFAULT,
      scale: 1
    })
    .border({ width: 1, color: $r('app.color.ds_glass_stroke') })
    .shadow({ radius: 22, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: 6 })
    .clip(true)
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const width = Number(newValue.width);
      if (!isNaN(width) && width > 0) {
        this.navWidth = width;
      }
    })
    .gesture(
      PanGesture({ fingers: 1, direction: PanDirection.Horizontal, distance: 6 })
        .onActionStart(() => {
          this.dragging = true;
          this.dragStartX = this.selectedIndex * this.itemWidth();
          this.followX = this.dragStartX;
        })
        .onActionUpdate((event: GestureEvent) => {
          if (this.itemWidth() <= 0) {
            return;
          }
          this.followX = this.clampFollow(this.dragStartX + event.offsetX);
        })
        .onActionEnd(() => {
          const target = this.previewIndex();
          this.dragging = false;
          this.followX = 0;
          this.selectIndex(target);
        })
        .onActionCancel(() => {
          this.dragging = false;
          this.followX = 0;
        })
    )
  }
}

@Component
export struct AmbientWash {
  @Prop showAmbient: boolean = false;
  @Prop intensity: number = 0.6;

  build() {
    if (this.showAmbient) {
      Column()
        .width('100%')
        .height(300)
        .radialGradient({
          center: ['18%', '0%'],
          radius: 380,
          colors: [[$r('app.color.ds_ambient'), 0], [Color.Transparent, 1]]
        })
        .opacity(0.32 * this.intensity)
        .hitTestBehavior(HitTestMode.None)
    }
  }
}
