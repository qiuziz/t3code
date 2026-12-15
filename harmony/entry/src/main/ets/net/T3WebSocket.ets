import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { buildQuery, deriveWsBaseUrl, deriveWsPath, parseOrigin } from './UrlUtil';
import { isFramePartPrefix, assembleFrameParts } from './FrameParts';
import {
  ORCHESTRATION_PROTOCOL_VERSION,
  CLIENT_CAPABILITIES_VALUE,
  type WebSocketTicketResult,
} from '../model/Contracts';
import { type PairedEnvironment, type PairingAuth } from '../auth/PairingAuth';
import { type DpopSigner } from '../auth/DpopSigner';
import { RpcClient, type RpcTransport, type RpcControlSender } from '../rpc/RpcClient';
import {
  type RpcFrame,
  type RpcRequestFrame,
  parseRpcFrames,
  encodeRpcRequest,
  encodeRpcPing,
} from '../rpc/RpcFrame';

const PING_INTERVAL_MS: number = 10000;
const PING_TIMEOUT_MS: number = 30000;
/** Mirrors the mobile client's `application-active-long` threshold. */
const LONG_BACKGROUND_MS: number = 10_000;
/** After a long suspension the socket gets one short answer window (official 1.5s). */
const LONG_RESUME_PROBE_MS: number = 1500;
/** A short app switch still probes: a pong should arrive well inside this window. */
const QUICK_RESUME_PROBE_MS: number = 3000;
const FRAME_PARTS_PARAM: string = 'frameParts';
const RECONNECT_LOG_DOMAIN: number = 0x3201;
const RECONNECT_LOG_TAG: string = 'T3Reconnect';
const ORCHESTRATION_PROTOCOL_PARAM: string = 'orchestrationProtocol';
const CLIENT_CAPABILITIES_PARAM: string = 'clientCapabilities';

export interface T3WebSocketOptions {
  env: PairedEnvironment;
  auth: PairingAuth;
  clientSurface?: string;
  clientDeviceType?: string;
  clientOs?: string;
  clientOsMajorVersion?: string;
  clientDeviceModel?: string;
  clientAppVersion?: string;
}

function wsErrorCode(error: BusinessError | undefined): number {
  if (error === undefined || error === null) {
    return 0;
  }
  return typeof error.code === 'number' ? error.code : 0;
}

/** Wire-level counters surfaced while the transport is under verification. */
export class WsDiagnostics {
  static textFrames: number = 0;
  static partFrames: number = 0;
  static binaryFrames: number = 0;
  static maxFrameLength: number = 0;
}

function wsErrorMessage(error: BusinessError | undefined): string {
  if (error === undefined || error === null) {
    return '';
  }
  return typeof error.message === 'string' ? error.message : '';
}

/** Effect rpcSocketUrl: the server serves the RPC socket at `/ws` when the base has no path. */
export function buildRpcWebSocketUrl(
  wsBaseUrl: string,
  ticket: string,
  clientMeta: Record<string, string>,
  dpopProof?: string,
): string {
  const socketUrl: string = `${parseOrigin(wsBaseUrl)}${deriveWsPath(wsBaseUrl).substring(1)}`;
  const params: Record<string, string> = {};
  params['wsTicket'] = ticket;
  params[ORCHESTRATION_PROTOCOL_PARAM] = String(ORCHESTRATION_PROTOCOL_VERSION);
  params[CLIENT_CAPABILITIES_PARAM] = CLIENT_CAPABILITIES_VALUE;
  params[FRAME_PARTS_PARAM] = '1';
  params['connectionMethod'] = 'direct';
  const keys: string[] = Object.keys(clientMeta);
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i];
    params[key] = clientMeta[key];
  }
  if (dpopProof !== undefined && dpopProof.length > 0) {
    params['dpop'] = dpopProof;
  }
  let query: string = buildQuery(params);
  if (query.startsWith('?')) {
    query = query.substring(1);
  }
  return `${socketUrl}?${query}`;
}

/**
 * DPoP `htu`: http(s) scheme, host, path — no query. The server verifies the proof
 * against its own `new URL(request.url).toString()`, so the scheme must be http(s).
 */
export function dpopUpgradeTargetUrl(wsBaseUrl: string): string {
  const origin: string = parseOrigin(wsBaseUrl);
  const httpOrigin: string = origin.toLowerCase().startsWith('wss://')
    ? `https://${origin.substring(6)}`
    : `http://${origin.substring(5)}`;
  return `${httpOrigin}${deriveWsPath(wsBaseUrl).substring(1)}`;
}

class T3WebSocketTransport implements RpcTransport, RpcControlSender {
  private socket: webSocket.WebSocket | null = null;
  private frameHandler: ((frame: RpcFrame) => void) | null = null;
  private closeHandler: (() => void) | null = null;
  private readonly partBuffer: string[] = [];

  bindSocket(ws: webSocket.WebSocket): void {
    this.socket = ws;
  }

  /** Drops a half-received frame so it cannot prefix the next connection's first frame. */
  resetPartBuffer(): void {
    this.partBuffer.length = 0;
  }

  send(frame: RpcRequestFrame): void {
    const text: string = encodeRpcRequest(frame.id, frame.tag, frame.payload);
    this.sendRaw(text);
  }

  sendControl(text: string): void {
    this.sendRaw(text);
  }

  private sendRaw(text: string): void {
    const ws: webSocket.WebSocket | null = this.socket;
    if (ws === null) {
      return;
    }
    try {
      ws.send(text, (err: BusinessError) => {
        if (err !== undefined && err !== null && wsErrorCode(err) !== 0) {
          // Surfaced via the socket error / close handlers.
        }
      });
    } catch (_caught) {
      // Ignore: a send that fails after the socket is gone is not actionable.
    }
  }

  onFrame(handler: (frame: RpcFrame) => void): void {
    this.frameHandler = handler;
  }

  onClose(handler: () => void): void {
    this.closeHandler = handler;
  }

  /** Server frames are JSON text or `\\u001e`-prefixed frame parts. */
  deliverText(text: string): void {
    const handler: ((frame: RpcFrame) => void) | null = this.frameHandler;
    if (handler === null) {
      return;
    }
    if (isFramePartPrefix(text)) {
      this.partBuffer.push(text);
      return;
    }
    let payload: string = text;
    if (this.partBuffer.length > 0) {
      const merged: string[] = [];
      for (let i = 0; i < this.partBuffer.length; i++) {
        merged.push(this.partBuffer[i]);
      }
      merged.push(text);
      payload = assembleFrameParts(merged);
      this.partBuffer.length = 0;
    }
    // Shim: if the assembler keeps record separators, drop them; a raw 0x1E never
    // appears inside JSON text (JSON.stringify escapes it), so this is lossless.
    const frames: RpcFrame[] = parseRpcFrames(
      payload.indexOf('\u001e') >= 0 ? payload.split('\u001e').join('') : payload,
    );
    for (let i = 0; i < frames.length; i++) {
      handler(frames[i]);
    }
  }

  notifyClosed(): void {
    const handler: (() => void) | null = this.closeHandler;
    if (handler !== null) {
      handler();
    }
  }

  close(): void {
    const ws: webSocket.WebSocket | null = this.socket;
    this.socket = null;
    if (ws === null) {
      return;
    }
    try {
      ws.close((err: BusinessError) => {
        if (err === undefined || err === null) {
          return;
        }
      });
    } catch (_caught) {
      // Ignore teardown failures.
    }
  }
}

export class T3WebSocket {
  private readonly options: T3WebSocketOptions;
  private readonly transport: T3WebSocketTransport;
  readonly client: RpcClient;
  private socket: webSocket.WebSocket | null = null;
  private readonly closeHandlers: Array<() => void> = [];
  private lastFrameAtMs: number = 0;
  private pingTimer: number = -1;
  private watchdogTimer: number = -1;
  private probeTimer: number = -1;
  private connectResolve: (() => void) | null = null;
  private connectReject: ((reason: Error) => void) | null = null;
  private disposed: boolean = false;
  private lostNotified: boolean = false;
  private connectStartedAtMs: number = 0;
  private openedAtMs: number = 0;
  private frameCount: number = 0;

  constructor(options: T3WebSocketOptions) {
    this.options = options;
    this.transport = new T3WebSocketTransport();
    this.client = new RpcClient(this.transport);
    this.client.attachControlSender(this.transport);
  }

  onClose(handler: () => void): void {
    this.closeHandlers.push(handler);
  }

  async connect(): Promise<void> {
    this.connectStartedAtMs = Date.now();
    this.openedAtMs = 0;
    this.frameCount = 0;
    this.stopHeartbeat();
    this.closeSocket();
    // A half-received frame from a previous connection must never prefix this one.
    this.transport.resetPartBuffer();
    const env = this.options.env;
    const issued: WebSocketTicketResult = await this.options.auth.issueWebSocketTicket(env);
    let dpopProof: string | undefined = undefined;
    const dpop: DpopSigner | undefined = env.dpop;
    if (dpop !== undefined) {
      dpopProof = await dpop.createProof({
        method: 'GET',
        url: dpopUpgradeTargetUrl(env.wsBaseUrl),
        accessToken: issued.ticket,
      });
    }
    const wsBaseUrl: string =
      env.wsBaseUrl.length > 0 ? env.wsBaseUrl : deriveWsBaseUrl(env.httpBaseUrl);
    const clientMeta: Record<string, string> = {};
    clientMeta['clientSurface'] = this.options.clientSurface ?? 'mobile';
    clientMeta['clientDeviceType'] = this.options.clientDeviceType ?? 'phone';
    clientMeta['clientOs'] = this.options.clientOs ?? 'HarmonyOS';
    clientMeta['clientOsMajorVersion'] = this.options.clientOsMajorVersion ?? '12';
    clientMeta['clientDeviceModel'] = this.options.clientDeviceModel ?? 'HarmonyOS Device';
    clientMeta['clientAppVersion'] = this.options.clientAppVersion ?? '1.0.0';
    const url: string = buildRpcWebSocketUrl(wsBaseUrl, issued.ticket, clientMeta, dpopProof);
    if (this.disposed) {
      throw new Error('Connection cancelled');
    }
    const openTimeout: number = setTimeout(() => {
      this.failConnect('WebSocket connection timed out');
    }, PING_TIMEOUT_MS);
    return new Promise<void>((resolve, reject) => {
      this.connectResolve = resolve;
      this.connectReject = reject;
      let ws: webSocket.WebSocket;
      try {
        ws = webSocket.createWebSocket();
      } catch (caught) {
        this.failConnect(`Failed to create WebSocket: ${caught}`);
        return;
      }
      this.socket = ws;
      this.lostNotified = false;
      this.transport.bindSocket(ws);

      ws.on('open', () => {
        if (this.socket !== ws) {
          return;
        }
        this.lastFrameAtMs = Date.now();
        this.openedAtMs = this.lastFrameAtMs;
        hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG, 'ws open env=%{public}s connectMs=%{public}d',
          this.options.env.environmentId.substring(0, 8), this.openedAtMs - this.connectStartedAtMs);
        this.startHeartbeat();
        const resolveConnect: (() => void) | null = this.connectResolve;
        if (resolveConnect !== null) {
          this.connectResolve = null;
          this.connectReject = null;
          resolveConnect();
        }
      });

      ws.on('message', (err: BusinessError, value: string | ArrayBuffer) => {
        if (this.socket !== ws) {
          return;
        }
        if (err !== undefined && err !== null && wsErrorCode(err) !== 0) {
          return;
        }
        // The server splits large frames; HarmonyOS hands those parts back as ArrayBuffer,
        // so both shapes must reach the assembler or whole snapshots are lost.
        let text: string = '';
        if (typeof value === 'string') {
          WsDiagnostics.textFrames = WsDiagnostics.textFrames + 1;
          text = value;
        } else if (value instanceof ArrayBuffer) {
          WsDiagnostics.binaryFrames = WsDiagnostics.binaryFrames + 1;
          const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
          const bytes: Uint8Array = new Uint8Array(value);
          text = decoder.decodeWithStream(bytes, { stream: false });
        } else {
          return;
        }
        if (text.length > WsDiagnostics.maxFrameLength) {
          WsDiagnostics.maxFrameLength = text.length;
        }
        if (text.startsWith('\u001e')) {
          WsDiagnostics.partFrames = WsDiagnostics.partFrames + 1;
        }
        this.lastFrameAtMs = Date.now();
        this.frameCount += 1;
        this.transport.deliverText(text);
      });

      ws.on('error', (err: BusinessError) => {
        if (this.socket !== ws) {
          return;
        }
        const detail: string = wsErrorMessage(err);
        const code: number = wsErrorCode(err);
        this.notifyLost('error:' + code + ':' + detail);
        this.failConnect(detail.length > 0 ? detail : `WebSocket error (${code})`);
      });

      ws.on('close', (err: BusinessError, value: webSocket.CloseResult) => {
        if (this.socket !== ws) {
          return;
        }
        this.socket = null;
        const code: number =
          value !== undefined && value !== null && typeof value.code === 'number' ? value.code : 0;
        const reason: string = value !== undefined && value !== null && typeof value.reason === 'string'
          ? value.reason
          : `code=${code}`;
        this.notifyLost('close:' + code + ':' + reason);
        this.failConnect(`Connection closed: ${reason}`);
      });

      try {
        ws.connect(url, (err: BusinessError) => {
          if (this.socket !== ws) {
            return;
          }
          if (err === undefined || err === null) {
            return;
          }
          const detail: string = wsErrorMessage(err);
          const code: number = wsErrorCode(err);
          if (code !== 0) {
            this.failConnect(detail.length > 0 ? detail : `Connect failed (${code})`);
          }
        });
      } catch (caught) {
        this.failConnect(`Connect failed: ${caught}`);
      }
    }).finally(() => {
      clearTimeout(openTimeout);
    });
  }

  close(): void {
    if (!this.lostNotified) {
      hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG,
        'ws closed by app env=%{public}s ageMs=%{public}d frames=%{public}d',
        this.options.env.environmentId.substring(0, 8),
        this.openedAtMs > 0 ? Date.now() - this.openedAtMs : -1, this.frameCount);
    }
    this.disposed = true;
    this.failConnect('Connection cancelled');
    this.stopHeartbeat();
    this.lostNotified = true;
    this.transport.notifyClosed();
    this.closeSocket();
    // A half-received frame from the old connection must not be prefixed to the next one.
    this.transport.resetPartBuffer();
  }

  /**
   * Returning from the background never trusts a suspended socket: a long suspension
   * gets the official 1.5s answer window, a short one a 3s pong probe. Frames that
   * queued while the app was suspended drain first, so a live socket answers before
   * the probe declares it lost; a dead one is replaced without waiting the 15s watchdog.
   */
  resumeFromBackground(backgroundedMs: number): void {
    if (this.socket === null || this.connectResolve !== null || this.lostNotified) {
      return;
    }
    const staleMs: number = Date.now() - this.lastFrameAtMs;
    const longResume: boolean = backgroundedMs >= LONG_BACKGROUND_MS || staleMs > PING_TIMEOUT_MS;
    this.armProbe(longResume ? LONG_RESUME_PROBE_MS : QUICK_RESUME_PROBE_MS);
  }

  private armProbe(timeoutMs: number): void {
    this.clearProbe();
    const probedAtMs: number = this.lastFrameAtMs;
    this.transport.sendControl(encodeRpcPing());
    this.probeTimer = setTimeout(() => {
      this.probeTimer = -1;
      if (this.socket === null || this.lostNotified) {
        return;
      }
      if (this.lastFrameAtMs > probedAtMs) {
        return;
      }
      this.notifyLost('probe');
      this.closeSocket();
    }, timeoutMs);
  }

  private clearProbe(): void {
    if (this.probeTimer >= 0) {
      clearTimeout(this.probeTimer);
      this.probeTimer = -1;
    }
  }

  private failConnect(message: string): void {
    const rejectConnect: ((reason: Error) => void) | null = this.connectReject;
    if (rejectConnect !== null) {
      this.connectReject = null;
      this.connectResolve = null;
      rejectConnect(new Error(message));
    }
  }

  /** Notifies once per socket: the RPC client rejects pending work, W4 sees the close. */
  private notifyLost(reason: string): void {
    if (this.lostNotified) {
      return;
    }
    this.lostNotified = true;
    const nowMs: number = Date.now();
    hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG,
      'ws lost env=%{public}s reason=%{public}s ageMs=%{public}d sinceFrameMs=%{public}d frames=%{public}d',
      this.options.env.environmentId.substring(0, 8), reason,
      this.openedAtMs > 0 ? nowMs - this.openedAtMs : -1, nowMs - this.lastFrameAtMs, this.frameCount);
    this.stopHeartbeat();
    this.transport.notifyClosed();
    for (let i = 0; i < this.closeHandlers.length; i++) {
      try {
        this.closeHandlers[i]();
      } catch (_caught) {
        // UI callbacks must not crash the connection.
      }
    }
  }

  private closeSocket(): void {
    this.socket = null;
    this.transport.close();
  }

  private startHeartbeat(): void {
    this.stopHeartbeat();
    this.lastFrameAtMs = Date.now();
    this.pingTimer = setInterval(() => {
      this.transport.sendControl(encodeRpcPing());
    }, PING_INTERVAL_MS);
    this.watchdogTimer = setInterval(() => {
      if (Date.now() - this.lastFrameAtMs > PING_TIMEOUT_MS) {
        this.notifyLost('watchdog');
        this.closeSocket();
      }
    }, 1000);
  }

  private stopHeartbeat(): void {
    this.clearProbe();
    if (this.pingTimer >= 0) {
      clearInterval(this.pingTimer);
      this.pingTimer = -1;
    }
    if (this.watchdogTimer >= 0) {
      clearInterval(this.watchdogTimer);
      this.watchdogTimer = -1;
    }
  }
}
