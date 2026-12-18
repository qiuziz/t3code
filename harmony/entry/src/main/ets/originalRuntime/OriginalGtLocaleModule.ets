import { preferences } from '@kit.ArkData';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { i18n } from '@kit.LocalizationKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

const GT_STORE_NAME: string = 't3_original_gt_locale_v1';
const LOCALE_KEY: string = 'generaltranslation.locale';
const REGION_KEY: string = 'generaltranslation.region';
const ENABLE_KEY: string = 'generaltranslation.enable-i18n';

function isStoreKey(key: string): boolean {
  return key === LOCALE_KEY || key === REGION_KEY || key === ENABLE_KEY;
}

function validLanguageTag(tag: string): boolean {
  return tag.length > 0 && tag.length <= 96 &&
    /^[A-Za-z]{2,8}(-[A-Za-z0-9]{1,8})*$/.test(tag);
}

function validStoredValue(value: string): boolean {
  return value.length <= 96 && /^[A-Za-z0-9_.-]*$/.test(value);
}

class OriginalGtLocaleModule extends UITurboModule {
  multiply(left: number, right: number): number {
    return left * right;
  }

  getNativeLocales(): string[] {
    // GT expects actual preferred device languages in order, not the language
    // already displayed by this RN app. Never set OS/application language.
    const ordered: string[] = [];
    const seen: Set<string> = new Set<string>();
    try {
      const preferred: string[] = i18n.System.getPreferredLanguageList();
      for (const tag of preferred) {
        if (validLanguageTag(tag) && !seen.has(tag.toLowerCase())) {
          seen.add(tag.toLowerCase());
          ordered.push(tag);
        }
      }
    } catch {
      // The system-language API remains a real fallback if the list failed.
    }
    if (ordered.length > 0) { return ordered; }
    try {
      const system: string = i18n.System.getSystemLanguage();
      return validLanguageTag(system) ? [system] : [];
    } catch {
      return [];
    }
  }

  nativeStoreGet(key: string): string | null {
    if (!isStoreKey(key)) { return null; }
    try {
      const store: preferences.Preferences =
        preferences.getPreferencesSync(this.ctx.uiAbilityContext, { name: GT_STORE_NAME });
      if (!store.hasSync(key)) { return null; }
      const value: preferences.ValueType = store.getSync(key, '');
      // An explicitly stored empty region value is not a missing key.
      return typeof value === 'string' && validStoredValue(value) ? value : null;
    } catch {
      throw new Error('E_ORIGINAL_GT_STORAGE_UNAVAILABLE');
    }
  }

  nativeStoreSet(key: string, value: string): void {
    if (!isStoreKey(key) || !validStoredValue(value)) {
      throw new Error('E_ORIGINAL_GT_STORAGE_NOT_PERMITTED');
    }
    try {
      const store: preferences.Preferences =
        preferences.getPreferencesSync(this.ctx.uiAbilityContext, { name: GT_STORE_NAME });
      if (store.hasSync(key) && store.getSync(key, '') === value) { return; }
      store.putSync(key, value);
      // Applies immediately, like the stock Android SharedPreferences API.
      // API 13 has no flushSync; the void ABI does not acknowledge disk commit.
      void store.flush().catch((): void => {
        hilog.warn(0xD13, 'T3OriginalRN', 'Original scoped GT locale persistence failed');
      });
    } catch {
      throw new Error('E_ORIGINAL_GT_STORAGE_UNAVAILABLE');
    }
  }
}

export function createOriginalGtLocaleModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalGtLocaleModule(ctx);
}
