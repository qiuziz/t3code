/** Original RN Home's opt-in replacement for one existing shell GET. Native only. */
import { util } from '@kit.ArkTS';
import { systemDateTime } from '@kit.BasicServicesKit';
import { rcp } from '@kit.RemoteCommunicationKit';
import { RendererBoundedShellReply } from './RendererBoundedShellReply';

const FETCH_WINDOW_MS: number = 6500;
const SHELL_ROUTE: string = '/api/orchestration/shell?omitIdleSubagents=1&omitOlderSettled=1';
const TOKEN: RegExp = /^[A-Za-z0-9._~+\/-]{1,4096}={0,2}$/;
const OWNER: RegExp = /^[A-Za-z0-9_:.~-]{1,160}$/;

export interface RendererShellSourceRequest {
  /** Existing paired binding, never a user-entered URL supplied by RN. */
  environmentId: string;
  pairedHttpBaseUrl: string;
  requestedUrl: string;
  scheme: string;
  accessToken: string;
}

export interface RendererVerifiedShellReceipt {
  readonly kind: 'verified-original-shell';
  readonly environmentId: string;
  readonly snapshot: Object;
}

function failure(): Error { return new Error('Original renderer shell source unavailable'); }

function uptime(): number {
  const value: number = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, false);
  if (!Number.isSafeInteger(value) || value < 0 || value > Number.MAX_SAFE_INTEGER - FETCH_WINDOW_MS) {
    throw failure();
  }
  return value;
}

/** Match the exact existing shell target and normalize only the default HTTPS port. */
export function rendererStrictShellTarget(base: string, requested: string): string | null {
  if (typeof base !== 'string' || typeof requested !== 'string' || base.length > 256 ||
    /[\u0000-\u0020\u007f]/.test(base) || /[\u0000-\u0020\u007f]/.test(requested)) return null;
  // LAN desktop pairings use plain http (e.g. http://10.x.x.x:3774); keep the paired scheme.
  const parsed = /^(https?):\/\/([a-z0-9.-]+)(?::([1-9][0-9]{0,4}))?\/?$/.exec(base);
  if (parsed === null || parsed[0] !== base) return null;
  const scheme: string = parsed[1];
  const host: string = parsed[2];
  const labels: string[] = host.split('.');
  for (let i = 0; i < labels.length; i++) {
    if (!/^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(labels[i])) return null;
  }
  // Match WHATWG's numeric-ending distinction, including hexadecimal spellings.
  const last: string = labels[labels.length - 1];
  if (/^(?:[0-9]+|0x[0-9a-f]*)$/.test(last)) {
    if (labels.length !== 4) return null;
    for (let i = 0; i < labels.length; i++) {
      if (!/^(?:0|[1-9][0-9]{0,2})$/.test(labels[i]) || Number(labels[i]) > 255) return null;
    }
  }
  const originalPort: string | undefined = parsed[3];
  if (originalPort !== undefined && Number(originalPort) > 65535) return null;
  const statedOrigin: string = originalPort === undefined ? scheme + '://' + host : scheme + '://' + host + ':' + originalPort;
  if (requested !== statedOrigin + SHELL_ROUTE) return null;
  const defaultPort: string = scheme === 'https' ? '443' : '80';
  return originalPort === defaultPort ? scheme + '://' + host + SHELL_ROUTE : requested;
}

/** One configured fetch per native owner lifetime, even when the result cannot be verified. */
export class HarmonyRendererShellRcp {
  private attempted: boolean = false;

  async read(source: RendererShellSourceRequest, current: () => boolean): Promise<RendererVerifiedShellReceipt | null> {
    if (this.attempted) return null;
    this.attempted = true;
    let target: string | null = null;
    let begun: number;
    try {
      if (current() !== true || typeof source.environmentId !== 'string' ||
        source.environmentId.match(OWNER)?.[0] !== source.environmentId || source.environmentId === '.' ||
        source.environmentId === '..' || typeof source.scheme !== 'string' || source.scheme.toLowerCase() !== 'bearer' ||
        typeof source.accessToken !== 'string' || source.accessToken.match(TOKEN)?.[0] !== source.accessToken) return null;
      target = rendererStrictShellTarget(source.pairedHttpBaseUrl, source.requestedUrl);
      if (target === null) return null;
      begun = uptime();
    } catch (_error) { return null; }

    let previousTick: number = begun;
    const beforeDeadline = (): boolean => {
      const now: number = uptime();
      if (now < previousTick || now - begun >= FETCH_WINDOW_MS) return false;
      previousTick = now;
      return current() === true;
    };
    let session: rcp.Session | undefined;
    let request: rcp.Request | undefined;
    let watchdog: number | undefined;
    let poll: number | undefined;
    let interrupt: ((error: Error) => void) | undefined;
    let retained: Uint8Array | undefined;
    let accepted: RendererVerifiedShellReceipt | null = null;
    const receiver = new RendererBoundedShellReply(beforeDeadline, (): void => {
      if (session !== undefined && request !== undefined) {
        try { session.cancel(request); } catch (_error) { /* Still fail closed, never retry. */ }
      }
      interrupt?.(failure());
    });

    try {
      const headers: rcp.RequestHeaders = { 'accept': 'application/json',
        'accept-encoding': 'identity', 'cache-control': 'no-store' };
      headers['x-t3-orchestration-protocol'] = '2';
      headers['authorization'] = 'Bearer ' + source.accessToken;
      const cfg: rcp.Configuration = {
        proxy: 'no-proxy',
        security: { remoteValidation: 'system' },
        transfer: { autoRedirect: false, assumesHTTP3Capable: false,
          timeout: { connectMs: 2500, transferMs: 5500 } },
        tracing: { verbose: false, collectTimeInfo: false, httpEventsHandler: {
          onHeaderReceive: (fields: rcp.ResponseHeaders): void => receiver.receiveHeaders(fields),
          onDataReceive: (bytes: ArrayBuffer): number => receiver.receiveData(bytes),
        } },
      };
      const outgoing: rcp.Request = new rcp.Request(target, 'GET', headers);
      // Inspect the native parser's output before creating a session or handing it the request.
      if (outgoing.url.href !== target || !receiver.permitted()) throw failure();
      const active: rcp.Session = rcp.createSession({ requestConfiguration: cfg });
      session = active;
      request = outgoing;
      poll = setInterval((): void => { receiver.permitted(); }, 60);
      const result: rcp.Response = await new Promise<rcp.Response>((resolve, reject): void => {
        if (outgoing.url.href !== target || !receiver.permitted()) { reject(failure()); return; }
        interrupt = (error: Error): void => { reject(error); };
        watchdog = setTimeout((): void => { receiver.abort(); reject(failure()); }, FETCH_WINDOW_MS);
        active.fetch(outgoing).then(resolve, (_error: Object): void => { reject(failure()); });
      });
      // Only the native effective URL proves the final destination. Request.url is only an additional check.
      if (result.effectiveUrl?.href !== target || result.request.url.href !== target || !beforeDeadline()) {
        throw failure();
      }
      retained = receiver.finish(result.statusCode, result.headers, result.body !== undefined);
      const text: string = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(retained);
      const snapshot: Object = JSON.parse(text) as Object;
      if (typeof snapshot !== 'object' || snapshot === null || Array.isArray(snapshot) ||
        JSON.stringify(snapshot).includes(source.accessToken) || !beforeDeadline()) throw failure();
      accepted = { kind: 'verified-original-shell', environmentId: source.environmentId, snapshot: snapshot };
    } catch (_error) {
      accepted = null;
    } finally {
      if (watchdog !== undefined) clearTimeout(watchdog);
      if (poll !== undefined) clearInterval(poll);
      interrupt = undefined;
      retained?.fill(0);
      receiver.abort();
      if (session !== undefined) {
        try { session.close(); } catch (_error) { accepted = null; }
      }
    }
    try { return accepted !== null && beforeDeadline() ? accepted : null; }
    catch (_error) { return null; }
  }
}
