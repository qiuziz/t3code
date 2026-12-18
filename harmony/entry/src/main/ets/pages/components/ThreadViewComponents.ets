import {
  IOS_THREAD_BODY_FONT_SIZE, IOS_THREAD_BODY_LINE_HEIGHT, scopedThreadTextVp,
  threadBodyFontVp, threadBodyLineVp, THREAD_SYSTEM_FONT_SCALE_KEY,
} from './ThreadChromePresentation';
import { pasteboard } from '@kit.BasicServicesKit';
import {
  AssistantQuote,
  MessageContextRecord,
  UserFileQuote,
  UserInlineContent,
  UserInlinePiece,
  buildUserInlineContent,
  contextSheetFields,
  fileQuoteLines,
  findContextRecord,
  flowPieces,
  readMessageContextRecords,
} from './MessageQuotes';
import { ThreadAttachment, ThreadMessage } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import { ComposerTokens } from './ComposerSurface';
import { NativeIcon, NativeIcons } from './NativeIcons';
import {
  ParsedUserQuote,
  UserContextChip,
  UserQuotedCitation,
  formatUserMessagePlainText,
  SubagentRowItem,
  SubagentRowTone,
  computeSubagentElapsedLabel,
  formatSubagentMetadataLine,
  isActiveSubagentStatus,
  parseUserQuotedMessage,
  resolveSubagentStatusLabel,
  resolveSubagentTone,
  resolveSubagentToneColor,
  summarizeSubagentStatuses,
  toSubagentRowItem,
} from './SubagentPresentation';
import { FileIcon, resolveFileIconKey } from './FileIcon';
import { fileIconResource } from './FileIconAssets';
import { formatMessageTimestamp } from './ThreadListModel';
import { formatErrorMessage } from '../../model/ViewModels';
import {
  MarkdownBlock,
  MarkdownInlineSpan,
  TableAlign,
  parseInlineSpans,
  parseMarkdownBlocks,
} from './MarkdownParser';
import { ProviderIcon } from './ProviderIcon';
import { requestThreadMessageJump } from '../../model/ThreadMessageJump';
import { checkedPrompt } from '../../model/ThreadPromptLink';

/** iOS fencedCodeMarkdown (apps/mobile/src/native/codeBlockMarkdown.ts:33-38). */
function fencedCodeMarkdown(code: string, language: string): string {
  let longest: number = 0;
  const runs: RegExpMatchArray | null = code.match(/\x60+/g);
  if (runs !== null) {
    for (let i: number = 0; i < runs.length; i++) {
      longest = Math.max(longest, runs[i].length);
    }
  }
  const fence: string = '\x60'.repeat(Math.max(3, longest + 1));
  return fence + language + '\n' + code + '\n' + fence;
}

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
  /** Time-interval grouped timestamp visibility for user/assistant messages. */
  showTimestamp: boolean;
  /** Grouped subagents when kind is subagent-group (1:1 iOS ThreadSubagentGroup). */
  subagents?: SubagentRowItem[];
  /** Inline viewed-image paths when kind is viewed-images (1:1 iOS ThreadFeed viewed-images). */
  viewedImages?: string[];
  /** iOS userMessageGrouping.continuesSteer: this steer follows another own steer, so it drops its badge. */
  continuesSteer?: boolean;
}

export interface ThreadTimelineOptions {
  /** The server reports an active run for this thread. */
  threadActive: boolean;
  expandedRunKeys: string[];
  collapsedRunKeys: string[];
  expandedGroupKeys: string[];
  expandedRowIds: string[];
  expandedThoughtIds: string[];
  collapsedThoughtIds: string[];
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
const THOUGHT_PREVIEW_MAX_HEIGHT: number = 108;
const TIMESTAMP_GROUP_GAP_MS: number = 5 * 60 * 1000;

function calendarDayKeyFromMs(timestampMs: number): string {
  const d: Date = new Date(timestampMs);
  return `${d.getFullYear()}-${d.getMonth() + 1}-${d.getDate()}`;
}

function resolveThoughtExpanded(thoughtId: string, pending: boolean, options: ThreadTimelineOptions): boolean {
  if (containsValue(options.expandedThoughtIds, thoughtId)) {
    return true;
  }
  if (containsValue(options.collapsedThoughtIds, thoughtId)) {
    return false;
  }
  // Running thoughts show a capped live preview; settled thoughts auto-collapse.
  return pending;
}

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

/** User rows and system rows end a response, except subagent rows, which iOS keeps inside the turn. */
function isResponseBoundary(message: ThreadMessage): boolean {
  if (message.role === 'user') {
    return true;
  }
  return message.role === 'system' && message.itemType !== 'subagent';
}

/** iOS isSteerMessage (client-runtime work-log/threadFeed.ts:2004-2009). */
export function isSteerMessage(message: ThreadMessage): boolean {
  return message.role === 'user' &&
    (message.inputIntent === 'steer' || message.inputIntent === 'promoted_queued_to_steer');
}

/** iOS request items that pause a turn for the user (shared turnFoldReplies.ts INTERACTIVE_REQUEST_TYPES). */
const INTERACTIVE_REQUEST_TYPES: string[] = [
  'user_input_request', 'approval_request', 'secret_request', 'link_request', 'feedback_request', 'handoff_request',
];
/** The request cards iOS renders on their own (ThreadFeed.tsx:2357-2395; threadFeed.ts:518-528). */
const REQUEST_CARD_TYPES: string[] = ['secret_request', 'link_request', 'feedback_request', 'handoff_request'];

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
    if (message.pending || isMessageStreaming(message)) {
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

/** The run's start, which the live "Working for …" fold counts from. */
function runFoldStartedAt(group: ThreadMessage[]): string {
  for (let i: number = 0; i < group.length; i++) {
    const startedAt: string | undefined = group[i].runStartedAt;
    if (startedAt !== undefined && startedAt.length > 0) {
      return startedAt;
    }
  }
  return '';
}

function runFoldLabel(group: ThreadMessage[], active: boolean): string {
  let status: string = '';
  let startedAt: string = '';
  let completedAt: string = '';
  for (let i: number = 0; i < group.length; i++) {
    const msg: ThreadMessage = group[i];
    if (status.length === 0 && msg.runStatus !== undefined && msg.runStatus.length > 0) {
      status = msg.runStatus;
    }
    if (startedAt.length === 0 && msg.runStartedAt !== undefined && msg.runStartedAt.length > 0) {
      startedAt = msg.runStartedAt;
    }
    if (completedAt.length === 0 && msg.runCompletedAt !== undefined && msg.runCompletedAt.length > 0) {
      completedAt = msg.runCompletedAt;
    }
  }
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
  // iOS summarizedSteps (presentation.ts:835-841): approvals count only when every step is one.
  const onlyApprovals: boolean = group.every((m: ThreadMessage): boolean =>
    m.role === 'assistant' || m.itemType === 'approval_request');
  for (let i: number = 0; i < group.length; i++) {
    const message: ThreadMessage = group[i];
    if (message.role === 'assistant') {
      continue;
    }
    const itemType: string = message.itemType !== undefined ? message.itemType : '';
    if (itemType === 'approval_request' && !onlyApprovals) {
      continue;
    }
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

function workItemIsActive(message: ThreadMessage): boolean {
  return isMessageStreaming(message) || isItemActiveStatus(message.status ?? '');
}

function latestLiveWorkItem(group: ThreadMessage[]): ThreadMessage | null {
  let latest: ThreadMessage | null = null;
  for (let i: number = group.length - 1; i >= 0; i--) {
    const item: ThreadMessage = group[i];
    if (!isThreadWorkMessage(item) || looksLikeMcpAppMessage(item) ||
      (item.itemType === 'dynamic_tool' && isHtmlRenderToolName(item.text))) {
      continue;
    }
    if (latest === null) {
      latest = item;
    }
    if (workItemIsActive(item)) {
      return item;
    }
  }
  return latest;
}

function liveWorkGroupLabel(item: ThreadMessage, expanded: boolean, thought: string): string {
  const itemActive: boolean = workItemIsActive(item);
  if (isReasoningMessage(item)) {
    if (!expanded && thought.length === 0 && item.text.trim().length > 0) {
      return compactWorkLabel(item.text);
    }
    return itemActive ? 'Thinking' : 'Thought';
  }
  const status: string = item.status ?? '';
  if (item.itemType === 'command_execution') {
    // Match iOS's compact action + program header, not the complete invocation.
    // Keep the ordinary command row and its output disclosure unchanged.
    const firstToken: string = item.text.trim().split(/\s+/, 1)[0];
    const token: string = /^[/a-zA-Z0-9_.-]+$/.test(firstToken) ? firstToken : '';
    const program: string = token.length > 0 ? token.substring(token.lastIndexOf('/') + 1) : '';
    const name: string = program.length > 0 && program.length <= 40 ? program : 'command';
    if (status === 'failed' || status === 'error') return `Failed ${name}`;
    if (status === 'declined') return `Declined ${name}`;
    if (status === 'stopped' || status === 'cancelled' || status === 'interrupted') return `Stopped ${name}`;
    if (!itemActive && (status.length === 0 || status === 'idle')) return 'Command';
    return `Running ${name}`;
  }
  if (item.itemType === 'file_search') return 'Searching code';
  if (item.itemType === 'web_search') return 'Searching the web';
  if (item.itemType === 'file_change') return 'Editing files';
  return workRowLabel(item, expanded);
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
  turnActive: boolean,
  labelSourceGroup: ThreadMessage[],
  contentOnly: boolean = false,
): void {
  // iOS deriveThreadFeedRunFolds: one fold per turn covering reasoning, tools,
  // and intermediate assistant commentary; auto-collapses when the turn settles.
  const segmentKey: string = `${runKey}#${group[0].id}`;
  const active: boolean = turnActive || groupIsActive(group);
  let expanded: boolean = active;
  if (!active) {
    if (containsValue(options.expandedRunKeys, segmentKey)) {
      expanded = true;
    } else if (containsValue(options.collapsedRunKeys, segmentKey)) {
      expanded = false;
    }
  }
  const label: string = runFoldLabel(labelSourceGroup.length > 0 ? labelSourceGroup : group, active);
  if (!contentOnly) {
  rows.push({
    id: `run:${segmentKey}`,
    kind: 'run-fold',
    message: null,
    label: label,
    // A run fold has no detail text; it carries the run start for the live Working clock.
    detail: active ? runFoldStartedAt(labelSourceGroup.length > 0 ? labelSourceGroup : group) : '',
    expanded: expanded,
    pending: active,
    runKey: segmentKey,
    revision: `${label}|${expanded ? '1' : '0'}|${active ? '1' : '0'}`,
    thought: '',
    hasFailure: false,
    shimmer: false,
    showTimestamp: false,
  });
  }
  if (!expanded && !contentOnly) {
    return;
  }
  // iOS ThreadReasoningGroup: reasoning-only runs render as an independent Thought block;
  // capped preview while running, auto-collapsed once settled.
  if (groupIsAllReasoning(group)) {
    const thoughtPending: boolean = active || groupIsActive(group);
    const thoughtLabel: string = thoughtPending ? 'Thinking' : 'Thought';
    const thoughtId: string = `thought:${segmentKey}`;
    const thoughtExpanded: boolean = resolveThoughtExpanded(thoughtId, thoughtPending, options);
    const thoughtDetail: string = joinReasoningDetail(group);
    rows.push({
      id: thoughtId,
      kind: 'thought-group',
      message: group[0],
      label: thoughtLabel,
      detail: thoughtDetail,
      expanded: thoughtExpanded,
      pending: thoughtPending,
      runKey: segmentKey,
      revision: `${thoughtLabel}|${thoughtDetail.length}|${thoughtPending ? '1' : '0'}|${thoughtExpanded ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: thoughtPending,
      showTimestamp: false,
    });
    return;
  }
  const groupExpanded: boolean = containsValue(options.expandedGroupKeys, segmentKey);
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
    const liveItem: ThreadMessage | null = latestLiveWorkItem(group);
    if (liveItem !== null) {
      groupLabel = liveWorkGroupLabel(liveItem, groupExpanded, thoughtPreview);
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
    revision: `${groupLabel}|${groupExpanded ? '1' : '0'}|${thoughtPreview}|${failure ? '1' : '0'}|${active ? '1' : '0'}`,
    thought: thoughtPreview,
    hasFailure: failure,
    shimmer: active,
    showTimestamp: false,
  });
  for (let i: number = 0; i < group.length; i++) {
    const message: ThreadMessage = group[i];
    // Intermediate assistant commentary inside a turn renders without meta footer (iOS ThreadFeed).
    if (message.role === 'assistant') {
      const updatedAt: string = message.updatedAt !== undefined ? message.updatedAt : '';
      rows.push({
        id: `message:${message.id}`,
        kind: 'assistant',
        message: message,
        label: '',
        detail: '',
        expanded: false,
        pending: message.pending,
        runKey: segmentKey,
        revision: `${message.pending ? '1' : '0'}|${message.status ?? ''}|${message.text.length}|${message.createdAt}|${updatedAt}` +
          `|${attachmentsKey(message)}|0`,
        thought: '',
        hasFailure: false,
        shimmer: false,
        showTimestamp: false,
      });
      continue;
    }
    // iOS ThreadReasoningGroup: reasoning keeps independent Thought chrome even
    // inside a mixed tool run; capped preview while running, auto-collapsed once settled.
    if (isReasoningMessage(message)) {
      if (!groupExpanded) {
        continue;
      }
      const thoughtPending: boolean = message.pending;
      const thoughtLabel: string = thoughtPending ? 'Thinking' : 'Thought';
      const thoughtId: string = `thought:${message.id}`;
      const thoughtExpanded: boolean = resolveThoughtExpanded(thoughtId, thoughtPending, options);
      const thoughtDetail: string = message.text;
      rows.push({
        id: thoughtId,
        kind: 'thought-group',
        message: message,
        label: thoughtLabel,
        detail: thoughtDetail,
        expanded: thoughtExpanded,
        pending: thoughtPending,
        runKey: segmentKey,
        revision: `${thoughtLabel}|${thoughtDetail.length}|${thoughtPending ? '1' : '0'}|${thoughtExpanded ? '1' : '0'}`,
        thought: '',
        hasFailure: false,
        shimmer: thoughtPending,
        showTimestamp: false,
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
        showTimestamp: false,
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
        showTimestamp: false,
      });
      continue;
    }
    if (!groupExpanded) {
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
      showTimestamp: false,
    });
  }
}

function pushAssistantRow(
  rows: ThreadTimelineItem[],
  message: ThreadMessage,
  showMeta: boolean,
): void {
  const updatedAt: string = message.updatedAt !== undefined ? message.updatedAt : '';
  rows.push({
    id: `message:${message.id}`,
    kind: 'assistant',
    message: message,
    label: '',
    detail: '',
    expanded: false,
    pending: message.pending,
    runKey: '',
    revision: `${message.pending ? '1' : '0'}|${message.status ?? ''}|${message.text.length}|${message.createdAt}|${updatedAt}` +
      `|${attachmentsKey(message)}|${showMeta ? '1' : '0'}`,
    thought: '',
    hasFailure: false,
    shimmer: false,
    showTimestamp: showMeta,
  });
}

function pushSubagentGroupRow(
  rows: ThreadTimelineItem[],
  messages: ThreadMessage[],
  options: ThreadTimelineOptions,
): void {
  if (messages.length === 0) {
    return;
  }
  const agents: SubagentRowItem[] = [];
  const revParts: string[] = [];
  let anyPending: boolean = false;
  for (let i: number = 0; i < messages.length; i++) {
    const item: SubagentRowItem = toSubagentRowItem(messages[i]);
    agents.push(item);
    if (item.pending || isActiveSubagentStatus(item.status)) {
      anyPending = true;
    }
    revParts.push(`${item.id}:${item.status}:${item.detail.length}:${item.completedAt}`);
  }
  const first: ThreadMessage = messages[0];
  const groupKey: string = `subagent-group:${first.id}`;
  const expanded: boolean = agents.length === 1 || options.expandedGroupKeys.indexOf(groupKey) >= 0;
  rows.push({
    id: groupKey,
    kind: 'subagent-group',
    message: first,
    label: agents.length === 1 ? agents[0].title : `${agents.length} subagents`,
    detail: summarizeSubagentStatuses(agents),
    expanded: expanded,
    pending: anyPending,
    runKey: groupKey,
    revision: `subgrp|${expanded ? '1' : '0'}|${revParts.join(',')}`,
    thought: '',
    hasFailure: false,
    shimmer: false,
    showTimestamp: false,
    subagents: agents,
  });
}

/** One presented unit of a turn: a run of work rows, or one row iOS places on its own. */
interface SegmentEntry {
  kind: string;
  messages: ThreadMessage[];
  images: string[];
}

function segmentEntry(kind: string, messages: ThreadMessage[]): SegmentEntry {
  return { kind: kind, messages: messages, images: [] };
}

function isHtmlRenderMessage(message: ThreadMessage): boolean {
  return message.itemType === 'dynamic_tool' && isHtmlRenderToolName(message.text);
}

/**
 * Splits a turn into entries the way iOS groups feed rows: adjacent subagents form one
 * group, notifications and html/MCP cards stand alone, and work, reasoning and
 * intermediate assistant text share the foldable run between them.
 */
function buildSegmentEntries(segment: ThreadMessage[]): SegmentEntry[] {
  const entries: SegmentEntry[] = [];
  const viewedImages: string[] = [];
  const pushWork = (item: ThreadMessage): void => {
    const last: SegmentEntry | undefined = entries.length > 0 ? entries[entries.length - 1] : undefined;
    if (last !== undefined && last.kind === 'work') {
      last.messages.push(item);
    } else {
      entries.push(segmentEntry('work', [item]));
    }
  };
  for (let k: number = 0; k < segment.length; k++) {
    const item: ThreadMessage = segment[k];
    const itemType: string = item.itemType !== undefined ? item.itemType : '';
    if (item.role === 'user') {
      // Only a steer reaches a turn segment: it stays at its place, under the run (threadFeed.ts:1520-1536).
      entries.push(segmentEntry('steer', [item]));
    } else if (REQUEST_CARD_TYPES.indexOf(itemType) >= 0) {
      entries.push(segmentEntry('request', [item]));
    } else if (itemType === 'viewed_image') {
      const path: string = item.text.trim();
      if (path.length > 0 && viewedImages.indexOf(path) < 0) {
        viewedImages.push(path);
      }
    } else if (itemType === 'subagent') {
      const last: SegmentEntry | undefined = entries.length > 0 ? entries[entries.length - 1] : undefined;
      // iOS threadFeed.ts:1251-1258: one group per run and provider turn.
      if (last !== undefined && last.kind === 'subagents' &&
        (last.messages[0].providerTurnId ?? '') === (item.providerTurnId ?? '')) {
        last.messages.push(item);
      } else {
        entries.push(segmentEntry('subagents', [item]));
      }
    } else if (itemType === 'notification') {
      entries.push(segmentEntry('notification', [item]));
    } else if (itemType === 'proposed_plan') {
      // iOS itemIsProminent (threadFeed.ts:518-528): the plan stands alone as a card.
      entries.push(segmentEntry('plan', [item]));
    } else if (itemType === 'user_input_request' && item.questionAnswered === true) {
      // iOS isStandaloneActivity (threadFeed.ts:1245-1249): an answered question is its own row.
      entries.push(segmentEntry('question', [item]));
    } else if (itemType === 'sent-message') {
      entries.push(segmentEntry('sent-message', [item]));
    } else if (isHtmlRenderMessage(item)) {
      entries.push(segmentEntry('html-render', [item]));
    } else if (looksLikeMcpAppMessage(item)) {
      entries.push(segmentEntry('mcp-app', [item]));
    } else if (item.role === 'assistant') {
      entries.push(segmentEntry('assistant', [item]));
    } else {
      pushWork(item);
    }
  }
  // Viewed images keep their Harmony place: one grid before the turn's final reply.
  if (viewedImages.length > 0) {
    const grid: SegmentEntry = segmentEntry('viewed-images', []);
    grid.images = viewedImages;
    let at: number = entries.length;
    for (let e: number = entries.length - 1; e >= 0; e--) {
      if (entries[e].kind === 'assistant') {
        at = e;
      }
    }
    entries.splice(at, 0, grid);
  }
  return entries;
}

function entryAssistant(entry: SegmentEntry): ThreadMessage | null {
  return entry.kind === 'assistant' ? entry.messages[0] : null;
}

/** iOS isTerminalFeedMessage: the last message entry that is not an async delivery. */
function isTerminalEntry(entry: SegmentEntry): boolean {
  const assistant: ThreadMessage | null = entryAssistant(entry);
  return assistant !== null && assistant.delivery !== 'async';
}

function isLiveSubagentGroup(entry: SegmentEntry): boolean {
  for (let i: number = 0; i < entry.messages.length; i++) {
    const m: ThreadMessage = entry.messages[i];
    const status: string = m.subagentStatus !== undefined ? m.subagentStatus : (m.status !== undefined ? m.status : '');
    if (m.pending || isActiveSubagentStatus(status)) {
      return true;
    }
  }
  return false;
}

/** iOS staysOutOfFold, for the entry kinds Harmony presents. */
function staysOutOfFold(entry: SegmentEntry): boolean {
  // plan / question: iOS keeps prominent rows and answered questions out of the fold (threadFeed.ts:1860-1866).
  // steer: a user row, never hidden; request: prominent request cards (threadFeed.ts:518-528).
  return entry.kind === 'steer' || entry.kind === 'request' ||
    entry.kind === 'html-render' || entry.kind === 'mcp-app' || entry.kind === 'sent-message' ||
    entry.kind === 'notification' || entry.kind === 'plan' || entry.kind === 'question' || (entry.kind === 'subagents' && isLiveSubagentGroup(entry));
}

function isFoldableTrailingEntry(entry: SegmentEntry): boolean {
  if (entry.kind !== 'work') {
    return false;
  }
  for (let i: number = 0; i < entry.messages.length; i++) {
    const m: ThreadMessage = entry.messages[i];
    if (workItemIsActive(m) || messageIndicatesToolFailure(m)) {
      return false;
    }
  }
  return true;
}

const RICH_STRUCTURE_RE: RegExp = /(?:^#{1,6}\s+\S|^```|^\|.+\|\s*$)/m;
const LIST_ITEM_RE: RegExp = /^\s*(?:[-*+]|\d+\.)\s+\S/gm;
const INTERIM_NARRATION_START_RE: RegExp =
  /^(?:now )?(?:let me|i(?:['’]ll| will| am|['’]m) (?:now |going to )?(?:check|read|look|inspect|run|search|edit|update|fix|test|verify|start|open|create|write|build|investigate|fetch|pull|push|commit|wait|watch|review|compare|trace|find|grep|scan|query|continue|proceed|try|clean|kill|stop)|i(?:['’]m| am) (?:now |still |currently )?(?:checking|reading|looking|inspecting|running|searching|editing|updating|fixing|testing|verifying|starting|opening|creating|writing|building|investigating|fetching|pulling|pushing|committing|waiting|watching|reviewing|comparing|tracing|finding|grepping|scanning|querying|continuing|proceeding|trying|cleaning|killing|stopping))\b/i;
const ANSWER_OPENER_RE: RegExp =
  /^(?:now )?let me\s+(?:just |briefly )?(?:take a (?:moment|second) to )?(?:know|be (?:clear|honest|direct|upfront|explicit)|summari[sz]e|explain|clarify|recap|answer|restate|reiterate)\b/i;
const HOUSEKEEPING_TOOL_RE: RegExp =
  /(?:^|[._:/-])(?:watch_pull_request|unwatch_pull_request|link_pull_requests?|link_issue|t3_background_wait|taskstop|manage_task|t3_preview_close|preview_close|device_close|t3_thread_organize)$/i;

function listItemCount(text: string): number {
  const matches: RegExpMatchArray | null = text.match(LIST_ITEM_RE);
  return matches === null ? 0 : matches.length;
}

function isShortInterimNarration(text: string): boolean {
  return text.length < 320 && text.indexOf('\n\n') < 0 && !RICH_STRUCTURE_RE.test(text) &&
    listItemCount(text) === 0 && INTERIM_NARRATION_START_RE.test(text.trim()) &&
    !ANSWER_OPENER_RE.test(text.trim());
}

function isThinReply(text: string): boolean {
  return text.length <= 260 && !RICH_STRUCTURE_RE.test(text) && listItemCount(text) < 2;
}

/** shared TurnFoldReplyEntry (turnFoldReplies.ts), flattened from one segment entry. */
interface FoldReply {
  kind: string;
  message: ThreadMessage | null;
  toolName: string;
}

function foldReply(kind: string, message: ThreadMessage | null, toolName: string): FoldReply {
  return { kind: kind, message: message, toolName: toolName };
}

/**
 * iOS deriveFeedFoldRetainedAssistantIds input (threadFeed.ts:1448-1472, 1595-1606): one reply
 * entry per item, a steer marker at each split, question-answer for an answered question.
 */
function foldReplies(entries: SegmentEntry[], splitSteers: number[]): FoldReply[] {
  const replies: FoldReply[] = [];
  for (let i: number = 0; i < entries.length; i++) {
    const entry: SegmentEntry = entries[i];
    if (entry.kind === 'steer') {
      if (splitSteers.indexOf(i) >= 0) {
        replies.push(foldReply('steer', null, ''));
      }
    } else if (entry.kind === 'assistant') {
      replies.push(foldReply('assistant', entry.messages[0], ''));
    } else if (entry.kind === 'question') {
      replies.push(foldReply('question-answer', null, ''));
    } else if (entry.kind === 'request') {
      replies.push(foldReply('interactive-pause', null, ''));
    } else if (entry.kind === 'work') {
      for (let w: number = 0; w < entry.messages.length; w++) {
        const m: ThreadMessage = entry.messages[w];
        const itemType: string = m.itemType ?? '';
        if (isReasoningMessage(m)) {
          replies.push(foldReply('reasoning', null, ''));
        } else if (INTERACTIVE_REQUEST_TYPES.indexOf(itemType) >= 0) {
          replies.push(foldReply('interactive-pause', null, ''));
        } else {
          replies.push(foldReply('work', null, itemType === 'dynamic_tool' ? m.text : ''));
        }
      }
    } else if (entry.kind !== 'viewed-images') {
      replies.push(foldReply('work', null, ''));
    }
  }
  return replies;
}

const QUESTION_TOOL_RE: RegExp = /(?:^|[._:/-])(?:askuserquestion|ask_question)$/i;
const INTERACTIVE_PAUSE_TOOL_RE: RegExp = /(?:^|[._:/-])(?:askuserquestion|ask_question|request_secret)$/i;

function isAsyncReply(reply: FoldReply): boolean {
  return reply.kind === 'assistant' && reply.message !== null && reply.message.delivery === 'async';
}

function toolMatches(reply: FoldReply, pattern: RegExp): boolean {
  return reply.kind === 'work' && reply.toolName.length > 0 && pattern.test(reply.toolName);
}

/** shared replyBefore: the reply before index, skipping reasoning and what skip accepts. */
function replyBefore(replies: FoldReply[], index: number, skip: (reply: FoldReply) => boolean): ThreadMessage | null {
  for (let cursor: number = index - 1; cursor >= 0; cursor--) {
    const reply: FoldReply = replies[cursor];
    if (reply.kind === 'reasoning' || skip(reply)) {
      continue;
    }
    return reply.kind === 'assistant' ? reply.message : null;
  }
  return null;
}

/**
 * shared selectRetainedTurnFoldAssistantIds (turnFoldReplies.ts): async replies, the reply
 * before an answered question or a steer, and the answer a short sign-off followed; plus
 * final_answer replies (threadFeed.ts:1436-1444).
 */
function retainedAssistantIds(entries: SegmentEntry[], splitSteers: number[]): Set<string> {
  const retained: Set<string> = new Set<string>();
  for (let i: number = 0; i < entries.length; i++) {
    const assistant: ThreadMessage | null = entryAssistant(entries[i]);
    if (assistant !== null && assistant.phase === 'final_answer') {
      retained.add(assistant.id);
    }
  }
  const replies: FoldReply[] = foldReplies(entries, splitSteers);
  let terminalIndex: number = -1;
  for (let index: number = 0; index < replies.length; index++) {
    const entry: FoldReply = replies[index];
    if (entry.kind === 'assistant' && !isAsyncReply(entry)) {
      terminalIndex = index;
    }
    if (isAsyncReply(entry) && entry.message !== null) {
      retained.add(entry.message.id);
      continue;
    }
    if (entry.kind === 'question-answer') {
      const reply: ThreadMessage | null = replyBefore(replies, index,
        (skipped: FoldReply): boolean => isAsyncReply(skipped) || toolMatches(skipped, QUESTION_TOOL_RE));
      if (reply !== null && reply.phase !== 'commentary') {
        retained.add(reply.id);
      }
    }
    if (entry.kind === 'steer') {
      let crossedPause: boolean = false;
      const reply: ThreadMessage | null = replyBefore(replies, index, (skipped: FoldReply): boolean => {
        if (isAsyncReply(skipped)) {
          return true;
        }
        const pause: boolean = skipped.kind === 'interactive-pause' || skipped.kind === 'question-answer' ||
          toolMatches(skipped, INTERACTIVE_PAUSE_TOOL_RE);
        crossedPause = crossedPause || pause;
        return pause;
      });
      if (reply === null || reply.phase === 'commentary') {
        continue;
      }
      const text: string = reply.text.trim();
      if (crossedPause || (text.length >= 120 && !isShortInterimNarration(text))) {
        retained.add(reply.id);
      }
    }
  }
  if (terminalIndex < 0) {
    return retained;
  }
  const terminal: ThreadMessage | null = replies[terminalIndex].message;
  if (terminal === null) {
    return retained;
  }
  const terminalText: string = terminal.text.trim();
  if (!isThinReply(terminalText)) {
    return retained;
  }
  let housekeeping: number = 0;
  const reply: ThreadMessage | null = replyBefore(replies, terminalIndex, (skipped: FoldReply): boolean => {
    if (skipped.kind === 'assistant') {
      return isAsyncReply(skipped) || (skipped.message !== null && skipped.message.text.trim().length < 180);
    }
    if (!toolMatches(skipped, HOUSEKEEPING_TOOL_RE)) {
      return false;
    }
    housekeeping += 1;
    return housekeeping <= 4;
  });
  if (reply === null || reply.phase !== undefined) {
    return retained;
  }
  const text: string = reply.text.trim();
  if (text.length >= terminalText.length * 1.5 && !isShortInterimNarration(text)) {
    retained.add(reply.id);
  }
  return retained;
}

function pushViewedImagesRow(rows: ThreadTimelineItem[], images: string[], runKey: string): void {
  rows.push({
    id: `viewed-images:${runKey}`,
    kind: 'viewed-images',
    message: null,
    label: '',
    detail: '',
    expanded: false,
    pending: false,
    runKey: runKey,
    revision: images.join('|'),
    thought: '',
    hasFailure: false,
    shimmer: false,
    showTimestamp: false,
    viewedImages: images,
  });
}

function pushStandaloneRow(rows: ThreadTimelineItem[], entry: SegmentEntry, runKey: string): void {
  const message: ThreadMessage = entry.messages[0];
  if (entry.kind === 'plan' || entry.kind === 'question') {
    const detail: string = entry.kind === 'question' && message.detail !== undefined ? message.detail : '';
    rows.push({
      id: `${entry.kind}:${message.id}`,
      kind: entry.kind,
      message: message,
      // The answer preview renders as its own span after the title (ThreadWorkRow answerPreview).
      label: entry.kind === 'plan' ? '' : message.text,
      detail: detail,
      expanded: false,
      pending: message.pending,
      runKey: runKey,
      revision: `${entry.kind}|${message.text.length}|${detail.length}|${message.pending ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: false,
      showTimestamp: false,
    });
    return;
  }
  if (entry.kind === 'request') {
    rows.push({
      id: `request:${message.id}`,
      kind: 'request',
      message: message,
      label: '',
      detail: '',
      expanded: false,
      pending: false,
      runKey: runKey,
      revision: `request|${message.requestStatus ?? ''}|${message.requestLabel ?? ''}|${message.requestFailure ?? ''}`,
      thought: '',
      hasFailure: false,
      shimmer: false,
      showTimestamp: false,
    });
    return;
  }
  if (entry.kind === 'steer') {
    const updatedAt: string = message.updatedAt !== undefined ? message.updatedAt : '';
    rows.push({
      id: `message:${message.id}`,
      kind: 'user',
      message: message,
      label: '',
      detail: '',
      expanded: false,
      pending: message.pending,
      runKey: '',
      revision: `${message.pending ? '1' : '0'}|${message.status ?? ''}|${message.text.length}|${message.createdAt}|${updatedAt}` +
        `|${attachmentsKey(message)}|steer|1`,
      thought: '',
      hasFailure: false,
      shimmer: false,
      showTimestamp: true,
    });
    return;
  }
  if (entry.kind === 'notification') {
    const child: string = message.notificationChildThreadId !== undefined ? message.notificationChildThreadId : '';
    const detail: string = message.detail !== undefined ? message.detail : '';
    rows.push({
      id: `notification:${message.id}`,
      kind: 'notification',
      message: message,
      label: message.text,
      detail: detail,
      expanded: false,
      pending: false,
      runKey: runKey,
      revision: `notif|${message.text.length}|${detail.length}|${child}`,
      thought: '',
      hasFailure: message.status === 'failed',
      shimmer: false,
      showTimestamp: false,
    });
    return;
  }
  if (entry.kind === 'html-render') {
    const title: string = htmlRenderCardTitle(message);
    rows.push({
      id: `html-render:${message.id}`,
      kind: 'html-render',
      message: message,
      label: title,
      detail: message.detail !== undefined ? message.detail : '',
      expanded: false,
      pending: message.pending,
      runKey: runKey,
      revision: `html|${title}|${message.pending ? '1' : '0'}`,
      thought: '',
      hasFailure: false,
      shimmer: false,
      showTimestamp: false,
    });
    return;
  }
  const title: string = message.text.length > 0 ? message.text : 'MCP app';
  rows.push({
    id: `mcp-app:${message.id}`,
    kind: 'mcp-app',
    message: message,
    label: title,
    detail: message.detail !== undefined ? message.detail : '',
    expanded: false,
    pending: message.pending,
    runKey: runKey,
    revision: `mcp|${title}|${message.pending ? '1' : '0'}`,
    thought: '',
    hasFailure: false,
    shimmer: false,
    showTimestamp: false,
  });
}

/** The latest end time of a segment's rows. */
function entriesEnd(entries: SegmentEntry[], from: number, to: number): string {
  let end: string = '';
  for (let i: number = from; i < to; i++) {
    for (let k: number = 0; k < entries[i].messages.length; k++) {
      const m: ThreadMessage = entries[i].messages[k];
      const at: string = m.updatedAt !== undefined && m.updatedAt.length > 0 ? m.updatedAt : m.createdAt;
      if (at.length > 0 && (end.length === 0 || Date.parse(at) > Date.parse(end))) {
        end = at;
      }
    }
  }
  return end;
}

function runFoldRow(key: string, label: string, detail: string, expanded: boolean): ThreadTimelineItem {
  return {
    id: `run:${key}`,
    kind: 'run-fold',
    message: null,
    label: label,
    detail: detail,
    expanded: expanded,
    pending: false,
    runKey: key,
    revision: `${label}|${expanded ? '1' : '0'}|0`,
    thought: '',
    hasFailure: false,
    shimmer: false,
    showTimestamp: false,
  };
}

/**
 * One turn of a response span, folded the way iOS deriveThreadFeedRunFolds does: the
 * terminal reply, retained replies, and rows that stay out of the fold stay visible;
 * the rest hides behind a fold row at the first hidden row. A steer after output starts
 * its own "Continued for …" fold (threadFeed.ts:1520-1536, 1717-1767).
 */
function appendTurnSegment(
  rows: ThreadTimelineItem[],
  segment: ThreadMessage[],
  runKey: string,
  options: ThreadTimelineOptions,
): void {
  const entries: SegmentEntry[] = buildSegmentEntries(segment);
  if (entries.length === 0) {
    return;
  }
  const turnActive: boolean = groupIsActive(segment);
  let terminalIndex: number = -1;
  for (let i: number = entries.length - 1; i >= 0; i--) {
    if (isTerminalEntry(entries[i])) {
      terminalIndex = i;
      break;
    }
  }
  // Back-to-back steers split once, after the last of them (threadFeed.ts:1526-1536).
  const splitSteers: number[] = [];
  let seenOutput: boolean = false;
  for (let i: number = 0; i < entries.length; i++) {
    if (entries[i].kind !== 'steer') {
      seenOutput = true;
    } else if (seenOutput) {
      if (splitSteers.length > 0 && splitSteers[splitSteers.length - 1] === i - 1) {
        splitSteers[splitSteers.length - 1] = i;
      } else {
        splitSteers.push(i);
      }
    }
  }
  const effectiveTerminal: number = terminalIndex >= 0 ? terminalIndex : entries.length;
  const retained: Set<string> = retainedAssistantIds(entries, splitSteers);
  const hidden: boolean[] = [];
  for (let i: number = 0; i < entries.length; i++) {
    const entry: SegmentEntry = entries[i];
    let hide: boolean = false;
    if (!turnActive && i !== terminalIndex && entry.kind !== 'viewed-images') {
      const trailingVisible: boolean = i > effectiveTerminal && !isFoldableTrailingEntry(entry);
      const assistant: ThreadMessage | null = entryAssistant(entry);
      const isRetained: boolean = assistant !== null && retained.has(assistant.id);
      hide = !trailingVisible && !isRetained && !staysOutOfFold(entry);
    }
    hidden.push(hide);
  }

  const segmentKey: string = `${runKey}#${segment[0].id}`;
  const isExpanded = (key: string): boolean => {
    if (turnActive) {
      return true;
    }
    if (containsValue(options.expandedRunKeys, key)) {
      return true;
    }
    return false;
  };
  // Fold segments: the whole turn, then one per split steer, each opening alone.
  const segStarts: number[] = [0];
  for (let k: number = 0; k < splitSteers.length; k++) {
    segStarts.push(splitSteers[k]);
  }
  const segOf: number[] = [];
  const segExpanded: boolean[] = [];
  const foldAt: Map<number, ThreadTimelineItem> = new Map<number, ThreadTimelineItem>();
  for (let s: number = 0; s < segStarts.length; s++) {
    const from: number = segStarts[s];
    const to: number = s + 1 < segStarts.length ? segStarts[s + 1] : entries.length;
    for (let i: number = from; i < to; i++) {
      segOf.push(s);
    }
    const steer: ThreadMessage | null = s === 0 ? null : entries[from].messages[0];
    const key: string = steer === null ? segmentKey : `${segmentKey}:steer:${steer.id}`;
    const expanded: boolean = isExpanded(key);
    segExpanded.push(expanded);
    if (turnActive) {
      continue;
    }
    let firstHidden: number = -1;
    for (let i: number = from; i < to; i++) {
      if (hidden[i]) {
        firstHidden = i;
        break;
      }
    }
    if (firstHidden < 0) {
      continue;
    }
    let label: string = runFoldLabel(segment, false);
    if (steer !== null) {
      const duration: string = formatRunDuration(steer.createdAt, entriesEnd(entries, from, to));
      label = duration.length > 0 ? `Continued for ${duration}` : 'Continued';
    }
    foldAt.set(firstHidden, runFoldRow(key, label, '', expanded));
  }
  if (turnActive && segment.some((m: ThreadMessage): boolean => isThreadWorkMessage(m) &&
    m.itemType !== 'notification')) {
    foldAt.set(0, runFoldRow(segmentKey, runFoldLabel(segment, true), runFoldStartedAt(segment), true));
  }

  let pendingWork: ThreadMessage[] = [];
  const flushPendingWork = (): void => {
    if (pendingWork.length === 0) {
      return;
    }
    const chunk: ThreadMessage[] = pendingWork;
    pendingWork = [];
    let hasWork: boolean = false;
    for (let i: number = 0; i < chunk.length; i++) {
      if (isThreadWorkMessage(chunk[i])) {
        hasWork = true;
        break;
      }
    }
    if (!hasWork) {
      for (let i: number = 0; i < chunk.length; i++) {
        pushAssistantRow(rows, chunk[i], false);
      }
      return;
    }
    appendRunRows(rows, chunk, runKey, options, turnActive, segment, true);
  };

  for (let i: number = 0; i < entries.length; i++) {
    const entry: SegmentEntry = entries[i];
    const fold: ThreadTimelineItem | undefined = foldAt.get(i);
    if (fold !== undefined) {
      flushPendingWork();
      rows.push(fold);
    }
    if (hidden[i] && !segExpanded[segOf[i]]) {
      continue;
    }
    if (entry.kind === 'work') {
      for (let w: number = 0; w < entry.messages.length; w++) {
        pendingWork.push(entry.messages[w]);
      }
      continue;
    }
    if (entry.kind === 'assistant' && hidden[i]) {
      pendingWork.push(entry.messages[0]);
      continue;
    }
    flushPendingWork();
    if (entry.kind === 'assistant' || entry.kind === 'sent-message') {
      const message: ThreadMessage = entry.messages[0];
      const showMeta: boolean = i === terminalIndex && !turnActive && !isMessageStreaming(message);
      pushAssistantRow(rows, message, showMeta);
    } else if (entry.kind === 'subagents') {
      pushSubagentGroupRow(rows, entry.messages, options);
    } else if (entry.kind === 'viewed-images') {
      pushViewedImagesRow(rows, entry.images, runKey);
    } else {
      pushStandaloneRow(rows, entry, runKey);
    }
  }
  flushPendingWork();
}

/**
 * Builds the flat timeline aligned 1:1 with iOS ThreadFeed + deriveThreadFeedRunFolds:
 * each turn folds reasoning, tool calls, and intermediate assistant commentary into one
 * `Worked for …` row above the final assistant conclusion (which alone carries Copy/Fork/Time).
 */
export function buildThreadTimeline(
  messages: ThreadMessage[],
  options: ThreadTimelineOptions,
): ThreadTimelineItem[] {
  const rows: ThreadTimelineItem[] = [];
  // Only work/reasoning activity suppresses the trailing Thinking row. Pending
  // assistant text alone still shows Thinking (iOS pending-thread-feed).
  let hasStreamingRow: boolean = false;
  for (let p: number = 0; p < messages.length; p++) {
    const message: ThreadMessage = messages[p];
    if (message.pending && isThreadWorkMessage(message)) {
      hasStreamingRow = true;
    }
  }
  // iOS folds an answer's "async-answer:" prompt into the answered question (threadFeed.ts:3016-3019, 3078-3081).
  const foldedAnswerRunIds: Map<string, string> = new Map<string, string>();
  for (let p: number = 0; p < messages.length; p++) {
    const requestId: string | undefined = messages[p].answerRequestId;
    if (requestId !== undefined) {
      foldedAnswerRunIds.set(`async-answer:${requestId}`, messages[p].runId ?? '');
    }
  }
  const isFoldedAnswer = (m: ThreadMessage): boolean =>
    m.role === 'user' && foldedAnswerRunIds.has(m.id) && foldedAnswerRunIds.get(m.id) === (m.runId ?? '');
  let i: number = 0;
  while (i < messages.length) {
    const message: ThreadMessage = messages[i];
    if (isFoldedAnswer(message)) {
      i += 1;
      continue;
    }
    if (isResponseBoundary(message)) {
      const updatedAt: string = message.updatedAt !== undefined ? message.updatedAt : '';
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
          showTimestamp: false,
        });
      }
      const kind: string = message.role === 'user' ? 'user' : 'system';
      const showTimestamp: boolean = kind === 'user';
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
          `|${attachmentsKey(message)}|${message.freshContext === true ? '1' : '0'}|${showTimestamp ? '1' : '0'}`,
        thought: '',
        hasFailure: false,
        shimmer: false,
        showTimestamp: showTimestamp,
      });
      i += 1;
      continue;
    }
    // Collect the entire response span until the next user/system boundary.
    // A steer into a run that already has output stays in that run (threadFeed.ts:1520-1536).
    const spanRunIds: Set<string> = new Set<string>();
    if (messages[i].runId !== undefined) {
      spanRunIds.add(messages[i].runId as string);
    }
    let spanEnd: number = i + 1;
    while (spanEnd < messages.length) {
      const next: ThreadMessage = messages[spanEnd];
      const nextRunId: string = next.runId ?? '';
      if (isResponseBoundary(next) && !isFoldedAnswer(next) &&
        !(isSteerMessage(next) && nextRunId.length > 0 && spanRunIds.has(nextRunId))) {
        break;
      }
      if (nextRunId.length > 0) {
        spanRunIds.add(nextRunId);
      }
      spanEnd += 1;
    }
    // Partition the span by runId (preserving first-seen order) so multi-run spans stay separated.
    const runOrder: string[] = [];
    const byRunKey: Map<string, ThreadMessage[]> = new Map<string, ThreadMessage[]>();
    const fallbackRunKey: string = `runless:${messages[i].id}`;
    for (let k: number = i; k < spanEnd; k++) {
      const item: ThreadMessage = messages[k];
      if (isFoldedAnswer(item)) {
        continue;
      }
      const rawRunId: string = item.runId !== undefined ? item.runId : '';
      const key: string = rawRunId.length > 0 ? rawRunId : fallbackRunKey;
      const existing: ThreadMessage[] | undefined = byRunKey.get(key);
      if (existing !== undefined) {
        existing.push(item);
      } else {
        runOrder.push(key);
        byRunKey.set(key, [item]);
      }
    }
    for (let r: number = 0; r < runOrder.length; r++) {
      const key: string = runOrder[r];
      const segment: ThreadMessage[] | undefined = byRunKey.get(key);
      if (segment !== undefined && segment.length > 0) {
        appendTurnSegment(rows, segment, key, options);
      }
    }
    i = spanEnd;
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
      showTimestamp: false,
    });
  }
  markContinuedSteers(rows);
  return rows;
}

function isOwnUserMessage(message: ThreadMessage | null): boolean {
  // resolveUserMessagePresentation gives no attribution (client-runtime userMessage.ts:150-166).
  if (message === null || message.role !== 'user' || message.createdBy === 'agent') {
    return false;
  }
  return !(message.id.indexOf('scheduled-task-message:') === 0 &&
    /^\[Triggered by schedule task: [^\r\n]+\]\r?\n\r?\n/.test(message.text));
}

/**
 * iOS resolveUserMessageGrouping (client-runtime userMessage.ts:174-188): a steer right after another own steer
 * continues it, and ThreadFeed.tsx:2518-2524 shows the intent badge only on the first.
 */
function markContinuedSteers(rows: ThreadTimelineItem[]): void {
  for (let i: number = 1; i < rows.length; i++) {
    const row: ThreadTimelineItem = rows[i];
    const previous: ThreadTimelineItem = rows[i - 1];
    if (row.kind === 'user' && previous.kind === 'user' && row.message !== null && previous.message !== null &&
      isOwnUserMessage(row.message) && isOwnUserMessage(previous.message) &&
      isSteerMessage(row.message) && isSteerMessage(previous.message)) {
      row.continuesSteer = true;
      row.revision = row.revision + '|cs';
    }
  }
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

export type MarkdownMediaUrlResolver = (target: string, isVideo: boolean) => Promise<string | null>;

@Component
export struct ViewedImagesGrid {
  @Prop paths: string[] = [];
  resolveMediaUrl: MarkdownMediaUrlResolver | null = null;
  onPreviewImage: ((url: string, title: string) => void) | null = null;

  private fileLabel(p: string): string {
    const idx: number = p.lastIndexOf('/');
    return idx >= 0 && idx + 1 < p.length ? p.substring(idx + 1) : p;
  }

  build() {
    Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Start }) {
      ForEach(this.paths, (imgPath: string, index: number) => {
        Column({ space: 4 }) {
          MarkdownMediaCard({
            alt: this.fileLabel(imgPath),
            target: imgPath,
            isVideo: false,
            resolveMediaUrl: this.resolveMediaUrl,
            onPreviewImage: this.onPreviewImage,
          });
        }
        .width('48%')
        .margin({ right: index % 2 === 0 ? '4%' : 0, bottom: 8 })
        .alignItems(HorizontalAlign.Start);
      }, (imgPath: string, index: number): string => `${index}:${imgPath}`);
    }
    .width('100%')
    .padding({ top: 4, bottom: 6 });
  }
}

@Component
struct MarkdownMediaCard {
  @Prop alt: string = '';
  @Prop target: string = '';
  @Prop isVideo: boolean = false;
  resolveMediaUrl: MarkdownMediaUrlResolver | null = null;
  onPreviewImage: ((url: string, title: string) => void) | null = null;
  @State private resolvedUrl: string = '';
  @State private phase: number = 0; // 0=loading, 1=ready, 2=failed
  @State private playingVideo: boolean = false;
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    void this.loadMedia();
  }

  aboutToDisappear(): void {
    this.disposed = true;
  }

  private async loadMedia(): Promise<void> {
    const raw: string = this.target.trim();
    if (raw.length === 0) {
      this.phase = 2;
      return;
    }
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      this.resolvedUrl = raw;
      this.phase = 1;
      return;
    }
    const resolver = this.resolveMediaUrl;
    if (resolver === null) {
      this.phase = 2;
      return;
    }
    this.phase = 0;
    try {
      const url: string | null = await resolver(raw, this.isVideo);
      if (this.disposed) {
        return;
      }
      if (url !== null && url.length > 0) {
        this.resolvedUrl = url;
        this.phase = 1;
      } else {
        this.phase = 2;
      }
    } catch (_caught) {
      if (!this.disposed) {
        this.phase = 2;
      }
    }
  }

  private basename(): string {
    const raw: string = this.target.trim();
    const slash: number = Math.max(raw.lastIndexOf('/'), raw.lastIndexOf('\\'));
    const base: string = slash >= 0 ? raw.substring(slash + 1) : raw;
    return base.length > 0 ? base : (this.alt.length > 0 ? this.alt : 'Media');
  }

  build() {
    Column({ space: 4 }) {
      if (this.phase === 1 && this.resolvedUrl.length > 0) {
        if (this.isVideo) {
          if (this.playingVideo) {
            Video({ src: this.resolvedUrl })
              .width('100%')
              .height(210)
              .autoPlay(true)
              .controls(true)
              .objectFit(ImageFit.Contain)
              .borderRadius(12)
              .clip(true)
              .border({ width: 1, color: IosTheme.BORDER });
          } else {
            Stack({ alignContent: Alignment.Center }) {
              Column()
                .width('100%')
                .height(180)
                .backgroundColor(IosTheme.CARD_BG);
              Column({ space: 8 }) {
                Row() {
                  SymbolGlyph($r('sys.symbol.play_fill'))
                    .fontSize(22)
                    .fontColor([IosTheme.FOREGROUND]);
                }
                .width(52)
                .height(52)
                .borderRadius(26)
                .backgroundColor(IosTheme.SUBTLE_BG)
                .border({ width: 1, color: IosTheme.BORDER })
                .justifyContent(FlexAlign.Center)
                .alignItems(VerticalAlign.Center);
                Text(this.basename())
                  .fontSize(12)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .padding({ left: 12, right: 12 });
              }
              .alignItems(HorizontalAlign.Center);
            }
            .width('100%')
            .height(180)
            .borderRadius(12)
            .clip(true)
            .border({ width: 1, color: IosTheme.BORDER })
            .onClick(() => {
              this.playingVideo = true;
            });
          }
        } else {
          Image(this.resolvedUrl)
            .width('100%')
            .constraintSize({ maxHeight: 300 })
            .objectFit(ImageFit.Cover)
            .borderRadius(12)
            .clip(true)
            .border({ width: 0.5, color: IosTheme.BORDER })
            .alt(this.alt.length > 0 ? this.alt : this.basename())
            .onClick(() => {
              const handler = this.onPreviewImage;
              if (handler !== null && this.resolvedUrl.length > 0) {
                handler(this.resolvedUrl, this.basename());
              }
            })
            .onError(() => {
              this.phase = 2;
            });
        }
      } else if (this.phase === 0) {
        Row({ space: 8 }) {
          LoadingProgress()
            .width(16)
            .height(16)
            .color(IosTheme.FOREGROUND_MUTED);
          Text(this.alt.length > 0 ? this.alt : this.basename())
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
        }
        .width('100%')
        .height(72)
        .padding({ left: 12, right: 12 })
        .backgroundColor(IosTheme.CARD_BG)
        .borderRadius(12)
        .border({ width: 1, color: IosTheme.BORDER })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center);
      } else {
        Row({ space: 6 }) {
          Image(fileIconResource(resolveFileIconKey(this.target)))
            .width(14)
            .height(14)
            .objectFit(ImageFit.Contain);
          Text(this.alt.length > 0 ? `${this.alt} (${this.basename()})` : this.basename())
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .flexShrink(1);
        }
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor(IosTheme.CARD_BG)
        .borderRadius(8)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center);
      }
      if (this.alt.length > 0 && this.phase === 1 && !this.isVideo) {
        Text(this.alt)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }
}

@Component
export struct MarkdownMessageContent {
  @Prop text: string = '';
  /** Body text colour; user bubbles pass their own foreground (iOS userMessage markdown styles). */
  @Prop textColor: string = IosTheme.FOREGROUND;
  @Prop bodyFontSize: number = 15;
  @Prop bodyLineHeight: number = 22;
  /** Zero means this isn't a scoped thread body (for example PRs or Markdown file previews). */
  @Prop threadBodySystemScale: number = 0;
  /** Size to the text instead of the row, so a short user bubble hugs its words (iOS wideMarkdownBlocks.ts:82-102). */
  @Prop fitContent: boolean = false;
  resolveMediaUrl: MarkdownMediaUrlResolver | null = null;
  onPreviewImage: ((url: string, title: string) => void) | null = null;
  onOpenLink: ((url: string) => void) | null = null;
  onOpenFile: ((path: string) => void) | null = null;

  private markdownLength(value: number): Length {
    return this.threadBodySystemScale > 0 ? scopedThreadTextVp(value, this.threadBodySystemScale) : value;
  }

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
              .objectFit(ImageFit.Contain)
              .onClick(() => {
                const fn = this.onOpenFile;
                if (fn !== null && span.linkTarget.length > 0) {
                  fn(span.linkTarget);
                }
              });
            Span(` ${span.text}`)
              .fontSize(this.markdownLength(fontSize))
              .fontColor(IosTheme.SKY)
              .fontWeight(FontWeight.Medium)
              .onClick(() => {
                const fn = this.onOpenFile;
                if (fn !== null && span.linkTarget.length > 0) {
                  fn(span.linkTarget);
                }
              });
          } else {
            Span(span.text)
              .fontFamily(span.isCode ? 'monospace' : 'sans-serif')
              .fontSize(this.markdownLength(span.isCode ? Math.max(12, fontSize - 1) : fontSize))
              .fontColor(span.isCode || span.isExternalLink ? IosTheme.PRIMARY : color)
              .fontWeight(span.isBold || boldDefault ? FontWeight.Bold : FontWeight.Normal)
              .decoration(span.isStrike === true
                ? { type: TextDecorationType.LineThrough, color: color }
                : (span.isExternalLink
                  ? { type: TextDecorationType.Underline, color: IosTheme.PRIMARY }
                  : { type: TextDecorationType.None }))
              .onClick(() => {
                if (span.isExternalLink && span.linkTarget.length > 0) {
                  const fn = this.onOpenLink;
                  if (fn !== null) {
                    fn(span.linkTarget);
                  }
                }
              });
          }
        },
        (span: MarkdownInlineSpan, index: number): string =>
          `${index}:${span.isCode ? 'c' : 'n'}:${span.isBold ? 'b' : 'n'}:${span.isFileLink ? 'f' : 'n'}:${span.text}`,
      );
    }
    .lineHeight(this.markdownLength(lineHeight))
    .copyOption(CopyOptions.LocalDevice)
    .width(this.fitContent ? 'auto' : '100%');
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
      // Clamp column width to [76, 220]vp so CJK headers never wrap 1-char-per-line and long cells stay readable.
      const measured: number = maxChars * 7.5 + 22;
      widths.push(Math.min(220, Math.max(76, Math.round(measured))));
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
      this.InlineText(content, 13, 19, IosTheme.FOREGROUND, isHeader);
    }
    .width(width)
    .padding({ left: 10, right: 10, top: 7, bottom: 7 })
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
      .alignItems(HorizontalAlign.Start)
      .borderRadius(10)
      .clip(true);
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%');
  }

  @Builder
  CodeBlockMenu(code: string, language: string) {
    Menu() {
      MenuItem({ content: 'Copy' })
        .onClick(() => {
          this.copyCode(code);
        });
      MenuItem({ content: 'Copy as Markdown' })
        .onClick(() => {
          this.copyCode(fencedCodeMarkdown(code, language));
        });
    }
  }

  private copyCode(text: string): void {
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'Copied' });
      } catch (_caught) {
        // A toast is best-effort feedback.
      }
    }).catch(() => {});
  }

  build() {
    Column({ space: 8 }) {
      ForEach(
        parseMarkdownBlocks(this.text),
        (block: MarkdownBlock) => {
          if (block.kind === 'image') {
            MarkdownMediaCard({
              alt: block.text,
              target: block.items.length > 0 ? block.items[0] : '',
              isVideo: block.language === 'video',
              resolveMediaUrl: this.resolveMediaUrl,
              onPreviewImage: this.onPreviewImage,
            });
          } else if (block.kind === 'hr') {
            Divider()
              .strokeWidth('1px')
              .color(IosTheme.SEPARATOR)
              .margin({ top: 4, bottom: 4 });
          } else if (block.kind === 'table') {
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
                // A horizontal Scroll centres narrower content; keep short code flush left like iOS.
                // Keep code metrics unchanged: enlarging lines in this fixed-height viewport hides code.
                Text(block.text.length > 0 ? block.text : ' ')
                  .fontFamily('monospace')
                  .fontSize(13)
                  .lineHeight(19)
                  .fontColor(IosTheme.FOREGROUND)
                  .textAlign(TextAlign.Start)
                  .constraintSize({ minWidth: '100%' })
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
            .clip(true)
            // iOS HighlightedCodeBlock (HighlightedCodeBlock.tsx:35-42, 93-102): long-press Copy / Copy as Markdown.
            .bindContextMenu(this.CodeBlockMenu(block.text, block.language), ResponseType.LongPress);
          } else if (block.kind === 'heading') {
            this.InlineText(
              block.text,
              block.level === 1 ? 19 : (block.level === 2 ? 17 : 15),
              block.level === 1 ? 26 : (block.level === 2 ? 24 : 22),
              this.textColor,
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
                  this.InlineText(itemText, this.bodyFontSize, this.bodyLineHeight, this.textColor, false);
                },
                (itemText: string, index: number): string => `${index}:${itemText}`,
              );
            }
            .width(this.fitContent ? 'auto' : '100%')
            .alignItems(HorizontalAlign.Start)
            .padding({ left: 8 });
          } else {
            this.InlineText(block.text, this.bodyFontSize, this.bodyLineHeight, this.textColor, false);
          }
        },
        (block: MarkdownBlock, index: number): string =>
          `${index}:${block.kind}:${block.language}:${block.text}:${block.items.join('\n')}:` +
          `${block.headers.join(',')}:${this.tableRowsKey(block)}`,
      );
    }
    .width(this.fitContent ? 'auto' : '100%')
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

/**
 * iOS fold summary (ThreadFeed.tsx:2640-2646): the first non-empty line, with context
 * references and file links shown as their labels; the row ellipsizes it to one line.
 */
function attributionSummary(text: string): string {
  const plain: string = text.replace(/\[([^\]]*)\]\([^)]*\)/g, '$1');
  const lines: string[] = plain.split(/\r?\n/);
  for (let i: number = 0; i < lines.length; i++) {
    if (lines[i].trim().length > 0) {
      return lines[i].trim();
    }
  }
  return '';
}

/** iOS hasWideMarkdownBlock with iOS options (ThreadFeed.tsx:417-421; wideMarkdownBlocks.ts:82-102). */
function hasWideUserMarkdown(blocks: MarkdownBlock[]): boolean {
  for (let i: number = 0; i < blocks.length; i++) {
    const kind: string = blocks[i].kind;
    if (kind === 'code' || kind === 'table' || kind === 'blockquote') {
      return true;
    }
  }
  return false;
}

/** True when the text has no Markdown structure, so it can stay one plain Text. */
function isPlainUserText(blocks: MarkdownBlock[]): boolean {
  for (let i: number = 0; i < blocks.length; i++) {
    if (blocks[i].kind !== 'paragraph') {
      return false;
    }
    const spans: MarkdownInlineSpan[] = parseInlineSpans(blocks[i].text);
    for (let k: number = 0; k < spans.length; k++) {
      const span: MarkdownInlineSpan = spans[k];
      if (span.isCode || span.isBold || span.isFileLink || span.isExternalLink || span.isStrike === true) {
        return false;
      }
    }
  }
  return true;
}

const USER_BUBBLE_WIDTH_FRACTION: number = 0.85;
const USER_BUBBLE_HORIZONTAL_PADDING: number = 14;

@Component
struct UserBubbleQuotedText {
  @StorageProp(THREAD_SYSTEM_FONT_SCALE_KEY) threadSystemFontScale: number = 1;
  @Prop rawText: string = '';
  @Prop environmentId: string = '';
  @Prop threadId: string = '';
  @Prop @Watch('onRecordsChanged') recordsKey: string = '';
  @Prop records: object[] = [];
  @Prop maxWidth: Length = '100%';
  onOpenThreadRef: ((threadId: string) => void) | null = null;
  @State private quoteSheetOpen: boolean = false;
  @State private selectedQuote: AssistantQuote | null = null;
  @State private selectedContextId: string = '';
  @State private selectedLabel: string = '';
  @State private contextSheetOpen: boolean = false;

  private onRecordsChanged(): void {}

  private contextRecords(): MessageContextRecord[] {
    return readMessageContextRecords(this.records);
  }

  private content(): UserInlineContent {
    return buildUserInlineContent(this.rawText, this.contextRecords(), this.records.length > 0);
  }

  private flow(): UserInlinePiece[] {
    return flowPieces(this.content().pieces);
  }

  /** Leading `> …` lines stay a markdown blockquote, as before. */
  private leadingQuote(): string {
    if (!this.rawText.trim().startsWith('>')) {
      return '';
    }
    const lines: string[] = this.rawText.split(/\r?\n/);
    const quoted: string[] = [];
    for (let i: number = 0; i < lines.length; i++) {
      const trimmed: string = lines[i].trim();
      if (trimmed.length === 0 && quoted.length === 0) {
        continue;
      }
      if (!trimmed.startsWith('>')) {
        break;
      }
      quoted.push(trimmed.replace(/^>\s?/, ''));
    }
    return quoted.join('\n');
  }

  private afterLeadingQuote(): string {
    const lines: string[] = this.rawText.split(/\r?\n/);
    let i: number = 0;
    while (i < lines.length && lines[i].trim().length === 0) {
      i += 1;
    }
    while (i < lines.length && lines[i].trim().startsWith('>')) {
      i += 1;
    }
    return lines.slice(i).join('\n').trim();
  }

  private chipColor(chipKind: string): string {
    if (chipKind === 'citation' || chipKind === 'review-comment') {
      return '#8A70DD';
    }
    if (chipKind === 'thread') {
      return '#009C96';
    }
    if (chipKind === 'mention') {
      return '#0096AF';
    }
    if (chipKind === 'terminal') {
      return '#009F6E';
    }
    if (chipKind === 'skill') {
      return '#B261BE';
    }
    return IosTheme.USER_BUBBLE_FG;
  }

  private openPiece(p: UserInlinePiece): void {
    if (p.kind === 'quote' && p.quote !== null) {
      this.selectedQuote = p.quote;
      this.quoteSheetOpen = true;
      return;
    }
    const record: MessageContextRecord | null = findContextRecord(this.contextRecords(), p.contextId);
    if (record !== null && record.kind === 'thread' && record.threadId.length > 0 && this.onOpenThreadRef !== null) {
      this.onOpenThreadRef(record.threadId);
      return;
    }
    this.selectedContextId = p.contextId;
    this.selectedLabel = record !== null ? record.label : p.text;
    this.contextSheetOpen = true;
  }

  private selectedRecord(): MessageContextRecord | null {
    return findContextRecord(this.contextRecords(), this.selectedContextId);
  }

  private async copyText(text: string): Promise<void> {
    if (text.length === 0) {
      return;
    }
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: 'Copied' });
    } catch (_caught) {
      // Copy feedback is best-effort.
    }
  }

  private quoteContextBefore(): string {
    const quote: AssistantQuote | null = this.selectedQuote;
    if (quote === null) {
      return '';
    }
    const flat: string = quote.prefix.replace(/\s+/g, ' ');
    if (flat.length <= 80) {
      return flat.trimStart();
    }
    const cut: string = flat.substring(flat.length - 80);
    const space: number = cut.indexOf(' ');
    return `…${space >= 0 ? cut.substring(space + 1) : cut}`;
  }

  private quoteContextAfter(): string {
    const quote: AssistantQuote | null = this.selectedQuote;
    if (quote === null) {
      return '';
    }
    const flat: string = quote.suffix.replace(/\s+/g, ' ');
    if (flat.length <= 80) {
      return flat.trimEnd();
    }
    const cut: string = flat.substring(0, 80);
    const space: number = cut.lastIndexOf(' ');
    return `${space >= 0 ? cut.substring(0, space) : cut}…`;
  }

  private canJumpToCurrentQuote(quote: AssistantQuote | null): boolean {
    // Only a local jump is read-only on all currently supported servers.
    // Opening another conversation via the normal route emits thread.visit.
    return quote !== null && this.environmentId.length > 0 && this.threadId.length > 0 &&
      quote.environmentId === this.environmentId && quote.threadId === this.threadId &&
      quote.messageId.length > 0;
  }

  @Builder
  QuoteSheetBuilder() {
    Column({ space: 20 }) {
      Text('Quote')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding({ top: 16 });
      Row({ space: 12 }) {
        Column()
          .width(4)
          .borderRadius(2)
          .backgroundColor(IosTheme.PRIMARY)
          .height('100%');
        Text() {
          Span(this.quoteContextBefore()).fontColor(IosTheme.FOREGROUND_MUTED);
          Span(this.selectedQuote !== null ? this.selectedQuote.text : '')
            .fontColor(IosTheme.FOREGROUND)
            .fontWeight(FontWeight.Medium);
          Span(this.quoteContextAfter()).fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .fontSize(threadBodyFontVp(this.threadSystemFontScale))
        .lineHeight(threadBodyLineVp(this.threadSystemFontScale))
        .layoutWeight(1)
        .copyOption(CopyOptions.LocalDevice);
      }
      .width('100%')
      .padding(16)
      .borderRadius(16)
      .backgroundColor(IosTheme.CARD_BG)
      .alignItems(VerticalAlign.Top);
      if (this.selectedQuote !== null && this.selectedQuote.comment.length > 0) {
        Column({ space: 6 }) {
          Text('Comment')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED);
          Text(this.selectedQuote.comment)
            .fontSize(16)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%')
            .padding(16)
            .borderRadius(16)
            .backgroundColor(IosTheme.CARD_BG)
            .copyOption(CopyOptions.LocalDevice);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      Column() {
        if (this.canJumpToCurrentQuote(this.selectedQuote)) {
          Row() {
            Text('Go to message')
              .fontSize(16)
              .fontColor(IosTheme.FOREGROUND);
          }
          .width('100%')
          .height(48)
          .padding({ left: 16, right: 16 })
          .onClick((): void => {
            const quote: AssistantQuote | null = this.selectedQuote;
            if (quote !== null && this.canJumpToCurrentQuote(quote)) {
              this.quoteSheetOpen = false;
              requestThreadMessageJump(quote.environmentId, quote.threadId, quote.messageId);
            }
          });
          Divider().color(IosTheme.BORDER_SUBTLE);
        }
        Row() {
          Text('Copy quote')
            .fontSize(16)
            .fontColor(IosTheme.FOREGROUND);
        }
        .width('100%')
        .height(48)
        .padding({ left: 16, right: 16 })
        .onClick((): void => {
          const quote: AssistantQuote | null = this.selectedQuote;
          void this.copyText(quote !== null ? quote.text : '');
        });
      }
      .width('100%')
      .borderRadius(16)
      .backgroundColor(IosTheme.CARD_BG)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 20 })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  ContextSheetBuilder() {
    Column({ space: 16 }) {
      Text(this.selectedRecord() !== null ? this.selectedLabel : 'Context unavailable')
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding({ top: 16 });
      if (this.selectedRecord() === null) {
        Text('Context unavailable. The reference was copied without its payload.')
          .fontSize(16)
          .fontColor(IosTheme.FOREGROUND);
      }
      ForEach(contextSheetFields(this.selectedRecord()), (field: string[], index: number) => {
        Column({ space: 4 }) {
          Text(field[0])
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED);
          Text(field[1])
            .fontSize(field[0] === 'Diff' || field[0] === 'Path' ? 13 : 16)
            .fontFamily(field[0] === 'Diff' || field[0] === 'Path' ? 'monospace' : undefined)
            .fontColor(IosTheme.FOREGROUND)
            .copyOption(CopyOptions.LocalDevice);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }, (field: string[], index: number): string => `ctx:${index}:${field[0]}`);
    }
    .width('100%')
    .padding({ left: 20, right: 20, bottom: 20 })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  InlineChip(p: UserInlinePiece) {
    Text(p.text)
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor(p.unavailable ? IosTheme.FOREGROUND_MUTED : this.chipColor(p.chipKind))
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .constraintSize({ maxWidth: 240 })
      .padding({ left: 6, right: 6, top: 1, bottom: 1 })
      .margin({ right: 3 })
      .borderRadius(6)
      .backgroundColor(IosTheme.isDark ? 'rgba(255, 255, 255, 0.10)' : 'rgba(0, 0, 0, 0.06)')
      .onClick((): void => {
        this.openPiece(p);
      });
  }

  build() {
    // One bindSheet per node: ArkUI keeps only the last sheet bound on a component, which left the quote sheet dead.
    Column() {
    Column({ space: 6 }) {
      if (this.leadingQuote().length > 0 && !this.content().hasChips) {
        Row({ space: 8 }) {
          Column()
            .width(2.5)
            .borderRadius(1.5)
            .backgroundColor(IosTheme.PRIMARY)
            .opacity(0.8);
          Text(this.leadingQuote())
            .fontSize(13)
            .lineHeight(18)
            .fontColor(IosTheme.USER_BUBBLE_FG)
            .opacity(0.78)
            .layoutWeight(1);
        }
        .alignItems(VerticalAlign.Top);
        if (this.afterLeadingQuote().length > 0) {
          Text(this.afterLeadingQuote())
            .fontSize(threadBodyFontVp(this.threadSystemFontScale))
            .lineHeight(threadBodyLineVp(this.threadSystemFontScale))
            .fontColor(IosTheme.USER_BUBBLE_FG)
            .wordBreak(WordBreak.BREAK_WORD)
            .constraintSize({ maxWidth: this.maxWidth });
        }
      } else if (this.content().hasChips) {
        Flex({ wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          ForEach(this.flow(), (p: UserInlinePiece, index: number) => {
            if (p.kind === 'break') {
              Row().width('100%').height(0);
            } else if (p.kind === 'text') {
              Text(`${p.text} `)
                .fontSize(threadBodyFontVp(this.threadSystemFontScale))
                .lineHeight(threadBodyLineVp(this.threadSystemFontScale))
                .fontColor(IosTheme.USER_BUBBLE_FG);
            } else {
              this.InlineChip(p);
            }
          }, (p: UserInlinePiece, index: number): string => `p:${index}:${p.kind}:${p.text}`);
        }
        .width('100%')
        .constraintSize({ maxWidth: this.maxWidth });
      } else {
        Text(this.rawText)
          .fontSize(threadBodyFontVp(this.threadSystemFontScale))
          .lineHeight(threadBodyLineVp(this.threadSystemFontScale))
          .fontColor(IosTheme.USER_BUBBLE_FG)
          .wordBreak(WordBreak.BREAK_WORD)
          .constraintSize({ maxWidth: this.maxWidth });
      }

      ForEach(this.content().fileQuotes, (fq: UserFileQuote, index: number) => {
        Column({ space: 4 }) {
          Text(fq.label)
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.USER_BUBBLE_FG)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          ForEach(fileQuoteLines(fq.record), (line: string[], lineIndex: number) => {
            Row({ space: 12 }) {
              Text(line[0])
                .fontSize(12)
                .fontFamily('monospace')
                .fontColor(IosTheme.USER_BUBBLE_FG)
                .opacity(0.55);
              Text(line[1])
                .fontSize(12)
                .fontFamily('monospace')
                .fontColor(IosTheme.USER_BUBBLE_FG)
                .opacity(0.8)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
            }
            .width('100%');
          }, (line: string[], lineIndex: number): string => `fl:${lineIndex}:${line[0]}`);
        }
        .alignItems(HorizontalAlign.Start)
        .constraintSize({ maxWidth: this.maxWidth })
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .borderRadius(8)
        .backgroundColor(IosTheme.isDark ? 'rgba(255, 255, 255, 0.10)' : 'rgba(0, 0, 0, 0.06)')
        .onClick((): void => {
          this.selectedContextId = fq.record.contextId;
          this.selectedLabel = fq.label;
          this.contextSheetOpen = true;
        });
      }, (fq: UserFileQuote, index: number): string => `fq:${index}:${fq.record.contextId}`);
    }
    .alignItems(HorizontalAlign.Start)
    .bindSheet($$this.quoteSheetOpen, this.QuoteSheetBuilder(), {
      height: SheetSize.MEDIUM,
      showClose: true,
      dragBar: true,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.quoteSheetOpen = false;
      },
    });
    }
    .alignItems(HorizontalAlign.Start)
    .bindSheet($$this.contextSheetOpen, this.ContextSheetBuilder(), {
      height: SheetSize.MEDIUM,
      showClose: true,
      dragBar: true,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.contextSheetOpen = false;
      },
    });
  }
}

@Component
export struct UserMessageBubble {
  @StorageProp(THREAD_SYSTEM_FONT_SCALE_KEY) threadSystemFontScale: number = 1;
  @Prop message: ThreadMessage | null = null;
  @Prop environmentId: string = '';
  @Prop threadId: string = '';
  @Prop showTimestamp: boolean = true;
  @Prop continuesSteer: boolean = false;
  /** Mints signed URLs for image thumbnails; null leaves every attachment as a name card. */
  resolveAttachmentUrl: AttachmentUrlResolver | null = null;
  /** Opens one attachment in the preview layer. */
  onOpenAttachment: ((attachment: ThreadAttachment) => void) | null = null;
  onOpenThreadRef: ((threadId: string) => void) | null = null;
  /** Thread title by id, for an agent message's sender (iOS AgentMessageFoldHeader, ThreadFeed.tsx:1777-1781). */
  resolveThreadTitle: ((threadId: string) => string) | null = null;
  resolveMediaUrl: MarkdownMediaUrlResolver | null = null;
  onPreviewImage: ((url: string, title: string) => void) | null = null;
  onOpenLink: ((url: string) => void) | null = null;
  onOpenFile: ((path: string) => void) | null = null;
  @State private attributionExpanded: boolean = false;
  @State private rowWidth: number = 0;
  @State private bodyHeight: number = 0;
  @State private bodyExpanded: boolean = false;

  /** iOS CollapsibleUserMessageBody: folds at 176pt once the body is at least twice that. */
  private bodyCollapsible(): boolean {
    return this.bodyHeight >= USER_MESSAGE_FOLDED_HEIGHT * 2;
  }

  private bodyCollapsed(): boolean {
    return this.bodyCollapsible() && !this.bodyExpanded;
  }

  /** iOS resolveUserMessageIntentBadge (userMessageIntentBadge.ts:11-42), skipped on a continued steer. */
  private intentBadge(): string {
    if (this.continuesSteer || this.message === null || !isSteerMessage(this.message)) {
      return '';
    }
    return this.message.steerUnread === true ? 'Steer · waiting to be read' : 'Steer';
  }

  private messageBodyMaxWidth(): Length {
    if (this.rowWidth <= 0) {
      return '100%';
    }
    // The 85% bubble cap includes its padding; text must wrap inside that cap.
    return Math.max(1, this.rowWidth * USER_BUBBLE_WIDTH_FRACTION - 2 * USER_BUBBLE_HORIZONTAL_PADDING);
  }

  private presentation(): UserMessagePresentation {
    return resolveUserMessagePresentation(this.message);
  }

  /** Changes when the message's context records change, so the quoted text rebinds. */
  private recordsKey(): string {
    const records: object[] | undefined = this.message !== null ? this.message.contextRecords : undefined;
    if (records === undefined || records.length === 0) {
      return '';
    }
    const parts: string[] = [];
    const parsed: MessageContextRecord[] = readMessageContextRecords(records);
    for (let i: number = 0; i < parsed.length; i++) {
      parts.push(`${parsed[i].contextId}:${parsed[i].label.length}:${parsed[i].diff.length}`);
    }
    return parts.join(',');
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
    const text: string = formatUserMessagePlainText(this.messageText());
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

  // iOS UserMessageCopyButton (ThreadFeed.tsx:505-547): long-press Copy prompt link, only for linkable prompts.
  private promptLinkText(): string {
    const text: string = formatUserMessagePlainText(this.messageText());
    if (text.length > 8000) {
      return '';
    }
    return checkedPrompt(text) ?? '';
  }

  // iOS buildNewThreadLink (packages/shared/src/promptLinks.ts:215-229) on DEFAULT_HOSTED_APP_URL.
  private async copyPromptLink(): Promise<void> {
    const prompt: string = this.promptLinkText();
    if (prompt.length === 0) {
      return;
    }
    const encoded: string = encodeURIComponent(prompt)
      .replace(/%20/g, '+')
      .replace(/[!'()~]/g, (c: string): string => '%' + c.charCodeAt(0).toString(16).toUpperCase());
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, 'https://app.t3.codes/new?prompt=' + encoded);
      await pasteboard.getSystemPasteboard().setData(data);
      this.showCopyToast('Copied');
    } catch (_caught) {
      this.showCopyToast('Could not copy');
    }
  }

  @Builder
  private UserCopyContextMenu() {
    if (this.promptLinkText().length > 0) {
      Menu() {
        MenuItem({ content: 'Copy prompt link' })
          .onClick(() => {
            this.copyPromptLink().catch(() => {});
          });
      }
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

  /** iOS folds agent prompts (ThreadFeed.tsx:2509) and automation prompts (ThreadFeed.tsx:2483); t3code stays a bubble. */
  private isFolded(): boolean {
    const attribution: string = this.presentation().attribution;
    return attribution === 'agent' || attribution === 'automation';
  }

  private senderThreadId(): string {
    return this.message !== null && this.message.senderThreadId !== undefined ? this.message.senderThreadId.trim() : '';
  }

  /** iOS: sender thread title, else "Agent" (ThreadFeed.tsx:1781). */
  private foldLabel(): string {
    const attribution: string = this.presentation().attribution;
    if (attribution === 'agent') {
      const sender: string = this.senderThreadId();
      const resolve = this.resolveThreadTitle;
      const title: string = sender.length > 0 && resolve !== null ? resolve(sender).trim() : '';
      return title.length > 0 ? title : 'Agent';
    }
    return attributionPillLabel(attribution);
  }

  private hasQuotedText(): boolean {
    const text: string = this.messageText();
    return text.indexOf('t3-citation://') >= 0 || text.indexOf('t3-context://') >= 0 || text.indexOf('t3://') >= 0 ||
      text.trim().startsWith('>') ||
      (this.message !== null && this.message.contextRecords !== undefined && this.message.contextRecords.length > 0 &&
        text.indexOf('](t3') >= 0);
  }

  private hasBubble(): boolean {
    return this.isFolded() || this.messageText().length > 0 || this.fileAttachments().length > 0 || this.isPending();
  }

  /** iOS UserMessageMarkdownContent: Markdown with soft breaks kept (ThreadFeed.tsx:3139-3160). */
  @Builder
  private BodyText(color: string) {
    if (this.hasQuotedText()) {
      UserBubbleQuotedText({
        rawText: this.messageText(),
        environmentId: this.environmentId,
        threadId: this.threadId,
        recordsKey: this.recordsKey(),
        records: this.message !== null && this.message.contextRecords !== undefined
          ? this.message.contextRecords : [],
        maxWidth: this.messageBodyMaxWidth(),
        onOpenThreadRef: this.onOpenThreadRef,
      });
    } else if (isPlainUserText(parseMarkdownBlocks(this.messageText()))) {
      Text(this.messageText())
        .fontSize(threadBodyFontVp(this.threadSystemFontScale))
        .lineHeight(threadBodyLineVp(this.threadSystemFontScale))
        .fontColor(color)
        .wordBreak(WordBreak.BREAK_WORD)
        .constraintSize({ maxWidth: this.messageBodyMaxWidth() });
    } else if (hasWideUserMarkdown(parseMarkdownBlocks(this.messageText()))) {
      // iOS gives a bubble with a wide block a definite width (ThreadFeed.tsx:2435, 2627-2633).
      Column() {
        MarkdownMessageContent({
          text: this.messageText(),
          textColor: color,
          bodyFontSize: IOS_THREAD_BODY_FONT_SIZE,
          bodyLineHeight: IOS_THREAD_BODY_LINE_HEIGHT,
          threadBodySystemScale: this.threadSystemFontScale,
          resolveMediaUrl: this.resolveMediaUrl,
          onPreviewImage: this.onPreviewImage,
          onOpenLink: this.onOpenLink,
          onOpenFile: this.onOpenFile,
        });
      }
      .width(this.messageBodyMaxWidth());
    } else {
      Column() {
        MarkdownMessageContent({
          text: this.messageText(),
          textColor: color,
          bodyFontSize: IOS_THREAD_BODY_FONT_SIZE,
          bodyLineHeight: IOS_THREAD_BODY_LINE_HEIGHT,
          threadBodySystemScale: this.threadSystemFontScale,
          fitContent: true,
          resolveMediaUrl: this.resolveMediaUrl,
          onPreviewImage: this.onPreviewImage,
          onOpenLink: this.onOpenLink,
          onOpenFile: this.onOpenFile,
        });
      }
      .constraintSize({ maxWidth: this.messageBodyMaxWidth() })
      .alignItems(HorizontalAlign.Start);
    }
  }

  /** iOS CollapsibleUserMessageBody.tsx: clip at 176, a 28pt fade, Show full message / Show less. */
  @Builder
  private CollapsibleBody() {
    Column() {
      Stack({ alignContent: Alignment.Bottom }) {
        Column() {
          this.BodyText(IosTheme.USER_BUBBLE_FG);
        }
        .alignItems(HorizontalAlign.Start)
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          if (this.bodyCollapsed()) {
            return;
          }
          const rawHeight: Length = newArea.height;
          const height: number = typeof rawHeight === 'number' ? rawHeight :
            typeof rawHeight === 'string' ? Number.parseFloat(rawHeight) : 0;
          if (Number.isFinite(height) && height > 0 && height !== this.bodyHeight) {
            this.bodyHeight = height;
          }
        });
        if (this.bodyCollapsed()) {
          Column()
            .width('100%')
            .height(28)
            .hitTestBehavior(HitTestMode.None)
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [[transparentColor(IosTheme.USER_BUBBLE_BG), 0], [IosTheme.USER_BUBBLE_BG, 1]],
            });
        }
      }
      .constraintSize({ maxHeight: this.bodyCollapsed() ? USER_MESSAGE_FOLDED_HEIGHT : 100000 })
      .clip(true);
      if (this.bodyCollapsible()) {
        Text(this.bodyExpanded ? 'Show less' : 'Show full message')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .constraintSize({ minHeight: 44 })
          .margin({ top: 6 })
          .alignSelf(ItemAlign.End)
          .accessibilityText(this.bodyExpanded ? 'Show less' : 'Show full message')
          .onClick((): void => {
            this.bodyExpanded = !this.bodyExpanded;
          });
      }
    }
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private FileCards() {
    Column({ space: 4 }) {
      ForEach(this.fileAttachments(), (item: ThreadAttachment) => {
        MessageAttachmentFileCard({
          attachment: item,
          onOpenAttachment: this.onOpenAttachment,
        });
      }, (item: ThreadAttachment, index: number): string => `${index}:${item.id}:${item.name}`);
    }
    .width(this.isFolded() ? '100%' : ATTACHMENT_CARD_WIDTH);
  }

  build() {
    Column({ space: 4 }) {
      if (this.presentation().attribution === 't3code') {
        // iOS ThreadFeed.tsx:2568-2572.
        Text('Sent by T3 Code')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .opacity(0.6)
          .padding({ right: 4 });
      }
      // iOS standalone media above the bubble (ThreadFeed.tsx:2534-2535, 2576-2591).
      if (!this.isFolded() && this.imageAttachments().length > 0) {
        this.AttachmentImages();
      }
      Row() {
        if (this.hasBubble() && this.isFolded()) {
          Column({ space: 0 }) {
            Row({ space: 6 }) {
              SymbolGlyph(this.presentation().attribution === 'automation'
                ? $r('sys.symbol.clock')
                : $r('sys.symbol.text_bubble_left_2'))
                .fontSize(14)
                .fontColor([IosTheme.AGENT_PILL_FG_MUTED]);
              Text(this.foldLabel())
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.AGENT_PILL_FG_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .constraintSize({ maxWidth: '50%' });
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
                  this.FileCards();
                }
                if (this.messageText().length > 0) {
                  this.BodyText(IosTheme.AGENT_PILL_FG);
                }
              }
              .padding({ left: 14, right: 14, bottom: 10 })
              .width('100%')
              .alignItems(HorizontalAlign.Start);
            }
          }
          .width('85%')
          .borderRadius(20)
          .backgroundColor(IosTheme.AGENT_PILL_BG)
          .alignItems(HorizontalAlign.Start)
          .accessibilityText(`${this.foldLabel()} ${attributionSummary(this.messageText())}`);
        } else if (this.hasBubble()) {
          Column({ space: 6 }) {
            if (this.fileAttachments().length > 0) {
              this.FileCards();
            }
            if (this.messageText().length > 0) {
              this.CollapsibleBody();
            }
            if (this.isPending()) {
              Text('Sending…')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
          }
          .constraintSize({ maxWidth: '85%' })
          .padding({ left: USER_BUBBLE_HORIZONTAL_PADDING, right: USER_BUBBLE_HORIZONTAL_PADDING, top: 10, bottom: 10 })
          .borderRadius(20)
          .backgroundColor(IosTheme.USER_BUBBLE_BG)
          .alignItems(HorizontalAlign.Start);
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.End)
      .onAreaChange((_oldArea: Area, newArea: Area): void => {
        const rawWidth: Length = newArea.width;
        const width: number = typeof rawWidth === 'number' ? rawWidth :
          typeof rawWidth === 'string' ? Number.parseFloat(rawWidth) : 0;
        if (Number.isFinite(width) && width > 0 && width !== this.rowWidth) {
          this.rowWidth = width;
        }
      });

      if (!this.isFolded() || this.attributionExpanded) {
        Row({ space: 6 }) {
          Blank();
          // iOS OpenSenderThreadButton under an expanded agent message (ThreadFeed.tsx:1823-1849, 2758-2764).
          if (this.presentation().attribution === 'agent' && this.senderThreadId().length > 0) {
            Text('Open thread')
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .padding({ left: 4, right: 4, top: 4, bottom: 4 })
              .accessibilityText('Open thread')
              .onClick((): void => {
                const open = this.onOpenThreadRef;
                if (open !== null) {
                  open(this.senderThreadId());
                }
              });
          }
          if (this.intentBadge().length > 0) {
            // iOS intent badge before the time (ThreadFeed.tsx:2765-2786).
            Row({ space: 4 }) {
              SymbolGlyph($r('sys.symbol.arrowshape_turn_up_right'))
                .fontSize(12)
                .fontColor([IosTheme.FOREGROUND_MUTED]);
              Text(this.intentBadge())
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND_TERTIARY);
            }
            if (this.showTimestamp && this.timeLabel().length > 0) {
              Text('·')
                .fontSize(11)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND_TERTIARY);
            }
          }
          if (this.showTimestamp && this.timeLabel().length > 0) {
            Text(this.timeLabel())
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          if (this.messageText().length > 0) {
            Row() {
              SymbolGlyph($r('sys.symbol.doc_text'))
                .fontSize(13)
                .fontColor([IosTheme.FOREGROUND_MUTED]);
            }
            .width(24)
            .height(24)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .accessibilityText('Copy message')
            .onClick((): void => {
              void this.copyMessage();
            })
            .bindContextMenu(this.UserCopyContextMenu, ResponseType.LongPress);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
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

/** One turn's process fold: non-interactive "Working" while active, toggleable "Worked for Xs >" when settled. */
@Component
export struct ThreadRunFoldRow {
  @Prop label: string = 'Worked';
  @Prop expanded: boolean = false;
  @Prop @Watch('onClockInputsChanged') active: boolean = false;
  /** Run start; while active the fold reads iOS RunFoldWorking "Working for <duration>". */
  @Prop @Watch('onClockInputsChanged') startedAt: string = '';
  @State private nowMs: number = Date.now();
  private clockTimer: number = -1;
  onToggle: () => void = (): void => {};

  aboutToAppear(): void {
    this.onClockInputsChanged();
  }

  aboutToDisappear(): void {
    this.stopClock();
  }

  onClockInputsChanged(): void {
    this.stopClock();
    if (this.active && this.startedAt.length > 0) {
      this.nowMs = Date.now();
      this.clockTimer = setInterval(() => {
        this.nowMs = Date.now();
      }, 1000);
    }
  }

  private stopClock(): void {
    if (this.clockTimer >= 0) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
  }

  private displayLabel(): string {
    if (!this.active || this.startedAt.length === 0) {
      return this.label;
    }
    const startMs: number = Date.parse(this.startedAt);
    if (Number.isNaN(startMs)) {
      return this.label;
    }
    const seconds: number = Math.max(0, Math.floor((this.nowMs - startMs) / 1000));
    const duration: string = seconds > 0 ? formatRunDuration(this.startedAt, new Date(startMs + seconds * 1000).toISOString()) : '0s';
    return 'Working for ' + duration;
  }

  build() {
    // iOS RunFoldWorking (medium, tabular, no chevron while active) vs RunFoldButton ("Worked for Xs >").
    Row({ space: 4 }) {
      Text(this.displayLabel())
        .fontSize(13)
        .fontWeight(this.active ? FontWeight.Medium : FontWeight.Normal)
        .fontFeature(this.active ? '"tnum" on' : '')
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .flexShrink(1);
      if (!this.active) {
        DisclosureChevron({ expanded: this.expanded, glyphSize: 11, pointsDownWhenClosed: false });
      }
      Blank();
    }
    .width('100%')
    .height(28)
    .padding({ left: 4, right: 4 })
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.displayLabel())
    .onClick(() => {
      if (!this.active) {
        this.onToggle();
      }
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

  private animateShimmerStep(target: number): void {
    try {
      this.getUIContext().animateTo({ duration: 820, curve: Curve.EaseInOut }, () => {
        this.shimmerOpacity = target;
      });
    } catch (_caught) {
      this.shimmerOpacity = target;
    }
  }

  private restartShimmer(): void {
    this.stopShimmer();
    if (!this.shimmer) {
      return;
    }
    this.animateShimmerStep(0.38);
    this.shimmerTimer = setInterval((): void => {
      const next: number = this.shimmerOpacity > 0.6 ? 0.38 : 1;
      this.animateShimmerStep(next);
    }, 880);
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
          })
            .margin({ top: 3 });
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
      .alignItems(VerticalAlign.Center)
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
  /** iOS answered-question preview after the title (thread-work-log.tsx:1271-1276, 1408-1417). */
  @Prop answerPreview: string = '';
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
    if (itemType === 'approval_request' && this.message.requestKind === 'permission') {
      // iOS workKindIcon "lock" for a permission approval (threadFeed.ts:617-618).
      return NativeIcons.LOCK;
    }
    if (itemType === 'approval_request' || itemType === 'user_input_request') {
      // iOS workKindIcon "message" (threadFeed.ts:617-621); Harmony maps it to text.bubble.
      return NativeIcons.THREADS;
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
          Text() {
            Span(this.label);
            if (this.answerPreview.length > 0) {
              // iOS: text-foreground while collapsed, muted once expanded; the title stays muted
              // (thread-work-log.tsx:1408-1417, WorkLogLabel work-log-layout.tsx:61-81).
              Span('  ' + this.answerPreview)
                .fontColor(this.expanded ? IosTheme.FOREGROUND_MUTED : IosTheme.FOREGROUND);
            }
          }
            .fontSize(13)
            .fontColor(this.pending ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .accessibilityText(this.answerPreview.length > 0 ? this.label + ': ' + this.answerPreview : this.label);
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

/** 1:1 iOS SubagentRow — status dot aligned to line 1, Title · Status + elapsed + chevron, provider/model metadata, detail preview. */
@Component
export struct SubagentRowView {
  @Prop agent: SubagentRowItem | null = null;
  @Prop compact: boolean = false;
  onOpen: ((threadId: string) => void) | null = null;

  private canOpen(): boolean {
    return this.agent !== null && this.agent.threadId.length > 0 && this.onOpen !== null;
  }

  private tone(): SubagentRowTone {
    if (this.agent === null) {
      return 'stopped';
    }
    return resolveSubagentTone(this.agent.status, this.agent.pending);
  }

  private statusLabel(): string {
    if (this.agent === null) {
      return '';
    }
    return resolveSubagentStatusLabel(this.agent.status, this.agent.pending);
  }

  private elapsedText(): string {
    if (this.agent === null) {
      return '';
    }
    return computeSubagentElapsedLabel([this.agent], Date.now());
  }

  private metaLine(): string {
    if (this.agent === null) {
      return '';
    }
    return formatSubagentMetadataLine(this.agent);
  }

  build() {
    if (this.agent !== null) {
      Row({ space: 12 }) {
        // iOS: h-5 justify-center so the 8x8 dot aligns vertically with Line 1 text.
        Column() {
          Column()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(resolveSubagentToneColor(this.tone()));
        }
        .height(20)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center);

        Column({ space: 4 }) {
          Row({ space: 6 }) {
            Row({ space: 5 }) {
              Text(this.agent.title.length > 0 ? this.agent.title : 'Subagent')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .flexShrink(1);
              Text('·')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
              Text(this.statusLabel())
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(resolveSubagentToneColor(this.tone()))
                .maxLines(1);
              if (this.agent.runsOn.length > 0) {
                Text(`on ${this.agent.runsOn}`)
                  .fontSize(12)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .flexShrink(1);
              }
            }
            .layoutWeight(1)
            .alignItems(VerticalAlign.Center);

            if (this.elapsedText().length > 0) {
              Text(this.elapsedText())
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .maxLines(1);
            }
            if (this.canOpen()) {
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(12)
                .fontColor([IosTheme.FOREGROUND_TERTIARY]);
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 20 })
          .alignItems(VerticalAlign.Center);

          Row({ space: 6 }) {
            if (this.agent.driver.length > 0) {
              ProviderIcon({ driver: this.agent.driver, fallbackHint: this.agent.model, iconSize: 12 });
            } else {
              SymbolGlyph($r('sys.symbol.person_2'))
                .fontSize(11)
                .fontColor([IosTheme.FOREGROUND_MUTED]);
            }
            Text(this.metaLine())
              .fontSize(12)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          if (this.agent.detail.length > 0) {
            Text(this.agent.detail)
              .fontSize(12)
              .lineHeight(17)
              .fontColor(this.tone() === 'failed' ? IosTheme.DANGER_FG : IosTheme.FOREGROUND_MUTED)
              .maxLines(3)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .padding(this.compact
        ? { left: 0, right: 0, top: 14, bottom: 14 }
        : { left: 12, right: 12, top: 12, bottom: 12 })
      .borderRadius(this.compact ? 0 : 8)
      .alignItems(VerticalAlign.Top)
      .hitTestBehavior(HitTestMode.Default)
      .onClick(() => {
        if (!this.canOpen() || this.agent === null) {
          return;
        }
        const handler = this.onOpen;
        if (handler !== null) {
          handler(this.agent.threadId);
        }
      });
    }
  }
}

/** 1:1 iOS ThreadSubagentGroup — stacked provider avatars + collapsible header when >1, rounded card with SubagentRowView items. */
@Component
export struct ThreadSubagentGroupCard {
  @Prop agents: SubagentRowItem[] = [];
  @Prop expanded: boolean = false;
  onToggle: () => void = (): void => {};
  onOpenSubagent: (threadId: string) => void = (_threadId: string): void => {};

  private isGrouped(): boolean {
    return this.agents.length > 1;
  }

  private headerLabel(): string {
    return this.agents.length === 1 ? '1 subagent' : `${this.agents.length} subagents`;
  }

  private summaryText(): string {
    return summarizeSubagentStatuses(this.agents);
  }

  private summaryColor(): string {
    let anyFailed: boolean = false;
    for (let i: number = 0; i < this.agents.length; i++) {
      const tone: SubagentRowTone = resolveSubagentTone(this.agents[i].status, this.agents[i].pending);
      if (tone === 'working') {
        return IosTheme.SKY;
      }
      if (tone === 'failed') {
        anyFailed = true;
      }
    }
    return anyFailed ? IosTheme.DANGER_FG : IosTheme.FOREGROUND_MUTED;
  }

  private groupElapsed(): string {
    return computeSubagentElapsedLabel(this.agents, Date.now());
  }

  build() {
    Column({ space: 4 }) {
      if (this.isGrouped()) {
        Row({ space: 12 }) {
          Row() {
            ForEach(this.agents.slice(0, 3), (agent: SubagentRowItem, idx: number) => {
              Row() {
                if (agent.driver.length > 0) {
                  ProviderIcon({ driver: agent.driver, fallbackHint: agent.model, iconSize: 15 });
                } else {
                  SymbolGlyph($r('sys.symbol.person_2'))
                    .fontSize(13)
                    .fontColor([IosTheme.FOREGROUND_MUTED]);
                }
              }
              .width(28)
              .height(28)
              .borderRadius(14)
              .backgroundColor(IosTheme.CARD_BG)
              .border({ width: 1, color: IosTheme.BORDER })
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .margin({ left: idx === 0 ? 0 : -7 });
            }, (agent: SubagentRowItem, idx: number): string => `av:${idx}:${agent.id}`);

            if (this.agents.length > 3) {
              Row() {
                Text(`+${this.agents.length - 3}`)
                  .fontSize(10)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(IosTheme.FOREGROUND_MUTED);
              }
              .width(28)
              .height(28)
              .borderRadius(14)
              .backgroundColor(IosTheme.CARD_BG)
              .border({ width: 1, color: IosTheme.BORDER })
              .justifyContent(FlexAlign.Center)
              .alignItems(VerticalAlign.Center)
              .margin({ left: -7 });
            }
          }
          .alignItems(VerticalAlign.Center);

          Column({ space: 2 }) {
            Text(this.headerLabel())
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
            if (this.summaryText().length > 0) {
              Text(this.summaryText())
                .fontSize(11)
                .fontColor(this.summaryColor())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);

          if (this.groupElapsed().length > 0) {
            Text(this.groupElapsed())
              .fontSize(12)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1);
          }

          SymbolGlyph(this.expanded ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(11)
            .fontColor([IosTheme.FOREGROUND_TERTIARY]);
        }
        .width('100%')
        .constraintSize({ minHeight: 54 })
        .padding({ left: 2, right: 2, top: 8, bottom: 8 })
        .borderRadius(8)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onToggle();
        });
      }

      if (!this.isGrouped() || this.expanded) {
        Column({ space: 1 }) {
          ForEach(this.agents, (agent: SubagentRowItem, idx: number) => {
            Column() {
              if (idx > 0) {
                Divider()
                  .strokeWidth('1px')
                  .color(IosTheme.BORDER_SUBTLE)
                  .margin({ left: 12, right: 12 });
              }
              SubagentRowView({
                agent: agent,
                compact: false,
                onOpen: (threadId: string): void => {
                  this.onOpenSubagent(threadId);
                },
              });
            }
            .width('100%');
          }, (agent: SubagentRowItem): string => `sr:${agent.id}:${agent.status}:${agent.detail.length}`);
        }
        .width('100%')
        .padding(4)
        .borderRadius(12)
        .backgroundColor(IosTheme.SUBTLE_BG)
        .border({ width: 0.5, color: IosTheme.BORDER });
      }
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 });
  }
}

/** iOS standalone notification activity row: source icon plus the notification summary. */
@Component
export struct ThreadNotificationRow {
  @Prop label: string = '';
  @Prop detail: string = '';
  @Prop sourceKind: string = '';
  @Prop childThreadId: string = '';
  @Prop expanded: boolean = false;
  onToggle: () => void = (): void => {};
  onOpenSubagent: (threadId: string) => void = (_threadId: string): void => {};

  private iconName(): string {
    if (this.sourceKind === 'subagent' || this.sourceKind === 'delegated_task') {
      return NativeIcons.WORK_TOOL;
    }
    if (this.sourceKind === 'command') {
      return NativeIcons.TERMINAL;
    }
    if (this.sourceKind === 'monitor') {
      return NativeIcons.WORK_READ;
    }
    return NativeIcons.BELL;
  }

  build() {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        NativeIcon({
          name: this.iconName(),
          glyphSize: 14,
          color: IosTheme.FOREGROUND_MUTED,
        });
        Text(this.label)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
        if (this.childThreadId.length > 0) {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(10)
            .fontColor([IosTheme.FOREGROUND_TERTIARY]);
        } else if (this.detail.length > 0) {
          DisclosureChevron({ expanded: this.expanded, glyphSize: 10 });
        }
      }
      .width('100%')
      .height(30)
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        if (this.childThreadId.length > 0) {
          this.onOpenSubagent(this.childThreadId);
          return;
        }
        if (this.detail.length > 0) {
          this.onToggle();
        }
      });
      if (this.expanded && this.childThreadId.length === 0 && this.detail.length > 0) {
        Text(this.detail)
          .fontSize(12)
          .lineHeight(18)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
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

/** Legacy single-row wrapper kept for any external callers. */
@Component
export struct ThreadSubagentCard {
  @Prop title: string = 'Subagent';
  @Prop status: string = '';
  @Prop pending: boolean = false;
  @Prop childThreadId: string = '';
  onOpen: (() => void) | null = null;

  build() {
    ThreadSubagentGroupCard({
      agents: [{
        id: this.childThreadId.length > 0 ? this.childThreadId : this.title,
        subagentId: this.childThreadId,
        threadId: this.childThreadId,
        title: this.title,
        status: this.status,
        driver: '',
        model: '',
        effort: '',
        detail: '',
        startedAt: '',
        completedAt: '',
        runsOn: '',
        runId: '',
        pending: this.pending,
      }],
      expanded: true,
      onOpenSubagent: (_tid: string): void => {
        const handler = this.onOpen;
        if (handler !== null) {
          handler();
        }
      },
    });
  }
}

/** iOS ThreadReasoningGroup — capped live preview while running, auto-collapsed when settled. */
@Component
export struct ThreadThoughtGroup {
  @Prop label: string = 'Thought';
  @Prop detail: string = '';
  @Prop expanded: boolean = false;
  @Prop @Watch('onPendingChanged') pending: boolean = false;
  onToggle: () => void = (): void => {};
  @State private previewFullExpanded: boolean = false;
  @State private thoughtPreviewOverflows: boolean = false;
  @State private shimmerOpacity: number = 1;
  private shimmerTimer: number = -1;

  aboutToAppear(): void {
    this.restartShimmer();
  }

  aboutToDisappear(): void {
    this.stopShimmer();
  }

  onPendingChanged(): void {
    if (!this.pending) {
      this.previewFullExpanded = false;
    }
    this.restartShimmer();
  }

  private stopShimmer(): void {
    if (this.shimmerTimer >= 0) {
      clearInterval(this.shimmerTimer);
      this.shimmerTimer = -1;
    }
    this.shimmerOpacity = 1;
  }

  private animateShimmerStep(target: number): void {
    try {
      this.getUIContext().animateTo({ duration: 820, curve: Curve.EaseInOut }, () => {
        this.shimmerOpacity = target;
      });
    } catch (_caught) {
      this.shimmerOpacity = target;
    }
  }

  private restartShimmer(): void {
    this.stopShimmer();
    if (!this.pending) {
      return;
    }
    this.animateShimmerStep(0.38);
    this.shimmerTimer = setInterval((): void => {
      const next: number = this.shimmerOpacity > 0.6 ? 0.38 : 1;
      this.animateShimmerStep(next);
    }, 880);
  }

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
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Row() {
          NativeIcon({
            name: NativeIcons.WORK_THINKING,
            glyphSize: 14,
            color: this.pending ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED,
          });
        }
        .width(18)
        .height(18)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .opacity(this.pending ? this.shimmerOpacity : 1);
        Text(this.chromeLabel())
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .opacity(this.pending ? this.shimmerOpacity : 1)
          .accessibilityText(this.chromeLabel());
        if (this.hasDetail()) {
          DisclosureChevron({ expanded: this.expanded, glyphSize: 11, pointsDownWhenClosed: false });
        }
        Blank();
      }
      .width('100%')
      .height(28)
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        if (this.hasDetail()) {
          this.onToggle();
        }
      });

      if (this.expanded && this.hasDetail()) {
        if (this.pending && !this.previewFullExpanded) {
          // Running: capped preview with bottom fade; tap to reveal full thought.
          // The fade only shows once the thought is taller than the cap (iOS ThreadReasoningGroup fade opacity is 0
          // while content fits, thread-work-log.tsx:637-649); a one-line thought otherwise got a gray bar over it.
          Stack({ alignContent: Alignment.BottomStart }) {
            Column() {
              MarkdownMessageContent({ text: this.detail });
            }
            .width('100%')
            .padding({ left: 10, right: 4, top: 2, bottom: 14 })
            .opacity(0.86)
            .onAreaChange((_old: Area, area: Area): void => {
              this.thoughtPreviewOverflows = Number(area.height) > THOUGHT_PREVIEW_MAX_HEIGHT;
            });

            Column()
              .width('100%')
              .height(30)
              .linearGradient({
                angle: 180,
                colors: [[Color.Transparent, 0.0], [IosTheme.SCREEN_BG, 1.0]],
              })
              .visibility(this.thoughtPreviewOverflows ? Visibility.Visible : Visibility.Hidden)
              .hitTestBehavior(HitTestMode.None);
          }
          .width('100%')
          .constraintSize({ maxHeight: THOUGHT_PREVIEW_MAX_HEIGHT })
          .clip(true)
          .borderWidth({ left: 2 })
          .borderColor(IosTheme.BORDER)
          .margin({ left: 8 })
          .onClick(() => {
            this.previewFullExpanded = true;
          });
        } else {
          Scroll() {
            Column() {
              MarkdownMessageContent({ text: this.detail });
            }
            .width('100%')
            .padding({ left: 10, right: 4, top: 2, bottom: 4 });
          }
          .width('100%')
          .constraintSize({ maxHeight: WORK_DETAIL_MAX_HEIGHT })
          .scrollBar(BarState.Off)
          .nestedScroll({
            scrollForward: NestedScrollMode.SELF_FIRST,
            scrollBackward: NestedScrollMode.SELF_FIRST,
          })
          .borderWidth({ left: 2 })
          .borderColor(IosTheme.BORDER)
          .margin({ left: 8 });
        }
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ left: 4, right: 4, top: 4, bottom: 6 });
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

  private animateShimmerStep(target: number): void {
    try {
      this.getUIContext().animateTo({ duration: 820, curve: Curve.EaseInOut }, () => {
        this.shimmerOpacity = target;
      });
    } catch (_caught) {
      this.shimmerOpacity = target;
    }
  }

  private restartShimmer(): void {
    this.stopShimmer();
    if (!this.shimmer) {
      return;
    }
    this.animateShimmerStep(0.38);
    this.shimmerTimer = setInterval((): void => {
      const next: number = this.shimmerOpacity > 0.6 ? 0.38 : 1;
      this.animateShimmerStep(next);
    }, 880);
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
      Row() {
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
            color: this.shimmer ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED,
          });
        }
      }
      .width(18)
      .height(18)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .opacity(this.shimmer ? this.shimmerOpacity : 1);
      Text(this.displayLabel())
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1)
        .layoutWeight(1)
        .opacity(this.shimmer ? this.shimmerOpacity : 1)
        .accessibilityText(this.displayLabel());
    }
    .width('100%')
    .constraintSize({ minHeight: 30 })
    .height(30)
    .padding({ left: 4, right: 4 })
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

/** iOS proposedPlanTitle (shared/src/proposedPlanText.ts:49-60): the first ATX heading's text. */
function planHeadingIndex(lines: string[]): number {
  let inFence: boolean = false;
  for (let i: number = 0; i < lines.length; i++) {
    if (/^ {0,3}(?:```|~~~)/.test(lines[i])) {
      inFence = !inFence;
      continue;
    }
    if (!inFence && /^ {0,3}#{1,6}(?:[ \t]|$)/.test(lines[i])) {
      return i;
    }
  }
  return -1;
}

function planHeadingText(line: string): string {
  return line.replace(/^ {0,3}#{1,6}/, '').replace(/[ \t]#+[ \t]*$/, '').trim();
}

export function proposedPlanTitle(markdown: string): string {
  const lines: string[] = markdown.replace(/^\uFEFF/, '').split(/\r\n?|\n/);
  const index: number = planHeadingIndex(lines);
  return index >= 0 ? planHeadingText(lines[index]) : '';
}

/**
 * iOS stripDisplayedPlanMarkdown (shared/src/proposedPlanText.ts:69-133), without the
 * HTML-comment preamble handling: drop the title heading and a following "Summary" heading.
 */
export function stripPlanTitle(markdown: string): string {
  const lines: string[] = markdown.replace(/^\uFEFF/, '').trimEnd().split(/\r\n?|\n/);
  const index: number = planHeadingIndex(lines);
  if (index < 0) {
    return lines.join('\n');
  }
  let start: number = index + 1;
  while (start < lines.length && lines[start].trim().length === 0) {
    start += 1;
  }
  if (start < lines.length && /^ {0,3}#{1,6}(?:[ \t]|$)/.test(lines[start]) &&
    planHeadingText(lines[start]).toLowerCase() === 'summary') {
    start += 1;
  }
  while (start < lines.length && lines[start].trim().length === 0) {
    start += 1;
  }
  const before: string[] = lines.slice(0, index);
  while (before.length > 0 && before[before.length - 1].trim().length === 0) {
    before.pop();
  }
  const body: string = lines.slice(start).join('\n');
  if (before.length === 0) {
    return body;
  }
  return body.length > 0 ? `${before.join('\n')}\n\n${body}` : before.join('\n');
}

/** iOS ProposedPlanCard (ProposedPlanCard.tsx:61-87): title, Copy plan, Markdown body, Save to workspace. */
@Component
export struct ProposedPlanCard {
  @Prop markdown: string = '';
  /** iOS enables Save with a workspace root (ProposedPlanCard.tsx:71-74). */
  @Prop canSave: boolean = false;
  onSave: ((relativePath: string, contents: string) => Promise<string>) | null = null;
  @State private saving: boolean = false;
  @State private promptOpen: boolean = false;
  @State private lastPath: string = 'plan.md';
  @State private draftPath: string = 'plan.md';

  private showAlert(title: string, message: string): void {
    this.getUIContext().showAlertDialog({
      title: title,
      message: message,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      confirm: {
        value: 'OK',
        action: (): void => {},
      },
    });
  }

  /** iOS save (ProposedPlanCard.tsx:32-58): projects.writeFile with the trimmed plan plus a newline. */
  private async save(path: string): Promise<void> {
    const relativePath: string = path.trim();
    const onSave = this.onSave;
    if (!this.canSave || onSave === null || this.saving) {
      return;
    }
    if (relativePath.length === 0) {
      this.showAlert('Enter a workspace path', '');
      return;
    }
    this.promptOpen = false;
    this.saving = true;
    this.lastPath = relativePath;
    try {
      const saved: string = await onSave(relativePath, `${this.markdown.trimEnd()}\n`);
      this.saving = false;
      this.showAlert('Plan saved to workspace', saved);
    } catch (caught) {
      this.saving = false;
      this.showAlert('Could not save plan', formatErrorMessage(caught as Object));
    }
  }

  @Builder
  private SavePrompt() {
    // iOS Dialog.prompt (ProposedPlanCard.tsx:75-83); Harmony has no text prompt dialog, so it opens in the card.
    Column({ space: 8 }) {
      Text('Save plan to workspace')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND);
      Text('Enter a path relative to the thread\'s workspace. A file already at that path is replaced.')
        .fontSize(13)
        .lineHeight(18)
        .fontColor(IosTheme.FOREGROUND_MUTED);
      TextInput({ text: this.draftPath })
        .fontSize(15)
        .height(40)
        .onChange((value: string): void => {
          this.draftPath = value;
        });
      Row({ space: 8 }) {
        Blank();
        Button('Cancel', { type: ButtonType.Capsule })
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND)
          .backgroundColor(IosTheme.SUBTLE_STRONG_BG)
          .height(36)
          .onClick((): void => {
            this.promptOpen = false;
          });
        Button('Save', { type: ButtonType.Capsule })
          .fontSize(14)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .backgroundColor(IosTheme.PRIMARY)
          .height(36)
          .onClick((): void => {
            void this.save(this.draftPath);
          });
      }
      .width('100%');
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor(IosTheme.CARD_BG)
    .alignItems(HorizontalAlign.Start);
  }
  resolveMediaUrl: MarkdownMediaUrlResolver | null = null;
  onPreviewImage: ((url: string, title: string) => void) | null = null;
  onOpenLink: ((url: string) => void) | null = null;
  onOpenFile: ((path: string) => void) | null = null;

  private title(): string {
    const title: string = proposedPlanTitle(this.markdown);
    return title.length > 0 ? title : 'Proposed plan';
  }

  private async copyPlan(): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, `${this.markdown.trimEnd()}\n`);
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: 'Copied' });
    } catch (_caught) {
      // Copy feedback is best-effort.
    }
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text(this.title())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);
        Row() {
          SymbolGlyph($r('sys.symbol.doc_filled_on_doc'))
            .fontSize(14)
            .fontColor([IosTheme.FOREGROUND_MUTED]);
        }
        .width(28)
        .height(28)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Copy plan')
        .onClick((): void => {
          void this.copyPlan();
        });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
      MarkdownMessageContent({
        text: stripPlanTitle(this.markdown),
        resolveMediaUrl: this.resolveMediaUrl,
        onPreviewImage: this.onPreviewImage,
        onOpenLink: this.onOpenLink,
        onOpenFile: this.onOpenFile,
      });
      Row() {
        Button(this.saving ? 'Saving...' : 'Save to workspace', { type: ButtonType.Capsule })
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .backgroundColor(IosTheme.SUBTLE_STRONG_BG)
          .height(36)
          .enabled(this.canSave && !this.saving)
          .opacity(this.canSave && !this.saving ? 1 : 0.5)
          .onClick((): void => {
            this.draftPath = this.lastPath;
            this.promptOpen = true;
          });
      }
      if (this.promptOpen) {
        this.SavePrompt();
      }
    }
    .width('100%')
    .padding(16)
    .borderRadius(20)
    .border({ width: 1, color: IosTheme.BORDER })
    .backgroundColor(IosTheme.SUBTLE_BG)
    .alignItems(HorizontalAlign.Start)
    .margin({ left: 4, right: 4, bottom: 12 });
  }
}

@Component
export struct AssistantMessageView {
  @StorageProp(THREAD_SYSTEM_FONT_SCALE_KEY) threadSystemFontScale: number = 1;
  @Prop message: ThreadMessage | null = null;
  @Prop showTimestamp: boolean = true;
  /** Present when this answer can be forked into a new thread. */
  onFork: (() => void) | null = null;
  resolveMediaUrl: MarkdownMediaUrlResolver | null = null;
  onPreviewImage: ((url: string, title: string) => void) | null = null;
  onOpenLink: ((url: string) => void) | null = null;
  onOpenFile: ((path: string) => void) | null = null;
  resolveAttachmentUrl: AttachmentUrlResolver | null = null;
  onOpenAttachment: ((attachment: ThreadAttachment) => void) | null = null;

  private attachments(): ThreadAttachment[] {
    return this.message !== null && this.message.attachments !== undefined ? this.message.attachments : [];
  }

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
      if (this.attachments().length === 0 || (this.message !== null && this.message.text.length > 0)) {
        MarkdownMessageContent({
          text: this.displayText(),
          bodyFontSize: IOS_THREAD_BODY_FONT_SIZE,
          bodyLineHeight: IOS_THREAD_BODY_LINE_HEIGHT,
          threadBodySystemScale: this.threadSystemFontScale,
          resolveMediaUrl: this.resolveMediaUrl,
          onPreviewImage: this.onPreviewImage,
          onOpenLink: this.onOpenLink,
          onOpenFile: this.onOpenFile,
        });
      }
      // iOS MessageAttachmentList (ThreadFeed.tsx:1281-1310, 2870-2875): full-width images, file cards.
      if (this.attachments().length > 0) {
        Column({ space: 6 }) {
          ForEach(this.attachments(), (item: ThreadAttachment) => {
            if (this.resolveAttachmentUrl !== null && isImageAttachment(item)) {
              Column() {
                MessageAttachmentImage({
                  attachment: item,
                  resolveAttachmentUrl: this.resolveAttachmentUrl,
                  onOpenAttachment: this.onOpenAttachment,
                });
              }
              .width('100%')
              .aspectRatio(1.3)
              .borderRadius(18)
              .clip(true)
              .backgroundColor(IosTheme.SUBTLE_BG);
            } else {
              MessageAttachmentFileCard({
                attachment: item,
                onOpenAttachment: this.onOpenAttachment,
              });
            }
          }, (item: ThreadAttachment, index: number): string => `${index}:${item.id}`);
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }

      // iOS showAssistantMeta: ONLY the terminal settled assistant conclusion renders Copy · Share · Fork · Time.
      if (this.showTimestamp && !this.streaming()) {
        Row({ space: 6 }) {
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
            Row() {
              SymbolGlyph($r('sys.symbol.share'))
                .fontSize(14)
                .fontColor([IosTheme.FOREGROUND_MUTED]);
            }
            .width(24)
            .height(24)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .accessibilityText('Share response')
            .onClick(() => {
              this.copyMessage().catch(() => {});
            });
            if (this.onFork !== null) {
              Row() {
                SymbolGlyph($r('sys.symbol.arrow_triangle_divide'))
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
    .padding({ left: 4, right: 4, top: 2, bottom: this.showTimestamp ? 14 : 4 })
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
    // iOS floating-working-control.tsx:374 ControlPill: 44pt circle, bg-glass-fallback, border, shadow-md black/10.
    Row() {
      SymbolGlyph($r('sys.symbol.chevron_down'))
        .fontSize(16)
        .fontColor([IosTheme.FOREGROUND]);
    }
    .width(44)
    .height(44)
    .borderRadius(22)
    .backgroundColor(ComposerTokens.SURFACE)
    .border({ width: 1, color: IosTheme.BORDER })
    .shadow({ radius: 6, color: '#1A000000', offsetX: 0, offsetY: 3 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .accessibilityText('Scroll to end')
    .hitTestBehavior(HitTestMode.Default)
    .onClick(() => {
      this.onPress();
    });
  }
}

/** iOS CollapsibleUserMessageBody FOLDED_HEIGHT. */
const USER_MESSAGE_FOLDED_HEIGHT: number = 176;

function transparentColor(color: string): string {
  return /^#[0-9a-fA-F]{6}$/.test(color) ? `#00${color.substring(1)}` : 'rgba(0, 0, 0, 0)';
}

/** iOS linkDestination (client-runtime linkRequest.ts:76): the address's origin. */
function linkDestination(address: string): string {
  const match: RegExpMatchArray | null = address.trim().match(/^([a-z][a-z0-9+.-]*:\/\/)(?:[^@\/?#]*@)?([^\/?#]+)/i);
  return match !== null ? `${match[1]}${match[2]}`.toLowerCase() : address.trim();
}

/**
 * iOS Secret/Feedback/Handoff/LinkRequestCard: an answered request is one muted line with an
 * outcome icon (SecretRequestCard.tsx:62-75, FeedbackRequestCard.tsx:48-71,
 * HandoffRequestCard.tsx:58-70, LinkRequestCard.tsx:97-111); a pending one shows the card head.
 */
@Component
export struct ThreadRequestCard {
  @Prop message: ThreadMessage | null = null;

  private itemType(): string {
    return this.message !== null && this.message.itemType !== undefined ? this.message.itemType : '';
  }

  private status(): string {
    return this.message !== null && this.message.requestStatus !== undefined ? this.message.requestStatus : '';
  }

  private label(): string {
    return this.message !== null && this.message.requestLabel !== undefined ? this.message.requestLabel : '';
  }

  private url(): string {
    return this.message !== null && this.message.requestUrl !== undefined ? this.message.requestUrl : '';
  }

  private pendingTitle(): string {
    const type: string = this.itemType();
    if (type === 'secret_request') {
      return this.label(); // SecretRequestCard.tsx:154
    }
    if (type === 'feedback_request') {
      return 'Send this report to the T3 team?'; // FeedbackRequestCard.tsx:120-122
    }
    if (type === 'handoff_request') {
      return 'Move this thread to another machine?'; // HandoffRequestCard.tsx:209-211
    }
    // LinkRequestCard.tsx:150-152
    return this.url().length === 0 ? 'Link a machine to this environment'
      : `Link ${linkDestination(this.url())} to this environment`;
  }

  private pendingDetail(): string {
    const type: string = this.itemType();
    if ((type === 'secret_request' || type === 'link_request') && this.message !== null &&
      this.message.requestReason !== undefined) {
      return this.message.requestReason.trim();
    }
    return '';
  }

  /** secretRequest.ts:177-205, feedbackRequest.ts:16-37, handoffRequest.ts:22-45, linkRequest.ts:436-485. */
  private settledText(): string {
    const type: string = this.itemType();
    const status: string = this.status();
    if (type === 'secret_request') {
      const outcome: string = status === 'saved' ? 'Saved securely and kept private'
        : status === 'declined' ? 'Declined' : 'Request ended';
      return `${this.label()} · ${outcome}`;
    }
    if (type === 'feedback_request') {
      const outcome: string = status === 'sent' ? 'Sent' : status === 'declined' ? 'Not sent' : 'Closed without sending';
      return `Feedback for the T3 team · ${outcome}`;
    }
    if (type === 'handoff_request') {
      const outcome: string = status === 'accepted'
        ? (this.label().length > 0 ? `Accepted for ${this.label()}` : 'Accepted')
        : status === 'declined' ? 'Declined' : 'Closed';
      return `Move this thread · ${outcome}`;
    }
    if (status === 'linked') {
      const target: string = this.label().length > 0 ? this.label()
        : (this.url().length > 0 ? linkDestination(this.url()) : '');
      const accessRaw: string = this.message !== null && this.message.requestAccess !== undefined
        ? this.message.requestAccess : '';
      const access: string = accessRaw === 'read-only' ? 'Read only' : '';
      const linked: string = target.length > 0 ? `Linked ${target}` : 'Linked a machine';
      return access.length > 0 ? `${linked} · ${access}` : linked;
    }
    if (status === 'declined') {
      return 'Declined';
    }
    if (status === 'failed') {
      const failure: string = this.message !== null && this.message.requestFailure !== undefined
        ? this.message.requestFailure : '';
      return failure.length > 0 ? `Could not link: ${failure}` : 'Could not link: the other environment refused';
    }
    return 'Request ended';
  }

  private settledIcon(): Resource {
    const status: string = this.status();
    if (status === 'saved' || status === 'sent' || status === 'accepted' || status === 'linked') {
      return $r('sys.symbol.checkmark');
    }
    if (status === 'failed') {
      return $r('sys.symbol.xmark');
    }
    return $r('sys.symbol.minus');
  }

  build() {
    if (this.status() === 'pending') {
      Column({ space: 4 }) {
        Text(this.pendingTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        if (this.pendingDetail().length > 0) {
          Text(this.pendingDetail())
            .fontSize(14)
            .lineHeight(20)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
      }
      .width('100%')
      .padding(16)
      .borderRadius(20)
      .border({ width: 1, color: IosTheme.BORDER })
      .backgroundColor(IosTheme.SUBTLE_BG)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 4, right: 4, bottom: 12 });
    } else {
      Row({ space: 8 }) {
        SymbolGlyph(this.settledIcon())
          .fontSize(13)
          .fontColor([IosTheme.FOREGROUND_MUTED]);
        Text(this.settledText())
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
      }
      .width('100%')
      .constraintSize({ minHeight: 36 })
      .padding({ left: 4, right: 4 })
      .margin({ bottom: 12 })
      .alignItems(VerticalAlign.Center);
    }
  }
}
