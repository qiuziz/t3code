import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { i18n } from '@kit.LocalizationKit';
import { APP_DISPLAY_LANGUAGE_KEY, APP_LANGUAGE_KEY, AppLanguageChoice,
  normalizeAppLanguage, resolveAppLanguage } from '../model/AppLanguage';

const PREF_FILE: string = 't3_language';
const PREF_VALUE: string = 'choice';

export class AppLanguageStore {
  static load(context: common.Context | undefined): void {
    let choice: AppLanguageChoice = 'system';
    if (context !== undefined) {
      try {
        const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_FILE });
        const value: preferences.ValueType = store.getSync(PREF_VALUE, 'system');
        if (typeof value === 'string') {
          choice = normalizeAppLanguage(value);
        }
      } catch (_) {
        // Preferences failure does not write a replacement or change the device.
      }
    }
    AppLanguageStore.publish(choice);
  }

  static refreshSystem(): void {
    AppLanguageStore.publish(normalizeAppLanguage(AppStorage.get<string>(APP_LANGUAGE_KEY) ?? 'system'));
  }

  static async save(context: common.Context, choice: AppLanguageChoice): Promise<void> {
    const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_FILE });
    await store.put(PREF_VALUE, choice);
    await store.flush();
    AppLanguageStore.publish(choice);
  }

  private static publish(choice: AppLanguageChoice): void {
    let systemLanguage: string = 'en';
    try {
      systemLanguage = i18n.System.getSystemLanguage();
    } catch (_) {
      // Only use English fallback: never alter any global language preference.
    }
    AppStorage.setOrCreate<string>(APP_LANGUAGE_KEY, choice);
    AppStorage.setOrCreate<string>(APP_DISPLAY_LANGUAGE_KEY, resolveAppLanguage(choice, systemLanguage));
  }
}
