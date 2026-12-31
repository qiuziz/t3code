import { systemShare } from '@kit.ShareKit';
import { prewarmOriginalSecureStore } from '../originalRuntime/OriginalExpoSecureStoreModule';
import { RendererBootPreference } from '../renderer/RendererBootPreference';
import { RendererWindowScope, setRendererWindowScope } from '../renderer/RendererWindowScope';
import { deliverOriginalDeepLink } from '../originalRuntime/OriginalExpoLinkingPackage';
import {
  notifyPreviewHostBackground,
  notifyPreviewHostForeground,
} from '../originalRuntime/OriginalT3NativeControlsModule';
import { RendererRootRequest, reserveRendererRoot } from '../renderer/RendererRootRequest';
import { originalRendererLaunchQualified } from '../OriginalRendererLaunchGate';
import { IncomingShareRecord, receiveIncomingShare, SHARE_SEND_DATA } from '../model/IncomingShare';
import { installNotificationPreferences } from '../push/NotificationPreferences';
import { HarmonyPilotEnrollmentCoordinator } from '../auth/HarmonyPilotEnrollmentCoordinator';
import { HarmonyPilotAssetStore } from '../auth/HarmonyPilotAssetStore';
import { HarmonyPilotEnrollmentWire } from '../auth/HarmonyPilotEnrollmentWire';
import { HarmonyRelayPinnedTransport } from '../auth/HarmonyRelayPinnedTransport';
import { AbilityConstant, Configuration, ConfigurationConstant, EnvironmentCallback, UIAbility, Want } from '@kit.AbilityKit';
import { normalizeThreadSystemFontScale, THREAD_SYSTEM_FONT_SCALE_KEY } from '../pages/components/ThreadChromePresentation';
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
import { announceDefaultPushRegistration } from '../push/DefaultPushRegistration';
import { NotificationRoute, notificationRouteFromFields } from '../push/NotificationRoute';
import { shouldPresentNotificationForThread } from '../push/NotificationPresentation';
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
const STARTUP_WANT_TTL_MS: number = 30_000;
const PLAIN_THREAD_KEY: RegExp = /^[A-Za-z0-9._:-]{1,180}$/;
const PLAIN_THREAD_CONTROL: RegExp = /[\u0000-\u001F\u007F]/;
interface HeldRendererWant { want: Want; offeredAtMs: number; }

/**
 * Plain thread/file app links: `t3code://threads/<environmentId>/<threadId>[/...]` with no `prompt`
 * parameter. Prompt links stay gated by `allowsThreadPromptWantFields` + `decodeThreadPromptLink`.
 */
export function isPlainThreadDeepLink(uri: string): boolean {
  if (typeof uri !== 'string' || uri.length === 0 || uri.length > 4096) { return false; }
  if (uri.indexOf('#') >= 0 || PLAIN_THREAD_CONTROL.test(uri)) { return false; }
  if (uri.toLowerCase().indexOf('t3code://threads/') !== 0) { return false; }
  const queryAt: number = uri.indexOf('?');
  const pathPart: string = queryAt >= 0 ? uri.substring(0, queryAt) : uri;
  const queryPart: string = queryAt >= 0 ? uri.substring(queryAt + 1) : '';
  if (queryPart.length > 0) {
    // Match RN appLinks URLSearchParams normalization (trim + strip one leading ?/#/&) fail-closed
    // so forms like `??prompt=`, `? prompt=` or `?&prompt=` cannot slip past the native prompt gate.
    const canonical: string = queryPart.trim().replace(/^[?#&]/, '');
    if (canonical !== queryPart) { return false; }
    const pairs: string[] = canonical.split('&');
    for (let i: number = 0; i < pairs.length; i++) {
      const equalsAt: number = pairs[i].indexOf('=');
      const rawKey: string = equalsAt >= 0 ? pairs[i].substring(0, equalsAt) : pairs[i];
      let key: string;
      try {
        key = decodeURIComponent(rawKey.split('+').join(' '));
      } catch (_caught) {
        return false;
      }
      if (key === 'prompt') { return false; }
    }
  }
  const rest: string = pathPart.substring('t3code://threads/'.length);
  if (rest.length === 0) { return false; }
  const segments: string[] = rest.split('/');
  if (segments.length < 2) { return false; }
  for (let i: number = 0; i < segments.length; i++) {
    const segment: string = segments[i];
    if (segment.length === 0) { return false; }
    let decoded: string;
    try {
      decoded = decodeURIComponent(segment);
    } catch (_caught) {
      return false;
    }
    if (i < 2) {
      if (decoded.length === 0 || decoded.length > 180 || !PLAIN_THREAD_KEY.test(decoded) ||
        decoded === '.' || decoded === '..') {
        return false;
      }
    } else if (decoded.length > 1024) {
      return false;
    }
  }
  return true;
}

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

/** RN sees only a short-lived action descriptor; the raw Want never crosses into RN. */
function routeRendererWant(scope: RendererWindowScope, want: Want): void {
  if (scope.choice.mode === 'arkts') {
    routePairingWant(want);
    return;
  }
  if (want.action === SHARE_SEND_DATA) { scope.offerRoute('share'); return; }
  const uri: string = typeof want.uri === 'string' ? want.uri : '';
  const fields: Record<string, Object> | null | undefined =
    want.parameters as Record<string, Object> | null | undefined;
  if (isNewTaskShortcut(uri, fields)) { scope.offerRoute('shortcut'); return; }
  if (allowsThreadPromptWantFields(fields) && decodeThreadPromptLink(uri) !== null) {
    deliverOriginalDeepLink(uri);
    scope.offerRoute('thread-link');
    return;
  }
  if (isPlainThreadDeepLink(uri)) {
    deliverOriginalDeepLink(uri);
    scope.offerRoute('thread-link');
    return;
  }
  if (pairingUrlFromWant(want).length > 0) {
    deliverOriginalDeepLink(uri);
    scope.offerRoute('pairing');
    return;
  }
  if (fields !== undefined && fields !== null) {
    const route = notificationRouteFromFields(fields);
    if (route !== null) { scope.offerRoute('notification', route.environmentId, route.threadId); }
  }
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
  private boot: RendererBootPreference | null = null;
  private root: RendererWindowScope | null = null;
  private fullRendererWindow: RendererRootRequest | null = null;
  private rnIssuedInThisProcess: boolean = false;
  private windowGeneration: number = 0;
  private heldWants: HeldRendererWant[] = [];
  private heldWantTimer: number = -1;
  private readonly rendererResized = (size: window.Size): void => { this.fullRendererWindow?.resize(size); };

  private maybeAnnounceDefaultPush(): void {
    const boot = this.boot;
    if (boot === null) { return; }
    void boot.beginBoot().then((choice): void => {
      if (this.boot === boot && (choice.mode === 'arkts' || choice.mode === 'rn') &&
        !choice.rendererSwitchRestart && !choice.recoveredFromRn) {
        void announceDefaultPushRegistration(this.context);
      }
    });
  }

  private takeHeldWants(): HeldRendererWant[] {
    if (this.heldWantTimer >= 0) {
      clearTimeout(this.heldWantTimer);
      this.heldWantTimer = -1;
    }
    const queue = this.heldWants;
    this.heldWants = [];
    return queue;
  }

  private acceptOuterWant(want: Want): void {
    const scope = this.root;
    if (scope !== null && scope.isCurrent()) {
      scope.noteExternalWant();
      routeRendererWant(scope, want);
      return;
    }
    const seen: HeldRendererWant = { want: want, offeredAtMs: Date.now() };
    this.heldWants.push(seen);
    if (this.heldWants.length > 4) { this.heldWants.shift(); }
    if (this.heldWantTimer < 0) {
      this.heldWantTimer = setTimeout((): void => { this.takeHeldWants(); }, STARTUP_WANT_TTL_MS);
    }
  }

  private closeSelectedRoot(): void {
    this.windowGeneration += 1;
    this.root?.revoke();
    this.root = null;
    this.fullRendererWindow?.close();
    this.fullRendererWindow = null;
    try { this.appearanceWindow?.off('windowSizeChange', this.rendererResized); } catch (_caught) {}
  }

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

  private threadFontEnvironmentId: number = -1;
  private threadFontGeneration: number = 0;

  private updateThreadFontScale(reported?: number): void {
    // Non-font environment updates must not overwrite the last observed value.
    if (reported === undefined || !Number.isFinite(reported) || reported <= 0) {
      return;
    }
    const scale: number = normalizeThreadSystemFontScale(reported);
    if (AppStorage.get<number>(THREAD_SYSTEM_FONT_SCALE_KEY) !== scale) {
      AppStorage.setOrCreate<number>(THREAD_SYSTEM_FONT_SCALE_KEY, scale);
    }
  }

  private watchThreadFontScale(): void {
    const generation: number = ++this.threadFontGeneration;
    AppStorage.setOrCreate<number>(THREAD_SYSTEM_FONT_SCALE_KEY, 1);
    try {
      this.updateThreadFontScale(this.context.config.fontSizeScale);
      // Observe the real system setting without setting the app's global font scale.
      const listener: EnvironmentCallback = {
        onConfigurationUpdated: (config: Configuration): void => {
          if (this.threadFontGeneration === generation) {
            this.updateThreadFontScale(config.fontSizeScale);
          }
        },
        onMemoryLevel: (_level: number): void => {},
      };
      this.threadFontEnvironmentId = this.context.getApplicationContext().on('environment', listener);
    } catch (_caught) {
      // System text sizing is optional on this SDK/device; retain the default body role.
    }
  }

  private stopWatchingThreadFontScale(): void {
    this.threadFontGeneration += 1;
    if (this.threadFontEnvironmentId >= 0) {
      const callbackId: number = this.threadFontEnvironmentId;
      this.threadFontEnvironmentId = -1;
      try {
        this.context.getApplicationContext().off('environment', callbackId).catch((_error: BusinessError): void => {});
      } catch (_caught) {
      }
    }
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
    this.watchThreadFontScale();
    try {
      syncSystemDarkFromColorMode(this.context.config.colorMode);
    } catch (_caught) {
      AppStorage.setOrCreate<boolean>('t3SystemDark', false);
    }
    const scheme = readStoredColorScheme();
    applyAppearanceTokens(scheme);
    applyApplicationColorMode(scheme, this.context.getApplicationContext());
    this.registerPushReceiveMessage();
    this.boot = new RendererBootPreference(this.context);
    this.maybeAnnounceDefaultPush();
    AppStorage.setOrCreate(APP_FOREGROUND_KEY, true);
    this.acceptOuterWant(want);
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
          if (content === null) {
            return; // Data-only activity update, not an alert.
          }
          if (content.preferenceKey !== undefined && AppStorage.get<boolean>(content.preferenceKey) === false) {
            return;
          }
          if (shouldPresentNotificationForThread(
            AppStorage.get<boolean>(APP_FOREGROUND_KEY) === true, content.environmentId, content.threadId,
          )) {
            void publishLocalPushNotification(content);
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
    this.acceptOuterWant(want);
  }

  onDestroy(): void {
    this.takeHeldWants();
    this.closeSelectedRoot();
    this.boot = null;
    this.stopWatchingThreadFontScale();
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
    const generation: number = ++this.windowGeneration;
    void this.loadSelectedRoot(windowStage, generation);
  }

  private async loadSelectedRoot(stage: window.WindowStage, generation: number): Promise<void> {
    const boot = this.boot;
    if (boot === null) { return; }
    const choice = await boot.beginBoot();
    if (this.boot !== boot || this.windowGeneration !== generation) { return; }
    const scope = new RendererWindowScope(boot, choice, generation);
    setRendererWindowScope(scope);
    this.root = scope;
    const now: number = Date.now();
    this.takeHeldWants().forEach((entry: HeldRendererWant): void => {
      if (entry.offeredAtMs <= now && now - entry.offeredAtMs < STARTUP_WANT_TTL_MS) {
        routeRendererWant(scope, entry.want);
      }
    });
    const win = this.appearanceWindow;
    if (!originalRendererLaunchQualified() || win === undefined || this.rnIssuedInThisProcess) {
      await this.loadNativeRecovery(stage, scope, generation);
      return;
    }
    this.rnIssuedInThisProcess = true;
    // NATIVE-70: decrypt SecureStore records before JS can call getValueWithKeySync.
    // Bounded so a stuck HUKS service cannot block launch; a synchronous read that misses the
    // cache then decrypts through the synchronous HUKS NDK bridge.
    let prewarmTimer: number = -1;
    try {
      await Promise.race([
        prewarmOriginalSecureStore(this.context),
        new Promise<void>((resolve: () => void): void => {
          prewarmTimer = setTimeout((): void => {
            hilog.warn(DOMAIN, 'testTag', 'SecureStore prewarm timed out; continuing with on-demand decryption');
            resolve();
          }, 3000);
        }),
      ]);
    } catch (_caught) {
      hilog.warn(DOMAIN, 'testTag', 'SecureStore prewarm failed');
    } finally {
      if (prewarmTimer !== -1) {
        clearTimeout(prewarmTimer);
      }
    }
    const request = new RendererRootRequest(scope, this.context, win, stage);
    this.fullRendererWindow = request;
    try { win.on('windowSizeChange', this.rendererResized); } catch (_caught) {}
    if (!reserveRendererRoot(request)) {
      await this.loadNativeRecovery(stage, scope, generation);
      return;
    }
    try {
      stage.loadContent('pages/OriginalWorkspaceRoot', (error) => {
        if (!scope.isCurrent() || this.windowGeneration !== generation) { return; }
        if (error.code) {
          hilog.error(DOMAIN, 'testTag', 'RN root load failed code=%{public}d', error.code);
          void this.loadNativeRecovery(stage, scope, generation);
          return;
        }
        this.refreshMainWindowAppearance();
      });
    } catch (_caught) {
      await this.loadNativeRecovery(stage, scope, generation);
    }
  }

  private async loadNativeRecovery(stage: window.WindowStage, scope: RendererWindowScope,
    generation: number): Promise<void> {
    if (!scope.isCurrent() || this.windowGeneration !== generation) { return; }
    this.fullRendererWindow?.close();
    this.fullRendererWindow = null;
    await scope.sealRnFailure();
    if (!scope.isCurrent() || this.windowGeneration !== generation) { return; }
    try {
      stage.loadContent('pages/RendererRecovery', (error) => {
        if (error.code) {
          hilog.error(DOMAIN, 'testTag', 'Native recovery load failed code=%{public}d', error.code);
        }
      });
    } catch (_caught) {
      // The durable guard remains fail-closed for the next normal launch.
    }
  }

  onWindowStageDestroy(): void {
    this.closeSelectedRoot();
    this.appearanceWindow = undefined;
    setWindowAppearanceRefresh();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    this.refreshMainWindowAppearance();
    this.maybeAnnounceDefaultPush();
    const backgroundedAtMs: number = AppStorage.get<number>(BACKGROUNDED_AT_KEY) ?? 0;
    if (backgroundedAtMs > 0) {
      AppStorage.setOrCreate(LAST_BACKGROUND_MS_KEY, Date.now() - backgroundedAtMs);
      AppStorage.setOrCreate(BACKGROUNDED_AT_KEY, 0);
    }
    AppStorage.setOrCreate(APP_FOREGROUND_KEY, true);
    this.fullRendererWindow?.onForeground(backgroundedAtMs > 0 ? Date.now() - backgroundedAtMs : 0);
    notifyPreviewHostForeground();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    AppStorage.setOrCreate(BACKGROUNDED_AT_KEY, Date.now());
    AppStorage.setOrCreate(APP_FOREGROUND_KEY, false);
    this.fullRendererWindow?.onBackground();
    notifyPreviewHostBackground();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
