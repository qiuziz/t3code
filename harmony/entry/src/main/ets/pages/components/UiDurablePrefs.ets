/**
 * Durable on-device UI prefs with explicit flush.
 * PersistentStorage alone can lose writes across force-stop; preferences.flush()
 * matches CredentialStore / PushRegistration and survives cold start.
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const STORE_NAME: string = 't3.ui.prefs';
const DOMAIN: number = 0x3301;
const TAG: string = 'UiDurablePrefs';

let boundContext: common.Context | null = null;
let storeCache: preferences.Preferences | null = null;

export function bindUiPrefsContext(context: common.Context): void {
  boundContext = context;
  storeCache = null;
}

function resolveStore(): preferences.Preferences | null {
  if (boundContext === null) {
    return null;
  }
  if (storeCache !== null) {
    return storeCache;
  }
  try {
    storeCache = preferences.getPreferencesSync(boundContext, { name: STORE_NAME });
    return storeCache;
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'getPreferences failed %{public}s', JSON.stringify(caught));
    return null;
  }
}

function flushStore(store: preferences.Preferences): void {
  try {
    store.flush();
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'flush failed %{public}s', JSON.stringify(caught));
  }
}

export function durableReadString(key: string, fallback: string): string {
  const store: preferences.Preferences | null = resolveStore();
  if (store === null) {
    return fallback;
  }
  try {
    const raw: preferences.ValueType = store.getSync(key, fallback);
    return typeof raw === 'string' ? raw : fallback;
  } catch (_caught) {
    return fallback;
  }
}

export function durableReadBool(key: string, fallback: boolean): boolean {
  const store: preferences.Preferences | null = resolveStore();
  if (store === null) {
    return fallback;
  }
  try {
    const raw: preferences.ValueType = store.getSync(key, fallback ? 1 : 0);
    if (typeof raw === 'boolean') {
      return raw;
    }
    if (typeof raw === 'number') {
      return raw !== 0;
    }
    if (typeof raw === 'string') {
      return raw === '1' || raw === 'true';
    }
    return fallback;
  } catch (_caught) {
    return fallback;
  }
}

export function durableWriteString(key: string, value: string): void {
  const store: preferences.Preferences | null = resolveStore();
  AppStorage.setOrCreate<string>(key, value);
  if (store === null) {
    return;
  }
  try {
    store.putSync(key, value);
    flushStore(store);
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'writeString %{public}s failed %{public}s', key, JSON.stringify(caught));
  }
}

export function durableWriteBool(key: string, value: boolean): void {
  const store: preferences.Preferences | null = resolveStore();
  AppStorage.setOrCreate<boolean>(key, value);
  if (store === null) {
    return;
  }
  try {
    // Store as 0/1 for stable cross-version reads.
    store.putSync(key, value ? 1 : 0);
    flushStore(store);
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'writeBool %{public}s failed %{public}s', key, JSON.stringify(caught));
  }
}

/** Seed AppStorage from durable store before PersistentStorage.persistProp. */
export function durableSeedStringIntoAppStorage(key: string, fallback: string): string {
  const fromDisk: string = durableReadString(key, fallback);
  const existing: string | undefined = AppStorage.get<string>(key);
  // Prefer already-present AppStorage (same process), else disk, else fallback.
  const value: string = existing !== undefined && existing.length > 0 ? existing : fromDisk;
  AppStorage.setOrCreate<string>(key, value);
  return value;
}

export function durableSeedBoolIntoAppStorage(key: string, fallback: boolean): boolean {
  const fromDisk: boolean = durableReadBool(key, fallback);
  const existing: boolean | undefined = AppStorage.get<boolean>(key);
  const value: boolean = existing !== undefined ? existing : fromDisk;
  AppStorage.setOrCreate<boolean>(key, value);
  return value;
}

export function durableHasKey(key: string): boolean {
  const store: preferences.Preferences | null = resolveStore();
  if (store === null) {
    return false;
  }
  try {
    return store.hasSync(key);
  } catch (_caught) {
    return false;
  }
}

/**
 * Cold-start seed:
 * 1) PersistentStorage.persistProp already loaded legacy values into AppStorage
 * 2) If durable prefs has the key, it wins (explicit flush source of truth)
 * 3) Else migrate AppStorage → durable so the next force-stop keeps it
 */
export function durableReconcileString(key: string, fallback: string): string {
  const legacy: string | undefined = AppStorage.get<string>(key);
  const baseline: string = legacy !== undefined && legacy.length > 0 ? legacy : fallback;
  if (durableHasKey(key)) {
    const fromDisk: string = durableReadString(key, baseline);
    AppStorage.setOrCreate<string>(key, fromDisk);
    return fromDisk;
  }
  AppStorage.setOrCreate<string>(key, baseline);
  durableWriteString(key, baseline);
  return baseline;
}

export function durableReconcileBool(key: string, fallback: boolean): boolean {
  const legacy: boolean | undefined = AppStorage.get<boolean>(key);
  const baseline: boolean = legacy !== undefined ? legacy : fallback;
  if (durableHasKey(key)) {
    const fromDisk: boolean = durableReadBool(key, baseline);
    AppStorage.setOrCreate<boolean>(key, fromDisk);
    return fromDisk;
  }
  AppStorage.setOrCreate<boolean>(key, baseline);
  durableWriteBool(key, baseline);
  return baseline;
}
