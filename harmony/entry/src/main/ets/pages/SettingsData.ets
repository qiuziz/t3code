/**
 * Read-only view of the real server settings and provider catalog for the Settings screen.
 *
 * Both reads use existing RPC routes: `server.getConfig` (orchestration read) and
 * `server.getSettings` (orchestration read). Writes are deliberately absent: the Harmony
 * client's Settings page only reports live values, so opening it can never change the
 * user's environment. `state/SettingsStore.ets` remains the write capability for a future
 * editable page.
 */

import { RpcClient } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import { formatErrorMessage } from '../model/ViewModels';

const METHOD_GET_CONFIG: string = 'server.getConfig';
const METHOD_GET_SETTINGS: string = 'server.getSettings';

export interface SettingsProviderItem {
  instanceId: string;
  displayName: string;
  driver: string;
  statusLabel: string;
  modelCount: number;
}

export interface SettingsValues {
  responseStreamingMode: string;
  keepAwakeWhileAgentsWork: boolean;
  autoResumeLimitedThreads: boolean;
  snoozeLimitedThreads: boolean;
  sidebarAutoSettleOnMerge: boolean;
  sidebarAutoSettleAfterDays: number | null;
  defaultRuntimeMode: string;
  defaultThreadEnvMode: string;
  newWorktreesStartFromOrigin: boolean;
  worktreeSubmodules: string;
  defaultAutoPull: boolean;
}

export interface SettingsSnapshot {
  serverLabel: string;
  serverVersion: string;
  platform: string;
  protocolVersion: number;
  providers: SettingsProviderItem[];
  values: SettingsValues | null;
  configError: string;
  settingsError: string;
}

interface RawEnvironmentDescriptor {
  label?: string;
  platform?: string;
  serverVersion?: string;
  orchestrationProtocolVersion?: number;
}

interface RawProviderAuth {
  status?: string;
}

interface RawServerProvider {
  instanceId?: string;
  driver?: string;
  displayName?: string;
  enabled?: boolean;
  installed?: boolean;
  status?: string;
  availability?: string;
  unavailableReason?: string;
  auth?: RawProviderAuth;
  models?: object[];
}

interface RawServerConfig {
  environment?: RawEnvironmentDescriptor;
  providers?: RawServerProvider[];
}

interface RawSettingsValues {
  responseStreamingMode?: string;
  keepAwakeWhileAgentsWork?: boolean;
  autoResumeLimitedThreads?: boolean;
  snoozeLimitedThreads?: boolean;
  sidebarAutoSettleOnMerge?: boolean;
  sidebarAutoSettleAfterDays?: number | null;
  defaultRuntimeMode?: string;
  defaultThreadEnvMode?: string | null;
  newWorktreesStartFromOrigin?: boolean;
  worktreeSubmodules?: string | null;
  defaultAutoPull?: boolean;
}

function trimmed(value: string | undefined): string {
  return typeof value === 'string' ? value.trim() : '';
}

function providerStatusLabel(raw: RawServerProvider): string {
  if (raw.enabled !== true) {
    return 'Disabled';
  }
  if (raw.installed !== true) {
    return 'Not installed';
  }
  if (raw.availability === 'unavailable') {
    const reason: string = trimmed(raw.unavailableReason);
    return reason.length > 0 ? `Unavailable · ${reason}` : 'Unavailable';
  }
  if (raw.status === 'error') {
    return 'Error';
  }
  if (raw.auth !== undefined && raw.auth.status === 'unauthenticated') {
    return 'Not signed in';
  }
  if (raw.auth !== undefined && raw.auth.status === 'authenticated') {
    return 'Signed in';
  }
  return 'Ready';
}

function parseProviders(raw: RawServerProvider[] | undefined): SettingsProviderItem[] {
  const out: SettingsProviderItem[] = [];
  if (!Array.isArray(raw)) {
    return out;
  }
  for (let i: number = 0; i < raw.length; i++) {
    const provider: RawServerProvider = raw[i];
    const instanceId: string = trimmed(provider.instanceId);
    if (instanceId.length === 0) {
      continue;
    }
    const driver: string = trimmed(provider.driver);
    const displayName: string = trimmed(provider.displayName);
    const models: object[] = Array.isArray(provider.models) ? provider.models : [];
    out.push({
      instanceId: instanceId,
      displayName: displayName.length > 0 ? displayName : driver.length > 0 ? driver : instanceId,
      driver: driver,
      statusLabel: providerStatusLabel(provider),
      modelCount: models.length,
    });
  }
  return out;
}

export function parseSettingsValues(raw: object): SettingsValues {
  const wire: RawSettingsValues = raw as RawSettingsValues;
  return {
    responseStreamingMode: typeof wire.responseStreamingMode === 'string'
      ? wire.responseStreamingMode
      : 'paragraph',
    keepAwakeWhileAgentsWork: wire.keepAwakeWhileAgentsWork === true,
    autoResumeLimitedThreads: wire.autoResumeLimitedThreads === true,
    snoozeLimitedThreads: wire.snoozeLimitedThreads === true,
    sidebarAutoSettleOnMerge: wire.sidebarAutoSettleOnMerge === true,
    sidebarAutoSettleAfterDays: typeof wire.sidebarAutoSettleAfterDays === 'number'
      ? wire.sidebarAutoSettleAfterDays
      : null,
    defaultRuntimeMode: typeof wire.defaultRuntimeMode === 'string'
      ? wire.defaultRuntimeMode
      : 'full-access',
    defaultThreadEnvMode: typeof wire.defaultThreadEnvMode === 'string'
      ? wire.defaultThreadEnvMode
      : '',
    newWorktreesStartFromOrigin: wire.newWorktreesStartFromOrigin !== false,
    worktreeSubmodules: typeof wire.worktreeSubmodules === 'string'
      ? wire.worktreeSubmodules
      : '',
    defaultAutoPull: wire.defaultAutoPull === true,
  };
}

export class SettingsData {
  private readonly client: RpcClient;

  constructor(client: RpcClient) {
    this.client = client;
  }

  async load(): Promise<SettingsSnapshot> {
    let serverLabel: string = '';
    let serverVersion: string = '';
    let platform: string = '';
    let protocolVersion: number = 0;
    let providers: SettingsProviderItem[] = [];
    let configError: string = '';
    try {
      const configRaw: object = await this.client.request(METHOD_GET_CONFIG, EMPTY_PAYLOAD);
      const config: RawServerConfig = configRaw as RawServerConfig;
      const environment: RawEnvironmentDescriptor | undefined = config.environment;
      if (environment !== undefined) {
        serverLabel = trimmed(environment.label);
        serverVersion = trimmed(environment.serverVersion);
        platform = trimmed(environment.platform);
        protocolVersion = typeof environment.orchestrationProtocolVersion === 'number'
          ? environment.orchestrationProtocolVersion
          : 0;
      }
      providers = parseProviders(config.providers);
    } catch (caught) {
      configError = formatErrorMessage(caught as Object);
    }

    let values: SettingsValues | null = null;
    let settingsError: string = '';
    try {
      const settingsRaw: object = await this.client.request(METHOD_GET_SETTINGS, EMPTY_PAYLOAD);
      values = parseSettingsValues(settingsRaw);
    } catch (caught) {
      settingsError = formatErrorMessage(caught as Object);
    }

    return {
      serverLabel: serverLabel,
      serverVersion: serverVersion,
      platform: platform,
      protocolVersion: protocolVersion,
      providers: providers,
      values: values,
      configError: configError,
      settingsError: settingsError,
    };
  }
}
