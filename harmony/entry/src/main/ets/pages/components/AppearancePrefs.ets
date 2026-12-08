import { ConfigurationConstant } from '@kit.AbilityKit';
import { common } from '@kit.AbilityKit';
import { IosTheme, IosColorScheme } from './IosTheme';
import { SettingsTheme } from './SettingsComponents';
import { ComposerTokens } from './ComposerSurface';

export const COLOR_SCHEME_KEY: string = 't3ColorScheme';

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
  const systemDark: boolean | undefined = AppStorage.get<boolean>('t3SystemDark');
  return systemDark === true;
}

/** Mutate theme tokens used by every screen's build(). */
export function applyAppearanceTokens(scheme: IosColorScheme): void {
  const dark: boolean = resolveDark(scheme);
  IosTheme.applyScheme(dark);
  SettingsTheme.applyScheme(dark);
  ComposerTokens.applyScheme(dark);
  AppStorage.setOrCreate<boolean>('t3AppearanceDark', dark);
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
