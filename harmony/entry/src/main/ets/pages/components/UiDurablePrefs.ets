/**
 * Durable on-device UI prefs with explicit flushSync.
 * PersistentStorage alone can lose writes across force-stop; preferences.flush()
 * is async and races kill — always use flushSync after putSync (API 14+).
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

function flushStoreSync(store: preferences.Preferences): void {
  try {
    store.flushSync();
  } catch (caught) {
    // Fallback for older toolchains: best-effort async flush (still races force-stop).
    try {
      store.flush();
    } catch (_caught2) {
    }
    hilog.warn(DOMAIN, TAG, 'flushSync failed %{public}s', JSON.stringify(caught));
  }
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

// The restart root must not mistake a prefs read error for an enabled environment.
export function checkedDurableReadString(key: string): string | null {
  const store = resolveStore();
  if (store === null) { return null; }
  try {
    const raw = store.getSync(key, '');
    return typeof raw === 'string' ? raw : null;
  } catch (_caught) { return null; }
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
  AppStorage.setOrCreate<string>(key, value);
  const store: preferences.Preferences | null = resolveStore();
  if (store === null) {
    hilog.warn(DOMAIN, TAG, 'writeString %{public}s skipped: no context', key);
    return;
  }
  try {
    store.putSync(key, value);
    flushStoreSync(store);
    hilog.info(DOMAIN, TAG, 'writeString %{public}s=%{public}s flushed', key, value);
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'writeString %{public}s failed %{public}s', key, JSON.stringify(caught));
  }
}

export function durableWriteBool(key: string, value: boolean): void {
  AppStorage.setOrCreate<boolean>(key, value);
  const store: preferences.Preferences | null = resolveStore();
  if (store === null) {
    hilog.warn(DOMAIN, TAG, 'writeBool %{public}s skipped: no context', key);
    return;
  }
  try {
    store.putSync(key, value ? 1 : 0);
    flushStoreSync(store);
    hilog.info(DOMAIN, TAG, 'writeBool %{public}s=%{public}d flushed', key, value ? 1 : 0);
  } catch (caught) {
    hilog.warn(DOMAIN, TAG, 'writeBool %{public}s failed %{public}s', key, JSON.stringify(caught));
  }
}

/**
 * Cold-start: seed AppStorage from durable prefs FIRST, then caller runs persistProp.
 * If durable empty, hydrate legacy PersistentStorage into AppStorage and migrate.
 */
export function durableSeedStringBeforePersistProp(key: string, fallback: string): string {
  if (durableHasKey(key)) {
    const fromDisk: string = durableReadString(key, fallback);
    AppStorage.setOrCreate<string>(key, fromDisk);
    hilog.info(DOMAIN, TAG, 'seedString %{public}s from durable=%{public}s', key, fromDisk);
    return fromDisk;
  }
  // Legacy hydrate: persistProp loads old PS file into AppStorage when present.
  PersistentStorage.persistProp(key, fallback);
  const legacy: string | undefined = AppStorage.get<string>(key);
  const value: string = legacy !== undefined && legacy.length > 0 ? legacy : fallback;
  AppStorage.setOrCreate<string>(key, value);
  durableWriteString(key, value);
  hilog.info(DOMAIN, TAG, 'seedString %{public}s migrated legacy=%{public}s', key, value);
  return value;
}

export function durableSeedBoolBeforePersistProp(key: string, fallback: boolean): boolean {
  if (durableHasKey(key)) {
    const fromDisk: boolean = durableReadBool(key, fallback);
    AppStorage.setOrCreate<boolean>(key, fromDisk);
    hilog.info(DOMAIN, TAG, 'seedBool %{public}s from durable=%{public}d', key, fromDisk ? 1 : 0);
    return fromDisk;
  }
  PersistentStorage.persistProp(key, fallback);
  const legacy: boolean | undefined = AppStorage.get<boolean>(key);
  const value: boolean = legacy !== undefined ? legacy : fallback;
  AppStorage.setOrCreate<boolean>(key, value);
  durableWriteBool(key, value);
  hilog.info(DOMAIN, TAG, 'seedBool %{public}s migrated legacy=%{public}d', key, value ? 1 : 0);
  return value;
}
