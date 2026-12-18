/**
 * Volatile, native-owned external intent mailbox for the full RN root.
 * The original ArkTS Want router may use the actual Want directly. This
 * mailbox never accepts a Want, URL, text, event payload or credential.
 */
export type RendererExternalRouteKind = 'notification' | 'pairing' | 'thread-link' | 'share' | 'shortcut';
export type RendererExternalRouteAction = 'open-cached' | 'continue-in-arkts';

export interface RendererExternalRouteWitness {
  ownerResolved: boolean;
  environmentId: string;
  cachedThreadId: string;
  visibleThreadIds: string[];
}

export interface RendererExternalRouteNotice {
  sequence: number;
  kind: RendererExternalRouteKind;
  action: RendererExternalRouteAction;
  environmentId: string;
  threadId: string;
}

interface PendingRendererExternalRoute {
  sequence: number;
  kind: RendererExternalRouteKind;
  environmentId: string;
  threadId: string;
  offeredAtMs: number;
  shown: boolean;
}

const NOTICE_TTL_MS: number = 30_000;
const MAX_VISIBLE_THREADS: number = 120;

function safeId(value: string): boolean {
  return typeof value === 'string' && /^[A-Za-z0-9_:.~-]{1,160}$/.test(value) && value !== '.' && value !== '..';
}
function validKind(kind: RendererExternalRouteKind): boolean {
  return kind === 'notification' || kind === 'pairing' || kind === 'thread-link' ||
    kind === 'share' || kind === 'shortcut';
}

/** One mailbox for the native window. Latest event replaces older input, as with the old route slot. */
export class RendererExternalRouteInbox {
  private generation: number = 0;
  private generationFence: number = 0;
  private sequence: number = 0;
  private pending: PendingRendererExternalRoute | null = null;

  begin(generation: number): boolean {
    if (!Number.isSafeInteger(generation) || generation <= this.generationFence) { return false; }
    this.generation = generation;
    this.generationFence = generation;
    this.pending = null;
    return true;
  }

  revoke(generation: number): void {
    if (generation === this.generation && generation > 0) {
      this.generation = 0;
      this.pending = null;
    }
  }

  offer(generation: number, kind: RendererExternalRouteKind, environmentId: string = '',
    threadId: string = '', nowMs: number = Date.now()): boolean {
    if (generation !== this.generation || generation <= 0 || !validKind(kind) ||
      !Number.isSafeInteger(nowMs) || nowMs < 0 || !Number.isSafeInteger(this.sequence + 1)) { return false; }
    // Validate a decoded original notification pair atomically. An incomplete
    // pair can ask the user to continue in ArkTS, but cannot select a thread.
    const bound: boolean = kind === 'notification' && safeId(environmentId) && safeId(threadId);
    this.sequence += 1;
    this.pending = { sequence: this.sequence, kind: kind, offeredAtMs: nowMs,
      environmentId: bound ? environmentId : '', threadId: bound ? threadId : '', shown: false };
    return true;
  }

  private current(generation: number, nowMs: number): PendingRendererExternalRoute | null {
    const entry = this.pending;
    if (generation <= 0 || generation !== this.generation || entry === null) { return null; }
    const age = nowMs - entry.offeredAtMs;
    if (!Number.isSafeInteger(nowMs) || age < 0 || age >= NOTICE_TTL_MS) {
      this.pending = null;
      return null;
    }
    return entry;
  }

  peek(generation: number, witness: RendererExternalRouteWitness, nowMs: number = Date.now()):
    RendererExternalRouteNotice | null {
    const entry = this.current(generation, nowMs);
    if (entry === null) { return null; }
    // Let a valid notification wait for a cold boot's authoritative owner.
    if (entry.kind === 'notification' && entry.environmentId.length > 0 && witness.ownerResolved !== true) {
      return null;
    }
    let visible: number = 0;
    if (entry.environmentId.length > 0 && entry.environmentId === witness.environmentId &&
      entry.threadId === witness.cachedThreadId && Array.isArray(witness.visibleThreadIds) &&
      witness.visibleThreadIds.length <= MAX_VISIBLE_THREADS) {
      witness.visibleThreadIds.forEach((id: string): void => { if (id === entry.threadId) { visible += 1; } });
    }
    const open: boolean = entry.kind === 'notification' && visible === 1;
    entry.shown = true;
    return { sequence: entry.sequence, kind: entry.kind,
      action: open ? 'open-cached' : 'continue-in-arkts',
      environmentId: open ? entry.environmentId : '', threadId: open ? entry.threadId : '' };
  }

  ack(generation: number, sequence: number, nowMs: number = Date.now()): boolean {
    const entry = this.current(generation, nowMs);
    if (entry === null || !entry.shown || entry.sequence !== sequence) { return false; }
    this.pending = null;
    return true;
  }
}
