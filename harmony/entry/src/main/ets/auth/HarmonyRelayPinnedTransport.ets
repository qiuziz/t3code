import { rcp } from '@kit.RemoteCommunicationKit';
import type { RelayRegistrationPost, RelayRegistrationResponse } from './HarmonyRelayRegistration';
import { sendRelayRcpRequest } from './RelayRcpRequest';

const TOKEN_PATH: string = '/v1/client/dpop-token';
const REGISTER_PATH: string = '/v1/mobile/devices';
const REVOKE_PATH_PREFIX: string = REGISTER_PATH + '/';
const DEVICE_SEGMENT: RegExp = /^[A-Za-z0-9_-]{1,128}$/;
const TOKEN_CONTENT_TYPE: string = 'application/x-www-form-urlencoded';
const REGISTER_CONTENT_TYPE: string = 'application/json';
const JWT: RegExp = /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/;

function rejected(status: number = 0): RelayRegistrationResponse {
  return { status: status, body: '' };
}

/**
 * Registration and revocation transport for stock T3 Connect registration. trustedOrigin must be
 * supplied by trusted build/installation config, never by Desktop pairing,
 * account input, or a response redirect. No App/Settings call site exists yet.
 */
export class HarmonyRelayPinnedTransport {
  private readonly origin: string;

  constructor(trustedOrigin: string) {
    const exact: string = trustedOrigin.endsWith('/') ? trustedOrigin.slice(0, -1) : trustedOrigin;
    // Require canonical, DNS-only HTTPS (no special host encodings or ports).
    this.origin = /^https:\/\/[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*\.[a-z][a-z0-9-]{0,62}$/.test(exact)
      && exact === exact.trim() && exact.length <= 261 ? exact : '';
  }

  async postPinned(request: RelayRegistrationPost): Promise<RelayRegistrationResponse> {
    const tokenExchange: boolean = request.url === this.origin + TOKEN_PATH;
    if (this.origin.length === 0 || (!tokenExchange && request.url !== this.origin + REGISTER_PATH)) {
      return rejected();
    }
    const contentType: string = tokenExchange ? TOKEN_CONTENT_TYPE : REGISTER_CONTENT_TYPE;
    const proof: string | undefined = request.headers['dpop'];
    const authorization: string | undefined = request.headers['authorization'];
    if (request.headers['content-type'] !== contentType || proof === undefined ||
        proof !== proof.trim() || proof.length > 16384 || !JWT.test(proof) || request.body.length === 0 ||
        request.body.length > 24576 || Object.keys(request.headers).length !== (tokenExchange ? 2 : 3)) {
      return rejected();
    }

    // Copy only the required endpoint-specific headers; no cookies, caller
    // redirects, caller session configuration or desktop credentials.
    const headers: rcp.RequestHeaders = { 'content-type': contentType, 'dpop': proof };
    if (!tokenExchange) {
      if (authorization === undefined || authorization !== authorization.trim() ||
          authorization.length > 16389 || !authorization.startsWith('DPoP ') ||
          !JWT.test(authorization.slice(5))) {
        return rejected();
      }
      headers['authorization'] = authorization;
    } else if (authorization !== undefined) {
      return rejected();
    }

    return sendRelayRcpRequest(request.url, 'POST', headers, request.body, tokenExchange ? 32768 : 256);
  }

  async deletePinned(request: RelayRegistrationPost): Promise<RelayRegistrationResponse> {
    const prefix: string = this.origin + REVOKE_PATH_PREFIX;
    if (this.origin.length === 0 || !request.url.startsWith(prefix) || request.body.length !== 0 ||
        Object.keys(request.headers).length !== 2) {
      return rejected();
    }
    const deviceId: string = request.url.slice(prefix.length);
    const proof: string | undefined = request.headers['dpop'];
    const authorization: string | undefined = request.headers['authorization'];
    if (deviceId !== deviceId.trim() || !DEVICE_SEGMENT.test(deviceId) || proof === undefined ||
        proof !== proof.trim() || proof.length > 16384 || !JWT.test(proof) || authorization === undefined ||
        authorization !== authorization.trim() || authorization.length > 16389 ||
        !authorization.startsWith('DPoP ') || !JWT.test(authorization.slice(5))) {
      return rejected();
    }
    const headers: rcp.RequestHeaders = { 'authorization': authorization, 'dpop': proof };
    return sendRelayRcpRequest(request.url, 'DELETE', headers, undefined, 256);
  }
}
