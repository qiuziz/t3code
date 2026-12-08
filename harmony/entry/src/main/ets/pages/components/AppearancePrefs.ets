import { ConfigurationConstant } from '@kit.AbilityKit';
import { common } from '@kit.AbilityKit';
import { IosTheme, IosColorScheme } from './IosTheme';
import { SettingsTheme } from './SettingsComponents';
import { ComposerTokens } from './ComposerSurface';
import {
  bindUiPrefsContext,
  durableReconcileString,
  durableWriteString,
} from './UiDurablePrefs';

export const COLOR_SCHEME_KEY: string = 't3ColorScheme';
export const SYSTEM_DARK_KEY: string = 't3SystemDark';
export const APPEARANCE_EPOCH_KEY: string = 't3AppearanceEpoch';
export const APPEARANCE_DARK_KEY: string = 't3AppearanceDark';

export const THEME_ACCENT_KEY: string = 't3ThemeAccent';

/** Accent palettes — incremental multi-theme until full uniwind theme packs land. */
export type ThemeAccentId = 't3-code' | 'indigo' | 'emerald' | 'amber' | 'rose';

export interface ThemeAccentOption {
  id: ThemeAccentId;
  label: string;
  lightPrimary: string;
  darkPrimary: string;
}

export const THEME_ACCENT_OPTIONS: ThemeAccentOption[] = [
  { id: 't3-code', label: 'T3 Code', lightPrimary: '#1B4ED8', darkPrimary: '#346BF1' },
  { id: 'indigo', label: 'Indigo', lightPrimary: '#4F46E5', darkPrimary: '#818CF8' },
  { id: 'emerald', label: 'Emerald', lightPrimary: '#047857', darkPrimary: '#34D399' },
  { id: 'amber', label: 'Amber', lightPrimary: '#B45309', darkPrimary: '#FBBF24' },
  { id: 'rose', label: 'Rose', lightPrimary: '#E11D48', darkPrimary: '#FB7185' },
];

export function readStoredThemeAccent(): ThemeAccentId {
  const stored: string | undefined = AppStorage.get<string>(THEME_ACCENT_KEY);
  for (let i: number = 0; i < THEME_ACCENT_OPTIONS.length; i++) {
    if (THEME_ACCENT_OPTIONS[i].id === stored) {
      return THEME_ACCENT_OPTIONS[i].id;
    }
  }
  return 't3-code';
}

export function themeAccentOption(id: ThemeAccentId): ThemeAccentOption {
  for (let i: number = 0; i < THEME_ACCENT_OPTIONS.length; i++) {
    if (THEME_ACCENT_OPTIONS[i].id === id) {
      return THEME_ACCENT_OPTIONS[i];
    }
  }
  return THEME_ACCENT_OPTIONS[0];
}


/**
 * Must run before the first readStoredColorScheme() so AppStorage survives process death.
 * Loads durable preferences (flushed) into AppStorage, then wires PersistentStorage for
 * in-process @StorageLink reactivity. Mirrors mobile preferences persistence.
 */
export function installAppearancePreferencePersistence(context?: common.Context): void {
  if (context !== undefined) {
    bindUiPrefsContext(context);
  }
  // Legacy PersistentStorage first (may hydrate AppStorage from older builds).
  PersistentStorage.persistProp(COLOR_SCHEME_KEY, 'system');
  PersistentStorage.persistProp(THEME_ACCENT_KEY, 't3-code');
  const scheme: string = durableReconcileString(COLOR_SCHEME_KEY, 'system');
  const accent: string = durableReconcileString(THEME_ACCENT_KEY, 't3-code');
  // Re-bind so StorageLink sees reconciled values.
  AppStorage.setOrCreate<string>(COLOR_SCHEME_KEY, scheme);
  AppStorage.setOrCreate<string>(THEME_ACCENT_KEY, accent);
}

export function readStoredColorScheme(): IosColorScheme {
  const stored: string | undefined = AppStorage.get<string>(COLOR_SCHEME_KEY);
  if (stored === 'light' || stored === 'dark' || stored === 'system') {
    return stored;
  }
  return 'system';
}

export function resolveDark(scheme: IosColorScheme): boolean {
  if (scheme === 'dark') {
    return true;
  }
  if (scheme === 'light') {
    return false;
  }
  const systemDark: boolean | undefined = AppStorage.get<boolean>(SYSTEM_DARK_KEY);
  return systemDark === true;
}

/** Record OS color mode for scheme === 'system'. */
export function syncSystemDarkFromColorMode(
  colorMode: ConfigurationConstant.ColorMode | undefined,
): void {
  const dark: boolean = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  AppStorage.setOrCreate<boolean>(SYSTEM_DARK_KEY, dark);
}

/** Mutate theme tokens used by every screen's build(). */
export function applyAppearanceTokens(scheme: IosColorScheme): void {
  const dark: boolean = resolveDark(scheme);
  IosTheme.applyScheme(dark);
  SettingsTheme.applyScheme(dark);
  ComposerTokens.applyScheme(dark);
  const accent: ThemeAccentOption = themeAccentOption(readStoredThemeAccent());
  IosTheme.PRIMARY = dark ? accent.darkPrimary : accent.lightPrimary;
  IosTheme.PRIMARY_FOREGROUND = '#FFFFFF';
  AppStorage.setOrCreate<boolean>(APPEARANCE_DARK_KEY, dark);
}

export function applyApplicationColorMode(
  scheme: IosColorScheme,
  appContext: common.ApplicationContext,
): void {
  if (scheme === 'light') {
    appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    return;
  }
  if (scheme === 'dark') {
    appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    return;
  }
  appContext.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
}

export function persistColorScheme(scheme: IosColorScheme): void {
  durableWriteString(COLOR_SCHEME_KEY, scheme);
  applyAppearanceTokens(scheme);
}

export function persistThemeAccent(accentId: ThemeAccentId): void {
  durableWriteString(THEME_ACCENT_KEY, accentId);
  applyAppearanceTokens(readStoredColorScheme());
  bumpAppearanceEpoch();
}

export function bumpAppearanceEpoch(): void {
  AppStorage.setOrCreate<number>(APPEARANCE_EPOCH_KEY, Date.now());
}

/** Re-apply tokens after OS appearance changes when the user chose System. */
export function refreshAppearanceAfterSystemChange(): void {
  const scheme: IosColorScheme = readStoredColorScheme();
  applyAppearanceTokens(scheme);
  bumpAppearanceEpoch();
}
