import type { PilotEnrollmentWirePort } from './HarmonyPilotEnrollmentCoordinator';
import { rcp } from '@kit.RemoteCommunicationKit';
import { sendRelayRcpRequest } from './RelayRcpRequest';
import type { RelayRcpResult } from './RelayRcpRequest';

const ORIGIN: RegExp = /^https:\/\/(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$/;
const ID: RegExp = /^[A-Za-z0-9_-]{1,128}$/;
const SECRET: RegExp = /^[A-Za-z0-9_-]{43}$/;
const PUSH: RegExp = /^[!-~]{16,2048}$/;
const REGISTER_REPLY: RegExp = /^\{"deviceGrant":"([A-Za-z0-9_-]{43})"\}$/;
const REGISTER: string = '/v1/pilot/register';
const REVOKE: string = '/v1/pilot/revoke';
const ACTIVATE: string = '/v1/pilot/activate';
const STATUS: string = '/v1/pilot/status';

export interface PilotEnrollmentBinding {
  ownerId: string;
  environmentId: string;
  installationId: string;
  issuer: string;
}

export interface PilotRegistrationProof extends PilotEnrollmentBinding {
  kind: 'dedicated-push-pilot';
  ticket: string;
  binder: string;
  pushToken: string;
}

export interface PilotRevocationProof extends PilotEnrollmentBinding {
  kind: 'dedicated-push-pilot';
  binder: string;
  deviceGrant: string;
}

interface PilotRegistrationBody extends PilotEnrollmentBinding {
  ticket: string;
  binder: string;
  pushToken: string;
}

interface PilotRevocationBody extends PilotEnrollmentBinding {
  binder: string;
}

export type PilotWireOutcome = 'invalid-input' | 'registered' | 'revoked' | 'rejected' | 'unconfirmed' | 'staged' | 'active';

export interface PilotWireResult {
  outcome: PilotWireOutcome;
  /** Must be consumed only by future secure, same-install credential storage. */
  deviceGrant?: string;
}

function exact(rx: RegExp, value: string, limit: number): boolean {
  return value.length > 0 && value.length <= limit && value === value.trim() && rx.test(value);
}

function decline(result: RelayRcpResult): PilotWireResult {
  return { outcome: result.status === 400 || result.status === 403 || result.status === 404
    ? 'rejected' : 'unconfirmed' };
}

/**
 * Disposable dedicated issuer wire, not enabled by an app call site.
 * The constructor takes trusted, build-verified configuration only. Desktop
 * pairing and official T3/JWT auth must never substitute for the pilot proof.
 */
export class HarmonyPilotEnrollmentWire implements PilotEnrollmentWirePort {
  private readonly enabled: boolean;
  private readonly ownerId: string;
  private readonly environmentId: string;
  private readonly installationId: string;
  private readonly issuer: string;

  constructor(expected: PilotEnrollmentBinding, officialIssuer: string) {
    this.ownerId = expected.ownerId;
    this.environmentId = expected.environmentId;
    this.installationId = expected.installationId;
    this.issuer = expected.issuer;
    this.enabled = exact(ORIGIN, this.issuer, 261) && exact(ORIGIN, officialIssuer, 261) &&
      this.issuer !== officialIssuer && exact(ID, this.ownerId, 128) &&
      exact(ID, this.environmentId, 128) && exact(ID, this.installationId, 128);
  }

  private matches(binding: PilotEnrollmentBinding): boolean {
    return this.enabled && binding.issuer === this.issuer && binding.ownerId === this.ownerId &&
      binding.environmentId === this.environmentId && binding.installationId === this.installationId;
  }

  async register(proof: PilotRegistrationProof): Promise<PilotWireResult> {
    if (!this.matches(proof) || proof.kind !== 'dedicated-push-pilot' ||
        !exact(SECRET, proof.ticket, 43) || !exact(SECRET, proof.binder, 43) ||
        !exact(PUSH, proof.pushToken, 2048)) {
      return { outcome: 'invalid-input' };
    }
    const fields: PilotRegistrationBody = {
      ownerId: this.ownerId, environmentId: this.environmentId, installationId: this.installationId,
      issuer: this.issuer, ticket: proof.ticket, binder: proof.binder, pushToken: proof.pushToken,
    };
    const headers: rcp.RequestHeaders = { 'content-type': 'application/json' };
    const result: RelayRcpResult =
      await sendRelayRcpRequest(this.issuer + REGISTER, 'POST', headers, JSON.stringify(fields), 96);
    if (result.status !== 200 || result.body !== result.body.trim()) {
      return decline(result);
    }
    const match: RegExpExecArray | null = REGISTER_REPLY.exec(result.body);
    return match !== null && match.length === 2 ? { outcome: 'registered', deviceGrant: match[1] }
      : { outcome: 'unconfirmed' };
  }

  async activate(proof: PilotRevocationProof): Promise<PilotWireResult> {
    return this.applyBound(ACTIVATE, proof);
  }

  async status(proof: PilotRevocationProof): Promise<PilotWireResult> {
    return this.applyBound(STATUS, proof);
  }

  async revoke(proof: PilotRevocationProof): Promise<PilotWireResult> {
    return this.applyBound(REVOKE, proof);
  }

  private async applyBound(path: string, proof: PilotRevocationProof): Promise<PilotWireResult> {
    if (!this.matches(proof) || proof.kind !== 'dedicated-push-pilot' ||
        !exact(SECRET, proof.binder, 43) || !exact(SECRET, proof.deviceGrant, 43)) {
      return { outcome: 'invalid-input' };
    }
    const fields: PilotRevocationBody = {
      ownerId: this.ownerId, environmentId: this.environmentId, installationId: this.installationId,
      issuer: this.issuer, binder: proof.binder,
    };
    const headers: rcp.RequestHeaders = {
      'content-type': 'application/json', 'authorization': 'Bearer ' + proof.deviceGrant,
    };
    const result: RelayRcpResult =
      await sendRelayRcpRequest(this.issuer + path, 'POST', headers, JSON.stringify(fields), 32);
    if (result.status !== 200) {
      return decline(result);
    }
    if (path === REVOKE && result.body === '{"revoked":true}') {
      return { outcome: 'revoked' };
    }
    if ((path === ACTIVATE || path === STATUS) && result.body === '{"state":"active"}') {
      return { outcome: 'active' };
    }
    if (path === STATUS && result.body === '{"state":"staged"}') {
      return { outcome: 'staged' };
    }
    if (path === STATUS && result.body === '{"state":"revoked"}') {
      return { outcome: 'revoked' };
    }
    return { outcome: 'unconfirmed' };
  }
}
