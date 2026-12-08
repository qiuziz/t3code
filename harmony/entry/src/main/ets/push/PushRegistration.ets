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

/**
 * Prompts the system notification authorization sheet when the app is not yet
 * allowed to post notifications. Safe to call repeatedly; already-enabled is a
 * no-op. Never throws to callers.
 */
export async function ensureNotificationPermission(context: common.Context): Promise<boolean> {
  try {
    const enabled: boolean = await notificationManager.isNotificationEnabled();
    if (enabled) {
      return true;
    }
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'isNotificationEnabled failed %{public}s', JSON.stringify(caught));
  }
  try {
    const uiContext: common.UIAbilityContext = context as common.UIAbilityContext;
    await notificationManager.requestEnableNotification(uiContext);
    hilog.info(DOMAIN, TAG, 'requestEnableNotification resolved');
    return true;
  } catch (caught) {
    const code: number = (caught as BusinessError).code ?? 0;
    // 1600004 = user refused the prompt; keep going so token registration still runs.
    hilog.warn(DOMAIN, TAG, 'requestEnableNotification failed code=%{public}d', code);
    return false;
  }
}

/**
 * Requests an AGC Push token. Safe to call from Ability onCreate / onForeground.
 * Never logs the raw token.
 */
export async function refreshPushRegistration(context: common.Context): Promise<PushRegistrationSnapshot> {
  await ensureNotificationPermission(context);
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
