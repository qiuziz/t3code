/**
 * Pure presentation helpers for the thread list and the thread feed. Nothing
 * here touches ArkUI, so the mappings stay runnable outside the app.
 */

import { ThreadSummary } from '../../state/ThreadStore';
import { UnsentTaskDraft } from '../../state/UnsentDraftsStore';
import { IosTheme } from './IosTheme';
import { ThreadSwipePolicy } from './ThreadListSwipePolicy';

export const SETTLED_INITIAL_COUNT: number = 10;
export const SETTLED_PAGE_COUNT: number = 25;

/** Runtime statuses that mean a turn is still in flight. */
const WORKING_RUNTIME_STATUSES: string[] = ['preparing', 'queued', 'starting', 'running', 'waiting'];

export type ThreadListSectionKind = 'unsent' | 'pinned' | 'active' | 'working' | 'snoozed' | 'settled';
export type ThreadListRowVariant = 'card' | 'slim';
export type ThreadListPane = 'sidebar' | 'screen';
export type ThreadListEntryKind = 'section' | 'unsent' | 'thread' | 'show-more';
export type ThreadListStatusKind =
  | 'approval'
  | 'input'
  | 'request'
  | 'working'
  | 'waiting'
  | 'failed'
  | 'limited'
  | 'done'
  | 'ready';

export interface ThreadMetadata {
  projectKey: string;
  projectLabel: string;
  environmentKey: string;
  environmentLabel: string;
  branch: string;
  isPinned: boolean;
  isSettled: boolean;
  isSnoozed: boolean;
  isArchived: boolean;
  snoozedUntil: string;
  lastError: string;
  lastErrorClass: string;
  /** The provider instance the shell named; empty when it named none. */
  providerInstanceId: string;
  /** The provider name the row shows under the title. */
  providerLabel: string;
  /** The initials the provider chip draws. */
  providerBadgeText: string;
  /** Shell pull request links JSON (ThreadSummary.pullRequestsJson); empty when none. */
  pullRequestsJson?: string;
  /** The status the row badges on, after the iOS row-status downgrades. */
  status: ThreadListStatusKind;
  /**
   * The status before the "already seen" downgrade. iOS keeps the failure row visible
   * after the user opened the thread, so the error line follows this one.
   */
  rawStatus: ThreadListStatusKind;
  /** Working and waiting rows recede to 0.55 opacity. */
  recede: boolean;
  /** The working or waiting timer; empty when the row shows no timer. */
  durationText: string;
  /** The activity timestamp the row shows when no badge takes its place. */
  activityAt: string;
}

/** The trailing slot of a thread row; pin, badge and time never share it. */
export interface RowTrailingSlot {
  showPin: boolean;
  showStatusIcon: boolean;
  showBadge: boolean;
  badgeLabel: string;
  badgeColor: string;
  timeText: string;
}

export interface FilterOption {
  key: string;
  label: string;
  /** NativeIcons name of the environment's machine (iOS home-list-filter-menu icon). */
  icon?: string;
}

export interface ThreadFilterOptionsResult {
  environments: FilterOption[];
  projects: FilterOption[];
}

export interface ThreadStatusBadge {
  kind: ThreadListStatusKind;
  /** Empty for the icon-only working and waiting badges. */
  label: string;
  color: string;
  showLabel: boolean;
}

export interface SnoozePresetOption {
  id: string;
  label: string;
  whenLabel: string;
  snoozedUntil: string;
}

export interface ThreadListEntry {
  kind: ThreadListEntryKind;
  renderKey: string;
  swipePresentation?: ThreadSwipePolicy;
  sectionKind: ThreadListSectionKind;
  sectionLabel: string;
  sectionCount: number;
  sectionExpanded: boolean;
  thread: ThreadSummary | null;
  metadata: ThreadMetadata | null;
  draft: UnsentTaskDraft | null;
  draftHostLabel: string;
  variant: ThreadListRowVariant;
  pane: ThreadListPane;
  selected: boolean;
  showTrailingDivider: boolean;
  hiddenSettledCount: number;
}

export interface ThreadListBuildInput {
  threads: ThreadSummary[];
  selectedThreadId: string;
  selectedEnvironmentKey: string;
  selectedProjectKey: string;
  searchQuery: string;
  settledLimit: number;
  workingExpanded: boolean;
  snoozedExpanded: boolean;
  settledExpanded: boolean;
  pane: ThreadListPane;
  fallbackHostLabel?: string;
  unsentDrafts?: UnsentTaskDraft[];
  unsentExpanded?: boolean;
  nowMs?: number;
  /** Older settled rows trimmed from the shell snapshot (iOS Settled (N) count). */
  unloadedSettledCount?: number;
}

export interface ThreadListBuildResult {
  entries: ThreadListEntry[];
  totalVisibleThreads: number;
  totalVisibleUnsent: number;
  totalNonArchivedThreads: number;
  totalSettled: number;
  hiddenSettledCount: number;
}

export class ThreadListDataSource implements IDataSource {
  private items: ThreadListEntry[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): ThreadListEntry {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const idx: number = this.listeners.indexOf(listener);
    if (idx >= 0) {
      this.listeners.splice(idx, 1);
    }
  }

  replaceData(nextItems: ThreadListEntry[]): void {
    this.items = nextItems.slice();
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}

function asNonEmptyString(value: string | null | undefined): string {
  if (typeof value !== 'string') {
    return '';
  }
  return value.trim();
}

/** NaN marks an unparseable stamp, the way Date.parse does, so comparisons stay NaN-safe. */
function parseTimestamp(iso: string): number {
  if (iso.length === 0) {
    return Number.NaN;
  }
  const ms: number = Date.parse(iso);
  return Number.isNaN(ms) ? Number.NaN : ms;
}

function parseTimestampMs(iso: string): number {
  const parsed: number = parseTimestamp(iso);
  return Number.isNaN(parsed) ? 0 : parsed;
}

function compareIsoDesc(left: string, right: string): number {
  const leftMs: number = parseTimestampMs(left);
  const rightMs: number = parseTimestampMs(right);
  if (leftMs !== 0 || rightMs !== 0) {
    return rightMs - leftMs;
  }
  if (left === right) {
    return 0;
  }
  return right > left ? 1 : -1;
}

/** The runtime request kind that means the agent is waiting for the user to answer. */
const REQUEST_KIND_USER_INPUT: string = 'user_input';
/** An auth refresh is a machine request, not something the user answers. */
const REQUEST_KIND_AUTH_REFRESH: string = 'auth_refresh';

function hasPendingApprovals(thread: ThreadSummary): boolean {
  const kind: string = thread.pendingRuntimeRequestKind;
  return kind.length > 0 && kind !== REQUEST_KIND_USER_INPUT && kind !== REQUEST_KIND_AUTH_REFRESH;
}

function hasPendingUserInput(thread: ThreadSummary): boolean {
  return thread.pendingRuntimeRequestKind === REQUEST_KIND_USER_INPUT;
}

/**
 * The moment a failure happened, or '' when the thread has not failed. Mirrors
 * failureEdgeAt in packages/client-runtime/src/state/threadSettled.ts.
 */
function failureEdgeAt(thread: ThreadSummary): string {
  if (thread.runtimeStatus !== 'failed' && thread.runtimeStatus !== 'error') {
    return '';
  }
  if (thread.latestRunStatus === 'failed') {
    return thread.latestRunCompletedAt;
  }
  return thread.updatedAt;
}

/**
 * A snoozed thread wakes early when it needs the user or fails afresh.
 * Mirrors threadRaisedHandWhileSnoozed in threadSettled.ts.
 */
function threadRaisedHandWhileSnoozed(thread: ThreadSummary): boolean {
  if (hasPendingApprovals(thread)) {
    return true;
  }
  if (hasPendingUserInput(thread)) {
    const questionAt: number = parseTimestamp(thread.pendingRuntimeRequestCreatedAt);
    const snoozedAt: number = parseTimestamp(thread.snoozedAt);
    if (!(questionAt <= snoozedAt)) {
      return true;
    }
  }
  if (thread.pendingGuestMessageCount > 0) {
    return true;
  }
  const failedAt: string = failureEdgeAt(thread);
  if (failedAt.length === 0) {
    return false;
  }
  const snoozedAt: number = parseTimestamp(thread.snoozedAt);
  if (Number.isNaN(snoozedAt)) {
    return true;
  }
  const failedAtMs: number = parseTimestamp(failedAt);
  return Number.isNaN(failedAtMs) ? false : failedAtMs > snoozedAt;
}

/** A snooze only holds while its wake time is ahead and nothing asked for the user. */
function isEffectivelySnoozed(thread: ThreadSummary, nowMs: number): boolean {
  const until: string = thread.snoozedUntil;
  if (until.length === 0) {
    return false;
  }
  const wakeAtMs: number = parseTimestamp(until);
  if (Number.isNaN(wakeAtMs) || wakeAtMs <= nowMs) {
    return false;
  }
  return !threadRaisedHandWhileSnoozed(thread);
}

/** The status the runtime reports, before the row-status downgrades. */
function resolveRuntimeStatus(thread: ThreadSummary): ThreadListStatusKind {
  if (hasPendingApprovals(thread)) {
    return 'approval';
  }
  if (hasPendingUserInput(thread)) {
    return 'input';
  }
  if (thread.pendingGuestMessageCount > 0) {
    return 'request';
  }
  if (thread.runtimeStatus === 'running' && thread.blockedOnThreadWait) {
    return 'waiting';
  }
  if (WORKING_RUNTIME_STATUSES.indexOf(thread.runtimeStatus) >= 0) {
    return 'working';
  }
  if (thread.runtimeStatus === 'idle') {
    return 'waiting';
  }
  if (thread.runtimeStatus === 'failed') {
    return thread.lastErrorClass === 'usage_limit' ? 'limited' : 'failed';
  }
  return 'ready';
}

/** The last timestamp a run can be dated by, newest source first. */
function latestRunEndedAt(thread: ThreadSummary): string {
  if (thread.latestRunCompletedAt.length > 0) {
    return thread.latestRunCompletedAt;
  }
  if (thread.latestRunStartedAt.length > 0) {
    return thread.latestRunStartedAt;
  }
  return thread.latestRunRequestedAt;
}

/** A failure the user already opened settles to ready, like Done. */
function hasUnseenRunFailure(thread: ThreadSummary): boolean {
  if (thread.latestRunStatus !== 'failed') {
    return false;
  }
  if (thread.lastVisitedAt.length === 0) {
    return true;
  }
  const failedAtMs: number = parseTimestampMs(latestRunEndedAt(thread));
  const visitedAtMs: number = parseTimestampMs(thread.lastVisitedAt);
  if (failedAtMs === 0 || visitedAtMs === 0) {
    return true;
  }
  return failedAtMs > visitedAtMs;
}

/** A run that finished after the last visit is worth a Done badge. */
function hasUnseenCompletion(thread: ThreadSummary): boolean {
  if (thread.latestRunStatus.length === 0) {
    return false;
  }
  if (thread.latestRunStatus === 'interrupted' || thread.latestRunStatus === 'cancelled') {
    return false;
  }
  if (thread.latestRunCompletedAt.length === 0) {
    return false;
  }
  if (thread.lastVisitedAt.length === 0) {
    return false;
  }
  const completedAtMs: number = parseTimestampMs(thread.latestRunCompletedAt);
  if (completedAtMs === 0) {
    return false;
  }
  const visitedAtMs: number = parseTimestampMs(thread.lastVisitedAt);
  if (visitedAtMs === 0) {
    return true;
  }
  return completedAtMs > visitedAtMs;
}

function resolveRowStatus(thread: ThreadSummary): ThreadListStatusKind {
  const status: ThreadListStatusKind = resolveRuntimeStatus(thread);
  if (status !== 'failed') {
    return status;
  }
  if (thread.latestRunStatus !== 'failed') {
    return 'ready';
  }
  return hasUnseenRunFailure(thread) ? status : 'ready';
}

/** The clock a working row counts from. */
function resolveWorkingStartedAt(thread: ThreadSummary): string {
  if (thread.activityRunStartedAt.length > 0) {
    return thread.activityRunStartedAt;
  }
  const runIsActive: boolean =
    thread.activeRunId.length > 0 &&
    thread.activeRunId === thread.latestRunId &&
    thread.latestRunCompletedAt.length === 0;
  if (!runIsActive) {
    return '';
  }
  return thread.latestRunStartedAt.length > 0 ? thread.latestRunStartedAt : thread.latestRunRequestedAt;
}

/** The compact elapsed label iOS puts next to the working and waiting icons. */
export function formatDurationLabel(elapsedMs: number): string {
  const seconds: number = Math.max(0, Math.floor(elapsedMs / 1000));
  if (seconds < 60) {
    return `${seconds}s`;
  }
  const minutes: number = Math.floor(seconds / 60);
  if (minutes < 60) {
    return `${minutes}m`;
  }
  return `${Math.floor(minutes / 60)}h ${minutes % 60}m`;
}

/** The compact relative time iOS shows in the row's trailing slot. */
export function formatRelativeTimeLabel(isoString: string, nowMs: number = Date.now()): string {
  const trimmed: string = isoString.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const ts: number = parseTimestamp(trimmed);
  if (Number.isNaN(ts)) {
    return '<1m';
  }
  const diffSec: number = Math.max(0, Math.floor((nowMs - ts) / 1000));
  if (diffSec < 60) {
    return '<1m';
  }
  const diffMin: number = Math.floor(diffSec / 60);
  if (diffMin < 60) {
    return `${diffMin}m`;
  }
  const diffHour: number = Math.floor(diffMin / 60);
  if (diffHour < 24) {
    return `${diffHour}h`;
  }
  return `${Math.floor(diffHour / 24)}d`;
}

/** The newest activity stamp the row can show; updatedAt is the floor. */
function resolveActivityAt(thread: ThreadSummary): string {
  let latest: string = thread.updatedAt;
  let latestMs: number = parseTimestampMs(latest);
  const candidates: string[] = [
    thread.latestUserMessageAt,
    thread.latestRunRequestedAt,
    thread.latestRunStartedAt,
    thread.latestRunCompletedAt,
  ];
  for (let i: number = 0; i < candidates.length; i++) {
    const candidateMs: number = parseTimestampMs(candidates[i]);
    if (candidateMs > latestMs) {
      latest = candidates[i];
      latestMs = candidateMs;
    }
  }
  return latest;
}

/**
 * Aligns with STATUS_LABEL_BY_STATUS in apps/mobile/src/features/threads/thread-list-v2-items.tsx.
 * Working and waiting carry only an icon and a timer, so their label stays empty.
 */
export function resolveThreadStatusBadge(status: ThreadListStatusKind): ThreadStatusBadge {
  switch (status) {
    case 'approval':
      return { kind: status, label: 'Approval', color: IosTheme.WARNING_FG, showLabel: true };
    case 'input':
      return { kind: status, label: 'Input', color: IosTheme.INDIGO, showLabel: true };
    case 'request':
      return { kind: status, label: 'Request', color: IosTheme.FUCHSIA, showLabel: true };
    case 'working':
      return { kind: status, label: 'Working', color: IosTheme.SKY, showLabel: true };
    case 'waiting':
      return { kind: status, label: 'Waiting', color: IosTheme.FOREGROUND_TERTIARY, showLabel: true };
    case 'failed':
      return { kind: status, label: 'Failed', color: IosTheme.DANGER_FG, showLabel: true };
    case 'limited':
      return { kind: status, label: 'Limited', color: IosTheme.WARNING_FG, showLabel: true };
    case 'done':
      return { kind: status, label: 'Done', color: IosTheme.EMERALD, showLabel: true };
    default:
      return { kind: 'ready', label: '', color: IosTheme.FOREGROUND_TERTIARY, showLabel: false };
  }
}

/**
 * The provider name the row shows. The shell snapshot carries the instance id
 * only, so the id doubles as the name.
 */
export function formatProviderLabel(providerInstanceId: string): string {
  const raw: string = providerInstanceId.trim();
  if (raw.length === 0) {
    return "";
  }
  const lower: string = raw.toLowerCase();
  if (lower === "acpregistry_cbc" || lower === "codebuddy") {
    return "CodeBuddy";
  }
  if (lower === "acpregistry_qiuqiu" || lower === "qiuqiu") {
    return "秘秋秋";
  }
  if (lower === "claudeagent" || lower === "claude") {
    return "Claude";
  }
  if (lower === "codex") {
    return "Codex";
  }
  if (lower.startsWith("acpregistry_")) {
    return raw.substring("acpRegistry_".length);
  }
  return raw;
}

function isProviderWordChar(code: number): boolean {
  if (code >= 0x30 && code <= 0x39) {
    return true;
  }
  if (code >= 0x41 && code <= 0x5a) {
    return true;
  }
  if (code >= 0x61 && code <= 0x7a) {
    return true;
  }
  if (code >= 0x00c0 && code <= 0x024f) {
    return true;
  }
  if (code >= 0x2e80 && code <= 0x9fff) {
    return true;
  }
  if (code >= 0xf900 && code <= 0xfaff) {
    return true;
  }
  if (code >= 0xff00 && code <= 0xffef) {
    return true;
  }
  // An apostrophe inside a word keeps the word together, like "Theo's Codex".
  return code === 0x27 || code === 0x2019;
}

/** Splits a provider name into words on punctuation and camel-case humps. */
function splitProviderWords(label: string): string[] {
  const words: string[] = [];
  let current: string = '';
  for (let i: number = 0; i < label.length; i++) {
    const code: number = label.charCodeAt(i);
    const isUpper: boolean = code >= 0x41 && code <= 0x5a;
    const prevIsLower: boolean = i > 0 && label.charCodeAt(i - 1) >= 0x61 && label.charCodeAt(i - 1) <= 0x7a;
    if (isUpper && prevIsLower && current.length > 0) {
      words.push(current);
      current = '';
    }
    if (isProviderWordChar(code)) {
      current += label.charAt(i);
    } else if (current.length > 0) {
      words.push(current);
      current = '';
    }
  }
  if (current.length > 0) {
    words.push(current);
  }
  return words;
}

/**
 * Up to two initials for the provider chip. Punctuation and camel-case humps
 * split words, so "Codex (hub)" reads CH and "ClaudeProx" reads CP.
 */
export function formatProviderBadgeText(label: string): string {
  const words: string[] = splitProviderWords(label);
  if (words.length === 0) {
    return '';
  }
  if (words.length === 1) {
    return words[0].substring(0, 2).toUpperCase();
  }
  return (words[0].substring(0, 1) + words[1].substring(0, 1)).toUpperCase();
}

/** A stable chip color so one provider always reads the same. */
export function resolveProviderBadgeColor(label: string): string {
  const palette: string[] = [
    '#2563EB',
    '#EA580C',
    '#16A34A',
    '#7C3AED',
    '#0891B2',
    '#DB2777',
    '#B45309',
    '#4F46E5',
  ];
  if (label.length === 0) {
    return palette[0];
  }
  let hash: number = 0;
  for (let i: number = 0; i < label.length; i++) {
    hash = (hash * 31 + label.charCodeAt(i)) % 100000;
  }
  return palette[Math.abs(hash) % palette.length];
}

/**
 * The trailing slot never mixes a pin with a badge: a pinned row shows the pin
 * and the relative time, every other row shows its status or the time.
 */
export function resolveRowTrailingSlot(metadata: ThreadMetadata, nowMs: number): RowTrailingSlot {
  const timeText: string = formatRelativeTimeLabel(metadata.activityAt, nowMs);
  if (metadata.isPinned) {
    return {
      showPin: true,
      showStatusIcon: false,
      showBadge: false,
      badgeLabel: '',
      badgeColor: '',
      timeText: timeText,
    };
  }
  const badge: ThreadStatusBadge = resolveThreadStatusBadge(metadata.status);
  if (metadata.status === 'working' || metadata.status === 'waiting') {
    return {
      showPin: false,
      showStatusIcon: true,
      showBadge: false,
      badgeLabel: '',
      badgeColor: badge.color,
      // iOS ThreadRowStatus (thread-list-v2-items.tsx:185-190, 303-316): "Working"/"Waiting" then the timer.
      timeText: metadata.durationText.length > 0 ? badge.label + ' ' + metadata.durationText : badge.label,
    };
  }
  return {
    showPin: false,
    showStatusIcon: false,
    showBadge: badge.showLabel,
    badgeLabel: badge.label,
    badgeColor: badge.color,
    timeText: timeText,
  };
}

/** The time an assistant turn took; empty when a stamp is missing. */
export function formatWorkedDuration(startIso: string, endIso: string): string {
  const startMs: number = Date.parse(startIso);
  const endMs: number = Date.parse(endIso);
  if (Number.isNaN(startMs) || Number.isNaN(endMs)) {
    return '';
  }
  const seconds: number = Math.floor((endMs - startMs) / 1000);
  if (seconds < 1) {
    return '';
  }
  if (seconds < 60) {
    return `${seconds}s`;
  }
  const minutes: number = Math.floor(seconds / 60);
  if (minutes < 60) {
    return `${minutes}m`;
  }
  return `${Math.floor(minutes / 60)}h ${minutes % 60}m`;
}

/** iOS shows the month and day without padding, then the clock time. */
/** Time only for today's messages; older ones lead with the day and month (iOS parity). */
export function formatMessageTimestamp(isoString: string, nowMs: number = Date.now()): string {
  const trimmed: string = isoString.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const parsedMs: number = Date.parse(trimmed);
  if (Number.isNaN(parsedMs)) {
    return trimmed;
  }
  const date: Date = new Date(parsedMs);
  const now: Date = new Date(nowMs);
  const hour: number = date.getHours();
  const minute: number = date.getMinutes();
  const hourText: string = hour < 10 ? `0${hour}` : `${hour}`;
  const minuteText: string = minute < 10 ? `0${minute}` : `${minute}`;
  const timeText: string = `${hourText}:${minuteText}`;
  const sameDay: boolean =
    date.getFullYear() === now.getFullYear() &&
    date.getMonth() === now.getMonth() &&
    date.getDate() === now.getDate();
  if (sameDay) {
    return timeText;
  }
  const month: number = date.getMonth() + 1;
  const day: number = date.getDate();
  if (date.getFullYear() === now.getFullYear()) {
    return `${month}/${day} ${timeText}`;
  }
  return `${month}/${day}/${date.getFullYear()} ${timeText}`;
}

function padTwoDigits(value: number): string {
  return value < 10 ? `0${value}` : `${value}`;
}

function formatClockLabel(date: Date): string {
  return `${padTwoDigits(date.getHours())}:${padTwoDigits(date.getMinutes())}`;
}

function shortWeekdayName(day: number): string {
  switch (day) {
    case 0:
      return 'Sun';
    case 1:
      return 'Mon';
    case 2:
      return 'Tue';
    case 3:
      return 'Wed';
    case 4:
      return 'Thu';
    case 5:
      return 'Fri';
    default:
      return 'Sat';
  }
}

export interface SnoozePresetSetting {
  kind: string;
  minutes?: number;
  day?: string;
  time?: string;
}

/** iOS DEFAULT_SNOOZE_PRESETS (packages/contracts/src/settings.ts:148-154). */
export const DEFAULT_SNOOZE_PRESETS: SnoozePresetSetting[] = [
  { kind: 'after', minutes: 60 },
  { kind: 'after', minutes: 180 },
  { kind: 'at', day: 'today', time: '18:00' },
  { kind: 'at', day: 'tomorrow', time: '09:00' },
  { kind: 'at', day: 'monday', time: '09:00' },
];

const SNOOZE_WEEKDAYS: string[] = ['sunday', 'monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday'];
const SNOOZE_WEEKDAY_LABELS: string[] = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];

function snoozeDurationLabel(minutes: number): string {
  if (minutes % (24 * 60) === 0) {
    const days: number = minutes / (24 * 60);
    return days === 1 ? 'In 1 day' : 'In ' + days + ' days';
  }
  if (minutes % 60 === 0) {
    const hours: number = minutes / 60;
    return hours === 1 ? 'In 1 hour' : 'In ' + hours + ' hours';
  }
  return minutes === 1 ? 'In 1 minute' : 'In ' + minutes + ' minutes';
}

/**
 * The snooze menu from the environment's snoozePresets setting (iOS resolveSnoozePresets,
 * packages/client-runtime/src/state/threadSettled.ts:234-402): soonest first, one row per wake minute,
 * then Indefinitely.
 */
export function buildSnoozePresetOptions(nowMs: number = Date.now(),
  presets: SnoozePresetSetting[] | undefined = undefined): SnoozePresetOption[] {
  const settings: SnoozePresetSetting[] = presets !== undefined && presets.length > 0 ? presets : DEFAULT_SNOOZE_PRESETS;
  const now: Date = new Date(nowMs);
  const out: SnoozePresetOption[] = [];
  for (let i: number = 0; i < settings.length; i++) {
    const setting: SnoozePresetSetting = settings[i];
    let wake: Date;
    let daysAhead: number = 0;
    let id: string;
    if (setting.kind === 'after') {
      const minutes: number = setting.minutes ?? 0;
      if (minutes <= 0) {
        continue;
      }
      wake = new Date(nowMs + minutes * 60000);
      id = 'after:' + minutes;
    } else if (setting.kind === 'at') {
      const time: string = setting.time ?? '';
      const day: string = setting.day ?? '';
      if (!/^([01]\d|2[0-3]):[0-5]\d$/.test(time)) {
        continue;
      }
      if (day === 'today') {
        daysAhead = 0;
      } else if (day === 'tomorrow') {
        daysAhead = 1;
      } else {
        const weekday: number = SNOOZE_WEEKDAYS.indexOf(day);
        if (weekday < 0) {
          continue;
        }
        daysAhead = (weekday - now.getDay() + 7) % 7 || 7;
      }
      wake = new Date(nowMs);
      wake.setDate(wake.getDate() + daysAhead);
      wake.setHours(Number(time.slice(0, 2)), Number(time.slice(3)), 0, 0);
      if (wake.getTime() <= nowMs) {
        continue;
      }
      id = 'at:' + day + ':' + time;
    } else {
      continue;
    }
    let label: string;
    if (setting.kind === 'after') {
      label = snoozeDurationLabel(setting.minutes ?? 0);
    } else if (daysAhead === 0) {
      const hour: number = Number((setting.time ?? '00:00').slice(0, 2));
      label = hour < 12 ? 'This morning' : (hour < 17 ? 'This afternoon' : 'This evening');
    } else if (daysAhead === 1) {
      label = 'Tomorrow';
    } else if (setting.day === 'monday') {
      label = 'Next week';
    } else if (setting.day === 'today' || setting.day === 'tomorrow') {
      label = '';
    } else {
      const weekday: number = SNOOZE_WEEKDAYS.indexOf(setting.day ?? '');
      label = (daysAhead === 7 ? 'Next ' : '') + SNOOZE_WEEKDAY_LABELS[weekday];
    }
    const labelNamesDay: boolean = setting.kind === 'at' && !(daysAhead > 1 && setting.day === 'monday');
    const timeText: string = formatClockLabel(wake);
    out.push({
      id: id,
      label: label,
      whenLabel: labelNamesDay || wake.toDateString() === now.toDateString()
        ? timeText
        : shortWeekdayName(wake.getDay()) + ' ' + timeText,
      snoozedUntil: wake.toISOString(),
    });
  }
  out.sort((a: SnoozePresetOption, b: SnoozePresetOption): number =>
    Math.floor(Date.parse(a.snoozedUntil) / 60000) - Math.floor(Date.parse(b.snoozedUntil) / 60000));
  const seen: number[] = [];
  const deduped: SnoozePresetOption[] = [];
  for (let i: number = 0; i < out.length; i++) {
    const minute: number = Math.floor(Date.parse(out[i].snoozedUntil) / 60000);
    if (seen.indexOf(minute) < 0) {
      seen.push(minute);
      deduped.push(out[i]);
    }
  }
  deduped.push({ id: 'indefinite', label: 'Indefinitely', whenLabel: '', snoozedUntil: '9999-12-31T23:59:59.000Z' });
  return deduped;
}

/**
 * Time until a snoozed thread wakes, as the snoozed list row shows it (iOS snoozeWakeLabel,
 * packages/client-runtime/src/state/threadSettled.ts:426-444): now / Nm / Nh / Nd, ∞ when indefinite.
 */
export function snoozeWakeLabel(snoozedUntil: string, nowMs: number = Date.now()): string {
  const wakeMs: number = Date.parse(snoozedUntil);
  if (!Number.isNaN(wakeMs) && wakeMs >= Date.parse('9999-12-31T23:59:59.000Z')) {
    return '∞';
  }
  if (Number.isNaN(wakeMs) || wakeMs <= nowMs) {
    return 'now';
  }
  const minutes: number = Math.max(1, Math.floor(wakeMs / 60000) - Math.floor(nowMs / 60000));
  if (minutes < 60) {
    return minutes + 'm';
  }
  if (minutes < 24 * 60) {
    return Math.ceil(minutes / 60) + 'h';
  }
  return Math.ceil(minutes / (24 * 60)) + 'd';
}

/**
 * Reads the shell fields the list groups, badges and times on.
 */
export function extractThreadMetadata(
  thread: ThreadSummary,
  nowMs: number,
  fallbackHostLabel: string = '',
): ThreadMetadata {
  const projectId: string = asNonEmptyString(thread.projectId);
  const projectTitle: string = asNonEmptyString(thread.projectTitle);
  const projectLabel: string = projectTitle.length > 0 ? projectTitle : projectId;
  const projectKey: string = projectId.length > 0 ? projectId : projectLabel;
  const rawEnvironmentKey: string = asNonEmptyString(thread.environmentId);
  const rawEnvironmentLabel: string = asNonEmptyString(thread.environmentLabel);
  const fallbackHost: string = asNonEmptyString(fallbackHostLabel);
  const environmentLabel: string = rawEnvironmentLabel.length > 0 ? rawEnvironmentLabel : fallbackHost;
  const environmentKey: string = rawEnvironmentKey.length > 0 ? rawEnvironmentKey : fallbackHost;
  const providerInstanceId: string = asNonEmptyString(thread.providerInstanceId);
  const providerLabel: string = formatProviderLabel(providerInstanceId);

  const rawStatus: ThreadListStatusKind = resolveRuntimeStatus(thread);
  const status: ThreadListStatusKind = resolveRowStatus(thread);
  const badgeStatus: ThreadListStatusKind = status === 'ready' && hasUnseenCompletion(thread) ? 'done' : status;

  let durationText: string = '';
  if (badgeStatus === 'working') {
    const startedAt: number = parseTimestampMs(resolveWorkingStartedAt(thread));
    if (startedAt > 0) {
      durationText = formatDurationLabel(nowMs - startedAt);
    }
  } else if (badgeStatus === 'waiting') {
    const completedAt: number = parseTimestampMs(thread.latestRunCompletedAt);
    if (completedAt > 0) {
      durationText = formatDurationLabel(nowMs - completedAt);
    }
  }

  return {
    projectKey: projectKey,
    projectLabel: projectLabel,
    environmentKey: environmentKey,
    environmentLabel: environmentLabel,
    branch: asNonEmptyString(thread.branch),
    isPinned: asNonEmptyString(thread.pinnedAt).length > 0,
    isSettled: thread.settledOverride === 'settled',
    isSnoozed: isEffectivelySnoozed(thread, nowMs),
    isArchived: asNonEmptyString(thread.archivedAt).length > 0,
    snoozedUntil: asNonEmptyString(thread.snoozedUntil),
    lastError: asNonEmptyString(thread.lastError),
    lastErrorClass: asNonEmptyString(thread.lastErrorClass),
    providerInstanceId: providerInstanceId,
    providerLabel: providerLabel,
    providerBadgeText: formatProviderBadgeText(providerLabel),
    pullRequestsJson: thread.pullRequestsJson ?? '',
    status: badgeStatus,
    rawStatus: rawStatus,
    recede: badgeStatus === 'working' || badgeStatus === 'waiting',
    durationText: durationText,
    activityAt: resolveActivityAt(thread),
  };
}

export function collectFilterOptions(
  threads: ThreadSummary[],
  nowMs: number = Date.now(),
  fallbackHostLabel: string = '',
): ThreadFilterOptionsResult {
  const envMap: Map<string, string> = new Map<string, string>();
  const projectMap: Map<string, string> = new Map<string, string>();

  for (let i: number = 0; i < threads.length; i++) {
    const meta: ThreadMetadata = extractThreadMetadata(threads[i], nowMs, fallbackHostLabel);
    if (meta.isArchived) {
      continue;
    }
    if (meta.environmentKey.length > 0 && !envMap.has(meta.environmentKey)) {
      envMap.set(meta.environmentKey, meta.environmentLabel);
    }
    if (meta.projectKey.length > 0 && !projectMap.has(meta.projectKey)) {
      const label: string = meta.projectLabel.length > 0 ? meta.projectLabel : meta.projectKey;
      projectMap.set(meta.projectKey, label);
    }
  }

  const environments: FilterOption[] = [];
  envMap.forEach((label: string, key: string) => {
    environments.push({ key: key, label: label.length > 0 ? label : key });
  });
  const projects: FilterOption[] = [];
  projectMap.forEach((label: string, key: string) => {
    projects.push({ key: key, label: label });
  });

  return {
    environments: environments,
    projects: projects,
  };
}

export function formatProjectInitial(thread: ThreadSummary, metadata: ThreadMetadata | null): string {
  const source: string = metadata !== null && metadata.projectLabel.length > 0
    ? metadata.projectLabel
    : thread.title;
  const trimmed: string = source.trim();
  if (trimmed.length === 0) {
    return 'T';
  }
  return trimmed.substring(0, 1).toUpperCase();
}

export function resolveAvatarBgColor(seed: string): string {
  const palette: string[] = IosTheme.isDark
    ? [
      '#1E1B4B',
      '#083344',
      '#052E16',
      '#422006',
      '#500724',
      '#1A1B1B',
    ]
    : [
      '#EEF2FF',
      '#ECFEFF',
      '#F0FDF4',
      '#FFFBEB',
      '#FDF2F8',
      '#F4F4F5',
    ];
  let hash: number = 0;
  for (let i: number = 0; i < seed.length; i++) {
    hash = (hash * 31 + seed.charCodeAt(i)) % 100000;
  }
  return palette[Math.abs(hash) % palette.length];
}

export function resolveAvatarTextColor(seed: string): string {
  const palette: string[] = IosTheme.isDark
    ? [
      '#A5B4FC',
      '#67E8F9',
      '#86EFAC',
      '#FCD34D',
      '#F9A8D4',
      '#D4D4D8',
    ]
    : [
      '#3730A3',
      '#155E75',
      '#166534',
      '#92400E',
      '#9D174D',
      '#3F3F46',
    ];
  let hash: number = 0;
  for (let i: number = 0; i < seed.length; i++) {
    hash = (hash * 31 + seed.charCodeAt(i)) % 100000;
  }
  return palette[Math.abs(hash) % palette.length];
}

interface ThreadWithMeta {
  thread: ThreadSummary;
  meta: ThreadMetadata;
}

function matchesSearchQuery(item: ThreadWithMeta, foldedQuery: string): boolean {
  if (foldedQuery.length === 0) {
    return true;
  }
  const t: ThreadSummary = item.thread;
  const m: ThreadMetadata = item.meta;
  if (t.title.toLowerCase().includes(foldedQuery)) {
    return true;
  }
  if (t.id.toLowerCase().includes(foldedQuery)) {
    return true;
  }
  if (m.branch.toLowerCase().includes(foldedQuery)) {
    return true;
  }
  if (m.projectLabel.toLowerCase().includes(foldedQuery)) {
    return true;
  }
  if (m.environmentLabel.toLowerCase().includes(foldedQuery)) {
    return true;
  }
  return false;
}

function shelfLabel(sectionKind: ThreadListSectionKind): string {
  switch (sectionKind) {
    case 'unsent':
      return 'Unsent';
    case 'working':
      return 'Working';
    case 'snoozed':
      return 'Snoozed';
    case 'settled':
      return 'Settled';
    default:
      return '';
  }
}

function buildThreadRenderKey(
  prefix: string,
  sectionKind: ThreadListSectionKind,
  variant: ThreadListRowVariant,
  pane: ThreadListPane,
  t: ThreadSummary,
  meta: ThreadMetadata,
  timeKey: string,
  isSelected: boolean,
  isLastInSection: boolean,
): string {
  // A shell event bumps updatedAt/activityAt on every streamed delta. Keying on them remounted
  // the row about once a second while a thread worked (rows flashed and shifted). Key on what
  // the row draws instead: the metadata minus activityAt (its label is timeKey).
  const activityAt: string = meta.activityAt;
  meta.activityAt = '';
  const drawn: string = JSON.stringify(meta);
  meta.activityAt = activityAt;
  return (
    `${prefix}:${sectionKind}:${variant}:${pane}:${t.id}:${t.title}:${t.status}:${drawn}:` +
    `${t.pinnedAt}:${t.settledOverride}:${t.snoozedUntil}:${t.snoozedAt}:${t.lastVisitedAt}:` +
    `${t.latestRunCompletedAt}:${t.archivedAt}:${t.providerInstanceId}:${t.lastError}:` +
    `${meta.environmentLabel}:${timeKey}:${meta.status}:${isSelected ? '1' : '0'}:${isLastInSection ? '0' : '1'}`
  );
}

function buildThreadEntry(
  sectionKind: ThreadListSectionKind,
  item: ThreadWithMeta,
  variant: ThreadListRowVariant,
  pane: ThreadListPane,
  selectedThreadId: string,
  nowMs: number,
  isLastInSection: boolean,
): ThreadListEntry {
  const t: ThreadSummary = item.thread;
  const isSelected: boolean = t.id === selectedThreadId;
  const timeKey: string = formatRelativeTimeLabel(item.meta.activityAt, nowMs);
  return {
    kind: 'thread',
    renderKey: buildThreadRenderKey(
      'row',
      sectionKind,
      variant,
      pane,
      t,
      item.meta,
      timeKey,
      isSelected,
      isLastInSection,
    ),
    sectionKind: sectionKind,
    sectionLabel: shelfLabel(sectionKind),
    sectionCount: 0,
    sectionExpanded: true,
    thread: t,
    metadata: item.meta,
    draft: null,
    draftHostLabel: '',
    variant: variant,
    pane: pane,
    selected: isSelected,
    showTrailingDivider: !isLastInSection,
    hiddenSettledCount: 0,
  };
}

function filterUnsentDrafts(
  drafts: UnsentTaskDraft[] | undefined,
  selectedEnvironmentKey: string,
  selectedProjectKey: string,
  foldedQuery: string,
  fallbackHostLabel: string,
): UnsentTaskDraft[] {
  if (drafts === undefined || drafts.length === 0) {
    return [];
  }
  const out: UnsentTaskDraft[] = [];
  for (let i: number = 0; i < drafts.length; i++) {
    const draft: UnsentTaskDraft = drafts[i];
    // iOS useThreadListV2 pendingTasks: environmentId === null || pendingTask.environmentId === environmentId.
    if (selectedEnvironmentKey.length > 0 && (draft.environmentId ?? '') !== selectedEnvironmentKey) {
      continue;
    }
    if (selectedProjectKey.length > 0) {
      const matchesId: boolean = draft.projectId === selectedProjectKey;
      const matchesTitle: boolean = draft.projectId.length === 0 && draft.projectTitle === selectedProjectKey;
      if (!matchesId && !matchesTitle) {
        continue;
      }
    }
    if (foldedQuery.length > 0) {
      const matchesText: boolean = draft.text.toLowerCase().includes(foldedQuery);
      const matchesProj: boolean = draft.projectTitle.toLowerCase().includes(foldedQuery);
      const matchesRoot: boolean = draft.projectRoot.toLowerCase().includes(foldedQuery);
      const matchesHost: boolean = fallbackHostLabel.toLowerCase().includes(foldedQuery);
      if (!matchesText && !matchesProj && !matchesRoot && !matchesHost) {
        continue;
      }
    }
    out.push(draft);
  }
  out.sort((a: UnsentTaskDraft, b: UnsentTaskDraft): number => b.updatedAtMs - a.updatedAtMs);
  return out;
}

function buildUnsentEntries(
  drafts: UnsentTaskDraft[],
  expanded: boolean,
  pane: ThreadListPane,
  fallbackHostLabel: string,
): ThreadListEntry[] {
  const out: ThreadListEntry[] = [];
  if (drafts.length === 0) {
    return out;
  }
  const hostLabel: string = asNonEmptyString(fallbackHostLabel);
  out.push({
    kind: 'section',
    renderKey: `section:unsent:${expanded ? '1' : '0'}:${drafts.length}`,
    sectionKind: 'unsent',
    sectionLabel: 'Unsent',
    sectionCount: drafts.length,
    sectionExpanded: expanded,
    thread: null,
    metadata: null,
    draft: null,
    draftHostLabel: '',
    variant: 'card',
    pane: pane,
    selected: false,
    showTrailingDivider: false,
    hiddenSettledCount: 0,
  });
  if (!expanded) {
    return out;
  }
  for (let i: number = 0; i < drafts.length; i++) {
    const draft: UnsentTaskDraft = drafts[i];
    const isLast: boolean = i === drafts.length - 1;
    out.push({
      kind: 'unsent',
      renderKey:
        `unsent:${pane}:${draft.id}:${draft.projectId}:${draft.projectTitle}:` +
        `${draft.text}:${draft.updatedAtMs}:${hostLabel}:${isLast ? '0' : '1'}`,
      sectionKind: 'unsent',
      sectionLabel: 'Unsent',
      sectionCount: drafts.length,
      sectionExpanded: true,
      thread: null,
      metadata: null,
      draft: draft,
      draftHostLabel: hostLabel,
      variant: 'card',
      pane: pane,
      selected: false,
      showTrailingDivider: !isLast,
      hiddenSettledCount: 0,
    });
  }
  return out;
}

/**
 * Builds one collapsible shelf: its header, then the rows it may list.
 * A collapsed shelf keeps the selected row visible and hides the rest.
 */
function buildShelfEntries(
  sectionKind: ThreadListSectionKind,
  items: ThreadWithMeta[],
  sectionCount: number,
  expanded: boolean,
  variant: ThreadListRowVariant,
  pane: ThreadListPane,
  selectedThreadId: string,
  nowMs: number,
): ThreadListEntry[] {
  const out: ThreadListEntry[] = [];
  if (items.length === 0 && sectionCount === 0) {
    return out;
  }
  const label: string = shelfLabel(sectionKind);
  out.push({
    kind: 'section',
    renderKey: `section:${sectionKind}:${expanded ? '1' : '0'}:${sectionCount}`,
    sectionKind: sectionKind,
    sectionLabel: label,
    sectionCount: sectionCount,
    sectionExpanded: expanded,
    thread: null,
    metadata: null,
    draft: null,
    draftHostLabel: '',
    variant: variant,
    pane: pane,
    selected: false,
    showTrailingDivider: false,
    hiddenSettledCount: 0,
  });
  if (!expanded) {
    for (let i: number = 0; i < items.length; i++) {
      const entry: ThreadWithMeta = items[i];
      if (entry.thread.id !== selectedThreadId) {
        continue;
      }
      out.push(buildThreadEntry(sectionKind, entry, variant, pane, selectedThreadId, nowMs, true));
    }
    return out;
  }
  for (let i: number = 0; i < items.length; i++) {
    const entry: ThreadWithMeta = items[i];
    out.push(
      buildThreadEntry(
        sectionKind,
        entry,
        variant,
        pane,
        selectedThreadId,
        nowMs,
        i === items.length - 1,
      ),
    );
  }
  return out;
}

function appendEntries(target: ThreadListEntry[], source: ThreadListEntry[]): void {
  for (let i: number = 0; i < source.length; i++) {
    target.push(source[i]);
  }
}

/**
 * Mirrors apps/mobile/src/features/threads/threadListV2.ts grouping, sorting,
 * search flattening, and settled 10+25 pagination.
 */
export function buildThreadListEntries(input: ThreadListBuildInput): ThreadListBuildResult {
  const nowMs: number = input.nowMs !== undefined ? input.nowMs : Date.now();
  const foldedQuery: string = input.searchQuery.trim().toLowerCase();
  const fallbackHostLabel: string = asNonEmptyString(input.fallbackHostLabel);
  const unsentExpanded: boolean = input.unsentExpanded !== undefined ? input.unsentExpanded : true;

  const filteredDrafts: UnsentTaskDraft[] = filterUnsentDrafts(
    input.unsentDrafts,
    input.selectedEnvironmentKey,
    input.selectedProjectKey,
    foldedQuery,
    fallbackHostLabel,
  );

  let nonArchivedCount: number = 0;
  const filtered: ThreadWithMeta[] = [];
  for (let i: number = 0; i < input.threads.length; i++) {
    const t: ThreadSummary = input.threads[i];
    const meta: ThreadMetadata = extractThreadMetadata(t, nowMs, fallbackHostLabel);
    if (meta.isArchived) {
      continue;
    }
    nonArchivedCount += 1;
    if (input.selectedEnvironmentKey.length > 0 && meta.environmentKey !== input.selectedEnvironmentKey) {
      continue;
    }
    if (input.selectedProjectKey.length > 0 && meta.projectKey !== input.selectedProjectKey) {
      continue;
    }
    const paired: ThreadWithMeta = { thread: t, meta: meta };
    if (!matchesSearchQuery(paired, foldedQuery)) {
      continue;
    }
    filtered.push(paired);
  }

  // Search mode flattens across shelves ordered by updatedAt desc while preserving row variant.
  if (foldedQuery.length > 0) {
    const sortedSearch: ThreadWithMeta[] = filtered.slice();
    sortedSearch.sort((a: ThreadWithMeta, b: ThreadWithMeta) => compareIsoDesc(a.thread.updatedAt, b.thread.updatedAt));
    const searchEntries: ThreadListEntry[] = [];
    if (filteredDrafts.length > 0) {
      appendEntries(searchEntries, buildUnsentEntries(filteredDrafts, true, input.pane, fallbackHostLabel));
    }
    for (let i: number = 0; i < sortedSearch.length; i++) {
      const item: ThreadWithMeta = sortedSearch[i];
      const variant: ThreadListRowVariant = (item.meta.isSettled || item.meta.isSnoozed) ? 'slim' : 'card';
      const isLast: boolean = i === sortedSearch.length - 1;
      const t: ThreadSummary = item.thread;
      const timeKey: string = formatRelativeTimeLabel(item.meta.activityAt, nowMs);
      const isSelected: boolean = t.id === input.selectedThreadId;
      const searchSection: ThreadListSectionKind = item.meta.isSettled ? 'settled' : 'active';
      searchEntries.push({
        kind: 'thread',
        renderKey: buildThreadRenderKey(
          'search',
          searchSection,
          variant,
          input.pane,
          t,
          item.meta,
          timeKey,
          isSelected,
          isLast,
        ),
        sectionKind: searchSection,
        sectionLabel: '',
        sectionCount: sortedSearch.length,
        sectionExpanded: true,
        thread: t,
        metadata: item.meta,
        draft: null,
        draftHostLabel: '',
        variant: variant,
        pane: input.pane,
        selected: isSelected,
        showTrailingDivider: !isLast,
        hiddenSettledCount: 0,
      });
    }
    return {
      entries: searchEntries,
      totalVisibleThreads: sortedSearch.length,
      totalVisibleUnsent: filteredDrafts.length,
      totalNonArchivedThreads: nonArchivedCount,
      totalSettled: 0,
      hiddenSettledCount: 0,
    };
  }

  const pinned: ThreadWithMeta[] = [];
  const active: ThreadWithMeta[] = [];
  const working: ThreadWithMeta[] = [];
  const snoozed: ThreadWithMeta[] = [];
  const settled: ThreadWithMeta[] = [];

  for (let i: number = 0; i < filtered.length; i++) {
    const item: ThreadWithMeta = filtered[i];
    // Pinned has highest priority, matching iOS shelf order.
    if (item.meta.isPinned) {
      pinned.push(item);
    } else if (item.meta.isSnoozed) {
      snoozed.push(item);
    } else if (item.meta.isSettled) {
      settled.push(item);
    } else if (isWorkingThread(item)) {
      working.push(item);
    } else {
      active.push(item);
    }
  }

  const compareIdTieBreak = (a: ThreadWithMeta, b: ThreadWithMeta): number => {
    const idCmp: number = a.thread.id.localeCompare(b.thread.id);
    if (idCmp !== 0) {
      return idCmp;
    }
    return a.thread.environmentId.localeCompare(b.thread.environmentId);
  };
  const compareUpdatedDescStable = (a: ThreadWithMeta, b: ThreadWithMeta): number => {
    const diff: number = compareIsoDesc(a.thread.updatedAt, b.thread.updatedAt);
    return diff !== 0 ? diff : compareIdTieBreak(a, b);
  };
  // Mirrors iOS sortWorkingThreadsBySend: order by last user send / creation time (not streaming updatedAt)
  // so running threads stay stable instead of jumping on every streamed token or tool update.
  const workingSendTimestampMs = (t: ThreadSummary): number => {
    const createdMs: number = parseTimestampMs(t.createdAt ?? '');
    const authoredIso: string =
      (t.latestUserAuthoredMessageAt !== undefined && t.latestUserAuthoredMessageAt.length > 0)
        ? t.latestUserAuthoredMessageAt
        : (t.latestUserMessageAt.length > 0 ? t.latestUserMessageAt : t.latestRunRequestedAt);
    const sendMs: number = parseTimestampMs(authoredIso);
    return Math.max(createdMs, sendMs);
  };
  pinned.sort(compareUpdatedDescStable);
  active.sort(compareUpdatedDescStable);
  working.sort((a: ThreadWithMeta, b: ThreadWithMeta): number => {
    const diff: number = workingSendTimestampMs(b.thread) - workingSendTimestampMs(a.thread);
    return diff !== 0 ? diff : compareIdTieBreak(a, b);
  });
  snoozed.sort((a: ThreadWithMeta, b: ThreadWithMeta): number => {
    const diff: number = parseTimestampMs(a.meta.snoozedUntil) - parseTimestampMs(b.meta.snoozedUntil);
    return diff !== 0 ? diff : compareIdTieBreak(a, b);
  });
  settled.sort(compareUpdatedDescStable);

  const unloadedSettledCount: number =
    input.unloadedSettledCount !== undefined && input.unloadedSettledCount > 0
      ? input.unloadedSettledCount
      : 0;
  // iOS Settled (N) includes trimmed older settled rows still on the server.
  const settledTotal: number = settled.length + unloadedSettledCount;
  const limitedSettled: ThreadWithMeta[] = settled.length > input.settledLimit
    ? settled.slice(0, input.settledLimit)
    : settled;
  const hiddenSettledCount: number = Math.max(0, settledTotal - limitedSettled.length);

  const entries: ThreadListEntry[] = [];

  if (filteredDrafts.length > 0) {
    appendEntries(entries, buildUnsentEntries(filteredDrafts, unsentExpanded, input.pane, fallbackHostLabel));
  }
  // Pinned and Active carry no header; only the shelves below them do.
  appendEntries(entries, buildPinnedAndActiveEntries('pinned', pinned, input.pane, input.selectedThreadId, nowMs));
  appendEntries(entries, buildPinnedAndActiveEntries('active', active, input.pane, input.selectedThreadId, nowMs));
  appendEntries(entries, buildShelfEntries('working', working, working.length, input.workingExpanded, 'card', input.pane, input.selectedThreadId, nowMs));
  appendEntries(entries, buildShelfEntries('snoozed', snoozed, snoozed.length, input.snoozedExpanded, 'slim', input.pane, input.selectedThreadId, nowMs));
  appendEntries(entries, buildShelfEntries('settled', limitedSettled, settledTotal, input.settledExpanded, 'slim', input.pane, input.selectedThreadId, nowMs));

  if (input.settledExpanded && hiddenSettledCount > 0) {
    entries.push({
      kind: 'show-more',
      renderKey: `show-more:${hiddenSettledCount}:${input.settledLimit}`,
      sectionKind: 'settled',
      sectionLabel: 'Settled',
      sectionCount: settledTotal,
      sectionExpanded: true,
      thread: null,
      metadata: null,
      draft: null,
      draftHostLabel: '',
      variant: 'slim',
      pane: input.pane,
      selected: false,
      showTrailingDivider: false,
      hiddenSettledCount: hiddenSettledCount,
    });
  }

  return {
    entries: entries,
    totalVisibleThreads: filtered.length,
    totalVisibleUnsent: filteredDrafts.length,
    totalNonArchivedThreads: nonArchivedCount,
    totalSettled: settledTotal,
    hiddenSettledCount: hiddenSettledCount,
  };
}

/** Pinned and Active rows carry no section header of their own. */
function buildPinnedAndActiveEntries(
  sectionKind: ThreadListSectionKind,
  items: ThreadWithMeta[],
  pane: ThreadListPane,
  selectedThreadId: string,
  nowMs: number,
): ThreadListEntry[] {
  const out: ThreadListEntry[] = [];
  for (let i: number = 0; i < items.length; i++) {
    out.push(
      buildThreadEntry(
        sectionKind,
        items[i],
        'card',
        pane,
        selectedThreadId,
        nowMs,
        i === items.length - 1,
      ),
    );
  }
  return out;
}

/**
 * A thread belongs to the Working shelf while its runtime is live. A thread
 * waiting on the user is not working, and a plan thread with an actionable plan
 * has already stopped running.
 */
function isWorkingThread(item: ThreadWithMeta): boolean {
  const thread: ThreadSummary = item.thread;
  if (hasPendingApprovals(thread) || hasPendingUserInput(thread)) {
    return false;
  }
  // iOS isThreadWorking (threadInbox.ts:23-30): a runtime parked at idle (waiting on background work) is working.
  const runtimeLive: boolean = WORKING_RUNTIME_STATUSES.indexOf(thread.runtimeStatus) >= 0 ||
    thread.runtimeStatus === 'idle';
  const runLive: boolean =
    thread.activeRunId.length > 0 &&
    thread.activeRunId === thread.latestRunId &&
    WORKING_RUNTIME_STATUSES.indexOf(thread.latestRunStatus) >= 0;
  if (!runtimeLive && !runLive) {
    return false;
  }
  if (thread.interactionMode === 'plan' && thread.hasActionableProposedPlan) {
    const runSettled: boolean =
      thread.latestRunStatus.length > 0 &&
      WORKING_RUNTIME_STATUSES.indexOf(thread.latestRunStatus) < 0 &&
      thread.activeRunId !== thread.latestRunId;
    return !runSettled;
  }
  return true;
}
