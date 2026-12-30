import { Radius, Space } from '../../design/Tokens';
import { AppCard } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup, SettingRow, SubPageHeader } from '../../components/ui/SettingsWidgets';

@Component
export struct AboutPage {
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  onOpenHelp: () => void = () => {};
  onOpenCore: () => void = () => {};
  onOpenSource: () => void = () => {};

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '关于应用', subtitle: 'Harmony-link-downloader', onBack: () => {
          this.onBack();
        } })
        AppCard({ radius: Radius.hero, pad: 22, glass: true, elevated: true }) {
          Column({ space: 12 }) {
            Stack() {
              AppIcon({ name: 'download', glyphSize: 34, tint: $r('app.color.ds_on_primary') })
            }
            .width(68)
            .height(68)
            .borderRadius(22)
            .linearGradient({
              angle: 140,
              colors: [[$r('app.color.ds_primary'), 0], [$r('app.color.ds_primary'), 1]]
            })
            .shadow({ radius: 16, color: $r('app.color.ds_shadow'), offsetY: 6 })
            Text('Harmony-link-downloader')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ds_text_primary'))
              .textAlign(TextAlign.Center)
            Text('版本 0.1.0')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_body'))
            Text('为 HarmonyOS NEXT 原生打造的下载管理与媒体工具。解析、下载、合流与文件整理都在设备本地完成。')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_body'))
              .lineHeight(19)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
        }
        SettingGroup({ title: '应用信息' }) {
          Column() {
            SettingRow({ icon: 'spark', label: '设计语言', caption: '沉浸光感 · 克制玻璃 · DeepSeek 蓝', showArrow: false })
            Divider().color($r('app.color.ds_divider'))
            SettingRow({ icon: 'download', label: '本地处理', caption: '下载内容不会上传到第三方服务器', showArrow: false })
            Divider().color($r('app.color.ds_divider'))
            SettingRow({ icon: 'document', label: '许可与声明', caption: '保留原项目与第三方组件许可', showArrow: false })
          }
          .width('100%')
        }
        Row({ space: 8 }) {
          QButton({ label: '使用帮助', icon: 'info', primary: false, onPress: () => {
            this.onOpenHelp();
          } })
          QButton({ label: '内核与更新', icon: 'settings', primary: false, onPress: () => {
            this.onOpenCore();
          } })
        }
        .width('100%')
        Text('感谢上游 link-downloader 项目与 yt-dlp、FFmpeg、Go 等开源社区。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
          .textAlign(TextAlign.Center)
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
}
