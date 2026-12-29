import { BusinessError } from '@kit.BasicServicesKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { huks } from '@kit.UniversalKeystoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface SecureStoreConstants {
  AFTER_FIRST_UNLOCK: number;
  AFTER_FIRST_UNLOCK_THIS_DEVICE_ONLY: number;
  ALWAYS: number;
  WHEN_PASSCODE_SET_THIS_DEVICE_ONLY: number;
  ALWAYS_THIS_DEVICE_ONLY: number;
  WHEN_UNLOCKED: number;
  WHEN_UNLOCKED_THIS_DEVICE_ONLY: number;
}

interface SecureStoreOptions {
  keychainService?: string;
}

const DEFAULT_STORE_NAME: string = 't3_original_secure_store';
const HUKS_KEY_ALIAS: string = 'com.qiuz.t3code.securestore.aes256';
const HUKS_PREFIX: string = '__t3_huks_v1__:';
// HUKS rejects an empty finishSession input, so empty strings are stored as an encrypted marker.
const HUKS_EMPTY_PREFIX: string = '__t3_huks_empty_v1__:';
const HUKS_EMPTY_MARKER: string = 't3-empty-value';
const HUKS_AAD_BYTES: Uint8Array = new Uint8Array([0x74, 0x33, 0x73, 0x73, 0x76, 0x31]); // "t3ssv1"
const LOG_DOMAIN: number = 0x0000;

// Process-wide plaintext cache shared by the startup prewarm and every ExpoSecureStore instance.
// On a cache miss, OriginalExpoSecureStore088.cpp decrypts synchronously with the HUKS NDK API,
// matching iOS expo-secure-store SecureStoreModule.swift:23-25.
const sharedDecryptedCache: Map<string, string> = new Map();
// Incremented by every write and delete. Async reads and prewarm only publish if unchanged.
const sharedVersions: Map<string, number> = new Map();

function isEncrypted(value: string): boolean {
  return value.startsWith(HUKS_PREFIX) || value.startsWith(HUKS_EMPTY_PREFIX);
}

function versionOf(ck: string): number {
  return sharedVersions.get(ck) ?? 0;
}

function bumpVersion(ck: string): number {
  const next: number = versionOf(ck) + 1;
  sharedVersions.set(ck, next);
  return next;
}

function storedString(store: preferences.Preferences, key: string): string | null {
  if (!store.hasSync(key)) {
    return null;
  }
  const value: preferences.ValueType = store.getSync(key, '');
  return typeof value === 'string' ? value : String(value);
}

function sharedCacheKey(serviceName: string, key: string): string {
  return serviceName + '::' + key;
}

function serviceNameForOptions(options?: SecureStoreOptions): string {
  const raw: string = options?.keychainService?.trim() ?? '';
  if (raw.length === 0) {
    return DEFAULT_STORE_NAME;
  }
  const safe: string = raw.replace(/[^a-zA-Z0-9._-]/g, '_');
  return 't3_ss_' + safe.slice(0, 64);
}

class OriginalExpoSecureStoreModule extends UITurboModule {
  private prefsByService: Map<string, preferences.Preferences> = new Map();
  private huksKeyReady: boolean = false;
  private huksUnavailable: boolean = false;
  private base64: util.Base64Helper = new util.Base64Helper();
  private textEncoder: util.TextEncoder = new util.TextEncoder();
  private textDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  private resolveServiceName(options?: SecureStoreOptions): string {
    return serviceNameForOptions(options);
  }

  private getStore(options?: SecureStoreOptions): preferences.Preferences {
    const serviceName: string = this.resolveServiceName(options);
    const cached: preferences.Preferences | undefined = this.prefsByService.get(serviceName);
    if (cached) {
      return cached;
    }
    const uiContext: common.UIAbilityContext = this.ctx.uiAbilityContext;
    const store: preferences.Preferences = preferences.getPreferencesSync(uiContext, { name: serviceName });
    this.prefsByService.set(serviceName, store);
    return store;
  }

  private async ensureHuksKey(): Promise<boolean> {
    if (this.huksKeyReady) return true;
    if (this.huksUnavailable) return false;
    try {
      let exists: boolean = false;
      try {
        exists = await huks.isKeyItemExist(HUKS_KEY_ALIAS, { properties: [] });
      } catch (existErr) {
        // HUKS reports a missing key by rejecting with 12000011 ("queried entity does not
        // exist"; service log HksKeyExist result = -13). That is the normal first-run state,
        // not a HUKS failure: fall through and generate the AES key.
        const code = (existErr as BusinessError)?.code;
        if (code !== 12000011) {
          throw existErr as Error;
        }
        exists = false;
      }
      if (!exists) {
        const genProperties: Array<huks.HuksParam> = [
          { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
          { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
          {
            tag: huks.HuksTag.HUKS_TAG_PURPOSE,
            value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT | huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT,
          },
          { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
          { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
        ];
        await huks.generateKeyItem(HUKS_KEY_ALIAS, { properties: genProperties });
      }
      this.huksKeyReady = true;
      return true;
    } catch (_err) {
      return false;
    }
  }

  private generateRandomIv12(): Uint8Array {
    try {
      const rand = cryptoFramework.createRandom();
      const blob = rand.generateRandomSync(12);
      return blob.data;
    } catch (_err) {
      const iv = new Uint8Array(12);
      for (let i = 0; i < 12; i++) {
        iv[i] = Math.floor(Math.random() * 256);
      }
      return iv;
    }
  }

  private async encryptValue(plaintext: string): Promise<string | null> {
    if (!(await this.ensureHuksKey())) {
      return null;
    }
    try {
      const iv: Uint8Array = this.generateRandomIv12();
      const isEmpty: boolean = plaintext.length === 0;
      const plainBytes: Uint8Array = this.textEncoder.encodeInto(isEmpty ? HUKS_EMPTY_MARKER : plaintext);
      const initOptions: huks.HuksOptions = {
        properties: [
          { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
          { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
          { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_ENCRYPT },
          { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
          { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
          { tag: huks.HuksTag.HUKS_TAG_NONCE, value: iv },
          { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: HUKS_AAD_BYTES },
        ],
      };
      const session = await huks.initSession(HUKS_KEY_ALIAS, initOptions);
      const finishResult = await huks.finishSession(session.handle, {
        properties: initOptions.properties,
        inData: plainBytes,
      });
      const cipherBytes = finishResult.outData;
      if (!cipherBytes || cipherBytes.byteLength === 0) {
        return null;
      }
      const ivB64: string = this.base64.encodeToStringSync(iv);
      const cipherB64: string = this.base64.encodeToStringSync(cipherBytes);
      return `${isEmpty ? HUKS_EMPTY_PREFIX : HUKS_PREFIX}${ivB64}:${cipherB64}`;
    } catch (_err) {
      return null;
    }
  }

  private async decryptValue(encoded: string): Promise<string | null> {
    if (encoded.startsWith(HUKS_EMPTY_PREFIX)) {
      const marker: string | null =
        await this.decryptValue(HUKS_PREFIX + encoded.slice(HUKS_EMPTY_PREFIX.length));
      return marker === HUKS_EMPTY_MARKER ? '' : null;
    }
    if (!encoded.startsWith(HUKS_PREFIX)) {
      return encoded;
    }
    if (!(await this.ensureHuksKey())) {
      return null;
    }
    try {
      const rest: string = encoded.slice(HUKS_PREFIX.length);
      const sep: number = rest.indexOf(':');
      if (sep <= 0) return null;
      const iv: Uint8Array = this.base64.decodeSync(rest.slice(0, sep));
      const fullCipher: Uint8Array = this.base64.decodeSync(rest.slice(sep + 1));
      if (fullCipher.byteLength <= 16) return null;
      const cipherData: Uint8Array = fullCipher.slice(0, fullCipher.byteLength - 16);
      const authTag: Uint8Array = fullCipher.slice(fullCipher.byteLength - 16);
      const initOptions: huks.HuksOptions = {
        properties: [
          { tag: huks.HuksTag.HUKS_TAG_ALGORITHM, value: huks.HuksKeyAlg.HUKS_ALG_AES },
          { tag: huks.HuksTag.HUKS_TAG_KEY_SIZE, value: huks.HuksKeySize.HUKS_AES_KEY_SIZE_256 },
          { tag: huks.HuksTag.HUKS_TAG_PURPOSE, value: huks.HuksKeyPurpose.HUKS_KEY_PURPOSE_DECRYPT },
          { tag: huks.HuksTag.HUKS_TAG_BLOCK_MODE, value: huks.HuksCipherMode.HUKS_MODE_GCM },
          { tag: huks.HuksTag.HUKS_TAG_PADDING, value: huks.HuksKeyPadding.HUKS_PADDING_NONE },
          { tag: huks.HuksTag.HUKS_TAG_NONCE, value: iv },
          { tag: huks.HuksTag.HUKS_TAG_ASSOCIATED_DATA, value: HUKS_AAD_BYTES },
          { tag: huks.HuksTag.HUKS_TAG_AE_TAG, value: authTag },
        ],
      };
      const session = await huks.initSession(HUKS_KEY_ALIAS, initOptions);
      const finishResult = await huks.finishSession(session.handle, {
        properties: initOptions.properties,
        inData: cipherData,
      });
      const outBytes = finishResult.outData;
      if (!outBytes) {
        return '';
      }
      return this.textDecoder.decodeToString(outBytes);
    } catch (_err) {
      return null;
    }
  }

  async decryptForPrewarm(encoded: string): Promise<string | null> {
    return this.decryptValue(encoded);
  }

  async migrateLegacyPlaintext(store: preferences.Preferences, serviceName: string, key: string,
    raw: string): Promise<boolean> {
    try {
      const ck: string = sharedCacheKey(serviceName, key);
      const version: number = versionOf(ck);
      const encrypted: string | null = await this.encryptValue(raw);
      if (encrypted === null) {
        hilog.warn(LOG_DOMAIN, 'T3SecureStore', 'legacy record migration failed; will retry on next start');
        return false;
      }
      if (versionOf(ck) !== version || storedString(store, key) !== raw) {
        return true; // rewritten or deleted meanwhile; keep the newer state
      }
      store.putSync(key, encrypted);
      await store.flush();
      return true;
    } catch (_err) {
      hilog.warn(LOG_DOMAIN, 'T3SecureStore', 'legacy record migration failed; will retry on next start');
      return false;
    }
  }

  getConstants(): SecureStoreConstants {
    return {
      AFTER_FIRST_UNLOCK: 0,
      AFTER_FIRST_UNLOCK_THIS_DEVICE_ONLY: 1,
      ALWAYS: 2,
      WHEN_PASSCODE_SET_THIS_DEVICE_ONLY: 3,
      ALWAYS_THIS_DEVICE_ONLY: 4,
      WHEN_UNLOCKED: 5,
      WHEN_UNLOCKED_THIS_DEVICE_ONLY: 6,
    };
  }

  secureStoreCheckDataBridge(): string {
    const all: Record<string, preferences.ValueType> =
      this.getStore().getAllSync() as Record<string, preferences.ValueType>;
    const lines: string[] = [];
    for (const key of Object.keys(all)) {
      const value: preferences.ValueType = all[key];
      if (typeof value === 'string' && isEncrypted(value)) {
        lines.push(value);
      }
    }
    return lines.join('\n');
  }

  secureStoreCheckCompareBridge(encoded: string, plain: string): string {
    const all: Record<string, preferences.ValueType> =
      this.getStore().getAllSync() as Record<string, preferences.ValueType>;
    for (const key of Object.keys(all)) {
      if (all[key] === encoded) {
        return sharedDecryptedCache.get(sharedCacheKey(DEFAULT_STORE_NAME, key)) === plain ? '1' : '0';
      }
    }
    return '0';
  }

  canUseBiometricAuthentication(): boolean {
    return false;
  }

  // Internal bridge states: "m" = missing, "v" + plaintext = available,
  // "p" + version + ":" + ciphertext = exists but not yet decrypted.
  // The C++ bridge decrypts pending values before returning to JavaScript.
  readSecureStoreSyncBridge(key: string, options?: SecureStoreOptions): string {
    if (typeof key !== 'string' || key.length === 0) {
      return 'm';
    }
    const ck: string = sharedCacheKey(this.resolveServiceName(options), key);
    const cached: string | undefined = sharedDecryptedCache.get(ck);
    if (cached !== undefined) {
      return 'v' + cached;
    }
    const store: preferences.Preferences = this.getStore(options);
    const raw: string | null = storedString(store, key);
    if (raw === null) {
      return 'm';
    }
    if (isEncrypted(raw)) {
      return 'p' + versionOf(ck).toString() + ':' + raw;
    }
    sharedDecryptedCache.set(ck, raw);
    void this.migrateLegacyPlaintext(store, this.resolveServiceName(options), key, raw);
    return 'v' + raw;
  }

  completeSecureStoreSyncReadBridge(key: string, options: SecureStoreOptions | undefined,
    version: string, encoded: string, plain: string): string {
    const ck: string = sharedCacheKey(this.resolveServiceName(options), key);
    const store: preferences.Preferences = this.getStore(options);
    const current: string | null = storedString(store, key);
    if (version === versionOf(ck).toString() && current === encoded) {
      sharedDecryptedCache.set(ck, plain);
      return 'v' + plain;
    }
    const cached: string | undefined = sharedDecryptedCache.get(ck);
    if (cached !== undefined) {
      return 'v' + cached;
    }
    return current === null ? 'm' : 'c';
  }

  getValueWithKeySync(key: string, options?: SecureStoreOptions): string | null {
    const state: string = this.readSecureStoreSyncBridge(key, options);
    if (state === 'm') {
      return null;
    }
    if (state.startsWith('v')) {
      return state.slice(1);
    }
    throw new Error('SecureStore value exists but has not been decrypted');
  }

  writeSecureStoreSyncBridge(encrypted: string, key: string, options: SecureStoreOptions | undefined,
    plain: string): void {
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    if (typeof encrypted !== 'string' || !isEncrypted(encrypted)) {
      throw new Error('SecureStore refuses to persist an unencrypted value');
    }
    const ck: string = sharedCacheKey(this.resolveServiceName(options), key);
    const store: preferences.Preferences = this.getStore(options);
    store.putSync(key, encrypted);
    bumpVersion(ck);
    sharedDecryptedCache.set(ck, plain);
    store.flushSync();
  }

  setValueWithKeySync(value: string, key: string, options?: SecureStoreOptions): void {
    // Fallback for callers that do not pass through the C++ synchronous encryption bridge.
    // Keep the new value in memory only until encryption completes; never write plaintext.
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    const plain: string = typeof value === 'string' ? value : String(value);
    const ck: string = sharedCacheKey(this.resolveServiceName(options), key);
    const writing: Promise<void> = this.setValueWithKeyAsync(plain, key, options);
    sharedDecryptedCache.set(ck, plain);
    void writing.catch((): void => {
      hilog.warn(LOG_DOMAIN, 'T3SecureStore', 'deferred synchronous write failed');
    });
  }

  async getValueWithKeyAsync(key: string, options?: SecureStoreOptions): Promise<string | null> {
    if (typeof key !== 'string' || key.length === 0) {
      return null;
    }
    const serviceName: string = this.resolveServiceName(options);
    const ck: string = sharedCacheKey(serviceName, key);
    for (let attempt: number = 0; attempt < 3; attempt++) {
      const store: preferences.Preferences = this.getStore(options);
      const version: number = versionOf(ck);
      const raw: string | null = storedString(store, key);
      if (raw === null) {
        sharedDecryptedCache.delete(ck);
        return null;
      }
      if (isEncrypted(raw)) {
        const cached: string | undefined = sharedDecryptedCache.get(ck);
        const decrypted: string | null = cached !== undefined ? cached : await this.decryptValue(raw);
        if (versionOf(ck) !== version || storedString(store, key) !== raw) {
          continue;
        }
        if (decrypted === null) {
          throw new Error('SecureStore value exists but could not be decrypted');
        }
        sharedDecryptedCache.set(ck, decrypted);
        return decrypted;
      }
      // Legacy plaintext record: preserve the value by migrating it to HUKS ciphertext.
      sharedDecryptedCache.set(ck, raw);
      await this.migrateLegacyPlaintext(store, serviceName, key, raw);
      if (versionOf(ck) !== version) {
        continue;
      }
      return raw;
    }
    const latest: string | undefined = sharedDecryptedCache.get(ck);
    if (latest !== undefined) {
      return latest;
    }
    if (storedString(this.getStore(options), key) === null) {
      return null;
    }
    throw new Error('SecureStore value changed repeatedly while reading');
  }

  async setValueWithKeyAsync(value: string, key: string, options?: SecureStoreOptions): Promise<void> {
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    const plain: string = typeof value === 'string' ? value : String(value);
    const ck: string = sharedCacheKey(this.resolveServiceName(options), key);
    const store: preferences.Preferences = this.getStore(options);
    const version: number = bumpVersion(ck);
    const encrypted: string | null = await this.encryptValue(plain);
    if (encrypted === null) {
      if (versionOf(ck) === version) {
        // Drop any in-memory pending value so later reads reflect the disk state.
        sharedDecryptedCache.delete(ck);
      }
      throw new Error('SecureStore encryption failed; nothing was written');
    }
    if (versionOf(ck) !== version) {
      return; // a newer write or delete superseded this one
    }
    store.putSync(key, encrypted);
    sharedDecryptedCache.set(ck, plain);
    await store.flush();
  }

  async deleteValueWithKeyAsync(key: string, options?: SecureStoreOptions): Promise<void> {
    if (typeof key !== 'string' || key.length === 0) {
      return;
    }
    const serviceName: string = this.resolveServiceName(options);
    const ck: string = sharedCacheKey(serviceName, key);
    bumpVersion(ck);
    sharedDecryptedCache.delete(ck);
    const store: preferences.Preferences = this.getStore(options);
    if (store.hasSync(key)) {
      store.deleteSync(key);
      await store.flush();
    }
  }
}

/**
 * Decrypt every SecureStore record into the shared cache before the RN bundle starts, and
 * migrate any legacy plaintext records to ciphertext.
 */
export async function prewarmOriginalSecureStore(context: common.UIAbilityContext): Promise<void> {
  const started: number = Date.now();
  const names: Set<string> = new Set<string>();
  names.add(DEFAULT_STORE_NAME);
  try {
    const files: string[] = fileIo.listFileSync(context.preferencesDir);
    for (const file of files) {
      let name: string = file;
      for (const suffix of ['.bak', '.lock', '.xml']) {
        if (name.endsWith(suffix)) {
          name = name.slice(0, name.length - suffix.length);
        }
      }
      if (name === DEFAULT_STORE_NAME || name.startsWith('t3_ss_')) {
        names.add(name);
      }
    }
  } catch (_err) {
    hilog.warn(LOG_DOMAIN, 'T3SecureStore', 'could not list preference files; prewarming default store');
  }
  const helper: OriginalExpoSecureStoreModule =
    new OriginalExpoSecureStoreModule({ uiAbilityContext: context } as UITurboModuleContext);
  let total: number = 0;
  let encrypted: number = 0;
  let decrypted: number = 0;
  let legacy: number = 0;
  let migrated: number = 0;
  let stale: number = 0;
  let failed: number = 0;
  for (const serviceName of names) {
    try {
      const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: serviceName });
      const all: Record<string, preferences.ValueType> = store.getAllSync() as Record<string, preferences.ValueType>;
      for (const key of Object.keys(all)) {
        const value: string | null = storedString(store, key);
        if (value === null) {
          continue;
        }
        total++;
        const ck: string = sharedCacheKey(serviceName, key);
        const version: number = versionOf(ck);
        if (!isEncrypted(value)) {
          legacy++;
          if (await helper.migrateLegacyPlaintext(store, serviceName, key, value)) {
            if (storedString(store, key) !== value) {
              migrated++;
            }
          } else {
            failed++;
          }
          const after: string | null = storedString(store, key);
          if (versionOf(ck) === version && after !== null && !sharedDecryptedCache.has(ck)) {
            sharedDecryptedCache.set(ck, value);
          }
          continue;
        }
        encrypted++;
        const plain: string | null = await helper.decryptForPrewarm(value);
        if (versionOf(ck) !== version || storedString(store, key) !== value) {
          stale++;
          continue;
        }
        if (plain !== null) {
          sharedDecryptedCache.set(ck, plain);
          decrypted++;
        } else {
          failed++;
        }
      }
    } catch (_err) {
      failed++;
    }
  }
  hilog.info(LOG_DOMAIN, 'T3SecureStore',
    'prewarm stores=%{public}d entries=%{public}d encrypted=%{public}d decrypted=%{public}d legacy=%{public}d migrated=%{public}d stale=%{public}d failed=%{public}d cost=%{public}d ms',
    names.size, total, encrypted, decrypted, legacy, migrated, stale, failed, Date.now() - started);
}

export function createOriginalExpoSecureStoreModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoSecureStoreModule(ctx);
}
