import { Radius, Space } from '../../design/Tokens';
import { AppCard } from '../../components/ui/Surfaces';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup, SettingRow, SubPageHeader, ToggleSettingRow } from '../../components/ui/SettingsWidgets';

@Component
export struct NetworkSettingsPage {
  @Prop wifiOnly: boolean = false;
  @Prop dataSaver: boolean = false;
  @Prop notice: string = '';
  @Prop proxyUrl: string = '';
  @Prop proxyMsg: string = '';
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  onWifiOnly: (value: boolean) => void = (value: boolean) => {};
  onDataSaver: (value: boolean) => void = (value: boolean) => {};
  onProxyInput: (text: string) => void = (text: string) => {};
  onApplyProxy: () => void = () => {};

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '网络与流量', subtitle: '省流量、Wi-Fi 策略与代理设置', onBack: () => {
          this.onBack();
        } })
        if (this.notice.length > 0) {
          AppCard({ radius: Radius.card, pad: 12, glass: false, accent: true }) {
            Text(this.notice)
              .fontSize(12)
              .fontColor($r('app.color.ds_primary_text'))
              .lineHeight(18)
              .width('100%')
          }
        }
        SettingGroup({ title: '流量策略', caption: '策略变化时，下载服务会检查当前网络；已暂停的任务不会被自动恢复。' }) {
          Column() {
            ToggleSettingRow({
              icon: 'wifi',
              label: '仅 Wi-Fi 下载',
              caption: '移动网络或无法确认网络时暂停新任务，连接 Wi-Fi 后继续网络策略暂停的队列。',
              isOn: this.wifiOnly,
              onToggle: (value: boolean) => {
                this.onWifiOnly(value);
              }
            })
            Divider().color($r('app.color.ds_divider'))
            ToggleSettingRow({
              icon: 'download',
              label: '省流量模式',
              caption: '比仅 Wi-Fi 更严格：非 Wi-Fi 下视频、网盘和磁力任务统一等待 Wi-Fi。',
              isOn: this.dataSaver,
              onToggle: (value: boolean) => {
                this.onDataSaver(value);
              }
            })
          }
          .width('100%')
        }
        SettingGroup({ title: '网络代理', caption: '支持 http://、https://、socks5:// 形式；留空表示直连。新任务生效。' }) {
          Column({ space: 10 }) {
            TextInput({ text: this.proxyUrl, placeholder: '例如 http://127.0.0.1:7890' })
              .height(46)
              .fontSize(13)
              .fontColor($r('app.color.ds_text_primary'))
              .backgroundColor($r('app.color.ds_input_bg'))
              .borderRadius(14)
              .onChange((value: string) => {
                this.onProxyInput(value);
              })
            Row({ space: 10 }) {
              QButton({ label: this.proxyUrl.length === 0 ? '切换为直连' : '保存代理', icon: 'check', primary: true, onPress: () => {
                this.onApplyProxy();
              } })
              if (this.proxyMsg.length > 0) {
                Text(this.proxyMsg)
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
                  .layoutWeight(1)
              }
            }
            .width('100%')
            SettingRow({ icon: 'info', label: '代理凭据只保存在本机', caption: '不会写入日志或上传到远程服务。', showArrow: false })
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
