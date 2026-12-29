import { BusinessError } from '@kit.BasicServicesKit';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { huks } from '@kit.UniversalKeystoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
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
const HUKS_AAD_BYTES: Uint8Array = new Uint8Array([0x74, 0x33, 0x73, 0x73, 0x76, 0x31]); // "t3ssv1"

class OriginalExpoSecureStoreModule extends UITurboModule {
  private prefsByService: Map<string, preferences.Preferences> = new Map();
  private decryptedCache: Map<string, string> = new Map();
  private huksKeyReady: boolean = false;
  private huksUnavailable: boolean = false;
  private base64: util.Base64Helper = new util.Base64Helper();
  private textEncoder: util.TextEncoder = new util.TextEncoder();
  private textDecoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  private resolveServiceName(options?: SecureStoreOptions): string {
    const raw: string = options?.keychainService?.trim() ?? '';
    if (raw.length === 0) {
      return DEFAULT_STORE_NAME;
    }
    const safe: string = raw.replace(/[^a-zA-Z0-9._-]/g, '_');
    return 't3_ss_' + safe.slice(0, 64);
  }

  private cacheKey(serviceName: string, key: string): string {
    return `${serviceName}::${key}`;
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
      this.huksUnavailable = true;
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
      const plainBytes: Uint8Array = this.textEncoder.encodeInto(plaintext);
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
      return `${HUKS_PREFIX}${ivB64}:${cipherB64}`;
    } catch (_err) {
      return null;
    }
  }

  private async decryptValue(encoded: string): Promise<string | null> {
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

  canUseBiometricAuthentication(): boolean {
    return false;
  }

  getValueWithKeySync(key: string, options?: SecureStoreOptions): string | null {
    if (typeof key !== 'string' || key.length === 0) {
      return null;
    }
    const serviceName: string = this.resolveServiceName(options);
    const ck: string = this.cacheKey(serviceName, key);
    const cached: string | undefined = this.decryptedCache.get(ck);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const store: preferences.Preferences = this.getStore(options);
      if (!store.hasSync(key)) {
        return null;
      }
      const value: preferences.ValueType = store.getSync(key, '');
      const raw: string = typeof value === 'string' ? value : String(value);
      if (raw.startsWith(HUKS_PREFIX)) {
        // Trigger background hydration for async callers; sync API cannot await HUKS.
        void this.getValueWithKeyAsync(key, options);
        return null;
      }
      this.decryptedCache.set(ck, raw);
      return raw;
    } catch (_err) {
      return null;
    }
  }

  setValueWithKeySync(value: string, key: string, options?: SecureStoreOptions): void {
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    const plain: string = typeof value === 'string' ? value : String(value);
    const serviceName: string = this.resolveServiceName(options);
    this.decryptedCache.set(this.cacheKey(serviceName, key), plain);
    const store: preferences.Preferences = this.getStore(options);
    store.putSync(key, plain);
    store.flushSync();
    // Upgrade to HUKS-encrypted storage asynchronously.
    void this.setValueWithKeyAsync(plain, key, options);
  }

  async getValueWithKeyAsync(key: string, options?: SecureStoreOptions): Promise<string | null> {
    if (typeof key !== 'string' || key.length === 0) {
      return null;
    }
    const serviceName: string = this.resolveServiceName(options);
    const ck: string = this.cacheKey(serviceName, key);
    try {
      const store: preferences.Preferences = this.getStore(options);
      if (!store.hasSync(key)) {
        this.decryptedCache.delete(ck);
        return null;
      }
      const value: preferences.ValueType = store.getSync(key, '');
      const raw: string = typeof value === 'string' ? value : String(value);
      if (raw.startsWith(HUKS_PREFIX)) {
        const decrypted: string | null = await this.decryptValue(raw);
        if (decrypted !== null) {
          this.decryptedCache.set(ck, decrypted);
        }
        return decrypted;
      }
      // Legacy plaintext record (pre-0.2.19): preserve value and migrate in-place to HUKS.
      this.decryptedCache.set(ck, raw);
      const encrypted: string | null = await this.encryptValue(raw);
      if (encrypted !== null) {
        store.putSync(key, encrypted);
        await store.flush();
      }
      return raw;
    } catch (_err) {
      return this.decryptedCache.get(ck) ?? null;
    }
  }

  async setValueWithKeyAsync(value: string, key: string, options?: SecureStoreOptions): Promise<void> {
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    const plain: string = typeof value === 'string' ? value : String(value);
    const serviceName: string = this.resolveServiceName(options);
    this.decryptedCache.set(this.cacheKey(serviceName, key), plain);
    const store: preferences.Preferences = this.getStore(options);
    const encrypted: string | null = await this.encryptValue(plain);
    store.putSync(key, encrypted !== null ? encrypted : plain);
    await store.flush();
  }

  async deleteValueWithKeyAsync(key: string, options?: SecureStoreOptions): Promise<void> {
    if (typeof key !== 'string' || key.length === 0) {
      return;
    }
    const serviceName: string = this.resolveServiceName(options);
    this.decryptedCache.delete(this.cacheKey(serviceName, key));
    const store: preferences.Preferences = this.getStore(options);
    if (store.hasSync(key)) {
      store.deleteSync(key);
      await store.flush();
    }
  }
}

export function createOriginalExpoSecureStoreModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoSecureStoreModule(ctx);
}
