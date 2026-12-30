import { SiteAccount, SiteCheck, SiteLoginSpec } from '../../services/SiteLoginService';
import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard, PillTag } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { PageHeading, SettingGroup, SettingRow } from '../../components/ui/SettingsWidgets';
import { AppearancePage } from './AppearancePage';
import { NetworkSettingsPage } from './NetworkSettingsPage';
import { DownloadsSettingsPage } from './DownloadsSettingsPage';
import { StorageSettingsPage } from './StorageSettingsPage';
import { AccountsPage } from './AccountsPage';
import { CoreSettingsPage } from './CoreSettingsPage';
import { HelpPage } from './HelpPage';
import { AboutPage } from './AboutPage';

@Component
export struct SettingsPage {
  @Prop section: string = '';
  @Prop glassEnabled: boolean = true;
  @Prop themeMode: string = 'system';
  @Prop fontScale: number = 1.0;
  @Prop wifiOnly: boolean = false;
  @Prop dataSaver: boolean = false;
  @Prop networkNotice: string = '';
  @Prop proxyUrl: string = '';
  @Prop proxyMsg: string = '';
  @Prop connections: number = 8;
  @Prop codecPref: string = 'compat';
  @Prop showHdr: boolean = true;
  @Prop wantSubs: boolean = true;
  @Prop defaultRes: number = 0;
  @Prop audioOnly: boolean = false;
  @Prop audioQuality: string = 'best';
  @Prop speedLimitKB: number = 0;
  @Prop speedLimitNotice: string = '';
  @Prop saveDir: string = '';
  @Prop fileCount: number = 0;
  @Prop totalBytes: number = 0;
  @Prop biliLoggedIn: boolean = false;
  @Prop biliName: string = '';
  @Prop biliVip: string = '';
  @Prop biliOffline: boolean = false;
  @Prop biliExpired: boolean = false;
  @Prop qrUri: string = '';
  @Prop qrMsg: string = '';
  @Prop favMsg: string = '';
  @Prop sites: SiteLoginSpec[] = [];
  @Prop accounts: SiteAccount[] = [];
  @Prop checks: SiteCheck[] = [];
  @Prop checkSites: string[] = [];
  @Prop siteMsg: string = '';
  @Prop siteBusy: boolean = false;
  @Prop coreVersion: string = '';
  @Prop coreLatestMsg: string = '';
  @Prop appLatestMsg: string = '';
  @Prop updateMsg: string = '';
  @Prop diagMsg: string = '';
  @Prop helpRemoteMsg: string = '';
  onSection: (section: string) => void = (section: string) => {};
  onBack: () => void = () => {};
  onTheme: (mode: string) => void = (mode: string) => {};
  onFontScale: (scale: number) => void = (scale: number) => {};
  onWifiOnly: (value: boolean) => void = (value: boolean) => {};
  onDataSaver: (value: boolean) => void = (value: boolean) => {};
  onProxyInput: (text: string) => void = (text: string) => {};
  onApplyProxy: () => void = () => {};
  onConnections: (n: number) => void = (n: number) => {};
  onCodec: (value: string) => void = (value: string) => {};
  onShowHdr: (value: boolean) => void = (value: boolean) => {};
  onWantSubs: (value: boolean) => void = (value: boolean) => {};
  onDefaultRes: (value: number) => void = (value: number) => {};
  onAudioOnly: (value: boolean) => void = (value: boolean) => {};
  onAudioQuality: (value: string) => void = (value: string) => {};
  onSpeedIndex: (index: number) => void = (index: number) => {};
  onPickSaveDir: () => void = () => {};
  onResetSaveDir: () => void = () => {};
  onOpenFiles: () => void = () => {};
  onOpenFavorites: () => void = () => {};
  onStartQr: () => void = () => {};
  onCancelQr: () => void = () => {};
  onLogoutBili: () => void = () => {};
  onReloadAccounts: () => void = () => {};
  onOpenSite: (site: string) => void = (site: string) => {};
  onTestSite: (site: string) => void = (site: string) => {};
  onLogoutSite: (site: string) => void = (site: string) => {};
  onCheckCore: () => void = () => {};
  onResetCore: () => void = () => {};
  onCheckApp: () => void = () => {};
  onExportDiag: () => void = () => {};
  onLoadHelp: () => void = () => {};
  onCopy: (text: string) => void = (text: string) => {};

  private themeLabel(): string {
    if (this.themeMode === 'dark') {
      return '深色';
    }
    if (this.themeMode === 'oled') {
      return 'OLED 纯黑';
    }
    if (this.themeMode === 'light') {
      return '浅色';
    }
    return '跟随系统';
  }

  build() {
    if (this.section === 'downloads') {
      DownloadsSettingsPage({
        connections: this.connections,
        codecPref: this.codecPref,
        showHdr: this.showHdr,
        wantSubs: this.wantSubs,
        defaultRes: this.defaultRes,
        audioOnly: this.audioOnly,
        audioQuality: this.audioQuality,
        speedLimitKB: this.speedLimitKB,
        speedLimitNotice: this.speedLimitNotice,
        onBack: () => {
          this.onBack();
        },
        onConnections: (n: number) => {
          this.onConnections(n);
        },
        onCodec: (value: string) => {
          this.onCodec(value);
        },
        onShowHdr: (value: boolean) => {
          this.onShowHdr(value);
        },
        onWantSubs: (value: boolean) => {
          this.onWantSubs(value);
        },
        onDefaultRes: (value: number) => {
          this.onDefaultRes(value);
        },
        onAudioOnly: (value: boolean) => {
          this.onAudioOnly(value);
        },
        onAudioQuality: (value: string) => {
          this.onAudioQuality(value);
        },
        onSpeedIndex: (index: number) => {
          this.onSpeedIndex(index);
        }
      })
    } else if (this.section === 'storage') {
      StorageSettingsPage({
        saveDir: this.saveDir,
        fileCount: this.fileCount,
        totalBytes: this.totalBytes,
        glassEnabled: this.glassEnabled,
        onBack: () => {
          this.onBack();
        },
        onPick: () => {
          this.onPickSaveDir();
        },
        onReset: () => {
          this.onResetSaveDir();
        },
        onOpenFiles: () => {
          this.onOpenFiles();
        },
        onCopyPath: (path: string) => {
          this.onCopy(path);
        }
      })
    } else if (this.section === 'appearance') {
      AppearancePage({
        themeMode: this.themeMode,
        fontScale: this.fontScale,
        glassEnabled: this.glassEnabled,
        onBack: () => {
          this.onBack();
        },
        onTheme: (mode: string) => {
          this.onTheme(mode);
        },
        onFontScale: (scale: number) => {
          this.onFontScale(scale);
        }
      })
    } else if (this.section === 'network') {
      NetworkSettingsPage({
        wifiOnly: this.wifiOnly,
        dataSaver: this.dataSaver,
        notice: this.networkNotice,
        proxyUrl: this.proxyUrl,
        proxyMsg: this.proxyMsg,
        glassEnabled: this.glassEnabled,
        onBack: () => {
          this.onBack();
        },
        onWifiOnly: (value: boolean) => {
          this.onWifiOnly(value);
        },
        onDataSaver: (value: boolean) => {
          this.onDataSaver(value);
        },
        onProxyInput: (text: string) => {
          this.onProxyInput(text);
        },
        onApplyProxy: () => {
          this.onApplyProxy();
        }
      })
    } else if (this.section === 'accounts') {
      AccountsPage({
        biliLoggedIn: this.biliLoggedIn,
        biliName: this.biliName,
        biliVip: this.biliVip,
        biliOffline: this.biliOffline,
        biliExpired: this.biliExpired,
        qrUri: this.qrUri,
        qrMsg: this.qrMsg,
        sites: this.sites,
        accounts: this.accounts,
        checks: this.checks,
        checkSites: this.checkSites,
        siteMsg: this.siteMsg,
        siteBusy: this.siteBusy,
        favMsg: this.favMsg,
        glassEnabled: this.glassEnabled,
        onStartQr: () => {
          this.onStartQr();
        },
        onCancelQr: () => {
          this.onCancelQr();
        },
        onLogoutBili: () => {
          this.onLogoutBili();
        },
        onReloadAccounts: () => {
          this.onReloadAccounts();
        },
        onOpenSite: (site: string) => {
          this.onOpenSite(site);
        },
        onTestSite: (site: string) => {
          this.onTestSite(site);
        },
        onLogoutSite: (site: string) => {
          this.onLogoutSite(site);
        },
        onOpenFavorites: () => {
          this.onOpenFavorites();
        },
        onBack: () => {
          this.onBack();
        }
      })
    } else if (this.section === 'core') {
      CoreSettingsPage({
        coreVersion: this.coreVersion,
        coreLatestMsg: this.coreLatestMsg,
        appLatestMsg: this.appLatestMsg,
        updateMsg: this.updateMsg,
        diagMsg: this.diagMsg,
        onBack: () => {
          this.onBack();
        },
        onCheckCore: () => {
          this.onCheckCore();
        },
        onResetCore: () => {
          this.onResetCore();
        },
        onCheckApp: () => {
          this.onCheckApp();
        },
        onExportDiag: () => {
          this.onExportDiag();
        }
      })
    } else if (this.section === 'help') {
      HelpPage({
        remoteMsg: this.helpRemoteMsg,
        glassEnabled: this.glassEnabled,
        onBack: () => {
          this.onBack();
        },
        onLoadRemote: () => {
          this.onLoadHelp();
        },
        onCopy: (text: string) => {
          this.onCopy(text);
        }
      })
    } else if (this.section === 'about') {
      AboutPage({
        glassEnabled: this.glassEnabled,
        onBack: () => {
          this.onBack();
        },
        onOpenHelp: () => {
          this.onSection('help');
        },
        onOpenCore: () => {
          this.onSection('core');
        }
      })
    } else {
      Scroll() {
        Column({ space: 16 }) {
          PageHeading({ title: '我的', subtitle: '下载、网络与外观，按你的习惯设置' })
          AppCard({ radius: Radius.hero, pad: 18, glass: this.glassEnabled, elevated: true }) {
            Row({ space: 12 }) {
              Stack() {
                AppIcon({ name: 'user', glyphSize: 26, tint: $r('app.color.ds_primary_text') })
              }
              .width(56)
              .height(56)
              .borderRadius(19)
              .backgroundColor($r('app.color.ds_selected_bg'))
              Column({ space: 4 }) {
                Text('本机下载空间')
                  .fontSize(Type.cardTitle)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ds_text_primary'))
                Text('内容保存在设备本地，账号凭据不会离开应用沙箱。')
                  .fontSize(12)
                  .fontColor($r('app.color.ds_text_body'))
                  .lineHeight(18)
                Row({ space: 6 }) {
                  PillTag({ text: '本地运行' })
                  PillTag({ text: this.biliLoggedIn ? 'B站已登录' : '未登录账号' })
                }
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
          }
          SettingGroup({ title: '下载与文件' }) {
            Column() {
              SettingRow({
                icon: 'download',
                label: '下载与限速',
                caption: '连接数、清晰度、音频与编码',
                value: this.connections.toString() + ' 连接',
                onTap: () => {
                  this.onSection('downloads');
                }
              })
              Divider().color($r('app.color.ds_divider'))
              SettingRow({
                icon: 'folder',
                label: '文件与存储',
                caption: '保存目录与本地占用',
                value: this.fileCount.toString() + ' 个文件',
                onTap: () => {
                  this.onSection('storage');
                }
              })
              Divider().color($r('app.color.ds_divider'))
              SettingRow({
                icon: 'star',
                label: '我的收藏',
                caption: 'B站收藏夹与稍后再看',
                onTap: () => {
                  this.onOpenFavorites();
                }
              })
            }
            .width('100%')
          }
          SettingGroup({ title: '网络与账号' }) {
            Column() {
              SettingRow({
                icon: 'wifi',
                label: '网络与流量',
                caption: '仅 Wi-Fi、省流量与网络代理',
                value: this.wifiOnly ? '仅 Wi-Fi' : (this.proxyUrl.length > 0 ? '已配置代理' : '自动'),
                onTap: () => {
                  this.onSection('network');
                }
              })
              Divider().color($r('app.color.ds_divider'))
              SettingRow({
                icon: 'user',
                label: '账号与登录',
                caption: 'B站扫码与站点网页授权',
                value: this.biliLoggedIn ? 'B站已登录' : '扫码登录',
                onTap: () => {
                  this.onSection('accounts');
                }
              })
            }
            .width('100%')
          }
          SettingGroup({ title: '个性化与系统' }) {
            Column() {
              SettingRow({
                icon: 'spark',
                label: '外观与字号',
                caption: '浅色、深色、OLED 与系统字体比例',
                value: this.themeLabel(),
                onTap: () => {
                  this.onSection('appearance');
                }
              })
              Divider().color($r('app.color.ds_divider'))
              SettingRow({
                icon: 'settings',
                label: '内核与更新',
                caption: '解析内核、应用更新与诊断',
                value: this.coreVersion.length > 0 ? '版本已加载' : '检查更新',
                onTap: () => {
                  this.onSection('core');
                }
              })
              Divider().color($r('app.color.ds_divider'))
              SettingRow({
                icon: 'info',
                label: '帮助与反馈',
                caption: '常见问题与问题反馈',
                onTap: () => {
                  this.onSection('help');
                }
              })
              Divider().color($r('app.color.ds_divider'))
              SettingRow({
                icon: 'document',
                label: '关于应用',
                caption: '版本、设计语言与开源声明',
                onTap: () => {
                  this.onSection('about');
                }
              })
            }
            .width('100%')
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
}
