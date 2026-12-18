export const MAX_TAB_PROVENANCE = 2147483647;
export type Origin = 'user' | 'programmaticJs';
export type RejectionReason = 'stale' | 'repeated';
export type ResultKind = 'none' | 'selected' | 'rejected' | 'prevented';

export interface OriginalTabRow {
  readonly parentTag: number;
  readonly tag: number;
  readonly nativeType: string;
  readonly screenKey: string;
  readonly contentReady: boolean;
  readonly preventNativeSelection: boolean;
}

export class TabIdentity {
  public readonly tag: number;
  public readonly screenKey: string;
  constructor(tag: number, screenKey: string) {
    this.tag = tag;
    this.screenKey = screenKey;
  }
}

export function sameTab(a: TabIdentity, b: TabIdentity): boolean {
  return a.tag === b.tag && a.screenKey === b.screenKey;
}

export function validateOriginalTabs(ownerTag: number, rows: OriginalTabRow[]): void {
  const ids: Set<number> = new Set();
  const keys: Set<string> = new Set();
  for (const row of rows) {
    if (row.parentTag !== ownerTag || row.nativeType !== 'RNSTabsScreenIOS' ||
      !Number.isSafeInteger(row.tag) || row.tag <= 0 || row.tag === ownerTag ||
      typeof row.screenKey !== 'string' || row.screenKey.trim().length === 0 ||
      ids.has(row.tag) || keys.has(row.screenKey)) {
      throw new Error('Original tabs received a foreign or duplicate Fabric screen');
    }
    ids.add(row.tag);
    keys.add(row.screenKey);
  }
}

export function originalBarHeight(hidden: boolean): number {
  return hidden ? 0 : 54;
}

export function presentationIndex(rows: OriginalTabRow[], selectedKey: string, previouslyVisible: TabIdentity | undefined): number {
  const wanted = rows.findIndex((row: OriginalTabRow): boolean => row.screenKey === selectedKey);
  if (wanted < 0) return -1;
  if (rows[wanted].contentReady || previouslyVisible === undefined) return wanted;
  // Same observable invariant as the original readiness cover: an accepted
  // selection must not replace already visible content with an unready body.
  const shown = rows.findIndex((row: OriginalTabRow): boolean =>
    row.tag === previouslyVisible.tag && row.screenKey === previouslyVisible.screenKey && row.contentReady);
  return shown < 0 ? wanted : shown;
}

export class TabDecision {
  public kind: ResultKind = 'none';
  public selectedScreenKey: string = '';
  public provenance: number = 0;
  public isRepeated: boolean = false;
  public hasTriggeredSpecialEffect: boolean = false;
  public actionOrigin: Origin = 'programmaticJs';
  public rejectedScreenKey: string = '';
  public rejectedBaseProvenance: number = 0;
  public rejectionReason: RejectionReason = 'stale';
  public preventedScreenKey: string = '';
}

export class OriginalTabsProtocol {
  public selectedScreenKey: string = '';
  public provenance: number = -1;
  private lastNativeProvenance: number = -1;
  private lastRequestKey: string = '';
  private lastRequestBase: number = -1;

  public submitJs(key: string, base: number, strict: boolean, rows: OriginalTabRow[]): TabDecision {
    if (typeof key !== 'string' || key.trim().length === 0 ||
      !Number.isSafeInteger(base) || base < 0 || base > MAX_TAB_PROVENANCE ||
      !rows.some((row: OriginalTabRow): boolean => row.screenKey === key)) return new TabDecision();
    if (this.lastRequestKey === key && this.lastRequestBase === base) return new TabDecision();
    this.lastRequestKey = key;
    this.lastRequestBase = base;
    const stale = strict && this.lastNativeProvenance >= 0 && base < this.lastNativeProvenance;
    const repeated = this.provenance >= 0 && this.selectedScreenKey === key;
    if (stale || repeated) {
      const result = this.current();
      result.kind = 'rejected';
      result.rejectedScreenKey = key;
      result.rejectedBaseProvenance = base;
      result.rejectionReason = stale ? 'stale' : 'repeated';
      return result;
    }
    return this.advance(key, 'programmaticJs', false);
  }

  public nativeTap(key: string, barHidden: boolean, rows: OriginalTabRow[]): TabDecision {
    const row = rows.find((candidate: OriginalTabRow): boolean => candidate.screenKey === key);
    if (barHidden || row === undefined || this.provenance < 0) return new TabDecision();
    const repeated = this.selectedScreenKey === key;
    // Original UIKit intercepts an active-tab repeat before prevention. A
    // repeated native tap still advances provenance; this adapter claims no
    // UIKit pop-to-root/scroll-to-top special effect.
    if (!repeated && row.preventNativeSelection) {
      const result = this.current();
      result.kind = 'prevented';
      result.preventedScreenKey = key;
      return result;
    }
    return this.advance(key, 'user', repeated);
  }

  private advance(key: string, origin: Origin, repeated: boolean): TabDecision {
    if (this.provenance >= MAX_TAB_PROVENANCE) return new TabDecision();
    const started = this.provenance >= 0;
    this.selectedScreenKey = key;
    this.provenance += 1;
    if (started && origin === 'user') this.lastNativeProvenance = this.provenance;
    const result = this.current();
    result.kind = 'selected';
    result.isRepeated = repeated;
    result.actionOrigin = origin;
    return result;
  }

  private current(): TabDecision {
    const result = new TabDecision();
    result.selectedScreenKey = this.selectedScreenKey;
    result.provenance = this.provenance;
    return result;
  }
}

interface TabVisualTicket {
  readonly epoch: number;
  readonly index: number;
  readonly tab: TabIdentity;
}

export class TabVisualFence {
  private ticket?: TabVisualTicket;

  public begin(epoch: number, index: number, tab: TabIdentity): boolean {
    if (this.ticket !== undefined || index < 0) return false;
    const t: TabVisualTicket = { epoch: epoch, index: index, tab: tab };
    this.ticket = t;
    return true;
  }

  public hasPending(): boolean {
    return this.ticket !== undefined;
  }

  public permits(epoch: number, index: number, tab: TabIdentity): boolean {
    const t = this.ticket;
    return t !== undefined && t.epoch === epoch && t.index === index && sameTab(t.tab, tab);
  }

  public observe(epoch: number, index: number, tab: TabIdentity): boolean {
    if (!this.permits(epoch, index, tab)) return false;
    this.ticket = undefined;
    return true;
  }

  public invalidate(): void {
    this.ticket = undefined;
  }
}
