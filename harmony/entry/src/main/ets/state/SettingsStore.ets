import { RpcClient } from '../rpc/RpcClient';

const METHOD_UPDATE_SETTINGS: string = 'server.updateSettings';

// ArkTS rejects index signatures (arkts-no-indexed-signatures), so Record models open patch maps.
export type ServerSettingsValue = object | string | number | boolean | null;
export type ServerSettingsPatch = Record<string, ServerSettingsValue>;

interface UpdateSettingsPayload {
  patch: ServerSettingsPatch;
}

interface RawServerConfigHolder {
  settings?: object;
}

interface RawServerConfigEvent {
  type?: string;
  config?: RawServerConfigHolder;
  payload?: RawServerConfigHolder;
  settings?: object;
}

export class SettingsStore {
  private readonly client: RpcClient;
  private lastKnownSettings: object | null = null;

  constructor(client: RpcClient) {
    this.client = client;
  }

  async updateSettings(patch: ServerSettingsPatch): Promise<object> {
    // server.updateSettings expects `{ patch }` per WsServerUpdateSettingsRpc.
    const payload: UpdateSettingsPayload = { patch: patch };
    const updated: object = await this.client.request(METHOD_UPDATE_SETTINGS, payload);
    this.lastKnownSettings = updated;
    return updated;
  }

  lastKnown(): object | null {
    return this.lastKnownSettings;
  }

  noteSettingsSnapshot(settings: object): void {
    const raw: RawServerConfigEvent = settings as RawServerConfigEvent;
    if (
      raw.type === 'snapshot' &&
      raw.config !== undefined &&
      raw.config.settings !== undefined &&
      raw.config.settings !== null
    ) {
      this.lastKnownSettings = raw.config.settings;
      return;
    }
    if (
      raw.type === 'settingsUpdated' &&
      raw.payload !== undefined &&
      raw.payload.settings !== undefined &&
      raw.payload.settings !== null
    ) {
      this.lastKnownSettings = raw.payload.settings;
      return;
    }
    if (raw.settings !== undefined && raw.settings !== null) {
      this.lastKnownSettings = raw.settings;
      return;
    }
    this.lastKnownSettings = settings;
  }
}
