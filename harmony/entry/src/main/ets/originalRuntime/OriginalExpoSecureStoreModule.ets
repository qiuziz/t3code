import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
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

class OriginalExpoSecureStoreModule extends UITurboModule {
  private prefsByService: Map<string, preferences.Preferences> = new Map();

  private resolveServiceName(options?: SecureStoreOptions): string {
    const raw: string = options?.keychainService?.trim() ?? '';
    if (raw.length === 0) {
      return DEFAULT_STORE_NAME;
    }
    const safe: string = raw.replace(/[^a-zA-Z0-9._-]/g, '_');
    return 't3_ss_' + safe.slice(0, 64);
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
    try {
      const store: preferences.Preferences = this.getStore(options);
      if (!store.hasSync(key)) {
        return null;
      }
      const value: preferences.ValueType = store.getSync(key, '');
      return typeof value === 'string' ? value : String(value);
    } catch (_err) {
      return null;
    }
  }

  setValueWithKeySync(value: string, key: string, options?: SecureStoreOptions): void {
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    const store: preferences.Preferences = this.getStore(options);
    store.putSync(key, typeof value === 'string' ? value : String(value));
    store.flushSync();
  }

  async getValueWithKeyAsync(key: string, options?: SecureStoreOptions): Promise<string | null> {
    return this.getValueWithKeySync(key, options);
  }

  async setValueWithKeyAsync(value: string, key: string, options?: SecureStoreOptions): Promise<void> {
    if (typeof key !== 'string' || key.length === 0) {
      throw new Error('Invalid SecureStore key');
    }
    const store: preferences.Preferences = this.getStore(options);
    store.putSync(key, typeof value === 'string' ? value : String(value));
    await store.flush();
  }

  async deleteValueWithKeyAsync(key: string, options?: SecureStoreOptions): Promise<void> {
    if (typeof key !== 'string' || key.length === 0) {
      return;
    }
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
