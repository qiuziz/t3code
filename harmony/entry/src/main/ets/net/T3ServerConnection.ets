import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';

export type T3ConnectionPhase = 'idle' | 'connecting' | 'connected' | 'failed';

/** Matches ORCHESTRATION_PROTOCOL_VERSION in packages/contracts; the server rejects other versions. */
const ORCHESTRATION_PROTOCOL_QUERY = 'orchestrationProtocol=2';

export interface T3ConnectionSnapshot {
  phase: T3ConnectionPhase;
  errorMessage: string;
  wsUrl: string;
}

/**
 * HarmonyOS webSocket callbacks deliver `undefined` for the error argument on success,
 * so every callback parameter has to be probed before its fields are read.
 */
function errorCodeOf(error: BusinessError | undefined): number {
  if (error === undefined || error === null) {
    return 0;
  }
  return typeof error.code === 'number' ? error.code : 0;
}

function errorMessageOf(error: BusinessError | undefined): string {
  if (error === undefined || error === null) {
    return '';
  }
  return typeof error.message === 'string' ? error.message : '';
}

function errorMessageFromCaught(caught: Object): string {
  if (caught instanceof Error) {
    return caught.message;
  }
  return `${caught}`;
}

function normalizeHttpBase(raw: string): string {
  let trimmed = raw.trim();
  if (trimmed.length === 0) {
    throw new Error('请输入 Server URL');
  }
  if (!trimmed.includes('://')) {
    trimmed = `http://${trimmed}`;
  }
  const lower = trimmed.toLowerCase();
  if (lower.startsWith('ws://')) {
    trimmed = `http://${trimmed.substring(5)}`;
  } else if (lower.startsWith('wss://')) {
    trimmed = `https://${trimmed.substring(6)}`;
  }
  const lowerTrimmed = trimmed.toLowerCase();
  if (!lowerTrimmed.startsWith('http://') && !lowerTrimmed.startsWith('https://')) {
    throw new Error('仅支持 http/https');
  }
  const hostMatch = trimmed.match(/^(https?:\/\/[^/]+)/i);
  if (hostMatch === null) {
    throw new Error('URL 格式无效');
  }
  return `${hostMatch[1]}/`;
}

export function deriveWsUrlFromHttpBase(httpBase: string): string {
  const base = normalizeHttpBase(httpBase);
  if (base.toLowerCase().startsWith('https://')) {
    const host = base.substring(8).replace(/\/$/, '');
    return `wss://${host}/ws?${ORCHESTRATION_PROTOCOL_QUERY}`;
  }
  const host = base.substring(7).replace(/\/$/, '');
  return `ws://${host}/ws?${ORCHESTRATION_PROTOCOL_QUERY}`;
}

export class T3ServerConnection {
  private socket: webSocket.WebSocket | null = null;
  private onUpdate: (snapshot: T3ConnectionSnapshot) => void;
  private wsUrl: string = '';

  constructor(onUpdate: (snapshot: T3ConnectionSnapshot) => void) {
    this.onUpdate = onUpdate;
  }

  private emit(phase: T3ConnectionPhase, errorMessage: string): void {
    try {
      this.onUpdate({ phase: phase, errorMessage: errorMessage, wsUrl: this.wsUrl });
    } catch (_caught) {
      // A UI state failure must never take the process down.
    }
  }

  connect(httpBaseInput: string): void {
    this.disconnect();
    try {
      this.wsUrl = deriveWsUrlFromHttpBase(httpBaseInput);
    } catch (caught) {
      this.wsUrl = '';
      this.emit('failed', errorMessageFromCaught(caught as Object));
      return;
    }

    this.emit('connecting', '');
    let ws: webSocket.WebSocket;
    try {
      ws = webSocket.createWebSocket();
    } catch (caught) {
      this.emit('failed', `创建 WebSocket 失败：${errorMessageFromCaught(caught as Object)}`);
      return;
    }
    this.socket = ws;

    ws.on('open', () => {
      if (this.socket !== ws) {
        return;
      }
      this.emit('connected', '');
    });

    ws.on('error', (err: BusinessError) => {
      if (this.socket !== ws) {
        return;
      }
      const detail = errorMessageOf(err);
      const code = errorCodeOf(err);
      const hint = code === 200 ? '（服务可达但握手被拒：M1 尚未实现 token/wsTicket 认证）' : '';
      this.emit('failed', detail.length > 0 ? `${detail}（错误码 ${code}）${hint}` : `WebSocket 错误（错误码 ${code}）${hint}`);
    });

    ws.on('close', (err: BusinessError, value: webSocket.CloseResult) => {
      if (this.socket !== ws) {
        return;
      }
      const closeCode = value !== undefined && value !== null && typeof value.code === 'number' ? value.code : 0;
      const closeReason = value !== undefined && value !== null && typeof value.reason === 'string' ? value.reason : '';
      const errCode = errorCodeOf(err);
      if (closeCode === 1000 && errCode === 0) {
        this.emit('idle', '');
        return;
      }
      const detail = closeReason.length > 0 ? closeReason : `code=${closeCode === 0 ? errCode : closeCode}`;
      this.emit('failed', `连接关闭：${detail}`);
    });

    try {
      ws.connect(this.wsUrl, (err: BusinessError) => {
        if (this.socket !== ws) {
          return;
        }
        if (err === undefined || err === null) {
          return;
        }
        const code = errorCodeOf(err);
        if (code !== 0) {
          const detail = errorMessageOf(err);
          this.emit('failed', detail.length > 0 ? detail : `连接失败（错误码 ${code}）`);
        }
      });
    } catch (caught) {
      this.emit('failed', `连接失败：${errorMessageFromCaught(caught as Object)}`);
    }
  }

  disconnect(): void {
    const ws = this.socket;
    this.socket = null;
    if (ws === null) {
      return;
    }
    try {
      ws.close((err: BusinessError) => {
        if (err === undefined || err === null) {
          return;
        }
        // Close failures during teardown are not actionable.
      });
    } catch (_caught) {
      // Ignore teardown failures.
    }
  }
}
