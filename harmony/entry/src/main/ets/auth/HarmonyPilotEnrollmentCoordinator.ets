import type {
  PilotEnrollmentBinding, PilotRegistrationProof, PilotRevocationProof, PilotWireResult,
} from './HarmonyPilotEnrollmentWire';
import type {
  PilotInstallationSecrets, PilotRestResult, PilotRestStatus,
} from './HarmonyPilotAssetStore';

export type PilotPermission = 'granted' | 'denied' | 'unknown';
export type PilotEnrollmentStatus = 'unverified' | 'busy' | 'permission-required' |
  'invalid-binding' | 'rejected' | 'unconfirmed' | 'registered' | 'revoked' | 'cleanup-required';

export interface PilotEnrollmentWirePort {
  register(proof: PilotRegistrationProof): Promise<PilotWireResult>;
  activate(proof: PilotRevocationProof): Promise<PilotWireResult>;
  status(proof: PilotRevocationProof): Promise<PilotWireResult>;
  revoke(proof: PilotRevocationProof): Promise<PilotWireResult>;
}
export interface PilotEnrollmentRestPort {
  load(): Promise<PilotRestResult>;
  storeAfterRegistration(secrets: PilotInstallationSecrets): Promise<PilotRestStatus>;
  clearAfterConfirmedRevocation(secrets: PilotInstallationSecrets): Promise<PilotRestStatus>;
}
export interface PilotEnrollmentPermissionPort {
  read(): Promise<PilotPermission>;
}

/**
 * One immutable, trusted binding for an isolated opt-in coordinator. Pass the
 * actual wire/AssetStore implementations, and a permission reader, not a
 * permission prompter. No automatic startup enrollment or remote confirmation
 * from disk alone. Create one instance per trusted Settings lifetime.
 */
export class HarmonyPilotEnrollmentCoordinator {
  private readonly binding: PilotEnrollmentBinding;
  private readonly wire: PilotEnrollmentWirePort;
  private readonly rest: PilotEnrollmentRestPort;
  private readonly permission: PilotEnrollmentPermissionPort;
  private running: boolean = false;
  private cancel: boolean = false;
  private confirmed: boolean = false;
  // Kept only for explicit revocation retry; no logs, preferences or exports.
  private unresolved: PilotInstallationSecrets | undefined = undefined;
  // Cold start holds fallback until exact secure state is read. A staged grant
  // cannot send; activating or uncertain remote state keeps the hold.
  private holdFallback: boolean = true;
  private pendingRegister: PilotRegistrationProof | undefined = undefined;
  private last: PilotEnrollmentStatus = 'unverified';

  constructor(binding: PilotEnrollmentBinding, wire: PilotEnrollmentWirePort,
      rest: PilotEnrollmentRestPort, permission: PilotEnrollmentPermissionPort) {
    this.binding = {
      issuer: binding.issuer, ownerId: binding.ownerId, environmentId: binding.environmentId,
      installationId: binding.installationId,
    };
    this.wire = wire;
    this.rest = rest;
    this.permission = permission;
  }

  private matches(binding: PilotEnrollmentBinding): boolean {
    return this.binding.issuer === binding.issuer && this.binding.ownerId === binding.ownerId &&
      this.binding.environmentId === binding.environmentId && this.binding.installationId === binding.installationId;
  }

  status(): PilotEnrollmentStatus {
    return this.running ? 'busy' : this.last;
  }

  // Only same exact binding with confirmed registration and verified secure
  // persistence may suppress the legacy local fallback in this live instance.
  hasConfirmedRemote(binding: PilotEnrollmentBinding, permission: PilotPermission): boolean {
    return permission === 'granted' && this.matches(binding) && this.confirmed && !this.cancel;
  }

  canUseLocalFallback(binding: PilotEnrollmentBinding): boolean {
    return !this.matches(binding) || !this.holdFallback;
  }

  private sameRegistration(left: PilotRegistrationProof, right: PilotRegistrationProof): boolean {
    return left.kind === right.kind && left.binder === right.binder &&
      left.pushToken === right.pushToken && left.ticket === right.ticket;
  }

  private async permissionGranted(): Promise<boolean> {
    try {
      return await this.permission.read() === 'granted';
    } catch (_error) {
      return false;
    }
  }

  private async load(): Promise<PilotRestResult> {
    try {
      return await this.rest.load();
    } catch (_error) {
      return { status: 'unavailable' };
    }
  }

  async enroll(proof: PilotRegistrationProof): Promise<PilotEnrollmentStatus> {
    if (!this.matches(proof)) {
      return 'invalid-binding';
    }
    if (this.running) {
      return 'busy';
    }
    if (this.unresolved !== undefined ||
        (this.pendingRegister !== undefined && !this.sameRegistration(this.pendingRegister, proof))) {
      return 'unconfirmed';
    }
    if (this.confirmed) {
      return 'registered';
    }
    // Capture a single attempt before any await; callers can replace their form state.
    const request: PilotRegistrationProof = {
      issuer: proof.issuer, ownerId: proof.ownerId, environmentId: proof.environmentId,
      installationId: proof.installationId, kind: proof.kind, ticket: proof.ticket,
      binder: proof.binder, pushToken: proof.pushToken,
    };
    this.running = true;
    this.cancel = false;
    try {
      if (!(await this.permissionGranted()) || this.cancel) {
        return this.record('permission-required');
      }
      const stored: PilotRestResult = await this.load();
      if (stored.status !== 'missing') {
        // A prior local credential is never overwritten or treated as a live remote receipt.
        return this.record('unconfirmed');
      }
      this.holdFallback = false;
      if (this.cancel || !(await this.permissionGranted()) || this.cancel) {
        return this.record('permission-required');
      }
      let registered: PilotWireResult;
      try {
        registered = await this.wire.register(request);
      } catch (_error) {
        registered = { outcome: 'unconfirmed' };
      }
      if (registered.outcome === 'rejected' || registered.outcome === 'invalid-input') {
        this.pendingRegister = undefined;
        return this.record('rejected');
      }
      if (registered.outcome !== 'registered' || registered.deviceGrant === undefined) {
        // Only an exact user-initiated retry can recover the same dormant grant.
        this.pendingRegister = this.cancel ? undefined : request;
        return this.record('unconfirmed');
      }
      this.pendingRegister = undefined;
      const pair: PilotInstallationSecrets = { binder: request.binder, deviceGrant: registered.deviceGrant };
      // Save even if cancellation won: a retry after ambiguous revoke requires grant.
      let saved: PilotRestStatus = 'unavailable';
      try {
        saved = await this.rest.storeAfterRegistration(pair);
      } catch (_error) {
        // Do not log errors (could contain a credential).
      }
      if (saved !== 'stored' || this.cancel || !(await this.permissionGranted()) || this.cancel) {
        return this.record(await this.rollback(pair));
      }
      // No silent duplicates: acquire the exact-install local hold before the
      // first possible remote delivery and keep it on activation ambiguity.
      this.holdFallback = true;
      let activated: PilotWireResult;
      try {
        activated = await this.wire.activate(this.revocationProof(pair));
      } catch (_error) {
        activated = { outcome: 'unconfirmed' };
      }
      if (this.cancel || !(await this.permissionGranted()) || this.cancel) {
        return this.record(await this.rollback(pair));
      }
      if (activated.outcome !== 'active') {
        this.unresolved = pair;
        return this.record('unconfirmed');
      }
      this.confirmed = true;
      return this.record('registered');
    } finally {
      this.running = false;
    }
  }

  /** Call for explicit disable and after confirmed OS permission loss. */
  async disable(binding: PilotEnrollmentBinding): Promise<PilotEnrollmentStatus> {
    if (!this.matches(binding)) {
      return 'invalid-binding';
    }
    this.cancel = true;
    this.confirmed = false;
    if (this.running) {
      // enroll rechecks cancellation before and after every material await.
      return 'busy';
    }
    // A pending register has not activated and requires no server-side
    // readiness assumption. Cancellation discards its in-memory ticket.
    this.pendingRegister = undefined;
    this.running = true;
    try {
      const known: PilotInstallationSecrets | undefined = this.unresolved;
      if (known !== undefined) {
        return this.record(await this.rollback(known));
      }
      const stored: PilotRestResult = await this.load();
      if (stored.status === 'missing') {
        this.holdFallback = false;
        // Missing is not an authenticated revoke receipt.
        return this.record('unverified');
      }
      if (stored.status !== 'loaded' || stored.secrets === undefined) {
        return this.record('unconfirmed');
      }
      return this.record(await this.rollback(stored.secrets));
    } finally {
      this.running = false;
    }
  }

  private record(status: PilotEnrollmentStatus): PilotEnrollmentStatus {
    this.last = status;
    return status;
  }

  /** Startup resume never activates; a staged grant cannot send. */
  async reconcile(binding: PilotEnrollmentBinding, desiredEnabled: boolean): Promise<PilotEnrollmentStatus> {
    if (!this.matches(binding)) {
      return 'invalid-binding';
    }
    if (this.running) {
      return 'busy';
    }
    this.running = true;
    try {
      this.confirmed = false;
      const stored: PilotRestResult = await this.load();
      const pair: PilotInstallationSecrets | undefined = this.unresolved ?? stored.secrets;
      if (pair === undefined) {
        if (stored.status === 'missing') {
          this.holdFallback = false;
          return this.record('unverified');
        }
        return this.record('unconfirmed');
      }
      this.holdFallback = true;
      if (!desiredEnabled || this.cancel || !(await this.permissionGranted()) || this.cancel) {
        return this.record(await this.rollback(pair));
      }
      let observed: PilotWireResult;
      try {
        observed = await this.wire.status(this.revocationProof(pair));
      } catch (_error) {
        observed = { outcome: 'unconfirmed' };
      }
      if (observed.outcome === 'revoked') {
        return this.record(await this.finishRevoked(pair));
      }
      if (!desiredEnabled || this.cancel || !(await this.permissionGranted()) || this.cancel) {
        return this.record(await this.rollback(pair));
      }
      if (observed.outcome === 'staged') {
        // An earlier request may still activate after this status response.
        // Revoke rather than reopening local delivery or auto-activating.
        return this.record(await this.rollback(pair));
      }
      if (observed.outcome === 'active' && stored.status === 'loaded' && stored.secrets !== undefined &&
          stored.secrets.binder === pair.binder && stored.secrets.deviceGrant === pair.deviceGrant) {
        this.unresolved = undefined;
        this.confirmed = true;
        return this.record('registered');
      }
      this.unresolved = pair;
      return this.record('unconfirmed');
    } finally {
      this.running = false;
    }
  }

  private revocationProof(pair: PilotInstallationSecrets): PilotRevocationProof {
    return {
      issuer: this.binding.issuer, ownerId: this.binding.ownerId, environmentId: this.binding.environmentId,
      installationId: this.binding.installationId, kind: 'dedicated-push-pilot',
      binder: pair.binder, deviceGrant: pair.deviceGrant,
    };
  }

  private async rollback(pair: PilotInstallationSecrets): Promise<PilotEnrollmentStatus> {
    this.confirmed = false;
    let result: PilotWireResult;
    try {
      result = await this.wire.revoke(this.revocationProof(pair));
    } catch (_error) {
      result = { outcome: 'unconfirmed' };
    }
    if (result.outcome !== 'revoked') {
      this.unresolved = pair;
      return 'unconfirmed';
    }
    return this.finishRevoked(pair);
  }

  private async finishRevoked(pair: PilotInstallationSecrets): Promise<PilotEnrollmentStatus> {
    this.confirmed = false;
    this.holdFallback = false;
    this.unresolved = undefined;
    try {
      const stored: PilotRestResult = await this.load();
      if (stored.status === 'missing' || await this.rest.clearAfterConfirmedRevocation(pair) === 'cleared') {
        return 'revoked';
      }
    } catch (_error) {
      // Remote is confirmed revoked; never claim secure local cleanup succeeded.
    }
    return 'cleanup-required';
  }
}
