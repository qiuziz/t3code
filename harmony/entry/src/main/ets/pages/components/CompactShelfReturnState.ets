/** One compact list-to-thread handoff, owned by the workspace page, not disk. */
export interface CompactShelfFilters {
  environmentFilter: string;
  projectFilter: string;
  query: string;
  searching: boolean;
  settledLimit: number;
}
export interface CompactShelfAnchor {
  scope: string;
  row: string;
  nextRow: string;
  previousRow: string;
  offsetVp: number;
}
export interface CompactShelfVisit {
  workspace: string;
  filters: CompactShelfFilters;
  anchor: CompactShelfAnchor;
}
export interface CompactShelfTarget {
  index: number;
  offsetVp: number;
}
export class CompactShelfReturnState {
  private visit: CompactShelfVisit | null = null;

  save(visit: CompactShelfVisit): void {
    this.visit = visit.workspace.length > 0 ? visit : null;
  }
  take(workspace: string): CompactShelfVisit | null {
    const visit: CompactShelfVisit | null = this.visit;
    this.visit = null;
    return visit !== null && workspace.length > 0 && visit.workspace === workspace ? visit : null;
  }
  clear(): void {
    this.visit = null;
  }
}
export function compactShelfScope(
  workspace: string, filters: CompactShelfFilters, shelves: boolean[],
): string {
  return JSON.stringify([workspace, filters.environmentFilter, filters.projectFilter,
    filters.query.trim().toLowerCase(), filters.searching, filters.settledLimit, shelves]);
}
export function resolveCompactShelfTarget(
  anchor: CompactShelfAnchor, scope: string, rows: string[],
): CompactShelfTarget | null {
  if (anchor.scope !== scope) {
    return null;
  }
  const original: number = anchor.row.length > 0 ? rows.indexOf(anchor.row) : -1;
  if (original >= 0) {
    return { index: original, offsetVp: Number.isFinite(anchor.offsetVp) ? Math.max(0, anchor.offsetVp) : 0 };
  }
  // Only neighboring original rows are safe fallbacks; a raw old index is not.
  const next: number = anchor.nextRow.length > 0 ? rows.indexOf(anchor.nextRow) : -1;
  const previous: number = anchor.previousRow.length > 0 ? rows.indexOf(anchor.previousRow) : -1;
  const fallback: number = next >= 0 ? next : previous;
  return fallback >= 0 ? { index: fallback, offsetVp: 0 } : null;
}
