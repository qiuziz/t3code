import { systemShare } from '@kit.ShareKit';
import { IncomingShareRecord, receiveIncomingShare, SHARE_SEND_DATA } from '../model/IncomingShare';
import { installNotificationPreferences } from '../push/NotificationPreferences';
import { HarmonyPilotEnrollmentCoordinator } from '../auth/HarmonyPilotEnrollmentCoordinator';
import { HarmonyPilotAssetStore } from '../auth/HarmonyPilotAssetStore';
import { HarmonyPilotEnrollmentWire } from '../auth/HarmonyPilotEnrollmentWire';
import { HarmonyRelayPinnedTransport } from '../auth/HarmonyRelayPinnedTransport';
import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { isNewTaskShortcut, PENDING_NEW_TASK_SHORTCUT_KEY, NEW_TASK_SHORTCUT_TIMEOUT_MS } from '../model/LauncherShortcut';
import { allowsThreadPromptWantFields, decodeThreadPromptLink, PENDING_THREAD_PROMPT_LINK_KEY,
  PendingThreadPromptLink, THREAD_PROMPT_LINK_TIMEOUT_MS, ThreadPromptLink } from '../model/ThreadPromptLink';
import {
  applyAppearanceTokens,
  applyApplicationColorMode,
  installAppearancePreferencePersistence,
  readStoredColorScheme,
  refreshAppearanceAfterSystemChange,
  setWindowAppearanceRefresh,
  syncSystemDarkFromColorMode,
} from '../pages/components/AppearancePrefs';
import { IosTheme } from '../pages/components/IosTheme';
import { installShelfPreferencePersistence } from '../pages/components/ShelfPrefs';
import { ensureNotificationPermission, refreshPushRegistration } from '../push/PushRegistration';
import { announceDefaultPushRegistration } from '../push/DefaultPushRegistration';
import { NotificationRoute, notificationRouteFromFields } from '../push/NotificationRoute';
import {
  localPushContentFromReceiveData,
  publishLocalPushNotification,
} from '../push/PushLocalNotifier';
import { pushService } from '@kit.PushKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';

const DOMAIN = 0x0000;
const PENDING_PAIRING_KEY = 't3PendingPairingUrl';
const PENDING_NOTIFICATION_ROUTE_KEY = 't3PendingNotificationRoute';
let notificationTapSequence: number = 0;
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
  if (want.action === SHARE_SEND_DATA) {
    // Never pass share Want fields to any pairing/notification/shortcut parser.
    void receiveIncomingShare(async (): Promise<IncomingShareRecord[]> => {
      const data: systemShare.SharedData = await systemShare.getSharedData(want);
      const records: systemShare.SharedRecord[] = data.getRecords();
      if (records.length !== 1) {
        return [];
      }
      const record: systemShare.SharedRecord = records[0];
      return [{ utd: record.utd, content: record.content, uri: record.uri }];
    });
    return;
  }
  const uri: string = typeof want.uri === 'string' ? want.uri : '';
  const fields: Record<string, Object> | null | undefined =
    want.parameters as Record<string, Object> | null | undefined;
  if (isNewTaskShortcut(uri, fields)) {
    AppStorage.setOrCreate<number>(PENDING_NEW_TASK_SHORTCUT_KEY, Date.now() + NEW_TASK_SHORTCUT_TIMEOUT_MS);
    return;
  }
  if (allowsThreadPromptWantFields(fields)) {
    const link: ThreadPromptLink | null = decodeThreadPromptLink(uri);
    if (link !== null) {
      const pending: PendingThreadPromptLink = { link: link, deadline: Date.now() + THREAD_PROMPT_LINK_TIMEOUT_MS };
      AppStorage.setOrCreate<string>(PENDING_THREAD_PROMPT_LINK_KEY, JSON.stringify(pending));
      return;
    }
  }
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
    const fields: Record<string, Object> = want.parameters as Record<string, Object>;
    const route: NotificationRoute | null = notificationRouteFromFields(fields);
    if (route !== null) {
      notificationTapSequence += 1;
      AppStorage.setOrCreate(PENDING_NOTIFICATION_ROUTE_KEY, JSON.stringify({
        environmentId: route.environmentId, threadId: route.threadId, eventId: route.eventId,
        tapSequence: notificationTapSequence,
      }));
    }
  } catch (_caught) {
  }
}


export default class EntryAbility extends UIAbility {
  private appearanceWindow: window.Window | undefined = undefined;
  private chromeUpdate: Promise<void> = Promise.resolve();

  private syncSafeAreaInsets(win: window.Window): void {
    try {
      const density: number = Math.max(1, display.getDefaultDisplaySync().densityPixels || 3);
      const sysArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const navArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const topVp: number = Math.max(0, Math.round((sysArea?.topRect?.height ?? 0) / density));
      const bottomVp: number = Math.max(0, Math.round((navArea?.bottomRect?.height ?? 0) / density));
      AppStorage.setOrCreate<number>('t3SafeAreaTopVp', topVp > 0 ? topVp : 38);
      AppStorage.setOrCreate<number>('t3SafeAreaBottomVp', bottomVp);
    } catch (_caught) {
      AppStorage.setOrCreate<number>('t3SafeAreaTopVp', 38);
      AppStorage.setOrCreate<number>('t3SafeAreaBottomVp', 28);
    }
  }

  private refreshMainWindowAppearance(): void {
    const target: window.Window | undefined = this.appearanceWindow;
    if (target === undefined) {
      return;
    }
    // Serialize native writes; a rapid System/Dark/Light change must not leave
    // an older color request in flight after the final appearance is selected.
    this.chromeUpdate = this.chromeUpdate.then(async (): Promise<void> => {
      if (target !== this.appearanceWindow) {
        return;
      }
      const background: string = IosTheme.SCREEN_BG;
      const foreground: string = IosTheme.FOREGROUND;
      try {
        await target.setWindowLayoutFullScreen(true);
        this.syncSafeAreaInsets(target);
        target.setWindowBackgroundColor(background);
        await target.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          statusBarContentColor: foreground,
          navigationBarColor: '#00000000',
          navigationBarContentColor: foreground,
        });
      } catch (caught) {
        const err: BusinessError = caught as BusinessError;
        hilog.warn(DOMAIN, 'testTag', 'System bar appearance update failed code=%{public}d', err.code ?? 0);
      }
    });
  }

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    const compileProbe: HarmonyRelayPinnedTransport = new HarmonyRelayPinnedTransport('');
    void compileProbe;
    void HarmonyPilotEnrollmentWire;
    void HarmonyPilotAssetStore;
    void HarmonyPilotEnrollmentCoordinator;
    // Durable prefs + PersistentStorage before any AppStorage read (cold-start safe).
    installAppearancePreferencePersistence(this.context);
    installShelfPreferencePersistence(this.context);
    installNotificationPreferences();
    try {
      syncSystemDarkFromColorMode(this.context.config.colorMode);
    } catch (_caught) {
      AppStorage.setOrCreate<boolean>('t3SystemDark', false);
    }
    const scheme = readStoredColorScheme();
    applyAppearanceTokens(scheme);
    applyApplicationColorMode(scheme, this.context.getApplicationContext());
    this.registerPushReceiveMessage();
    void ensureNotificationPermission(this.context).then(() => {
      void refreshPushRegistration(this.context).then(() => {
        void announceDefaultPushRegistration(this.context);
      });
    });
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
    try {
      this.appearanceWindow = windowStage.getMainWindowSync();
      this.appearanceWindow.setWindowLayoutFullScreen(true).catch((_e: BusinessError) => {});
      this.syncSafeAreaInsets(this.appearanceWindow);
      this.appearanceWindow.on('avoidAreaChange', () => {
        if (this.appearanceWindow !== undefined) {
          this.syncSafeAreaInsets(this.appearanceWindow);
        }
      });
      setWindowAppearanceRefresh((): void => { this.refreshMainWindowAppearance(); });
      this.refreshMainWindowAppearance();
    } catch (_caught) {
      // Window chrome is optional; it must never block loading the page.
    }
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      this.refreshMainWindowAppearance();
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    this.appearanceWindow = undefined;
    setWindowAppearanceRefresh();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    this.refreshMainWindowAppearance();
    void refreshPushRegistration(this.context).then(() => {
      void announceDefaultPushRegistration(this.context);
    });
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
