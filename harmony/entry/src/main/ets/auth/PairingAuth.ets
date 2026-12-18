import { T3HttpClient } from '../net/HttpClient';
import { deriveWsBaseUrl, parseOrigin, parsePairingCredential } from '../net/UrlUtil';
import { generateDpopKeyPair } from '../net/Crypto';
import {
  AuthAccessTokenResult,
  ExecutionEnvironmentDescriptor,
  WebSocketTicketResult,
  decodeAuthAccessTokenResult,
  decodeEnvironmentDescriptor,
  decodeWebSocketTicketResult,
} from '../model/Contracts';
import { CredentialStore, RendererCredentialRead, RendererCredentialReadState, StoredCredential } from './CredentialStore';
import { DpopProofInput, DpopSigner } from './DpopSigner';

const ORCHESTRATION_PROTOCOL_VERSION = 2;
const TOKEN_EXCHANGE_GRANT_TYPE = 'urn:ietf:params:oauth:grant-type:token-exchange';
const ENVIRONMENT_BOOTSTRAP_TOKEN_TYPE = 'urn:t3:params:oauth:token-type:environment-bootstrap';
const ACCESS_TOKEN_TYPE = 'urn:ietf:params:oauth:token-type:access_token';
const REQUESTED_SCOPES = [
  'orchestration:read',
  'orchestration:operate',
  'settings:write',
  'providers:manage',
  'environment:maintain',
  'preview:operate',
  'diagnostics:read',
  'terminal:read',
  'terminal:operate',
  'source-control:write',
  'filesystem:read',
  'filesystem:write',
  'relay:read',
  'access:read',
  'access:write',
  'relay:write',
].join(' ');

export interface PairingOptions {
  useDpop?: boolean;
}

export interface PairedEnvironment {
  httpBaseUrl: string;
  wsBaseUrl: string;
  environmentId: string;
  accessToken: string;
  tokenType: string;
  expiresAtMs: number;
  dpop?: DpopSigner;
}

export interface RendererPairingOwner {
  environmentId: string;
  httpBaseUrl: string;
}

export type RendererPairingRestoreState = RendererCredentialReadState | 'owner-changed' | 'legacy-dpop' |
  'unsupported-scheme' | 'about-to-expire';

/** Native-only result. Never return this object or its credentials through the RN bridge. */
export interface RendererPairingRestoreResult {
  state: RendererPairingRestoreState;
  environment: PairedEnvironment | null;
}

const RENDERER_RESTART_MINIMUM_VALIDITY_MS: number = 30_000;

function rendererRestoreFailure(state: RendererPairingRestoreState): RendererPairingRestoreResult {
  return { state: state, environment: null };
}

/** Only a direct HTTP(S) origin saved by the native pairer. No path, user info, query or fragment. */
function restartRendererOrigin(raw: string): string {
  if (typeof raw !== 'string' || raw.length > 2048 ||
    !/^https?:\/\/[^/?#\\@\u0000-\u0020\u007f]+\/?$/i.test(raw)) {
    return '';
  }
  return parseOrigin(raw);
}

/** The ticket endpoint declares no payload; the POST still needs a body type. */
const EMPTY_BODY: Record<string, string> = {};

function endpointUrl(httpBaseUrl: string, path: string): string {
  let base: string = httpBaseUrl;
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  return `${base}${path}`;
}

export class PairingAuth {
  private http: T3HttpClient;
  private store: CredentialStore;

  constructor(http: T3HttpClient, store: CredentialStore) {
    this.http = http;
    this.store = store;
  }

  /**
   * Order matters: the descriptor is read before the one-time code is spent, so a rejected
   * server never burns the pairing token.
   */
  async pair(pairingUrlInput: string, options?: PairingOptions): Promise<PairedEnvironment> {
    const useDpop: boolean = options !== undefined && options.useDpop === true;
    const pairingToken: string = parsePairingCredential(pairingUrlInput);
    if (pairingToken.length === 0) {
      throw new Error('The pairing link carries no token');
    }
    const httpBaseUrl: string = parseOrigin(pairingUrlInput);

    const descriptorRaw: object = await this.http.getJson(endpointUrl(httpBaseUrl, '/.well-known/t3/environment'));
    const descriptor: ExecutionEnvironmentDescriptor = decodeEnvironmentDescriptor(descriptorRaw);
    if (descriptor.orchestrationProtocolVersion !== ORCHESTRATION_PROTOCOL_VERSION) {
      throw new Error(
        `The server orchestration protocol version is not compatible: ${descriptor.orchestrationProtocolVersion} — this client needs ${ORCHESTRATION_PROTOCOL_VERSION}`,
      );
    }

    const tokenUrl: string = endpointUrl(httpBaseUrl, '/oauth/token');
    const headers: Record<string, string> = {};
    let signer: DpopSigner | undefined = undefined;
    if (useDpop) {
      signer = new DpopSigner(await generateDpopKeyPair());
      const tokenProofInput: DpopProofInput = { method: 'POST', url: tokenUrl };
      headers['dpop'] = await signer.createProof(tokenProofInput);
    }

    // ArkTS validates literal keys against `Record`, so the fields are assigned one by one.
    const form: Record<string, string> = {};
    form['grant_type'] = TOKEN_EXCHANGE_GRANT_TYPE;
    form['subject_token'] = pairingToken;
    form['subject_token_type'] = ENVIRONMENT_BOOTSTRAP_TOKEN_TYPE;
    form['requested_token_type'] = ACCESS_TOKEN_TYPE;
    form['scope'] = REQUESTED_SCOPES;
    const tokenRaw: object = await this.http.postForm(tokenUrl, headers, form);
    const token: AuthAccessTokenResult = decodeAuthAccessTokenResult(tokenRaw);
    const expiresAtMs: number = Date.now() + token.expiresIn * 1000;

    if (signer !== undefined) {
      const withKey: StoredCredential = {
        httpBaseUrl: httpBaseUrl,
        environmentId: descriptor.environmentId,
        accessToken: token.accessToken,
        tokenType: token.tokenType,
        expiresAtMs: expiresAtMs,
        dpopPrivateJwk: signer.privateKeyJwkJson,
        label: descriptor.label,
      };
      await this.store.save(withKey);
    } else {
      const withoutKey: StoredCredential = {
        httpBaseUrl: httpBaseUrl,
        environmentId: descriptor.environmentId,
        accessToken: token.accessToken,
        tokenType: token.tokenType,
        expiresAtMs: expiresAtMs,
        label: descriptor.label,
      };
      await this.store.save(withoutKey);
    }

    const environment: PairedEnvironment = {
      httpBaseUrl: httpBaseUrl,
      wsBaseUrl: deriveWsBaseUrl(httpBaseUrl),
      environmentId: descriptor.environmentId,
      accessToken: token.accessToken,
      tokenType: token.tokenType,
      expiresAtMs: expiresAtMs,
    };
    if (signer !== undefined) {
      environment.dpop = signer;
    }
    return environment;
  }

  /**
   * In settings pass the active native owner before arming a process restart.
   * On cold entry use the exact persisted selection, not the ordinary recovery fallback.
   * No exchange, signer load/provision, token rotation, or persistent write belongs here.
   */
  restoreExactRendererBinding(expected?: RendererPairingOwner): RendererPairingRestoreResult {
    const read: RendererCredentialRead = this.store.loadExactActiveForRenderer();
    const credential: StoredCredential | null = read.credential;
    if (read.state !== 'ready' || credential === null) {
      return rendererRestoreFailure(read.state === 'ready' ? 'invalid-record' : read.state);
    }
    if (typeof credential.tokenType !== 'string') {
      return rendererRestoreFailure('invalid-record');
    }
    const kind: string = credential.tokenType.toLowerCase();
    if (kind === 'dpop') {
      // The original DpopSigner stores only a process-local reusable signer.
      return rendererRestoreFailure('legacy-dpop');
    }
    if (kind !== 'bearer') {
      return rendererRestoreFailure('unsupported-scheme');
    }
    if (typeof credential.accessToken !== 'string' || credential.accessToken.length === 0 ||
      credential.accessToken.length > 32768 || /[^!-~]/.test(credential.accessToken) ||
      !Number.isSafeInteger(credential.expiresAtMs)) {
      return rendererRestoreFailure('invalid-record');
    }
    if (credential.expiresAtMs <= Date.now() + RENDERER_RESTART_MINIMUM_VALIDITY_MS) {
      return rendererRestoreFailure('about-to-expire');
    }
    try {
      const base: string = restartRendererOrigin(credential.httpBaseUrl);
      if (base.length === 0) {
        return rendererRestoreFailure('invalid-record');
      }
      if (expected !== undefined && (credential.environmentId !== expected.environmentId ||
        base !== restartRendererOrigin(expected.httpBaseUrl))) {
        return rendererRestoreFailure('owner-changed');
      }
      const env: PairedEnvironment = {
        httpBaseUrl: base,
        wsBaseUrl: deriveWsBaseUrl(base),
        environmentId: credential.environmentId,
        accessToken: credential.accessToken,
        tokenType: credential.tokenType,
        expiresAtMs: credential.expiresAtMs,
      };
      return { state: 'ready', environment: env };
    } catch (_caught) {
      return rendererRestoreFailure('invalid-record');
    }
  }

  /** Returns null when the saved credential is expired or its DPoP key cannot be restored. */
  async resume(): Promise<PairedEnvironment | null> {
    const credential: StoredCredential | null = await this.store.load();
    return credential === null ? null : await this.restoreCredential(credential);
  }

  private async restoreCredential(credential: StoredCredential): Promise<PairedEnvironment | null> {
    if (credential.expiresAtMs <= Date.now()) {
      return null;
    }
    const isDpopBound: boolean = credential.tokenType.toLowerCase() === 'dpop';
    let signer: DpopSigner | undefined = undefined;
    if (isDpopBound) {
      try {
        signer = await DpopSigner.loadOrCreate(credential.dpopPrivateJwk);
      } catch (_caught) {
        return null;
      }
    }
    const environment: PairedEnvironment = {
      httpBaseUrl: credential.httpBaseUrl,
      wsBaseUrl: deriveWsBaseUrl(credential.httpBaseUrl),
      environmentId: credential.environmentId,
      accessToken: credential.accessToken,
      tokenType: credential.tokenType,
      expiresAtMs: credential.expiresAtMs,
    };
    if (signer !== undefined) {
      environment.dpop = signer;
    }
    return environment;
  }

  /**
   * Whether a credential is stored but its access token has already expired. The server
   * issues one-hour tokens and the client cannot renew them, so the user has to pair again.
   */
  async hasExpiredCredential(): Promise<boolean> {
    const credential: StoredCredential | null = await this.store.load();
    if (credential === null) {
      return false;
    }
    return credential.expiresAtMs <= Date.now();
  }

  async issueWebSocketTicket(env: PairedEnvironment): Promise<WebSocketTicketResult> {
    const url: string = endpointUrl(env.httpBaseUrl, '/api/auth/websocket-ticket/rpc');
    const headers: Record<string, string> = {};
    if (env.tokenType.toLowerCase() === 'dpop') {
      if (env.dpop === undefined) {
        throw new Error('The DPoP session has no signing key; pair again');
      }
      headers['authorization'] = `DPoP ${env.accessToken}`;
      headers['dpop'] = await env.dpop.createProof({
        method: 'POST',
        url: url,
        accessToken: env.accessToken,
      });
    } else {
      headers['authorization'] = `Bearer ${env.accessToken}`;
    }
    const raw: object = await this.http.postJson(url, headers, EMPTY_BODY);
    return decodeWebSocketTicketResult(raw);
  }

  async listSavedCredentials(): Promise<StoredCredential[]> {
    return await this.store.list();
  }

  /** Validate the exact credential without changing the active selection. */
  async restoreSaved(environmentId: string): Promise<PairedEnvironment | null> {
    const credentials: StoredCredential[] = await this.store.list();
    for (let i: number = 0; i < credentials.length; i++) {
      if (credentials[i].environmentId === environmentId) {
        return await this.restoreCredential(credentials[i]);
      }
    }
    return null;
  }

  async activateSaved(environmentId: string): Promise<boolean> {
    return (await this.store.setActive(environmentId)) !== null;
  }

  async resumeSaved(environmentId: string): Promise<PairedEnvironment | null> {
    const env: PairedEnvironment | null = await this.restoreSaved(environmentId);
    if (env === null || !(await this.activateSaved(environmentId))) {
      return null;
    }
    return env;
  }

  /** Remove a saved credential from local storage. */
  async removeSaved(environmentId: string): Promise<void> {
    await this.store.remove(environmentId);
  }

}
