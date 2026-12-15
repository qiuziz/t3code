/**
 * Thread pages pushed over a thread (subagent child threads, linked threads), as iOS pushes a Thread
 * route onto the stack (useOpenLinkedThread.ts:37, android-workspace-navigation.ts:39-57): back pops one
 * level to the thread underneath, and opening the thread directly below pops instead of stacking it again.
 */
export interface ThreadNavEntry {
  environmentId: string;
  threadId: string;
}

export function sameThreadEntry(a: ThreadNavEntry, b: ThreadNavEntry): boolean {
  return a.threadId === b.threadId && (a.environmentId.length === 0 || b.environmentId.length === 0 ||
    a.environmentId === b.environmentId);
}

/** Stack after opening `target` from the thread on top. Returns the new stack (entries below the new top). */
export function pushThreadOverThread(stack: ThreadNavEntry[], current: ThreadNavEntry | null,
  target: ThreadNavEntry): ThreadNavEntry[] {
  if (current === null || current.threadId.length === 0) {
    return [];
  }
  if (stack.length > 0 && sameThreadEntry(stack[stack.length - 1], target)) {
    return stack.slice(0, stack.length - 1);
  }
  return stack.concat([current]);
}

/** The thread back returns to, or null when the thread page pops to the list. */
export function threadBelow(stack: ThreadNavEntry[]): ThreadNavEntry | null {
  return stack.length > 0 ? stack[stack.length - 1] : null;
}

export function popThreadStack(stack: ThreadNavEntry[]): ThreadNavEntry[] {
  return stack.length > 0 ? stack.slice(0, stack.length - 1) : [];
}
