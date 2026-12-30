import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { normalizeFontScale } from './Appearance';

export const THEME_SYSTEM: string = 'system';
export const THEME_LIGHT: string = 'light';
export const THEME_DARK: string = 'dark';
export const THEME_OLED: string = 'oled';

export const DEFAULT_ACCENT: string = 'deepblue';

export interface AccentChoice {
  value: string;
  label: string;
  color: string;
}

export const ACCENT_CHOICES: AccentChoice[] = [
  { value: 'deepblue', label: '深邃蓝', color: '#4D6BFE' },
  { value: 'lake', label: '湖水蓝', color: '#007DCC' },
  { value: 'teal', label: '青绿色', color: '#00897B' },
  { value: 'mint', label: '薄荷绿', color: '#16A085' },
  { value: 'aurora', label: '极光紫', color: '#8064E8' },
  { value: 'sakura', label: '樱花粉', color: '#D95D91' },
  { value: 'sunset', label: '日落橙', color: '#E87530' },
  { value: 'graphite', label: '石墨灰', color: '#596579' }
];

export function normalizeAccent(value: string | undefined): string {
  if (value && value.length > 0) {
    for (let i = 0; i < ACCENT_CHOICES.length; i++) {
      if (ACCENT_CHOICES[i].value === value) {
        return value;
      }
    }
    if (/^#[0-9a-fA-F]{6}$/.test(value)) {
      return value.toUpperCase();
    }
  }
  return DEFAULT_ACCENT;
}

export function accentColor(value: string | undefined): string {
  const v = normalizeAccent(value);
  if (v.startsWith('#')) {
    return v;
  }
  for (let i = 0; i < ACCENT_CHOICES.length; i++) {
    if (ACCENT_CHOICES[i].value === v) {
      return ACCENT_CHOICES[i].color;
    }
  }
  return '#4D6BFE';
}

export function accentLabel(value: string | undefined): string {
  const v = normalizeAccent(value);
  for (let i = 0; i < ACCENT_CHOICES.length; i++) {
    if (ACCENT_CHOICES[i].value === v) {
      return ACCENT_CHOICES[i].label;
    }
  }
  return v.startsWith('#') ? '自定义' : '深邃蓝';
}

function hexPart(hex: string, start: number): number {
  const n = parseInt(hex.substring(start, start + 2), 16);
  return isNaN(n) ? 0 : n;
}

function hex2(n: number): string {
  const v = Math.max(0, Math.min(255, Math.round(n)));
  return (v < 16 ? '0' : '') + v.toString(16);
}

export function mixHex(base: string, other: string, ratio: number): string {
  const a = accentColor(base);
  if (!/^#[0-9a-fA-F]{6}$/.test(other)) {
    return a;
  }
  const r = Math.max(0, Math.min(1, ratio));
  return '#' + hex2(hexPart(a, 1) * (1 - r) + hexPart(other, 1) * r) +
    hex2(hexPart(a, 3) * (1 - r) + hexPart(other, 3) * r) +
    hex2(hexPart(a, 5) * (1 - r) + hexPart(other, 5) * r);
}

/** True when the effective appearance is dark (explicit mode, or system cache). */
export function isDarkAppearance(mode: string): boolean {
  if (mode === THEME_DARK || mode === THEME_OLED) {
    return true;
  }
  if (mode === THEME_LIGHT) {
    return false;
  }
  return AppStorage.get<boolean>('systemDark') === true;
}

export function accentPrimary(value: string, mode: string): string {
  return isDarkAppearance(mode) ? mixHex(value, '#FFFFFF', 0.28) : accentColor(value);
}

export function accentPrimaryText(value: string, mode: string): string {
  return isDarkAppearance(mode) ? mixHex(value, '#FFFFFF', 0.42) : mixHex(value, '#000000', 0.22);
}

export function accentSelectedBg(value: string, mode: string): string {
  if (mode === THEME_OLED) {
    return mixHex(value, '#000000', 0.76);
  }
  return isDarkAppearance(mode) ? mixHex(value, '#1B1D23', 0.72) : mixHex(value, '#FFFFFF', 0.88);
}

export function themePageBg(mode: string): string {
  return mode === THEME_OLED ? '#000000' : (isDarkAppearance(mode) ? '#111216' : '#F7F8FA');
}

export function themeCardBg(mode: string): string {
  return mode === THEME_OLED ? '#0B0C0F' : (isDarkAppearance(mode) ? '#1B1D23' : '#FFFFFF');
}

export function themeChipBg(mode: string): string {
  return mode === THEME_OLED ? '#14161B' : (isDarkAppearance(mode) ? '#242832' : '#EEF0F4');
}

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

/** Stable resource suffix for preset accents; custom colors use the default glyph set. */
export function accentKey(value: string | undefined): string {
  const v = normalizeAccent(value);
  for (let i = 0; i < ACCENT_CHOICES.length; i++) {
    if (ACCENT_CHOICES[i].value === v) {
      return v;
    }
  }
  return DEFAULT_ACCENT;
}
