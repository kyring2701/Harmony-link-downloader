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
  @Prop accentColor: string = 'deepblue';
  @Prop reduceMotion: boolean = false;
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
  @Prop panLoggedCount: number = 0;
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
  onAccent: (value: string) => void = (value: string) => {};
  onGlassChange: (value: boolean) => void = (value: boolean) => {};
  onReduceMotionChange: (value: boolean) => void = (value: boolean) => {};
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
  onSpeedLimit: (kb: number) => void = (kb: number) => {};
  onPickSaveDir: () => void = () => {};
  onResetSaveDir: () => void = () => {};
  onOpenFiles: () => void = () => {};
  onOpenFavorites: () => void = () => {};
  onOpenHistory: () => void = () => {};
  onOpenPanAccounts: () => void = () => {};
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
        },
        onSpeedLimit: (kb: number) => {
          this.onSpeedLimit(kb);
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
        accentColor: this.accentColor,
        reduceMotion: this.reduceMotion,
        onBack: () => {
          this.onBack();
        },
        onTheme: (mode: string) => {
          this.onTheme(mode);
        },
        onFontScale: (scale: number) => {
          this.onFontScale(scale);
        },
        onAccent: (value: string) => {
          this.onAccent(value);
        },
        onGlassChange: (value: boolean) => {
          this.onGlassChange(value);
        },
        onReduceMotionChange: (value: boolean) => {
          this.onReduceMotionChange(value);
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
        Column({ space: 20 }) {
          Text('我的')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
            .height(52)
            .padding({ left: 2 })

          SettingGroup({ title: '内容与下载' }) {
            Column() {
              SettingRow({
                icon: 'star',
                label: '收藏',
                onTap: () => {
                  this.onOpenFavorites();
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'history',
                label: '历史记录',
                onTap: () => {
                  this.onOpenHistory();
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'download',
                label: '下载设置',
                value: this.connections.toString() + ' 个连接',
                onTap: () => {
                  this.onSection('downloads');
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'folder',
                label: '存储位置',
                value: this.saveDir.length > 0 ? '自定义目录' : '默认目录',
                onTap: () => {
                  this.onSection('storage');
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'wifi',
                label: '网络及限速',
                value: this.speedLimitKB > 0 ? this.speedLimitKB.toString() + ' KB/s' :
                  (this.wifiOnly ? '仅 Wi-Fi' : (this.proxyUrl.length > 0 ? '已配置代理' : '不限速')),
                onTap: () => {
                  this.onSection('network');
                }
              })
            }
            .width('100%')
          }

          SettingGroup({ title: '账号' }) {
            Column() {
              SettingRow({
                icon: 'user',
                label: '平台账号',
                value: this.biliLoggedIn ? 'B站已登录' : '扫码登录',
                onTap: () => {
                  this.onSection('accounts');
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'cloud',
                label: '网盘账号',
                value: this.panLoggedCount > 0 ? this.panLoggedCount.toString() + ' 个已登录' : '未登录',
                onTap: () => {
                  this.onOpenPanAccounts();
                }
              })
            }
            .width('100%')
          }

          SettingGroup({ title: '偏好' }) {
            Column() {
              SettingRow({
                icon: 'appearance',
                label: '外观与主题',
                value: this.themeLabel(),
                onTap: () => {
                  this.onSection('appearance');
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'document',
                label: '文字大小',
                value: Math.round(this.fontScale * 100).toString() + '%',
                onTap: () => {
                  this.onSection('appearance');
                }
              })
            }
            .width('100%')
          }

          SettingGroup({ title: '其他' }) {
            Column() {
              SettingRow({
                icon: 'refresh',
                label: '检查更新',
                onTap: () => {
                  this.onSection('core');
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'help',
                label: '帮助与反馈',
                onTap: () => {
                  this.onSection('help');
                }
              })
              Divider().strokeWidth(0.5).color($r('app.color.ds_divider_soft'))
              SettingRow({
                icon: 'info',
                label: '关于',
                onTap: () => {
                  this.onSection('about');
                }
              })
            }
            .width('100%')
          }

          Column().height(158)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 6 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
  }
}
