export const CHECKOUT_REFS_RPC: string = 'vcs.listRefs';
export const CHECKOUT_REFS_LIMIT: number = 50;

export interface CheckoutRefInput {
  cwd: string;
  refKind: string;
  limit: number;
}

export function checkoutRefInput(workspaceRoot: string): CheckoutRefInput {
  return { cwd: workspaceRoot, refKind: 'local', limit: CHECKOUT_REFS_LIMIT };
}

interface RawCheckoutRef {
  name?: string;
  isRemote?: boolean;
  worktreePath?: string | null;
}

interface RawCheckoutRefs {
  isAtRepositoryRoot?: boolean;
  isRepo?: boolean;
  nextCursor?: number | null;
  refs?: RawCheckoutRef[];
}

export interface CheckoutRefRow {
  branch: string;
  path: string;
}

export interface CheckoutInventoryPage {
  rows: CheckoutRefRow[];
  hasMore: boolean;
}

const HIDDEN_CONTROL: RegExp = /[\u0000-\u001F\u007F-\u009F\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]/;
function visibleRecordField(value: string, max: number): boolean {
  return value.length > 0 && value.length <= max && !HIDDEN_CONTROL.test(value);
}

/** No generic filesystem reads. Show only branch-associated checkouts the repository read actually returns. */
export function decodeCheckoutRefs(payload: object): CheckoutInventoryPage | null {
  const response: RawCheckoutRefs = payload as RawCheckoutRefs;
  if (response === null || response.isAtRepositoryRoot !== true || response.isRepo !== true ||
    !Array.isArray(response.refs) || response.refs.length > CHECKOUT_REFS_LIMIT ||
    (response.nextCursor !== null &&
      (typeof response.nextCursor !== 'number' || !Number.isInteger(response.nextCursor) ||
        response.nextCursor < 1))) {
    return null;
  }
  const rows: CheckoutRefRow[] = [];
  const seen: Set<string> = new Set<string>();
  for (const ref of response.refs) {
    if (ref === null || ref.isRemote === true) {
      continue;
    }
    if (typeof ref.name !== 'string' || !visibleRecordField(ref.name, 1024) ||
      (ref.worktreePath !== null &&
        (typeof ref.worktreePath !== 'string' || !visibleRecordField(ref.worktreePath, 4096)))) {
      return null;
    }
    if (ref.worktreePath !== null && !seen.has(ref.worktreePath)) {
      seen.add(ref.worktreePath);
      rows.push({ branch: ref.name, path: ref.worktreePath });
    }
  }
  return { rows: rows, hasMore: response.nextCursor !== null };
}
