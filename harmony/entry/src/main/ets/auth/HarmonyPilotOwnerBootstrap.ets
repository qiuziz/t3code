import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { base64UrlEncode } from '../net/Base64Url';
import { sha256 } from '../net/Crypto';
import { getCachedPushRegistrationSnapshot, isNotificationPermissionEnabled } from '../push/PushRegistration';
import { HarmonyPilotAssetStore, PilotInstallationSecrets, PilotRestResult } from './HarmonyPilotAssetStore';
import { HarmonyPilotEnrollmentCoordinator, PilotEnrollmentStatus, PilotEnrollmentPermissionPort, PilotPermission } from './HarmonyPilotEnrollmentCoordinator';
import { HarmonyPilotEnrollmentWire, PilotEnrollmentBinding, PilotRegistrationProof } from './HarmonyPilotEnrollmentWire';

// Set only in an authorized private pilot build. Never from Desktop credentials or user URL text.
const ISSUER: string = 'https://harmony-push.qiuz.site';
const OWNER: string = 'qiuz-owner';
const ENVIRONMENT: string = 'ce729c34-8b9a-4187-8ead-7c5f4245d042';
const OFFICIAL: string = 'https://relay.t3.codes';
const PREFS: string = 't3.work-push-pilot';
const HEX: string = '0123456789abcdef';
interface OwnerChallenge extends PilotEnrollmentBinding { binderHash: string; }

function seed(): string {
  const bytes: Uint8Array = cryptoFramework.createRandom().generateRandomSync(32).data;
  try { return bytes.length === 32 ? base64UrlEncode(bytes) : ''; } finally { bytes.fill(0); }
}

async function toHash(binder: string): Promise<string> {
  const bytes: Uint8Array = new Uint8Array(binder.length);
  for (let i = 0; i < binder.length; i += 1) bytes[i] = binder.charCodeAt(i);
  try {
    const hash: Uint8Array = await sha256(bytes);
    let result: string = '';
    for (let i = 0; i < hash.length; i += 1) result += HEX[hash[i] >> 4] + HEX[hash[i] & 15];
    return result;
  } finally { bytes.fill(0); }
}

export function ownerPilotConfigured(environmentId: string): boolean {
  return /^[A-Za-z0-9_-]{1,128}$/.test(OWNER) && /^[A-Za-z0-9_-]{1,128}$/.test(ENVIRONMENT) &&
    ENVIRONMENT === environmentId && ISSUER !== OFFICIAL &&
    /^https:\/\/(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/.test(ISSUER);
}

class PermissionReader implements PilotEnrollmentPermissionPort {
  async read(): Promise<PilotPermission> {
    return await isNotificationPermissionEnabled() ? 'granted' : 'denied';
  }
}

class OwnerBootstrap {
  private coordinator: HarmonyPilotEnrollmentCoordinator | undefined = undefined;
  private binding: PilotEnrollmentBinding | undefined = undefined;
  private binder: string = '';
  private pending: boolean = false;
  private noEnrollment: boolean = false;

  private async prepare(create: boolean): Promise<boolean> {
    if (this.binding !== undefined && this.coordinator !== undefined && this.binder.length > 0) return true;
    const scope: PilotEnrollmentBinding = {
      issuer: ISSUER, ownerId: OWNER, environmentId: ENVIRONMENT, installationId: 'bootstrap',
    };
    const store: HarmonyPilotAssetStore = new HarmonyPilotAssetStore(scope, true);
    let saved: PilotRestResult = await store.load();
    if (saved.status === 'missing' && create) {
      // Separate secure alias: second field is only the public installation ID, never a service grant.
      const fresh: PilotInstallationSecrets = { binder: seed(), deviceGrant: seed() };
      await store.storeAfterRegistration(fresh);
      saved = await store.load();
    }
    if (saved.status === 'missing') {
      this.noEnrollment = true;
      return false;
    }
    if (saved.status !== 'loaded' || saved.secrets === undefined) return false;
    const binding: PilotEnrollmentBinding = {
      issuer: ISSUER, ownerId: OWNER, environmentId: ENVIRONMENT, installationId: saved.secrets.deviceGrant,
    };
    this.binder = saved.secrets.binder;
    this.binding = binding;
    this.noEnrollment = false;
    this.coordinator = new HarmonyPilotEnrollmentCoordinator(
      binding, new HarmonyPilotEnrollmentWire(binding, OFFICIAL),
      new HarmonyPilotAssetStore(binding), new PermissionReader(),
    );
    return true;
  }

  async challenge(environmentId: string): Promise<string> {
    if (!ownerPilotConfigured(environmentId) || this.pending) return '';
    this.pending = true;
    try {
      if (!(await this.prepare(true)) || this.binding === undefined || this.coordinator === undefined) return '';
      const challenge: OwnerChallenge = {
        issuer: this.binding.issuer, ownerId: this.binding.ownerId, environmentId: this.binding.environmentId,
        installationId: this.binding.installationId, binderHash: await toHash(this.binder),
      };
      return JSON.stringify(challenge);
    } catch (_caught) { return ''; } finally { this.pending = false; }
  }

  private prefs(context: common.Context): preferences.Preferences {
    return preferences.getPreferencesSync(context, { name: PREFS });
  }

  private async choice(context: common.Context, binding: PilotEnrollmentBinding, enabled: boolean): Promise<void> {
    const pref: preferences.Preferences = this.prefs(context);
    pref.putSync(binding.installationId, enabled);
    await pref.flush();
  }

  async submit(context: common.Context, environmentId: string, ticket: string): Promise<PilotEnrollmentStatus> {
    if (!ownerPilotConfigured(environmentId) || !/^[A-Za-z0-9_-]{43}$/.test(ticket)) return 'invalid-binding';
    if (this.pending) return 'busy';
    this.pending = true;
    try {
      if (!(await this.prepare(false)) || this.binding === undefined || this.coordinator === undefined) return 'unverified';
      const snapshot = getCachedPushRegistrationSnapshot();
      if (snapshot.status !== 'ready' || snapshot.token.length === 0) return 'permission-required';
      const binding: PilotEnrollmentBinding = this.binding;
      await this.choice(context, binding, true);
      const proof: PilotRegistrationProof = {
        issuer: binding.issuer, ownerId: binding.ownerId, environmentId: binding.environmentId,
        installationId: binding.installationId, kind: 'dedicated-push-pilot',
        ticket: ticket, binder: this.binder, pushToken: snapshot.token,
      };
      return await this.coordinator.enroll(proof);
    } catch (_caught) { return 'unconfirmed'; } finally { this.pending = false; }
  }

  async reconcile(context: common.Context, explicitDisable: boolean = false): Promise<PilotEnrollmentStatus> {
    if (!ownerPilotConfigured(ENVIRONMENT) || this.pending) return 'busy';
    this.pending = true;
    try {
      if (!(await this.prepare(false)) || this.binding === undefined || this.coordinator === undefined) return 'unverified';
      const binding: PilotEnrollmentBinding = this.binding;
      if (explicitDisable) {
        await this.choice(context, binding, false);
        return await this.coordinator.disable(binding);
      }
      const desired: boolean = this.prefs(context).getSync(binding.installationId, false) === true;
      return await this.coordinator.reconcile(binding, desired);
    } catch (_caught) { return 'unconfirmed'; } finally { this.pending = false; }
  }

  allowsLocal(environmentId: string): boolean {
    if (!ownerPilotConfigured(environmentId) || this.noEnrollment) return true;
    return this.coordinator !== undefined && this.binding !== undefined &&
      this.coordinator.canUseLocalFallback(this.binding);
  }
}
export const ownerPilotBootstrap: OwnerBootstrap = new OwnerBootstrap();
