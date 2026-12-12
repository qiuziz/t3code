import type { PilotEnrollmentRestPort } from './HarmonyPilotEnrollmentCoordinator';
import { asset } from '@kit.AssetStoreKit';
import type { BusinessError } from '@kit.BasicServicesKit';
import { sha256 } from '../net/Crypto';
import type { PilotEnrollmentBinding } from './HarmonyPilotEnrollmentWire';

const ALIAS: string = 't3-push-pilot-device-credentials-v1';
const ID: RegExp = /^[A-Za-z0-9_-]{1,128}$/;
const SECRET: RegExp = /^[A-Za-z0-9_-]{43}$/;
const ORIGIN: RegExp = /^https:\/\/(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;
const MAX_BYTES: number = 960;

export interface PilotInstallationSecrets {
  binder: string;
  deviceGrant: string;
}

interface PilotSecretRecord extends PilotEnrollmentBinding, PilotInstallationSecrets {
  revision: number;
}

export type PilotRestStatus = 'stored' | 'loaded' | 'cleared' | 'missing' | 'invalid-input' |
  'conflict' | 'unavailable';

export interface PilotRestResult {
  status: PilotRestStatus;
  secrets?: PilotInstallationSecrets;
}

function exact(rx: RegExp, value: string, limit: number): boolean {
  return typeof value === 'string' && value.length <= limit && value === value.trim() && rx.test(value);
}

function validPair(pair: PilotInstallationSecrets): boolean {
  return exact(SECRET, pair.binder, 43) && exact(SECRET, pair.deviceGrant, 43);
}

function ascii(value: string): Uint8Array {
  const bytes: Uint8Array = new Uint8Array(value.length);
  for (let i = 0; i < value.length; i += 1) {
    bytes[i] = value.charCodeAt(i);
  }
  return bytes;
}

function decodeAscii(value: Uint8Array): string {
  if (value.length === 0 || value.length > MAX_BYTES) {
    return '';
  }
  let text: string = '';
  for (let i = 0; i < value.length; i += 1) {
    if (value[i] < 32 || value[i] > 126) {
      return '';
    }
    text += String.fromCharCode(value[i]);
  }
  return text;
}

function sameBytes(left: Uint8Array, right: Uint8Array): boolean {
  if (left.length !== right.length) {
    return false;
  }
  let diff: number = 0;
  for (let i = 0; i < left.length; i += 1) {
    diff |= left[i] ^ right[i];
  }
  return diff === 0;
}

function selector(alias: string): asset.AssetMap {
  const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
  query.set(asset.Tag.ALIAS, ascii(alias));
  return query;
}

function errorStatus(error: BusinessError | null | undefined): PilotRestStatus {
  if (error !== null && error !== undefined) {
    if (error.code === asset.ErrorCode.NOT_FOUND) {
      return 'missing';
    }
    if (error.code === asset.ErrorCode.DUPLICATED) {
      return 'conflict';
    }
  }
  return 'unavailable';
}

/**
 * Disposable single-install secure storage. No app call site or Preferences
 * fallback. Keys are app-scoped through AssetStore, not a hardware-held proof.
 */
export class HarmonyPilotAssetStore implements PilotEnrollmentRestPort {
  private readonly ownerId: string;
  private readonly environmentId: string;
  private readonly installationId: string;
  private readonly issuer: string;
  private readonly enabled: boolean;
  private readonly alias: string;

  constructor(binding: PilotEnrollmentBinding, bootstrap: boolean = false) {
    this.alias = bootstrap ? 't3-push-pilot-install-seed-v1' : ALIAS;
    this.ownerId = binding.ownerId;
    this.environmentId = binding.environmentId;
    this.installationId = binding.installationId;
    this.issuer = binding.issuer;
    this.enabled = exact(ID, this.ownerId, 128) && exact(ID, this.environmentId, 128) &&
      exact(ID, this.installationId, 128) && exact(ORIGIN, this.issuer, 261);
  }

  private canonical(pair: PilotInstallationSecrets): string {
    const record: PilotSecretRecord = {
      revision: 1, ownerId: this.ownerId, environmentId: this.environmentId, installationId: this.installationId,
      issuer: this.issuer, binder: pair.binder, deviceGrant: pair.deviceGrant,
    };
    return JSON.stringify(record);
  }

  async storeAfterRegistration(pair: PilotInstallationSecrets): Promise<PilotRestStatus> {
    if (!this.enabled || !validPair(pair)) {
      return 'invalid-input';
    }
    try {
      const serialized: string = this.canonical(pair);
      if (serialized.length > MAX_BYTES) {
        return 'invalid-input';
      }
      const bytes: Uint8Array = ascii(serialized);
      try {
        const digest: Uint8Array = await sha256(bytes);
        if (digest.length !== 32) {
          return 'unavailable';
        }
        const data: asset.AssetMap = selector(this.alias);
        data.set(asset.Tag.SECRET, bytes);
        // No persistent flag/permission: platform documented default is false.
        data.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_UNLOCKED);
        data.set(asset.Tag.REQUIRE_PASSWORD_SET, false);
        data.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
        data.set(asset.Tag.CONFLICT_RESOLUTION, asset.ConflictResolution.THROW_ERROR);
        // Nonsecret digest only; used to match a specific record when clearing.
        data.set(asset.Tag.DATA_LABEL_NORMAL_LOCAL_1, digest);
        await asset.add(data);
      } finally {
        bytes.fill(0);
      }
      const stored: PilotRestResult = await this.load();
      return stored.status === 'loaded' && stored.secrets !== undefined && this.canonical(stored.secrets) === serialized
        ? 'stored' : 'unavailable';
    } catch (caught) {
      const status: PilotRestStatus = errorStatus(caught as BusinessError);
      return status === 'conflict' ? status : 'unavailable';
    }
  }

  async load(): Promise<PilotRestResult> {
    if (!this.enabled) {
      return { status: 'invalid-input' };
    }
    try {
      const query: asset.AssetMap = selector(this.alias);
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const rows: asset.AssetMap[] = await asset.query(query);
      if (rows.length !== 1) {
        return { status: 'unavailable' };
      }
      const row: asset.AssetMap = rows[0];
      const bytes: asset.Value | undefined = row.get(asset.Tag.SECRET);
      const tag: asset.Value | undefined = row.get(asset.Tag.DATA_LABEL_NORMAL_LOCAL_1);
      const alias: asset.Value | undefined = row.get(asset.Tag.ALIAS);
      if (!(bytes instanceof Uint8Array) || !(tag instanceof Uint8Array) || !(alias instanceof Uint8Array) ||
          !sameBytes(alias, ascii(this.alias)) ||
          row.get(asset.Tag.ACCESSIBILITY) !== asset.Accessibility.DEVICE_UNLOCKED ||
          row.get(asset.Tag.REQUIRE_PASSWORD_SET) !== false || row.get(asset.Tag.SYNC_TYPE) !== asset.SyncType.NEVER ||
          row.get(asset.Tag.IS_PERSISTENT) !== false) {
        if (bytes instanceof Uint8Array) {
          bytes.fill(0);
        }
        return { status: 'unavailable' };
      }
      let serialized: string = '';
      let digestOK: boolean = false;
      try {
        serialized = decodeAscii(bytes);
        digestOK = serialized.length > 0 && sameBytes(await sha256(bytes), tag);
      } finally {
        bytes.fill(0);
      }
      if (!digestOK) {
        return { status: 'unavailable' };
      }
      const record: PilotSecretRecord = JSON.parse(serialized) as PilotSecretRecord;
      if (record === null || !validPair(record) || this.canonical(record) !== serialized) {
        return { status: 'unavailable' };
      }
      const secrets: PilotInstallationSecrets = { binder: record.binder, deviceGrant: record.deviceGrant };
      return { status: 'loaded', secrets: secrets };
    } catch (caught) {
      const status: PilotRestStatus = errorStatus(caught as BusinessError);
      return { status: status === 'missing' ? status : 'unavailable' };
    }
  }

  async clearAfterConfirmedRevocation(pair: PilotInstallationSecrets): Promise<PilotRestStatus> {
    if (!this.enabled || !validPair(pair)) {
      return 'invalid-input';
    }
    try {
      const bytes: Uint8Array = ascii(this.canonical(pair));
      let digest: Uint8Array;
      try {
        digest = await sha256(bytes);
      } finally {
        bytes.fill(0);
      }
      if (digest.length !== 32) {
        return 'unavailable';
      }
      const query: asset.AssetMap = selector(this.alias);
      query.set(asset.Tag.DATA_LABEL_NORMAL_LOCAL_1, digest);
      await asset.remove(query);
      // No plain-store fallback, no retries, and never remove by alias alone.
      const observed: PilotRestResult = await this.load();
      return observed.status === 'missing' ? 'cleared' : 'unavailable';
    } catch (caught) {
      const status: PilotRestStatus = errorStatus(caught as BusinessError);
      // A missing matching digest could be a different record under this alias.
      return status === 'missing' ? 'conflict' : 'unavailable';
    }
  }
}
