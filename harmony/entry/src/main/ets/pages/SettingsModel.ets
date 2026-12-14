/** One paired environment kept on-device for the Environments list. */
export interface SavedEnvironmentSummary {
  environmentId: string;
  httpBaseUrl: string;
  label: string;
  expiresAtMs: number;
  pinned: boolean;
}

/**
 * Live row state for Settings > Environments, mirroring iOS ConnectionEnvironmentRow:
 * status dot (connected/connecting/reconnecting/offline/error/off), machine glyph, enable switch.
 */
export interface EnvironmentRowState {
  environmentId: string;
  enabled: boolean;
  pinned: boolean;
  state: string;
  statusText: string;
  statusIsError: boolean;
  machineKind: string;
}

/**
 * Row, section and search model for the native Settings screen.
 *
 * Source: apps/mobile/src/features/settings/SettingsRouteScreen.tsx (list order and labels)
 * and settings-search.ts (search keywords). A row only exists here when the Harmony client
 * has a real page behind it; iOS-only pages are reported as gaps instead of being faked.
 */

export type SettingsPageName =
  | 'list'
  | 'environment'
  | 'environment-detail'
  | 'notifications'
  | 'navigation'
  | 'storage'
  | 'diagnostics'
  | 'providers'
  | 'threads'
  | 'scheduled-tasks'
  | 'projects'
  | 'worktrees'
  | 'workflows'
  | 'voice'
  | 'appearance'
  | 'language'
  | 'chat'
  | 'about'
  | 'project-license';

export interface SettingsRowDefinition {
  id: string;
  page: string;
  icon: string;
  label: string;
  keywords: string[];
}

export interface SettingsSectionDefinition {
  key: string;
  title: string;
  rowIds: string[];
}

export interface SettingsSectionView {
  key: string;
  title: string;
  rows: SettingsListRow[];
}

export interface SettingsListRow {
  id: string;
  page: string;
  icon: string;
  label: string;
  value: string;
  section: string;
  keywords: string[];
}

export interface SettingsRowValues {
  environmentLabel: string;
  providerCount: number;
  projectCount: number;
  archivedCount: number;
}

const ROW_DEFINITIONS: SettingsRowDefinition[] = [
  {
    id: 'environments',
    page: 'environment',
    icon: 'desktop',
    label: 'Environments',
    // settings-search.ts: SettingsEnvironments
    keywords: ['servers', 'connections', 'pair', 'add environment', 'remote', 'tailscale', 'environment'],
  },
  {
    id: 'language',
    page: 'language',
    icon: 'globe',
    label: 'Language',
    keywords: ['language', 'locale', 'chinese', 'english', '中文', '语言'],
  },
  {
    id: 'appearance',
    page: 'appearance',
    icon: 'brush',
    label: 'Appearance',
    // settings-search.ts: SettingsAppearance
    keywords: [
      'appearance',
      'theme',
      'dark mode',
      'light mode',
      'text size',
      'controls',
      'composer',
      'layout',
      'display',
    ],
  },
  {
    id: 'chat',
    page: 'chat',
    icon: 'chat',
    label: 'Chat',
    // settings-search.ts: SettingsFollowUp
    keywords: [
      'chat',
      'follow-up',
      'follow up',
      'queue',
      'steer',
      'send while running',
      'turn behavior',
    ],
  },
  {
    id: 'voice',
    page: 'voice',
    icon: 'mic',
    label: 'Voice',
    // settings-search.ts: SettingsVoice
    keywords: [
      'microphone',
      'dictation',
      'transcription',
      'transcribe',
      'this device',
      'on-device',
      'audio input',
      'language',
    ],
  },
  {
    id: 'providers',
    page: 'providers',
    icon: 'person',
    label: 'Providers',
    // settings-search.ts: SettingsProviderAccounts
    keywords: ['provider accounts', 'codex', 'claude', 'cursor', 'opencode', 'sign in', 'login', 'auth'],
  },
  {
    id: 'threads',
    page: 'threads',
    icon: 'threads',
    label: 'Threads',
    // settings-search.ts: SettingsThreads
    keywords: [
      'new threads',
      'default workspace',
      'default permissions',
      'access',
      'response streaming',
      'browser access',
      'auto-settle',
      'settle',
      'snooze',
      'usage limits',
      'auto-resume',
      'thread behavior',
    ],
  },
  {
    id: 'scheduled-tasks',
    page: 'scheduled-tasks',
    icon: 'bell',
    label: 'Scheduled Tasks',
    keywords: ['scheduled', 'cron', 'timer', 'automation', 'recurring', 'tasks', 'webhook'],
  },
  {
    id: 'projects',
    page: 'projects',
    icon: 'folder',
    label: 'Projects',
    // settings-search.ts: SettingsProjectOverview
    keywords: ['project', 'overview', 'checkouts', 'workspace'],
  },
  {
    id: 'worktrees',
    page: 'worktrees',
    icon: 'folder',
    label: 'Worktrees',
    keywords: ['worktree', 'branch', 'origin', 'submodules', 'local', 'auto-pull', 'git'],
  },
  {
    id: 'notifications',
    page: 'notifications',
    icon: 'bell',
    label: 'Notifications',
    keywords: ['notifications', 'push', 'alerts', 'permission', 'badge', 'sound', 'agc'],
  },
  {
    id: 'navigation',
    page: 'navigation',
    icon: 'compass',
    label: 'Navigation',
    keywords: ['navigation', 'tabs', 'swipe', 'gestures', 'sidebar', 'start tab'],
  },
  {
    id: 'storage',
    page: 'storage',
    icon: 'folder',
    label: 'Client Storage',
    keywords: ['storage', 'cache', 'clear', 'reset', 'drafts', 'local data'],
  },
  {
    id: 'diagnostics',
    page: 'diagnostics',
    icon: 'info',
    label: 'Diagnostics',
    keywords: ['diagnostics', 'debug', 'logs', 'websocket', 'ping', 'protocol', 'copy'],
  },
  {
    id: 'workflows',
    page: 'workflows',
    icon: 'clock',
    label: 'Workflow Runs',
    keywords: ['workflows', 'runs', 'timeline', 'steps', 'automation'],
  },
  {
    id: 'about',
    page: 'about',
    icon: 'info',
    label: 'About',
    // settings-search.ts: SettingsAbout
    keywords: ['version', 'diagnostics', 'cache', 'legal', 'privacy', 'terms', 'open source licenses', 'about'],
  },
  {
    id: 'archive',
    page: 'archive',
    icon: 'archive',
    label: 'Archive',
    // settings-search.ts: SettingsArchive
    keywords: ['archive', 'archived', 'settled', 'hidden threads', 'closed threads'],
  },
];

/** Same grouping as the iOS Settings list, limited to the pages this client implements. */
const SECTION_DEFINITIONS: SettingsSectionDefinition[] = [
  { key: 'connections', title: 'Connections', rowIds: ['environments'] },
  { key: 'device', title: '', rowIds: ['appearance', 'language', 'notifications', 'chat', 'navigation', 'voice'] },
  { key: 'agents', title: 'Agents', rowIds: ['providers', 'threads', 'scheduled-tasks', 'workflows'] },
  { key: 'code', title: 'Code', rowIds: ['projects', 'worktrees'] },
  { key: 'about', title: '', rowIds: ['storage', 'diagnostics', 'about', 'archive'] },
];

function rowDefinitionById(id: string): SettingsRowDefinition | null {
  for (let i: number = 0; i < ROW_DEFINITIONS.length; i++) {
    if (ROW_DEFINITIONS[i].id === id) {
      return ROW_DEFINITIONS[i];
    }
  }
  return null;
}

function rowValue(id: string, values: SettingsRowValues): string {
  if (id === 'environments') {
    return values.environmentLabel;
  }
  if (id === 'providers') {
    return values.providerCount > 0 ? `${values.providerCount}` : '';
  }
  if (id === 'projects') {
    return values.projectCount > 0 ? `${values.projectCount}` : '';
  }
  if (id === 'archive') {
    return values.archivedCount > 0 ? `${values.archivedCount}` : '';
  }
  return '';
}

export function buildSettingsSections(values: SettingsRowValues): SettingsSectionView[] {
  const sections: SettingsSectionView[] = [];
  for (let s: number = 0; s < SECTION_DEFINITIONS.length; s++) {
    const definition: SettingsSectionDefinition = SECTION_DEFINITIONS[s];
    const rows: SettingsListRow[] = [];
    for (let r: number = 0; r < definition.rowIds.length; r++) {
      const row: SettingsRowDefinition | null = rowDefinitionById(definition.rowIds[r]);
      if (row === null) {
        continue;
      }
      rows.push({
        id: row.id,
        page: row.page,
        icon: row.icon,
        label: row.label,
        value: rowValue(row.id, values),
        section: definition.title,
        keywords: row.keywords,
      });
    }
    if (rows.length > 0) {
      sections.push({ key: definition.key, title: definition.title, rows: rows });
    }
  }
  return sections;
}

function rowMatches(row: SettingsListRow, sectionTitle: string, terms: string[]): boolean {
  let haystack: string = row.label.toLowerCase();
  haystack += ` ${sectionTitle.toLowerCase()}`;
  for (let i: number = 0; i < row.keywords.length; i++) {
    haystack += ` ${row.keywords[i].toLowerCase()}`;
  }
  for (let t: number = 0; t < terms.length; t++) {
    if (terms[t].length > 0 && haystack.indexOf(terms[t]) < 0) {
      return false;
    }
  }
  return true;
}

/** Keeps the rows matching every word of the query and drops sections left empty. */
export function filterSettingsSections(sections: SettingsSectionView[], query: string): SettingsSectionView[] {
  const normalized: string = query.trim().toLowerCase();
  if (normalized.length === 0) {
    return sections;
  }
  const terms: string[] = normalized.split(' ');
  const kept: SettingsSectionView[] = [];
  for (let s: number = 0; s < sections.length; s++) {
    const section: SettingsSectionView = sections[s];
    const rows: SettingsListRow[] = [];
    for (let r: number = 0; r < section.rows.length; r++) {
      if (rowMatches(section.rows[r], section.title, terms)) {
        rows.push(section.rows[r]);
      }
    }
    if (rows.length > 0) {
      kept.push({ key: section.key, title: section.title, rows: rows });
    }
  }
  return kept;
}

/** "https://t3.example.com/" -> "t3.example.com" */
export function formatHostLabel(baseUrl: string): string {
  let value: string = baseUrl.trim();
  const schemeAt: number = value.indexOf('://');
  if (schemeAt >= 0) {
    value = value.substring(schemeAt + 3);
  }
  const slashAt: number = value.indexOf('/');
  if (slashAt >= 0) {
    value = value.substring(0, slashAt);
  }
  return value;
}

export function formatConnectionPhaseLabel(phase: string): string {
  if (phase === 'connected') {
    return 'Connected';
  }
  if (phase === 'connecting') {
    return 'Connecting…';
  }
  if (phase === 'pairing') {
    return 'Pairing…';
  }
  if (phase === 'disconnected') {
    return 'Reconnecting…';
  }
  if (phase === 'failed') {
    return 'Connection failed';
  }
  return 'Not connected';
}

function padTwo(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function formatDay(epochMs: number): string {
  const date: Date = new Date(epochMs);
  return `${date.getFullYear()}-${padTwo(date.getMonth() + 1)}-${padTwo(date.getDate())}`;
}

export function formatCredentialExpiryLabel(expiresAtMs: number, nowMs: number): string {
  if (expiresAtMs <= 0) {
    return 'Not paired';
  }
  if (expiresAtMs <= nowMs) {
    return 'Expired';
  }
  return `Expires ${formatDay(expiresAtMs)}`;
}

export function formatRuntimeModeLabel(mode: string): string {
  switch (mode) {
    case 'approval-required':
      return 'Supervised';
    case 'auto-accept-edits':
      return 'Auto-accept edits';
    case 'auto':
      return 'Auto';
    case 'full-access':
      return 'Full access';
    default:
      return mode.length > 0 ? mode : '—';
  }
}

/** apps/web/src/components/settings/SettingsPanels.tsx RESPONSE_STREAMING_MODE_LABELS */
export function formatStreamingModeLabel(mode: string): string {
  switch (mode) {
    case 'turn':
      return 'Wait for the full response';
    case 'paragraph':
      return 'Show finished paragraphs';
    default:
      return mode.length > 0 ? mode : '—';
  }
}

export function formatAutoSettleDaysLabel(days: number | null): string {
  if (days === null) {
    return 'Off';
  }
  return days === 1 ? 'After 1 day' : `After ${days} days`;
}

/** Picker copy for the editable Threads page; the wire values stay `turn` / `paragraph`. */
export function formatStreamingChoiceLabel(mode: string): string {
  return mode === 'turn' ? 'Whole turn' : 'Paragraph';
}

export function formatAutoSettleChoiceLabel(days: number | null): string {
  if (days === null) {
    return 'Off';
  }
  return days === 1 ? '1 day' : `${days} days`;
}

export function formatFollowUpBehaviorLabel(mode: string): string {
  return mode === 'steer' ? 'Steer active turn' : 'Queue after active';
}

export function formatThreadEnvModeLabel(mode: string): string {
  if (mode === 'worktree') {
    return 'New worktree';
  }
  if (mode === 'local') {
    return 'Local workspace';
  }
  return 'Default (inherit)';
}

export function formatWorktreeSubmodulesLabel(mode: string): string {
  if (mode === 'recursive') {
    return 'Recursive';
  }
  if (mode === 'top-level') {
    return 'Top-level only';
  }
  if (mode === 'none') {
    return 'None';
  }
  return 'Default (inherit)';
}

export function onOffLabel(value: boolean): string {
  return value ? 'On' : 'Off';
}


export function savedEnvironmentDisplayHost(baseUrl: string): string {
  const url: string = baseUrl.trim();
  let offset: number = 0;
  if (url.startsWith('https://')) {
    offset = 8;
  } else if (url.startsWith('http://')) {
    offset = 7;
  } else {
    return '';
  }
  const host: string = url.substring(offset).split(/[/?#]/, 1)[0];
  if (!/^([A-Za-z0-9.-]+|\[[a-fA-F0-9:.]+\])(:[0-9]+)?$/.test(host)) {
    return '';
  }
  return host;
}

export function savedEnvironmentDisplayName(environment: SavedEnvironmentSummary): string {
  const label: string = environment.label.trim();
  if (label.length > 0 && !label.includes('://')) {
    return label;
  }
  const host: string = savedEnvironmentDisplayHost(environment.httpBaseUrl);
  return host.length > 0 ? host : 'Saved environment';
}

export function findSavedEnvironmentDetail(
  environmentId: string,
  environments: SavedEnvironmentSummary[],
): SavedEnvironmentSummary | null {
  if (environmentId.length === 0 || environmentId !== environmentId.trim()) {
    return null;
  }
  let resolved: SavedEnvironmentSummary | null = null;
  for (let i: number = 0; i < environments.length; i += 1) {
    if (environments[i].environmentId === environmentId) {
      if (resolved !== null) {
        return null;
      }
      resolved = environments[i];
    }
  }
  return resolved;
}
