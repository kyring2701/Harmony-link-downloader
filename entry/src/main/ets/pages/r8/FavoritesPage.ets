import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard, EmptyState, PillTag } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { PageHeading } from '../../components/ui/SettingsWidgets';

@Component
export struct FavoritesPage {
  @Prop biliBusy: boolean = false;
  @Prop biliMsg: string = '';
  @Prop loggedIn: boolean = false;
  @Prop glassEnabled: boolean = true;
  onLoadBili: () => void = () => {};
  onLogin: () => void = () => {};
  onOpenHistory: () => void = () => {};
  onOpenSettings: () => void = () => {};

  build() {
    Scroll() {
      Column({ space: 16 }) {
        PageHeading({ title: '收藏', subtitle: '同步账号里的收藏，随时继续观看' })
        AppCard({ radius: Radius.hero, pad: 18, glass: this.glassEnabled, elevated: true }) {
          Row({ space: 12 }) {
            Stack() {
              AppIcon({ name: 'star', glyphSize: 24, tint: this.loggedIn ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary') })
            }
            .width(52)
            .height(52)
            .borderRadius(18)
            .backgroundColor(this.loggedIn ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
            Column({ space: 4 }) {
              Text('B站收藏夹')
                .fontSize(Type.cardTitle + 1)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Text(this.loggedIn ? '已连接 B站账号，可读取收藏夹、收藏的合集与稍后再看。' : '登录后即可把账号中的收藏合集加载到应用内。')
                .fontSize(12)
                .fontColor($r('app.color.ds_text_body'))
                .lineHeight(18)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          Row({ space: 8 }) {
            PillTag({ text: this.loggedIn ? '已登录' : '未登录' })
            if (this.biliMsg.length > 0) {
              Text(this.biliBusy ? '正在同步…' : this.biliMsg)
                .fontSize(11)
                .fontColor(this.biliBusy ? $r('app.color.ds_text_muted') : $r('app.color.ds_text_body'))
                .maxLines(2)
                .layoutWeight(1)
            }
          }
          .width('100%')
          .margin({ top: 14 })
          Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            QButton({
              label: this.biliBusy ? '正在同步' : (this.loggedIn ? '打开我的收藏夹' : '登录并读取'),
              icon: 'star',
              primary: true,
              loading: this.biliBusy,
              onPress: () => {
                if (this.loggedIn) {
                  this.onLoadBili();
                } else {
                  this.onLogin();
                }
              }
            })
            QButton({ label: '账号管理', icon: 'user', primary: false, onPress: () => {
              this.onOpenSettings();
            } })
          }
          .width('100%')
          .margin({ top: 14 })
        }
        AppCard({ radius: Radius.card, pad: 16, glass: false }) {
          Column({ space: 8 }) {
            Row({ space: 8 }) {
              AppIcon({ name: 'info', glyphSize: 16, tint: $r('app.color.ds_text_secondary') })
              Text('关于收藏内容')
                .fontSize(Type.cardTitle)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
            }
            .width('100%')
            Text('收藏夹会以合集列表打开，可以直接挑选视频解析或下载；内容来自当前登录账号，不会上传到其他地方。')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_body'))
              .lineHeight(19)
              .width('100%')
            QButton({ label: '浏览本地历史', icon: 'history', compact: true, primary: false, onPress: () => {
              this.onOpenHistory();
            } })
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
        }
        if (!this.loggedIn) {
          EmptyState({
            icon: 'star',
            title: '登录后同步你的收藏',
            description: '支持 B站扫码登录；不会保存你的密码，二维码过期或取消登录都不会残留等待任务。',
            actionText: '扫码登录',
            onAction: () => {
              this.onLogin();
            }
          })
        }
        Column().height(108)
      }
      .width('100%')
      .padding({ left: Space.page, right: Space.page, top: 14 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
