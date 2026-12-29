import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { normalizeFontScale } from './Appearance';

export const THEME_SYSTEM: string = 'system';
export const THEME_LIGHT: string = 'light';
export const THEME_DARK: string = 'dark';
export const THEME_OLED: string = 'oled';

export interface ThemeChoice {
  value: string;
  label: string;
}

export const THEME_CHOICES: ThemeChoice[] = [
  { value: THEME_SYSTEM, label: '跟随系统' },
  { value: THEME_LIGHT, label: '浅色' },
  { value: THEME_DARK, label: '深色' },
  { value: THEME_OLED, label: '纯黑 OLED' }
];

export function normalizeThemeMode(mode: string | undefined): string {
  if (mode === THEME_LIGHT || mode === THEME_DARK || mode === THEME_OLED) {
    return mode;
  }
  return THEME_SYSTEM;
}

export function colorModeOf(mode: string): ConfigurationConstant.ColorMode {
  const m = normalizeThemeMode(mode);
  if (m === THEME_LIGHT) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  }
  if (m === THEME_DARK) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  if (m === THEME_OLED) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
}

export function applyFontScale(context: common.Context, scale: number | undefined): void {
  try {
    context.getApplicationContext().setFontSizeScale(normalizeFontScale(scale));
  } catch (e) {
    // 平台不支持时保持系统字号，不中断启动。
  }
}

/** Applies the stored appearance choice app-wide (pages, dialogs and system bars follow it). */
export function applyThemeMode(context: common.Context, mode: string | undefined): void {
  try {
    const appContext = context.getApplicationContext();
    appContext.setColorMode(colorModeOf(normalizeThemeMode(mode)));
  } catch (e) {
    // Keep the current system theme if the platform rejects the color mode.
  }
}
