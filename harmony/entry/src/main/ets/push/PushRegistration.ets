/**
 * AGC Push (Push Kit) client registration for HarmonyOS.
 *
 * Obtains a device push token and persists it locally. End-to-end delivery still
 * needs infra/relay to accept platform=harmonyos and a Huawei Push sender path;
 * this module does not claim delivery is live.
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { notificationManager } from '@kit.NotificationKit';
import { pushService } from '@kit.PushKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { ensureServiceInformationSlot } from './PushLocalNotifier';

const STORE_NAME: string = 't3.push';
const TOKEN_KEY: string = 'pushToken';
const STATUS_KEY: string = 'pushStatus';
const UPDATED_KEY: string = 'pushUpdatedAtMs';
const DOMAIN: number = 0x3200;
const TAG: string = 'PushRegistration';

export type PushRegistrationStatus =
  | 'idle'
  | 'ready'
  | 'unavailable'
  | 'rights-inactive'
  | 'error';

export interface PushRegistrationSnapshot {
  token: string;
  status: PushRegistrationStatus;
  message: string;
  updatedAtMs: number;
}

let cachedSnapshot: PushRegistrationSnapshot = {
  token: '',
  status: 'idle',
  message: 'Push has not been requested yet.',
  updatedAtMs: 0,
};

function persist(context: common.Context, snapshot: PushRegistrationSnapshot): void {
  try {
    const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE_NAME });
    store.putSync(TOKEN_KEY, snapshot.token);
    store.putSync(STATUS_KEY, snapshot.status);
    store.putSync(UPDATED_KEY, snapshot.updatedAtMs);
    store.flush();
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'persist failed %{public}s', JSON.stringify(caught));
  }
  cachedSnapshot = snapshot;
}

export function readPushRegistrationSnapshot(context: common.Context | null): PushRegistrationSnapshot {
  if (context === null) {
    return cachedSnapshot;
  }
  try {
    const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE_NAME });
    const tokenRaw: preferences.ValueType = store.getSync(TOKEN_KEY, '');
    const statusRaw: preferences.ValueType = store.getSync(STATUS_KEY, 'idle');
    const updatedRaw: preferences.ValueType = store.getSync(UPDATED_KEY, 0);
    const token: string = typeof tokenRaw === 'string' ? tokenRaw : '';
    const status: PushRegistrationStatus =
      statusRaw === 'ready' || statusRaw === 'unavailable' || statusRaw === 'rights-inactive' ||
        statusRaw === 'error' || statusRaw === 'idle'
        ? statusRaw as PushRegistrationStatus
        : 'idle';
    const updatedAtMs: number = typeof updatedRaw === 'number' ? updatedRaw : 0;
    cachedSnapshot = {
      token: token,
      status: status,
      message: status === 'ready'
        ? 'AGC Push token registered on this device.'
        : status === 'rights-inactive'
          ? 'Push rights are not activated for this app in AGC.'
          : status === 'unavailable'
            ? 'This device cannot obtain a Push token.'
            : cachedSnapshot.message,
      updatedAtMs: updatedAtMs,
    };
  } catch (_caught) {
  }
  return cachedSnapshot;
}

export function getCachedPushRegistrationSnapshot(): PushRegistrationSnapshot {
  return cachedSnapshot;
}

export interface NotificationPermissionResult {
  /** True when the app may post notifications after this call. */
  enabled: boolean;
  /** True when a system sheet/dialog was shown (auth dialog or settings half-modal). */
  prompted: boolean;
  /**
   * already-enabled | accepted | denied | settings-opened | failed
   * already-enabled means no system sheet (QA must turn off permission first).
   * settings-opened means first-time auth was already consumed (1600004 / Has popped);
   * openNotificationSettings half-modal was shown instead.
   */
  outcome: string;
  message: string;
}

/**
 * Reads current notification authorization without prompting.
 */
export async function isNotificationPermissionEnabled(): Promise<boolean> {
  try {
    return await notificationManager.isNotificationEnabled();
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'isNotificationEnabled failed %{public}s', JSON.stringify(caught));
    return false;
  }
}

/**
 * Explicit QA / Settings path for notification authorization.
 * - If already enabled: no system sheet; returns outcome=already-enabled with guidance.
 * - If disabled: requestEnableNotification (first-time system auth dialog).
 * - If 1600004 / Has popped (dialog already consumed): openNotificationSettings
 *   half-modal so the user can turn Allow on again. Never throws to callers.
 */
export async function promptEnableNotification(context: common.Context): Promise<NotificationPermissionResult> {
  let enabledBefore: boolean = false;
  try {
    enabledBefore = await notificationManager.isNotificationEnabled();
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'isNotificationEnabled failed %{public}s', JSON.stringify(caught));
  }
  if (enabledBefore) {
    hilog.info(DOMAIN, TAG, 'requestEnableNotification skipped; already enabled');
    return {
      enabled: true,
      prompted: false,
      outcome: 'already-enabled',
      message: 'Notifications already enabled. Turn off in Settings → Notifications → T3 Code Harmony, then tap again to show the system sheet.',
    };
  }
  const uiContext: common.UIAbilityContext = context as common.UIAbilityContext;
  try {
    await notificationManager.requestEnableNotification(uiContext);
    hilog.info(DOMAIN, TAG, 'requestEnableNotification resolved');
    const enabledAfter: boolean = await readNotificationEnabled();
    if (enabledAfter) {
      return {
        enabled: true,
        prompted: true,
        outcome: 'accepted',
        message: 'Notification permission granted.',
      };
    }
    // Resolved without enable — treat as denied and fall through to settings sheet.
    hilog.warn(DOMAIN, TAG, 'requestEnableNotification resolved but still disabled; opening settings');
    return await openNotificationSettingsFallback(uiContext, 0);
  } catch (caught) {
    const code: number = (caught as BusinessError).code ?? 0;
    // 1600004 = notification disabled / first dialog already consumed (Ans Has popped).
    // 1600013 = auth dialog already visible.
    hilog.warn(DOMAIN, TAG, 'requestEnableNotification failed code=%{public}d', code);
    const enabledAfter: boolean = await readNotificationEnabled();
    if (enabledAfter) {
      return {
        enabled: true,
        prompted: true,
        outcome: 'accepted',
        message: 'Notification permission granted.',
      };
    }
    if (code === 1600004 || code === 1600013) {
      return await openNotificationSettingsFallback(uiContext, code);
    }
    return {
      enabled: false,
      prompted: true,
      outcome: 'failed',
      message: `requestEnableNotification failed (code ${code}).`,
    };
  }
}

async function readNotificationEnabled(): Promise<boolean> {
  try {
    return await notificationManager.isNotificationEnabled();
  } catch (_caught) {
    return false;
  }
}

/**
 * Secondary grant path after requestEnableNotification returns 1600004 / Has popped.
 * openNotificationSettings (API 13+) shows the system notification half-modal so the
 * user can turn Allow on again — first-time auth dialog cannot be reshown.
 */
let settingsSheetInFlight: boolean = false;

async function openNotificationSettingsFallback(
  uiContext: common.UIAbilityContext,
  priorCode: number,
): Promise<NotificationPermissionResult> {
  const settingsCap: boolean = canIUse('SystemCapability.Notification.NotificationSettings');
  if (!settingsCap) {
    hilog.warn(DOMAIN, TAG, 'NotificationSettings syscap missing; priorCode=%{public}d', priorCode);
    return {
      enabled: false,
      prompted: false,
      outcome: 'denied',
      message: 'Notification permission denied. Open Settings → Notifications → T3 Code Harmony and turn Allow on.',
    };
  }
  if (settingsSheetInFlight) {
    hilog.info(DOMAIN, TAG, 'openNotificationSettings already in flight; priorCode=%{public}d', priorCode);
    return {
      enabled: false,
      prompted: true,
      outcome: 'settings-opened',
      message: 'Opened system notification settings. Turn Allow on, then return.',
    };
  }
  settingsSheetInFlight = true;
  try {
    await notificationManager.openNotificationSettings(uiContext);
    hilog.info(DOMAIN, TAG, 'openNotificationSettings opened; priorCode=%{public}d', priorCode);
    const enabled: boolean = await readNotificationEnabled();
    if (enabled) {
      return {
        enabled: true,
        prompted: true,
        outcome: 'accepted',
        message: 'Notification permission granted.',
      };
    }
    return {
      enabled: false,
      prompted: true,
      outcome: 'settings-opened',
      message: 'Opened system notification settings. Turn Allow on, then return.',
    };
  } catch (settingsCaught) {
    const settingsCode: number = (settingsCaught as BusinessError).code ?? 0;
    // 1600018 = settings window already displayed — still a successful system sheet for QA.
    hilog.warn(DOMAIN, TAG, 'openNotificationSettings failed code=%{public}d', settingsCode);
    if (settingsCode === 1600018) {
      return {
        enabled: false,
        prompted: true,
        outcome: 'settings-opened',
        message: 'Opened system notification settings. Turn Allow on, then return.',
      };
    }
    return {
      enabled: false,
      prompted: false,
      outcome: 'failed',
      message: `Could not open notification settings (code ${settingsCode}). Open Settings → Notifications → T3 Code Harmony.`,
    };
  } finally {
    settingsSheetInFlight = false;
  }
}

/**
 * Startup-safe check: request the first-time system auth dialog only.
 * Does NOT open the settings half-modal on 1600004 (avoid nagging every launch
 * after a prior deny). Use promptEnableNotification() from About / Settings for
 * the secondary settings sheet.
 */
export async function ensureNotificationPermission(context: common.Context): Promise<boolean> {
  let enabled: boolean = false;
  try {
    enabled = await notificationManager.isNotificationEnabled();
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'isNotificationEnabled failed %{public}s', JSON.stringify(caught));
  }
  if (enabled) {
    await ensureServiceInformationSlot();
    return true;
  }
  try {
    const uiContext: common.UIAbilityContext = context as common.UIAbilityContext;
    await notificationManager.requestEnableNotification(uiContext);
    hilog.info(DOMAIN, TAG, 'startup requestEnableNotification resolved');
  } catch (caught) {
    const code: number = (caught as BusinessError).code ?? 0;
    // 1600004 = already denied / Has popped — leave secondary grant to About.
    hilog.warn(DOMAIN, TAG, 'startup requestEnableNotification failed code=%{public}d', code);
  }
  const granted: boolean = await readNotificationEnabled();
  if (granted) {
    await ensureServiceInformationSlot();
  }
  return granted;
}

/**
 * Requests an AGC Push token. Safe to call from Ability onCreate / onForeground.
 * Never logs the raw token.
 */
export async function refreshPushRegistration(context: common.Context): Promise<PushRegistrationSnapshot> {
  await ensureNotificationPermission(context);
  await ensureServiceInformationSlot();
  try {
    const token: string = await pushService.getToken();
    const snapshot: PushRegistrationSnapshot = {
      token: token,
      status: token.length > 0 ? 'ready' : 'error',
      message: token.length > 0
        ? 'AGC Push token registered on this device.'
        : 'Push service returned an empty token.',
      updatedAtMs: Date.now(),
    };
    persist(context, snapshot);
    hilog.info(DOMAIN, TAG, 'push token ready length=%{public}d', token.length);
    return snapshot;
  } catch (caught) {
    const code: number = (caught as BusinessErrorLike).code ?? 0;
    let status: PushRegistrationStatus = 'error';
    let message: string = 'Failed to obtain an AGC Push token.';
    if (code === 1000900012) {
      status = 'rights-inactive';
      message = 'Push rights are not activated for this app in AGC.';
    } else if (code === 1000900014) {
      status = 'unavailable';
      message = 'This device does not support getting a Push token.';
    } else if (code === 1000900008 || code === 1000900009) {
      message = 'Push service is unavailable right now.';
    }
    const snapshot: PushRegistrationSnapshot = {
      token: '',
      status: status,
      message: message,
      updatedAtMs: Date.now(),
    };
    persist(context, snapshot);
    hilog.warn(DOMAIN, TAG, 'push getToken failed code=%{public}d', code);
    return snapshot;
  }
}

interface BusinessErrorLike {
  code?: number;
  message?: string;
}
