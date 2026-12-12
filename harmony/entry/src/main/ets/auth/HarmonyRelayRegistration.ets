/**
 * Relay protocol only. An authenticated native account provider and an origin-pinned,
 * no-redirect transport must be wired by the app before enabling enrollment.
 * Never obtain the subject JWT or proof key from Desktop PairingAuth.
 */
const SCOPE: string = 'mobile:registration';
const GRANT: string = 'urn:ietf:params:oauth:grant-type:token-exchange';
const SUBJECT: string = 'urn:ietf:params:oauth:token-type:jwt';
const ACCESS_TOKEN: string = 'urn:ietf:params:oauth:token-type:access_token';

export interface RelayAccountSession {
  source: 'clerk-t3-relay';
  sessionKey: string;
  subjectJwt: string;
}
export interface RelayRegistrationPost {
  url: string;
  headers: Record<string, string>;
  body: string;
}
export interface RelayRegistrationResponse {
  status: number;
  body: string;
}
export interface RelayDeviceInput {
  deviceId: string;
  label: string;
  appVersion: string;
  pushToken: string;
  pushPermissionGranted: boolean;
  notifyOnApproval: boolean;
  notifyOnInput: boolean;
  notifyOnCompletion: boolean;
  notifyOnFailure: boolean;
}
interface HarmonyRegistrationPreferences {
  notificationsEnabled: boolean;
  liveActivitiesEnabled: boolean;
  notifyOnApproval: boolean;
  notifyOnInput: boolean;
  notifyOnCompletion: boolean;
  notifyOnFailure: boolean;
}
interface HarmonyRegistrationPayload {
  deviceId: string;
  label: string;
  platform: string;
  appVersion: string;
  bundleId: string;
  pushToken: string;
  preferences: HarmonyRegistrationPreferences;
}
export interface HarmonyRelayRegistrationPort {
  currentRelayAccount(): Promise<RelayAccountSession | null>;
  currentSessionKey(): string;
  /** Same dedicated cloud account ES256 key throughout one enrollment. */
  signRelayPost(url: string, accessToken?: string): Promise<string>;
  /** Must reject redirects before forwarding headers or request bodies. */
  postPinned(request: RelayRegistrationPost): Promise<RelayRegistrationResponse>;
}
export type HarmonyRelayRegistrationOutcome =
  'registered' | 'account-required' | 'invalid-input' | 'account-changed' | 'exchange-rejected' | 'registration-rejected';

function pinnedOrigin(value: string): string {
  // Relay issuers are origins. Reject non-TLS, credentials, embedded path/query,
  // lookalike fragments, Unicode/normalized hosts and request-supplied endpoints.
  if (!/^https:\/\/[a-z0-9](?:[a-z0-9.-]*[a-z0-9])?(?::[1-9][0-9]{0,4})?\/?$/.test(value)) {
    return '';
  }
  return value.endsWith('/') ? value.substring(0, value.length - 1) : value;
}
function wireValue(value: string, limit: number, allowSpaces: boolean): boolean {
  return value.length > 0 && value.length <= limit && value === value.trim() &&
    !/[\u0000-\u001f\u007f]/.test(value) && (allowSpaces || !/\s/.test(value));
}
function jwt(value: string): boolean {
  return value.length <= 16384 && /^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+$/.test(value);
}
function formField(name: string, value: string): string {
  return encodeURIComponent(name) + '=' + encodeURIComponent(value);
}
function exchangeBody(origin: string, jwtValue: string): string {
  return [
    formField('grant_type', GRANT), formField('subject_token_type', SUBJECT),
    formField('requested_token_type', ACCESS_TOKEN), formField('client_id', 't3-mobile'),
    formField('resource', origin), formField('scope', SCOPE), formField('subject_token', jwtValue),
  ].join('&');
}
function parseExchange(response: RelayRegistrationResponse): string {
  if (response.status !== 200 || response.body.length > 32768) {
    return '';
  }
  const payload: Record<string, Object> = JSON.parse(response.body) as Record<string, Object>;
  const value: Object | undefined = payload['access_token'];
  const expires: Object | undefined = payload['expires_in'];
  if (typeof value !== 'string' || !jwt(value) || payload['token_type'] !== 'DPoP' ||
      payload['issued_token_type'] !== ACCESS_TOKEN || payload['scope'] !== SCOPE ||
      typeof expires !== 'number' || !Number.isInteger(expires) || expires <= 0) {
    return '';
  }
  return value;
}
export async function registerHarmonyRelayDevice(
  configuredIssuer: string,
  device: RelayDeviceInput,
  port: HarmonyRelayRegistrationPort,
): Promise<HarmonyRelayRegistrationOutcome> {
  const origin: string = pinnedOrigin(configuredIssuer);
  if (origin.length === 0 || device.pushPermissionGranted !== true || !wireValue(device.deviceId, 256, false) ||
    !wireValue(device.label, 128, true) || !wireValue(device.pushToken, 4096, false) ||
    !wireValue(device.appVersion, 64, false)) {
    return 'invalid-input';
  }
  let account: RelayAccountSession | null = null;
  try {
    account = await port.currentRelayAccount();
  } catch (_caught) {
    return 'account-required';
  }
  if (account === null || account.source !== 'clerk-t3-relay' || account.sessionKey.length === 0 || !jwt(account.subjectJwt)) {
    return 'account-required';
  }
  // Copy the primitives so a provider changing the object cannot cross an account boundary.
  const sessionKey: string = account.sessionKey;
  const subject: string = account.subjectJwt;
  const tokenUrl: string = origin + '/v1/client/dpop-token';
  let accessToken: string = '';
  try {
    if (port.currentSessionKey() !== sessionKey) {
      return 'account-changed';
    }
    const proof: string = await port.signRelayPost(tokenUrl);
    if (port.currentSessionKey() !== sessionKey) {
      return 'account-changed';
    }
    if (!jwt(proof)) {
      return 'exchange-rejected';
    }
    const exchange: RelayRegistrationResponse = await port.postPinned({
      url: tokenUrl,
      headers: { 'content-type': 'application/x-www-form-urlencoded', 'dpop': proof },
      body: exchangeBody(origin, subject),
    });
    accessToken = parseExchange(exchange);
  } catch (_caught) {
    return 'exchange-rejected';
  }
  if (accessToken.length === 0) {
    return 'exchange-rejected';
  }
  const deviceUrl: string = origin + '/v1/mobile/devices';
  try {
    if (port.currentSessionKey() !== sessionKey) {
      return 'account-changed';
    }
    const proof: string = await port.signRelayPost(deviceUrl, accessToken);
    if (port.currentSessionKey() !== sessionKey) {
      return 'account-changed';
    }
    if (!jwt(proof)) {
      return 'registration-rejected';
    }
    const prefs: HarmonyRegistrationPreferences = {
      notificationsEnabled: true,
      liveActivitiesEnabled: false,
      notifyOnApproval: device.notifyOnApproval,
      notifyOnInput: device.notifyOnInput,
      notifyOnCompletion: device.notifyOnCompletion,
      notifyOnFailure: device.notifyOnFailure,
    };
    const payload: HarmonyRegistrationPayload = {
      deviceId: device.deviceId,
      label: device.label,
      platform: 'harmonyos',
      appVersion: device.appVersion,
      bundleId: 'com.qiuz.t3code.mobile',
      pushToken: device.pushToken,
      preferences: prefs,
    };
    const response: RelayRegistrationResponse = await port.postPinned({
      url: deviceUrl,
      headers: { 'content-type': 'application/json', 'authorization': 'DPoP ' + accessToken, 'dpop': proof },
      body: JSON.stringify(payload),
    });
    if (port.currentSessionKey() !== sessionKey) {
      return 'account-changed';
    }
    if (response.status !== 200 || response.body.length > 256) {
      return 'registration-rejected';
    }
    const body: Record<string, Object> = JSON.parse(response.body) as Record<string, Object>;
    return body['ok'] === true ? 'registered' : 'registration-rejected';
  } catch (_caught) {
    return 'registration-rejected';
  }
}


/** A successfully enrolled installation, bound to the account session which enrolled it. */
export interface HarmonyRelayEnrollment {
  sessionKey: string;
  deviceId: string;
}

export interface HarmonyRelayRevocationPort extends HarmonyRelayRegistrationPort {
  signRelayDelete(url: string, accessToken: string): Promise<string>;
  /** Same installed HTTPS origin and no-redirect policy as postPinned. */
  deletePinned(request: RelayRegistrationPost): Promise<RelayRegistrationResponse>;
}

export type HarmonyRelayRevocationOutcome =
  'unregistered' | 'account-required' | 'invalid-input' | 'account-changed' | 'exchange-rejected' | 'unregistration-rejected';

/**
 * Remove the target before clearing the account proof key on an intentional opt-out.
 * This function cannot revoke a previous account from a later signed-in session.
 */
export async function unregisterHarmonyRelayDevice(
  configuredIssuer: string,
  enrollment: HarmonyRelayEnrollment,
  port: HarmonyRelayRevocationPort,
): Promise<HarmonyRelayRevocationOutcome> {
  const origin: string = pinnedOrigin(configuredIssuer);
  const deviceId: string = enrollment.deviceId;
  const expectedSession: string = enrollment.sessionKey;
  // This integration uses a locally generated installation ID, never path or query syntax.
  if (origin.length === 0 || expectedSession.length === 0 ||
      !/^[A-Za-z0-9_-]{1,128}$/.test(deviceId)) {
    return 'invalid-input';
  }
  let account: RelayAccountSession | null = null;
  try {
    account = await port.currentRelayAccount();
  } catch (_caught) {
    return 'account-required';
  }
  if (account === null || account.source !== 'clerk-t3-relay' || !jwt(account.subjectJwt)) {
    return 'account-required';
  }
  if (account.sessionKey !== expectedSession || port.currentSessionKey() !== expectedSession) {
    return 'account-changed';
  }
  const subject: string = account.subjectJwt;
  const tokenUrl: string = origin + '/v1/client/dpop-token';
  let accessToken: string = '';
  try {
    const exchangeProof: string = await port.signRelayPost(tokenUrl);
    if (port.currentSessionKey() !== expectedSession) {
      return 'account-changed';
    }
    if (!jwt(exchangeProof)) {
      return 'exchange-rejected';
    }
    const exchange: RelayRegistrationResponse = await port.postPinned({
      url: tokenUrl,
      headers: { 'content-type': 'application/x-www-form-urlencoded', 'dpop': exchangeProof },
      body: exchangeBody(origin, subject),
    });
    if (port.currentSessionKey() !== expectedSession) {
      return 'account-changed';
    }
    accessToken = parseExchange(exchange);
  } catch (_caught) {
    return 'exchange-rejected';
  }
  if (accessToken.length === 0) {
    return 'exchange-rejected';
  }
  const removalUrl: string = origin + '/v1/mobile/devices/' + deviceId;
  try {
    const proof: string = await port.signRelayDelete(removalUrl, accessToken);
    if (port.currentSessionKey() !== expectedSession) {
      return 'account-changed';
    }
    if (!jwt(proof)) {
      return 'unregistration-rejected';
    }
    const response: RelayRegistrationResponse = await port.deletePinned({
      url: removalUrl,
      headers: { 'authorization': 'DPoP ' + accessToken, 'dpop': proof },
      body: '',
    });
    if (port.currentSessionKey() !== expectedSession) {
      return 'account-changed';
    }
    if (response.status !== 200 || response.body.length > 256) {
      return 'unregistration-rejected';
    }
    const body: Record<string, Object> = JSON.parse(response.body) as Record<string, Object>;
    return body['ok'] === true ? 'unregistered' : 'unregistration-rejected';
  } catch (_caught) {
    return 'unregistration-rejected';
  }
}
