export type SavedIssueState = 'open' | 'closed' | 'all';
export type SavedIssueInvolvement = 'all' | 'assigned' | 'authored' | 'mentioned';
export interface IssueSavedView {
  name: string;
  query: string;
  state: SavedIssueState;
  involvement: SavedIssueInvolvement;
}
export const MAX_ISSUE_SAVED_VIEWS: number = 12;

export function issueSavedViewsKey(environmentId: string): string {
  // UUID and opaque current contract IDs only; the key never includes a URL/credential.
  return /^[A-Za-z0-9._:-]{1,128}$/.test(environmentId) ? 'views.v1.' + environmentId : '';
}

function decodeRow(payload: object): IssueSavedView | null {
  if (payload === null || typeof payload !== 'object') {
    return null;
  }
  const r: IssueSavedView = payload as IssueSavedView;
  if (typeof r.name !== 'string' || typeof r.query !== 'string' ||
    (r.state !== 'open' && r.state !== 'closed' && r.state !== 'all') ||
    (r.involvement !== 'all' && r.involvement !== 'assigned' && r.involvement !== 'authored' &&
      r.involvement !== 'mentioned')) {
    return null;
  }
  const name: string = r.name.trim();
  const query: string = r.query.trim();
  if (name.length === 0 || name.length > 40 || query.length > 240) {
    return null;
  }
  return { name: name, query: query, state: r.state, involvement: r.involvement };
}

export function readIssueSavedViews(raw: string): IssueSavedView[] {
  if (raw.length > 16384) {
    return [];
  }
  try {
    const decoded: object = JSON.parse(raw) as object;
    if (!Array.isArray(decoded) || decoded.length > MAX_ISSUE_SAVED_VIEWS) {
      return [];
    }
    const rows: IssueSavedView[] = [];
    const names: Set<string> = new Set<string>();
    for (let i: number = 0; i < decoded.length; i++) {
      const next: IssueSavedView | null = decodeRow(decoded[i] as object);
      if (next === null || names.has(next.name)) {
        return [];
      }
      names.add(next.name);
      rows.push(next);
    }
    return rows;
  } catch (_caught) {
    return [];
  }
}

export function appendIssueSavedView(rows: IssueSavedView[], input: IssueSavedView): IssueSavedView[] | null {
  const item: IssueSavedView | null = decodeRow(input);
  if (item === null || rows.length >= MAX_ISSUE_SAVED_VIEWS ||
    rows.some((row: IssueSavedView): boolean => row.name === item.name ||
      (row.query === item.query && row.state === item.state && row.involvement === item.involvement))) {
    return null;
  }
  const next: IssueSavedView[] = rows.slice();
  next.push(item);
  return next;
}

