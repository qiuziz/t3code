import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

const STORE_NAME = 't3.auth.credentials';
const LEGACY_CREDENTIAL_KEY = 'credential';
const CREDENTIALS_KEY = 'credentials';
const ACTIVE_ID_KEY = 'activeEnvironmentId';

export interface StoredCredential {
  httpBaseUrl: string;
  environmentId: string;
  accessToken: string;
  tokenType: string;
  expiresAtMs: number;
  dpopPrivateJwk?: string;
  label?: string;
}

export type RendererCredentialReadState = 'ready' | 'missing-active' | 'ambiguous-active' | 'invalid-record';

export interface RendererCredentialRead {
  state: RendererCredentialReadState;
  credential: StoredCredential | null;
}

export class CredentialStore {
  private store: preferences.Preferences;

  private constructor(store: preferences.Preferences) {
    this.store = store;
  }

  static create(context: common.Context): CredentialStore {
    const store: preferences.Preferences = preferences.getPreferencesSync(context, { name: STORE_NAME });
    return new CredentialStore(store);
  }

  /**
   * Renderer restart uses only the exact durable selection. No fallback, writes or migration.
   * This record is private to the ArkTS auth host; it is not a renderer bridge DTO.
   */
  loadExactActiveForRenderer(): RendererCredentialRead {
    try {
      const key: preferences.ValueType = this.store.getSync(ACTIVE_ID_KEY, '');
      if (key === '') {
        return { state: 'missing-active', credential: null };
      }
      if (typeof key !== 'string' || key.length > 512 || key.trim() !== key) {
        return { state: 'invalid-record', credential: null };
      }
      const raw: preferences.ValueType = this.store.getSync(CREDENTIALS_KEY, '');
      if (raw === '') {
        return { state: 'missing-active', credential: null };
      }
      if (typeof raw !== 'string' || raw.length > 2 * 1024 * 1024) {
        return { state: 'invalid-record', credential: null };
      }
      const list: StoredCredential[] = JSON.parse(raw) as StoredCredential[];
      if (!Array.isArray(list)) {
        return { state: 'invalid-record', credential: null };
      }
      let exact: StoredCredential | null = null;
      for (let i: number = 0; i < list.length; i++) {
        const candidate: StoredCredential = list[i];
        if (candidate === null || typeof candidate !== 'object' || candidate.environmentId !== key) {
          continue;
        }
        if (exact !== null) {
          return { state: 'ambiguous-active', credential: null };
        }
        exact = candidate;
      }
      return exact === null ? { state: 'missing-active', credential: null } :
        { state: 'ready', credential: exact };
    } catch (_caught) {
      return { state: 'invalid-record', credential: null };
    }
  }

  async list(): Promise<StoredCredential[]> {
    await this.migrateLegacyIfNeeded();
    const raw: preferences.ValueType = this.store.getSync(CREDENTIALS_KEY, '[]');
    if (typeof raw !== 'string' || raw.length === 0) {
      return [];
    }
    try {
      const list: StoredCredential[] = JSON.parse(raw) as StoredCredential[];
      if (list === null || list === undefined) {
        return [];
      }
      const out: StoredCredential[] = [];
      for (let i = 0; i < list.length; i++) {
        const item: StoredCredential = list[i];
        if (item !== null && item !== undefined && typeof item.environmentId === 'string' &&
          item.environmentId.length > 0) {
          out.push(item);
        }
      }
      return out;
    } catch (_caught) {
      return [];
    }
  }

  async load(): Promise<StoredCredential | null> {
    const all: StoredCredential[] = await this.list();
    if (all.length === 0) {
      return null;
    }
    const activeId: string = this.activeEnvironmentIdSync();
    if (activeId.length > 0) {
      for (let i = 0; i < all.length; i++) {
        if (all[i].environmentId === activeId) {
          return all[i];
        }
      }
    }
    return all[0];
  }

  async save(credential: StoredCredential): Promise<void> {
    const all: StoredCredential[] = await this.list();
    let found: boolean = false;
    const next: StoredCredential[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].environmentId === credential.environmentId) {
        next.push(credential);
        found = true;
      } else {
        next.push(all[i]);
      }
    }
    if (!found) {
      next.push(credential);
    }
    this.store.putSync(CREDENTIALS_KEY, JSON.stringify(next));
    this.store.putSync(ACTIVE_ID_KEY, credential.environmentId);
    try {
      this.store.deleteSync(LEGACY_CREDENTIAL_KEY);
    } catch (_caught) {
    }
    await this.store.flush();
  }

  async setActive(environmentId: string): Promise<StoredCredential | null> {
    const all: StoredCredential[] = await this.list();
    for (let i = 0; i < all.length; i++) {
      if (all[i].environmentId === environmentId) {
        this.store.putSync(ACTIVE_ID_KEY, environmentId);
        await this.store.flush();
        return all[i];
      }
    }
    return null;
  }

  async remove(environmentId: string): Promise<void> {
    const all: StoredCredential[] = await this.list();
    const next: StoredCredential[] = [];
    for (let i = 0; i < all.length; i++) {
      if (all[i].environmentId !== environmentId) {
        next.push(all[i]);
      }
    }
    this.store.putSync(CREDENTIALS_KEY, JSON.stringify(next));
    const activeId: string = this.activeEnvironmentIdSync();
    if (activeId === environmentId) {
      const replacement: string = next.length > 0 ? next[0].environmentId : '';
      this.store.putSync(ACTIVE_ID_KEY, replacement);
    }
    await this.store.flush();
  }

  async clear(): Promise<void> {
    this.store.deleteSync(CREDENTIALS_KEY);
    this.store.deleteSync(ACTIVE_ID_KEY);
    try {
      this.store.deleteSync(LEGACY_CREDENTIAL_KEY);
    } catch (_caught) {
    }
    await this.store.flush();
  }

  private activeEnvironmentIdSync(): string {
    const raw: preferences.ValueType = this.store.getSync(ACTIVE_ID_KEY, '');
    return typeof raw === 'string' ? raw : '';
  }

  private async migrateLegacyIfNeeded(): Promise<void> {
    const existing: preferences.ValueType = this.store.getSync(CREDENTIALS_KEY, '');
    if (typeof existing === 'string' && existing.length > 2) {
      return;
    }
    const legacy: preferences.ValueType = this.store.getSync(LEGACY_CREDENTIAL_KEY, '');
    if (typeof legacy !== 'string' || legacy.length === 0) {
      return;
    }
    try {
      const cred: StoredCredential = JSON.parse(legacy) as StoredCredential;
      if (cred === null || typeof cred.environmentId !== 'string') {
        return;
      }
      this.store.putSync(CREDENTIALS_KEY, JSON.stringify([cred]));
      this.store.putSync(ACTIVE_ID_KEY, cred.environmentId);
      this.store.deleteSync(LEGACY_CREDENTIAL_KEY);
      await this.store.flush();
    } catch (_caught) {
    }
  }
}
