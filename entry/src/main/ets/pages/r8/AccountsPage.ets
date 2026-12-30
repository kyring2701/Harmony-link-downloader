import { SiteAccount, SiteCheck, SiteLoginSpec } from '../../services/SiteLoginService';
import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard, EmptyState, PillTag } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SettingGroup } from '../../components/ui/SettingsWidgets';

@Component
export struct AccountsPage {
  @Prop biliLoggedIn: boolean = false;
  @Prop biliName: string = '';
  @Prop biliVip: string = '';
  @Prop biliOffline: boolean = false;
  @Prop biliExpired: boolean = false;
  @Prop qrUri: string = '';
  @Prop qrMsg: string = '';
  @Prop sites: SiteLoginSpec[] = [];
  @Prop accounts: SiteAccount[] = [];
  @Prop checks: SiteCheck[] = [];
  @Prop checkSites: string[] = [];
  @Prop siteMsg: string = '';
  @Prop siteBusy: boolean = false;
  @Prop favMsg: string = '';
  @Prop glassEnabled: boolean = true;
  onStartQr: () => void = () => {};
  onCancelQr: () => void = () => {};
  onLogoutBili: () => void = () => {};
  onReloadAccounts: () => void = () => {};
  onOpenSite: (site: string) => void = (site: string) => {};
  onTestSite: (site: string) => void = (site: string) => {};
  onLogoutSite: (site: string) => void = (site: string) => {};
  onOpenFavorites: () => void = () => {};
  onBack: () => void = () => {};

  private accountOf(site: string): SiteAccount | null {
    for (let i = 0; i < this.accounts.length; i++) {
      if (this.accounts[i].site === site) {
        return this.accounts[i];
      }
    }
    return null;
  }

  private checkOf(site: string): SiteCheck | null {
    for (let i = 0; i < this.checkSites.length; i++) {
      if (this.checkSites[i] === site && i < this.checks.length) {
        return this.checks[i];
      }
    }
    return null;
  }

  private summary(site: string): string {
    const acc = this.accountOf(site);
    const chk = this.checkOf(site);
    let out = acc !== null ? '已保存登录' + (acc.count !== undefined ? ' · ' + acc.count.toString() + ' 项凭据' : '') :
      '未保存登录信息';
    if (chk !== null) {
      const state = chk.state ?? '';
      const stateText = state === 'valid' ? '有效' : (chk.offline ? '离线未确认' : (state === 'invalid' ? '已失效' : state));
      if (stateText.length > 0) {
        out = out + ' · ' + stateText;
      }
      if ((chk.text ?? '').length > 0) {
        out = out + '：' + (chk.text ?? '');
      }
    }
    return out;
  }

  private loggedSiteCount(): number {
    let n = 0;
    for (let i = 0; i < this.accounts.length; i++) {
      if (this.accounts[i].site !== 'bilibili') {
        n++;
      }
    }
    return n;
  }

  @Builder
  siteItem(spec: SiteLoginSpec) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        Stack() {
          Text((spec.label.length > 0 ? spec.label.substring(0, 1) : '站').toUpperCase())
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_primary_text'))
        }
        .width(36)
        .height(36)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_selected_bg'))
        Column({ space: 2 }) {
          Text(spec.label)
            .fontSize(Type.body)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.summary(spec.site))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        PillTag({ text: this.accountOf(spec.site) !== null ? '已保存' : '未登录' })
      }
      .width('100%')
      Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        QButton({
          label: this.accountOf(spec.site) !== null ? '重新授权' : '前往登录',
          compact: true,
          primary: this.accountOf(spec.site) === null,
          onPress: () => {
            this.onOpenSite(spec.site);
          }
        })
        QButton({
          label: '检查有效',
          compact: true,
          primary: false,
          disabled: this.siteBusy,
          onPress: () => {
            this.onTestSite(spec.site);
          }
        })
        if (this.accountOf(spec.site) !== null) {
          QButton({
            label: '退出登录',
            icon: 'trash',
            compact: true,
            primary: false,
            danger: true,
            onPress: () => {
              this.onLogoutSite(spec.site);
            }
          })
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Row({ space: 10 }) {
          QButton({ label: '返回', icon: 'back', compact: true, primary: false, onPress: () => {
            this.onBack();
          } })
          Column({ space: 2 }) {
            Text('账号与登录')
              .fontSize(Type.title)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.ds_text_primary'))
            Text('扫码授权 · 站点登录凭据仅保存在本机')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .padding({ top: 8 })
        AppCard({ radius: Radius.hero, pad: 18, glass: this.glassEnabled, elevated: true }) {
          Column({ space: 12 }) {
            Row({ space: 12 }) {
              Stack() {
                AppIcon({ name: 'user', glyphSize: 24, tint: this.biliLoggedIn ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary') })
              }
              .width(50)
              .height(50)
              .borderRadius(17)
              .backgroundColor(this.biliLoggedIn ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              Column({ space: 3 }) {
                Text('B站账号')
                  .fontSize(Type.cardTitle)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ds_text_primary'))
                Text(this.biliLoggedIn ? '已登录' + (this.biliVip.length > 0 ? ' · ' + this.biliVip : '') +
                  (this.biliOffline ? ' · 当前离线，暂按已登录处理' : '') : (this.biliExpired ? '登录已过期，请重新扫码' : '登录后可读取投稿、收藏夹和清晰度'))
                  .fontSize(12)
                  .fontColor($r('app.color.ds_text_body'))
                  .lineHeight(18)
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            if (this.biliLoggedIn) {
              Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                QButton({ label: '打开收藏夹', icon: 'star', primary: true, onPress: () => {
                  this.onOpenFavorites();
                } })
                QButton({ label: '退出 B站登录', icon: 'trash', primary: false, danger: true, onPress: () => {
                  this.onLogoutBili();
                } })
              }
              .width('100%')
              if (this.favMsg.length > 0) {
                Text(this.favMsg)
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_body'))
                  .width('100%')
              }
            } else {
              if (this.qrUri.length > 0) {
                Stack() {
                  Image(this.qrUri)
                    .width(196)
                    .height(196)
                    .objectFit(ImageFit.Contain)
                }
                .padding(10)
                .borderRadius(20)
                .backgroundColor($r('app.color.ds_card_bg'))
                .shadow({ radius: 14, color: $r('app.color.ds_shadow'), offsetY: 4 })
              }
              if (this.qrMsg.length > 0) {
                Text(this.qrMsg)
                  .fontSize(12)
                  .fontColor($r('app.color.ds_text_body'))
                  .lineHeight(18)
                  .width('100%')
              }
              Text('使用 B站客户端扫码确认。二维码会过期；取消或退出页面会停止轮询并清理本次登录状态。')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_muted'))
                .lineHeight(16)
                .width('100%')
              Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
                QButton({
                  label: this.qrUri.length > 0 ? '刷新二维码' : '生成登录二维码',
                  icon: 'user',
                  primary: true,
                  onPress: () => {
                    this.onStartQr();
                  }
                })
                if (this.qrUri.length > 0 || this.qrMsg.length > 0) {
                  QButton({ label: '取消登录', primary: false, onPress: () => {
                    this.onCancelQr();
                  } })
                }
              }
              .width('100%')
            }
          }
          .width('100%')
        }
        SettingGroup({ title: '其他站点账号', caption: this.siteMsg.length > 0 ? this.siteMsg : '站点来自内核动态元数据；授权在官方网页中完成，应用不读取密码或验证码。' }) {
          Column() {
            if (this.sites.length === 0) {
              EmptyState({ icon: 'user', title: '没有可用的站点元数据', description: '请等待内核准备完成后再试。' })
            } else {
              ForEach(this.sites, (spec: SiteLoginSpec) => {
                this.siteItem(spec)
                Divider().color($r('app.color.ds_divider'))
              }, (spec: SiteLoginSpec) => spec.site)
            }
          }
          .width('100%')
        }
        Row({ space: 8 }) {
          QButton({
            label: '刷新账号状态',
            icon: 'refresh',
            compact: true,
            primary: false,
            loading: this.siteBusy,
            onPress: () => {
              this.onReloadAccounts();
            }
          })
          Text('已保存 ' + this.loggedSiteCount().toString() + ' 个站点')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
        }
        .width('100%')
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
