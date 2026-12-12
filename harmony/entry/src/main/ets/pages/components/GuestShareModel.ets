export interface GuestShareSessionWire {
  authenticated?: boolean;
  permissions?: string[];
  scopes?: string[];
}

export interface GuestShareConnectWire {
  linked?: boolean;
  managedTunnelActive?: boolean;
  linkRevoked?: boolean;
  tunnelHostname?: string;
}

export interface GuestShareMessageWire { status?: string; }

export interface GuestShareStateWire {
  expiresAt?: string;
  host?: string;
  messages?: GuestShareMessageWire[];
}

export interface GuestShareResultWire {
  url?: string;
  share?: GuestShareStateWire;
}

export interface GuestShareReview {
  hostname: string;
  active: boolean;
  pending: boolean;
}

export function guestShareCanManage(session: GuestShareSessionWire): boolean {
  if (session.authenticated !== true) return false;
  // Resolved permissions take precedence, including an authoritative empty list.
  const granted: string[] | undefined = session.permissions === undefined ? session.scopes : session.permissions;
  return Array.isArray(granted) && granted.includes('access:write') && granted.includes('orchestration:read');
}

export function guestShareTunnel(conn: GuestShareConnectWire): string {
  const name: string = typeof conn.tunnelHostname === 'string' ? conn.tunnelHostname : '';
  return conn.linked === true && conn.managedTunnelActive === true && conn.linkRevoked !== true &&
    name.length <= 253 && /^(?:[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?\.)+[A-Za-z][A-Za-z0-9-]{1,62}$/.test(name)
    ? name.toLowerCase() : '';
}

// Keep only status/expiry in the client-side review. Never retain guest proposals or attachments.
export function guestShareReviewState(raw: GuestShareStateWire | undefined | null): GuestShareStateWire | null {
  if (raw === undefined || raw === null) return null;
  const out: GuestShareStateWire = {};
  if (typeof raw.expiresAt === 'string') out.expiresAt = raw.expiresAt;
  if (Array.isArray(raw.messages)) {
    const pending: boolean = raw.messages.some((row: GuestShareMessageWire): boolean =>
      row === null || row === undefined || row.status === 'pending' || typeof row.status !== 'string');
    out.messages = pending ? [{ status: 'pending' }] : [];
  }
  return out;
}

export function guestShareReview(
  hostname: string, share: GuestShareStateWire | null, nowMs: number,
): GuestShareReview {
  let active: boolean = false;
  let pending: boolean = false;
  if (share !== null) {
    const expiry: number = typeof share.expiresAt === 'string' ? Date.parse(share.expiresAt) : NaN;
    active = !Number.isFinite(expiry) || expiry > nowMs;
    // A malformed known share is not an invitation to implicitly replace it.
    const messages: GuestShareMessageWire[] | undefined = share.messages;
    pending = !Array.isArray(messages) || messages.some((row: GuestShareMessageWire): boolean =>
      row === null || row === undefined || row.status === 'pending' || typeof row.status !== 'string');
  }
  return { hostname: hostname, active: active, pending: pending };
}

export function validateGuestInvite(result: GuestShareResultWire, hostname: string, nowMs: number): string {
  if (result.share === undefined || result.share === null || result.share.host !== hostname ||
    typeof result.share.expiresAt !== 'string') return '';
  const expiration: number = Date.parse(result.share.expiresAt);
  if (!Number.isFinite(expiration) || expiration <= nowMs || expiration > nowMs + 24 * 60 * 60 * 1000 + 300000) return '';
  const url: string = typeof result.url === 'string' ? result.url : '';
  const prefix: string = 'https://' + hostname + '/guest#';
  if (hostname.length === 0 || !url.startsWith(prefix)) return '';
  return /^[A-Za-z0-9_-]{16,1024}\.[A-Za-z0-9_-]{16,256}$/.test(url.substring(prefix.length)) ? url : '';
}
