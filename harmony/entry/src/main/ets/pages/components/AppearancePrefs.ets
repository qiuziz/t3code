import { ConfigurationConstant } from '@kit.AbilityKit';
import { common } from '@kit.AbilityKit';
import { IosTheme, IosColorScheme } from './IosTheme';
import { SettingsTheme } from './SettingsComponents';
import { ComposerTokens } from './ComposerSurface';
import {
  bindUiPrefsContext,
  durableSeedStringBeforePersistProp,
  durableWriteString,
} from './UiDurablePrefs';

export const COLOR_SCHEME_KEY: string = 't3ColorScheme';
export const SYSTEM_DARK_KEY: string = 't3SystemDark';
export const APPEARANCE_EPOCH_KEY: string = 't3AppearanceEpoch';
export const APPEARANCE_DARK_KEY: string = 't3AppearanceDark';

export const THEME_ACCENT_KEY: string = 't3ThemeAccent';

/** Accent palettes — incremental multi-theme until full uniwind theme packs land. */
export type ThemeAccentId = 't3-code' | 'indigo' | 'emerald' | 'amber' | 'rose' | 'violet' | 'slate' | 'cyan' | 'teal' | 'orange' | 'fuchsia';

export interface ThemeAccentOption {
  id: ThemeAccentId;
  label: string;
  lightPrimary: string;
  darkPrimary: string;
  /** Optional surface remints for multi-theme packs (beyond primary actions). */
  lightSubtleBg?: string;
  darkSubtleBg?: string;
  lightBorder?: string;
  darkBorder?: string;
  lightSky?: string;
  darkSky?: string;
}

export const THEME_ACCENT_OPTIONS: ThemeAccentOption[] = [
  {
    id: 't3-code', label: 'T3 Code',
    lightPrimary: '#1B4ED8', darkPrimary: '#346BF1',
    lightSubtleBg: '#F4F6FB', darkSubtleBg: '#12141A',
    lightBorder: '#E4E7EF', darkBorder: '#1C1F27',
    lightSky: '#2563EB', darkSky: '#60A5FA',
  },
  {
    id: 'indigo', label: 'Indigo',
    lightPrimary: '#4F46E5', darkPrimary: '#818CF8',
    lightSubtleBg: '#F5F3FF', darkSubtleBg: '#14121C',
    lightBorder: '#E7E5F5', darkBorder: '#221F2E',
    lightSky: '#6366F1', darkSky: '#A5B4FC',
  },
  {
    id: 'emerald', label: 'Emerald',
    lightPrimary: '#047857', darkPrimary: '#34D399',
    lightSubtleBg: '#F1F8F4', darkSubtleBg: '#101814',
    lightBorder: '#D9EBE1', darkBorder: '#1A2420',
    lightSky: '#059669', darkSky: '#6EE7B7',
  },
  {
    id: 'amber', label: 'Amber',
    lightPrimary: '#B45309', darkPrimary: '#FBBF24',
    lightSubtleBg: '#FFF8EF', darkSubtleBg: '#18140E',
    lightBorder: '#F0E2CC', darkBorder: '#2A2216',
    lightSky: '#D97706', darkSky: '#FCD34D',
  },
  {
    id: 'rose', label: 'Rose',
    lightPrimary: '#E11D48', darkPrimary: '#FB7185',
    lightSubtleBg: '#FFF1F3', darkSubtleBg: '#1A1214',
    lightBorder: '#F4D7DD', darkBorder: '#2A1B20',
    lightSky: '#F43F5E', darkSky: '#FDA4AF',
  },
  {
    id: 'violet', label: 'Violet',
    lightPrimary: '#7C3AED', darkPrimary: '#A78BFA',
    lightSubtleBg: '#F7F2FF', darkSubtleBg: '#15121C',
    lightBorder: '#E8DDF8', darkBorder: '#241E2E',
    lightSky: '#8B5CF6', darkSky: '#C4B5FD',
  },
  {
    id: 'slate', label: 'Slate',
    lightPrimary: '#334155', darkPrimary: '#94A3B8',
    lightSubtleBg: '#F5F7FA', darkSubtleBg: '#111316',
    lightBorder: '#E2E8F0', darkBorder: '#1E232B',
    lightSky: '#475569', darkSky: '#CBD5E1',
  },
  {
    id: 'cyan', label: 'Cyan',
    lightPrimary: '#0E7490', darkPrimary: '#22D3EE',
    lightSubtleBg: '#F0FBFD', darkSubtleBg: '#0E1618',
    lightBorder: '#D0E8EE', darkBorder: '#1A272B',
    lightSky: '#0891B2', darkSky: '#67E8F9',
  },
  {
    id: 'teal', label: 'Teal',
    lightPrimary: '#0F766E', darkPrimary: '#2DD4BF',
    lightSubtleBg: '#F0FAF8', darkSubtleBg: '#0E1716',
    lightBorder: '#D0E8E4', darkBorder: '#1A2724',
    lightSky: '#0D9488', darkSky: '#5EEAD4',
  },
  {
    id: 'orange', label: 'Orange',
    lightPrimary: '#C2410C', darkPrimary: '#FB923C',
    lightSubtleBg: '#FFF7ED', darkSubtleBg: '#18120E',
    lightBorder: '#F0DDCC', darkBorder: '#2A2118',
    lightSky: '#EA580C', darkSky: '#FDBA74',
  },
  {
    id: 'fuchsia', label: 'Fuchsia',
    lightPrimary: '#A21CAF', darkPrimary: '#E879F9',
    lightSubtleBg: '#FDF4FF', darkSubtleBg: '#17121A',
    lightBorder: '#F0D9F5', darkBorder: '#281E2C',
    lightSky: '#C026D3', darkSky: '#F0ABFC',
  },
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
  // Seed AppStorage from durable prefs (flushSync source of truth) BEFORE persistProp.
  const scheme: string = durableSeedStringBeforePersistProp(COLOR_SCHEME_KEY, 'system');
  const accent: string = durableSeedStringBeforePersistProp(THEME_ACCENT_KEY, 't3-code');
  PersistentStorage.persistProp(COLOR_SCHEME_KEY, scheme);
  PersistentStorage.persistProp(THEME_ACCENT_KEY, accent);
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
  if (dark) {
    if (accent.darkSubtleBg !== undefined) {
      IosTheme.SUBTLE_BG = accent.darkSubtleBg;
      IosTheme.ROW_HOVER_BG = accent.darkSubtleBg;
      IosTheme.ROW_HOVER = accent.darkSubtleBg;
    }
    if (accent.darkBorder !== undefined) {
      IosTheme.BORDER = accent.darkBorder;
      IosTheme.COMPOSER_BORDER = accent.darkBorder;
    }
    if (accent.darkSky !== undefined) {
      IosTheme.SKY = accent.darkSky;
      IosTheme.STATUS_SKY = accent.darkSky;
    }
  } else {
    if (accent.lightSubtleBg !== undefined) {
      IosTheme.SUBTLE_BG = accent.lightSubtleBg;
      IosTheme.ROW_HOVER_BG = accent.lightSubtleBg;
      IosTheme.ROW_HOVER = accent.lightSubtleBg;
    }
    if (accent.lightBorder !== undefined) {
      IosTheme.BORDER = accent.lightBorder;
      IosTheme.COMPOSER_BORDER = accent.lightBorder;
    }
    if (accent.lightSky !== undefined) {
      IosTheme.SKY = accent.lightSky;
      IosTheme.STATUS_SKY = accent.lightSky;
    }
  }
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
