import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const STORE_NAME = 't3.auth.credentials';
const CREDENTIAL_KEY = 'credential';

export interface StoredCredential {
  httpBaseUrl: string;
  environmentId: string;
  accessToken: string;
  tokenType: string;
  expiresAtMs: number;
  dpopPrivateJwk?: string;
}

/**
 * Preferences has no process-wide default store: every getPreferences call needs a Context,
 * so the only factory takes the AbilityContext that W3/W4 already hold.
 */
export class CredentialStore {
  private store: preferences.Preferences;

  private constructor(store: preferences.Preferences) {
    this.store = store;
  }

  static create(context: common.Context): CredentialStore {
    const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE_NAME });
    return new CredentialStore(store);
  }

  async load(): Promise<StoredCredential | null> {
    const stored: preferences.ValueType = this.store.getSync(CREDENTIAL_KEY, '');
    if (typeof stored !== 'string' || stored.length === 0) {
      return null;
    }
    try {
      return JSON.parse(stored) as StoredCredential;
    } catch (_caught) {
      // A truncated record is unusable but must not block the pairing UI.
      return null;
    }
  }

  async save(credential: StoredCredential): Promise<void> {
    this.store.putSync(CREDENTIAL_KEY, JSON.stringify(credential));
    await this.store.flush();
  }

  async clear(): Promise<void> {
    this.store.deleteSync(CREDENTIAL_KEY);
    await this.store.flush();
  }
}
