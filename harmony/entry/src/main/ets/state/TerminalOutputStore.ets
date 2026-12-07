import { RpcClient, RpcSubscription } from '../rpc/RpcClient';

const METHOD_SUBSCRIBE_COMMAND_OUTPUT: string = 'orchestration.subscribeCommandOutput';
// Keep parity with packages/shared/src/terminalOutput.ts TERMINAL_OUTPUT_TAIL_CHARS.
const TERMINAL_OUTPUT_TAIL_CHARS: number = 64 * 1024;

export interface CommandOutputChunk {
  kind: string;
  text: string;
  truncated: boolean;
  running: boolean;
}

interface SubscribeCommandOutputPayload {
  threadId: string;
  itemId: string;
}

interface ChunkBatchWrapper {
  values?: object[];
  items?: object[];
}

interface RawCommandOutputChunk {
  kind?: string;
  text?: string;
  truncated?: boolean;
  running?: boolean;
  sequence?: number;
  seq?: number;
}

interface TerminalOutputEntry {
  threadId: string;
  itemId: string;
  text: string;
  truncated: boolean;
  running: boolean;
  settled: boolean;
  lastSequence: number;
  subscription: RpcSubscription<object> | null;
}

function unwrapChunkValues(chunk: object): object[] {
  const wrapper: ChunkBatchWrapper = chunk as ChunkBatchWrapper;
  // Handle raw wire Chunk (`values`), RpcFrame multi-value (`items`), and single unwrapped item.
  if (Array.isArray(wrapper.values)) {
    return wrapper.values;
  }
  if (Array.isArray(wrapper.items)) {
    return wrapper.items;
  }
  return [chunk];
}

function readOptionalSequence(raw: RawCommandOutputChunk): number | null {
  if (typeof raw.sequence === 'number' && Number.isFinite(raw.sequence)) {
    return raw.sequence;
  }
  if (typeof raw.seq === 'number' && Number.isFinite(raw.seq)) {
    return raw.seq;
  }
  return null;
}

function applyCommandOutputChunk(entry: TerminalOutputEntry, raw: RawCommandOutputChunk): boolean {
  const seq: number | null = readOptionalSequence(raw);
  if (seq !== null) {
    if (seq <= entry.lastSequence) {
      return false;
    }
    entry.lastSequence = seq;
  }

  const kind: string = typeof raw.kind === 'string' ? raw.kind : '';
  const text: string = typeof raw.text === 'string' ? raw.text : '';
  const hasTruncated: boolean = typeof raw.truncated === 'boolean';
  const truncated: boolean = raw.truncated === true;
  const hasRunning: boolean = typeof raw.running === 'boolean';
  const running: boolean = hasRunning ? raw.running === true : entry.running;

  if (kind !== 'replace' && kind !== 'append') {
    if (hasRunning && !running && !entry.settled) {
      entry.running = false;
      entry.settled = true;
      return true;
    }
    return false;
  }

  // Once settled (running:false observed), ignore stale out-of-order running:true appends.
  if (entry.settled) {
    if (kind === 'replace' && hasRunning && !running) {
      const nextTruncated: boolean = hasTruncated ? truncated : entry.truncated;
      if (text === entry.text && nextTruncated === entry.truncated) {
        return false;
      }
      entry.text = text;
      entry.truncated = nextTruncated;
      return true;
    }
    return false;
  }

  if (kind === 'replace') {
    const nextText: string =
      text.length > TERMINAL_OUTPUT_TAIL_CHARS
        ? text.substring(text.length - TERMINAL_OUTPUT_TAIL_CHARS)
        : text;
    const nextTruncated: boolean =
      (hasTruncated ? truncated : false) || nextText.length !== text.length;
    if (
      nextText === entry.text &&
      nextTruncated === entry.truncated &&
      running === entry.running
    ) {
      if (!running) {
        entry.settled = true;
      }
      return false;
    }
    entry.text = nextText;
    entry.truncated = nextTruncated;
    entry.running = running;
    if (!running) {
      entry.settled = true;
    }
    return true;
  }

  let changed: boolean = false;
  if (text.length > 0) {
    const combined: string = entry.text + text;
    if (combined.length > TERMINAL_OUTPUT_TAIL_CHARS) {
      entry.text = combined.substring(combined.length - TERMINAL_OUTPUT_TAIL_CHARS);
      entry.truncated = true;
    } else {
      entry.text = combined;
    }
    changed = true;
  }
  if (truncated && !entry.truncated) {
    entry.truncated = true;
    changed = true;
  }
  if (hasRunning && running !== entry.running) {
    entry.running = running;
    changed = true;
  }
  if (!entry.running) {
    entry.settled = true;
  }
  return changed;
}

export class TerminalOutputStore {
  private readonly client: RpcClient;
  private readonly entries: Map<string, TerminalOutputEntry> = new Map<string, TerminalOutputEntry>();
  private readonly changeHandlers: Array<() => void> = [];

  constructor(client: RpcClient) {
    this.client = client;
  }

  subscribe(threadId: string, itemId: string): void {
    const normalizedThreadId: string = threadId.trim();
    const normalizedItemId: string = itemId.trim();
    if (normalizedThreadId.length === 0 || normalizedItemId.length === 0) {
      return;
    }

    const existing: TerminalOutputEntry | undefined = this.entries.get(normalizedItemId);
    if (existing !== undefined && existing.threadId === normalizedThreadId) {
      if (existing.subscription !== null || existing.settled) {
        return;
      }
    } else if (existing !== undefined && existing.subscription !== null) {
      existing.subscription.interrupt();
      existing.subscription = null;
    }

    const entry: TerminalOutputEntry =
      existing !== undefined && existing.threadId === normalizedThreadId
        ? existing
        : {
            threadId: normalizedThreadId,
            itemId: normalizedItemId,
            text: '',
            truncated: false,
            running: true,
            settled: false,
            lastSequence: -1,
            subscription: null,
          };

    entry.running = true;
    entry.settled = false;
    entry.lastSequence = -1;
    this.entries.set(normalizedItemId, entry);

    const payload: SubscribeCommandOutputPayload = {
      threadId: normalizedThreadId,
      itemId: normalizedItemId,
    };
    const sub: RpcSubscription<object> = this.client.subscribe<object>(
      METHOD_SUBSCRIBE_COMMAND_OUTPUT,
      payload,
    );
    entry.subscription = sub;

    sub.onChunk((chunk: object) => {
      if (entry.subscription !== sub) {
        return;
      }
      const items: object[] = unwrapChunkValues(chunk);
      let changed: boolean = false;
      for (let i: number = 0; i < items.length; i++) {
        const item: object = items[i];
        if (item !== null && typeof item === 'object') {
          if (applyCommandOutputChunk(entry, item as RawCommandOutputChunk)) {
            changed = true;
          }
        }
      }
      if (changed) {
        this.emitChange();
      }
    });

    sub.done
      .then(() => {
        if (entry.subscription !== sub) {
          return;
        }
        entry.subscription = null;
        entry.settled = true;
        if (entry.running) {
          entry.running = false;
          this.emitChange();
        }
      })
      .catch((_caught: Object) => {
        if (entry.subscription !== sub) {
          return;
        }
        // Leave `settled` unchanged on transport error so reconnect can re-subscribe.
        entry.subscription = null;
        if (entry.running) {
          entry.running = false;
          this.emitChange();
        }
      });
  }

  text(itemId: string): string {
    const entry: TerminalOutputEntry | undefined = this.entries.get(itemId);
    return entry !== undefined ? entry.text : '';
  }

  /** Same read as `text`, under the name callers of the command view use. */
  getOutput(itemId: string): string {
    return this.text(itemId);
  }

  isRunning(itemId: string): boolean {
    const entry: TerminalOutputEntry | undefined = this.entries.get(itemId);
    return entry !== undefined ? entry.running : false;
  }

  isTruncated(itemId: string): boolean {
    const entry: TerminalOutputEntry | undefined = this.entries.get(itemId);
    return entry !== undefined ? entry.truncated : false;
  }

  onChange(handler: () => void): void {
    if (this.changeHandlers.indexOf(handler) < 0) {
      this.changeHandlers.push(handler);
    }
  }

  removeChangeHandler(handler: () => void): void {
    const index: number = this.changeHandlers.indexOf(handler);
    if (index >= 0) {
      this.changeHandlers.splice(index, 1);
    }
  }

  /** Drops one item's stream and buffered text, for a caller stepping off that command. */
  release(itemId: string): void {
    const normalizedItemId: string = itemId.trim();
    const entry: TerminalOutputEntry | undefined = this.entries.get(normalizedItemId);
    if (entry === undefined) {
      return;
    }
    this.entries.delete(normalizedItemId);
    if (entry.subscription !== null) {
      const sub: RpcSubscription<object> = entry.subscription;
      entry.subscription = null;
      sub.interrupt();
    }
  }

  unsubscribeAll(): void {
    let changed: boolean = false;
    this.entries.forEach((entry: TerminalOutputEntry) => {
      if (entry.subscription !== null) {
        const sub: RpcSubscription<object> = entry.subscription;
        entry.subscription = null;
        sub.interrupt();
      }
      if (entry.running) {
        entry.running = false;
        changed = true;
      }
    });
    if (changed) {
      this.emitChange();
    }
  }

  private emitChange(): void {
    for (let i: number = 0; i < this.changeHandlers.length; i++) {
      try {
        this.changeHandlers[i]();
      } catch (_caught) {
        // Ignore UI callback exceptions so stream processing continues.
      }
    }
  }
}
