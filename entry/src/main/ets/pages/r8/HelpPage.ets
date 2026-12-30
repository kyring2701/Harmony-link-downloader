import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup, SettingRow, SubPageHeader } from '../../components/ui/SettingsWidgets';

@Component
export struct HelpPage {
  @Prop remoteMsg: string = '';
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  onLoadRemote: () => void = () => {};
  onCopy: (text: string) => void = (text: string) => {};

  @Builder
  step(number: string, title: string, body: string) {
    Row({ space: 12 }) {
      Stack() {
        Text(number)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_primary_text'))
      }
      .width(28)
      .height(28)
      .borderRadius(10)
      .backgroundColor($r('app.color.ds_selected_bg'))
      Column({ space: 3 }) {
        Text(title)
          .fontSize(Type.body)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
        Text(body)
          .fontSize(12)
          .fontColor($r('app.color.ds_text_body'))
          .lineHeight(18)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '帮助与反馈', subtitle: '常见问题、使用技巧与问题反馈', onBack: () => {
          this.onBack();
        } })
        AppCard({ radius: Radius.hero, pad: 18, glass: true, elevated: true }) {
          Column({ space: 14 }) {
            Row({ space: 10 }) {
              AppIcon({ name: 'spark', glyphSize: 20, tint: $r('app.color.ds_primary_text') })
              Text('四步开始下载')
                .fontSize(Type.cardTitle)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
            }
            .width('100%')
            this.step('1', '粘贴链接', '在首页粘贴视频、网盘或磁力链接；包含中文的分享文本会自动提取其中的链接。')
            this.step('2', '选择清晰度', '解析完成后打开清晰度面板，查看分辨率、编码、帧率与文件大小后选择。')
            this.step('3', '下载与合流', '视频和音频分离时自动本地合流；可在任务页暂停、恢复、查看进度。')
            this.step('4', '打开与整理', '在文件页管理已下载内容，在历史页找回解析记录与链接。')
          }
          .width('100%')
        }
        SettingGroup({ title: '常见问题' }) {
          Column() {
            SettingRow({ icon: 'wifi', label: '加入队列后一直等待', caption: '检查是否开启仅 Wi-Fi 或省流量模式，以及当前代理是否可用。', showArrow: false })
            Divider().color($r('app.color.ds_divider'))
            SettingRow({ icon: 'history', label: '返回上一页怎么工作', caption: '先关闭键盘、面板、多选或详情，再逐层返回上一页。', showArrow: false })
            Divider().color($r('app.color.ds_divider'))
            SettingRow({ icon: 'trash', label: '删除记录会删除文件吗', caption: '不会；记录与实际文件分别管理，删除文件前会明确提示。', showArrow: false })
            Divider().color($r('app.color.ds_divider'))
            SettingRow({ icon: 'user', label: '登录失效怎么办', caption: '进入账号与登录，重新授权对应站点；应用不保存你的密码。', showArrow: false })
          }
          .width('100%')
        }
        SettingGroup({ title: '问题反馈', caption: '反馈时请说明设备型号、系统版本和复现步骤，不要附带 Cookie、Token 或二维码。' }) {
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              AppIcon({ name: 'link', glyphSize: 17, tint: $r('app.color.ds_primary_text') })
              Text('https://github.com/kyring2701/Harmony-link-downloader/issues')
                .fontSize(12)
                .fontColor($r('app.color.ds_primary_text'))
                .layoutWeight(1)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
              QButton({ label: '复制反馈地址', icon: 'copy', compact: true, primary: false, onPress: () => {
                this.onCopy('https://github.com/kyring2701/Harmony-link-downloader/issues');
              } })
              QButton({ label: '加载使用指南', icon: 'document', compact: true, primary: true, loading: this.remoteMsg === '正在加载帮助…', onPress: () => {
                this.onLoadRemote();
              } })
            }
            .width('100%')
            if (this.remoteMsg.length > 0) {
              Text(this.remoteMsg)
                .fontSize(12)
                .fontColor($r('app.color.ds_text_body'))
                .lineHeight(18)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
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
}
