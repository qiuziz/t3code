const PAIRING_TOKEN_PARAM: string = 'token';
const SUPPORTED_SCHEMES: string[] = ['http:', 'https:', 'ws:', 'wss:'];

function schemeSupported(scheme: string): boolean {
  for (let index: number = 0; index < SUPPORTED_SCHEMES.length; index++) {
    if (SUPPORTED_SCHEMES[index] === scheme) {
      return true;
    }
  }
  return false;
}

function readHashToken(hash: string): string {
  if (!hash.startsWith('#')) {
    return '';
  }
  const hashBody: string = hash.length > 1 ? hash.substring(1) : '';
  return readSearchToken('?' + hashBody);
}

function readSearchToken(query: string): string {
  if (!query.startsWith('?')) {
    return '';
  }
  const body: string = query.length > 1 ? query.substring(1) : '';
  if (body.length === 0) {
    return '';
  }
  const segments: string[] = body.split('&');
  for (let index: number = 0; index < segments.length; index++) {
    const segment: string = segments[index];
    const equalsAt: number = segment.indexOf('=');
    if (equalsAt <= 0) {
      continue;
    }
    const name: string = segment.substring(0, equalsAt);
    if (name !== PAIRING_TOKEN_PARAM) {
      continue;
    }
    const value: string = segment.substring(equalsAt + 1);
    const trimmed: string = decodeURIComponent(value).trim();
    return trimmed.length > 0 ? trimmed : '';
  }
  return '';
}

/** Origin only: scheme + host + port, path forced to `/`, no query or hash. */
export function parseOrigin(raw: string): string {
  let trimmed: string = raw.trim();
  if (trimmed.length === 0) {
    throw new Error('Backend URL is missing');
  }
  while (trimmed.startsWith('/')) {
    trimmed = trimmed.substring(1);
  }
  const hasScheme: boolean = /^[a-zA-Z][a-zA-Z\d+\-.]*:\/\//.test(trimmed);
  const normalizedInput: string = hasScheme ? trimmed : `https://${trimmed}`;
  const match: RegExpMatchArray | null =
    normalizedInput.match(/^([a-zA-Z][a-zA-Z\d+\-.]*):\/\/([^/?#]+)(.*)$/);
  if (match === null) {
    throw new Error('Backend URL is invalid');
  }
  const scheme: string = match[1].toLowerCase() + ':';
  if (!schemeSupported(scheme)) {
    throw new Error('Backend URL protocol is invalid');
  }
  const hostPort: string = match[2];
  return `${scheme}//${hostPort}/`;
}

export function parsePairingCredential(raw: string): string {
  const trimmed: string = raw.trim();
  if (trimmed.length === 0) {
    throw new Error('Pairing URL is missing');
  }
  // Scheme-less input is accepted: the same normalization `parseOrigin` applies.
  const normalized: string = /^[a-zA-Z][a-zA-Z\d+\-.]*:\/\//.test(trimmed)
    ? trimmed
    : `https://${trimmed}`;
  const match: RegExpMatchArray | null =
    normalized.match(/^([a-zA-Z][a-zA-Z\d+\-.]*):\/\/[^?#]*(\?[^#]*)?(#.*)?$/);
  if (match === null) {
    throw new Error('Pairing URL is invalid');
  }
  const query: string = match[2] !== undefined ? match[2] : '';
  const hash: string = match[3] !== undefined ? match[3] : '';
  const fromHash: string = readHashToken(hash);
  if (fromHash.length > 0) {
    return fromHash;
  }
  const fromSearch: string = readSearchToken(query);
  if (fromSearch.length > 0) {
    return fromSearch;
  }
  throw new Error('Pairing URL is missing token');
}

export function deriveWsBaseUrl(httpBase: string): string {
  const origin: string = parseOrigin(httpBase);
  if (origin.toLowerCase().startsWith('https://')) {
    return `wss://${origin.substring(8)}`;
  }
  if (origin.toLowerCase().startsWith('http://')) {
    return `ws://${origin.substring(7)}`;
  }
  throw new Error('Backend URL protocol is invalid');
}

/** T3 server exposes the RPC socket at `/ws` when the HTTP base has an empty path. */
export function deriveWsPath(wsBaseUrl: string): string {
  const trimmed: string = wsBaseUrl.trim();
  const match: RegExpMatchArray | null =
    trimmed.match(/^(ws|wss):\/\/[^/?#]*(\/[^?#]*)?(\?.*)?$/i);
  if (match === null) {
    return '/ws';
  }
  const path: string = match[2] !== undefined ? match[2] : '';
  if (path.length === 0 || path === '/') {
    return '/ws';
  }
  return '/ws';
}

export function buildQuery(params: Record<string, string>): string {
  const keys: string[] = Object.keys(params);
  if (keys.length === 0) {
    return '';
  }
  const segments: string[] = [];
  for (let index: number = 0; index < keys.length; index++) {
    const key: string = keys[index];
    const value: string = params[key];
    segments.push(`${encodeURIComponent(key)}=${encodeURIComponent(value)}`);
  }
  return `?${segments.join('&')}`;
}

/** RFC 9449 htu: strip query and fragment; path and host are kept. */
export function stripQueryAndHash(url: string): string {
  const match: RegExpMatchArray | null = url.match(/^([^?#]*)/);
  if (match === null) {
    return url;
  }
  return match[1];
}

