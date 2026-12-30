import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { fileIo as fs } from '@kit.CoreFileKit';
import { applyThemeMode } from '../utils/Theme';
import { shutdownPanEngineGlobal } from '../services/PanService';

const DOMAIN = 0x0000;
const TAG = 'EmptyAbilitySmoke';

interface StoredTheme {
  themeMode?: string;
}

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onCreate. ability=%{public}s reason=%{public}d',
      want.abilityName ?? '', launchParam.launchReason);
    this.applyStoredTheme();
    this.handleSharedWant(want);
    AppStorage.setOrCreate('appInForeground', true);
    this.syncSystemDark(this.context.config);
  }

  private syncSystemDark(config: Configuration): void {
    AppStorage.setOrCreate('systemDark',
      config.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    this.syncSystemDark(newConfig);
  }

  private applyStoredTheme(): void {
    try {
      const path = this.context.filesDir + '/settings.json';
      if (!fs.accessSync(path)) {
        return;
      }
      const rec = JSON.parse(fs.readTextSync(path)) as StoredTheme;
      applyThemeMode(this.context, rec.themeMode);
    } catch (e) {
      // First launch or unreadable settings: keep following the system theme.
    }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onNewWant. reason=%{public}d', launchParam.launchReason);
    this.handleSharedWant(want);
  }

  private collectStrings(value: Object, out: string[]): void {
    if (typeof value === 'string') {
      out.push(value as string);
      return;
    }
    if (Array.isArray(value)) {
      const items = value as Object[];
      for (let i = 0; i < items.length; i++) {
        this.collectStrings(items[i], out);
      }
    }
  }

  private handleSharedWant(want: Want): void {
    try {
      const values: string[] = [];
      if (want.uri) {
        this.collectStrings(want.uri, values);
      }
      const params = want.parameters;
      if (params) {
        const keys = Object.keys(params);
        for (let i = 0; i < keys.length; i++) {
          this.collectStrings(params[keys[i]], values);
        }
      }
      const text = values.join('\n');
      if (text.indexOf('http://') >= 0 || text.indexOf('https://') >= 0) {
        AppStorage.setOrCreate('sharedText', text);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to parse shared want. message=%{public}s', String(err));
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageCreate.');
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load pages/Index. code=%{public}d message=%{public}s',
          err.code, err.message);
        return;
      }
      hilog.info(DOMAIN, TAG, 'pages/Index loaded.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onWindowStageDestroy.');
  }

  onForeground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onForeground.');
    AppStorage.setOrCreate('appInForeground', true);
  }

  onBackground(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onBackground.');
    AppStorage.setOrCreate('appInForeground', false);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, 'EntryAbility onDestroy.');
    shutdownPanEngineGlobal();
  }
}
