import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup, SettingRow, SubPageHeader } from '../../components/ui/SettingsWidgets';

@Component
export struct CoreSettingsPage {
  @Prop coreVersion: string = '';
  @Prop coreLatestMsg: string = '';
  @Prop appLatestMsg: string = '';
  @Prop updateMsg: string = '';
  @Prop diagMsg: string = '';
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  onCheckCore: () => void = () => {};
  onResetCore: () => void = () => {};
  onCheckApp: () => void = () => {};
  onExportDiag: () => void = () => {};

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '内核与更新', subtitle: '解析内核、应用更新与脱敏诊断', onBack: () => {
          this.onBack();
        } })
        AppCard({ radius: Radius.hero, pad: 18, glass: true, elevated: true }) {
          Row({ space: 12 }) {
            Stack() {
              AppIcon({ name: 'settings', glyphSize: 24, tint: $r('app.color.ds_primary_text') })
            }
            .width(50)
            .height(50)
            .borderRadius(17)
            .backgroundColor($r('app.color.ds_selected_bg'))
            Column({ space: 4 }) {
              Text('解析内核')
                .fontSize(Type.cardTitle)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Text(this.coreVersion.length > 0 ? this.coreVersion : '尚未读取内核版本')
                .fontSize(12)
                .fontColor($r('app.color.ds_text_body'))
                .maxLines(3)
                .copyOption(CopyOptions.LocalDevice)
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
        }
        SettingGroup({ title: '解析内核更新', caption: '只接受经过校验的发布版本；更新内核不会影响应用内已保存的账号、历史与任务。' }) {
          Column({ space: 10 }) {
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              QButton({ label: '检查内核更新', icon: 'refresh', primary: true, onPress: () => {
                this.onCheckCore();
              } })
              QButton({ label: '重置为随包内核', icon: 'trash', primary: false, danger: true, onPress: () => {
                this.onResetCore();
              } })
            }
            .width('100%')
            if (this.coreLatestMsg.length > 0) {
              Text(this.coreLatestMsg)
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
        SettingGroup({ title: '应用更新' }) {
          Column({ space: 10 }) {
            QButton({ label: '检查应用更新', icon: 'spark', primary: false, onPress: () => {
              this.onCheckApp();
            } })
            if (this.appLatestMsg.length > 0) {
              Text(this.appLatestMsg)
                .fontSize(12)
                .fontColor($r('app.color.ds_text_body'))
                .lineHeight(18)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
            if (this.updateMsg.length > 0) {
              Text(this.updateMsg)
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
        SettingGroup({ title: '诊断与隐私', caption: '导出前会脱敏账号、Cookie、Token 与本地路径；仅在你主动选择保存位置后才写入文件。' }) {
          Column({ space: 10 }) {
            QButton({ label: '导出脱敏错误日志', icon: 'document', primary: false, onPress: () => {
              this.onExportDiag();
            } })
            if (this.diagMsg.length > 0) {
              Text(this.diagMsg)
                .fontSize(12)
                .fontColor($r('app.color.ds_text_body'))
                .lineHeight(18)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice)
            }
            SettingRow({ icon: 'info', label: '日志不会自动上传', caption: '如需反馈，请先将导出的日志文件附加到 Issue。', showArrow: false })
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
