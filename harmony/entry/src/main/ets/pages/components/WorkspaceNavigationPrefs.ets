export const WORKSPACE_NAVIGATION_PREFS_KEY: string = 't3WorkspaceNavigationPrefs';
export const WORKSPACE_NAVIGATION_DEFAULTS: string = 'threads,pulls,issues,usage|';

// Mirrors iOS NAVIGATION_TAB_ORDER: workflows is an unlisted/soft-launch tab left out of the dock.
const WORKSPACE_ITEMS: string[] = ['threads', 'pulls', 'issues', 'usage'];

export interface WorkspaceNavigationPrefs {
  order: string[];
  hidden: string[];
}

function knownNavigationItems(value: string): string[] {
  const result: string[] = [];
  for (const item of value.split(',')) {
    if (WORKSPACE_ITEMS.includes(item) && !result.includes(item)) {
      result.push(item);
    }
  }
  return result;
}

export function readWorkspaceNavigationPrefs(encoded: string): WorkspaceNavigationPrefs {
  const parts: string[] = encoded.length <= 128 ? encoded.split('|') : [];
  const order: string[] = knownNavigationItems(parts.length === 2 ? parts[0] : '');
  for (const item of WORKSPACE_ITEMS) {
    if (!order.includes(item)) {
      order.push(item);
    }
  }
  const hidden: string[] = knownNavigationItems(parts.length === 2 ? parts[1] : '')
    .filter((item: string): boolean => item !== 'threads');
  return { order: order, hidden: hidden };
}

function encodeWorkspaceNavigationPrefs(prefs: WorkspaceNavigationPrefs): string {
  return prefs.order.join(',') + '|' + prefs.hidden.join(',');
}

export function moveWorkspaceNavigationTab(encoded: string, tab: string, direction: number): string {
  const prefs: WorkspaceNavigationPrefs = readWorkspaceNavigationPrefs(encoded);
  const position: number = prefs.order.indexOf(tab);
  const next: number = position + direction;
  if ((direction !== -1 && direction !== 1) || position < 0 || next < 0 || next >= prefs.order.length) {
    return encodeWorkspaceNavigationPrefs(prefs);
  }
  prefs.order[position] = prefs.order[next];
  prefs.order[next] = tab;
  return encodeWorkspaceNavigationPrefs(prefs);
}

export function setWorkspaceNavigationTabVisible(encoded: string, tab: string, visible: boolean): string {
  const prefs: WorkspaceNavigationPrefs = readWorkspaceNavigationPrefs(encoded);
  prefs.hidden = prefs.hidden.filter((item: string): boolean => item !== tab);
  if (!visible && tab !== 'threads' && WORKSPACE_ITEMS.includes(tab)) {
    prefs.hidden.push(tab);
  }
  return encodeWorkspaceNavigationPrefs(prefs);
}

/**
 * Mirrors iOS sharedSlotAbsentee: pull requests and issues share one slot in the bottom tab bar.
 * The currently open one holds the slot (or pulls by default), and the other is omitted from the bar.
 */
export function sharedSlotAbsenteeTab(selectedPage: string, lastSharedTab: string): string {
  if (selectedPage === 'issues') {
    return 'pulls';
  }
  if (selectedPage === 'pull-requests') {
    return 'issues';
  }
  return lastSharedTab === 'issues' ? 'pulls' : 'issues';
}

export function visibleWorkspaceNavigationTabs(encoded: string, selectedPage: string = '', lastSharedTab: string = 'pulls'): string[] {
  const prefs: WorkspaceNavigationPrefs = readWorkspaceNavigationPrefs(encoded);
  const absentee: string = sharedSlotAbsenteeTab(selectedPage, lastSharedTab);
  return prefs.order
    .filter((item: string): boolean => !prefs.hidden.includes(item) && item !== absentee)
    .slice(0, 3);
}

export function resolveWorkspaceStartTab(encoded: string, requested: string): string {
  const prefs: WorkspaceNavigationPrefs = readWorkspaceNavigationPrefs(encoded);
  const enabled: string[] = prefs.order.filter((item: string): boolean => !prefs.hidden.includes(item));
  return enabled.includes(requested) ? requested : 'threads';
}
