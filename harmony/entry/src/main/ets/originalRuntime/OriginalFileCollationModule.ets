import { i18n } from '@kit.LocalizationKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

class OriginalFileCollationModule extends UITurboModule {
  getSystemTimeZone(): string {
    // Public system-local timezone accessor. Do not set it, derive it from
    // the networking region, guess from offsets, or substitute UTC.
    const zone: string = i18n.getTimeZone().getID();
    if (zone.length === 0 || zone.length > 96 ||
        !/^[A-Za-z][A-Za-z0-9_+-]*(\/[A-Za-z0-9_+-]+)*$/.test(zone)) {
      throw new Error('E_ORIGINAL_SYSTEM_TIME_ZONE_UNAVAILABLE');
    }
    return zone;
  }

  getSystemLocale(): string {
    // Public API9. Reads the actual OS locale (language, script and region),
    // not the user's preferred-language list or this App's translation catalog.
    // No setter, clipboard, storage, file names or logging in this MAIN peer.
    const locale: string = i18n.System.getSystemLocale();
    if (locale.length === 0 || locale.length > 96 ||
        !/^[A-Za-z]{2,8}(?:-[A-Za-z0-9]{1,8})*$/.test(locale)) {
      throw new Error('E_ORIGINAL_FILE_COLLATION_UNAVAILABLE');
    }
    return locale;
  }
}

export function createOriginalFileCollationModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalFileCollationModule(ctx);
}
