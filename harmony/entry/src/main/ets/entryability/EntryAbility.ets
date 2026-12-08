import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import {
  applyAppearanceTokens,
  applyApplicationColorMode,
  installAppearancePreferencePersistence,
  readStoredColorScheme,
  refreshAppearanceAfterSystemChange,
  syncSystemDarkFromColorMode,
} from '../pages/components/AppearancePrefs';
import { installShelfPreferencePersistence } from '../pages/components/ShelfPrefs';
import { refreshPushRegistration } from '../push/PushRegistration';
import {
  localPushContentFromReceiveData,
  publishLocalPushNotification,
} from '../push/PushLocalNotifier';
import { pushService } from '@kit.PushKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';

const DOMAIN = 0x0000;
const PENDING_PAIRING_KEY = 't3PendingPairingUrl';
const PENDING_THREAD_KEY = 't3PendingOpenThreadId';
const APP_FOREGROUND_KEY = 't3AppForeground';
const BACKGROUNDED_AT_KEY = 't3AppBackgroundedAtMs';
const LAST_BACKGROUND_MS_KEY = 't3LastBackgroundMs';

/** Reads `t3code://pair?pairingUrl=<encoded>`; the mobile app uses the same app link. */
export function pairingUrlFromWant(want: Want): string {
  const uri: string = typeof want.uri === 'string' ? want.uri : '';
  if (uri.length === 0 || uri.toLowerCase().indexOf('t3code://pair') !== 0) {
    return '';
  }
  const queryAt: number = uri.indexOf('?');
  if (queryAt < 0) {
    return '';
  }
  const body: string = uri.substring(queryAt + 1);
  const segments: string[] = body.split('&');
  for (let i: number = 0; i < segments.length; i++) {
    const segment: string = segments[i];
    const equalsAt: number = segment.indexOf('=');
    if (equalsAt <= 0) {
      continue;
    }
    if (segment.substring(0, equalsAt) !== 'pairingUrl') {
      continue;
    }
    const raw: string = segment.substring(equalsAt + 1);
    try {
      return decodeURIComponent(raw);
    } catch (_err) {
      return raw;
    }
  }
  return '';
}

function routePairingWant(want: Want): void {
  const pairingUrl: string = pairingUrlFromWant(want);
  if (pairingUrl.length > 0) {
    AppStorage.setOrCreate(PENDING_PAIRING_KEY, pairingUrl);
  }
  routeNotificationWant(want);
}

/** Opens a thread when the user taps a local/remote completion notification. */
function routeNotificationWant(want: Want): void {
  try {
    if (want.parameters === undefined || want.parameters === null) {
      return;
    }
    const threadRaw: Object | undefined = want.parameters['t3_thread_id'] as Object | undefined;
    if (typeof threadRaw === 'string' && threadRaw.trim().length > 0) {
      AppStorage.setOrCreate(PENDING_THREAD_KEY, threadRaw.trim());
    }
  } catch (_caught) {
  }
}


export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // Durable prefs + PersistentStorage before any AppStorage read (cold-start safe).
    installAppearancePreferencePersistence(this.context);
    installShelfPreferencePersistence(this.context);
    try {
      syncSystemDarkFromColorMode(this.context.config.colorMode);
    } catch (_caught) {
      AppStorage.setOrCreate<boolean>('t3SystemDark', false);
    }
    const scheme = readStoredColorScheme();
    applyAppearanceTokens(scheme);
    applyApplicationColorMode(scheme, this.context.getApplicationContext());
    this.registerPushReceiveMessage();
    void refreshPushRegistration(this.context);
    AppStorage.setOrCreate(APP_FOREGROUND_KEY, true);
    routePairingWant(want);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    syncSystemDarkFromColorMode(newConfig.colorMode);
    refreshAppearanceAfterSystemChange();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onConfigurationUpdate colorMode');
  }

  /**
   * Foreground Push Kit delivery (DEFAULT). When the server sets foregroundShow=false,
   * the system routes the alert here instead of the shade; we publish a local
   * SERVICE_INFORMATION + PUBLIC notification so lock-screen plaintext and tap-to-open
   * work even without AGC self-classification rights.
   */
  private registerPushReceiveMessage(): void {
    try {
      pushService.receiveMessage('DEFAULT', this, (payload) => {
        try {
          const raw: string = typeof payload?.data === 'string' ? payload.data : '';
          const content = localPushContentFromReceiveData(raw);
          if (content !== null) {
            void publishLocalPushNotification(content);
          } else {
            hilog.info(DOMAIN, 'testTag', '%{public}s', 'Push DEFAULT payload had no title/body');
          }
        } catch (caught) {
          const err: BusinessError = caught as BusinessError;
          hilog.warn(DOMAIN, 'testTag', 'Push DEFAULT handler failed code=%{public}d', err.code ?? 0);
        }
      });
      hilog.info(DOMAIN, 'testTag', '%{public}s', 'Push receiveMessage DEFAULT registered');
    } catch (caught) {
      const err: BusinessError = caught as BusinessError;
      hilog.warn(DOMAIN, 'testTag', 'Push receiveMessage register failed code=%{public}d', err.code ?? 0);
    }
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    routePairingWant(want);
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    const scheme = readStoredColorScheme();
    applyAppearanceTokens(scheme);
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      try {
        const win: window.Window = windowStage.getMainWindowSync();
        const dark: boolean = AppStorage.get<boolean>('t3AppearanceDark') === true;
        win.setWindowBackgroundColor(dark ? '#111111' : '#FFFFFF');
      } catch (_caught) {
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    void refreshPushRegistration(this.context);
    const backgroundedAtMs: number = AppStorage.get<number>(BACKGROUNDED_AT_KEY) ?? 0;
    if (backgroundedAtMs > 0) {
      AppStorage.setOrCreate(LAST_BACKGROUND_MS_KEY, Date.now() - backgroundedAtMs);
      AppStorage.setOrCreate(BACKGROUNDED_AT_KEY, 0);
    }
    AppStorage.setOrCreate(APP_FOREGROUND_KEY, true);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    AppStorage.setOrCreate(BACKGROUNDED_AT_KEY, Date.now());
    AppStorage.setOrCreate(APP_FOREGROUND_KEY, false);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
