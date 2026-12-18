/**
 * Based on the proven native callback accumulator in f543335b, with a shell-specific budget.
 * This bounds retained application bytes, not undisclosed SDK internal buffering.
 */
// ArkTS supports Record indexing; it does not support declaring an index signature.
export type HeaderBag = Record<string, string | string[] | undefined>;

const MARK: string = 'Original renderer shell response rejected';
const EVENT_LIMIT: number = 4096;
const HEADER_LIMIT: number = 64;
const JSON_TYPE: RegExp = /^application\/json(?:[ \t]*;[ \t]*charset=utf-8)?$/i;

const SHELL_BODY_LIMIT: number = 2 * 1024 * 1024;

function headerValue(value: string | string[] | undefined): string {
  if (Array.isArray(value)) {
    if (value.length !== 1) throw new Error(MARK);
    value = value[0];
  }
  if (typeof value !== 'string' || value.length < 1 || value.length > 96 || /[\r\n\u0000]/.test(value)) {
    throw new Error(MARK);
  }
  return value.trim();
}
interface HeaderWitness {
  readonly length: number;
  readonly encoded: string;
  readonly transfer: string;
  readonly medium: string;
}

function inspect(headers: HeaderBag, limit: number): HeaderWitness {
  const keys: string[] = Object.keys(headers);
  if (keys.length === 0 || keys.length > HEADER_LIMIT) throw new Error(MARK);
  let length: number = -1;
  let encoded: string = '';
  let transfer: string = '';
  let medium: string = '';
  for (const raw of keys) {
    const key: string = raw.toLowerCase();
    if (key === 'content-length') {
      if (length !== -1) throw new Error(MARK);
      const value: string = headerValue(headers[raw]);
      if (!/^[1-9][0-9]{0,6}$/.test(value)) throw new Error(MARK);
      length = Number(value);
      if (length > limit) throw new Error(MARK);
    } else if (key === 'content-type') {
      if (medium.length !== 0) throw new Error(MARK);
      medium = headerValue(headers[raw]).toLowerCase();
      if (!JSON_TYPE.test(medium)) throw new Error(MARK);
    } else if (key === 'content-encoding') {
      if (encoded.length !== 0) throw new Error(MARK);
      encoded = headerValue(headers[raw]).toLowerCase();
      if (encoded !== 'identity') throw new Error(MARK);
    } else if (key === 'transfer-encoding') {
      if (transfer.length !== 0) throw new Error(MARK);
      transfer = headerValue(headers[raw]).toLowerCase();
      if (transfer !== 'chunked') throw new Error(MARK);
    } else if (key === 'set-cookie' || key === 'content-range' || key === 'location') {
      throw new Error(MARK);
    }
  }
  if (medium.length === 0 || (length !== -1 && transfer.length !== 0)) throw new Error(MARK);
  return { length: length, encoded: encoded, transfer: transfer, medium: medium };
}

export class RendererBoundedShellReply {
  private readonly storage: Uint8Array;
  private used: number = 0;
  private events: number = 0;
  private seen?: HeaderWitness;
  private stopped: boolean = false;
  private frozen: boolean = false;
  private readonly current: () => boolean;
  private readonly stop: () => void;

  constructor(current: () => boolean, stop: () => void) {
    this.storage = new Uint8Array(SHELL_BODY_LIMIT);
    this.current = current;
    this.stop = stop;
  }

  private live(): boolean {
    if (this.stopped || this.frozen) return false;
    try { return this.current() === true; } catch (_error) { return false; }
  }

  /** Idempotent. Never retain bytes after cancellation or revocation. */
  abort(): void {
    if (this.stopped || this.frozen) return;
    this.stopped = true;
    this.storage.fill(0);
    try { this.stop(); } catch (_error) { /* Failing to cancel can't reopen the accumulator. */ }
  }

  permitted(): boolean {
    if (this.live()) return true;
    this.abort();
    return false;
  }

  receiveHeaders(headers: HeaderBag): void {
    if (!this.permitted()) return;
    if (this.seen !== undefined) { this.abort(); return; }
    try { this.seen = inspect(headers, this.storage.length); }
    catch (_error) { this.abort(); }
  }

  receiveData(data: ArrayBuffer): number {
    if (!this.permitted()) return 0;
    const limit: number = this.seen?.length === -1 ? this.storage.length : (this.seen?.length ?? 0);
    if (this.seen === undefined || !(data instanceof ArrayBuffer) || ++this.events > EVENT_LIMIT ||
        data.byteLength > limit - this.used) { this.abort(); return 0; }
    try {
      this.storage.set(new Uint8Array(data), this.used);
      this.used += data.byteLength;
      return data.byteLength;
    } catch (_error) {
      this.abort();
      return 0;
    }
  }

  /**
   * Even an apparently small SDK-buffered payload is rejected. Final headers and
   * callback headers must agree. Caller must separately bind final URL and status.
   */
  finish(status: number, finalHeaders: HeaderBag, receivedBufferedBody: boolean): Uint8Array {
    try {
      if (!this.permitted() || status !== 200 || receivedBufferedBody || this.seen === undefined || this.used < 1) {
        throw new Error(MARK);
      }
      const final: HeaderWitness = inspect(finalHeaders, this.storage.length);
      if (final.length !== this.seen.length || final.encoded !== this.seen.encoded ||
          final.medium !== this.seen.medium || final.transfer !== this.seen.transfer ||
          (this.seen.length !== -1 && this.used !== this.seen.length) ||
          (this.used >= 3 && this.storage[0] === 239 && this.storage[1] === 187 && this.storage[2] === 191)) {
        throw new Error(MARK);
      }
      const bytes: Uint8Array = new Uint8Array(this.storage.subarray(0, this.used));
      this.frozen = true;
      this.storage.fill(0);
      return bytes;
    } catch (_error) { this.abort(); throw new Error(MARK); }
  }
}
