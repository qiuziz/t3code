import { ConfigurationConstant, common } from '@kit.AbilityKit';
import { ComposerTokens } from './ComposerSurface';
import {
  IosColorScheme,
  IosTheme,
  MobileThemeId,
  MobileThemePalette,
  resolveMobileThemePalette,
} from './IosTheme';
import { SettingsTheme } from './SettingsComponents';
import { bindUiPrefsContext, durableSeedStringBeforePersistProp, durableWriteString } from './UiDurablePrefs';

export const COLOR_SCHEME_KEY: string = 't3ColorScheme';
export const SYSTEM_DARK_KEY: string = 't3SystemDark';
export const APPEARANCE_DARK_KEY: string = 't3AppearanceDark';
export const APPEARANCE_EPOCH_KEY: string = 't3AppearanceEpoch';
export const THEME_ACCENT_KEY: string = 't3ThemeAccent';
export const LIGHT_THEME_ID_KEY: string = 't3LightThemeId';
export const DARK_THEME_ID_KEY: string = 't3DarkThemeId';

export type ThemeAccentId = MobileThemeId;

export interface ThemeAccentOption {
  id: MobileThemeId;
  label: string;
  lightPrimary: string;
  darkPrimary: string;
}

export const MOBILE_THEME_OPTIONS: ThemeAccentOption[] = [
  { id: 't3-code', label: 'T3 Code', lightPrimary: '#1B4ED8', darkPrimary: '#346BF1' },
  { id: 't3-chat', label: 'T3 Chat', lightPrimary: '#DB2777', darkPrimary: '#F099D8' },
  { id: 'grove', label: 'Grove', lightPrimary: '#8F6410', darkPrimary: '#E3B34E' },
  { id: 'ocean', label: 'Ocean', lightPrimary: '#0A6F75', darkPrimary: '#5BD0D6' },
  { id: 'ember', label: 'Ember', lightPrimary: '#B23535', darkPrimary: '#F78A7A' },
  { id: 'iris', label: 'Iris', lightPrimary: '#A82C87', darkPrimary: '#F099D8' },
];

export const THEME_ACCENT_OPTIONS: ThemeAccentOption[] = MOBILE_THEME_OPTIONS;

let refreshWindowAppearance: (() => void) | null = null;

export function setWindowAppearanceRefresh(fn?: (() => void) | null): void {
  refreshWindowAppearance = fn ?? null;
}

export function registerWindowAppearanceRefresher(fn: (() => void) | null): void {
  refreshWindowAppearance = fn;
}

export function normalizeMobileThemeId(raw: string | undefined): MobileThemeId {
  if (raw === 't3-code' || raw === 't3-chat' || raw === 'grove' || raw === 'ocean' || raw === 'ember' || raw === 'iris') {
    return raw;
  }
  return 't3-code';
}

export function readStoredLightThemeId(): MobileThemeId {
  const stored: string | undefined = AppStorage.get<string>(LIGHT_THEME_ID_KEY);
  if (stored !== undefined && stored.length > 0) {
    return normalizeMobileThemeId(stored);
  }
  return normalizeMobileThemeId(AppStorage.get<string>(THEME_ACCENT_KEY));
}

export function readStoredDarkThemeId(): MobileThemeId {
  const stored: string | undefined = AppStorage.get<string>(DARK_THEME_ID_KEY);
  if (stored !== undefined && stored.length > 0) {
    return normalizeMobileThemeId(stored);
  }
  return normalizeMobileThemeId(AppStorage.get<string>(THEME_ACCENT_KEY));
}

export function readStoredThemeAccent(): ThemeAccentId {
  const dark: boolean = resolveDark(readStoredColorScheme());
  return dark ? readStoredDarkThemeId() : readStoredLightThemeId();
}

export function themeAccentOption(id: ThemeAccentId): ThemeAccentOption {
  for (let i: number = 0; i < MOBILE_THEME_OPTIONS.length; i++) {
    if (MOBILE_THEME_OPTIONS[i].id === id) {
      return MOBILE_THEME_OPTIONS[i];
    }
  }
  return MOBILE_THEME_OPTIONS[0];
}

export function themePreviewPalette(id: MobileThemeId, dark: boolean): MobileThemePalette {
  return resolveMobileThemePalette(id, dark);
}

export function installAppearancePreferencePersistence(context?: common.Context): void {
  if (context !== undefined) {
    bindUiPrefsContext(context);
  }
  const scheme: string = durableSeedStringBeforePersistProp(COLOR_SCHEME_KEY, 'system');
  const legacyAccent: string = durableSeedStringBeforePersistProp(THEME_ACCENT_KEY, 't3-code');
  const normalizedLegacy: MobileThemeId = normalizeMobileThemeId(legacyAccent);
  const lightTheme: string = durableSeedStringBeforePersistProp(LIGHT_THEME_ID_KEY, normalizedLegacy);
  const darkTheme: string = durableSeedStringBeforePersistProp(DARK_THEME_ID_KEY, normalizedLegacy);
  PersistentStorage.persistProp(COLOR_SCHEME_KEY, scheme);
  PersistentStorage.persistProp(THEME_ACCENT_KEY, normalizedLegacy);
  PersistentStorage.persistProp(LIGHT_THEME_ID_KEY, normalizeMobileThemeId(lightTheme));
  PersistentStorage.persistProp(DARK_THEME_ID_KEY, normalizeMobileThemeId(darkTheme));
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

export function syncSystemDarkFromColorMode(
  colorMode: ConfigurationConstant.ColorMode | undefined,
): void {
  const dark: boolean = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  AppStorage.setOrCreate<boolean>(SYSTEM_DARK_KEY, dark);
}

/** Mutate full uniwind palette tokens used by every screen's build(). */
export function applyAppearanceTokens(scheme: IosColorScheme): void {
  const dark: boolean = resolveDark(scheme);
  const activeThemeId: MobileThemeId = dark ? readStoredDarkThemeId() : readStoredLightThemeId();
  const palette: MobileThemePalette = IosTheme.applyTheme(activeThemeId, dark);
  SettingsTheme.applyPalette(palette);
  ComposerTokens.applyPalette(palette);
  AppStorage.setOrCreate<boolean>(APPEARANCE_DARK_KEY, dark);
  refreshWindowAppearance?.();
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
  bumpAppearanceEpoch();
}

export function persistThemeForAppearance(appearance: 'light' | 'dark', themeId: MobileThemeId): void {
  const key: string = appearance === 'light' ? LIGHT_THEME_ID_KEY : DARK_THEME_ID_KEY;
  durableWriteString(key, themeId);
  const dark: boolean = resolveDark(readStoredColorScheme());
  if ((appearance === 'dark') === dark) {
    durableWriteString(THEME_ACCENT_KEY, themeId);
  }
  applyAppearanceTokens(readStoredColorScheme());
  bumpAppearanceEpoch();
}

export function persistThemeForBothAppearances(themeId: MobileThemeId): void {
  durableWriteString(LIGHT_THEME_ID_KEY, themeId);
  durableWriteString(DARK_THEME_ID_KEY, themeId);
  durableWriteString(THEME_ACCENT_KEY, themeId);
  applyAppearanceTokens(readStoredColorScheme());
  bumpAppearanceEpoch();
}

export function persistThemeAccent(accentId: ThemeAccentId): void {
  persistThemeForBothAppearances(accentId);
}

export function bumpAppearanceEpoch(): void {
  AppStorage.setOrCreate<number>(APPEARANCE_EPOCH_KEY, Date.now());
}

export function refreshAppearanceAfterSystemChange(): void {
  const scheme: IosColorScheme = readStoredColorScheme();
  applyAppearanceTokens(scheme);
  bumpAppearanceEpoch();
}
