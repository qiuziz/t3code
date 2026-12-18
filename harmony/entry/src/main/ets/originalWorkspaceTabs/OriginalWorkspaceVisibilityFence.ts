// ArkTS callers supply the real RNInstance object; this pure TypeScript lease imports no ETS.

class OriginalVisibilityLease {
  readonly ownerIsCurrent: () => boolean;
  readonly report: () => void;
  constructor(ownerIsCurrent: () => boolean, report: () => void) {
    this.ownerIsCurrent = ownerIsCurrent;
    this.report = report;
  }
}

const seen = new WeakSet<Object>();
const pending = new WeakMap<Object, OriginalVisibilityLease>();

function current(lease: OriginalVisibilityLease): boolean {
  try { return lease.ownerIsCurrent(); } catch { return false; }
}

/** Bound once, to the actual RNInstance object of the selected original root. */
export function bindOriginalWorkspaceVisibility(instance: Object, ownerIsCurrent: () => boolean,
  report: () => void): (() => void) | undefined {
  const lease = new OriginalVisibilityLease(ownerIsCurrent, report);
  if (seen.has(instance) || !current(lease)) { return undefined; }
  seen.add(instance);
  pending.set(instance, lease);
  return (): void => {
    if (pending.get(instance) === lease) { pending.delete(instance); }
  };
}

/** Called by a native tab's committed, visible original ContentSlot, not by JS. */
export function publishOriginalWorkspaceVisibility(instance: Object): boolean {
  const receipt = pending.get(instance);
  if (receipt === undefined) { return false; }
  pending.delete(instance);
  if (!current(receipt)) { return false; }
  try {
    receipt.report();
    return true;
  } catch {
    return false;
  }
}
