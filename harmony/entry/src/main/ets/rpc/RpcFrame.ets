/**
 * Effect RPC wire envelopes. The server serializes `RpcSerialization.layerJson`, so one
 * WebSocket text frame holds a JSON object or an array of them.
 */

export interface RpcRequestFrame {
  _tag: string;
  id: number;
  tag: string;
  payload: object;
  headers: Array<[string, string]>;
}

export interface RpcChunkFrame {
  _tag: string;
  requestId: number;
  payload: object;
}

export interface RpcExitFrame {
  _tag: string;
  requestId: number;
  exit: object;
}

/**
 * Control envelopes (Ping / Pong / Ack / Interrupt / Defect / Eof). The ArkTS compiler
 * rejects index signatures (arkts-no-indexed-signatures), so no `[k: string]` here; the
 * fields this client reads are declared explicitly.
 */
export interface RpcControlFrame {
  _tag: string;
  requestId?: number;
  interruptors?: Array<number>;
  defect?: object;
}

export type RpcFrame = RpcRequestFrame | RpcChunkFrame | RpcExitFrame | RpcControlFrame;

/** Loose shape for `JSON.parse` results; every field is probed before use. */
interface RawJsonRecord {
  _tag?: string;
  id?: number;
  requestId?: number;
  tag?: string;
  payload?: object;
  headers?: Array<[string, string]>;
  values?: object[];
  exit?: object;
}

interface MultiValuePayload {
  items: object[];
}

interface RpcAckWire {
  _tag: string;
  requestId: number;
}

interface RpcInterruptWire {
  _tag: string;
  requestId: number;
  interruptors: Array<number>;
}

interface RpcPingWire {
  _tag: string;
}

/** ArkTS rejects bare `{}` literals, so empty payloads go through this declared shape. */
export interface EmptyPayload {
  readonly empty?: boolean;
}

export const EMPTY_PAYLOAD: EmptyPayload = {};

/** A wire Chunk carries `values` (a non-empty array); this client delivers one frame per value. */
function chunkPayload(values: object[] | undefined): object {
  if (values === undefined || values.length === 0) {
    return EMPTY_PAYLOAD;
  }
  if (values.length === 1) {
    return values[0];
  }
  const multi: MultiValuePayload = { items: values };
  return multi;
}

function mapRawToFrame(raw: RawJsonRecord): RpcFrame | null {
  const tag = raw._tag;
  if (typeof tag !== 'string' || tag.length === 0) {
    return null;
  }
  if (tag === 'Request') {
    const id = raw.id;
    const method = raw.tag;
    if (typeof id !== 'number' || typeof method !== 'string') {
      return null;
    }
    const frame: RpcRequestFrame = {
      _tag: 'Request',
      id: id,
      tag: method,
      payload: raw.payload !== undefined ? raw.payload : EMPTY_PAYLOAD,
      headers: raw.headers !== undefined ? raw.headers : [],
    };
    return frame;
  }
  if (tag === 'Chunk') {
    if (typeof raw.requestId !== 'number') {
      return null;
    }
    const chunk: RpcChunkFrame = {
      _tag: 'Chunk',
      requestId: raw.requestId,
      payload: chunkPayload(raw.values),
    };
    return chunk;
  }
  if (tag === 'Exit') {
    if (typeof raw.requestId !== 'number' || raw.exit === undefined) {
      return null;
    }
    const exit: RpcExitFrame = {
      _tag: 'Exit',
      requestId: raw.requestId,
      exit: raw.exit,
    };
    return exit;
  }
  const control: RpcControlFrame = { _tag: tag };
  if (typeof raw.requestId === 'number') {
    control.requestId = raw.requestId;
  }
  return control;
}

function framesFromParsed(parsed: object): RpcFrame[] {
  if (Array.isArray(parsed)) {
    const list = parsed as object[];
    const out: RpcFrame[] = [];
    for (let i = 0; i < list.length; i++) {
      const item = list[i];
      if (item !== null && typeof item === 'object') {
        const frame = mapRawToFrame(item as RawJsonRecord);
        if (frame !== null) {
          out.push(frame);
        }
      }
    }
    return out;
  }
  const one = mapRawToFrame(parsed as RawJsonRecord);
  return one !== null ? [one] : [];
}

export function parseRpcFrames(text: string): RpcFrame[] {
  const trimmed = text.trim();
  if (trimmed.length === 0) {
    return [];
  }
  let parsed: object;
  try {
    parsed = JSON.parse(trimmed) as object;
  } catch (_caught) {
    return [];
  }
  if (parsed === null || typeof parsed !== 'object') {
    return [];
  }
  return framesFromParsed(parsed);
}

export function encodeRpcRequest(id: number, tag: string, payload: object): string {
  const frame: RpcRequestFrame = {
    _tag: 'Request',
    id: id,
    tag: tag,
    payload: payload,
    headers: [],
  };
  return JSON.stringify(frame);
}

export function encodeRpcAck(requestId: number): string {
  const wire: RpcAckWire = { _tag: 'Ack', requestId: requestId };
  return JSON.stringify(wire);
}

export function encodeRpcInterrupt(requestId: number): string {
  const wire: RpcInterruptWire = {
    _tag: 'Interrupt',
    requestId: requestId,
    interruptors: [0],
  };
  return JSON.stringify(wire);
}

export function encodeRpcPing(): string {
  const wire: RpcPingWire = { _tag: 'Ping' };
  return JSON.stringify(wire);
}