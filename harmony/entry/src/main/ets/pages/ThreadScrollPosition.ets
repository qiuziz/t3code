/**
 * Where a thread feed should rest when it is (re)built.
 *
 * iOS reuses the mounted feed when the reader goes back and returns, so it keeps the
 * row under the viewport top. The Harmony page remounts, so the anchor is remembered
 * per environment and thread and resolved against the rows that are present now.
 * Rows are addressed by id: older history prepends and cache/live splices move index
 * positions, and a cached body can be shorter than the live one.
 */
export interface ThreadScrollAnchor {
  /** Stable row id at the viewport top. */
  rowId: string;
  /** How much of that row sits above the viewport top, in vp. */
  offsetWithinRow: number;
  /** The reader was following the live end, so reopen at the end. */
  atEnd: boolean;
}

export interface ThreadScrollTarget {
  /** Row index to put at the viewport top, or the last row for the end. */
  index: number;
  /** Extra offset that keeps the row's top above the viewport by this many vp. */
  offsetWithinRow: number;
  atEnd: boolean;
}

const THREAD_SCROLL_MEMORY_LIMIT: number = 24;

/** Environment and thread both scope the memory; the same id can exist on two hosts. */
export function threadScrollKey(environmentId: string, threadId: string): string {
  return `${environmentId}\u0000${threadId}`;
}

/**
 * Resolves the remembered row against the current row ids. A missing row falls back
 * to the end instead of reusing an index that now points at different content.
 */
export function resolveThreadScrollTarget(
  rowIds: string[],
  anchor: ThreadScrollAnchor | null,
): ThreadScrollTarget | null {
  const count: number = rowIds.length;
  if (count === 0) {
    return null;
  }
  if (anchor === null || anchor.atEnd) {
    return { index: count - 1, offsetWithinRow: 0, atEnd: true };
  }
  let index: number = -1;
  for (let i: number = 0; i < count; i++) {
    if (rowIds[i] === anchor.rowId) {
      index = i;
      break;
    }
  }
  if (index < 0) {
    return { index: count - 1, offsetWithinRow: 0, atEnd: true };
  }
  return {
    index: index,
    offsetWithinRow: anchor.offsetWithinRow > 0 ? anchor.offsetWithinRow : 0,
    atEnd: false,
  };
}

/** Session memory of the last visible row per environment and thread, oldest evicted. */
export class ThreadScrollMemory {
  private readonly anchors: Map<string, ThreadScrollAnchor> = new Map<string, ThreadScrollAnchor>();
  private readonly order: string[] = [];

  save(key: string, anchor: ThreadScrollAnchor): void {
    if (key.length === 0) {
      return;
    }
    const existing: number = this.order.indexOf(key);
    if (existing >= 0) {
      this.order.splice(existing, 1);
    }
    this.anchors.set(key, {
      rowId: anchor.rowId,
      offsetWithinRow: anchor.offsetWithinRow > 0 ? anchor.offsetWithinRow : 0,
      atEnd: anchor.atEnd,
    });
    this.order.push(key);
    while (this.order.length > THREAD_SCROLL_MEMORY_LIMIT) {
      const oldest: string | undefined = this.order.shift();
      if (oldest !== undefined) {
        this.anchors.delete(oldest);
      }
    }
  }

  read(key: string): ThreadScrollAnchor | null {
    const value: ThreadScrollAnchor | undefined = this.anchors.get(key);
    return value === undefined ? null : value;
  }

  forget(key: string): void {
    const existing: number = this.order.indexOf(key);
    if (existing >= 0) {
      this.order.splice(existing, 1);
    }
    this.anchors.delete(key);
  }
}

/** Shared by every thread route in the process; visits do not outlive the app session. */
export const threadScrollMemory: ThreadScrollMemory = new ThreadScrollMemory();
