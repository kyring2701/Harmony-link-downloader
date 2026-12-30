import { Radius, Space, Type } from '../../design/Tokens';
import { formatBytes } from '../../design/Format';
import { AppCard } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup, SettingRow, SubPageHeader } from '../../components/ui/SettingsWidgets';

@Component
export struct StorageSettingsPage {
  @Prop saveDir: string = '';
  @Prop fileCount: number = 0;
  @Prop totalBytes: number = 0;
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  onPick: () => void = () => {};
  onReset: () => void = () => {};
  onOpenFiles: () => void = () => {};
  onCopyPath: (path: string) => void = (path: string) => {};

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '文件与存储', subtitle: '下载文件的保存与导出位置', onBack: () => {
          this.onBack();
        } })
        AppCard({ radius: Radius.hero, pad: 18, glass: this.glassEnabled, elevated: true }) {
          Row({ space: 12 }) {
            Stack() {
              AppIcon({ name: 'folder', glyphSize: 24, tint: $r('app.color.ds_primary_text') })
            }
            .width(50)
            .height(50)
            .borderRadius(17)
            .backgroundColor($r('app.color.ds_selected_bg'))
            Column({ space: 3 }) {
              Text('应用内下载')
                .fontSize(Type.caption)
                .fontColor($r('app.color.ds_text_body'))
              Text(formatBytes(this.totalBytes))
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Text(this.fileCount.toString() + ' 个本地文件')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_muted'))
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
          }
          .width('100%')
          QButton({ label: '查看文件管理', icon: 'files', primary: false, onPress: () => {
            this.onOpenFiles();
          } })
        }
        SettingGroup({ title: '自动另存目录', caption: '下载完成后，会复制一份到系统授权的目录；删除历史记录不会删除实际文件。' }) {
          Column({ space: 10 }) {
            Row({ space: 10 }) {
              SettingRow({
                icon: 'download',
                label: this.saveDir.length > 0 ? '已选择系统目录' : '应用沙箱（默认）',
                caption: this.saveDir.length > 0 ? this.saveDir : '文件保存在应用私有下载目录中',
                showArrow: false
              })
            }
            .width('100%')
            Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
              QButton({
                label: this.saveDir.length > 0 ? '更改目录' : '选择另存目录',
                icon: 'folder',
                primary: true,
                onPress: () => {
                  this.onPick();
                }
              })
              if (this.saveDir.length > 0) {
                QButton({ label: '复制路径', icon: 'copy', primary: false, onPress: () => {
                  this.onCopyPath(this.saveDir);
                } })
                QButton({ label: '恢复默认', primary: false, danger: true, onPress: () => {
                  this.onReset();
                } })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding({ top: 6, bottom: 10 })
        }
        SettingGroup({ title: '存储说明' }) {
          Column() {
            SettingRow({ icon: 'info', label: '应用内副本', caption: '可在文件管理查看、播放、分享或导出。', showArrow: false })
            Divider().color($r('app.color.ds_divider'))
            SettingRow({ icon: 'trash', label: '清空下载记录', caption: '只删除记录，不影响磁盘里的实际文件。', showArrow: false })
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
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
