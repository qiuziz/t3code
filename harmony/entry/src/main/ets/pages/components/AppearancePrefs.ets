import { ConfigurationConstant } from '@kit.AbilityKit';
import { common } from '@kit.AbilityKit';
import { IosTheme, IosColorScheme } from './IosTheme';
import { SettingsTheme } from './SettingsComponents';
import { ComposerTokens } from './ComposerSurface';

export const COLOR_SCHEME_KEY: string = 't3ColorScheme';
export const SYSTEM_DARK_KEY: string = 't3SystemDark';
export const APPEARANCE_EPOCH_KEY: string = 't3AppearanceEpoch';
export const APPEARANCE_DARK_KEY: string = 't3AppearanceDark';

/**
 * Must run before the first readStoredColorScheme() so AppStorage survives process death.
 * Mirrors mobile preferences persistence for appearance.
 */
export function installAppearancePreferencePersistence(): void {
  PersistentStorage.persistProp(COLOR_SCHEME_KEY, 'system');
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
  AppStorage.setOrCreate<string>(COLOR_SCHEME_KEY, scheme);
  applyAppearanceTokens(scheme);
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
