import {
  EMPTY_PAYLOAD,
  type RpcFrame,
  type RpcRequestFrame,
  type RpcChunkFrame,
  type RpcExitFrame,
  encodeRpcAck,
  encodeRpcInterrupt,
} from './RpcFrame';

export interface RpcTransport {
  send(frame: RpcRequestFrame): void;
  close(): void;
  onFrame(handler: (frame: RpcFrame) => void): void;
  onClose(handler: () => void): void;
}

/** Sends an already-encoded control envelope (Ack / Interrupt) on the same socket. */
export interface RpcControlSender {
  sendControl(text: string): void;
}

export interface RpcSubscription<T> {
  readonly id: number;
  onChunk(handler: (payload: T) => void): void;
  readonly done: Promise<void>;
  interrupt(): void;
}

interface PendingRequest {
  resolve: (value: object) => void;
  reject: (reason: Error) => void;
}

interface PendingSubscription {
  deliver: (payload: object) => void;
  resolve: () => void;
  reject: (reason: Error) => void;
}

/** Loose Exit body; `_tag` is `Success` or `Failure`. */
interface ExitRecord {
  _tag?: string;
  value?: object;
  cause?: object;
}

function exitIsSuccess(exit: object): boolean {
  return (exit as ExitRecord)._tag === 'Success';
}

function exitSuccessValue(exit: object): object {
  const rec = exit as ExitRecord;
  return rec.value !== undefined ? rec.value : EMPTY_PAYLOAD;
}

function exitFailureMessage(exit: object): string {
  const rec = exit as ExitRecord;
  if (rec.cause !== undefined) {
    return `RPC Failure: ${JSON.stringify(rec.cause)}`;
  }
  return `RPC Exit failed: ${JSON.stringify(exit)}`;
}

class DeferredObject {
  readonly promise: Promise<object>;
  private settle: (value: object) => void = (_value: object) => {};
  private failer: (reason: Error) => void = (_reason: Error) => {};

  constructor() {
    this.promise = new Promise<object>((resolve, reject) => {
      this.settle = (value: object) => {
        resolve(value);
      };
      this.failer = (reason: Error) => {
        reject(reason);
      };
    });
  }

  resolve(value: object): void {
    this.settle(value);
  }

  reject(reason: Error): void {
    this.failer(reason);
  }
}

class DeferredVoid {
  readonly promise: Promise<void>;
  private settle: () => void = () => {};
  private failer: (reason: Error) => void = (_reason: Error) => {};

  constructor() {
    this.promise = new Promise<void>((resolve, reject) => {
      this.settle = () => {
        resolve();
      };
      this.failer = (reason: Error) => {
        reject(reason);
      };
    });
  }

  resolve(): void {
    this.settle();
  }

  reject(reason: Error): void {
    this.failer(reason);
  }
}

class RpcSubscriptionImpl<T> implements RpcSubscription<T> {
  readonly id: number;
  readonly done: Promise<void>;
  private readonly owner: RpcClient;
  private readonly deferred: DeferredVoid = new DeferredVoid();
  private handler: ((payload: T) => void) | null = null;
  private buffered: object[] = [];
  private settled: boolean = false;

  constructor(id: number, owner: RpcClient) {
    this.id = id;
    this.owner = owner;
    this.done = this.deferred.promise;
  }

  onChunk(handler: (payload: T) => void): void {
    this.handler = handler;
    const pending = this.buffered;
    this.buffered = [];
    for (let i = 0; i < pending.length; i++) {
      handler(pending[i] as T);
    }
  }

  deliver(payload: object): void {
    if (this.handler === null) {
      this.buffered.push(payload);
      return;
    }
    this.handler(payload as T);
  }

  complete(): void {
    if (this.settled) {
      return;
    }
    this.settled = true;
    this.deferred.resolve();
  }

  fail(message: string): void {
    if (this.settled) {
      return;
    }
    this.settled = true;
    this.deferred.reject(new Error(message));
  }

  interrupt(): void {
    // An interrupt settles the subscription locally; the server's Exit for the
    // interrupted stream is then a no-op (guarded by `settled`).
    this.complete();
    this.owner.sendInterrupt(this.id);
  }
}

export class RpcClient {
  private transport: RpcTransport | null = null;
  private control: RpcControlSender | null = null;
  private nextId: number = 1;
  private readonly requests: Map<number, PendingRequest> = new Map();
  private readonly subscriptions: Map<number, PendingSubscription> = new Map();
  private closed: boolean = false;

  constructor(transport: RpcTransport) {
    this.transport = transport;
    transport.onFrame((frame: RpcFrame) => {
      this.handleFrame(frame);
    });
    transport.onClose(() => {
      this.failAll(new Error('WebSocket closed'));
    });
  }

  attachControlSender(sender: RpcControlSender): void {
    this.control = sender;
  }

  request(tag: string, payload: object): Promise<object> {
    const transport: RpcTransport | null = this.transport;
    if (this.closed || transport === null) {
      return Promise.reject(new Error('RpcClient is closed'));
    }
    const id: number = this.nextId++;
    const deferred: DeferredObject = new DeferredObject();
    const pending: PendingRequest = {
      resolve: (value: object) => {
        deferred.resolve(value);
      },
      reject: (reason: Error) => {
        deferred.reject(reason);
      },
    };
    this.requests.set(id, pending);
    const frame: RpcRequestFrame = {
      _tag: 'Request',
      id: id,
      tag: tag,
      payload: payload,
      headers: [],
    };
    transport.send(frame);
    return deferred.promise;
  }

  subscribe<T>(tag: string, payload: object): RpcSubscription<T> {
    const transport: RpcTransport | null = this.transport;
    if (this.closed || transport === null) {
      throw new Error('RpcClient is closed');
    }
    const id: number = this.nextId++;
    const sub: RpcSubscriptionImpl<T> = new RpcSubscriptionImpl<T>(id, this);
    const pending: PendingSubscription = {
      deliver: (chunk: object) => {
        sub.deliver(chunk);
      },
      resolve: () => {
        sub.complete();
      },
      reject: (reason: Error) => {
        sub.fail(reason.message);
      },
    };
    this.subscriptions.set(id, pending);
    const frame: RpcRequestFrame = {
      _tag: 'Request',
      id: id,
      tag: tag,
      payload: payload,
      headers: [],
    };
    transport.send(frame);
    return sub;
  }

  sendInterrupt(requestId: number): void {
    const control: RpcControlSender | null = this.control;
    if (control !== null) {
      control.sendControl(encodeRpcInterrupt(requestId));
    }
  }

  close(): void {
    this.closed = true;
    this.failAll(new Error('RpcClient closed'));
    const transport: RpcTransport | null = this.transport;
    this.transport = null;
    if (transport !== null) {
      transport.close();
    }
  }

  private failAll(reason: Error): void {
    const requestIds: number[] = [];
    this.requests.forEach((_pending: PendingRequest, key: number) => {
      requestIds.push(key);
    });
    for (let i = 0; i < requestIds.length; i++) {
      const pending: PendingRequest | undefined = this.requests.get(requestIds[i]);
      this.requests.delete(requestIds[i]);
      if (pending !== undefined) {
        pending.reject(reason);
      }
    }
    const subscriptionIds: number[] = [];
    this.subscriptions.forEach((_pending: PendingSubscription, key: number) => {
      subscriptionIds.push(key);
    });
    for (let i = 0; i < subscriptionIds.length; i++) {
      const pending: PendingSubscription | undefined = this.subscriptions.get(subscriptionIds[i]);
      this.subscriptions.delete(subscriptionIds[i]);
      if (pending !== undefined) {
        pending.reject(reason);
      }
    }
  }

  private handleFrame(frame: RpcFrame): void {
    const tag: string = frame._tag;
    if (tag === 'Chunk') {
      const chunk: RpcChunkFrame = frame as RpcChunkFrame;
      const pending: PendingSubscription | undefined = this.subscriptions.get(chunk.requestId);
      if (pending !== undefined) {
        pending.deliver(chunk.payload);
      }
      // The server closes a latch before each Chunk write and reopens it only on Ack,
      // so without this the stream stalls after its first chunk.
      const control: RpcControlSender | null = this.control;
      if (control !== null) {
        control.sendControl(encodeRpcAck(chunk.requestId));
      }
      return;
    }
    if (tag === 'Exit') {
      const exit: RpcExitFrame = frame as RpcExitFrame;
      const request: PendingRequest | undefined = this.requests.get(exit.requestId);
      if (request !== undefined) {
        this.requests.delete(exit.requestId);
        if (exitIsSuccess(exit.exit)) {
          request.resolve(exitSuccessValue(exit.exit));
        } else {
          request.reject(new Error(exitFailureMessage(exit.exit)));
        }
        return;
      }
      const subscription: PendingSubscription | undefined = this.subscriptions.get(exit.requestId);
      if (subscription !== undefined) {
        this.subscriptions.delete(exit.requestId);
        if (exitIsSuccess(exit.exit)) {
          subscription.resolve();
        } else {
          subscription.reject(new Error(exitFailureMessage(exit.exit)));
        }
      }
      return;
    }
    if (tag === 'Defect' || tag === 'DefectClientProtocolError') {
      this.failAll(new Error(`RPC ${tag}`));
    }
    // Request / Ping / Pong / Ack / Interrupt and unknown tags need no client action.
  }
}