import { pasteboard } from '@kit.BasicServicesKit';
import { ThreadAttachment, ThreadMessage } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';
import { FileIcon, resolveFileIconKey } from './FileIcon';
import { fileIconResource } from './FileIconAssets';
import { formatMessageTimestamp } from './ThreadListModel';
import {
  MarkdownBlock,
  MarkdownInlineSpan,
  TableAlign,
  parseInlineSpans,
  parseMarkdownBlocks,
} from './MarkdownParser';
import { ProviderIcon } from './ProviderIcon';

interface MessageExtraFields {
  updatedAt?: string;
  streaming?: boolean;
}

export interface ThreadTimelineItem {
  /** Stable row identity; a streaming update keeps it. */
  id: string;
  /** `user` | `assistant` | `system` | `run-fold` | `work-group` | `work-row` | `thought-group` | `thinking` | `session-divider` | `subagent-card` | `html-render` | `mcp-app`. */
  kind: string;
  message: ThreadMessage | null;
  label: string;
  detail: string;
  expanded: boolean;
  /** The row's turn item is still streaming (drives the live label weight). */
  pending: boolean;
  /** Run id (or a stable stand-in) for the fold and group toggles. */
  runKey: string;
  /** Changes whenever the row's rendered content changes. */
  revision: string;
  /**
   * iOS work-toggle `thought`: latest reasoning preview above a collapsed live group.
   * Empty string when absent.
   */
  thought: string;
  /** iOS work-toggle `hasFailure`: last tool-like row failed. */
  hasFailure: boolean;
  /** iOS work-toggle / ThinkingRow shimmer while the run is live. */
  shimmer: boolean;
}

export interface ThreadTimelineOptions {
  /** The server reports an active run for this thread. */
  threadActive: boolean;
  expandedRunKeys: string[];
  collapsedRunKeys: string[];
  collapsedGroupKeys: string[];
  expandedRowIds: string[];
  /** Rows whose withheld body is being fetched on demand. */
  detailLoadingIds: string[];
  /** Last failure per row, shown in the expanded body. */
  detailErrors: Map<string, string>;
  /** Rows the server no longer has a full body for. */
  detailMissingIds: string[];
  /** Rows whose fetched body turned out to be empty. */
  detailAppliedIds: string[];
}

/**
 * Incremental list source: streaming updates only notify the changed row, and an
 * appended message only notifies its index, so long histories do not reload.
 */
export class ThreadTimelineDataSource implements IDataSource {
  private items: ThreadTimelineItem[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): ThreadTimelineItem {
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

  replaceData(nextItems: ThreadTimelineItem[]): void {
    const previous: ThreadTimelineItem[] = this.items;
    this.items = nextItems.slice();
    if (previous.length === 0) {
      this.notifyReloaded();
      return;
    }
    const common: number = Math.min(previous.length, nextItems.length);
    let prefix: number = 0;
    while (prefix < common && previous[prefix].id === nextItems[prefix].id) {
      prefix += 1;
    }
    if (prefix === previous.length && nextItems.length > previous.length) {
      for (let i: number = 0; i < previous.length; i++) {
        if (previous[i].revision !== nextItems[i].revision) {
          this.notifyChanged(i);
        }
      }
      // Pure append: the existing rows keep their identity and state.
      for (let i: number = previous.length; i < nextItems.length; i++) {
        this.notifyAdded(i);
      }
      return;
    }
    if (previous.length === nextItems.length && prefix === previous.length) {
      for (let i: number = 0; i < nextItems.length; i++) {
        if (previous[i].revision !== nextItems[i].revision) {
          this.notifyChanged(i);
        }
      }
      return;
    }
    // A fold opened, a run settled, or history was replaced: reload once.
    this.notifyReloaded();
  }

  private notifyReloaded(): void {
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  private notifyAdded(index: number): void {
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataAdd(index);
    }
  }

  private notifyChanged(index: number): void {
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataChange(index);
    }
  }
}

const WORK_LABEL_MAX_LENGTH: number = 200;
const WORK_DETAIL_MAX_HEIGHT: number = 240;

const ATTACHMENT_CARD_WIDTH: number = 220;
const ATTACHMENT_COLLAGE_CELL_HEIGHT: number = 104;
const ATTACHMENT_COLLAGE_GAP: number = 2;
const ATTACHMENT_SINGLE_IMAGE_HEIGHT: number = 160;

function containsValue(values: string[], target: string): boolean {
  return values.indexOf(target) >= 0;
}

/** Mirrors client-runtime turnItemDetailRevision: live rows share one revision. */
export function threadMessageDetailRevision(message: ThreadMessage): string {
  const status: string = message.status !== undefined ? message.status : '';
  if (status === 'idle' || status === 'pending' || status === 'running' || status === 'waiting') {
    return 'live';
  }
  return message.updatedAt !== undefined ? message.updatedAt : 'unknown';
}

function pushUniqueString(values: string[], value: string): string[] {
  if (value.length === 0 || containsValue(values, value)) {
    return values.slice();
  }
  const next: string[] = values.slice();
  next.push(value);
  return next;
}

function withoutStringValue(values: string[], value: string): string[] {
  const next: string[] = [];
  for (let i: number = 0; i < values.length; i++) {
    if (values[i] !== value) {
      next.push(values[i]);
    }
  }
  return next;
}

/**
 * Tracks on-demand body reads per row. A row asks once per revision: the explicit
 * revision keeps live rows from re-asking on every stream chunk, and a new
 * revision (or thread) starts a fresh attempt.
 */
export class ThreadDetailFetchState {
  private readonly requests: Map<string, string> = new Map<string, string>();
  private readonly results: Map<string, string> = new Map<string, string>();
  private readonly errorsById: Map<string, string> = new Map<string, string>();
  private missingIds: string[] = [];
  private loadingIds: string[] = [];
  private appliedIds: string[] = [];

  reset(): void {
    this.requests.clear();
    this.results.clear();
    this.errorsById.clear();
    this.missingIds = [];
    this.loadingIds = [];
    this.appliedIds = [];
  }

  loading(): string[] {
    return this.loadingIds;
  }

  errors(): Map<string, string> {
    return this.errorsById;
  }

  missing(): string[] {
    return this.missingIds;
  }

  applied(): string[] {
    return this.appliedIds;
  }

  /** The revision to fetch now, or empty when the row is closed/in flight/already tried. */
  next(threadId: string, message: ThreadMessage, expanded: boolean): string {
    if (!expanded || message.detailOmitted !== true) {
      return '';
    }
    if (this.requests.has(`${threadId}|${message.id}`)) {
      return '';
    }
    const revision: string = threadMessageDetailRevision(message);
    if (this.results.get(message.id) === revision) {
      return '';
    }
    return revision;
  }

  begin(threadId: string, messageId: string, revision: string): void {
    this.requests.set(`${threadId}|${messageId}`, revision);
    this.errorsById.delete(messageId);
    this.missingIds = withoutStringValue(this.missingIds, messageId);
    this.appliedIds = withoutStringValue(this.appliedIds, messageId);
    this.loadingIds = pushUniqueString(this.loadingIds, messageId);
  }

  finish(
    threadId: string,
    messageId: string,
    revision: string,
    outcome: string,
    error: string,
  ): void {
    const key: string = `${threadId}|${messageId}`;
    if (this.requests.get(key) === revision) {
      this.requests.delete(key);
    }
    if (outcome === 'applied') {
      this.results.set(messageId, revision);
      this.errorsById.delete(messageId);
      this.missingIds = withoutStringValue(this.missingIds, messageId);
      this.appliedIds = pushUniqueString(this.appliedIds, messageId);
    } else if (outcome === 'missing') {
      this.results.set(messageId, revision);
      this.missingIds = pushUniqueString(this.missingIds, messageId);
    } else if (outcome === 'error') {
      this.results.set(messageId, revision);
      this.errorsById.set(messageId, error.length > 0 ? error : 'Unknown error');
    } else if (outcome === 'stale') {
      // This reply did not match the row. Mark the revision attempted so a
      // repeated stale answer cannot spin; a newer revision still asks again.
      this.results.set(messageId, revision);
    }
    // `unavailable` (store closed or another thread is open) stays retryable; the
    // next message update re-asks instead of waiting for a revision change.
    this.loadingIds = withoutStringValue(this.loadingIds, messageId);
  }
}

function isRunActiveStatus(status: string): boolean {
  return status === 'preparing' || status === 'queued' || status === 'starting' ||
    status === 'running' || status === 'waiting';
}

function isRunStoppedStatus(status: string): boolean {
  return status === 'interrupted' || status === 'cancelled';
}

function isItemActiveStatus(status: string): boolean {
  return status === 'pending' || status === 'running' || status === 'waiting';
}


function isHtmlRenderToolName(toolName: string): boolean {
  const lower: string = toolName.toLowerCase();
  return lower.indexOf('html_render') >= 0 || lower.indexOf('html-render') >= 0;
}

function looksLikeMcpAppMessage(message: ThreadMessage): boolean {
  if (message.itemType !== 'dynamic_tool') {
    return false;
  }
  const detail: string = message.detail !== undefined ? message.detail : '';
  if (detail.indexOf('t3McpApp') >= 0 || detail.indexOf('"ui://') >= 0 || detail.indexOf('ui://') >= 0) {
    return true;
  }
  const name: string = message.text !== undefined ? message.text : '';
  return name.indexOf('mcp__') >= 0 && detail.indexOf('resourceUri') >= 0;
}

function htmlRenderCardTitle(message: ThreadMessage): string {
  const detail: string = message.detail !== undefined ? message.detail : '';
  const key: string = '"title"';
  const idx: number = detail.indexOf(key);
  if (idx >= 0) {
    const after: string = detail.substring(idx + key.length);
    const colon: number = after.indexOf(':');
    const quote1: number = after.indexOf('"', colon >= 0 ? colon : 0);
    if (quote1 >= 0) {
      const quote2: number = after.indexOf('"', quote1 + 1);
      if (quote2 > quote1 + 1) {
        const title: string = after.substring(quote1 + 1, quote2).trim();
        if (title.length > 0) {
          return title.length > 80 ? `${title.substring(0, 77)}…` : title;
        }
      }
    }
  }
  const name: string = message.text !== undefined ? message.text : '';
  if (name.length > 0) {
    return name;
  }
  return 'HTML preview';
}

export function isThreadWorkMessage(message: ThreadMessage): boolean {
  return message.role === 'work' || message.role === 'reasoning';
}

/** Changes whenever a row's attachment rows change, so the list rebinds them. */
function attachmentsKey(message: ThreadMessage): string {
  const attachments: ThreadAttachment[] | undefined = message.attachments;
  if (attachments === undefined || attachments.length === 0) {
    return '';
  }
  const parts: string[] = [];
  for (let i: number = 0; i < attachments.length; i++) {
    const item: ThreadAttachment = attachments[i];
    parts.push(`${item.id}:${item.name}:${item.mimeType}:${item.sizeBytes}`);
  }
  return parts.join(',');
}

/** The short type an attachment row shows beside its real file name. */
export function attachmentTypeLabel(attachment: ThreadAttachment): string {
  const name: string = attachment.name;
  const dot: number = name.lastIndexOf('.');
  const extension: string = dot >= 0 ? name.substring(dot + 1).trim().toUpperCase() : '';
  const kind: string = attachment.mimeType.toLowerCase().startsWith('image/') ? 'Image' : 'File';
  if (extension.length === 0 || extension.length > 8) {
    return kind;
  }
  return `${extension} ${kind}`;
}

/** The image types the bubble renders as thumbnails; other image mimes stay file cards. */
const IMAGE_ATTACHMENT_MIME_TYPES: string[] = ['image/gif', 'image/jpeg', 'image/png', 'image/webp'];
const IMAGE_ATTACHMENT_EXTENSIONS: string[] = ['gif', 'jpeg', 'jpg', 'png', 'webp'];

function attachmentMimeType(attachment: ThreadAttachment): string {
  const parts: string[] = attachment.mimeType.split(';');
  return parts.length > 0 ? parts[0].trim().toLowerCase() : '';
}

function attachmentExtension(attachment: ThreadAttachment): string {
  const dot: number = attachment.name.lastIndexOf('.');
  return dot < 0 ? '' : attachment.name.substring(dot + 1).trim().toLowerCase();
}

/** Mirrors apps/mobile `imageMimeType`: a definite type wins; a generic one falls back to the name. */
export function isImageAttachment(attachment: ThreadAttachment): boolean {
  const mimeType: string = attachmentMimeType(attachment);
  if (IMAGE_ATTACHMENT_MIME_TYPES.indexOf(mimeType) >= 0) {
    return true;
  }
  const generic: boolean = mimeType.length === 0 ||
    mimeType === 'application/octet-stream' ||
    mimeType === 'binary/octet-stream' ||
    mimeType === 'application/unknown';
  if (!generic) {
    return false;
  }
  return IMAGE_ATTACHMENT_EXTENSIONS.indexOf(attachmentExtension(attachment)) >= 0;
}

/** The bubble draws multiple images as a two-column collage, two cells per row. */
export function attachmentImageRows(images: ThreadAttachment[]): ThreadAttachment[][] {
  const rows: ThreadAttachment[][] = [];
  for (let index: number = 0; index < images.length; index += 2) {
    const row: ThreadAttachment[] = [];
    row.push(images[index]);
    if (index + 1 < images.length) {
      row.push(images[index + 1]);
    }
    rows.push(row);
  }
  return rows;
}

/** iOS `formatDuration`, driven only by the run's own stamps. */
export function formatRunDuration(startIso: string, endIso: string): string {
  if (startIso.length === 0 || endIso.length === 0) {
    return '';
  }
  const startMs: number = Date.parse(startIso);
  const endMs: number = Date.parse(endIso);
  if (Number.isNaN(startMs) || Number.isNaN(endMs) || endMs < startMs) {
    return '';
  }
  const durationMs: number = endMs - startMs;
  if (durationMs < 1000) {
    return `${Math.max(1, Math.round(durationMs))}ms`;
  }
  if (durationMs < 10000) {
    return `${Math.round(durationMs / 100) / 10}s`;
  }
  const totalSeconds: number = Math.round(durationMs / 1000);
  if (totalSeconds < 60) {
    return `${totalSeconds}s`;
  }
  const hours: number = Math.floor(totalSeconds / 3600);
  const minutes: number = Math.floor((totalSeconds % 3600) / 60);
  const seconds: number = totalSeconds % 60;
  if (hours === 0) {
    return `${minutes}m ${seconds}s`;
  }
  if (minutes > 0) {
    return `${hours}h ${minutes}m ${seconds}s`;
  }
  return seconds > 0 ? `${hours}h ${seconds}s` : `${hours}h`;
}

function compactWorkLabel(text: string): string {
  const collapsed: string = text.replace(/\s+/g, ' ').trim();
  if (collapsed.length <= WORK_LABEL_MAX_LENGTH) {
    return collapsed;
  }
  return `${collapsed.substring(0, WORK_LABEL_MAX_LENGTH)}…`;
}

function firstLine(text: string): string {
  const normalized: string = text.replace(/\r\n/g, '\n');
  const index: number = normalized.indexOf('\n');
  return index >= 0 ? normalized.substring(0, index) : normalized;
}

function workRunKey(message: ThreadMessage): string {
  if (message.runId !== undefined && message.runId.length > 0) {
    return message.runId;
  }
  return `item:${message.id}`;
}

function matchesRun(first: ThreadMessage, candidate: ThreadMessage): boolean {
  const firstRun: string = first.runId !== undefined ? first.runId : '';
  const candidateRun: string = candidate.runId !== undefined ? candidate.runId : '';
  if (firstRun.length > 0) {
    return firstRun === candidateRun;
  }
  return candidateRun.length === 0;
}

function groupIsActive(group: ThreadMessage[]): boolean {
  for (let i: number = 0; i < group.length; i++) {
    const message: ThreadMessage = group[i];
    if (message.pending) {
      return true;
    }
    if (message.runStatus !== undefined && isRunActiveStatus(message.runStatus)) {
      return true;
    }
    if (message.status !== undefined && isItemActiveStatus(message.status)) {
      return true;
    }
  }
  return false;
}

function runFoldLabel(group: ThreadMessage[], active: boolean): string {
  const first: ThreadMessage = group[0];
  const status: string = first.runStatus !== undefined ? first.runStatus : '';
  const startedAt: string = first.runStartedAt !== undefined ? first.runStartedAt : '';
  const completedAt: string = first.runCompletedAt !== undefined ? first.runCompletedAt : '';
  const duration: string = formatRunDuration(startedAt, completedAt);
  if (active || isRunActiveStatus(status)) {
    return 'Working';
  }
  if (isRunStoppedStatus(status)) {
    return duration.length > 0 ? `You stopped after ${duration}` : 'You stopped this response';
  }
  return duration.length > 0 ? `Worked for ${duration}` : 'Worked';
}

function pluralLabel(singular: string, plural: string, count: number): string {
  return count === 1 ? singular : plural;
}

/** Mirrors the iOS tool-group summary: counts only, in the same priority order. */
function summarizeWorkGroup(group: ThreadMessage[]): string {
  let commands: number = 0;
  let codeSearches: number = 0;
  let webSearches: number = 0;
  let tools: number = 0;
  let reasoning: number = 0;
  let edits: number = 0;
  const changedFiles: string[] = [];
  for (let i: number = 0; i < group.length; i++) {
    const message: ThreadMessage = group[i];
    const itemType: string = message.itemType !== undefined ? message.itemType : '';
    if (message.role === 'reasoning' || itemType === 'reasoning') {
      reasoning += 1;
    } else if (itemType === 'command_execution') {
      commands += 1;
    } else if (itemType === 'file_change') {
      if (message.text.length > 0) {
        if (!containsValue(changedFiles, message.text)) {
          changedFiles.push(message.text);
        }
        edits = changedFiles.length;
      } else {
        edits += 1;
      }
    } else if (itemType === 'file_search') {
      codeSearches += 1;
    } else if (itemType === 'web_search') {
      webSearches += 1;
    } else {
      tools += 1;
    }
  }
  const labels: string[] = [];
  if (commands > 0) {
    labels.push(`Ran ${commands} ${pluralLabel('command', 'commands', commands)}`);
  }
  if (edits > 0) {
    labels.push(`Changed ${edits} ${pluralLabel('file', 'files', edits)}`);
  }
  if (codeSearches > 0) {
    labels.push(`Searched code ${codeSearches} ${pluralLabel('time', 'times', codeSearches)}`);
  }
  if (webSearches > 0) {
    labels.push(`Searched the web ${webSearches} ${pluralLabel('time', 'times', webSearches)}`);
  }
  if (tools > 0) {
    labels.push(`Used ${tools} ${pluralLabel('tool', 'tools', tools)}`);
  }
  if (labels.length === 0) {
    return reasoning === 1 ? 'Thought' : `Thought (×${reasoning})`;
  }
  const selected: string[] = labels.length <= 2 ? labels : [labels[0], labels[1]];
  if (selected.length === 1) {
    return selected[0];
  }
  const second: string = selected[1];
  const lowered: string = second.length > 0
    ? `${second.substring(0, 1).toLowerCase()}${second.substring(1)}`
    : second;
  return `${selected[0]} and ${lowered}`;
}

function reasoningLabel(message: ThreadMessage, _expanded: boolean): string {
  // Always keep the independent Thought/Thinking chrome (iOS ThreadReasoningGroup).
  // Collapsed preview text hid the label from QA dumps and looked like body copy.
  return message.pending ? 'Thinking' : 'Thought';
}

function workRowLabel(message: ThreadMessage, expanded: boolean): string {
  const itemType: string = message.itemType !== undefined ? message.itemType : '';
  if (message.role === 'reasoning' || itemType === 'reasoning') {
    return reasoningLabel(message, expanded);
  }
  const label: string = compactWorkLabel(message.text);
  if (label.length > 0) {
    return label;
  }
  if (itemType === 'command_execution') {
    return 'Command';
  }
  if (itemType === 'file_change') {
    return 'Changed file';
  }
  if (itemType === 'file_search') {
    return 'Searched code';
  }
  if (itemType === 'web_search') {
    return 'Searched the web';
  }
  return 'Tool';
}

function workRowDetail(
  message: ThreadMessage,
  expanded: boolean,
  options: ThreadTimelineOptions,
): string {
  if (!expanded) {
    return '';
  }
  if (message.role === 'reasoning') {
    return message.text;
  }
  if (message.detail !== undefined && message.detail.length > 0) {
    return message.detail;
  }
  if (message.detailOmitted === true) {
    if (containsValue(options.detailLoadingIds, message.id)) {
      return 'Loading output…';
    }
    const error: string | undefined = options.detailErrors.get(message.id);
    if (error !== undefined && error.length > 0) {
      return `Couldn't load output: ${error}`;
    }
    if (containsValue(options.detailMissingIds, message.id)) {
      return 'Output is no longer available.';
    }
    return 'Output not loaded';
  }
  if (containsValue(options.detailAppliedIds, message.id)) {
    return 'No output.';
  }
  if (message.itemType === 'file_change') {
    const parts: string[] = [];
    if (message.additions !== undefined) {
      parts.push(`+${message.additions}`);
    }
    if (message.deletions !== undefined) {
      parts.push(`−${message.deletions}`);
    }
    return parts.join(' ');
  }
  return '';
}

function workRowRevision(message: ThreadMessage, label: string, detail: string, expanded: boolean): string {
  const updatedAt: string = message.updatedAt !== undefined ? message.updatedAt : '';
  return `${expanded ? '1' : '0'}|${message.pending ? '1' : '0'}|${label}|${detail.length}|${detail}|` +
    `${message.text.length}|${updatedAt}`;
}


function isReasoningMessage(message: ThreadMessage): boolean {
  const itemType: string = message.itemType !== undefined ? message.itemType : '';
  return message.role === 'reasoning' || itemType === 'reasoning';
}

function groupIsAllReasoning(group: ThreadMessage[]): boolean {
  if (group.length === 0) {
    return false;
  }
  for (let i: number = 0; i < group.length; i++) {
    if (!isReasoningMessage(group[i])) {
      return false;
    }
  }
  return true;
}

function joinReasoningDetail(group: ThreadMessage[]): string {
  const parts: string[] = [];
  for (let i: number = 0; i < group.length; i++) {
    const text: string = group[i].text.trim();
    if (text.length > 0) {
      parts.push(text);
    }
  }
  return parts.join('\n\n');
}


/** iOS liveThoughtLine — first **heading** or first sentence, markdown stripped. */
function liveThoughtLine(markdown: string): string {
  let source: string = markdown;
  let heading: string = '';
  const trimmedStart: string = markdown.replace(/^\s+/, '');
  if (trimmedStart.startsWith('**')) {
    const close: number = trimmedStart.indexOf('**', 2);
    if (close > 2) {
      const after: string = trimmedStart.substring(close + 2);
      // Heading only when **…** opens the body (optional trailing spaces / newline).
      if (after.length === 0 || after.charAt(0) === '\n' || after.charAt(0) === '\r' || after.charAt(0) === ' ' || after.charAt(0) === '\t') {
        heading = trimmedStart.substring(2, close).trim();
        source = heading;
      }
    }
  }
  let text: string = source
    .replace(/!\[[^\]]*\]\([^)]*\)/g, '')
    .replace(/\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/`+/g, '')
    .replace(/\*\*/g, '')
    .replace(/~~/g, '')
    .replace(/\s+/g, ' ')
    .trim();
  if (heading.length > 0) {
    return compactWorkLabel(text);
  }
  // First sentence: ASCII .?! or CJK 。！？
  let cut: number = -1;
  for (let i: number = 0; i < text.length; i++) {
    const ch: string = text.charAt(i);
    if (ch === '.' || ch === '?' || ch === '!') {
      cut = i;
      break;
    }
    if (ch === '。' || ch === '！' || ch === '？') {
      cut = i;
      break;
    }
  }
  if (cut >= 0) {
    text = text.substring(0, cut + 1);
  }
  return compactWorkLabel(text);
}

function messageIndicatesToolFailure(message: ThreadMessage): boolean {
  if (isReasoningMessage(message)) {
    return false;
  }
  const status: string = message.status !== undefined ? message.status : '';
  return status === 'failed' || status === 'declined' || status === 'error';
}

function latestReasoningDetail(group: ThreadMessage[]): string {
  for (let i: number = group.length - 1; i >= 0; i--) {
    if (!isReasoningMessage(group[i])) {
      continue;
    }
    const detail: string = group[i].text.trim();
    if (detail.length > 0) {
      return detail;
    }
  }
  return '';
}

function groupHasFailure(group: ThreadMessage[]): boolean {
  for (let i: number = group.length - 1; i >= 0; i--) {
    if (isReasoningMessage(group[i])) {
      continue;
    }
    if (messageIndicatesToolFailure(group[i])) {
      return true;
    }
  }
  return false;
}

function appendRunRows(
  rows: ThreadTimelineItem[],
  group: ThreadMessage[],
  runKey: string,
  options: ThreadTimelineOptions,
): void {
  // A run can be split by a mid-turn answer; each block is its own fold so row
  // ids stay unique and one block never toggles another. The first item's id
  // keeps the key stable when older history is prepended.
  const segmentKey: string = `${runKey}#${group[0].id}`;
  const active: boolean = groupIsActive(group);
  let expanded: boolean = active;
  if (containsValue(options.expandedRunKeys, segmentKey)) {
    expanded = true;
  } else if (containsValue(options.collapsedRunKeys, segmentKey)) {
    expanded = false;
  }
  const label: string = runFoldLabel(group, active);
  rows.push({
    id: `run:${segmentKey}`,
    kind: 'run-fold',
    message: null,
    label: label,
    detail: '',
    expanded: expanded,
    pending: active,
    runKey: segmentKey,
    revision: `${label}|${expanded ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: false,
  });
  if (!expanded) {
    return;
  }
  // iOS ThreadReasoningGroup: reasoning-only runs render as an independent Thought block
  // with the body visible (not buried as a collapsed work-row preview).
  if (groupIsAllReasoning(group)) {
    const thoughtPending: boolean = active || groupIsActive(group);
    const thoughtLabel: string = thoughtPending ? 'Thinking' : 'Thought';
    // Body only — label is chrome in ThreadThoughtGroup (iOS ThreadReasoningGroup).
    const thoughtDetail: string = joinReasoningDetail(group);
    rows.push({
      id: `thought:${segmentKey}`,
      kind: 'thought-group',
      message: group[0],
      label: thoughtLabel,
      detail: thoughtDetail,
      expanded: true,
      pending: thoughtPending,
      runKey: segmentKey,
      revision: `${thoughtLabel}|${thoughtDetail.length}|${thoughtPending ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: thoughtPending,
    });
    return;
  }
  const groupExpanded: boolean = !containsValue(options.collapsedGroupKeys, segmentKey);
  const failure: boolean = groupHasFailure(group);
  // iOS work-toggle: while live + collapsed, surface latest reasoning as thought preview.
  let thoughtPreview: string = '';
  if (active && !groupExpanded) {
    const reasoningDetail: string = latestReasoningDetail(group);
    if (reasoningDetail.length > 0) {
      thoughtPreview = liveThoughtLine(reasoningDetail);
    }
  }
  let groupLabel: string = summarizeWorkGroup(group);
  if (active) {
    const last: ThreadMessage = group[group.length - 1];
    if (thoughtPreview.length > 0 && isReasoningMessage(last)) {
      groupLabel = last.pending ? 'Thinking' : 'Thought';
    } else if (last !== undefined && last.pending && !isReasoningMessage(last)) {
      const liveLabel: string = compactWorkLabel(last.text);
      if (liveLabel.length > 0) {
        groupLabel = liveLabel;
      }
    }
  }
  if (failure && !active) {
    groupLabel = `${groupLabel}, tool call failed`;
  }
  rows.push({
    id: `group:${segmentKey}`,
    kind: 'work-group',
    message: null,
    label: groupLabel,
    detail: '',
    expanded: groupExpanded,
    pending: active,
    runKey: segmentKey,
    revision: `${groupLabel}|${groupExpanded ? '1' : '0'}|${thoughtPreview.length}|${failure ? '1' : '0'}|${active ? '1' : '0'}`,
    thought: thoughtPreview,
    hasFailure: failure,
    shimmer: active,
  });
  if (!groupExpanded) {
    return;
  }
  for (let i: number = 0; i < group.length; i++) {
    const message: ThreadMessage = group[i];
    // iOS ThreadReasoningGroup: reasoning keeps independent Thought chrome even
    // inside a mixed tool run (not a generic work-row preview).
    if (isReasoningMessage(message)) {
      const thoughtPending: boolean = message.pending;
      const thoughtLabel: string = thoughtPending ? 'Thinking' : 'Thought';
      const thoughtDetail: string = message.text;
      rows.push({
        id: `thought:${message.id}`,
        kind: 'thought-group',
        message: message,
        label: thoughtLabel,
        detail: thoughtDetail,
        expanded: true,
        pending: thoughtPending,
        runKey: segmentKey,
        revision: `${thoughtLabel}|${thoughtDetail.length}|${thoughtPending ? '1' : '0'}`,
        thought: '',
        hasFailure: false,
        shimmer: thoughtPending,
      });
      continue;
    }
    // iOS promotes html_render / MCP app tools out of the work log into feed cards.
    if (message.itemType === 'dynamic_tool' && isHtmlRenderToolName(message.text)) {
      const title: string = htmlRenderCardTitle(message);
      rows.push({
        id: `html-render:${message.id}`,
        kind: 'html-render',
        message: message,
        label: title,
        detail: message.detail !== undefined ? message.detail : '',
        expanded: false,
        pending: message.pending,
        runKey: segmentKey,
        revision: `html|${title}|${message.pending ? '1' : '0'}`,
        thought: '',
        hasFailure: false,
        shimmer: false,
      });
      continue;
    }
    if (looksLikeMcpAppMessage(message)) {
      const title: string = message.text.length > 0 ? message.text : 'MCP app';
      rows.push({
        id: `mcp-app:${message.id}`,
        kind: 'mcp-app',
        message: message,
        label: title,
        detail: message.detail !== undefined ? message.detail : '',
        expanded: false,
        pending: message.pending,
        runKey: segmentKey,
        revision: `mcp|${title}|${message.pending ? '1' : '0'}`,
        thought: '',
        hasFailure: false,
        shimmer: false,
      });
      continue;
    }
    const rowExpanded: boolean = containsValue(options.expandedRowIds, message.id);
    const label: string = workRowLabel(message, rowExpanded);
    const detail: string = workRowDetail(message, rowExpanded, options);
    rows.push({
      id: message.id,
      kind: 'work-row',
      message: message,
      label: label,
      detail: detail,
      expanded: rowExpanded,
      pending: message.pending,
      runKey: segmentKey,
      revision: workRowRevision(message, label, detail, rowExpanded),
      thought: '',
      hasFailure: false,
      shimmer: false,
    });
  }
}

/**
 * Builds the flat timeline. Each run's work folds into one `Worked for …` row that
 * is closed by default once the run settles and open while it is still running;
 * inside, tool calls keep their own rows and each row expands alone.
 */
export function buildThreadTimeline(
  messages: ThreadMessage[],
  options: ThreadTimelineOptions,
): ThreadTimelineItem[] {
  const rows: ThreadTimelineItem[] = [];
  // One fold per run: work after a mid-turn commentary still belongs to the same
  // run, so collect it by run id before walking the feed.
  const workByRun: Map<string, ThreadMessage[]> = new Map<string, ThreadMessage[]>();
  // Only work/reasoning activity suppresses the trailing Thinking row. Pending
  // assistant text alone still shows Thinking (iOS pending-thread-feed).
  let hasStreamingRow: boolean = false;
  for (let p: number = 0; p < messages.length; p++) {
    const message: ThreadMessage = messages[p];
    if (message.pending && isThreadWorkMessage(message)) {
      hasStreamingRow = true;
    }
    const runId: string = message.runId !== undefined ? message.runId : '';
    if (isThreadWorkMessage(message) && runId.length > 0) {
      const existing: ThreadMessage[] | undefined = workByRun.get(runId);
      if (existing !== undefined) {
        existing.push(message);
      } else {
        workByRun.set(runId, [message]);
      }
    }
  }
  const emittedRuns: Map<string, boolean> = new Map<string, boolean>();
  let i: number = 0;
  while (i < messages.length) {
    const message: ThreadMessage = messages[i];
    if (!isThreadWorkMessage(message)) {
      const updatedAt: string = message.updatedAt !== undefined ? message.updatedAt : '';
      const itemType: string = message.itemType !== undefined ? message.itemType : '';
      if (itemType === 'subagent') {
        const title: string = message.subagentTitle !== undefined && message.subagentTitle.length > 0
          ? message.subagentTitle
          : message.text;
        const status: string = message.subagentStatus !== undefined ? message.subagentStatus : '';
        rows.push({
          id: `subagent:${message.id}`,
          kind: 'subagent-card',
          message: message,
          label: title,
          detail: status,
          expanded: false,
          pending: message.pending,
          runKey: message.runId !== undefined ? message.runId : '',
          revision: `subagent|${title}|${status}|${message.pending ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: false,
        });
        i += 1;
        continue;
      }
      if (message.role === 'user' && message.freshContext === true) {
        rows.push({
          id: `session:${message.id}`,
          kind: 'session-divider',
          message: null,
          label: 'New session',
          detail: '',
          expanded: false,
          pending: false,
          runKey: '',
          revision: 'session-divider',
      thought: '',
      hasFailure: false,
      shimmer: false,
        });
      }
      const kind: string = message.role === 'user'
        ? 'user'
        : (message.role === 'system' ? 'system' : 'assistant');
      rows.push({
        id: `message:${message.id}`,
        kind: kind,
        message: message,
        label: '',
        detail: '',
        expanded: false,
        pending: message.pending,
        runKey: '',
        revision: `${message.pending ? '1' : '0'}|${message.status ?? ''}|${message.text.length}|${message.createdAt}|${updatedAt}` +
          `|${attachmentsKey(message)}|${message.freshContext === true ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: false,
      });
      i += 1;
      continue;
    }
    const runId: string = message.runId !== undefined ? message.runId : '';
    if (runId.length > 0) {
      if (emittedRuns.has(runId)) {
        i += 1;
        continue;
      }
      emittedRuns.set(runId, true);
      const group: ThreadMessage[] | undefined = workByRun.get(runId);
      appendRunRows(rows, group !== undefined ? group : [message], runId, options);
      i += 1;
      continue;
    }
    const runKey: string = workRunKey(message);
    let j: number = i + 1;
    while (j < messages.length && isThreadWorkMessage(messages[j]) && matchesRun(message, messages[j])) {
      j += 1;
    }
    appendRunRows(rows, messages.slice(i, j), runKey, options);
    i = j;
  }
  if (options.threadActive && !hasStreamingRow) {
    rows.push({
      id: 'thinking',
      kind: 'thinking',
      message: null,
      label: 'Thinking',
      detail: '',
      expanded: false,
      pending: true,
      runKey: '',
      revision: 'thinking',
      thought: '',
      hasFailure: false,
      shimmer: true,
    });
  }
  return rows;
}

function resolveAssistantTimestamp(message: ThreadMessage): string {
  const rawObj: object = message as object;
  const extra: MessageExtraFields = rawObj as MessageExtraFields;
  if (typeof extra.updatedAt === 'string' && extra.updatedAt.trim().length > 0) {
    return extra.updatedAt;
  }
  return message.createdAt;
}

function isMessageStreaming(message: ThreadMessage): boolean {
  if (message.pending) {
    return true;
  }
  const rawObj: object = message as object;
  const extra: MessageExtraFields = rawObj as MessageExtraFields;
  return extra.streaming === true;
}

@Component
export struct MarkdownMessageContent {
  @Prop text: string = '';

  @Builder
  private InlineText(content: string, fontSize: number, lineHeight: number, color: string, boldDefault: boolean) {
    Text() {
      ForEach(
        parseInlineSpans(content),
        (span: MarkdownInlineSpan) => {
          if (span.isFileLink) {
            ImageSpan(fileIconResource(resolveFileIconKey(span.linkTarget)))
              .width(fontSize)
              .height(fontSize)
              .verticalAlign(ImageSpanAlignment.CENTER)
              .objectFit(ImageFit.Contain);
            Span(` ${span.text}`)
              .fontSize(fontSize)
              .fontColor(IosTheme.SKY)
              .fontWeight(FontWeight.Medium);
          } else {
            Span(span.text)
              .fontFamily(span.isCode ? 'monospace' : 'sans-serif')
              .fontSize(span.isCode ? Math.max(12, fontSize - 1) : fontSize)
              .fontColor(span.isCode || span.isExternalLink ? IosTheme.PRIMARY : color)
              .fontWeight(span.isBold || boldDefault ? FontWeight.Bold : FontWeight.Normal);
          }
        },
        (span: MarkdownInlineSpan, index: number): string =>
          `${index}:${span.isCode ? 'c' : 'n'}:${span.isBold ? 'b' : 'n'}:${span.isFileLink ? 'f' : 'n'}:${span.text}`,
      );
    }
    .lineHeight(lineHeight)
    .copyOption(CopyOptions.LocalDevice)
    .width('100%');
  }

  /** Fixed per-column widths so every row lines up; content wider than the screen scrolls. */
  private computeTableColumnWidths(block: MarkdownBlock): number[] {
    const widths: number[] = [];
    for (let c: number = 0; c < block.headers.length; c++) {
      let maxChars: number = this.displayWidth(block.headers[c]);
      for (let r: number = 0; r < block.rows.length; r++) {
        const row: string[] = block.rows[r];
        if (c < row.length) {
          const w: number = this.displayWidth(row[c]);
          if (w > maxChars) {
            maxChars = w;
          }
        }
      }
      // ~7vp per half-width char at 12sp monospace, plus 12vp padding; floor at 60vp.
      const measured: number = maxChars * 7 + 12;
      widths.push(measured > 60 ? measured : 60);
    }
    return widths;
  }

  /** Counts CJK / full-width characters as two columns for width estimation. */
  private displayWidth(text: string): number {
    let total: number = 0;
    for (let i: number = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      total += code > 0x2e80 ? 2 : 1;
    }
    return total;
  }

  @Builder
  private TableCell(content: string, width: number, align: TableAlign, isHeader: boolean) {
    Column() {
      this.InlineText(content, 12, 18, IosTheme.FOREGROUND, isHeader);
    }
    .width(width)
    .padding(6)
    .backgroundColor(isHeader ? IosTheme.SUBTLE_BG : IosTheme.CARD_BG)
    .alignItems(align === 'center' ? HorizontalAlign.Center :
      (align === 'right' ? HorizontalAlign.End : HorizontalAlign.Start));
  }

  /** The rendered content of every table row, so a streamed table re-renders itself. */
  private tableRowsKey(block: MarkdownBlock): string {
    if (block.kind !== 'table') {
      return String(block.rows.length);
    }
    const rows: string[] = [];
    for (let i = 0; i < block.rows.length; i++) {
      rows.push(block.rows[i].join('\u0001'));
    }
    return rows.join('\u0002');
  }

  @Builder
  private TableBlock(block: MarkdownBlock, widths: number[]) {
    Scroll() {
      Column({ space: 0 }) {
        Row({ space: 0 }) {
          ForEach(
            block.headers,
            (header: string, colIndex: number) => {
              this.TableCell(header, widths[colIndex], block.aligns[colIndex], true);
            },
            (header: string, colIndex: number): string => `header-${colIndex}-${header}`,
          );
        }
        .width('auto')
        .border({ width: { top: 1, left: 1, right: 1 }, color: IosTheme.BORDER });

        ForEach(
          block.rows,
          (row: string[], rowIndex: number) => {
            Row({ space: 0 }) {
              ForEach(
                row,
                (cell: string, colIndex: number) => {
                  this.TableCell(cell, widths[colIndex], block.aligns[colIndex], false);
                },
                (cell: string, colIndex: number): string => `row${rowIndex}-col${colIndex}-${cell}`,
              );
            }
            .width('auto')
            .border({ width: { left: 1, right: 1, bottom: 1 }, color: IosTheme.BORDER });
          },
          (row: string[], rowIndex: number): string => `row-${rowIndex}-${row.join(',')}`,
        );
      }
      .alignItems(HorizontalAlign.Start);
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%');
  }

  build() {
    Column({ space: 8 }) {
      ForEach(
        parseMarkdownBlocks(this.text),
        (block: MarkdownBlock) => {
          if (block.kind === 'table') {
            this.TableBlock(block, this.computeTableColumnWidths(block));
          } else if (block.kind === 'code') {
            Column() {
              if (block.language.length > 0) {
                Row() {
                  Text(block.language)
                    .fontSize(11)
                    .fontFamily('monospace')
                    .fontColor(IosTheme.FOREGROUND_TERTIARY);
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 6, bottom: 5 })
                .backgroundColor(IosTheme.SUBTLE_BG);

                Divider()
                  .strokeWidth('1px')
                  .color(IosTheme.BORDER);
              }

              Scroll() {
                Text(block.text.length > 0 ? block.text : ' ')
                  .fontFamily('monospace')
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor(IosTheme.FOREGROUND)
                  .copyOption(CopyOptions.LocalDevice)
                  .padding({ left: 12, right: 12, top: 10, bottom: 10 });
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
              .constraintSize({ maxHeight: 320 });
            }
            .width('100%')
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(10)
            .border({ width: 1, color: IosTheme.BORDER })
            .clip(true);
          } else if (block.kind === 'heading') {
            this.InlineText(
              block.text,
              block.level === 1 ? 19 : (block.level === 2 ? 17 : 15),
              block.level === 1 ? 26 : (block.level === 2 ? 24 : 22),
              IosTheme.FOREGROUND,
              true,
            );
          } else if (block.kind === 'blockquote') {
            Row({ space: 10 }) {
              Column()
                .width(3)
                .backgroundColor(IosTheme.FOREGROUND_MUTED)
                .borderRadius(2)
                .opacity(0.55)
                .constraintSize({ minHeight: 20 });
              Column({ space: 6 }) {
                ForEach(
                  block.text.split('\n\n'),
                  (para: string) => {
                    this.InlineText(para, 14, 21, IosTheme.FOREGROUND_MUTED, false);
                  },
                  (para: string, index: number): string => `bq-${index}-${para}`,
                );
              }
              .layoutWeight(1);
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 8, bottom: 8 })
            .backgroundColor(IosTheme.SUBTLE_BG)
            .borderRadius(8);
          } else if (block.kind === 'list') {
            Column({ space: 4 }) {
              ForEach(
                block.items,
                (itemText: string) => {
                  this.InlineText(itemText, 15, 22, IosTheme.FOREGROUND, false);
                },
                (itemText: string, index: number): string => `${index}:${itemText}`,
              );
            }
            .width('100%')
            .padding({ left: 8 });
          } else {
            this.InlineText(block.text, 15, 22, IosTheme.FOREGROUND, false);
          }
        },
        (block: MarkdownBlock, index: number): string =>
          `${index}:${block.kind}:${block.language}:${block.text}:${block.items.join('\n')}:` +
          `${block.headers.join(',')}:${this.tableRowsKey(block)}`,
      );
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }
}

/**
 * Resolves the signed, same-origin URL for one chat attachment. The URL is a bearer
 * credential for that one file, so it is never logged or drawn as text.
 */
export type AttachmentUrlResolver = (attachment: ThreadAttachment) => Promise<string | null>;

/** One file attachment in a user message; tapping it opens the preview layer. */
@Component
export struct MessageAttachmentFileCard {
  @Prop attachment: ThreadAttachment | null = null;
  /** Opens the attachment preview layer. */
  onOpenAttachment: ((attachment: ThreadAttachment) => void) | null = null;

  private name(): string {
    return this.attachment !== null ? this.attachment.name : '';
  }

  private typeLabel(): string {
    return this.attachment !== null ? attachmentTypeLabel(this.attachment) : '';
  }

  build() {
    Row({ space: 8 }) {
      FileIcon({ path: this.name(), kind: 'file', iconSize: 18 })
      Column({ space: 1 }) {
        Text(this.name())
          .fontSize(13)
          .fontColor(IosTheme.USER_BUBBLE_FG)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .copyOption(CopyOptions.LocalDevice);
        Text(this.typeLabel())
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding({ left: 8, right: 8, top: 6, bottom: 6 })
    .borderRadius(10)
    .backgroundColor(IosTheme.CARD_BG)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      const handler = this.onOpenAttachment;
      const item = this.attachment;
      if (handler !== null && item !== null) {
        handler(item);
      }
    });
  }
}

const ATTACHMENT_THUMB_LOADING: string = 'loading';
const ATTACHMENT_THUMB_READY: string = 'ready';
const ATTACHMENT_THUMB_FAILED: string = 'failed';

/**
 * One image attachment in a user bubble. The signed URL is resolved on mount; while it is
 * missing, and once the image fails to load, the cell falls back to the file-name card so
 * the attachment stays identifiable and tappable.
 */
@Component
export struct MessageAttachmentImage {
  @Prop @Watch('onAttachmentChanged') attachment: ThreadAttachment | null = null;
  /** Mints the signed URL for the attachment; null when the host has none. */
  resolveAttachmentUrl: AttachmentUrlResolver | null = null;
  /** Opens the attachment preview layer. */
  onOpenAttachment: ((attachment: ThreadAttachment) => void) | null = null;

  @State url: string = '';
  @State phase: string = ATTACHMENT_THUMB_LOADING;
  private disposed: boolean = false;
  private loadVersion: number = 0;

  aboutToAppear(): void {
    this.disposed = false;
    this.load();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.loadVersion += 1;
  }

  onAttachmentChanged(): void {
    if (!this.disposed) {
      this.load();
    }
  }

  private async load(): Promise<void> {
    const item: ThreadAttachment | null = this.attachment;
    const resolver: AttachmentUrlResolver | null = this.resolveAttachmentUrl;
    const version: number = ++this.loadVersion;
    this.url = '';
    if (item === null || resolver === null) {
      this.phase = ATTACHMENT_THUMB_FAILED;
      return;
    }
    this.phase = ATTACHMENT_THUMB_LOADING;
    try {
      const resolved: string | null = await resolver(item);
      if (this.disposed || version !== this.loadVersion) {
        return;
      }
      if (resolved === null || resolved.length === 0) {
        this.phase = ATTACHMENT_THUMB_FAILED;
        return;
      }
      this.url = resolved;
      this.phase = ATTACHMENT_THUMB_READY;
    } catch (_caught) {
      if (!this.disposed && version === this.loadVersion) {
        this.phase = ATTACHMENT_THUMB_FAILED;
      }
    }
  }

  private name(): string {
    return this.attachment !== null ? this.attachment.name : '';
  }

  private open(): void {
    const handler = this.onOpenAttachment;
    const item = this.attachment;
    if (handler !== null && item !== null) {
      handler(item);
    }
  }

  build() {
    Stack() {
      if (this.phase === ATTACHMENT_THUMB_READY && this.url.length > 0) {
        Image(this.url)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .draggable(false)
          .hitTestBehavior(HitTestMode.None)
          .accessibilityText(this.name())
          .onError(() => {
            this.phase = ATTACHMENT_THUMB_FAILED;
          });
      } else if (this.phase === ATTACHMENT_THUMB_FAILED) {
        MessageAttachmentFileCard({
          attachment: this.attachment,
          onOpenAttachment: this.onOpenAttachment,
        });
      } else {
        Column() {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(IosTheme.SUBTLE_BG)
        .hitTestBehavior(HitTestMode.None);
      }
    }
    .width('100%')
    .height('100%')
    .borderRadius(10)
    .clip(true)
    // Image/List 组合里子节点 onClick 常被吞；点击挂在容器上（对齐 iOS 缩略图可点进预览）。
    .hitTestBehavior(HitTestMode.Default)
    .onClick(() => {
      this.open();
    });
  }
}


/** Mirrors packages/client-runtime resolveUserMessagePresentation for Agent/Automation pills. */
interface UserMessagePresentation {
  text: string;
  /** '' | automation | agent | t3code */
  attribution: string;
  scheduledTaskId: string;
}

const LEGACY_AUTOMATION_PREFIX: RegExp = /^\[Triggered by schedule task: [^\r\n]+\]\r?\n\r?\n/;

function resolveUserMessagePresentation(message: ThreadMessage | null): UserMessagePresentation {
  const empty: UserMessagePresentation = { text: '', attribution: '', scheduledTaskId: '' };
  if (message === null || message.role !== 'user') {
    return empty;
  }
  const text: string = message.text;
  const scheduled: string = message.scheduledTaskId !== undefined ? message.scheduledTaskId : '';
  if (scheduled.length > 0) {
    return { text: text, attribution: 'automation', scheduledTaskId: scheduled };
  }
  const legacyMatch: RegExpMatchArray | null = text.match(LEGACY_AUTOMATION_PREFIX);
  const createdBy: string = message.createdBy !== undefined ? message.createdBy : '';
  if (legacyMatch !== null && (createdBy === 'agent' || message.id.indexOf('scheduled-task-message:') === 0)) {
    return {
      text: text.substring(legacyMatch[0].length),
      attribution: 'automation',
      scheduledTaskId: '',
    };
  }
  if (createdBy !== 'agent') {
    return { text: text, attribution: '', scheduledTaskId: '' };
  }
  const source: string = message.creationSource !== undefined ? message.creationSource : '';
  return {
    text: text,
    attribution: source === 'server' ? 't3code' : 'agent',
    scheduledTaskId: '',
  };
}

function attributionPillLabel(attribution: string): string {
  if (attribution === 'automation') {
    return 'Automation';
  }
  if (attribution === 't3code') {
    return 'T3 Code';
  }
  return 'Agent';
}

function attributionSummary(text: string): string {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const lineBreak: number = trimmed.indexOf('\n');
  const first: string = lineBreak >= 0 ? trimmed.substring(0, lineBreak) : trimmed;
  return first.length > 48 ? `${first.substring(0, 48)}…` : first;
}

@Component
export struct UserMessageBubble {
  @Prop message: ThreadMessage | null = null;
  /** Mints signed URLs for image thumbnails; null leaves every attachment as a name card. */
  resolveAttachmentUrl: AttachmentUrlResolver | null = null;
  /** Opens one attachment in the preview layer. */
  onOpenAttachment: ((attachment: ThreadAttachment) => void) | null = null;
  @State private attributionExpanded: boolean = false;

  private presentation(): UserMessagePresentation {
    return resolveUserMessagePresentation(this.message);
  }

  private messageText(): string {
    const presented: UserMessagePresentation = this.presentation();
    if (presented.attribution.length > 0) {
      return presented.text;
    }
    return this.message !== null ? this.message.text : '';
  }

  private attachments(): ThreadAttachment[] {
    if (this.message === null || this.message.attachments === undefined) {
      return [];
    }
    return this.message.attachments;
  }

  /** Images render as thumbnails only when the host can mint their signed URLs. */
  private imageAttachments(): ThreadAttachment[] {
    const images: ThreadAttachment[] = [];
    if (this.resolveAttachmentUrl === null) {
      return images;
    }
    const items: ThreadAttachment[] = this.attachments();
    for (let index: number = 0; index < items.length; index++) {
      if (isImageAttachment(items[index])) {
        images.push(items[index]);
      }
    }
    return images;
  }

  private fileAttachments(): ThreadAttachment[] {
    const files: ThreadAttachment[] = [];
    const items: ThreadAttachment[] = this.attachments();
    for (let index: number = 0; index < items.length; index++) {
      if (this.resolveAttachmentUrl !== null && isImageAttachment(items[index])) {
        continue;
      }
      files.push(items[index]);
    }
    return files;
  }

  private isPending(): boolean {
    return this.message !== null && this.message.pending;
  }

  private timeLabel(): string {
    if (this.message === null || this.message.createdAt.length === 0) {
      return '';
    }
    return formatMessageTimestamp(this.message.createdAt);
  }

  /** Copies the bubble's plain text; feedback is a toast, never a silent no-op. */
  private async copyMessage(): Promise<void> {
    const text: string = this.messageText();
    if (text.length === 0) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.showCopyToast('Copied');
    } catch (_caught) {
      this.showCopyToast('Could not copy');
    }
  }

  private showCopyToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_caught) {
      // A toast is best-effort feedback.
    }
  }

  @Builder
  private AttachmentImages() {
    if (this.imageAttachments().length === 1) {
      Column() {
        MessageAttachmentImage({
          attachment: this.imageAttachments()[0],
          resolveAttachmentUrl: this.resolveAttachmentUrl,
          onOpenAttachment: this.onOpenAttachment,
        });
      }
      .width(ATTACHMENT_CARD_WIDTH)
      .height(ATTACHMENT_SINGLE_IMAGE_HEIGHT);
    } else {
      Column({ space: ATTACHMENT_COLLAGE_GAP }) {
        ForEach(attachmentImageRows(this.imageAttachments()), (row: ThreadAttachment[], rowIndex: number) => {
          Row({ space: ATTACHMENT_COLLAGE_GAP }) {
            ForEach(row, (item: ThreadAttachment, columnIndex: number) => {
              Column() {
                MessageAttachmentImage({
                  attachment: item,
                  resolveAttachmentUrl: this.resolveAttachmentUrl,
                  onOpenAttachment: this.onOpenAttachment,
                });
              }
              .layoutWeight(1)
              .height(ATTACHMENT_COLLAGE_CELL_HEIGHT);
            }, (item: ThreadAttachment, columnIndex: number): string => `${rowIndex}:${columnIndex}:${item.id}`);
          }
          .width('100%');
        }, (row: ThreadAttachment[], rowIndex: number): string => {
          const firstId: string = row.length > 0 ? row[0].id : '';
          return `${rowIndex}:${row.length}:${firstId}`;
        });
      }
      .width(ATTACHMENT_CARD_WIDTH)
      .borderRadius(12)
      .clip(true)
      .backgroundColor(IosTheme.BORDER);
    }
  }

  build() {
    Column({ space: 4 }) {
      Row() {
        Blank();
        Column({ space: 6 }) {
          if (this.presentation().attribution.length > 0) {
            Column({ space: 0 }) {
              Row({ space: 6 }) {
                SymbolGlyph(this.presentation().attribution === 'automation'
                  ? $r('sys.symbol.clock')
                  : $r('sys.symbol.text_bubble_left_2'))
                  .fontSize(14)
                  .fontColor([IosTheme.AGENT_PILL_FG_MUTED]);
                Text(attributionPillLabel(this.presentation().attribution))
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(IosTheme.AGENT_PILL_FG_MUTED)
                  .maxLines(1);
                Text(attributionSummary(this.messageText()))
                  .fontSize(14)
                  .fontColor(IosTheme.AGENT_PILL_FG)
                  .layoutWeight(1)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                SymbolGlyph(this.attributionExpanded
                  ? $r('sys.symbol.chevron_up')
                  : $r('sys.symbol.chevron_down'))
                  .fontSize(12)
                  .fontColor([IosTheme.AGENT_PILL_FG_MUTED]);
              }
              .width('100%')
              .constraintSize({ minHeight: 40 })
              .padding({ left: 14, right: 14, top: 8, bottom: 8 })
              .alignItems(VerticalAlign.Center)
              .onClick((): void => {
                this.attributionExpanded = !this.attributionExpanded;
              });
              if (this.attributionExpanded) {
                Column({ space: 6 }) {
                  if (this.imageAttachments().length > 0) {
                    this.AttachmentImages();
                  }
                  if (this.fileAttachments().length > 0) {
                    Column({ space: 4 }) {
                      ForEach(this.fileAttachments(), (item: ThreadAttachment) => {
                        MessageAttachmentFileCard({
                          attachment: item,
                          onOpenAttachment: this.onOpenAttachment,
                        });
                      }, (item: ThreadAttachment, index: number): string => `${index}:${item.id}:${item.name}`);
                    }
                    .width('100%');
                  }
                  if (this.messageText().length > 0) {
                    Text(this.messageText())
                      .fontSize(15)
                      .fontColor(IosTheme.AGENT_PILL_FG)
                      .width('100%');
                  }
                }
                .padding({ left: 14, right: 14, bottom: 10 })
                .width('100%');
              }
            }
            .width('85%')
            .borderRadius(20)
            .backgroundColor(IosTheme.AGENT_PILL_BG)
            .alignItems(HorizontalAlign.Start)
            .accessibilityText(`${attributionPillLabel(this.presentation().attribution)} ${attributionSummary(this.messageText())}`);
          } else {
            if (this.imageAttachments().length > 0) {
              this.AttachmentImages();
            }
            if (this.fileAttachments().length > 0) {
              Column({ space: 4 }) {
                ForEach(this.fileAttachments(), (item: ThreadAttachment) => {
                  MessageAttachmentFileCard({
                    attachment: item,
                    onOpenAttachment: this.onOpenAttachment,
                  });
                }, (item: ThreadAttachment, index: number): string => `${index}:${item.id}:${item.name}`);
              }
              .width(ATTACHMENT_CARD_WIDTH);
            }
            if (this.messageText().length > 0) {
              Text(this.messageText())
                .fontSize(16)
                .fontColor(IosTheme.USER_BUBBLE_FG)
                .width('100%');
            }
            if (this.isPending()) {
              Text('Sending…')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
          }
        }
        .constraintSize({ maxWidth: '85%' })
        .padding(this.presentation().attribution.length > 0
          ? { left: 0, right: 0, top: 0, bottom: 0 }
          : { left: 14, right: 14, top: 10, bottom: 10 })
        .borderRadius(20)
        .backgroundColor(this.presentation().attribution.length > 0
          ? Color.Transparent
          : IosTheme.USER_BUBBLE_BG)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%');

      if (this.presentation().attribution.length === 0 || this.attributionExpanded) {
        Row({ space: 8 }) {
          Blank();
          if (this.timeLabel().length > 0) {
            Text(this.timeLabel())
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          if (this.messageText().length > 0) {
            Text('Copy')
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .onClick((): void => {
                void this.copyMessage();
              });
          }
        }
        .width('100%')
        .padding({ right: 4 });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.End)
    .padding({ left: 12, right: 12, top: 4, bottom: 4 });
  }

}

@Component
export struct DisclosureChevron {
  @Prop expanded: boolean = false;
  @Prop glyphSize: number = 11;
  @Prop pointsDownWhenClosed: boolean = false;

  build() {
    SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') :
      this.pointsDownWhenClosed ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
      .fontSize(this.glyphSize)
      .fontColor([IosTheme.FOREGROUND_MUTED])
      .accessibilityLevel('no');
  }
}

/** One settled run's whole turn of work, closed until the user opens it. */
@Component
export struct ThreadRunFoldRow {
  @Prop label: string = 'Worked';
  @Prop expanded: boolean = false;
  onToggle: () => void = (): void => {};

  build() {
    // iOS: compact "Worked for Xs >" (chevron points right when closed).
    Row({ space: 4 }) {
      Text(this.label)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);
      DisclosureChevron({ expanded: this.expanded, glyphSize: 11, pointsDownWhenClosed: false });
      Blank();
    }
    .width('100%')
    .height(28)
    .padding({ left: 2, right: 2 })
    .accessibilityText(this.label)
    .onClick(() => {
      this.onToggle();
    });
  }
}

/** The counted tool summary shown inside an opened run. */
@Component
export struct ThreadWorkGroupRow {
  @Prop label: string = '';
  @Prop expanded: boolean = false;
  /** iOS work-toggle thought preview (live + collapsed). */
  @Prop thought: string = '';
  @Prop hasFailure: boolean = false;
  @Prop @Watch('onShimmerChanged') shimmer: boolean = false;
  onToggle: () => void = (): void => {};
  @State private shimmerOpacity: number = 1;
  private shimmerTimer: number = -1;

  aboutToAppear(): void {
    this.restartShimmer();
  }

  aboutToDisappear(): void {
    this.stopShimmer();
  }

  onShimmerChanged(): void {
    this.restartShimmer();
  }

  private stopShimmer(): void {
    if (this.shimmerTimer >= 0) {
      clearInterval(this.shimmerTimer);
      this.shimmerTimer = -1;
    }
    this.shimmerOpacity = 1;
  }

  private restartShimmer(): void {
    this.stopShimmer();
    if (!this.shimmer) {
      return;
    }
    this.shimmerTimer = setInterval((): void => {
      this.shimmerOpacity = this.shimmerOpacity > 0.55 ? 0.35 : 1;
    }, 700);
  }

  private a11yLabel(): string {
    if (this.thought.length > 0) {
      return `${this.thought} ${this.label}`;
    }
    return this.label;
  }

  build() {
    // iOS ThreadWorkGroupToggle: optional thought preview above summary + chevron.
    Column({ space: 4 }) {
      if (this.thought.length > 0) {
        Row({ space: 6 }) {
          NativeIcon({
            name: NativeIcons.WORK_THINKING,
            glyphSize: 13,
            color: IosTheme.FOREGROUND_MUTED,
          });
          Text(this.thought)
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
        .padding({ left: 16, right: 2 })
        .onClick(() => {
          this.onToggle();
        });
      }

      Row({ space: 6 }) {
        // iOS mixed/tool summary uses hammer; Harmony maps WORK_TOOL → wrench_and_screwdriver.
        NativeIcon({
          name: NativeIcons.WORK_TOOL,
          glyphSize: 13,
          color: this.hasFailure
            ? IosTheme.DANGER_FG
            : (this.shimmer ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED),
        });
        Text(this.label)
          .fontSize(13)
          .fontColor(this.hasFailure ? IosTheme.DANGER_FG : IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .flexShrink(1)
          .opacity(this.shimmer ? this.shimmerOpacity : 1);
        DisclosureChevron({ expanded: this.expanded, glyphSize: 10 });
        Blank();
      }
      .width('100%')
      .constraintSize({ minHeight: 30 })
      .height(30)
      .padding({ left: 16, right: 2 })
      .onClick(() => {
        this.onToggle();
      });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .accessibilityText(this.a11yLabel());
  }
}

/** A single thought, command, tool or file row; it opens on its own. */
@Component
export struct ThreadWorkRow {
  @Prop message: ThreadMessage | null = null;
  @Prop label: string = '';
  @Prop detail: string = '';
  @Prop expanded: boolean = false;
  @Prop pending: boolean = false;
  onToggle: () => void = (): void => {};
  /** Present when the command's full output can open in the terminal page. */
  onOpenCommandTerminal: ((itemId: string, label: string) => void) | null = null;

  private showTerminalAction(): boolean {
    return this.onOpenCommandTerminal !== null &&
      this.message !== null &&
      this.message.itemType === 'command_execution';
  }

  /** Semantic key aligned with apps/mobile thread-work-log workKindIcons. */
  private workIconName(): string {
    if (this.message === null) {
      return NativeIcons.WORK_TOOL;
    }
    if (this.message.role === 'reasoning' || this.message.itemType === 'reasoning') {
      // iOS: brain. Harmony has no brain SF; lightbulb is the mapped WORK_THINKING glyph.
      return NativeIcons.WORK_THINKING;
    }
    const itemType: string = this.message.itemType !== undefined ? this.message.itemType : '';
    if (itemType === 'command_execution') {
      // iOS: terminal → NativeIcons.TERMINAL (code_slash).
      return NativeIcons.TERMINAL;
    }
    if (itemType === 'file_change') {
      return NativeIcons.WORK_FILE;
    }
    if (itemType === 'file_search') {
      return NativeIcons.WORK_SEARCH;
    }
    if (itemType === 'web_search') {
      return NativeIcons.WORK_WEB;
    }
    // dynamic_tool / mixed / other → hammer on iOS; WORK_TOOL on Harmony.
    return NativeIcons.WORK_TOOL;
  }

  build() {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Row({ space: 6 }) {
          NativeIcon({
            name: this.workIconName(),
            glyphSize: 14,
            color: this.pending ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED,
          });
          Text(this.label)
            .fontSize(13)
            .fontColor(this.pending ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          DisclosureChevron({ expanded: this.expanded, glyphSize: 10 });
        }
        .layoutWeight(1)
        .height(30)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onToggle();
        });

        if (this.showTerminalAction()) {
          Row() {
            NativeIcon({ name: NativeIcons.TERMINAL, glyphSize: 13, color: IosTheme.FOREGROUND_MUTED });
          }
          .width(24)
          .height(24)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityText('Open in terminal')
          .onClick(() => {
            const open: ((itemId: string, label: string) => void) | null = this.onOpenCommandTerminal;
            if (open !== null && this.message !== null) {
              open(this.message.id, this.label);
            }
          });
        }
      }
      .width('100%')
      .height(30)
      .alignItems(VerticalAlign.Center);

      if (this.expanded && this.detail.length > 0) {
        // iOS work-log EdgeFade: screen-colored gradients when content continues past edges.
        Stack({ alignContent: Alignment.TopStart }) {
          Scroll() {
            Text(this.detail)
              .fontSize(12)
              .lineHeight(18)
              .fontFamily('monospace')
              .fontColor(IosTheme.FOREGROUND_TERTIARY)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%');
          }
          .width('100%')
          .constraintSize({ maxHeight: WORK_DETAIL_MAX_HEIGHT })
          .scrollBar(BarState.Off)
          .nestedScroll({
            scrollForward: NestedScrollMode.SELF_FIRST,
            scrollBackward: NestedScrollMode.SELF_FIRST,
          })
          .padding({ left: 10, right: 10, top: 8, bottom: 8 });

          Column()
            .width('100%')
            .height(16)
            .linearGradient({
              angle: 180,
              colors: [[IosTheme.SUBTLE_BG, 0.0], [Color.Transparent, 1.0]],
            })
            .hitTestBehavior(HitTestMode.None);

          Column()
            .width('100%')
            .height(16)
            .linearGradient({
              angle: 0,
              colors: [[IosTheme.SUBTLE_BG, 0.0], [Color.Transparent, 1.0]],
            })
            .hitTestBehavior(HitTestMode.None)
            .align(Alignment.BottomStart);
        }
        .width('100%')
        .constraintSize({ maxHeight: WORK_DETAIL_MAX_HEIGHT })
        .clip(true)
        .borderWidth({ left: 2 })
        .borderColor(IosTheme.BORDER)
        .backgroundColor(IosTheme.SUBTLE_BG);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 22, right: 2, top: 1, bottom: 1 });
  }
}


/** iOS ThreadContextDivider — centered label with hairlines (New session). */
@Component
export struct ThreadContextDivider {
  @Prop label: string = 'New session';

  build() {
    Row({ space: 10 }) {
      Divider()
        .layoutWeight(1)
        .color(IosTheme.SEPARATOR)
        .strokeWidth(1);
      Row({ space: 6 }) {
        Text(this.label)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      Divider()
        .layoutWeight(1)
        .color(IosTheme.SEPARATOR)
        .strokeWidth(1);
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 8, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.label);
  }
}

/** Nested subagent / child-session card inside a parent timeline (iOS SubagentRow). */
@Component
export struct ThreadSubagentCard {
  @Prop title: string = 'Subagent';
  @Prop status: string = '';
  @Prop pending: boolean = false;
  /** Child thread id when the wire provided one; empty disables open. */
  @Prop childThreadId: string = '';
  /** Opens the child subagent thread (iOS SubagentRow → linked thread). */
  onOpen: (() => void) | null = null;

  private canOpen(): boolean {
    return this.childThreadId.length > 0 && this.onOpen !== null;
  }

  private statusLabel(): string {
    if (this.status.length === 0) {
      return this.pending ? 'Running' : 'Done';
    }
    if (this.status === 'completed' || this.status === 'succeeded') {
      return 'Done';
    }
    if (this.status === 'failed' || this.status === 'error') {
      return 'Failed';
    }
    if (this.status === 'running' || this.status === 'in_progress' || this.pending) {
      return 'Running';
    }
    return this.status;
  }

  private statusColor(): string {
    const label: string = this.statusLabel();
    if (label === 'Failed') {
      return IosTheme.DANGER_FG;
    }
    if (label === 'Running') {
      return IosTheme.PRIMARY;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  build() {
    Row({ space: 10 }) {
      Column()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor(this.statusColor())
        .margin({ top: 6 });
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(this.title)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Text(this.statusLabel())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.statusColor());
        }
        .width('100%');
        Text('Subagent session')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
      if (this.canOpen()) {
        SymbolGlyph($r('sys.symbol.chevron_right'))
          .fontSize(12)
          .fontColor([IosTheme.FOREGROUND_MUTED]);
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(14)
    .backgroundColor(IosTheme.CARD_BG)
    .borderWidth(1)
    .borderColor(IosTheme.BORDER)
    .alignItems(VerticalAlign.Top)
    .opacity(this.canOpen() ? 1 : 0.72)
    .accessibilityText(`${this.title} ${this.statusLabel()}`)
    .accessibilityLevel(this.canOpen() ? 'yes' : 'no')
    .hitTestBehavior(HitTestMode.Default)
    .onClick(() => {
      if (!this.canOpen()) {
        return;
      }
      const handler = this.onOpen;
      if (handler !== null) {
        handler();
      }
    });
  }
}


/** iOS ThreadReasoningGroup — independent Thought / Thinking block with body visible. */
@Component
export struct ThreadThoughtGroup {
  @Prop label: string = 'Thought';
  @Prop detail: string = '';
  @Prop pending: boolean = false;

  private chromeLabel(): string {
    if (this.pending || this.label === 'Thinking') {
      return 'Thinking';
    }
    if (this.label.length > 0) {
      return this.label;
    }
    return 'Thought';
  }

  private hasDetail(): boolean {
    return this.detail.length > 0;
  }

  build() {
    // iOS ThreadReasoningGroup / work-toggle thought: brain icon + label, then body.
    // Body uses the same markdown renderer as assistant answers.
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        NativeIcon({
          name: NativeIcons.WORK_THINKING,
          glyphSize: 14,
          color: IosTheme.FOREGROUND_MUTED,
        });
        Text(this.chromeLabel())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .layoutWeight(1)
          .opacity(this.pending ? 0.72 : 1)
          .accessibilityText(this.chromeLabel());
      }
      .width('100%')
      .height(24)
      .alignItems(VerticalAlign.Center);

      if (this.hasDetail()) {
        Column() {
          MarkdownMessageContent({ text: this.detail });
        }
        .width('100%')
        .constraintSize({ maxHeight: WORK_DETAIL_MAX_HEIGHT })
        .clip(true);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 2, right: 2, top: 8, bottom: 8 });
  }
}

/** Shown at the tail while the server reports an active run (iOS ThreadThinkingRow). */
@Component
export struct ThreadThinkingRow {
  @Prop label: string = 'Thinking';
  /** Replaces Thinking while the provider has not started a turn (iOS providerStartingLabel). */
  @Prop providerStartingLabel: string = '';
  /** iOS providerStartingDriver — provider logo replaces the thinking glyph. */
  @Prop providerStartingDriver: string = '';
  @Prop @Watch('onShimmerChanged') shimmer: boolean = true;
  @State private shimmerOpacity: number = 1;
  private shimmerTimer: number = -1;

  aboutToAppear(): void {
    this.restartShimmer();
  }

  aboutToDisappear(): void {
    this.stopShimmer();
  }

  onShimmerChanged(): void {
    this.restartShimmer();
  }

  private stopShimmer(): void {
    if (this.shimmerTimer >= 0) {
      clearInterval(this.shimmerTimer);
      this.shimmerTimer = -1;
    }
    this.shimmerOpacity = 1;
  }

  private restartShimmer(): void {
    this.stopShimmer();
    if (!this.shimmer) {
      return;
    }
    this.shimmerTimer = setInterval((): void => {
      this.shimmerOpacity = this.shimmerOpacity > 0.55 ? 0.35 : 1;
    }, 520);
  }

  private displayLabel(): string {
    if (this.providerStartingLabel.length > 0) {
      return this.providerStartingLabel;
    }
    return this.label.length > 0 ? this.label : 'Thinking';
  }

  private showProviderLogo(): boolean {
    return this.providerStartingDriver.length > 0 && this.providerStartingLabel.length > 0;
  }

  build() {
    Row({ space: 6 }) {
      if (this.showProviderLogo()) {
        // iOS ThreadThinkingRow: ProviderIcon at 0.7 opacity while starting.
        Row() {
          ProviderIcon({ driver: this.providerStartingDriver, iconSize: 14 });
        }
        .opacity(0.7)
        .width(14)
        .height(14);
      } else {
        NativeIcon({
          name: NativeIcons.WORK_THINKING,
          glyphSize: 14,
          color: IosTheme.FOREGROUND_MUTED,
        });
      }
      Text(this.displayLabel())
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .layoutWeight(1)
        .opacity(this.shimmer ? this.shimmerOpacity : 1)
        .accessibilityText(this.displayLabel());
    }
    .width('100%')
    .constraintSize({ minHeight: 30 })
    .height(30)
    .padding({ left: 2, right: 2 })
    .alignItems(VerticalAlign.Center);
  }
}



/** iOS HtmlRenderWebView degraded card — Harmony has no nested WebView feed yet. */
@Component
export struct ThreadHtmlRenderFallback {
  @Prop title: string = 'HTML preview';
  @Prop pending: boolean = false;

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        NativeIcon({
          name: NativeIcons.WORK_WEB,
          glyphSize: 16,
          color: IosTheme.FOREGROUND_MUTED,
        });
        Text(this.title.length > 0 ? this.title : 'HTML preview')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Text(this.pending
        ? 'Rendering HTML…'
        : 'HTML preview is available on iOS/desktop. Harmony shows this card until WebView feed lands.')
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .borderWidth(1)
    .borderColor(IosTheme.BORDER)
    .margin({ top: 4, bottom: 8 })
    .accessibilityText(`HTML preview: ${this.title}`);
  }
}

/** iOS McpAppWebView degraded card. */
@Component
export struct ThreadMcpAppFallback {
  @Prop title: string = 'MCP app';
  @Prop pending: boolean = false;

  build() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        NativeIcon({
          name: NativeIcons.WORK_TOOL,
          glyphSize: 16,
          color: this.pending ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED,
        });
        Text(this.title.length > 0 ? this.title : 'MCP app')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Text(this.pending
        ? 'Loading MCP app…'
        : 'MCP app UI runs in a WebView on iOS. Harmony shows a summary card for now.')
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .borderWidth(1)
    .borderColor(IosTheme.BORDER)
    .margin({ top: 4, bottom: 8 })
    .accessibilityText(`MCP app: ${this.title}`);
  }
}

@Component
export struct AssistantMessageView {
  @Prop message: ThreadMessage | null = null;
  /** Present when this answer can be forked into a new thread. */
  onFork: (() => void) | null = null;

  private displayText(): string {
    if (this.message === null || this.message.text.length === 0) {
      return '…';
    }
    return this.message.text;
  }

  private streaming(): boolean {
    return this.message !== null && isMessageStreaming(this.message);
  }

  private hasCopyableText(): boolean {
    return this.message !== null && this.message.text.trim().length > 0;
  }

  private timeLabel(): string {
    if (this.message === null) {
      return '';
    }
    const ts: string = resolveAssistantTimestamp(this.message);
    return ts.length > 0 ? formatMessageTimestamp(ts) : '';
  }

  private async copyMessage(): Promise<void> {
    const text: string = this.message !== null ? this.message.text : '';
    if (text.length === 0) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.showCopyToast('Copied');
    } catch (_caught) {
      this.showCopyToast('Could not copy');
    }
  }

  private showCopyToast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (_caught) {
      // A toast is best-effort feedback.
    }
  }

  build() {
    Column({ space: 6 }) {
      MarkdownMessageContent({ text: this.displayText() });

      if (this.streaming() || this.timeLabel().length > 0 || this.hasCopyableText()) {
        Row({ space: 6 }) {
          if (this.streaming()) {
            Row({ space: 4 }) {
              Column()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor(IosTheme.STATUS_SKY);
              Text('Generating')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.STATUS_SKY);
            }
            .alignItems(VerticalAlign.Center);
          }
          // iOS assistant meta order: copy · branch · time.
          if (this.hasCopyableText()) {
            Row() {
              SymbolGlyph($r('sys.symbol.doc_filled_on_doc'))
                .fontSize(14)
                .fontColor([IosTheme.FOREGROUND_MUTED]);
            }
            .width(24)
            .height(24)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .accessibilityText('Copy message')
            .onClick(() => {
              this.copyMessage().catch(() => {});
            });
            if (this.onFork !== null) {
              Row() {
                SymbolGlyph($r('sys.symbol.arrow_triangle_merge'))
                  .fontSize(14)
                  .fontColor([IosTheme.FOREGROUND_MUTED]);
              }
              .width(24)
              .height(24)
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .accessibilityText('Branch from here')
              .onClick(() => {
                const fork: (() => void) | null = this.onFork;
                if (fork !== null) {
                  fork();
                }
              });
            }
          }
          if (this.timeLabel().length > 0) {
            Text(this.timeLabel())
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 2, bottom: 10 })
    .alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct SystemMessageView {
  @Prop message: ThreadMessage | null = null;

  private bodyText(): string {
    return this.message !== null ? this.message.text : '';
  }

  build() {
    Column() {
      Text(this.bodyText())
        .fontSize(12)
        .lineHeight(18)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .copyOption(CopyOptions.LocalDevice)
        .textAlign(TextAlign.Center);
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 6, bottom: 6 })
    .alignItems(HorizontalAlign.Center);
  }
}

@Component
export struct ScrollToBottomButton {
  onPress: () => void = (): void => {};

  build() {
    // 44pt hit target (iOS HIG); visible disc stays 36 so it doesn't crowd the composer.
    Row() {
      Row() {
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(16)
          .fontColor([IosTheme.FOREGROUND]);
      }
      .width(36)
      .height(36)
      .borderRadius(18)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .shadow({ radius: 8, color: '#66000000', offsetX: 0, offsetY: 2 });
    }
    .width(44)
    .height(44)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .accessibilityText('Scroll to bottom')
    .hitTestBehavior(HitTestMode.Default)
    .onClick(() => {
      this.onPress();
    });
  }
}
