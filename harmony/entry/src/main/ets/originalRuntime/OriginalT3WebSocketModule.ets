import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';
import { webSocket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN = 0x0000;
const LOG_TAG = 'T3WebSocket';

interface OpenEventPayload {
  id: number;
}

interface TextMessagePayload {
  id: number;
  text: string;
}

interface BinaryMessagePayload {
  id: number;
  base64: string;
}

interface ErrorEventPayload {
  id: number;
  message: string;
}

interface CloseEventPayload {
  id: number;
  code: number;
  reason: string;
  wasClean: boolean;
}

class SocketEntry {
  readonly id: number;
  readonly ws: webSocket.WebSocket;
  closed: boolean = false;

  constructor(id: number, ws: webSocket.WebSocket) {
    this.id = id;
    this.ws = ws;
  }
}

class OriginalT3WebSocketModule extends UITurboModule {
  private readonly sockets: Map<number, SocketEntry> = new Map<number, SocketEntry>();
  private nextId: number = 1;
  private readonly base64Helper: util.Base64Helper = new util.Base64Helper();

  constructor(ctx: UITurboModuleContext) {
    super(ctx);
  }

  private emit(name: string, payload: Object): void {
    try {
      this.ctx.rnInstance.emitDeviceEvent(`T3WebSocket::${name}`, payload);
    } catch (_e) {}
  }

  connect(url: string, protocols: Array<string>): number {
    const id: number = this.nextId++;
    const ws: webSocket.WebSocket = webSocket.createWebSocket();
    const entry = new SocketEntry(id, ws);
    this.sockets.set(id, entry);

    ws.on('open', (_err: BusinessError, _value: Object): void => {
      if (entry.closed) { return; }
      hilog.info(LOG_DOMAIN, LOG_TAG, 'open id=%{public}d', id);
      const payload: OpenEventPayload = { id: id };
      this.emit('open', payload);
    });

    ws.on('message', (err: BusinessError, value: string | ArrayBuffer): void => {
      if (entry.closed) { return; }
      if (err) {
        const errPayload: ErrorEventPayload = { id: id, message: err.message ?? String(err.code) };
        this.emit('error', errPayload);
        return;
      }
      if (typeof value === 'string') {
        const msgPayload: TextMessagePayload = { id: id, text: value };
        this.emit('message', msgPayload);
      } else if (value instanceof ArrayBuffer) {
        const b64: string = this.base64Helper.encodeToStringSync(new Uint8Array(value));
        const binPayload: BinaryMessagePayload = { id: id, base64: b64 };
        this.emit('message', binPayload);
      }
    });

    ws.on('error', (err: BusinessError): void => {
      if (entry.closed) { return; }
      const msg: string = err ? `${err.code}: ${err.message}` : 'WebSocket error';
      hilog.error(LOG_DOMAIN, LOG_TAG, 'error id=%{public}d %{public}s', id, msg);
      const errPayload: ErrorEventPayload = { id: id, message: msg };
      this.emit('error', errPayload);
    });

    ws.on('close', (_err: BusinessError, value: webSocket.CloseResult): void => {
      if (entry.closed) { return; }
      entry.closed = true;
      this.sockets.delete(id);
      const code: number = value && typeof value.code === 'number' ? value.code : 1006;
      const reason: string = value && typeof value.reason === 'string' ? value.reason : '';
      hilog.info(LOG_DOMAIN, LOG_TAG, 'close id=%{public}d code=%{public}d reason=%{public}s', id, code, reason);
      const closePayload: CloseEventPayload = { id: id, code: code, reason: reason, wasClean: code === 1000 };
      this.emit('close', closePayload);
    });

    const options: webSocket.WebSocketRequestOptions = {};
    if (Array.isArray(protocols) && protocols.length > 0) {
      options.protocol = protocols.join(', ');
    }
    ws.connect(url, options, (err: BusinessError, _value: boolean): void => {
      if (err && !entry.closed) {
        const msg: string = `${err.code}: ${err.message}`;
        hilog.error(LOG_DOMAIN, LOG_TAG, 'connect failed id=%{public}d %{public}s', id, msg);
        entry.closed = true;
        this.sockets.delete(id);
        const errPayload: ErrorEventPayload = { id: id, message: msg };
        this.emit('error', errPayload);
        const closePayload: CloseEventPayload = { id: id, code: 1006, reason: msg, wasClean: false };
        this.emit('close', closePayload);
      }
    });

    return id;
  }

  sendText(id: number, text: string): void {
    const entry: SocketEntry | undefined = this.sockets.get(id);
    if (!entry || entry.closed) { return; }
    entry.ws.send(text, (err: BusinessError): void => {
      if (err && !entry.closed) {
        const errPayload: ErrorEventPayload = { id: id, message: `${err.code}: ${err.message}` };
        this.emit('error', errPayload);
      }
    });
  }

  sendBinary(id: number, base64Data: string): void {
    const entry: SocketEntry | undefined = this.sockets.get(id);
    if (!entry || entry.closed) { return; }
    try {
      const bytes: Uint8Array = this.base64Helper.decodeSync(base64Data);
      entry.ws.send(bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength), (err: BusinessError): void => {
        if (err && !entry.closed) {
          const errPayload: ErrorEventPayload = { id: id, message: `${err.code}: ${err.message}` };
          this.emit('error', errPayload);
        }
      });
    } catch (e) {
      const errPayload: ErrorEventPayload = { id: id, message: String(e) };
      this.emit('error', errPayload);
    }
  }

  close(id: number, code: number, reason: string): void {
    const entry: SocketEntry | undefined = this.sockets.get(id);
    if (!entry || entry.closed) { return; }
    entry.closed = true;
    this.sockets.delete(id);
    const closeCode: number = typeof code === 'number' && code >= 1000 ? code : 1000;
    try {
      entry.ws.close({ code: closeCode, reason: typeof reason === 'string' ? reason : '' });
    } catch (_e) {}
  }

  __onDestroy__(): void {
    this.sockets.forEach((entry: SocketEntry): void => {
      entry.closed = true;
      try { entry.ws.close({ code: 1001, reason: 'destroyed' }); } catch (_e) {}
    });
    this.sockets.clear();
  }
}

export function createOriginalT3WebSocketModule(context: UITurboModuleContext): UITurboModule {
  return new OriginalT3WebSocketModule(context);
}
