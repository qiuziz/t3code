import {
  ProjectSourceInput, ProjectSourceResult, projectSourcePath, projectSourceProblem, projectSourceRemote,
  projectSourceTitle, ProjectCloneStatusRow, ProjectCloneUpdate, projectCloneUpdateFor,
} from '../pages/components/ProjectSourceModel';
import {
  GuestShareConnectWire, GuestShareResultWire, GuestShareReview, GuestShareSessionWire, GuestShareStateWire,
  guestShareCanManage, guestShareReview, guestShareReviewState, guestShareTunnel, validateGuestInvite,
} from '../pages/components/GuestShareModel';
import { BackgroundWorkItem, BackgroundWorkWire, toBackgroundWork } from '../pages/components/BackgroundWorkModel';
import { EnvironmentApi, ThreadHistoryItem, ThreadHistoryPage } from '../net/EnvironmentApi';
import { RpcClient, RpcSubscription } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import {
  MessageDispatchMode,
  ShellStreamItem,
  ShellThreadSummary,
  ThreadStreamItem,
  buildMessageDispatchCommand,
} from '../model/Contracts';
import { randomUuidV4 } from '../net/Crypto';
import { formatErrorMessage } from '../model/ViewModels';
import {
  ThreadListProviderPresentation, ThreadListProviderVisual, buildThreadListProviderCatalog,
  resolveThreadListProviderIdentity,
} from '../model/ThreadProviderPresentation';
import { hilog } from '@kit.PerformanceAnalysisKit';

const METHOD_SUBSCRIBE_SHELL: string = 'orchestration.subscribeShell';
const METHOD_SUBSCRIBE_THREAD: string = 'orchestration.subscribeThread';
const METHOD_GET_OLDER_SETTLED_THREADS: string = 'orchestration.getOlderSettledThreads';
const METHOD_DISPATCH_COMMAND: string = 'orchestration.dispatchCommand';
const METHOD_LAUNCH_THREAD: string = 'orchestration.launchThread';
/** Long command output is withheld from the feed; this reads the full item on demand. */
const METHOD_GET_TURN_ITEM: string = 'orchestration.getTurnItem';
const TURN_ITEM_DETAIL_TIMEOUT_MS: number = 10000;
// The only wire route to the provider + model catalog; `server.getSettings` has no models.
const METHOD_GET_CONFIG: string = 'server.getConfig';
const METHOD_ENSURE_SCRATCH: string = 'projects.ensureScratch';
// OrchestrationV2GetOlderSettledThreadsInput caps `limit` at 50.
const OLDER_SETTLED_PAGE_SIZE: number = 50;
const SHELL_LOG_DOMAIN: number = 0x3201;
const SHELL_LOG_TAG: string = 'ThreadStoreShell';
// Bodies of a history page are read in small batches, not all at once.
const HISTORY_HYDRATE_BATCH_SIZE: number = 8;

export interface ThreadSummary {
  id: string;
  title: string;
  createdAt?: string;
  updatedAt: string;
  unsettledAt?: string;
  latestUserAuthoredMessageAt?: string;
  status: string;
  projectId: string;
  projectTitle: string;
  environmentId: string;
  environmentLabel: string;
  branch: string;
  worktreePath?: string;
  /** The running instance used by existing thread/routing code. */
  providerInstanceId: string;
  providerListInstanceId?: string;
  providerInstanceHistory?: string[];
  providerPresentation?: ThreadListProviderPresentation;
  pinnedAt: string;
  settledOverride: string;
  settledAt: string;
  snoozedUntil: string;
  snoozedAt: string;
  archivedAt: string;
  lastVisitedAt: string;
  latestUserMessageAt: string;
  lastError: string;
  lastErrorClass: string;
  runtimeStatus: string;
  blockedOnThreadWait: boolean;
  /** iOS shellRuntime parkAtIdle (models.ts:296-300): awaited background work / subagents hold completion. */
  backgroundWorkHoldsCompletion?: boolean;
  activeRunId: string;
  latestRunId: string;
  latestRunStatus: string;
  latestRunRequestedAt: string;
  latestRunStartedAt: string;
  latestRunCompletedAt: string;
  activityRunStartedAt: string;
  pendingRuntimeRequestKind: string;
  pendingRuntimeRequestCreatedAt: string;
  pendingGuestMessageCount: number;
  interactionMode: string;
  hasActionableProposedPlan: boolean;
  /** Thread pull request links from the shell (contracts orchestrationV2.ts:592-594), for the list PR badge. */
  pullRequestsJson?: string;
}

export interface ThreadPullRequestLinkView {
  host: string;
  repository: string;
  number: number;
  url: string;
  source: string;
  state: string;
  isDraft: boolean;
  title: string;
  projectId: string;
  hasStack: boolean;
  /** Native stack id (link.stack.id), '' when none. */
  stackId: string;
  /** Base-to-top native layer order; absent on caches from older Harmony builds. */
  stackLayerNumbers?: number[];
  headBranch: string;
  baseBranch: string;
  linkedAt: string;
  updatedAt: string;
  landedAt: string;
  hasSnapshot: boolean;
}

export interface ProjectScriptSummary {
  id: string;
  name: string;
  command: string;
  icon: string;
  runOnWorktreeCreate: boolean;
  runOnSettle: boolean;
}

/** A project the shell snapshot lists; mirrors `OrchestrationProjectShell`. */
export interface ProjectSummary {
  id: string;
  title: string;
  workspaceRoot: string;
  scripts: ProjectScriptSummary[];
  /** Source-control provider reported by the owning shell. */
  repositoryProvider?: string;
}

export interface ProviderOptionSelection {
  id: string;
  value: string | boolean;
}

/**
 * The provider + model pair a thread runs on; mirrors contracts `ModelSelection`.
 * Field set also matches the composer's ModelSelectionPayload.
 */
export interface ModelSelection {
  instanceId: string;
  model: string;
  options?: ProviderOptionSelection[];
}

export interface ModelOptionChoice {
  id: string;
  label: string;
  description?: string;
  isDefault?: boolean;
}

export interface ModelOptionDescriptor {
  id: string;
  label: string;
  description?: string;
  type: string;
  options?: ModelOptionChoice[];
  defaultValue?: string | boolean;
  currentValue?: string | boolean;
  promptInjectedValues?: string[];
}

/**
 * A pickable model. Carries both the short contract used by the new-task flow
 * and the providerKey/driver fields the thread composer groups by.
 */
export interface ModelOption {
  key: string;
  label: string;
  subtitle: string;
  provider: string;
  providerKey: string;
  providerLabel: string;
  providerDriver: string;
  providerIconUrl?: string;
  selection: ModelSelection;
  isDefault: boolean;
  isLegacy: boolean;
  unavailable: boolean;
  isUnavailable: boolean;
  isFavorite?: boolean;
  isHidden?: boolean;
  canHide?: boolean;
  supportedRuntimeModes?: string[];
  optionDescriptors?: ModelOptionDescriptor[];
}

/** Slash panel row sourced from server.getConfig providers (commands + skills). */
export interface ProviderSlashMenuItem {
  id: string;
  kind: string;
  name: string;
  label: string;
  description: string;
  providerInstanceId: string;
}

export interface LaunchThreadWorkspaceStrategy {
  type: string;
  branch?: string;
  worktreePath?: string;
  baseRef?: string;
  startFromOrigin?: boolean;
}

export interface LaunchThreadInput {
  projectId: string;
  modelSelection: ModelSelection;
  text: string;
  title?: string;
  runtimeMode?: string;
  interactionMode?: string;
  workspaceStrategy?: LaunchThreadWorkspaceStrategy;
  /**
   * Draft workspace fields; used only when `workspaceStrategy` is absent. Local
   * mode keeps the checkout (or an existing worktree); worktree mode creates one
   * from `branch` as its base ref.
   */
  workspaceMode?: string;
  branch?: string;
  worktreePath?: string;
  startFromOrigin?: boolean;
  attachments?: object[];
}

export type ThreadMessageRole = 'user' | 'assistant' | 'system' | 'reasoning' | 'work';

export interface ThreadMessage {
  id: string;
  role: ThreadMessageRole;
  text: string;
  createdAt: string;
  /** When the message last changed; absent on optimistic sends. */
  updatedAt?: string;
  pending: boolean;
  /** Wire actor: user | agent. */
  createdBy?: string;
  /** Wire creation source: mobile | server | ... */
  creationSource?: string;
  /** Scheduled automation task id when the prompt was not typed by a human. */
  scheduledTaskId?: string;
  /** Agent sender thread id for nested/subagent attributions. */
  senderThreadId?: string;
  /** True when this user prompt starts a fresh context (iOS "New session" divider). */
  freshContext?: boolean;
  /** Subagent card title when itemType is subagent. */
  subagentTitle?: string;
  /** Subagent status label. */
  subagentStatus?: string;
  /** Subagent stable id when itemType is subagent. */
  subagentId?: string;
  /** Provider turn of a subagent item; iOS groups subagents per provider turn. */
  providerTurnId?: string;
  /** Subagent provider driver (claudeAgent, codex, gemini, pi, cursor). */
  subagentDriver?: string;
  /** Subagent model display label or slug. */
  subagentModel?: string;
  /** Subagent reasoning effort label. */
  subagentEffort?: string;
  /** Subagent progress/result detail preview. */
  subagentDetail?: string;
  /** Subagent ISO start timestamp. */
  subagentStartedAt?: string;
  /** Subagent ISO completion timestamp. */
  subagentCompletedAt?: string;
  /** Remote linked machine label when running on a linked environment. */
  subagentRunsOn?: string;
  /** Official turn-item type for a work row (`command_execution`, `dynamic_tool`, ...). */
  itemType?: string;
  /** The thread the turn item belongs to; inherited rows read from their source thread. */
  sourceThreadId?: string;
  /** Official run id; work rows with one run id fold together. */
  runId?: string;
  /** Official turn-item lifecycle status. */
  status?: string;
  /** Official run start stamp (`workStartedAt` before `startedAt`); never guessed. */
  runStartedAt?: string;
  /** Official run completion stamp; absent while the run is unsettled. */
  runCompletedAt?: string;
  /** Official run status, so the feed can fold a settled run without asking again. */
  runStatus?: string;
  /** Official detail (command output, tool input/output, diff, search results). */
  detail?: string;
  /** The wire withheld the detail; the feed must not invent one. */
  detailOmitted?: boolean;
  /** Official file-change line counts. */
  additions?: number;
  deletions?: number;
  /** The message's ChatAttachment rows, as the wire sent them; absent on older rows. */
  attachments?: ThreadAttachment[];
  /** assistant_message phase (`commentary` | `final_answer`), when the wire sent one. */
  phase?: string;
  /** assistant_message delivery; `async` marks a mid-turn message that is not the turn's answer. */
  delivery?: string;
  /** user_message context.records, as the wire sent them (composer quotes and mentions). */
  contextRecords?: object[];
  /** user_input_request carried a questionAnswer: iOS shows it as a standalone row (threadFeed.ts:1245-1249). */
  questionAnswered?: boolean;
  /** questionAnswer.requestId; iOS hides the matching "async-answer:" prompt (threadFeed.ts:3016-3021, 3078-3081). */
  answerRequestId?: string;
  /** iOS getQuestionAnswerPreview, shown after the row title (thread-work-log.tsx:1271-1276, 1408-1417). */
  answerPreview?: string;
  /** approval_request.requestKind; a permission approval shows a lock (threadFeed.ts:617-618). */
  requestKind?: string;
  /** user_message.inputIntent (contracts orchestrationV2.ts:2136): steer / promoted_queued_to_steer / ... */
  inputIntent?: string;
  /** user_message item status "pending": iOS badges a steer "waiting to be read" (ThreadFeed.tsx:2518-2523). */
  steerUnread?: boolean;
  /** secret/feedback/handoff/link request status (contracts orchestrationV2.ts:2026-2117). */
  requestStatus?: string;
  /** secret label, handoff acceptedLabel, link linkedLabel. */
  requestLabel?: string;
  requestReason?: string;
  requestUrl?: string;
  requestAccess?: string;
  requestFailure?: string;
  /** notification.source.kind (`subagent`, `command`, ...). */
  notificationSource?: string;
  /** Child thread a subagent notification opens. */
  notificationChildThreadId?: string;
}

/** `packages/contracts` ChatAttachment, as the feed needs it. */
export interface ThreadAttachment {
  type: string;
  id: string;
  name: string;
  mimeType: string;
  sizeBytes: number;
}

/** A selectable approval outcome the server offered; absent options fall back to defaults. */
export interface ApprovalOptionView {
  decision: string;
  label: string;
  warning: string;
}

export interface UserInputOptionView {
  label: string;
  description: string;
  value: string;
  preview: string;
}

export interface UserInputQuestionView {
  id: string;
  header: string;
  question: string;
  options: UserInputOptionView[];
  multiSelect: boolean;
  allowCustomAnswer: boolean;
  initialAnswer: string;
  required: boolean;
}

/**
 * One open request the run is waiting on. `category` is `approval` or `user_input`;
 * an approval carries prompt/command/options, a user input carries questions.
 */
export interface PendingRuntimeRequestView {
  requestId: string;
  nodeId: string;
  /** Wire kind (`command`, `file-change`, `user_input`, ...). */
  kind: string;
  /** `approval` | `user_input`. */
  category: string;
  status: string;
  createdAt: string;
  /** `live` | `message` | `not_resumable`. */
  responseCapability: string;
  supportsFeedback: boolean;
  dismissible: boolean;
  title: string;
  prompt: string;
  /** The command an approval asks to run; empty for other approvals. */
  command: string;
  reason: string;
  appName: string;
  options: ApprovalOptionView[];
  questions: UserInputQuestionView[];
}

export interface TodoStepView {
  id: string;
  text: string;
  status: string;
}

export interface ProposedPlanView {
  id: string;
  runId: string;
  nodeId: string;
  status: string;
  markdown: string;
  steps: TodoStepView[];
  explanation: string;
}

export interface QueuedRunView {
  runId: string;
  messageId: string;
  ordinal: number;
  queuePosition: number;
  status: string;
  held: boolean;
  requestedAt: string;
  text: string;
}

export interface CommandExecutionItemView {
  itemId: string;
  label: string;
  status: string;
}

/** The ways the composer can deliver a message while a run is active. */
export type SendMessageMode = 'default' | 'queue' | 'steer';

/** The approval outcomes the contract defines. */
export type ApprovalDecision = 'accept' | 'acceptForSession' | 'acceptAlways' | 'decline' | 'cancel';

interface SubscribeShellPayload {
  requestCompletionMarker: boolean;
  omitIdleSubagents: boolean;
  omitOlderSettled: boolean;
  afterSequence: number;
  httpSnapshotFallback?: boolean;
}

interface CarriedOlderHistory {
  rows: ThreadMessage[];
  cursor: string | null;
  hasMore: boolean;
}

interface SubscribeThreadPayload {
  threadId: string;
  requestCompletionMarker: boolean;
  acceptBoundedSnapshot: boolean;
}

interface ThreadStopCommand {
  type: string;
  commandId: string;
  threadId: string;
}

/** The extra fields a thread command may carry, beyond type/commandId/threadId. */
interface ThreadCommandExtra {
  reason?: string;
  snoozedUntil?: string;
  title?: string;
  regenerateTitle?: boolean;
  visitedAt?: string;
  opened?: boolean;
}

/** A thread command and the optional fields its contract names. */
interface ThreadCommand {
  type: string;
  commandId: string;
  threadId: string;
  reason?: string;
  snoozedUntil?: string;
  title?: string;
  regenerateTitle?: boolean;
  visitedAt?: string;
  opened?: boolean;
}

interface ThreadForkSourcePoint {
  type: string;
  runId?: string;
}

interface ThreadForkCommand {
  type: string;
  commandId: string;
  createdBy: string;
  creationSource: string;
  sourceThreadId: string;
  targetThreadId: string;
  sourcePoint: ThreadForkSourcePoint;
  sideChat?: boolean;
  title?: string;
}

interface QueuedMessagePromoteCommand {
  type: string;
  commandId: string;
  threadId: string;
  queuedRunId: string;
  targetRunId: string;
}

interface QueuedRunCommand {
  type: string;
  commandId: string;
  threadId: string;
  runId: string;
}

interface QueuedRunEditCommand {
  type: string;
  commandId: string;
  threadId: string;
  runId: string;
  text: string;
}

interface RuntimeRequestRespondCommand {
  type: string;
  commandId: string;
  threadId: string;
  requestId: string;
  decision?: string;
  feedback?: string;
  answers?: Record<string, Object>;
}

interface UserInputDismissCommand {
  type: string;
  commandId: string;
  threadId: string;
  requestId: string;
}

interface RunInterruptCommand {
  type: string;
  commandId: string;
  threadId: string;
  runId: string;
  holdQueue: boolean;
}

interface LaunchThreadPayload {
  commandId: string;
  creationSource: string;
  projectId: string;
  title: string;
  generateTitle: boolean;
  modelSelection: ModelSelection;
  runtimeMode: string;
  interactionMode: string;
  workspaceStrategy: LaunchThreadWorkspaceStrategy;
  initialMessage: LaunchThreadInitialMessage;
}

interface LaunchThreadResultWire {
  threadId?: string;
}

interface EnsureScratchResultWire {
  projectId?: string;
}

/** The `thread.model-selection.set` command; the RPC payload is the command itself. */
interface ModelSelectionCommand {
  type: string;
  commandId: string;
  threadId: string;
  modelSelection: ModelSelection;
}

interface RuntimeModeCommand {
  type: string;
  commandId: string;
  threadId: string;
  runtimeMode: string;
}

interface BatchChunkWrapper {
  items?: object[];
}

interface RawThreadLineage {
  relationshipToParent?: string | null;
  sideChat?: boolean;
  workflowStep?: boolean;
}

interface RawShellListSelection {
  instanceId?: string;
}

interface RawShellThread {
  id?: string;
  title?: string;
  createdAt?: string;
  updatedAt?: string;
  unsettledAt?: string | null;
  latestUserAuthoredMessageAt?: string | null;
  status?: string;
  projectId?: string;
  providerInstanceId?: string;
  providerInstanceHistory?: string[];
  modelSelection?: object;
  runtimeMode?: string;
  interactionMode?: string;
  lineage?: RawThreadLineage;
  branch?: string | null;
  worktreePath?: string | null;
  pinnedAt?: string | null;
  settledOverride?: string | null;
  settledAt?: string | null;
  snoozedUntil?: string | null;
  snoozedAt?: string | null;
  archivedAt?: string | null;
  lastVisitedAt?: string | null;
  latestUserMessageAt?: string | null;
  lastError?: string | null;
  lastErrorClass?: string | null;
  blockedOnThreadWait?: boolean;
  activeRunId?: string | null;
  latestRunId?: string | null;
  activityRunStatus?: string | null;
  activityRunStartedAt?: string | null;
  latestRunRequestedAt?: string | null;
  latestRunStartedAt?: string | null;
  latestRunCompletedAt?: string | null;
  pendingRuntimeRequest?: RawPendingRuntimeRequest | null;
  pendingGuestMessageCount?: number;
  pendingBackgroundTasks?: BackgroundWorkWire[];
  hasActionableProposedPlan?: boolean;
  pullRequests?: RawThreadPullRequestLink[];
  linkedPullRequest?: RawThreadLinkedPullRequest | null;
  branchPullRequest?: RawThreadLinkedPullRequest | null;
}

interface RawThreadLinkedPullRequest {
  projectId?: string;
  repository?: string;
  number?: number;
  url?: string;
}

interface RawThreadPullRequestSnapshot {
  state?: string;
  isDraft?: boolean;
  title?: string;
  headBranch?: string;
  baseBranch?: string;
  updatedAt?: string;
  mergedAt?: string | null;
  closedAt?: string | null;
}

interface RawThreadPullRequestLink {
  host?: string;
  repository?: string;
  number?: number;
  url?: string;
  source?: string;
  snapshot?: RawThreadPullRequestSnapshot | null;
  stack?: RawThreadPullRequestStack | null;
  linkedAt?: string;
}

interface RawThreadPullRequestStackLayer {
  number?: number;
}

interface RawThreadPullRequestStack {
  id?: string;
  layers?: RawThreadPullRequestStackLayer[];
}

interface RawPendingRuntimeRequest {
  id?: string;
  kind?: string;
  createdAt?: string;
}

interface RawProjectScript {
  id?: string;
  name?: string;
  command?: string;
  icon?: string;
  runOnWorktreeCreate?: boolean;
  runOnSettle?: boolean;
}

interface RawProjectRepositoryIdentity {
  provider?: string;
}

interface RawShellProject {
  repositoryIdentity?: RawProjectRepositoryIdentity | null;
  id?: string;
  title?: string;
  workspaceRoot?: string;
  environmentId?: string;
  environmentLabel?: string;
  archivedAt?: string | null;
  defaultModelSelection?: object | null;
  defaultThreadEnvMode?: string | null;
  scripts?: RawProjectScript[];
}

interface RawShellSnapshot {
  snapshotSequence?: number;
  threads?: RawShellThread[];
  projects?: RawShellProject[];
  olderSettled?: RawOlderSettled;
}

/** Where the trimmed snapshot's cut sits; older settled rows are paged below `before`. */
interface RawOlderSettledCount {
  projectId?: string;
  count?: number;
}

interface RawOlderSettled {
  before?: string;
  asOfSequence?: number;
  counts?: RawOlderSettledCount[];
}

interface OlderSettledCursor {
  settledAt: string;
  threadId?: string;
}

interface GetOlderSettledThreadsPayload {
  before: OlderSettledCursor;
  limit: number;
}

interface RawOlderSettledPage {
  snapshotSequence?: number;
  threads?: RawShellThread[];
  counts?: RawOlderSettledCount[];
}

interface LaunchThreadInitialMessage {
  text: string;
  messageId: string;
  // The contract makes `attachments` required; an empty list means "text only".
  attachments: object[];
}

interface RawModelSelection {
  // `provider` is the legacy name the server still decodes to `instanceId`.
  provider?: string;
  instanceId?: string;
  model?: string;
  options?: RawProviderOptionSelection[];
}

interface RawProviderOptionSelection {
  id?: string;
  value?: string | boolean;
}

interface RawProviderThreadNativeMetadata {
  modelSelection?: object | null;
}

interface RawProviderContextUsage {
  usedTokens?: number;
  maxTokens?: number;
}

interface RawProviderThread {
  id?: string;
  providerInstanceId?: string;
  nativeMetadata?: RawProviderThreadNativeMetadata | null;
  contextUsage?: RawProviderContextUsage | null;
}

interface RawProviderOptionChoice {
  id?: string;
  label?: string;
  description?: string;
  isDefault?: boolean;
}

interface RawProviderOptionDescriptor {
  id?: string;
  label?: string;
  description?: string;
  type?: string;
  options?: RawProviderOptionChoice[];
  defaultValue?: string | boolean;
  currentValue?: string | boolean;
  promptInjectedValues?: string[];
}

interface RawModelCapabilities {
  optionDescriptors?: RawProviderOptionDescriptor[];
}

interface RawProviderModelEntry {
  slug?: string;
  name?: string;
  subProvider?: string;
  isCustom?: boolean;
  isDefault?: boolean;
  isLegacy?: boolean;
  capabilities?: RawModelCapabilities;
}

interface RawProviderAuthEntry {
  status?: string;
}

interface RawProviderSkillEntry {
  name?: string;
  description?: string;
  shortDescription?: string;
  displayName?: string;
  iconUrl?: string;
  path?: string;
  enabled?: boolean;
  userInvocable?: boolean;
}

interface RawProviderSlashCommandEntry {
  name?: string;
  description?: string;
}

interface ProviderWorkspaceRefreshInput {
  instanceId: string;
  cwd: string;
}

interface RawProviderWorkspaceSnapshot {
  cwd: string;
  skills?: RawProviderSkillEntry[];
  slashCommands?: RawProviderSlashCommandEntry[];
}

interface RawProviderEntry {
  instanceId?: string;
  driver?: string;
  displayName?: string;
  iconUrl?: string;
  accentColor?: string;
  enabled?: boolean;
  installed?: boolean;
  availability?: string;
  auth?: RawProviderAuthEntry;
  models?: RawProviderModelEntry[];
  workspaceSnapshots?: RawProviderWorkspaceSnapshot[];
  skills?: RawProviderSkillEntry[];
  slashCommands?: RawProviderSlashCommandEntry[];
  supportedRuntimeModes?: string[];
}

interface RawProviderInstanceEntry {
  enabled?: boolean;
}

interface RawModelPreferencesEntry {
  hiddenModels?: string[];
  modelOrder?: string[];
}

interface RawProjectOverrideEntry {
  providerInstances?: Record<string, RawProviderInstanceEntry>;
  defaultThreadEnvMode?: string | null;
  newWorktreesStartFromOrigin?: boolean;
  defaultProjectScripts?: RawProjectScript[];
}

interface RawModelFavoriteEntry {
  provider?: string;
  model?: string;
}

interface ModelFavoriteToggleEntry {
  provider: string;
  model: string;
  favorite: boolean;
}

interface ModelFavoriteSettingsPatch {
  setModelFavorites: ModelFavoriteToggleEntry[];
}

interface UpdateSettingsRpcPayload {
  patch: ModelFavoriteSettingsPatch;
}

interface ModelHiddenToggleEntry {
  provider: string;
  model: string;
  hidden: boolean;
}

interface ModelHiddenSettingsPatch {
  setModelsHidden: ModelHiddenToggleEntry[];
}

interface UpdateHiddenSettingsRpcPayload {
  patch: ModelHiddenSettingsPatch;
}

interface SnoozePresetSettingWire {
  kind?: string;
  minutes?: number;
  day?: string;
  time?: string;
}

interface RawServerSettingsEntry {
  environmentIcon?: string | null;
  providerInstances?: Record<string, RawProviderInstanceEntry>;
  projectSettingsOverrides?: Record<string, RawProjectOverrideEntry>;
  // Null means "never configured"; defaults fill missing keys, not null.
  providerModelPreferences?: Record<string, RawModelPreferencesEntry> | null;
  // Null = never migrated; [] = configured empty. Matches contracts ModelFavorites.
  favorites?: RawModelFavoriteEntry[] | null;
  defaultThreadEnvMode?: string | null;
  newWorktreesStartFromOrigin?: boolean;
  defaultProjectScripts?: RawProjectScript[];
  projectScriptOverrides?: Record<string, RawProjectScript[] | null>;
  projectSettingsFolded?: boolean;
  snoozePresets?: SnoozePresetSettingWire[];
}

interface RawServerConfigEntry {
  providers?: RawProviderEntry[];
  settings?: RawServerSettingsEntry;
  environment?: RawStopEnvironment;
}

interface RawEnvironmentPlatform {
  os?: string;
  arch?: string;
  machine?: string;
}

interface RawStopEnvironment {
  label?: string;
  serverVersion?: string;
  platform?: RawEnvironmentPlatform;
  capabilities?: RawStopCapabilities;
}

interface RawStopCapabilities {
  threadStop?: boolean;
  freshContext?: boolean;
  sideChats?: boolean;
  triage?: boolean;
}

interface RawShellStreamItem {
  kind?: string;
  sequence?: number;
  thread?: RawShellThread;
  threadId?: string;
  projectId?: string;
  location?: string;
  snapshot?: RawShellSnapshot;
  project?: RawShellProject;
  /**
   * Present only on a metadata-only enrichment refresh: the snapshot then carries
   * the projects whose repository identity was resolved and `threads: []`.
   * packages/client-runtime/src/state/shellReducer.ts treats its absence as authoritative.
   */
  resolvedRepositoryIdentityRoots?: string[];
}

interface RawConversationMessage {
  id?: string;
  role?: string;
  text?: string;
  streaming?: boolean;
  createdAt?: string;
  updatedAt?: string;
  runId?: string | null;
  attachments?: object[];
  createdBy?: string;
  creationSource?: string;
  scheduledTaskId?: string;
  senderThreadId?: string;
  freshContext?: boolean;
  context?: Object;
}

/** `packages/contracts` ChatAttachment, as the wire carries it. */
interface RawChatAttachment {
  type?: string;
  id?: string;
  name?: string;
  mimeType?: string;
  sizeBytes?: number;
}

interface RawFailureInfo {
  message?: string;
}

interface RawTurnItem {
  providerTurnId?: string;
  createdBy?: string;
  creationSource?: string;
  scheduledTaskId?: string;
  senderThreadId?: string;
  freshContext?: boolean;
  phase?: string;
  delivery?: string;
  context?: Object;
  summary?: string;
  detail?: string;
  source?: Object;
  childThreadId?: string;
  subagentId?: string;
  driver?: string;
  providerInstanceId?: string;
  model?: string | null;
  modelSelection?: RawSubagentModelSelection | null;
  progress?: string | null;
  result?: string | null;
  remoteChild?: RawSubagentRemoteChild | null;
  id?: string;
  threadId?: string;
  type?: string;
  messageId?: string;
  text?: string;
  markdown?: string;
  message?: string;
  title?: string | null;
  streaming?: boolean;
  createdAt?: string;
  updatedAt?: string;
  failure?: RawFailureInfo;
  runId?: string | null;
  status?: string;
  startedAt?: string | null;
  completedAt?: string | null;
  ordinal?: number;
  input?: Object;
  output?: Object;
  outputOmitted?: boolean;
  outputIndicatesFailure?: boolean;
  exitCode?: number;
  additions?: number;
  deletions?: number;
  fileName?: string;
  diffStr?: string;
  pattern?: string;
  patterns?: string[];
  results?: object[];
  toolName?: string | null;
  requestId?: string;
  requestKind?: string;
  prompt?: string;
  reason?: string;
  appName?: string;
  options?: RawApprovalOption[];
  questions?: RawUserInputQuestion[];
  /** user_input_request answer (UserInputAttachmentAnswerPayload), contracts orchestrationV2.ts:2183. */
  questionAnswer?: RawQuestionAnswer;
  responseMode?: string;
  nodeId?: string | null;
  attachments?: object[];
}

interface RawFileSearchResult {
  fileName?: string;
  line?: number;
  column?: number;
}

interface RawWebSearchResult {
  title?: string;
  url?: string;
  snippet?: string;
}

interface RawProjectedTurnItem {
  position?: number;
  item?: RawTurnItem;
}

interface RawRunRecord {
  id?: string;
  status?: string;
  startedAt?: string | null;
  completedAt?: string | null;
  workStartedAt?: string;
  /** The queued seat this run holds; absent for a run that already started. */
  queuePosition?: number | null;
  /** True while the queue waits for the user to resume it. */
  queueHeld?: boolean;
  /** The message that started this run; queued runs show it as their summary. */
  userMessageId?: string;
  ordinal?: number;
  requestedAt?: string;
}

/** `packages/contracts` OrchestrationV2RuntimeRequest, as the wire carries it. */
interface RawRuntimeRequest {
  id?: string;
  nodeId?: string;
  kind?: string;
  status?: string;
  responseCapability?: RawRuntimeRequestCapability;
  createdAt?: string;
  decision?: string;
  feedback?: string;
}

interface RawRuntimeRequestCapability {
  type?: string;
  supportsFeedback?: boolean;
  reason?: string;
}

/** `packages/contracts` OrchestrationV2UserInputQuestion, as the wire carries it. */
interface RawUserInputQuestion {
  id?: string;
  header?: string;
  question?: string;
  options?: RawUserInputOption[];
  multiSelect?: boolean;
  allowCustomAnswer?: boolean;
  initialAnswer?: string;
  required?: boolean;
}

/** contracts providerPolicy.ts:103-108 UserInputAttachmentAnswerPayload. */
/** contracts orchestrationV2.ts:2026-2117: the request fields a settled card shows. */
interface RawRequestItem {
  label?: string;
  reason?: string;
  url?: string;
  secretStatus?: string;
  feedbackStatus?: string;
  handoffStatus?: string;
  linkStatus?: string;
  acceptedLabel?: string;
  linkedLabel?: string;
  linkedAccess?: string;
  failure?: string | object;
}

interface RawQuestionAnswer {
  requestId?: string;
  questionTextById?: Record<string, string>;
  answers?: Record<string, Object>;
}

interface RawUserInputOption {
  label?: string;
  description?: string;
  value?: string;
  preview?: string;
}

/** `packages/contracts` ProviderApprovalOption, as the wire carries it. */
interface RawApprovalOption {
  decision?: string;
  label?: string;
  warning?: string;
}

/** `packages/contracts` OrchestrationV2PlanArtifact, as the wire carries it. */
interface RawPlanArtifact {
  id?: string;
  threadId?: string;
  runId?: string | null;
  nodeId?: string;
  kind?: string;
  status?: string;
  markdown?: string;
  steps?: RawPlanStep[];
  explanation?: string;
}

interface RawPlanStep {
  id?: string;
  text?: string;
  status?: string;
}

/** The approval and question turn items a runtime request points at. */
interface RawRequestTurnItem {
  type?: string;
  requestId?: string;
  nodeId?: string;
  requestKind?: string;
  prompt?: string;
  reason?: string;
  title?: string | null;
  appName?: string;
  command?: string;
  options?: RawApprovalOption[];
  questions?: RawUserInputQuestion[];
  responseMode?: string;
}

interface RawAppThread {
  id?: string;
  guestShare?: GuestShareStateWire | null;
  title?: string;
  status?: string;
  worktreePath?: string | null;
  branch?: string | null;
  archivedAt?: string | null;
  deletedAt?: string | null;
  modelSelection?: object | null;
  activeProviderThreadId?: string | null;
}

interface RawSubagentRemoteChild {
  environmentId?: string;
  threadId?: string;
  label?: string;
}

interface RawSubagentModelSelection {
  model?: string;
  reasoningEffort?: string;
  effort?: string;
}

interface RawSubagent {
  id?: string;
  threadId?: string;
  childThreadId?: string | null;
  runId?: string | null;
  title?: string | null;
  prompt?: string;
  status?: string;
  driver?: string;
  model?: string | null;
  modelSelection?: RawSubagentModelSelection | null;
  progress?: string | null;
  result?: string | null;
  startedAt?: string | null;
  completedAt?: string | null;
  updatedAt?: string;
  remoteChild?: RawSubagentRemoteChild | null;
}

interface RawThreadProjection {
  thread?: RawAppThread;
  subagents?: RawSubagent[];
  messages?: RawConversationMessage[];
  visibleTurnItems?: RawProjectedTurnItem[];
  turnItems?: RawTurnItem[];
  runs?: RawRunRecord[];
  runtimeRequests?: RawRuntimeRequest[];
  plans?: RawPlanArtifact[];
  checkpoints?: RawCheckpoint[];
  providerThreads?: RawProviderThread[];
  /** The queue waits for the user; the composer offers Resume instead of sending. */
  queuePaused?: boolean;
  projection?: RawThreadProjection;
  historyCursor?: string | null;
  hasMoreHistory?: boolean;
}

interface RawCheckpoint {
  id?: string;
  runId?: string | null;
  status?: string;
  capturedAt?: string;
  /** The run ordinal the checkpoint belongs to; the turn a diff counts up to. */
  appRunOrdinal?: number | null;
  ordinalWithinScope?: number;
}

interface RawThreadTranscript {
  items?: RawProjectedTurnItem[];
}

interface RawThreadStreamItem {
  kind?: string;
  sequence?: number;
  snapshotSequence?: number;
  projection?: RawThreadProjection;
  snapshot?: RawThreadProjection;
  event?: object;
  historyCursor?: string | null;
  hasMoreHistory?: boolean;
}

interface TurnItemDetailInput {
  threadId: string;
  itemId: string;
  /** The row revision the caller holds; the server ignores it, stale replies are dropped locally. */
  revision: string;
}

interface TurnItemDetailResult {
  item?: RawTurnItem | null;
}

export interface ThreadTurnItemDetailOutcome {
  /** `applied` | `missing` | `stale` | `error` | `unavailable`. */
  status: string;
  message?: string;
}

interface RawDomainEvent {
  type?: string;
  threadId?: string;
  occurredAt?: string;
  payload?: object;
}

function unwrapBatchItems(chunk: object): object[] {
  const wrapper: BatchChunkWrapper = chunk as BatchChunkWrapper;
  if (Array.isArray(wrapper.items)) {
    return wrapper.items;
  }
  return [chunk];
}

// Mirrors packages/contracts orchestrationV2 isListedThreadLineage.
function isListedShellThread(raw: RawShellThread): boolean {
  const lineage: RawThreadLineage | undefined = raw.lineage;
  if (lineage === undefined) {
    return true;
  }
  if (lineage.relationshipToParent === 'subagent') {
    return false;
  }
  if (lineage.sideChat === true || lineage.workflowStep === true) {
    return false;
  }
  return true;
}

function readShellSnapshotSequence(snapshot: RawShellSnapshot): number {
  const seq: number | undefined = snapshot.snapshotSequence;
  if (typeof seq === 'number' && !Number.isNaN(seq) && seq >= 0) {
    return seq;
  }
  return 0;
}

function isStaleShellDelta(sequence: number | undefined, snapshotSequence: number): boolean {
  if (sequence === undefined) {
    return false;
  }
  return sequence <= snapshotSequence;
}

function safeString(value: string | null | undefined): string {
  return typeof value === 'string' ? value : '';
}

function safeBool(value: boolean | undefined): boolean {
  return value === true;
}

function safeInt(value: number | null | undefined): number {
  return typeof value === 'number' ? value : 0;
}

/** iOS backgroundWorkHoldsCompletion (orchestrationV2PendingBackgroundWork.ts:102-127). */
function backgroundTasksHoldCompletion(tasks: BackgroundWorkWire[] | undefined): boolean {
  if (!Array.isArray(tasks)) {
    return false;
  }
  return tasks.some((task: BackgroundWorkWire): boolean =>
    task.awaited === true || task.kind === 'subagent' || task.kind === 'background_task');
}

function threadPullRequestStackLayerNumbers(stack: RawThreadPullRequestStack | null | undefined): number[] {
  const layers: RawThreadPullRequestStackLayer[] | undefined = stack?.layers;
  const numbers: number[] = [];
  if (Array.isArray(layers)) {
    for (let i: number = 0; i < layers.length; i++) {
      const n: number | undefined = layers[i]?.number;
      if (typeof n === 'number' && Number.isSafeInteger(n) && n > 0 && numbers.indexOf(n) < 0) {
        numbers.push(n);
      }
    }
  }
  return numbers;
}

/**
 * iOS threadPullRequestsOf (source-control-core threadPullRequests.ts:400-418): the links array, or the
 * legacy single linkedPullRequest. branchPullRequest stands in when no link is visible
 * (mobile thread-pr-presentation.ts:353-368).
 */
function threadPullRequestsJson(raw: RawShellThread): string {
  const out: ThreadPullRequestLinkView[] = [];
  const links: RawThreadPullRequestLink[] | undefined = raw.pullRequests;
  if (links !== undefined) {
    for (let i: number = 0; i < links.length; i++) {
      const link: RawThreadPullRequestLink = links[i];
      const snap: RawThreadPullRequestSnapshot | null | undefined = link.snapshot;
      out.push({
        host: safeString(link.host),
        repository: safeString(link.repository),
        number: typeof link.number === 'number' ? link.number : 0,
        url: safeString(link.url),
        source: safeString(link.source),
        state: snap !== null && snap !== undefined ? safeString(snap.state) : '',
        isDraft: snap !== null && snap !== undefined && snap.isDraft === true,
        title: snap !== null && snap !== undefined ? safeString(snap.title) : '',
        projectId: '',
        hasStack: link.stack !== undefined && link.stack !== null,
        stackId: link.stack !== undefined && link.stack !== null ? safeString(link.stack.id) : '',
        stackLayerNumbers: threadPullRequestStackLayerNumbers(link.stack),
        headBranch: snap !== null && snap !== undefined ? safeString(snap.headBranch) : '',
        baseBranch: snap !== null && snap !== undefined ? safeString(snap.baseBranch) : '',
        linkedAt: safeString(link.linkedAt),
        updatedAt: snap !== null && snap !== undefined ? safeString(snap.updatedAt) : '',
        landedAt: snap !== null && snap !== undefined
          ? (safeString(snap.mergedAt).length > 0 ? safeString(snap.mergedAt) : safeString(snap.closedAt)) : '',
        hasSnapshot: snap !== null && snap !== undefined,
      });
    }
  } else if (raw.linkedPullRequest !== undefined && raw.linkedPullRequest !== null) {
    const legacy: RawThreadLinkedPullRequest = raw.linkedPullRequest;
    out.push({
      host: '', repository: safeString(legacy.repository), number: typeof legacy.number === 'number' ? legacy.number : 0,
      url: safeString(legacy.url), source: 'manual', state: '', isDraft: false, title: '',
      projectId: safeString(legacy.projectId), hasStack: false,
      stackId: '', headBranch: '', baseBranch: '', linkedAt: '', updatedAt: '', landedAt: '', hasSnapshot: false,
    });
  }
  let visible: number = 0;
  for (let i: number = 0; i < out.length; i++) {
    if (out[i].source !== 'stack-dismissed') {
      visible++;
    }
  }
  const branch: RawThreadLinkedPullRequest | null | undefined = raw.branchPullRequest;
  if (visible === 0 && branch !== undefined && branch !== null) {
    let dismissed: boolean = false;
    for (let i: number = 0; i < out.length; i++) {
      if (out[i].source === 'stack-dismissed' && out[i].url === safeString(branch.url)) {
        dismissed = true;
      }
    }
    if (!dismissed) {
      out.push({
        host: '', repository: safeString(branch.repository), number: typeof branch.number === 'number' ? branch.number : 0,
        url: safeString(branch.url), source: 'branch', state: '', isDraft: false, title: '',
        projectId: safeString(branch.projectId), hasStack: false,
        stackId: '', headBranch: '', baseBranch: '', linkedAt: '', updatedAt: '', landedAt: '', hasSnapshot: false,
      });
    }
  }
  return out.length > 0 ? JSON.stringify(out) : '';
}

function toThreadSummary(raw: RawShellThread, projectsById: Map<string, RawShellProject>): ThreadSummary | null {
  if (typeof raw.id !== 'string' || raw.id.length === 0) {
    return null;
  }
  const title: string = typeof raw.title === 'string' && raw.title.trim().length > 0
    ? raw.title
    : 'Untitled thread';
  const updatedAt: string = safeString(raw.updatedAt);
  const status: string = typeof raw.status === 'string' && raw.status.length > 0 ? raw.status : 'idle';
  const projectId: string = safeString(raw.projectId);
  const project: RawShellProject | undefined = projectsById.get(projectId);
  const latestRunId: string = safeString(raw.latestRunId);
  const interactionMode: string = safeString(raw.interactionMode);
  // Mirrors shellRuntime: a thread that never ran has no runtime to badge on.
  const holdsCompletion: boolean = status !== 'failed' && backgroundTasksHoldCompletion(raw.pendingBackgroundTasks);
  const runtimeStatus: string = holdsCompletion ? 'idle'
    : (latestRunId.length > 0 ? safeString(raw.activityRunStatus ?? raw.status) : '');
  const latestRunStatus: string = latestRunId.length > 0
    ? (status === 'idle' ? 'completed' : status)
    : '';
  const selection: RawShellListSelection | undefined = raw.modelSelection as RawShellListSelection | undefined;
  const shellInstanceId: string = safeString(raw.providerInstanceId);
  const selectedInstanceId: string = safeString(selection?.instanceId);
  // iOS: runtime?.providerInstanceId ?? modelSelection.instanceId. Older shells may omit selection.
  const providerListInstanceId: string = (latestRunId.length > 0 || holdsCompletion) && shellInstanceId.length > 0
    ? shellInstanceId
    : (selectedInstanceId.length > 0 ? selectedInstanceId : shellInstanceId);
  const requestKind: string = raw.pendingRuntimeRequest !== null && raw.pendingRuntimeRequest !== undefined
    ? safeString(raw.pendingRuntimeRequest.kind)
    : '';
  const requestCreatedAt: string = raw.pendingRuntimeRequest !== null && raw.pendingRuntimeRequest !== undefined
    ? safeString(raw.pendingRuntimeRequest.createdAt)
    : '';
  return {
    id: raw.id,
    title: title,
    createdAt: safeString(raw.createdAt),
    updatedAt: updatedAt,
    unsettledAt: safeString(raw.unsettledAt),
    latestUserAuthoredMessageAt: safeString(raw.latestUserAuthoredMessageAt),
    status: status,
    projectId: projectId,
    projectTitle: project !== undefined ? safeString(project.title) : '',
    environmentId: project !== undefined ? safeString(project.environmentId) : '',
    environmentLabel: project !== undefined ? safeString(project.environmentLabel) : '',
    branch: safeString(raw.branch),
    worktreePath: safeString(raw.worktreePath),
    providerInstanceId: shellInstanceId,
    providerListInstanceId: providerListInstanceId,
    providerInstanceHistory: raw.providerInstanceHistory,
    pinnedAt: safeString(raw.pinnedAt),
    settledOverride: safeString(raw.settledOverride),
    settledAt: safeString(raw.settledAt),
    snoozedUntil: safeString(raw.snoozedUntil),
    snoozedAt: safeString(raw.snoozedAt),
    archivedAt: safeString(raw.archivedAt),
    lastVisitedAt: safeString(raw.lastVisitedAt),
    latestUserMessageAt: safeString(raw.latestUserMessageAt),
    lastError: safeString(raw.lastError),
    lastErrorClass: safeString(raw.lastErrorClass),
    runtimeStatus: runtimeStatus,
    blockedOnThreadWait: safeBool(raw.blockedOnThreadWait),
    pullRequestsJson: threadPullRequestsJson(raw),
    backgroundWorkHoldsCompletion: holdsCompletion,
    activeRunId: safeString(raw.activeRunId),
    latestRunId: latestRunId,
    latestRunStatus: latestRunStatus,
    latestRunRequestedAt: safeString(raw.latestRunRequestedAt),
    latestRunStartedAt: safeString(raw.latestRunStartedAt),
    latestRunCompletedAt: safeString(raw.latestRunCompletedAt),
    activityRunStartedAt: safeString(raw.activityRunStartedAt),
    pendingRuntimeRequestKind: requestKind,
    pendingRuntimeRequestCreatedAt: requestCreatedAt,
    pendingGuestMessageCount: safeInt(raw.pendingGuestMessageCount),
    interactionMode: interactionMode,
    hasActionableProposedPlan: safeBool(raw.hasActionableProposedPlan),
  };
}

/** Copies the optional command fields onto the command the server reads. */
function applyThreadCommandExtra(command: ThreadCommand, extra: ThreadCommandExtra): void {
  if (extra.reason !== undefined) {
    command.reason = extra.reason;
  }
  if (extra.snoozedUntil !== undefined) {
    command.snoozedUntil = extra.snoozedUntil;
  }
  if (extra.title !== undefined) {
    command.title = extra.title;
  }
  if (extra.regenerateTitle !== undefined) {
    command.regenerateTitle = extra.regenerateTitle;
  }
  if (extra.visitedAt !== undefined) {
    command.visitedAt = extra.visitedAt;
  }
  if (extra.opened !== undefined) {
    command.opened = extra.opened;
  }
}

function compareIsoDesc(left: string, right: string): number {
  const leftMs: number = Date.parse(left);
  const rightMs: number = Date.parse(right);
  if (!Number.isNaN(leftMs) && !Number.isNaN(rightMs)) {
    return rightMs - leftMs;
  }
  if (left === right) {
    return 0;
  }
  return right > left ? 1 : -1;
}


function readOptionalStringField(raw: Object, key: string): string {
  const record: Record<string, Object> = raw as Record<string, Object>;
  const value: Object | undefined = record[key];
  return typeof value === 'string' ? value as string : '';
}

function applyMessageAttribution(target: ThreadMessage, raw: Object): void {
  const createdBy: string = readOptionalStringField(raw, 'createdBy');
  if (createdBy.length > 0) {
    target.createdBy = createdBy;
  }
  const creationSource: string = readOptionalStringField(raw, 'creationSource');
  if (creationSource.length > 0) {
    target.creationSource = creationSource;
  }
  const scheduledTaskId: string = readOptionalStringField(raw, 'scheduledTaskId');
  if (scheduledTaskId.length > 0) {
    target.scheduledTaskId = scheduledTaskId;
  }
  const senderThreadId: string = readOptionalStringField(raw, 'senderThreadId');
  if (senderThreadId.length > 0) {
    target.senderThreadId = senderThreadId;
  }
  const inputIntent: string = readOptionalStringField(raw, 'inputIntent');
  if (inputIntent.length > 0) {
    target.inputIntent = inputIntent;
  }
  const asTurn: RawTurnItem = raw as RawTurnItem;
  const asMessage: RawConversationMessage = raw as RawConversationMessage;
  if (asTurn.freshContext === true || asMessage.freshContext === true) {
    target.freshContext = true;
  }
}

function normalizeMessageRole(raw: string | undefined): ThreadMessageRole {
  if (raw === 'user' || raw === 'assistant' || raw === 'system' || raw === 'reasoning') {
    return raw;
  }
  return 'assistant';
}

const WORK_DETAIL_MAX_LENGTH: number = 4000;

function stringifyWorkValue(value: Object | undefined): string {
  if (value === undefined || value === null) {
    return '';
  }
  if (typeof value === 'string') {
    return value.toString();
  }
  try {
    const encoded: string | undefined = JSON.stringify(value);
    return typeof encoded === 'string' ? encoded : '';
  } catch (_caught) {
    return '';
  }
}

/** History can carry megabytes of tool output; cap the copy the feed keeps. */
function capWorkDetail(text: string): string {
  if (text.length <= WORK_DETAIL_MAX_LENGTH) {
    return text;
  }
  return `${text.substring(0, WORK_DETAIL_MAX_LENGTH)}\n…`;
}

function formatFileSearchResults(rawResults: object[] | undefined): string {
  if (!Array.isArray(rawResults) || rawResults.length === 0) {
    return '';
  }
  const lines: string[] = [];
  for (let i: number = 0; i < rawResults.length && i < 100; i++) {
    const result: RawFileSearchResult = rawResults[i] as RawFileSearchResult;
    const fileName: string = typeof result.fileName === 'string' ? result.fileName : '';
    if (fileName.length === 0) {
      continue;
    }
    const line: string = typeof result.line === 'number' ? `:${result.line}` : '';
    lines.push(`${fileName}${line}`);
  }
  return capWorkDetail(lines.join('\n'));
}

function formatWebSearchResults(rawResults: object[] | undefined): string {
  if (!Array.isArray(rawResults) || rawResults.length === 0) {
    return '';
  }
  const lines: string[] = [];
  for (let i: number = 0; i < rawResults.length && i < 50; i++) {
    const result: RawWebSearchResult = rawResults[i] as RawWebSearchResult;
    const title: string = typeof result.title === 'string' ? result.title : '';
    const url: string = typeof result.url === 'string' ? result.url : '';
    const snippet: string = typeof result.snippet === 'string' ? result.snippet : '';
    const heading: string = title.length > 0 ? title : url;
    if (heading.length === 0 && snippet.length === 0) {
      continue;
    }
    let block: string = heading;
    if (title.length > 0 && url.length > 0) {
      block = `${block}\n${url}`;
    }
    if (snippet.length > 0) {
      block = block.length > 0 ? `${block}\n${snippet}` : snippet;
    }
    lines.push(block);
  }
  return capWorkDetail(lines.join('\n\n'));
}

/** Keeps only the timing a feed needs, so a long thread does not retain every run body. */
function toRunRecord(raw: RawRunRecord): RawRunRecord | null {
  const id: string = typeof raw.id === 'string' ? raw.id : '';
  if (id.length === 0) {
    return null;
  }
  const record: RawRunRecord = { id: id };
  if (typeof raw.status === 'string') {
    record.status = raw.status;
  }
  if (typeof raw.startedAt === 'string') {
    record.startedAt = raw.startedAt;
  }
  if (typeof raw.completedAt === 'string') {
    record.completedAt = raw.completedAt;
  }
  if (typeof raw.workStartedAt === 'string') {
    record.workStartedAt = raw.workStartedAt;
  }
  if (typeof raw.queuePosition === 'number') {
    record.queuePosition = raw.queuePosition;
  }
  if (raw.queueHeld === true) {
    record.queueHeld = true;
  }
  if (typeof raw.userMessageId === 'string') {
    record.userMessageId = raw.userMessageId;
  }
  if (typeof raw.ordinal === 'number') {
    record.ordinal = raw.ordinal;
  }
  if (typeof raw.requestedAt === 'string') {
    record.requestedAt = raw.requestedAt;
  }
  return record;
}

// Mirrors client-runtime threadExecution.ts: a waiting run is busy, but not interruptible.
const WORKING_RUN_STATUSES: string[] = ['preparing', 'starting', 'running', 'waiting'];
const INTERRUPTIBLE_RUN_STATUSES: string[] = ['preparing', 'starting', 'running'];

/** A run that is working, not one that waits in the queue. */
function isWorkingRunStatus(status: string): boolean {
  return WORKING_RUN_STATUSES.indexOf(status) >= 0;
}

/** The run a Stop may target; a queued seat never is one, and neither is a waiting run. */
function isInterruptibleRunStatus(status: string): boolean {
  return INTERRUPTIBLE_RUN_STATUSES.indexOf(status) >= 0;
}

/** A queued seat is not a working status; the queue bar shows it while the feed stays idle. */
function normalizeThreadDisplayStatus(status: string): string {
  return status === 'queued' ? 'idle' : status;
}

/** The highest-ordinal run among `statuses`; a row without an id never wins. */
function latestRunWithStatus(runs: RawRunRecord[], statuses: string[]): RawRunRecord | null {
  let target: RawRunRecord | null = null;
  let targetOrdinal: number = -1;
  for (let i: number = 0; i < runs.length; i++) {
    const run: RawRunRecord = runs[i];
    const id: string = typeof run.id === 'string' ? run.id : '';
    if (id.length === 0 || typeof run.status !== 'string' || statuses.indexOf(run.status) < 0) {
      continue;
    }
    const ordinal: number = typeof run.ordinal === 'number' ? run.ordinal : i;
    if (target === null || ordinal >= targetOrdinal) {
      target = run;
      targetOrdinal = ordinal;
    }
  }
  return target;
}

/**
 * The run a Stop targets: the highest-ordinal interruptible run. A queued seat waits
 * its turn and never takes the running run's Stop, so Stop cannot interrupt it.
 */
function pickStopTargetRun(runs: RawRunRecord[]): RawRunRecord | null {
  return latestRunWithStatus(runs, INTERRUPTIBLE_RUN_STATUSES);
}

/** Reads the wire's ChatAttachment list; a malformed row is dropped, never invented. */
function toThreadAttachments(raw: object[] | undefined): ThreadAttachment[] {
  const out: ThreadAttachment[] = [];
  if (raw === undefined || raw.length === 0) {
    return out;
  }
  for (let i: number = 0; i < raw.length; i++) {
    const item: RawChatAttachment = raw[i] as RawChatAttachment;
    const name: string = typeof item.name === 'string' ? item.name.trim() : '';
    if (name.length === 0) {
      continue;
    }
    out.push({
      type: typeof item.type === 'string' && item.type.length > 0 ? item.type : 'file',
      id: typeof item.id === 'string' ? item.id : name,
      name: name,
      mimeType: typeof item.mimeType === 'string' ? item.mimeType : '',
      sizeBytes: typeof item.sizeBytes === 'number' ? item.sizeBytes : 0,
    });
  }
  return out;
}

function isActiveTurnItemStatus(status: string): boolean {
  return status === 'pending' || status === 'running' || status === 'waiting';
}

/** Copies the official run stamps onto a row; missing fields stay missing. */
function attachRunInfo(message: ThreadMessage, runMap: Map<string, RawRunRecord>): void {
  const runId: string = message.runId !== undefined ? message.runId : '';
  if (runId.length === 0) {
    return;
  }
  const run: RawRunRecord | undefined = runMap.get(runId);
  if (run === undefined) {
    return;
  }
  let startedAt: string = '';
  if (typeof run.workStartedAt === 'string' && run.workStartedAt.length > 0) {
    startedAt = run.workStartedAt;
  } else if (typeof run.startedAt === 'string') {
    startedAt = run.startedAt;
  }
  if (startedAt.length > 0) {
    message.runStartedAt = startedAt;
  }
  if (typeof run.completedAt === 'string' && run.completedAt.length > 0) {
    message.runCompletedAt = run.completedAt;
  }
  if (typeof run.status === 'string' && run.status.length > 0) {
    message.runStatus = run.status;
  }
}

function isLiveTurnItemStatus(status: string): boolean {
  return status === 'idle' || status === 'pending' || status === 'running' || status === 'waiting';
}

/** Mirrors client-runtime turnItemDetailRevision: every live item shares one revision. */
function rawTurnItemDetailRevision(item: RawTurnItem): string {
  const status: string = typeof item.status === 'string' ? item.status : '';
  if (isLiveTurnItemStatus(status)) {
    return 'live';
  }
  return typeof item.updatedAt === 'string' && item.updatedAt.length > 0 ? item.updatedAt : 'unknown';
}

function messageDetailRevision(message: ThreadMessage): string {
  const status: string = message.status !== undefined ? message.status : '';
  if (isLiveTurnItemStatus(status)) {
    return 'live';
  }
  return message.updatedAt !== undefined && message.updatedAt.length > 0 ? message.updatedAt : 'unknown';
}

/**
 * A reply may only replace a row that has not moved past it: a settled row never
 * accepts a live reply, and an older timestamp never overwrites a newer one.
 */
function isStaleTurnItemDetail(item: RawTurnItem, current: ThreadMessage): boolean {
  const responseRevision: string = rawTurnItemDetailRevision(item);
  const currentRevision: string = messageDetailRevision(current);
  if (responseRevision === currentRevision) {
    return false;
  }
  if (currentRevision === 'live') {
    return false;
  }
  if (responseRevision === 'live') {
    return true;
  }
  if (currentRevision === 'unknown') {
    return false;
  }
  if (responseRevision === 'unknown') {
    return true;
  }
  const responseMs: number = Date.parse(responseRevision);
  const currentMs: number = Date.parse(currentRevision);
  if (Number.isNaN(responseMs) || Number.isNaN(currentMs)) {
    return true;
  }
  return responseMs < currentMs;
}

/** Explicitly typed wire outcomes keep ArkTS from rejecting bare literals. */
function detailOutcome(status: string): ThreadTurnItemDetailOutcome {
  const outcome: ThreadTurnItemDetailOutcome = { status: status };
  return outcome;
}

function detailErrorOutcome(message: string): ThreadTurnItemDetailOutcome {
  const outcome: ThreadTurnItemDetailOutcome = { status: 'error', message: message };
  return outcome;
}


/** user_message.context.records, kept only when the wire sent a list. */
function readContextRecords(context: Object | undefined): object[] {
  const record: Record<string, Object> | undefined = asRecord(context);
  if (record === undefined) {
    return [];
  }
  const records: Object | undefined = record['records'];
  if (records === undefined || !Array.isArray(records)) {
    return [];
  }
  return records as object[];
}

function asRecord(value: Object | undefined): Record<string, Object> | undefined {
  if (value === undefined || value === null || typeof value !== 'object' || Array.isArray(value)) {
    return undefined;
  }
  return value as Record<string, Object>;
}

/** shared resolveT3McpToolId reduced to one tool, plus OpenCode's execute code mode. */
function isT3ToolName(toolName: string, tool: string): boolean {
  if (toolName === 'execute') {
    return true;
  }
  const label: string = toolName.replace(/\s+(?:complete|completed)\s*$/i, '').trim().toLowerCase();
  if (label === tool) {
    return true;
  }
  const mcp: RegExpExecArray | null = /^mcp__(.+?)__(.+)$/.exec(label);
  if (mcp !== null) {
    const server: string = mcp[1];
    return (server === 't3-code' || server === 't3_code' || server === 't3code') && mcp[2] === tool;
  }
  const ns: RegExpExecArray | null = /^(?:t3[-_]code[-_]direct|t3-code|t3_code|t3code)(?:[.:/]|\s*·\s*)(.+)$/.exec(label);
  return ns !== null && ns[1] === tool;
}

interface ToolResultRead {
  found: boolean;
  failed: boolean;
  data?: Object;
}

/** Unwraps the MCP result envelope the way shared readResult does. */
function readToolResultData(value: Object | undefined, depth: number): ToolResultRead {
  const miss: ToolResultRead = { found: false, failed: false };
  if (depth > 4 || value === undefined || value === null) {
    return miss;
  }
  if (typeof value === 'string') {
    try {
      return readToolResultData(JSON.parse(value) as Object, depth + 1);
    } catch (_caught) {
      return miss;
    }
  }
  if (Array.isArray(value)) {
    let found: boolean = false;
    let failed: boolean = false;
    let data: Object | undefined = undefined;
    const blocks: Object[] = value as Object[];
    for (let i: number = 0; i < blocks.length; i++) {
      const block: Record<string, Object> | undefined = asRecord(blocks[i]);
      let text: Object | undefined = block !== undefined ? block['text'] : undefined;
      const textRecord: Record<string, Object> | undefined = asRecord(text);
      if (textRecord !== undefined && textRecord['text'] !== undefined) {
        text = textRecord['text'];
      }
      const nested: ToolResultRead = readToolResultData(text, depth + 1);
      if (!found && nested.found) {
        found = true;
        data = nested.data;
      }
      failed = failed || nested.failed;
    }
    const result: ToolResultRead = { found: found, failed: failed };
    if (data !== undefined) {
      result.data = data;
    }
    return result;
  }
  const record: Record<string, Object> | undefined = asRecord(value);
  if (record === undefined) {
    return miss;
  }
  const err: Object | undefined = record['error'];
  const failed: boolean = record['isError'] === true || record['is_error'] === true ||
    record['_tag'] === 'OrchestratorMcpFailure' || (err !== undefined && err !== null);
  let content: Object | undefined = record['structuredContent'];
  if (content === undefined) {
    content = record['content'];
  }
  if (content === undefined && typeof record['output'] === 'string') {
    const out: string = record['output'] as string;
    const marker: number = out.indexOf('\nCommand output:\n');
    if (marker >= 0) {
      content = out.substring(marker + '\nCommand output:\n'.length);
    }
  }
  if (content !== undefined) {
    const nested: ToolResultRead = readToolResultData(content, depth + 1);
    const result: ToolResultRead = { found: nested.found, failed: failed || nested.failed };
    if (nested.data !== undefined) {
      result.data = nested.data;
    }
    return result;
  }
  return { found: true, failed: failed, data: value };
}

/** shared sentMessageFromToolItem: the text a completed send_to_user showed the user. */
function sentMessageFromTool(toolName: string, output: Object | undefined): string {
  if (!isT3ToolName(toolName, 'send_to_user')) {
    return '';
  }
  const read: ToolResultRead = readToolResultData(output, 0);
  if (read.failed || !read.found) {
    return '';
  }
  const data: Record<string, Object> | undefined = asRecord(read.data);
  const sent: Object | undefined = data !== undefined ? data['sentMessage'] : undefined;
  if (typeof sent !== 'string' || sent.trim().length === 0 || sent.length > 4000) {
    return '';
  }
  return sent;
}

/**
 * iOS getQuestionAnswerText / QuestionAnswerHistory (client-runtime work-log/userInput.ts:22-40):
 * each question with its answer; an option value shows as its label.
 */
function questionAnswerText(value: Object | undefined, question: RawUserInputQuestion | undefined): string {
  if (value === undefined || value === null) {
    return '';
  }
  if (typeof value === 'string') {
    const options: RawUserInputOption[] = question !== undefined && question.options !== undefined ? question.options : [];
    for (let i: number = 0; i < options.length; i++) {
      if (options[i].value === value && typeof options[i].label === 'string') {
        return options[i].label as string;
      }
    }
    return value as string;
  }
  if (Array.isArray(value)) {
    const parts: string[] = [];
    const list: Object[] = value as Object[];
    for (let i: number = 0; i < list.length; i++) {
      const text: string = questionAnswerText(list[i], question);
      if (text.length > 0) {
        parts.push(text);
      }
    }
    return parts.join(', ');
  }
  const nested: Record<string, Object> = value as Record<string, Object>;
  return questionAnswerText(nested['answers'], question);
}

/** iOS getQuestionAnswerPreview (client-runtime work-log/userInput.ts:49-72), answers part. */
function questionAnswerPreview(rawItem: RawTurnItem): string {
  const answer: RawQuestionAnswer | undefined = rawItem.questionAnswer;
  const answers: Record<string, Object> | undefined = answer !== undefined ? answer.answers : undefined;
  if (answers === undefined) {
    return '';
  }
  const questions: RawUserInputQuestion[] = rawItem.questions !== undefined ? rawItem.questions : [];
  const parts: string[] = [];
  const keys: string[] = Object.keys(answers);
  for (let i: number = 0; i < keys.length; i++) {
    let question: RawUserInputQuestion | undefined = undefined;
    for (let q: number = 0; q < questions.length; q++) {
      if (questions[q].id === keys[i]) {
        question = questions[q];
      }
    }
    const text: string = questionAnswerText(answers[keys[i]], question);
    if (text.length > 0) {
      parts.push(text);
    }
  }
  return parts.join(' · ').replace(/\s+/g, ' ').trim();
}

function questionAnswerDetail(rawItem: RawTurnItem): string {
  const answer: RawQuestionAnswer | undefined = rawItem.questionAnswer;
  const questions: RawUserInputQuestion[] = rawItem.questions !== undefined ? rawItem.questions : [];
  const lines: string[] = [];
  for (let i: number = 0; i < questions.length; i++) {
    const q: RawUserInputQuestion = questions[i];
    const id: string = typeof q.id === 'string' ? q.id : '';
    const text: string = typeof q.question === 'string' ? q.question : '';
    const answers: Record<string, Object> | undefined = answer !== undefined ? answer.answers : undefined;
    const reply: string = answers !== undefined && id.length > 0 ? questionAnswerText(answers[id], q) : '';
    if (text.length > 0) {
      lines.push(reply.length > 0 ? text + '\n' + reply : text);
    }
  }
  return lines.join('\n\n');
}

function createWorkMessage(
  rawItem: RawTurnItem,
  itemType: string,
  text: string,
  createdAt: string,
  updatedAt: string,
  detail: string,
): ThreadMessage {
  const status: string = typeof rawItem.status === 'string' ? rawItem.status : '';
  const message: ThreadMessage = {
    id: typeof rawItem.id === 'string' ? rawItem.id : '',
    role: 'work',
    text: text,
    createdAt: createdAt,
    updatedAt: updatedAt,
    pending: rawItem.streaming === true || isActiveTurnItemStatus(status),
    itemType: itemType,
  };
  if (status.length > 0) {
    message.status = status;
  }
  if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
    message.runId = rawItem.runId;
  }
  if (typeof rawItem.threadId === 'string' && rawItem.threadId.length > 0) {
    message.sourceThreadId = rawItem.threadId;
  }
  if (detail.length > 0) {
    message.detail = detail;
  }
  if (rawItem.outputOmitted === true && detail.length === 0) {
    message.detailOmitted = true;
  }
  return message;
}

function extractTurnItemAsMessage(
  rawItem: RawTurnItem,
  fallbackCreatedAt: string,
  messageTextById: Map<string, string>,
  runMap: Map<string, RawRunRecord>,
): ThreadMessage | null {
  const itemType: string = typeof rawItem.type === 'string' ? rawItem.type : '';
  const createdAt: string = typeof rawItem.createdAt === 'string'
    ? rawItem.createdAt
    : (typeof rawItem.startedAt === 'string'
      ? rawItem.startedAt
      : (typeof rawItem.updatedAt === 'string' ? rawItem.updatedAt : fallbackCreatedAt));
  const updatedAt: string = typeof rawItem.updatedAt === 'string' ? rawItem.updatedAt : createdAt;
  if (itemType === 'user_message') {
    const id: string = typeof rawItem.messageId === 'string' && rawItem.messageId.length > 0
      ? rawItem.messageId
      : (typeof rawItem.id === 'string' ? rawItem.id : '');
    if (id.length === 0) {
      return null;
    }
    const text: string = typeof rawItem.text === 'string' && rawItem.text.length > 0
      ? rawItem.text
      : (messageTextById.get(id) ?? '');
    const message: ThreadMessage = {
      id: id,
      role: 'user',
      text: text,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: false,
    };
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      message.runId = rawItem.runId;
    }
    if (rawItem.freshContext === true) {
      message.freshContext = true;
    }
    if (rawItem.status === 'pending') {
      message.steerUnread = true;
    }
    applyMessageAttribution(message, rawItem);
    const attachments: ThreadAttachment[] = toThreadAttachments(rawItem.attachments);
    if (attachments.length > 0) {
      message.attachments = attachments;
    }
    const contextRecords: object[] = readContextRecords(rawItem.context);
    if (contextRecords.length > 0) {
      message.contextRecords = contextRecords;
    }
    return message;
  }
  if (itemType === 'assistant_message') {
    const id: string = typeof rawItem.messageId === 'string' && rawItem.messageId.length > 0
      ? rawItem.messageId
      : (typeof rawItem.id === 'string' ? rawItem.id : '');
    if (id.length === 0) {
      return null;
    }
    const text: string = typeof rawItem.text === 'string' && rawItem.text.length > 0
      ? rawItem.text
      : (messageTextById.get(id) ?? '');
    const message: ThreadMessage = {
      id: id,
      role: 'assistant',
      text: text,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: rawItem.streaming === true,
    };
    // Branch from here forks this row's run, so the run id must survive the projection.
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      message.runId = rawItem.runId;
    }
    if (typeof rawItem.phase === 'string' && rawItem.phase.length > 0) {
      message.phase = rawItem.phase;
    }
    if (typeof rawItem.delivery === 'string' && rawItem.delivery.length > 0) {
      message.delivery = rawItem.delivery;
    }
    // contracts orchestrationV2.ts:2153; iOS MessageAttachmentList (ThreadFeed.tsx:2870-2875).
    const assistantAttachments: ThreadAttachment[] = toThreadAttachments(rawItem.attachments);
    if (assistantAttachments.length > 0) {
      message.attachments = assistantAttachments;
    }
    return message;
  }
  if (itemType === 'proposed_plan') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    const markdown: string = typeof rawItem.markdown === 'string' ? rawItem.markdown : '';
    if (id.length === 0 || markdown.length === 0) {
      return null;
    }
    // iOS: a prominent row rendered as ProposedPlanCard (threadFeed.ts:518-528; thread-work-log.tsx:547-557).
    const plan: ThreadMessage = {
      id: id,
      role: 'assistant',
      text: markdown,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: rawItem.streaming === true,
      itemType: 'proposed_plan',
    };
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      plan.runId = rawItem.runId;
    }
    return plan;
  }
  if (itemType === 'error') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    const detail: string = rawItem.failure !== undefined && typeof rawItem.failure.message === 'string'
      ? rawItem.failure.message
      : '';
    if (id.length === 0 || detail.length === 0) {
      return null;
    }
    return { id: id, role: 'system', text: `Error: ${detail}`, createdAt: createdAt, updatedAt: updatedAt, pending: false };
  }
  if (itemType === 'system_notice') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    const detail: string = typeof rawItem.message === 'string' ? rawItem.message : '';
    if (id.length === 0 || detail.length === 0) {
      return null;
    }
    const noticeMsg: ThreadMessage = {
      id: id, role: 'system', text: detail, createdAt: createdAt, updatedAt: updatedAt, pending: false,
    };
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      noticeMsg.runId = rawItem.runId;
    }
    return noticeMsg;
  }
  if (itemType === 'compaction') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const status: string = typeof rawItem.status === 'string' ? rawItem.status : '';
    const label: string = status === 'failed' ? 'Context compaction failed' : 'Context compacted';
    const compMsg: ThreadMessage = {
      id: id, role: 'system', text: label, createdAt: createdAt, updatedAt: updatedAt, pending: false,
    };
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      compMsg.runId = rawItem.runId;
    }
    return compMsg;
  }
  if (itemType === 'run_interrupt_result') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const intMsg: ThreadMessage = {
      id: id, role: 'system', text: 'Turn interrupted', createdAt: createdAt, updatedAt: updatedAt, pending: false,
    };
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      intMsg.runId = rawItem.runId;
    }
    return intMsg;
  }

  if (itemType === 'subagent') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const title: string = typeof rawItem.title === 'string' && rawItem.title.trim().length > 0
      ? rawItem.title.trim()
      : (typeof rawItem.prompt === 'string' && rawItem.prompt.trim().length > 0
        ? rawItem.prompt.trim().split(/\r?\n/)[0].slice(0, 80)
        : (typeof rawItem.text === 'string' && rawItem.text.trim().length > 0 ? rawItem.text.trim() : 'Subagent'));
    const status: string = typeof rawItem.status === 'string' ? rawItem.status : '';
    const message: ThreadMessage = {
      id: id,
      role: 'system',
      text: title,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: isActiveTurnItemStatus(status),
      itemType: 'subagent',
      subagentTitle: title,
      subagentStatus: status,
    };
    if (typeof rawItem.providerTurnId === 'string' && rawItem.providerTurnId.length > 0) {
      message.providerTurnId = rawItem.providerTurnId;
    }
    if (typeof rawItem.subagentId === 'string' && rawItem.subagentId.length > 0) {
      message.subagentId = rawItem.subagentId;
    }
    if (typeof rawItem.driver === 'string' && rawItem.driver.length > 0) {
      message.subagentDriver = rawItem.driver;
    }
    if (typeof rawItem.model === 'string' && rawItem.model.length > 0) {
      message.subagentModel = rawItem.model;
    } else if (rawItem.modelSelection !== undefined && rawItem.modelSelection !== null &&
      typeof rawItem.modelSelection.model === 'string' && rawItem.modelSelection.model.length > 0) {
      message.subagentModel = rawItem.modelSelection.model;
    }
    if (rawItem.modelSelection !== undefined && rawItem.modelSelection !== null) {
      const eff: string = typeof rawItem.modelSelection.reasoningEffort === 'string'
        ? rawItem.modelSelection.reasoningEffort
        : (typeof rawItem.modelSelection.effort === 'string' ? rawItem.modelSelection.effort : '');
      if (eff.length > 0) {
        message.subagentEffort = eff;
      }
    }
    const detailText: string = typeof rawItem.result === 'string' && rawItem.result.trim().length > 0
      ? rawItem.result.trim()
      : (typeof rawItem.progress === 'string' && rawItem.progress.trim().length > 0 ? rawItem.progress.trim() : '');
    if (detailText.length > 0) {
      message.subagentDetail = detailText;
    }
    if (typeof rawItem.startedAt === 'string' && rawItem.startedAt.length > 0) {
      message.subagentStartedAt = rawItem.startedAt;
    }
    if (typeof rawItem.completedAt === 'string' && rawItem.completedAt.length > 0) {
      message.subagentCompletedAt = rawItem.completedAt;
    }
    if (rawItem.remoteChild !== undefined && rawItem.remoteChild !== null &&
      typeof rawItem.remoteChild.label === 'string' && rawItem.remoteChild.label.length > 0) {
      message.subagentRunsOn = rawItem.remoteChild.label;
    }
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      message.runId = rawItem.runId;
    }
    if (typeof rawItem.childThreadId === 'string' && rawItem.childThreadId.length > 0) {
      message.senderThreadId = rawItem.childThreadId;
    } else if (rawItem.remoteChild !== undefined && rawItem.remoteChild !== null &&
      typeof rawItem.remoteChild.threadId === 'string' && rawItem.remoteChild.threadId.length > 0) {
      message.senderThreadId = rawItem.remoteChild.threadId;
    }
    if (typeof rawItem.threadId === 'string' && rawItem.threadId.length > 0) {
      message.sourceThreadId = rawItem.threadId;
    }
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'approval_request' || itemType === 'user_input_request') {
    // iOS: tool-like work rows "Approval requested" / "Input requested" (threadFeed.ts:505-515, 709-712);
    // approval detail is the prompt (threadFeed.ts:893-899).
    if (typeof rawItem.id !== 'string' || rawItem.id.length === 0) {
      return null;
    }
    const isApproval: boolean = itemType === 'approval_request';
    const detail: string = isApproval
      ? (typeof rawItem.prompt === 'string' ? rawItem.prompt : '')
      : questionAnswerDetail(rawItem);
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      itemType,
      isApproval ? 'Approval requested' : 'Input requested',
      createdAt,
      updatedAt,
      detail,
    );
    if (isApproval && typeof rawItem.requestKind === 'string') {
      message.requestKind = rawItem.requestKind;
    }
    if (!isApproval && rawItem.questionAnswer !== undefined) {
      message.questionAnswered = true;
      message.pending = false;
      const answerRequestId: string | undefined = rawItem.questionAnswer.requestId;
      if (typeof answerRequestId === 'string' && answerRequestId.length > 0) {
        message.answerRequestId = answerRequestId;
      }
      message.answerPreview = questionAnswerPreview(rawItem);
    }
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'secret_request' || itemType === 'feedback_request' || itemType === 'handoff_request' ||
    itemType === 'link_request') {
    // iOS prominent request cards (threadFeed.ts:518-528; ThreadFeed.tsx:2357-2395).
    if (typeof rawItem.id !== 'string' || rawItem.id.length === 0) {
      return null;
    }
    const req: RawRequestItem = (rawItem as object) as RawRequestItem;
    const status: string = itemType === 'secret_request' ? (req.secretStatus ?? '')
      : itemType === 'feedback_request' ? (req.feedbackStatus ?? '')
      : itemType === 'handoff_request' ? (req.handoffStatus ?? '') : (req.linkStatus ?? '');
    const label: string = itemType === 'secret_request' ? (req.label ?? '')
      : itemType === 'handoff_request' ? (req.acceptedLabel ?? '')
      : itemType === 'link_request' ? (req.linkedLabel ?? '') : '';
    const message: ThreadMessage = createWorkMessage(rawItem, itemType, itemType, createdAt, updatedAt, '');
    message.pending = false;
    message.requestStatus = status;
    message.requestLabel = label;
    message.requestReason = typeof req.reason === 'string' ? req.reason : '';
    message.requestUrl = typeof req.url === 'string' ? req.url : '';
    message.requestAccess = typeof req.linkedAccess === 'string' ? req.linkedAccess : '';
    message.requestFailure = typeof req.failure === 'string' ? req.failure : '';
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'reasoning') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    // Prefer item text; fall back to conversation message map (same as assistant).
    // Keep streaming/active shells even when text is still empty so Thinking chrome shows.
    let text: string = typeof rawItem.text === 'string' ? rawItem.text : '';
    if (text.length === 0) {
      text = messageTextById.get(id) ?? '';
    }
    const status: string = typeof rawItem.status === 'string' ? rawItem.status : '';
    const pending: boolean = rawItem.streaming === true || isActiveTurnItemStatus(status);
    if (text.length === 0 && !pending) {
      return null;
    }
    const message: ThreadMessage = {
      id: id,
      role: 'reasoning',
      text: text,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: pending,
      itemType: 'reasoning',
    };
    if (status.length > 0) {
      message.status = status;
    }
    if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
      message.runId = rawItem.runId;
    }
    if (typeof rawItem.threadId === 'string' && rawItem.threadId.length > 0) {
      message.sourceThreadId = rawItem.threadId;
    }
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'command_execution') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const input: string = stringifyWorkValue(rawItem.input);
    const text: string = input.length > 0
      ? input
      : (typeof rawItem.title === 'string' ? rawItem.title : '');
    const output: string = stringifyWorkValue(rawItem.output);
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      'command_execution',
      text,
      createdAt,
      updatedAt,
      capWorkDetail(output),
    );
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'dynamic_tool') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const toolName: string = typeof rawItem.toolName === 'string' && rawItem.toolName.length > 0
      ? rawItem.toolName
      : (typeof rawItem.title === 'string' ? rawItem.title : '');
    const sentText: string = rawItem.status === 'completed' ? sentMessageFromTool(toolName, rawItem.output) : '';
    if (sentText.length > 0) {
      // iOS renders a completed send_to_user as the agent's own reply (sent-message entry).
      const sentMsg: ThreadMessage = {
        id: id,
        role: 'assistant',
        text: sentText,
        createdAt: createdAt,
        updatedAt: updatedAt,
        pending: false,
        itemType: 'sent-message',
      };
      if (typeof rawItem.runId === 'string' && rawItem.runId.length > 0) {
        sentMsg.runId = rawItem.runId;
      }
      attachRunInfo(sentMsg, runMap);
      return sentMsg;
    }
    if (toolName === 'view_image' && rawItem.input !== undefined && rawItem.input !== null && typeof rawItem.input === 'object') {
      const inputObj: Record<string, Object> = rawItem.input as Record<string, Object>;
      const imgPath: Object | undefined = inputObj['path'];
      if (typeof imgPath === 'string' && imgPath.trim().length > 0) {
        const imgMsg: ThreadMessage = createWorkMessage(
          rawItem,
          'viewed_image',
          imgPath.trim(),
          createdAt,
          updatedAt,
          '',
        );
        attachRunInfo(imgMsg, runMap);
        return imgMsg;
      }
    }
    const inputText: string = stringifyWorkValue(rawItem.input);
    const outputText: string = stringifyWorkValue(rawItem.output);
    let detail: string = '';
    if (inputText.length > 0 && outputText.length > 0) {
      detail = `${inputText}\n\n${outputText}`;
    } else {
      detail = inputText.length > 0 ? inputText : outputText;
    }
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      'dynamic_tool',
      toolName,
      createdAt,
      updatedAt,
      capWorkDetail(detail),
    );
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'file_change') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const fileName: string = typeof rawItem.fileName === 'string' ? rawItem.fileName : '';
    const diff: string = typeof rawItem.diffStr === 'string' ? rawItem.diffStr : '';
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      'file_change',
      fileName,
      createdAt,
      updatedAt,
      capWorkDetail(diff),
    );
    if (typeof rawItem.additions === 'number') {
      message.additions = rawItem.additions;
    }
    if (typeof rawItem.deletions === 'number') {
      message.deletions = rawItem.deletions;
    }
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'file_search') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    const pattern: string = typeof rawItem.pattern === 'string' ? rawItem.pattern : '';
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      'file_search',
      pattern,
      createdAt,
      updatedAt,
      formatFileSearchResults(rawItem.results),
    );
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'web_search') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    if (id.length === 0) {
      return null;
    }
    let query: string = '';
    if (Array.isArray(rawItem.patterns)) {
      const patterns: string[] = rawItem.patterns;
      const parts: string[] = [];
      for (let i: number = 0; i < patterns.length; i++) {
        if (typeof patterns[i] === 'string' && patterns[i].length > 0) {
          parts.push(patterns[i]);
        }
      }
      query = parts.join(' · ');
    }
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      'web_search',
      query,
      createdAt,
      updatedAt,
      formatWebSearchResults(rawItem.results),
    );
    attachRunInfo(message, runMap);
    return message;
  }
  if (itemType === 'notification') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    const summary: string = typeof rawItem.summary === 'string' ? rawItem.summary.trim() : '';
    if (id.length === 0 || summary.length === 0) {
      return null;
    }
    const message: ThreadMessage = createWorkMessage(
      rawItem,
      'notification',
      summary,
      createdAt,
      updatedAt,
      typeof rawItem.detail === 'string' ? rawItem.detail.trim() : '',
    );
    message.pending = false;
    const source: Record<string, Object> | undefined = asRecord(rawItem.source);
    if (source !== undefined && typeof source['kind'] === 'string') {
      message.notificationSource = source['kind'] as string;
      const child: Object | undefined = source['childThreadId'];
      if ((source['kind'] === 'subagent' || source['kind'] === 'delegated_task') &&
        typeof child === 'string' && child.length > 0) {
        message.notificationChildThreadId = child;
      }
    }
    attachRunInfo(message, runMap);
    return message;
  }
  return null;
}

function toProviderOptionSelections(
  rawOptions: RawProviderOptionSelection[] | undefined,
): ProviderOptionSelection[] | undefined {
  if (!Array.isArray(rawOptions) || rawOptions.length === 0) {
    return undefined;
  }
  const out: ProviderOptionSelection[] = [];
  for (let i: number = 0; i < rawOptions.length; i++) {
    const item: RawProviderOptionSelection = rawOptions[i];
    if (item === undefined || item === null) {
      continue;
    }
    const id: string = typeof item.id === 'string' ? item.id.trim() : '';
    if (id.length === 0) {
      continue;
    }
    if (typeof item.value === 'boolean') {
      out.push({ id: id, value: item.value });
      continue;
    }
    if (typeof item.value === 'string') {
      out.push({ id: id, value: item.value });
    }
  }
  return out.length > 0 ? out : undefined;
}

function toModelSelection(raw: object | null | undefined): ModelSelection | null {
  if (raw === undefined || raw === null) {
    return null;
  }
  const wire: RawModelSelection = raw as RawModelSelection;
  const instanceIdSource: string = typeof wire.instanceId === 'string'
    ? wire.instanceId
    : (typeof wire.provider === 'string' ? wire.provider : '');
  const instanceId: string = instanceIdSource.trim();
  const model: string = typeof wire.model === 'string' ? wire.model.trim() : '';
  if (instanceId.length === 0 || model.length === 0) {
    return null;
  }
  const options: ProviderOptionSelection[] | undefined = toProviderOptionSelections(wire.options);
  if (options !== undefined) {
    return { instanceId: instanceId, model: model, options: options };
  }
  return { instanceId: instanceId, model: model };
}

/** iOS deriveReportedModelSelection: active provider thread's nativeMetadata.modelSelection. */
function deriveReportedModelSelection(
  projection: RawThreadProjection,
): ModelSelection | null {
  const thread: RawAppThread | undefined = projection.thread;
  if (thread === undefined || thread === null) {
    return null;
  }
  const activeId: string = typeof thread.activeProviderThreadId === 'string'
    ? thread.activeProviderThreadId.trim()
    : '';
  const threadSelection: ModelSelection | null = toModelSelection(thread.modelSelection);
  const instanceId: string = threadSelection !== null ? threadSelection.instanceId : '';
  if (activeId.length === 0 || instanceId.length === 0) {
    return null;
  }
  if (!Array.isArray(projection.providerThreads)) {
    return null;
  }
  for (let i: number = 0; i < projection.providerThreads.length; i++) {
    const candidate: RawProviderThread = projection.providerThreads[i];
    if (candidate === undefined || candidate === null) {
      continue;
    }
    const id: string = typeof candidate.id === 'string' ? candidate.id.trim() : '';
    const providerInstanceId: string = typeof candidate.providerInstanceId === 'string'
      ? candidate.providerInstanceId.trim()
      : '';
    if (id !== activeId || providerInstanceId !== instanceId) {
      continue;
    }
    const meta: RawProviderThreadNativeMetadata | null | undefined = candidate.nativeMetadata;
    if (meta === undefined || meta === null) {
      return null;
    }
    return toModelSelection(meta.modelSelection);
  }
  return null;
}

function normalizeThreadEnvMode(raw: string | null | undefined): string {
  if (typeof raw !== 'string') {
    return '';
  }
  const trimmed: string = raw.trim();
  return trimmed === 'local' || trimmed === 'worktree' ? trimmed : '';
}

function parseProjectScripts(rawScripts: RawProjectScript[] | undefined): ProjectScriptSummary[] {
  if (!Array.isArray(rawScripts)) {
    return [];
  }
  const out: ProjectScriptSummary[] = [];
  for (let i: number = 0; i < rawScripts.length; i++) {
    const item: RawProjectScript | undefined = rawScripts[i];
    if (item === undefined || item === null || typeof item !== 'object') {
      continue;
    }
    const id: string = typeof item.id === 'string' ? item.id.trim() : '';
    const name: string = typeof item.name === 'string' ? item.name.trim() : '';
    const command: string = typeof item.command === 'string' ? item.command.trim() : '';
    if (id.length === 0 || name.length === 0 || command.length === 0) {
      continue;
    }
    const icon: string = typeof item.icon === 'string' && item.icon.trim().length > 0
      ? item.icon.trim()
      : 'play';
    out.push({
      id: id,
      name: name,
      command: command,
      icon: icon,
      runOnWorktreeCreate: item.runOnWorktreeCreate === true,
      runOnSettle: item.runOnSettle === true,
    });
  }
  return out;
}

/** Mirrors packages/shared/src/projectScripts.ts `resolveProjectScripts`. */
function resolveProjectScripts(
  settings: RawServerSettingsEntry | undefined,
  projectId: string,
  projectScripts: ProjectScriptSummary[],
): ProjectScriptSummary[] {
  if (settings !== undefined) {
    if (settings.projectSettingsOverrides !== undefined && projectId.length > 0) {
      const override: RawProjectOverrideEntry | undefined = settings.projectSettingsOverrides[projectId];
      if (override !== undefined && override.defaultProjectScripts !== undefined) {
        return parseProjectScripts(override.defaultProjectScripts);
      }
    }
    if (settings.projectSettingsFolded === true) {
      return parseProjectScripts(settings.defaultProjectScripts);
    }
    if (settings.projectScriptOverrides !== undefined && projectId.length > 0) {
      const legacy: RawProjectScript[] | null | undefined = settings.projectScriptOverrides[projectId];
      if (legacy === null) {
        return parseProjectScripts(settings.defaultProjectScripts);
      }
      if (legacy !== undefined) {
        return parseProjectScripts(legacy);
      }
    }
  }
  if (projectScripts.length > 0) {
    return projectScripts.slice();
  }
  return parseProjectScripts(settings !== undefined ? settings.defaultProjectScripts : undefined);
}

function toProjectSummary(raw: RawShellProject): ProjectSummary | null {
  const id: string = typeof raw.id === 'string' ? raw.id.trim() : '';
  if (id.length === 0) {
    return null;
  }
  const title: string = typeof raw.title === 'string' && raw.title.trim().length > 0
    ? raw.title.trim()
    : id;
  const workspaceRoot: string = typeof raw.workspaceRoot === 'string' ? raw.workspaceRoot : '';
  return {
    id: id,
    title: title,
    workspaceRoot: workspaceRoot,
    scripts: parseProjectScripts(raw.scripts),
    repositoryProvider: safeString(raw.repositoryIdentity?.provider),
  };
}

/** Mirrors PROVIDER_DISPLAY_NAMES in packages/contracts/src/model.ts. */
function driverDisplayLabel(driver: string): string {
  switch (driver) {
    case 'codex':
      return 'Codex';
    case 'claudeAgent':
      return 'Claude';
    case 'cursor':
      return 'Cursor';
    case 'grok':
      return 'Grok';
    case 'fx':
      return 'fx';
    case 'kiro':
      return 'Kiro';
    case 'muse':
      return 'Muse Code';
    case 'acpRegistry':
      return 'ACP Registry';
    case 'pi':
      return 'Pi';
    case 'opencode':
      return 'OpenCode';
    case 'antigravity':
      return 'Antigravity';
    default:
      return driver;
  }
}

function preferencesFor(
  preferences: Record<string, RawModelPreferencesEntry> | null | undefined,
  instanceId: string,
): RawModelPreferencesEntry | undefined {
  if (preferences === undefined || preferences === null) {
    return undefined;
  }
  return preferences[instanceId];
}

function hiddenModelsFor(
  preferences: Record<string, RawModelPreferencesEntry> | null | undefined,
  instanceId: string,
): string[] {
  const entry: RawModelPreferencesEntry | undefined = preferencesFor(preferences, instanceId);
  if (entry === undefined || entry.hiddenModels === undefined) {
    return [];
  }
  return entry.hiddenModels;
}

function modelOrderFor(
  preferences: Record<string, RawModelPreferencesEntry> | null | undefined,
  instanceId: string,
): string[] {
  const entry: RawModelPreferencesEntry | undefined = preferencesFor(preferences, instanceId);
  if (entry === undefined || entry.modelOrder === undefined) {
    return [];
  }
  return entry.modelOrder;
}

/** The user's own model order wins; models it does not name keep the catalog order. */
function orderModels(
  models: RawProviderModelEntry[],
  order: string[],
): RawProviderModelEntry[] {
  if (order.length === 0) {
    return models;
  }
  const out: RawProviderModelEntry[] = [];
  for (let i: number = 0; i < order.length; i++) {
    const slug: string = order[i];
    for (let j: number = 0; j < models.length; j++) {
      if (models[j].slug === slug) {
        out.push(models[j]);
        break;
      }
    }
  }
  for (let j: number = 0; j < models.length; j++) {
    if (order.indexOf(models[j].slug ?? '') < 0) {
      out.push(models[j]);
    }
  }
  return out;
}

/** The project's own "provider off" override; undefined means the global setting decides. */
function projectProviderOverride(
  settings: RawServerSettingsEntry | undefined,
  projectId: string,
  instanceId: string,
): boolean | undefined {
  if (settings === undefined || settings.projectSettingsOverrides === undefined) {
    return undefined;
  }
  const override: RawProjectOverrideEntry | undefined = settings.projectSettingsOverrides[projectId];
  if (override === undefined || override.providerInstances === undefined) {
    return undefined;
  }
  const instance: RawProviderInstanceEntry | undefined = override.providerInstances[instanceId];
  if (instance === undefined || instance.enabled === undefined) {
    return undefined;
  }
  return instance.enabled;
}

function globalProviderOverride(
  settings: RawServerSettingsEntry | undefined,
  instanceId: string,
): boolean | undefined {
  if (settings === undefined || settings.providerInstances === undefined) {
    return undefined;
  }
  const instance: RawProviderInstanceEntry | undefined = settings.providerInstances[instanceId];
  if (instance === undefined || instance.enabled === undefined) {
    return undefined;
  }
  return instance.enabled;
}

function trimmedText(value: string | undefined): string {
  if (value === undefined) {
    return '';
  }
  return value.trim();
}

/** Skills + slash commands for the composer Skills panel (iOS command menu parity). */
function buildSlashMenuItems(config: RawServerConfigEntry, target: string = '', cwd: string = ''): ProviderSlashMenuItem[] {
  const commandsOut: ProviderSlashMenuItem[] = [];
  const skillsOut: ProviderSlashMenuItem[] = [];
  const providers: RawProviderEntry[] | undefined = config.providers;
  const seen: Record<string, boolean> = {};
  if (Array.isArray(providers)) {
    for (let i: number = 0; i < providers.length; i++) {
      const provider: RawProviderEntry = providers[i];
      const instanceId: string = trimmedText(provider.instanceId);
      if (instanceId.length === 0 || (target.length > 0 && instanceId !== target)) {
        continue;
      }
      if (provider.enabled !== true || provider.installed !== true) {
        continue;
      }
      const snapshots: RawProviderWorkspaceSnapshot[] | undefined = provider.workspaceSnapshots;
      const scoped: RawProviderWorkspaceSnapshot | undefined = cwd.length > 0 && Array.isArray(snapshots)
        ? snapshots.find((snapshot: RawProviderWorkspaceSnapshot): boolean => snapshot.cwd === cwd)
        : undefined;
      const skills: RawProviderSkillEntry[] | undefined = scoped?.skills ?? provider.skills;
      if (Array.isArray(skills)) {
        for (let s: number = 0; s < skills.length; s++) {
          const skill: RawProviderSkillEntry = skills[s];
          const name: string = trimmedText(skill.name);
          if (name.length === 0) {
            continue;
          }
          if (skill.enabled === false || (target.length > 0 && skill.enabled !== true)) {
            continue;
          }
          if (skill.userInvocable === false) {
            continue;
          }
          const key: string = `skill:${name.toLowerCase()}`;
          if (seen[key] === true) {
            continue;
          }
          seen[key] = true;
          const display: string = trimmedText(skill.displayName);
          const desc: string = trimmedText(skill.shortDescription);
          const fallbackDesc: string = trimmedText(skill.description);
          skillsOut.push({
            id: `skill:${instanceId}:${name}`,
            kind: 'skill',
            name: name,
            label: display.length > 0 ? display : `$${name}`,
            description: desc.length > 0 ? desc : fallbackDesc,
            providerInstanceId: instanceId,
          });
        }
      }
      const commands: RawProviderSlashCommandEntry[] | undefined = scoped?.slashCommands ?? provider.slashCommands;
      if (Array.isArray(commands)) {
        for (let c: number = 0; c < commands.length; c++) {
          const command: RawProviderSlashCommandEntry = commands[c];
          const name: string = trimmedText(command.name);
          if (name.length === 0) {
            continue;
          }
          const key: string = target.length > 0 ? `provider-cmd:${name.toLowerCase()}` : `cmd:${name.toLowerCase()}`;
          if (seen[key] === true) {
            continue;
          }
          seen[key] = true;
          commandsOut.push({
            id: `cmd:${instanceId}:${name}`,
            kind: 'command',
            name: name,
            label: `/${name}`,
            description: trimmedText(command.description),
            providerInstanceId: instanceId,
          });
        }
      }
    }
  }
  // Built-in T3 slash commands (web/iOS ComposerCommandMenu parity). Always first.
  const builtins: ProviderSlashMenuItem[] = [
    {
      id: 'cmd:builtin:model',
      kind: 'command',
      name: 'model',
      label: '/model',
      description: 'Switch response model for this thread',
      providerInstanceId: '',
    },
    {
      id: 'cmd:builtin:side',
      kind: 'command',
      name: 'side',
      label: '/side',
      description: 'Ask a side question in a new side chat',
      providerInstanceId: '',
    },
    {
      id: 'cmd:builtin:btw',
      kind: 'command',
      name: 'btw',
      label: '/btw',
      description: 'Same as /side',
      providerInstanceId: '',
    },
    {
      id: 'cmd:builtin:clear',
      kind: 'command',
      name: 'clear',
      label: '/clear',
      description: 'Start a fresh session; earlier messages stay visible',
      providerInstanceId: '',
    },
  ];
  // Always pin builtins first (even if provider also advertised the same name).
  const commandRows: ProviderSlashMenuItem[] = [];
  for (let b: number = 0; b < builtins.length; b++) {
    const builtin: ProviderSlashMenuItem = builtins[b];
    const key: string = `cmd:${builtin.name.toLowerCase()}`;
    seen[key] = true;
    commandRows.push(builtin);
  }
  for (let c: number = 0; c < commandsOut.length; c++) {
    const row: ProviderSlashMenuItem = commandsOut[c];
    const key: string = `cmd:${row.name.toLowerCase()}`;
    if (seen[key] === true) {
      continue;
    }
    seen[key] = true;
    if (target.length === 0 || seen[`skill:${row.name.toLowerCase()}`] !== true) {
      commandRows.push(row);
    }
  }
  // Commands section first so /cmd is always above long $skill catalogs.
  return commandRows.concat(skillsOut);
}


/** Favorites keys as `instanceId:model` for O(1) lookup while building options. */
function favoriteKeySet(settings: RawServerSettingsEntry | undefined): Set<string> {
  const keys: Set<string> = new Set<string>();
  if (settings === undefined || settings.favorites === undefined || settings.favorites === null) {
    return keys;
  }
  const list: RawModelFavoriteEntry[] = settings.favorites;
  for (let i: number = 0; i < list.length; i++) {
    const fav: RawModelFavoriteEntry = list[i];
    const provider: string = typeof fav.provider === 'string' ? fav.provider.trim() : '';
    const model: string = typeof fav.model === 'string' ? fav.model.trim() : '';
    if (provider.length > 0 && model.length > 0) {
      keys.add(`${provider}:${model}`);
    }
  }
  return keys;
}

function parseNonEmptyStrings(raw: string[] | undefined): string[] | undefined {
  if (!Array.isArray(raw)) {
    return undefined;
  }
  const out: string[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    if (typeof raw[i] === 'string' && raw[i].trim().length > 0) {
      out.push(raw[i].trim());
    }
  }
  return out.length > 0 ? out : undefined;
}

function parseModelOptionDescriptors(raw: RawProviderOptionDescriptor[] | undefined): ModelOptionDescriptor[] | undefined {
  if (!Array.isArray(raw)) {
    return undefined;
  }
  const out: ModelOptionDescriptor[] = [];
  for (let i: number = 0; i < raw.length; i++) {
    const entry: RawProviderOptionDescriptor = raw[i];
    const id: string = typeof entry.id === 'string' ? entry.id.trim() : '';
    const label: string = typeof entry.label === 'string' ? entry.label.trim() : '';
    const type: string = typeof entry.type === 'string' ? entry.type.trim() : '';
    if (id.length === 0 || label.length === 0 || (type !== 'select' && type !== 'boolean')) {
      continue;
    }
    let choices: ModelOptionChoice[] | undefined = undefined;
    if (Array.isArray(entry.options)) {
      const parsedChoices: ModelOptionChoice[] = [];
      for (let j: number = 0; j < entry.options.length; j++) {
        const rawChoice: RawProviderOptionChoice = entry.options[j];
        const choiceId: string = typeof rawChoice.id === 'string' ? rawChoice.id.trim() : '';
        const choiceLabel: string = typeof rawChoice.label === 'string' ? rawChoice.label.trim() : '';
        if (choiceId.length === 0 || choiceLabel.length === 0) {
          continue;
        }
        const choice: ModelOptionChoice = {
          id: choiceId,
          label: choiceLabel,
          description: typeof rawChoice.description === 'string' && rawChoice.description.trim().length > 0
            ? rawChoice.description.trim()
            : undefined,
          isDefault: rawChoice.isDefault === true ? true : undefined,
        };
        parsedChoices.push(choice);
      }
      if (parsedChoices.length > 0) {
        choices = parsedChoices;
      }
    }
    const descriptor: ModelOptionDescriptor = {
      id: id,
      label: label,
      description: typeof entry.description === 'string' && entry.description.trim().length > 0
        ? entry.description.trim()
        : undefined,
      type: type,
      options: choices,
      defaultValue: typeof entry.defaultValue === 'string' || typeof entry.defaultValue === 'boolean'
        ? entry.defaultValue
        : undefined,
      currentValue: typeof entry.currentValue === 'string' || typeof entry.currentValue === 'boolean'
        ? entry.currentValue
        : undefined,
      promptInjectedValues: parseNonEmptyStrings(entry.promptInjectedValues),
    };
    out.push(descriptor);
  }
  return out.length > 0 ? out : undefined;
}

/** Mirrors the provider filter of apps/mobile/src/lib/modelOptions.ts buildModelOptions. */
function buildModelOptions(config: RawServerConfigEntry): ModelOption[] {
  const out: ModelOption[] = [];
  const providers: RawProviderEntry[] | undefined = config.providers;
  if (!Array.isArray(providers)) {
    return out;
  }
  const settings: RawServerSettingsEntry | undefined = config.settings;
  const preferences: Record<string, RawModelPreferencesEntry> | null | undefined =
    settings !== undefined ? settings.providerModelPreferences : undefined;
  const favoriteKeys: Set<string> = favoriteKeySet(settings);
  for (let i: number = 0; i < providers.length; i++) {
    const provider: RawProviderEntry = providers[i];
    const instanceId: string = typeof provider.instanceId === 'string' ? provider.instanceId.trim() : '';
    if (instanceId.length === 0) {
      continue;
    }
    if (provider.enabled !== true || provider.installed !== true) {
      continue;
    }
    if (provider.availability === 'unavailable') {
      continue;
    }
    const auth: RawProviderAuthEntry | undefined = provider.auth;
    if (auth !== undefined && auth.status === 'unauthenticated') {
      continue;
    }
    const globalEnabled: boolean | undefined = globalProviderOverride(settings, instanceId);
    if (globalEnabled === false) {
      continue;
    }
    const driver: string = typeof provider.driver === 'string' ? provider.driver : '';
    const providerIconUrl: string | undefined = typeof provider.iconUrl === 'string' && provider.iconUrl.trim().length > 0 ? provider.iconUrl.trim() : undefined;
    const displayName: string = typeof provider.displayName === 'string' ? provider.displayName.trim() : '';
    const driverLabel: string = driver.length > 0 ? driverDisplayLabel(driver) : instanceId;
    const providerLabel: string = displayName.length > 0 ? displayName : driverLabel;
    const supportedRuntimeModes: string[] | undefined = parseNonEmptyStrings(provider.supportedRuntimeModes);
    const hidden: string[] = hiddenModelsFor(preferences, instanceId);
    const models: RawProviderModelEntry[] | undefined = provider.models;
    if (!Array.isArray(models)) {
      continue;
    }
    const ordered: RawProviderModelEntry[] = orderModels(models, modelOrderFor(preferences, instanceId));
    for (let j: number = 0; j < ordered.length; j++) {
      const model: RawProviderModelEntry = ordered[j];
      const slug: string = typeof model.slug === 'string' ? model.slug.trim() : '';
      if (slug.length === 0) {
        continue;
      }
      const isCustom: boolean = model.isCustom === true;
      const isHidden: boolean = !isCustom && hidden.indexOf(slug) >= 0;
      const name: string = typeof model.name === 'string' && model.name.trim().length > 0
        ? model.name.trim()
        : slug;
      const selection: ModelSelection = { instanceId: instanceId, model: slug };
      const isLegacy: boolean = model.isLegacy === true;
      const optionDescriptors: ModelOptionDescriptor[] | undefined =
        model.capabilities !== undefined ? parseModelOptionDescriptors(model.capabilities.optionDescriptors) : undefined;
      const option: ModelOption = {
        key: `${instanceId}:${slug}`,
        label: name,
        subtitle: typeof model.subProvider === 'string' ? model.subProvider : '',
        provider: instanceId,
        providerKey: instanceId,
        providerLabel: providerLabel,
        providerDriver: driver,
        providerIconUrl: providerIconUrl,
        selection: selection,
        isDefault: model.isDefault === true,
        isLegacy: isLegacy,
        // Legacy models stay selectable; the default picker never seeds one.
        unavailable: false,
        isUnavailable: false,
        isFavorite: favoriteKeys.has(`${instanceId}:${slug}`),
        isHidden: isHidden,
        canHide: !isCustom,
        supportedRuntimeModes: supportedRuntimeModes,
        optionDescriptors: optionDescriptors,
      };
      out.push(option);
    }
  }
  return out;
}

/** A stale default can name a model the current catalog no longer offers. */
function selectionIsOffered(options: ModelOption[], selection: ModelSelection): boolean {
  for (let i: number = 0; i < options.length; i++) {
    const candidate: ModelSelection = options[i].selection;
    if (candidate.instanceId === selection.instanceId && candidate.model === selection.model) {
      return !options[i].unavailable && !options[i].isLegacy && options[i].isHidden !== true;
    }
  }
  return false;
}

/** A short seed for the new thread's title; the server may replace it. */
function titleSeedFrom(text: string): string {
  const collapsed: string = text.replace(/\s+/g, ' ').trim();
  if (collapsed.length === 0) {
    return 'New thread';
  }
  return collapsed.length > 40 ? `${collapsed.substring(0, 40)}…` : collapsed;
}

function toApprovalOptionViews(raw: RawApprovalOption[] | undefined): ApprovalOptionView[] {
  const out: ApprovalOptionView[] = [];
  if (!Array.isArray(raw)) {
    return out;
  }
  for (let i = 0; i < raw.length; i++) {
    const option: RawApprovalOption = raw[i];
    const decision: string = safeString(option.decision);
    if (decision.length === 0) {
      continue;
    }
    out.push({
      decision: decision,
      label: safeString(option.label),
      warning: safeString(option.warning),
    });
  }
  return out;
}

function toUserInputOptionViews(raw: RawUserInputOption[] | undefined): UserInputOptionView[] {
  const out: UserInputOptionView[] = [];
  if (!Array.isArray(raw)) {
    return out;
  }
  for (let i = 0; i < raw.length; i++) {
    const option: RawUserInputOption = raw[i];
    const label: string = safeString(option.label);
    if (label.length === 0) {
      continue;
    }
    const value: string = safeString(option.value);
    out.push({
      label: label,
      description: safeString(option.description),
      // An option without a value answers with its label, as the server matches it.
      value: value.length > 0 ? value : label,
      preview: safeString(option.preview),
    });
  }
  return out;
}

function toUserInputQuestionViews(raw: RawUserInputQuestion[] | undefined): UserInputQuestionView[] {
  const out: UserInputQuestionView[] = [];
  if (!Array.isArray(raw)) {
    return out;
  }
  for (let i = 0; i < raw.length; i++) {
    const question: RawUserInputQuestion = raw[i];
    const id: string = safeString(question.id);
    if (id.length === 0) {
      continue;
    }
    out.push({
      id: id,
      header: safeString(question.header),
      question: safeString(question.question),
      options: toUserInputOptionViews(question.options),
      multiSelect: question.multiSelect === true,
      allowCustomAnswer: question.allowCustomAnswer !== false,
      initialAnswer: safeString(question.initialAnswer),
      required: question.required !== false,
    });
  }
  return out;
}

function toTodoStepViews(raw: RawPlanStep[] | undefined): TodoStepView[] {
  const out: TodoStepView[] = [];
  if (!Array.isArray(raw)) {
    return out;
  }
  for (let i = 0; i < raw.length; i++) {
    const step: RawPlanStep = raw[i];
    const id: string = safeString(step.id);
    if (id.length === 0) {
      continue;
    }
    out.push({
      id: id,
      text: safeString(step.text),
      status: safeString(step.status),
    });
  }
  return out;
}

function compareIsoAsc(left: string, right: string): number {
  const leftMs: number = Date.parse(left);
  const rightMs: number = Date.parse(right);
  if (!Number.isNaN(leftMs) && !Number.isNaN(rightMs)) {
    return leftMs - rightMs;
  }
  if (left === right) {
    return 0;
  }
  return left > right ? 1 : -1;
}

function firstLine(text: string): string {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return '';
  }
  const newlineAt: number = trimmed.indexOf('\n');
  return newlineAt < 0 ? trimmed : trimmed.substring(0, newlineAt);
}

function toProposedPlanView(plan: RawPlanArtifact): ProposedPlanView {
  return {
    id: safeString(plan.id),
    runId: safeString(plan.runId),
    nodeId: safeString(plan.nodeId),
    status: safeString(plan.status),
    markdown: safeString(plan.markdown),
    steps: toTodoStepViews(plan.steps),
    explanation: safeString(plan.explanation),
  };
}

/** The default approval answers every provider offers when it names no options. */
function defaultApprovalOptions(): ApprovalOptionView[] {
  return [
    { decision: 'accept', label: 'Approve', warning: '' },
    { decision: 'acceptForSession', label: 'Allow for session', warning: '' },
    { decision: 'decline', label: 'Decline', warning: '' },
  ];
}

interface GuestShareSettingsWire { guestSharingEnabled?: boolean; }
interface GuestShareConfigWire { settings?: GuestShareSettingsWire; }
interface GuestShareRequestWire { threadId: string; }

interface ProjectCloneStartWire {
  projectId: string;
  title: string;
  createdAt: string;
  remoteUrl: string;
  destinationPath: string;
}

interface ProjectCreateSourceWire {
  type: string;
  commandId: string;
  projectId: string;
  title: string;
  workspaceRoot: string;
  createWorkspaceRootIfMissing: boolean;
  defaultModelSelection: null;
}

interface ProjectSourceReplyWire {
  id?: string;
  projectId?: string;
}

/** Original RN's optional strict substitute for the normal one-time shell seed. */
export interface OriginalRendererShellObserver {
  loadVerifiedSeed: () => Promise<Object | null>;
  snapshotRequired: () => void;
  onShellUpdated?: () => void;
}

export class ThreadStore {
  private client: RpcClient;
  private originalRendererShellObserver: OriginalRendererShellObserver | null = null;
  private readonly threadMap: Map<string, ThreadSummary> = new Map<string, ThreadSummary>();
  private readonly messageMap: Map<string, ThreadMessage> = new Map<string, ThreadMessage>();
  /** Official run records by id: the only source for "Worked for …" durations. */
  private readonly runMap: Map<string, RawRunRecord> = new Map<string, RawRunRecord>();
  /** Latest same-thread subagent entities. Never replace the original transcript rows. */
  private readonly liveSubagents: Map<string, RawSubagent> = new Map<string, RawSubagent>();
  /**
   * Full bodies read on demand. Snapshot and live wire projections omit them again,
   * so the fetched text survives here until a newer detail read replaces it.
   */
  private readonly fetchedDetails: Map<string, string> = new Map<string, string>();
  private messageOrder: string[] = [];
  private readonly threadsChangedHandlers: Array<() => void> = [];
  private readonly messagesChangedHandlers: Array<() => void> = [];
  private readonly errorHandlers: Array<(message: string) => void> = [];

  private shellSubscription: RpcSubscription<ShellStreamItem> | null = null;
  private threadSubscription: RpcSubscription<ThreadStreamItem> | null = null;
  private activeThreadId: string | null = null;
  private activeContextTokens: number = 0;
  private activeThreadStatusValue: string = 'idle';
  private activeThreadWorktreePath: string | null = null;
  private activeRunId: string | null = null;
  /** The run that is really working; a queued run is not steerable. */
  private activeTurnRunId: string | null = null;
  private openGeneration: number = 0;
  private historyCursorValue: string | null = null;
  private hasMoreHistoryValue: boolean = false;
  private threadLoadingValue: boolean = false;
  private threadSnapshotReceived: boolean = false;
  private guestShareState: GuestShareStateWire | null = null;
  private guestShareSnapshotKnown: boolean = false;
  private guestShareCreating: boolean = false;
  private threadStopSupported: boolean = false;
  private freshContextSupported: boolean = false;
  private sideChatsSupported: boolean = false;
  private triageSupported: boolean = false;
  /** Thread ids created via forkSideChat on this connection. */
  private sideChatThreadIds: string[] = [];
  /** A stop was dispatched and the server has not settled the run yet. */
  private stopPendingValue: boolean = false;
  /** The run the pending stop targeted; empty for a thread-level stop. */
  private stopPendingRunId: string = '';
  private shellSynchronizedValue: boolean = false;
  private shellSnapshotSequenceValue: number = 0;
  private api: EnvironmentApi | undefined = undefined;
  private shellSeedError: string = '';
  private debugRawThreadCount: number = 0;
  private debugChunkCount: number = 0;
  /** The trimmed snapshot's older-settled cut, and how many rows this page has consumed. */
  private olderSettledCursor: OlderSettledCursor | null = null;
  private olderSettledRemaining: number = 0;
  /** Older settled count per project (iOS OlderSettled.counts), less the rows paged in. */
  private olderSettledByProject: Map<string, number> = new Map<string, number>();
  private loadingOlderSettled: boolean = false;
  private defaultProjectId: string | null = null;
  // The newest thread carries a provider instance the server still accepts; older
  // project defaults can point at a provider that has since been disabled.
  private newestThreadAt: string = '';
  private newestThreadProjectId: string | null = null;
  private newestThreadSelection: object | null = null;
  private defaultRuntimeMode: string = 'full-access';
  private defaultInteractionMode: string = 'default';
  // Each store is bound to one paired environment. Never borrow another store's
  // catalog for an equal instance id such as "cursor" or "codex".
  private listProviders: Map<string, ThreadListProviderVisual> = new Map<string, ThreadListProviderVisual>();
  private listProvidersKey: string = '[]';
  private configReadSequence: number = 0;
  private modelOptionsCache: ModelOption[] = [];
  private modelOptionsLoaded: boolean = false;
  private modelOptionsSettings: RawServerSettingsEntry | undefined = undefined;
  /** Server setting snoozePresets (iOS reads it per environment); undefined until getConfig answers. */
  private snoozePresetSettings: SnoozePresetSettingWire[] | undefined = undefined;
  private snoozePresetsEpoch: number = 0;
  private serverEnvironmentLabel: string = '';
  private serverMachineKind: string = '';
  private slashMenuCache: ProviderSlashMenuItem[] = [];
  private slashMenuConfig: RawServerConfigEntry | undefined;
  private serverDefaultThreadEnvMode: string = '';
  private serverNewWorktreesStartFromOrigin: boolean = true;
  private shellLaunchThreadHints: Map<string, RawShellThread> = new Map<string, RawShellThread>();
  private shellLaunchProjects: Map<string, RawShellProject> = new Map<string, RawShellProject>();
  private closed: boolean = false;
  /** In-flight detail reads by `thread|item|revision`, so one row never asks twice. */
  private readonly turnItemDetailRequests: Map<string, Promise<ThreadTurnItemDetailOutcome>> =
    new Map<string, Promise<ThreadTurnItemDetailOutcome>>();
  /** The requests a run is waiting on, by request id. */
  private readonly runtimeRequestMap: Map<string, RawRuntimeRequest> = new Map<string, RawRuntimeRequest>();
  /** The plan artifacts of this thread, by plan id. */
  private readonly planMap: Map<string, RawPlanArtifact> = new Map<string, RawPlanArtifact>();
  /** The approval and question turn items, by the request id they belong to. */
  private readonly requestItemMap: Map<string, RawRequestTurnItem> = new Map<string, RawRequestTurnItem>();
  /** The runs of this thread, including the queued ones the feed does not show. */
  private readonly queuedRunMap: Map<string, RawRunRecord> = new Map<string, RawRunRecord>();
  /** True while the queue waits for the user to resume it. */
  private queuePausedValue: boolean = false;
  /** The checkpoints of this thread, in capture order. */
  private readonly checkpointMap: Map<string, RawCheckpoint> = new Map<string, RawCheckpoint>();
  /** The archived threads; the active list shows the rest. */
  private readonly archivedThreadMap: Map<string, ThreadSummary> = new Map<string, ThreadSummary>();
  /** The text of every message of this thread, so a queued run can show its own. */
  private readonly messageTextById: Map<string, string> = new Map<string, string>();
  /** The user rows this client sent; a queued one outlives the snapshot that missed it. */
  private optimisticUserIds: string[] = [];
  /** The branch the thread works on, read from the thread projection. */
  private activeThreadBranchValue: string = '';
  /** Session-reported model options from providerThreads nativeMetadata (iOS reportedSelection). */
  private activeReportedModelSelection: ModelSelection | null = null;
  /** The number of runs this thread has run. */
  private activeThreadTurnCountValue: number = 0;
  /** True while an older history page is loading, so the UI can show it. */
  private historyLoadingValue: boolean = false;
  /** Load earlier added rows to the open thread; a reconnect carries them (see carriedOlderHistory). */
  private olderHistoryLoaded: boolean = false;
  /**
   * The rows on screen when the same thread reopens on reconnect. iOS resumes a reopened
   * thread after its last sequence, so history loaded with Load earlier stays
   * (client-runtime state/threads.ts:1598-1603, 1445-1449). Harmony reopens from a fresh
   * bounded snapshot, so the older rows are put back in front of it when they overlap.
   */
  private carriedOlderHistory: CarriedOlderHistory | null = null;
  /** Older history of threads left underneath a pushed child thread, restored when back returns to them. */
  private stashedOlderHistory: Map<string, CarriedOlderHistory> = new Map<string, CarriedOlderHistory>();

  private readonly notificationEnvironmentId: string;

  constructor(client: RpcClient, api?: EnvironmentApi, notificationEnvironmentId: string = '') {
    this.notificationEnvironmentId = notificationEnvironmentId;
    this.client = client;
    this.api = api;
  }

  observeOriginalRendererShell(observer: OriginalRendererShellObserver): boolean {
    if (this.closed || this.shellSubscription !== null || this.originalRendererShellObserver !== null) { return false; }
    this.originalRendererShellObserver = observer;
    return true;
  }

  /**
   * A dropped socket keeps this store: rows, paged-in older settled threads and counts stay held
   * (iOS shell.ts keeps its snapshot and resubscribes from snapshotSequence). The next start()
   * resumes from the held cursor instead of re-seeding.
   */
  rebindClient(client: RpcClient, api?: EnvironmentApi): void {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    this.shellSubscription = null;
    this.threadSubscription = null;
    this.loadingOlderSettled = false;
    this.client = client;
    if (api !== undefined) {
      this.api = api;
    }
  }

  async start(rendererMetadataOnly: boolean = false): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    // Held rows from a previous socket resume from their cursor; only a first start or a refused resume seeds over HTTP.
    const resuming: boolean = this.shellSynchronizedValue && this.threadMap.size > 0;
    const original = this.originalRendererShellObserver;
    if (original !== null && (this.api === undefined || resuming)) {
      throw new Error('Original renderer shell source unavailable');
    }
    if (this.shellSubscription !== null) {
      this.shellSubscription.interrupt();
      this.shellSubscription = null;
    }
    // The WebSocket snapshot for this account is ~6.6 MB and loses parts on device,
    // so the list is seeded over HTTP and the socket only carries deltas.
    if (this.api !== undefined && !resuming) {
      try {
        // Both call sites use EnvironmentApi.shellSnapshotTarget. Only one branch runs.
        const rawSnapshot: Object | null = original !== null
          ? await original.loadVerifiedSeed() : await this.api.shellSnapshot();
        if (this.closed || (original !== null && this.originalRendererShellObserver !== original)) { return; }
        if (rawSnapshot === null) { throw new Error('Original renderer shell source unavailable'); }
        const snapshot: RawShellSnapshot = rawSnapshot as RawShellSnapshot;
        this.shellSnapshotSequenceValue = readShellSnapshotSequence(snapshot);
        // Remember projects first: a summary reads its project title from this map.
        const projects: RawShellProject[] | undefined = snapshot.projects;
        if (Array.isArray(projects)) {
          for (let i: number = 0; i < projects.length; i++) {
            this.rememberShellProjectHint(projects[i]);
            this.captureLaunchDefaultsFromProject(projects[i]);
          }
        }
        this.replaceShellThreadsFromSnapshot(snapshot.threads);
        this.applyOlderSettledCut(snapshot.olderSettled);
        // Server sometimes returns a cut `before` with empty counts; recount fills Settled(N).
        if (original === null && !rendererMetadataOnly && this.olderSettledCursor !== null && this.olderSettledRemaining === 0) {
          await this.recountOlderSettledCounts();
        }
        this.shellSeedError = '';
        hilog.info(
          SHELL_LOG_DOMAIN,
          SHELL_LOG_TAG,
          'HTTP shell seed ok seq=%{public}d raw=%{public}d olderRemaining=%{public}d',
          this.shellSnapshotSequenceValue,
          this.debugRawThreadCount,
          this.olderSettledRemaining,
        );
      } catch (caught) {
        if (original !== null) {
          // Do not turn an unqualified HTTP response into a full socket seed or stock HTTP retry.
          this.shellSeedError = 'Original renderer shell source unavailable';
          throw new Error(this.shellSeedError);
        }
        // Ordinary ArkTS keeps its existing compatibility fallback.
        const failed: Error = caught as Error;
        this.shellSeedError = typeof failed.message === 'string' ? failed.message : `${caught}`;
        hilog.error(
          SHELL_LOG_DOMAIN,
          SHELL_LOG_TAG,
          'HTTP shell seed failed: %{public}s',
          this.shellSeedError,
        );
      }
    }
    if (this.closed) {
      return;
    }
    const payload: SubscribeShellPayload = resuming ? {
      requestCompletionMarker: true,
      omitIdleSubagents: true,
      omitOlderSettled: true,
      afterSequence: this.shellSnapshotSequenceValue,
      httpSnapshotFallback: true,
    } : {
      requestCompletionMarker: true,
      omitIdleSubagents: true,
      omitOlderSettled: true,
      afterSequence: this.shellSnapshotSequenceValue,
    };
    if (resuming) {
      hilog.info(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'shell resume afterSeq=%{public}d held=%{public}d olderRemaining=%{public}d',
        this.shellSnapshotSequenceValue,
        this.threadMap.size,
        this.olderSettledRemaining,
      );
    }
    const sub: RpcSubscription<ShellStreamItem> = this.client.subscribe<ShellStreamItem>(
      METHOD_SUBSCRIBE_SHELL,
      payload,
    );
    this.shellSubscription = sub;
    sub.onChunk((chunk: ShellStreamItem) => {
      if (this.closed || this.shellSubscription !== sub) {
        return;
      }
      const items: object[] = unwrapBatchItems(chunk as object);
      let changed: boolean = false;
      for (let i: number = 0; i < items.length; i++) {
        if (this.originalRendererShellObserver !== null && (this.closed || this.shellSubscription !== sub)) { break; }
        if (this.applyShellItem(items[i] as RawShellStreamItem)) {
          changed = true;
        }
      }
      if (changed) {
        this.emitThreadsChanged();
        if (this.shellSynchronizedValue && this.originalRendererShellObserver?.onShellUpdated !== undefined) {
          try { this.originalRendererShellObserver.onShellUpdated(); } catch (_ignored) {}
        }
      }
    });
    sub.done.catch((caught: Object) => {
      if (this.closed || this.shellSubscription !== sub) {
        return;
      }
      this.emitError(`The thread list subscription dropped: ${formatErrorMessage(caught)}`);
    });
  }

  /** Diagnostic counters surfaced in the list header while the client is under verification. */
  debugRawCount(): number {
    return this.debugRawThreadCount;
  }

  debugSeedError(): string {
    return this.shellSeedError;
  }

  debugChunks(): number {
    return this.debugChunkCount;
  }

  /** Rows the trimmed snapshot left out, still reachable through `loadMoreThreads()`. */
  hasMoreThreads(): boolean {
    return this.olderSettledRemaining > 0 && this.olderSettledCursor !== null;
  }

  /** Where the next older page starts (settledAt), '' when there is none. */
  olderSettledFrontier(): string {
    return this.olderSettledCursor !== null ? this.olderSettledCursor.settledAt : '';
  }

  /** Count of trimmed older settled rows (drives iOS-style Settled (N) when none are loaded yet). */
  olderSettledCount(): number {
    return this.olderSettledRemaining;
  }

  /** Unloaded older settled threads per project id. */
  olderSettledCountsByProject(): Map<string, number> {
    return this.olderSettledByProject;
  }

  private fillOlderSettledByProject(counts: RawOlderSettledCount[] | undefined): void {
    this.olderSettledByProject.clear();
    if (!Array.isArray(counts)) {
      return;
    }
    for (let i: number = 0; i < counts.length; i++) {
      const projectId: string = counts[i].projectId ?? '';
      const count: number | undefined = counts[i].count;
      if (typeof count === 'number' && count > 0) {
        this.olderSettledByProject.set(projectId, (this.olderSettledByProject.get(projectId) ?? 0) + count);
      }
    }
  }

  /**
   * Reads the next page of older settled threads. The seed snapshot trims them
   * (`omitOlderSettled`), so this is how the list grows past its first page.
   */
  async loadMoreThreads(): Promise<void> {
    const cursor: OlderSettledCursor | null = this.olderSettledCursor;
    if (cursor === null || this.loadingOlderSettled || this.closed) {
      return;
    }
    this.loadingOlderSettled = true;
    try {
      const payload: GetOlderSettledThreadsPayload = {
        before: cursor,
        limit: OLDER_SETTLED_PAGE_SIZE,
      };
      const raw: object = await this.client.request(METHOD_GET_OLDER_SETTLED_THREADS, payload);
      const page: RawOlderSettledPage = raw as RawOlderSettledPage;
      const rows: RawShellThread[] | undefined = page.threads;
      if (!Array.isArray(rows) || rows.length === 0) {
        this.olderSettledRemaining = 0;
        this.olderSettledByProject.clear();
        return;
      }
      let lastSettledAt: string | null = null;
      let lastThreadId: string | null = null;
      for (let i: number = 0; i < rows.length; i++) {
        const row: RawShellThread = rows[i];
        this.rememberShellThreadHint(row);
        const rowProjectId: string = typeof row.projectId === 'string' ? row.projectId : '';
        const left: number | undefined = this.olderSettledByProject.get(rowProjectId);
        if (left !== undefined) {
          this.olderSettledByProject.set(rowProjectId, Math.max(0, left - 1));
        }
        const summary: ThreadSummary | null = toThreadSummary(row, this.shellLaunchProjects);
        if (summary !== null && isListedShellThread(row)) {
          if (summary.archivedAt.length > 0) {
            this.archivedThreadMap.set(summary.id, summary);
          } else {
            this.threadMap.set(summary.id, summary);
          }
        }
        if (typeof row.settledAt === 'string' && row.settledAt.length > 0) {
          lastSettledAt = row.settledAt;
          lastThreadId = typeof row.id === 'string' ? row.id : null;
        }
      }
      // The page is newest-settle-first, so the next one starts strictly below the last row.
      if (lastSettledAt !== null) {
        const next: OlderSettledCursor = { settledAt: lastSettledAt };
        if (lastThreadId !== null) {
          next.threadId = lastThreadId;
        }
        this.olderSettledCursor = next;
      } else {
        this.olderSettledCursor = null;
      }
      this.olderSettledRemaining = this.olderSettledRemaining - rows.length;
      if (this.olderSettledRemaining < 0) {
        this.olderSettledRemaining = 0;
      }
      this.emitThreadsChanged();
    } catch (caught) {
      this.emitError(`Failed to load older threads: ${formatErrorMessage(caught as Object)}`);
    } finally {
      this.loadingOlderSettled = false;
    }
  }

  /**
   * Re-reads the trimmed HTTP shell when Settled(N) is still missing after sync.
   * The device cannot hold the untrimmed WS snapshot; HTTP is the source of truth for the cut.
   */
  private async refreshOlderSettledFromHttpIfMissing(): Promise<void> {
    if (this.closed || this.api === undefined) {
      return;
    }
    if (this.olderSettledRemaining > 0 && this.olderSettledCursor !== null) {
      return;
    }
    const api: EnvironmentApi = this.api;
    try {
      const rawSnapshot: object = await api.shellSnapshot();
      if (this.closed) {
        return;
      }
      const snapshot: RawShellSnapshot = rawSnapshot as RawShellSnapshot;
      const projects: RawShellProject[] | undefined = snapshot.projects;
      if (Array.isArray(projects)) {
        for (let i: number = 0; i < projects.length; i++) {
          this.rememberShellProjectHint(projects[i]);
          this.captureLaunchDefaultsFromProject(projects[i]);
        }
      }
      const seededCount: number = Array.isArray(snapshot.threads) ? snapshot.threads.length : 0;
      if (seededCount > this.threadMap.size) {
        this.replaceShellThreadsFromSnapshot(snapshot.threads);
      }
      if (snapshot.olderSettled !== undefined) {
        this.applyOlderSettledCut(snapshot.olderSettled);
      }
      if (this.olderSettledCursor !== null && this.olderSettledRemaining === 0) {
        await this.recountOlderSettledCounts();
      }
      const seq: number = readShellSnapshotSequence(snapshot);
      if (seq > this.shellSnapshotSequenceValue) {
        this.shellSnapshotSequenceValue = seq;
      }
      hilog.info(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'HTTP refresh after sync raw=%{public}d held=%{public}d olderRemaining=%{public}d',
        seededCount,
        this.threadMap.size,
        this.olderSettledRemaining,
      );
      this.emitThreadsChanged();
    } catch (caught) {
      hilog.warn(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'HTTP refresh after sync failed: %{public}s',
        formatErrorMessage(caught as Object),
      );
    }
  }

  /** Fills `counts` for the current cut via getOlderSettledThreads(limit:0). */
  private async recountOlderSettledCounts(): Promise<void> {
    const cursor: OlderSettledCursor | null = this.olderSettledCursor;
    if (cursor === null || this.closed) {
      return;
    }
    try {
      const payload: GetOlderSettledThreadsPayload = {
        before: cursor,
        limit: 0,
      };
      const raw: object = await this.client.request(METHOD_GET_OLDER_SETTLED_THREADS, payload);
      const page: RawOlderSettledPage = raw as RawOlderSettledPage;
      const counts: RawOlderSettledCount[] | undefined = page.counts;
      let total: number = 0;
      if (Array.isArray(counts)) {
        for (let i: number = 0; i < counts.length; i++) {
          const count: number | undefined = counts[i].count;
          if (typeof count === 'number' && count > 0) {
            total += count;
          }
        }
      }
      this.olderSettledRemaining = total;
      this.fillOlderSettledByProject(counts);
      const pageCountsLen: number = Array.isArray(counts) ? counts.length : -1;
      const pageThreadsLen: number = Array.isArray(page.threads) ? page.threads.length : -1;
      hilog.info(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'recount olderSettled remaining=%{public}d countsLen=%{public}d threadsLen=%{public}d',
        total,
        pageCountsLen,
        pageThreadsLen,
      );
    } catch (caught) {
      hilog.warn(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'recount olderSettled failed: %{public}s',
        formatErrorMessage(caught as Object),
      );
    }
  }

  /**
   * Keeps the older-settled cut from the snapshot so paging starts where the trim stopped.
   * A later frame that omits `olderSettled` must not wipe a cut the HTTP seed already set —
   * resume/enrichment snapshots are metadata-only and often leave the field undefined.
   */
  private applyOlderSettledCut(olderSettled: RawOlderSettled | undefined): void {
    if (olderSettled === undefined) {
      return;
    }
    let total: number = 0;
    const counts: RawOlderSettledCount[] | undefined = olderSettled.counts;
    if (Array.isArray(counts)) {
      for (let i: number = 0; i < counts.length; i++) {
        const count: number | undefined = counts[i].count;
        if (typeof count === 'number' && count > 0) {
          total += count;
        }
      }
    }
    this.olderSettledRemaining = total;
    this.fillOlderSettledByProject(counts);
    // Wire `before` is an IsoDateTime string on OrchestrationV2OlderSettledThreads.
    let before: string = '';
    if (typeof olderSettled.before === 'string') {
      before = olderSettled.before;
    }
    if (before.length > 0) {
      const start: OlderSettledCursor = { settledAt: before };
      this.olderSettledCursor = start;
    } else {
      this.olderSettledCursor = null;
    }
    const countsLen: number = Array.isArray(counts) ? counts.length : -1;
    hilog.info(
      SHELL_LOG_DOMAIN,
      SHELL_LOG_TAG,
      'olderSettled cut remaining=%{public}d beforeLen=%{public}d countsLen=%{public}d',
      total,
      before.length,
      countsLen,
    );
  }

  private presentThreadProvider(summary: ThreadSummary): ThreadSummary {
    const identity: ThreadListProviderPresentation | null = resolveThreadListProviderIdentity(
      this.listProviders, summary.providerListInstanceId ?? summary.providerInstanceId, summary.providerInstanceHistory,
    );
    if (identity === null) {
      return summary;
    }
    // ArkTS requires named fields for the display copy. Keep the stored shell untouched.
    return {
      id: summary.id,
      title: summary.title,
      createdAt: summary.createdAt,
      updatedAt: summary.updatedAt,
      unsettledAt: summary.unsettledAt,
      latestUserAuthoredMessageAt: summary.latestUserAuthoredMessageAt,
      status: summary.status,
      projectId: summary.projectId,
      projectTitle: summary.projectTitle,
      environmentId: summary.environmentId,
      environmentLabel: summary.environmentLabel,
      branch: summary.branch,
      worktreePath: summary.worktreePath,
      providerInstanceId: summary.providerInstanceId,
      providerListInstanceId: summary.providerListInstanceId,
      providerInstanceHistory: summary.providerInstanceHistory,
      providerPresentation: identity,
      pinnedAt: summary.pinnedAt,
      settledOverride: summary.settledOverride,
      settledAt: summary.settledAt,
      snoozedUntil: summary.snoozedUntil,
      snoozedAt: summary.snoozedAt,
      archivedAt: summary.archivedAt,
      lastVisitedAt: summary.lastVisitedAt,
      latestUserMessageAt: summary.latestUserMessageAt,
      lastError: summary.lastError,
      lastErrorClass: summary.lastErrorClass,
      runtimeStatus: summary.runtimeStatus,
      blockedOnThreadWait: summary.blockedOnThreadWait,
      backgroundWorkHoldsCompletion: summary.backgroundWorkHoldsCompletion,
      activeRunId: summary.activeRunId,
      latestRunId: summary.latestRunId,
      latestRunStatus: summary.latestRunStatus,
      latestRunRequestedAt: summary.latestRunRequestedAt,
      latestRunStartedAt: summary.latestRunStartedAt,
      latestRunCompletedAt: summary.latestRunCompletedAt,
      activityRunStartedAt: summary.activityRunStartedAt,
      pendingRuntimeRequestKind: summary.pendingRuntimeRequestKind,
      pendingRuntimeRequestCreatedAt: summary.pendingRuntimeRequestCreatedAt,
      pendingGuestMessageCount: summary.pendingGuestMessageCount,
      interactionMode: summary.interactionMode,
      hasActionableProposedPlan: summary.hasActionableProposedPlan,
      pullRequestsJson: summary.pullRequestsJson,
    };
  }

  threads(): ThreadSummary[] {
    const out: ThreadSummary[] = [];
    this.threadMap.forEach((summary: ThreadSummary) => {
      out.push(this.presentThreadProvider(summary));
    });
    out.sort((a: ThreadSummary, b: ThreadSummary) => compareIsoDesc(a.updatedAt, b.updatedAt));
    return out;
  }

  onThreadsChanged(handler: () => void): void {
    this.threadsChangedHandlers.push(handler);
  }

  private stashHistoryOnSwitch: boolean = false;

  /** The next thread switch keeps the current thread's loaded history for when back returns to it. */
  keepHistoryForReturn(): void {
    this.stashHistoryOnSwitch = true;
  }

  private snapshotOlderHistory(): CarriedOlderHistory {
    const rows: ThreadMessage[] = [];
    for (let i: number = 0; i < this.messageOrder.length; i++) {
      const row: ThreadMessage | undefined = this.messageMap.get(this.messageOrder[i]);
      if (row !== undefined && !row.pending && this.optimisticUserIds.indexOf(row.id) < 0) {
        rows.push(row);
      }
    }
    return { rows: rows, cursor: this.historyCursorValue, hasMore: this.hasMoreHistoryValue };
  }

  async openThread(threadId: string): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    this.openGeneration += 1;
    const generation: number = this.openGeneration;
    if (this.threadSubscription !== null) {
      this.threadSubscription.interrupt();
      this.threadSubscription = null;
    }
    const previousThreadId: string | null = this.activeThreadId;
    if (previousThreadId !== null && previousThreadId !== threadId && this.olderHistoryLoaded &&
      this.stashHistoryOnSwitch) {
      this.stashedOlderHistory.set(previousThreadId, this.snapshotOlderHistory());
    }
    this.stashHistoryOnSwitch = false;
    this.activeThreadId = threadId;
    this.activeThreadWorktreePath = null;
    const shellSummary: ThreadSummary | undefined = this.threadMap.get(threadId);
    this.activeThreadStatusValue = shellSummary !== undefined
      ? normalizeThreadDisplayStatus(shellSummary.status)
      : 'idle';
    this.activeRunId = null;
    this.activeTurnRunId = null;
    this.carriedOlderHistory = null;
    if (previousThreadId === threadId && this.olderHistoryLoaded) {
      const rows: ThreadMessage[] = [];
      for (let i: number = 0; i < this.messageOrder.length; i++) {
        const row: ThreadMessage | undefined = this.messageMap.get(this.messageOrder[i]);
        if (row !== undefined && !row.pending && this.optimisticUserIds.indexOf(row.id) < 0) {
          rows.push(row);
        }
      }
      this.carriedOlderHistory = { rows: rows, cursor: this.historyCursorValue, hasMore: this.hasMoreHistoryValue };
    }
    this.olderHistoryLoaded = false;
    const stashed: CarriedOlderHistory | undefined = this.stashedOlderHistory.get(threadId);
    if (stashed !== undefined) {
      this.stashedOlderHistory.delete(threadId);
      if (this.carriedOlderHistory === null) {
        this.carriedOlderHistory = stashed;
      }
    }
    this.olderHistoryLoaded = false;
    this.messageMap.clear();
    this.messageOrder = [];
    this.runMap.clear();
    this.liveSubagents.clear();
    this.messageTextById.clear();
    this.optimisticUserIds = [];
    this.resetThreadInteractionState();
    // Reopening the same thread on reconnect keeps bodies already read; a switch drops them.
    if (previousThreadId !== threadId) {
      this.fetchedDetails.clear();
    }
    this.stopPendingValue = false;
    this.stopPendingRunId = '';
    this.historyCursorValue = null;
    this.hasMoreHistoryValue = false;
    this.historyLoadingValue = false;
    this.threadSnapshotReceived = false;
    this.guestShareState = null;
    this.guestShareSnapshotKnown = false;
    this.threadLoadingValue = true;
    this.emitMessagesChanged();
    // Opening clears Done/unread on the list (iOS thread.visit with opened:true).
    void this.visitThread(threadId, true);

    const payload: SubscribeThreadPayload = {
      threadId: threadId,
      requestCompletionMarker: true,
      acceptBoundedSnapshot: true,
    };
    const sub: RpcSubscription<ThreadStreamItem> = this.client.subscribe<ThreadStreamItem>(
      METHOD_SUBSCRIBE_THREAD,
      payload,
    );
    this.threadSubscription = sub;
    sub.onChunk((chunk: ThreadStreamItem) => {
      if (this.closed || generation !== this.openGeneration || this.threadSubscription !== sub) {
        return;
      }
      const items: object[] = unwrapBatchItems(chunk as object);
      let changed: boolean = false;
      for (let i: number = 0; i < items.length; i++) {
        if (this.applyThreadItem(items[i] as RawThreadStreamItem)) {
          changed = true;
        }
      }
      if (changed) {
        this.emitMessagesChanged();
      }
    });
    sub.done.catch((caught: Object) => {
      if (this.closed || generation !== this.openGeneration || this.threadSubscription !== sub) {
        return;
      }
      this.threadLoadingValue = false;
      this.emitMessagesChanged();
      this.emitError(`The thread subscription dropped: ${formatErrorMessage(caught)}`);
    });
  }

  /** Ephemeral live shell data only: not added to ThreadSummary or durable RecentThreads. */
  private requireGuestShareOwner(threadId: string, generation: number): void {
    if (this.closed || this.openGeneration !== generation || this.activeThreadId !== threadId ||
      !this.threadSnapshotReceived || !this.guestShareSnapshotKnown) {
      throw new Error('The original thread is no longer available.');
    }
  }

  private async checkGuestShare(threadId: string, generation: number): Promise<GuestShareReview> {
    this.requireGuestShareOwner(threadId, generation);
    const api: EnvironmentApi | undefined = this.api;
    if (api === undefined) throw new Error('This connection cannot check guest link permissions.');
    const session: GuestShareSessionWire = (await api.guestShareSessionState()) as GuestShareSessionWire;
    this.requireGuestShareOwner(threadId, generation);
    if (!guestShareCanManage(session)) throw new Error('This connection cannot create guest links.');
    const config: GuestShareConfigWire = (await this.client.request(METHOD_GET_CONFIG, EMPTY_PAYLOAD)) as GuestShareConfigWire;
    this.requireGuestShareOwner(threadId, generation);
    if (config.settings?.guestSharingEnabled !== true) throw new Error('Guest links are off on this Desktop.');
    const conn: GuestShareConnectWire = (await api.guestShareLinkState()) as GuestShareConnectWire;
    this.requireGuestShareOwner(threadId, generation);
    const hostname: string = guestShareTunnel(conn);
    if (hostname.length === 0) throw new Error('Guest links need a managed T3 Connect tunnel.');
    return guestShareReview(hostname, this.guestShareState, Date.now());
  }

  async reviewGuestShare(threadId: string): Promise<GuestShareReview> {
    return await this.checkGuestShare(threadId, this.openGeneration);
  }

  async createGuestShare(threadId: string, reviewedHostname: string, reviewedActive: boolean): Promise<string> {
    const generation: number = this.openGeneration;
    if (this.guestShareCreating) throw new Error('Creation is already in progress.');
    this.guestShareCreating = true;
    try {
      const review: GuestShareReview = await this.checkGuestShare(threadId, generation);
      this.requireGuestShareOwner(threadId, generation);
      if (review.pending || review.hostname !== reviewedHostname || review.active !== reviewedActive) {
        throw new Error('Guest sharing changed. Review this thread before trying again.');
      }
      const input: GuestShareRequestWire = { threadId: threadId };
      const result: GuestShareResultWire = (await this.client.request('guestShare.create', input)) as GuestShareResultWire;
      this.requireGuestShareOwner(threadId, generation);
      const invite: string = validateGuestInvite(result, review.hostname, Date.now());
      if (invite.length === 0) throw new Error('The Desktop did not return a verified guest invite.');
      this.guestShareState = guestShareReviewState(result.share);
      return invite;
    } finally {
      this.guestShareCreating = false;
    }
  }

  /** Ephemeral live shell data only: not added to ThreadSummary or durable RecentThreads. */
  currentBackgroundWork(): BackgroundWorkItem[] {
    const ownerThreadId: string | null = this.activeThreadId;
    if (this.closed || ownerThreadId === null) return [];
    return toBackgroundWork(this.shellLaunchThreadHints.get(ownerThreadId)?.pendingBackgroundTasks);
  }

  currentThreadId(): string | null {
    return this.activeThreadId;
  }

  closeThread(): void {
    this.openGeneration += 1;
    if (this.threadSubscription !== null) {
      this.threadSubscription.interrupt();
      this.threadSubscription = null;
    }
    this.activeThreadId = null;
    this.activeThreadWorktreePath = null;
    this.activeRunId = null;
    this.activeTurnRunId = null;
    this.stopPendingValue = false;
    this.stopPendingRunId = '';
    this.messageMap.clear();
    this.messageOrder = [];
    this.runMap.clear();
    this.messageTextById.clear();
    this.optimisticUserIds = [];
    this.fetchedDetails.clear();
    this.resetThreadInteractionState();
  }

  /** Drops the per-thread state only the open thread's snapshots fill. */
  private resetThreadInteractionState(): void {
    this.runtimeRequestMap.clear();
    this.planMap.clear();
    this.requestItemMap.clear();
    this.queuedRunMap.clear();
    this.checkpointMap.clear();
    this.queuePausedValue = false;
    this.activeThreadBranchValue = '';
    this.activeReportedModelSelection = null;
    this.activeThreadTurnCountValue = 0;
    this.historyLoadingValue = false;
  }

  currentThreadStatus(): string {
    return this.activeThreadStatusValue;
  }

  currentThreadWorkspaceRoot(): string {
    const id: string | null = this.activeThreadId;
    if (id === null) {
      return '';
    }
    const thread: ThreadSummary | undefined = this.threadMap.get(id);
    if (this.activeThreadWorktreePath !== null) {
      return this.activeThreadWorktreePath;
    }
    if (thread === undefined) {
      return '';
    }
    const worktreePath: string = thread.worktreePath ?? '';
    return worktreePath.length > 0 ? worktreePath : this.projectById(thread.projectId)?.workspaceRoot ?? '';
  }

  isThreadLoading(): boolean {
    return this.threadLoadingValue;
  }

  hasCurrentThreadSnapshot(): boolean {
    return this.threadSnapshotReceived;
  }

  isShellSynchronized(): boolean {
    return this.shellSynchronizedValue;
  }

  private launchProjectId(): string | null {
    return this.newestThreadProjectId !== null ? this.newestThreadProjectId : this.defaultProjectId;
  }

  projectIdForThread(threadId: string): string | null {
    const hint: RawShellThread | undefined = this.shellLaunchThreadHints.get(threadId);
    if (hint === undefined) {
      return null;
    }
    return typeof hint.projectId === 'string' && hint.projectId.length > 0 ? hint.projectId : null;
  }

  /** A project may turn one provider off; the global setting decides otherwise. */
  private isProviderEnabledForProject(instanceId: string, projectId: string): boolean {
    const override: boolean | undefined = projectProviderOverride(
      this.modelOptionsSettings,
      projectId,
      instanceId,
    );
    if (override !== undefined) {
      return override;
    }
    const global: boolean | undefined = globalProviderOverride(this.modelOptionsSettings, instanceId);
    if (global !== undefined) {
      return global;
    }
    return true;
  }

  canLaunchThread(): boolean {
    this.refreshLaunchDefaultsFromSnapshot();
    return this.projects().length > 0;
  }

  getLaunchThreadBlockMessage(): string {
    this.refreshLaunchDefaultsFromSnapshot();
    if (this.projects().length === 0) {
      return 'No projects available. Create one in the desktop app first.';
    }
    return '';
  }

  /** The projects the shell snapshot lists, in the server's own order. */
  projects(): ProjectSummary[] {
    const out: ProjectSummary[] = [];
    this.shellLaunchProjects.forEach((raw: RawShellProject) => {
      if (raw.archivedAt !== undefined && raw.archivedAt !== null) {
        return;
      }
      const summary: ProjectSummary | null = toProjectSummary(raw);
      if (summary !== null) {
        out.push(summary);
      }
    });
    return out;
  }

  projectById(projectId: string): ProjectSummary | null {
    const raw: RawShellProject | undefined = this.shellLaunchProjects.get(projectId);
    if (raw === undefined) {
      return null;
    }
    return toProjectSummary(raw);
  }

  projectScriptsForThread(threadId: string): ProjectScriptSummary[] {
    const projectId: string | null = this.projectIdForThread(threadId);
    if (projectId === null) {
      return [];
    }
    const project: ProjectSummary | null = this.projectById(projectId);
    return resolveProjectScripts(
      this.modelOptionsSettings,
      projectId,
      project !== null ? project.scripts : [],
    );
  }

  defaultThreadEnvModeForProject(projectId: string): string {
    const normalizedId: string = projectId.trim();
    const settings: RawServerSettingsEntry | undefined = this.modelOptionsSettings;
    if (
      normalizedId.length > 0 &&
      settings !== undefined &&
      settings.projectSettingsOverrides !== undefined
    ) {
      const override: RawProjectOverrideEntry | undefined = settings.projectSettingsOverrides[normalizedId];
      if (override !== undefined) {
        const overrideMode: string = normalizeThreadEnvMode(override.defaultThreadEnvMode);
        if (overrideMode.length > 0) {
          return overrideMode;
        }
      }
    }
    if (normalizedId.length > 0) {
      const raw: RawShellProject | undefined = this.shellLaunchProjects.get(normalizedId);
      if (raw !== undefined) {
        const projectMode: string = normalizeThreadEnvMode(raw.defaultThreadEnvMode);
        if (projectMode.length > 0) {
          return projectMode;
        }
      }
    }
    if (this.serverDefaultThreadEnvMode.length > 0) {
      return this.serverDefaultThreadEnvMode;
    }
    return 'local';
  }

  newWorktreesStartFromOrigin(projectId: string = ''): boolean {
    const normalizedId: string = projectId.trim();
    const settings: RawServerSettingsEntry | undefined = this.modelOptionsSettings;
    if (
      normalizedId.length > 0 &&
      settings !== undefined &&
      settings.projectSettingsOverrides !== undefined
    ) {
      const override: RawProjectOverrideEntry | undefined = settings.projectSettingsOverrides[normalizedId];
      if (override !== undefined && typeof override.newWorktreesStartFromOrigin === 'boolean') {
        return override.newWorktreesStartFromOrigin;
      }
    }
    return this.serverNewWorktreesStartFromOrigin;
  }

  /** The project's own default model; the first choice a new task falls back to. */
  defaultModelSelectionForProject(projectId: string): ModelSelection | null {
    const raw: RawShellProject | undefined = this.shellLaunchProjects.get(projectId);
    if (raw === undefined) {
      return null;
    }
    return toModelSelection(raw.defaultModelSelection);
  }

  /** The model the newest thread ran on; the user's last explicit choice. */
  lastUsedModelSelection(): ModelSelection | null {
    return toModelSelection(this.newestThreadSelection);
  }

  /** A thread's own model selection, from the shell row that carried it. */
  modelSelectionForThread(threadId: string): ModelSelection | null {
    const hint: RawShellThread | undefined = this.shellLaunchThreadHints.get(threadId);
    if (hint === undefined) {
      return null;
    }
    return toModelSelection(hint.modelSelection);
  }

  /**
   * iOS reportedModelSelection: options the active provider thread last reported.
   * Composer uses these to fill trait gaps the picker left unset.
   */
  reportedModelSelectionForActiveThread(): ModelSelection | null {
    return this.activeReportedModelSelection;
  }

  /** The runtime mode a fresh thread starts with; the last thread's mode or the default. */
  launchRuntimeMode(): string {
    return this.defaultRuntimeMode;
  }

  /** A thread's own runtime mode; the launcher's default when the shell row has none. */
  runtimeModeForThread(threadId: string): string {
    const hint: RawShellThread | undefined = this.shellLaunchThreadHints.get(threadId);
    if (hint !== undefined && typeof hint.runtimeMode === 'string' && hint.runtimeMode.length > 0) {
      return hint.runtimeMode;
    }
    return this.defaultRuntimeMode;
  }

  /** Where a new task starts: this thread's project, then the newest thread's, then any. */
  preferredProjectId(): string | null {
    const activeId: string | null = this.activeThreadId;
    if (activeId !== null) {
      const activeProjectId: string | null = this.knownProjectId(this.projectIdForThread(activeId));
      if (activeProjectId !== null) {
        return activeProjectId;
      }
    }
    const launchId: string | null = this.knownProjectId(this.launchProjectId());
    if (launchId !== null) {
      return launchId;
    }
    const known: ProjectSummary[] = this.projects();
    if (known.length > 0) {
      return known[0].id;
    }
    return null;
  }

  /** A project id from an old thread can outlive the project itself. */
  private knownProjectId(projectId: string | null): string | null {
    if (projectId === null) {
      return null;
    }
    const raw: RawShellProject | undefined = this.shellLaunchProjects.get(projectId);
    if (raw === undefined) {
      return null;
    }
    if (raw.archivedAt !== undefined && raw.archivedAt !== null) {
      return null;
    }
    return projectId;
  }

  /**
   * The models a user can pick. `server.getConfig` is the only wire route to the
   * provider catalog; `server.getSettings` carries no models.
   */
  async modelOptions(projectId?: string): Promise<ModelOption[]> {
    if (!this.modelOptionsLoaded) {
      await this.refreshModelOptions();
    }
    const all: ModelOption[] = this.modelOptionsCache;
    const target: string = projectId !== undefined ? projectId.trim() : '';
    if (target.length === 0) {
      return all.slice();
    }
    const out: ModelOption[] = [];
    for (let i: number = 0; i < all.length; i++) {
      if (this.isProviderEnabledForProject(all[i].provider, target)) {
        out.push(all[i]);
      }
    }
    return out;
  }

  private async readPairedConfig(): Promise<RawServerConfigEntry | null> {
    const client: RpcClient = this.client;
    const sequence: number = ++this.configReadSequence;
    const raw: object = await client.request(METHOD_GET_CONFIG, EMPTY_PAYLOAD);
    if (this.closed || client !== this.client) {
      return null;
    }
    const config: RawServerConfigEntry = raw as RawServerConfigEntry;
    if (sequence === this.configReadSequence) {
      const catalog: Map<string, ThreadListProviderVisual> = buildThreadListProviderCatalog(config.providers);
      const key: string = JSON.stringify(Array.from(catalog.values()));
      if (key !== this.listProvidersKey) {
        this.listProvidersKey = key;
        this.listProviders = catalog;
        this.emitThreadsChanged();
      }
    }
    return config;
  }

  async refreshModelOptions(): Promise<ModelOption[]> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const config: RawServerConfigEntry | null = await this.readPairedConfig();
    if (config === null) {
      return this.modelOptionsCache.slice();
    }
    const prevMode: string = this.serverDefaultThreadEnvMode;
    const prevOrigin: boolean = this.serverNewWorktreesStartFromOrigin;
    const prevSettings: RawServerSettingsEntry | undefined = this.modelOptionsSettings;
    const prevOverrides: Record<string, RawProjectOverrideEntry> | undefined =
      prevSettings !== undefined ? prevSettings.projectSettingsOverrides : undefined;
    const prevDefaultScripts: RawProjectScript[] | undefined =
      prevSettings !== undefined ? prevSettings.defaultProjectScripts : undefined;
    const prevScriptOverrides: Record<string, RawProjectScript[] | null> | undefined =
      prevSettings !== undefined ? prevSettings.projectScriptOverrides : undefined;
    const prevFolded: boolean = prevSettings !== undefined && prevSettings.projectSettingsFolded === true;
    this.threadStopSupported = config.environment?.capabilities?.threadStop === true;
    this.freshContextSupported = config.environment?.capabilities?.freshContext === true;
    this.sideChatsSupported = config.environment?.capabilities?.sideChats === true;
    this.triageSupported = config.environment?.capabilities?.triage === true;
    const envLabel: string = config.environment !== undefined ? trimmedText(config.environment.label) : '';
    this.serverEnvironmentLabel = envLabel;
    // contracts resolveEnvironmentMachineKind: settings.environmentIcon ?? platform.machine ?? "server".
    const icon: string = typeof config.settings?.environmentIcon === 'string' ? config.settings.environmentIcon : '';
    const machine: string = typeof config.environment?.platform?.machine === 'string'
      ? config.environment.platform.machine : '';
    this.serverMachineKind = icon.length > 0 ? icon : machine;
    this.slashMenuCache = buildSlashMenuItems(config);
    this.slashMenuConfig = config;
    this.modelOptionsSettings = config.settings;
    this.noteSnoozePresets(config.settings);
    this.serverDefaultThreadEnvMode = normalizeThreadEnvMode(
      config.settings !== undefined ? config.settings.defaultThreadEnvMode : undefined,
    );
    this.serverNewWorktreesStartFromOrigin = config.settings !== undefined &&
      config.settings.newWorktreesStartFromOrigin === false
      ? false
      : true;
    this.modelOptionsCache = buildModelOptions(config);
    this.modelOptionsLoaded = true;
    const nextOverrides: Record<string, RawProjectOverrideEntry> | undefined =
      config.settings !== undefined ? config.settings.projectSettingsOverrides : undefined;
    const nextDefaultScripts: RawProjectScript[] | undefined =
      config.settings !== undefined ? config.settings.defaultProjectScripts : undefined;
    const nextScriptOverrides: Record<string, RawProjectScript[] | null> | undefined =
      config.settings !== undefined ? config.settings.projectScriptOverrides : undefined;
    const nextFolded: boolean = config.settings !== undefined && config.settings.projectSettingsFolded === true;
    const scriptsSettingsChanged: boolean =
      prevFolded !== nextFolded ||
      JSON.stringify(prevDefaultScripts ?? null) !== JSON.stringify(nextDefaultScripts ?? null) ||
      JSON.stringify(prevScriptOverrides ?? null) !== JSON.stringify(nextScriptOverrides ?? null);
    if (
      prevMode !== this.serverDefaultThreadEnvMode ||
      prevOrigin !== this.serverNewWorktreesStartFromOrigin ||
      prevOverrides !== nextOverrides ||
      scriptsSettingsChanged
    ) {
      this.emitThreadsChanged();
    }
    return this.modelOptionsCache.slice();
  }

  /** Friendly server label from getConfig.environment.label (empty when unset). */
  environmentLabel(): string {
    return this.serverEnvironmentLabel;
  }

  /**
   * Read the environment descriptor and row identities from the existing config read.
   * A peer's store never opens the composer and still needs both.
   */
  async loadMachineKind(): Promise<void> {
    if (this.closed) {
      return;
    }
    const config: RawServerConfigEntry | null = await this.readPairedConfig();
    if (config === null) {
      return;
    }
    this.noteSnoozePresets(config.settings);
    const label: string = config.environment !== undefined ? trimmedText(config.environment.label) : '';
    if (label.length > 0) {
      this.serverEnvironmentLabel = label;
    }
    const icon: string = typeof config.settings?.environmentIcon === 'string' ? config.settings.environmentIcon : '';
    const machine: string = typeof config.environment?.platform?.machine === 'string'
      ? config.environment.platform.machine : '';
    this.serverMachineKind = icon.length > 0 ? icon : machine;
  }

  private noteSnoozePresets(settings: RawServerSettingsEntry | undefined): void {
    if (settings !== undefined && Array.isArray(settings.snoozePresets)) {
      this.snoozePresetSettings = settings.snoozePresets;
      this.snoozePresetsEpoch += 1;
      this.emitThreadsChanged();
    }
  }

  snoozePresets(): SnoozePresetSettingWire[] | undefined {
    return this.snoozePresetSettings;
  }

  /** EnvironmentMachineKind from getConfig; "server" until the config arrives, like iOS. */
  machineKind(): string {
    return this.serverMachineKind.length > 0 ? this.serverMachineKind : 'server';
  }

  /**
   * Skills + slash commands for the composer Skills panel.
   * When providerInstanceId is set, prefer that provider's rows but keep built-ins.
   */
  /** Read-scoped on the already paired Desktop. No secret reload or model refresh flags. */
  async refreshThreadSlashMenu(instanceId: string, cwd: string): Promise<ProviderSlashMenuItem[] | null> {
    if (this.closed || instanceId.length === 0 || cwd.length === 0) {
      return null;
    }
    const request: ProviderWorkspaceRefreshInput = { instanceId: instanceId, cwd: cwd };
    const raw: object = await this.client.request('server.refreshProviders', request);
    if (this.closed) {
      return null;
    }
    const config: RawServerConfigEntry = raw as RawServerConfigEntry;
    const providers: RawProviderEntry[] | undefined = config.providers;
    if (!Array.isArray(providers) || !providers.some((provider: RawProviderEntry): boolean =>
      trimmedText(provider.instanceId) === instanceId)) {
      return null;
    }
    return buildSlashMenuItems(config, instanceId, cwd);
  }

  slashMenuItems(providerInstanceId?: string, cwd?: string): ProviderSlashMenuItem[] {
    if (!this.modelOptionsLoaded) {
      return [];
    }
    const target: string = providerInstanceId !== undefined ? providerInstanceId.trim() : '';
    if (target.length === 0) {
      return this.slashMenuCache.slice();
    }
    if (this.slashMenuConfig === undefined) {
      return [];
    }
    return buildSlashMenuItems(this.slashMenuConfig, target, cwd ?? '');
  }

  /**
   * The model a new task starts with: the explicit pick, then the project's
   * default, then the last used one, then a catalog default.
   */
  resolveNewTaskModelSelection(
    projectId: string,
    options: ModelOption[],
    draftSelection?: ModelSelection,
  ): ModelSelection | null {
    if (draftSelection !== undefined) {
      return draftSelection;
    }
    const projectDefault: ModelSelection | null = this.defaultModelSelectionForProject(projectId);
    if (projectDefault !== null && selectionIsOffered(options, projectDefault)) {
      return projectDefault;
    }
    const sticky: ModelSelection | null = this.lastUsedModelSelection();
    if (sticky !== null && selectionIsOffered(options, sticky)) {
      return sticky;
    }
    for (let i: number = 0; i < options.length; i++) {
      if (options[i].isDefault && !options[i].unavailable && !options[i].isLegacy && options[i].isHidden !== true) {
        return options[i].selection;
      }
    }
    for (let i: number = 0; i < options.length; i++) {
      if (!options[i].unavailable && !options[i].isLegacy && options[i].isHidden !== true) {
        return options[i].selection;
      }
    }
    return null;
  }

  /**
   * Starts a thread with its first message in one call, the way iOS submits a
   * draft: the server creates the thread and dispatches the prompt together.
   */
  async launchThreadWithInitialMessage(input: LaunchThreadInput): Promise<string> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const projectId: string = input.projectId.trim();
    if (projectId.length === 0) {
      throw new Error('Select a project');
    }
    const text: string = input.text.trim();
    const attachments: object[] = input.attachments !== undefined ? input.attachments : [];
    if (text.length === 0 && attachments.length === 0) {
      throw new Error('The message must not be empty');
    }
    const requestedMode: string = input.workspaceMode !== undefined ? input.workspaceMode.trim() : '';
    const requestedBranch: string = input.branch !== undefined ? input.branch.trim() : '';
    const requestedWorktree: string = input.worktreePath !== undefined ? input.worktreePath.trim() : '';
    let strategy: LaunchThreadWorkspaceStrategy = { type: 'root' };
    if (input.workspaceStrategy !== undefined) {
      strategy = input.workspaceStrategy;
    } else if (requestedMode === 'worktree') {
      // A new worktree's base ref; the server generates and later names its branch.
      strategy = { type: 'worktree', baseRef: requestedBranch.length > 0 ? requestedBranch : 'HEAD' };
      if (input.startFromOrigin === true) {
        strategy.startFromOrigin = true;
      }
    } else if (requestedWorktree.length > 0) {
      // A branch already checked out in another worktree runs there, not in the project root.
      strategy = { type: 'existing_worktree', worktreePath: requestedWorktree };
      if (requestedBranch.length > 0) {
        strategy.branch = requestedBranch;
      }
    } else if (requestedBranch.length > 0) {
      // The checkout was switched by the explicit branch pick; record that branch.
      strategy = { type: 'root', branch: requestedBranch };
    }
    const initialMessage: LaunchThreadInitialMessage = {
      text: text,
      messageId: randomUuidV4(),
      attachments: attachments,
    };
    const resolvedTitle: string = input.title !== undefined && input.title.trim().length > 0
      ? input.title.trim()
      : (text.length > 0 ? titleSeedFrom(text) : 'New thread');
    const payload: LaunchThreadPayload = {
      commandId: randomUuidV4(),
      creationSource: 'mobile',
      projectId: projectId,
      title: resolvedTitle,
      generateTitle: true,
      modelSelection: input.modelSelection,
      runtimeMode: input.runtimeMode !== undefined ? input.runtimeMode : this.defaultRuntimeMode,
      interactionMode: input.interactionMode !== undefined
        ? input.interactionMode
        : this.defaultInteractionMode,
      workspaceStrategy: strategy,
      initialMessage: initialMessage,
    };
    try {
      const result: object = await this.client.request(METHOD_LAUNCH_THREAD, payload);
      const wire: LaunchThreadResultWire = result as LaunchThreadResultWire;
      if (typeof wire.threadId === 'string' && wire.threadId.length > 0) {
        return wire.threadId;
      }
      throw new Error('launchThread returned no threadId');
    } catch (caught) {
      throw new Error(formatErrorMessage(caught as Object));
    }
  }

  observeProjectClone(
    projectId: string, onUpdate: (update: ProjectCloneUpdate) => void,
  ): () => void {
    if (this.closed) return (): void => {};
    const sub: RpcSubscription<ProjectCloneStatusRow[]> =
      this.client.subscribe<ProjectCloneStatusRow[]>('subscribeProjectClones', EMPTY_PAYLOAD);
    let watching: boolean = true;
    const close: () => void = (): void => {
      if (!watching) return;
      watching = false;
      sub.interrupt();
    };
    sub.onChunk((rows: ProjectCloneStatusRow[]): void => {
      if (!watching || this.closed || !Array.isArray(rows)) return;
      const update: ProjectCloneUpdate | null = projectCloneUpdateFor(rows, projectId);
      if (update === null) return;
      onUpdate(update);
      if (update.phase !== 'running') close();
    });
    sub.done.then((): void => {
      if (!watching || this.closed) return;
      watching = false;
      onUpdate({ phase: 'unavailable', percent: -1 });
    }).catch((): void => {
      if (!watching || this.closed) return;
      watching = false;
      onUpdate({ phase: 'unavailable', percent: -1 });
    });
    return close;
  }

  /** Add or start a clone only on this owner's authenticated Desktop socket. */
  async addProjectSource(input: ProjectSourceInput): Promise<ProjectSourceResult> {
    if (this.closed) throw new Error('The connection has closed.');
    const problem: string = projectSourceProblem(input);
    if (problem.length > 0) throw new Error(problem);
    const workspaceRoot: string = projectSourcePath(input.path);
    const projectId: string = randomUuidV4();
    const title: string = projectSourceTitle(workspaceRoot);
    if (input.mode === 'clone') {
      const payload: ProjectCloneStartWire = {
        projectId: projectId,
        title: title,
        createdAt: new Date().toISOString(),
        remoteUrl: projectSourceRemote(input.remoteUrl),
        destinationPath: workspaceRoot,
      };
      const result: ProjectSourceReplyWire =
        (await this.client.request('projectClone.start', payload)) as ProjectSourceReplyWire;
      if (result.projectId !== projectId) throw new Error('The clone was not confirmed by this Desktop.');
      return { projectId: projectId, cloneStarted: true };
    }
    const mutation: ProjectCreateSourceWire = {
      type: 'project.create',
      commandId: randomUuidV4(),
      projectId: projectId,
      title: title,
      workspaceRoot: workspaceRoot,
      createWorkspaceRootIfMissing: input.mode === 'create',
      defaultModelSelection: null,
    };
    const result: ProjectSourceReplyWire =
      (await this.client.request('projects.mutate', mutation)) as ProjectSourceReplyWire;
    if (result.id !== projectId) throw new Error('The project was not confirmed by this Desktop.');
    return { projectId: projectId, cloneStarted: false };
  }

  /**
   * The server's "no project" scratch project, created on first use. Its shell row
   * arrives with the next delta; a local hint keeps the draft openable meanwhile.
   */
  supportsTriage(): boolean {
    return !this.closed && this.triageSupported;
  }

  async ensureScratchProject(): Promise<string> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const raw: object = await this.client.request(METHOD_ENSURE_SCRATCH, EMPTY_PAYLOAD);
    const wire: EnsureScratchResultWire = raw as EnsureScratchResultWire;
    const projectId: string = typeof wire.projectId === 'string' ? wire.projectId.trim() : '';
    if (projectId.length === 0) {
      throw new Error('ensureScratch returned no projectId');
    }
    if (!this.shellLaunchProjects.has(projectId)) {
      const hint: RawShellProject = { id: projectId, title: 'No project', workspaceRoot: '' };
      this.shellLaunchProjects.set(projectId, hint);
    }
    return projectId;
  }

  /**
   * iOS ThreadSettingsSheet toggleFavorite → server.updateSettings setModelFavorites.
   * Optimistically flips the cached catalog so the star updates before the next getConfig.
   */
  async toggleModelFavorite(provider: string, model: string, favorite: boolean): Promise<void> {
    const instanceId: string = provider.trim();
    const slug: string = model.trim();
    if (instanceId.length === 0 || slug.length === 0) {
      return;
    }
    const key: string = `${instanceId}:${slug}`;
    // Optimistic: rebuild the matching cache row so ArkTS sees a fresh object.
    const rebuilt: ModelOption[] = [];
    for (let i: number = 0; i < this.modelOptionsCache.length; i++) {
      const row: ModelOption = this.modelOptionsCache[i];
      if (row.key === key) {
        const copy: ModelOption = {
          key: row.key,
          label: row.label,
          subtitle: row.subtitle,
          provider: row.provider,
          providerKey: row.providerKey,
          providerLabel: row.providerLabel,
          providerDriver: row.providerDriver,
          providerIconUrl: row.providerIconUrl,
          selection: row.selection,
          isDefault: row.isDefault,
          isLegacy: row.isLegacy,
          unavailable: row.unavailable,
          isUnavailable: row.isUnavailable,
          isFavorite: favorite,
          isHidden: row.isHidden,
          canHide: row.canHide,
          supportedRuntimeModes: row.supportedRuntimeModes,
          optionDescriptors: row.optionDescriptors,
        };
        rebuilt.push(copy);
      } else {
        rebuilt.push(row);
      }
    }
    this.modelOptionsCache = rebuilt;
    if (this.modelOptionsSettings !== undefined) {
      const prev: RawModelFavoriteEntry[] =
        this.modelOptionsSettings.favorites !== undefined && this.modelOptionsSettings.favorites !== null
          ? this.modelOptionsSettings.favorites.slice()
          : [];
      const next: RawModelFavoriteEntry[] = [];
      for (let i: number = 0; i < prev.length; i++) {
        const fav: RawModelFavoriteEntry = prev[i];
        const p: string = typeof fav.provider === 'string' ? fav.provider : '';
        const m: string = typeof fav.model === 'string' ? fav.model : '';
        if (!(p === instanceId && m === slug)) {
          next.push(fav);
        }
      }
      if (favorite) {
        next.push({ provider: instanceId, model: slug });
      }
      this.modelOptionsSettings.favorites = next;
    }
    // Matches contracts ServerSettingsPatch.setModelFavorites.
    const favoriteEntry: ModelFavoriteToggleEntry = {
      provider: instanceId,
      model: slug,
      favorite: favorite,
    };
    const favorites: ModelFavoriteToggleEntry[] = [favoriteEntry];
    const patchObject: ModelFavoriteSettingsPatch = {
      setModelFavorites: favorites,
    };
    const payload: UpdateSettingsRpcPayload = {
      patch: patchObject,
    };
    await this.client.request('server.updateSettings', payload);
  }

  /**
   * iOS ThreadSettingsSheet toggleHidden -> server.updateSettings setModelsHidden.
   */
  async toggleModelHidden(provider: string, model: string, hidden: boolean): Promise<void> {
    const instanceId: string = provider.trim();
    const slug: string = model.trim();
    if (instanceId.length === 0 || slug.length === 0) {
      return;
    }
    const key: string = `${instanceId}:${slug}`;
    const rebuilt: ModelOption[] = [];
    for (let i: number = 0; i < this.modelOptionsCache.length; i++) {
      const row: ModelOption = this.modelOptionsCache[i];
      if (row.key === key) {
        const copy: ModelOption = {
          key: row.key,
          label: row.label,
          subtitle: row.subtitle,
          provider: row.provider,
          providerKey: row.providerKey,
          providerLabel: row.providerLabel,
          providerDriver: row.providerDriver,
          providerIconUrl: row.providerIconUrl,
          selection: row.selection,
          isDefault: row.isDefault,
          isLegacy: row.isLegacy,
          unavailable: row.unavailable,
          isUnavailable: row.isUnavailable,
          isFavorite: row.isFavorite,
          isHidden: hidden,
          canHide: row.canHide,
          supportedRuntimeModes: row.supportedRuntimeModes,
          optionDescriptors: row.optionDescriptors,
        };
        rebuilt.push(copy);
      } else {
        rebuilt.push(row);
      }
    }
    this.modelOptionsCache = rebuilt;
    if (this.modelOptionsSettings !== undefined) {
      const prefs: Record<string, RawModelPreferencesEntry> =
        this.modelOptionsSettings.providerModelPreferences !== undefined &&
        this.modelOptionsSettings.providerModelPreferences !== null
          ? this.modelOptionsSettings.providerModelPreferences
          : {};
      const currentPref: RawModelPreferencesEntry = prefs[instanceId] !== undefined ? prefs[instanceId] : {};
      const prevHidden: string[] = Array.isArray(currentPref.hiddenModels) ? currentPref.hiddenModels.slice() : [];
      const nextHidden: string[] = [];
      for (let i: number = 0; i < prevHidden.length; i++) {
        if (prevHidden[i] !== slug) {
          nextHidden.push(prevHidden[i]);
        }
      }
      if (hidden) {
        nextHidden.push(slug);
      }
      prefs[instanceId] = {
        hiddenModels: nextHidden,
        modelOrder: currentPref.modelOrder,
      };
      this.modelOptionsSettings.providerModelPreferences = prefs;
    }
    const hiddenEntry: ModelHiddenToggleEntry = {
      provider: instanceId,
      model: slug,
      hidden: hidden,
    };
    const patchObject: ModelHiddenSettingsPatch = {
      setModelsHidden: [hiddenEntry],
    };
    const payload: UpdateHiddenSettingsRpcPayload = {
      patch: patchObject,
    };
    await this.client.request('server.updateSettings', payload);
  }

  /** Switches the model of an existing thread; the server owns the change. */
  async setThreadModelSelection(threadId: string, modelSelection: ModelSelection): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0) {
      throw new Error('threadId must not be empty');
    }
    const command: ModelSelectionCommand = {
      type: 'thread.model-selection.set',
      commandId: randomUuidV4(),
      threadId: trimmed,
      modelSelection: modelSelection,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  async setThreadRuntimeMode(threadId: string, runtimeMode: string): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0 || runtimeMode.length === 0) {
      throw new Error('threadId and runtimeMode must not be empty');
    }
    const command: RuntimeModeCommand = {
      type: 'thread.runtime-mode.set',
      commandId: randomUuidV4(),
      threadId: trimmed,
      runtimeMode: runtimeMode,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /**
   * Only an interruptible run can be stopped, as on iOS. A queued seat is released with
   * Resume, and a waiting run is answered rather than stopped. The thread-level stop stays
   * as the fallback for a projection that omitted the run record.
   */
  supportsFreshContext(): boolean {
    return this.freshContextSupported;
  }

  supportsSideChats(): boolean {
    return this.sideChatsSupported;
  }

  activeThreadIsSideChatThread(): boolean {
    const id: string | null = this.activeThreadId;
    if (id === null || id.length === 0) {
      return false;
    }
    return this.sideChatThreadIds.indexOf(id) >= 0;
  }

  canStopCurrentThread(): boolean {
    return this.activeRunId !== null ||
      (this.threadStopSupported && isInterruptibleRunStatus(this.activeThreadStatusValue));
  }

  /**
   * Composer contract: a stop was requested and the run has not settled.
   * While true the composer should show a stopping state and not dispatch another stop;
   * the thread status itself stays whatever the server last reported.
   */
  isStopPending(): boolean {
    return this.stopPendingValue;
  }

  hasMoreHistory(): boolean {
    // A cursor only exists while the server still has older rows to hand out.
    return this.api !== undefined && this.historyCursorValue !== null;
  }

  /** True while an older history page is on the wire, so the UI can hold the control. */
  isLoadingHistory(): boolean {
    return this.historyLoadingValue;
  }

  /** The requests this thread's run is waiting on; only pending ones are listed. */
  pendingRuntimeRequests(): PendingRuntimeRequestView[] {
    const out: PendingRuntimeRequestView[] = [];
    this.runtimeRequestMap.forEach((request: RawRuntimeRequest) => {
      const view: PendingRuntimeRequestView | null = this.toPendingRequestView(request);
      if (view !== null) {
        out.push(view);
      }
    });
    out.sort((a: PendingRuntimeRequestView, b: PendingRuntimeRequestView) =>
      compareIsoAsc(a.createdAt, b.createdAt));
    return out;
  }

  /** The plan the run proposed and still waits for; null when there is none. */
  activeProposedPlan(): ProposedPlanView | null {
    let active: RawPlanArtifact | null = null;
    let draft: RawPlanArtifact | null = null;
    const plans: RawPlanArtifact[] = Array.from(this.planMap.values());
    for (let i: number = 0; i < plans.length; i++) {
      const plan: RawPlanArtifact = plans[i];
      if (plan.kind !== 'proposed_plan') {
        continue;
      }
      if (plan.status === 'active') {
        active = plan;
        break;
      }
      if (plan.status === 'draft') {
        draft = plan;
      }
    }
    const chosen: RawPlanArtifact | null = active !== null ? active : draft;
    return chosen === null ? null : toProposedPlanView(chosen);
  }

  /** The steps of the run's todo list; empty when it has none. */
  activeTodoSteps(): TodoStepView[] {
    let active: RawPlanArtifact | null = null;
    let draft: RawPlanArtifact | null = null;
    const plans: RawPlanArtifact[] = Array.from(this.planMap.values());
    for (let i: number = 0; i < plans.length; i++) {
      const plan: RawPlanArtifact = plans[i];
      if (plan.kind !== 'todo_list') {
        continue;
      }
      if (plan.status === 'active') {
        active = plan;
        break;
      }
      if (plan.status === 'draft') {
        draft = plan;
      }
    }
    const chosen: RawPlanArtifact | null = active !== null ? active : draft;
    return chosen === null ? [] : toTodoStepViews(chosen.steps);
  }

  /** The messages the user queued behind the active run, in queue order. */
  queuedRuns(): QueuedRunView[] {
    const out: QueuedRunView[] = [];
    this.queuedRunMap.forEach((run: RawRunRecord) => {
      const runId: string = safeString(run.id);
      if (runId.length === 0) {
        return;
      }
      const messageId: string = safeString(run.userMessageId);
      out.push({
        runId: runId,
        messageId: messageId,
        ordinal: safeInt(run.ordinal),
        queuePosition: safeInt(run.queuePosition),
        status: safeString(run.status),
        held: run.queueHeld === true,
        requestedAt: safeString(run.requestedAt),
        text: this.messageTextById.get(messageId) ?? '',
      });
    });
    out.sort((a: QueuedRunView, b: QueuedRunView) => {
      if (a.queuePosition !== b.queuePosition) {
        return a.queuePosition - b.queuePosition;
      }
      return a.ordinal - b.ordinal;
    });
    return out;
  }

  /** The run the composer may steer; a queued seat is not an open turn. */
  canSteerActiveTurn(): boolean {
    return this.steerableRunId() !== null;
  }

  /** The active run when steering it is meaningful; null while only a queue waits. */
  private steerableRunId(): string | null {
    return this.activeTurnRunId;
  }

  /** The queue waits for the user before it runs the next message. */
  canResumeQueue(): boolean {
    return this.queuePausedValue;
  }

  queueCount(): number {
    return this.queuedRunMap.size;
  }

  /**
   * How many turns this thread has had. A checkpoint names the run ordinal it
   * belongs to, so a checkpointed thread counts its turns; otherwise the runs do.
   */
  currentThreadTurnCount(): number {
    let checkpointTurn: number = 0;
    this.checkpointMap.forEach((checkpoint: RawCheckpoint) => {
      const ordinal: number = safeInt(checkpoint.appRunOrdinal);
      if (ordinal > checkpointTurn) {
        checkpointTurn = ordinal;
      }
    });
    return checkpointTurn > 0 ? checkpointTurn : this.activeThreadTurnCountValue;
  }

  /** The branch this thread works on; empty when it has none. */
  currentThreadBranch(): string {
    if (this.activeThreadBranchValue.length > 0) {
      return this.activeThreadBranchValue;
    }
    const threadId: string | null = this.activeThreadId;
    if (threadId === null) {
      return '';
    }
    let summary: ThreadSummary | undefined = this.threadMap.get(threadId);
    if (summary === undefined) {
      summary = this.archivedThreadMap.get(threadId);
    }
    return summary !== undefined ? summary.branch : '';
  }

  /** Every command this thread ran, so the terminal page can list them. */
  currentThreadCommandItems(): CommandExecutionItemView[] {
    const out: CommandExecutionItemView[] = [];
    const threadId: string | null = this.activeThreadId;
    for (let i = 0; i < this.messageOrder.length; i++) {
      const message: ThreadMessage | undefined = this.messageMap.get(this.messageOrder[i]);
      if (message === undefined || message.itemType !== 'command_execution') {
        continue;
      }
      // Inherited rows belong to a child thread's own transcript.
      if (message.sourceThreadId !== undefined && message.sourceThreadId !== threadId) {
        continue;
      }
      out.push({
        itemId: message.id,
        label: firstLine(message.text),
        status: message.status !== undefined ? message.status : '',
      });
    }
    return out;
  }

  /** The archived threads; the list shows the active ones only. */
  archivedThreads(): ThreadSummary[] {
    const out: ThreadSummary[] = [];
    this.archivedThreadMap.forEach((summary: ThreadSummary) => {
      if (summary.archivedAt.length > 0) {
        out.push(this.presentThreadProvider(summary));
      }
    });
    out.sort((a: ThreadSummary, b: ThreadSummary) => compareIsoDesc(a.updatedAt, b.updatedAt));
    return out;
  }

  activeContextUsedTokens(): number {
    return this.activeContextTokens;
  }

  messages(): ThreadMessage[] {
    const out: ThreadMessage[] = [];
    for (let i: number = 0; i < this.messageOrder.length; i++) {
      const msg: ThreadMessage | undefined = this.messageMap.get(this.messageOrder[i]);
      if (msg === undefined) {
        continue;
      }
      // Each turn item keeps its own row: the feed groups a run's work itself, and a
      // merged reasoning block could no longer expand per step.
      out.push(this.withLiveSubagent(msg));
    }
    return out;
  }

  private ingestLiveSubagent(agent: RawSubagent): boolean {
    if (agent === null || typeof agent !== 'object' || this.activeThreadId === null ||
      agent.threadId !== this.activeThreadId ||
      typeof agent.id !== 'string' || agent.id.length === 0 ||
      typeof agent.status !== 'string' || agent.status.length === 0 ||
      typeof agent.updatedAt !== 'string') {
      return false;
    }
    const timestamp: number = Date.parse(agent.updatedAt);
    const prior: RawSubagent | undefined = this.liveSubagents.get(agent.id);
    if (!Number.isFinite(timestamp) || (prior?.updatedAt !== undefined && timestamp < Date.parse(prior.updatedAt))) {
      return false;
    }
    this.liveSubagents.set(agent.id, agent);
    return true;
  }

  private withLiveSubagent(msg: ThreadMessage): ThreadMessage {
    if (msg.role !== 'system' || msg.itemType !== 'subagent' || msg.subagentId === undefined) {
      return msg;
    }
    const live: RawSubagent | undefined = this.liveSubagents.get(msg.subagentId);
    if (live === undefined || live.threadId !== this.activeThreadId ||
      live.status === undefined || live.updatedAt === undefined) {
      return msg;
    }
    // Match iOS's subagent group: live status/elapsed/details are looked up
    // by the roster id, falling back to the item for fields it does not have.
    // ArkTS requires named fields. Preserve the original item/child route
    // and run grouping, without mutating the stored transcript row.
    return {
      id: msg.id,
      role: msg.role,
      text: msg.text,
      createdAt: msg.createdAt,
      updatedAt: live.updatedAt,
      pending: isActiveTurnItemStatus(live.status),
      itemType: msg.itemType,
      status: msg.status,
      sourceThreadId: msg.sourceThreadId,
      senderThreadId: msg.senderThreadId,
      subagentId: msg.subagentId,
      subagentTitle: msg.subagentTitle,
      subagentStatus: live.status,
      providerTurnId: msg.providerTurnId,
      subagentDriver: msg.subagentDriver,
      subagentRunsOn: msg.subagentRunsOn,
      subagentStartedAt: live.startedAt ?? msg.subagentStartedAt,
      subagentCompletedAt: live.completedAt ?? msg.subagentCompletedAt,
      subagentDetail: live.result ?? live.progress ?? msg.subagentDetail,
      subagentModel: live.model ?? live.modelSelection?.model ?? msg.subagentModel,
      subagentEffort: live.modelSelection?.reasoningEffort ?? live.modelSelection?.effort ?? msg.subagentEffort,
      runId: msg.runId,
      runStartedAt: msg.runStartedAt,
      runCompletedAt: msg.runCompletedAt,
      runStatus: msg.runStatus,
    };
  }

  onMessagesChanged(handler: () => void): void {
    this.messagesChangedHandlers.push(handler);
  }

  onError(handler: (message: string) => void): void {
    this.errorHandlers.push(handler);
  }

  /**
   * Sends a message. With an active run the message steers it, queues behind it,
   * or starts a new turn, depending on the mode.
   */
  async sendMessage(
    text: string,
    mode?: SendMessageMode,
    attachments?: object[],
    freshContext?: boolean,
  ): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const threadId: string | null = this.activeThreadId;
    if (threadId === null || threadId.length === 0) {
      throw new Error('Select a thread first');
    }
    const trimmed: string = text.trim();
    const attachmentList: object[] = attachments !== undefined ? attachments : [];
    if (trimmed.length === 0 && attachmentList.length === 0) {
      throw new Error('The message must not be empty');
    }
    const commandId: string = randomUuidV4();
    const messageId: string = randomUuidV4();
    const optimistic: ThreadMessage = {
      id: messageId,
      role: 'user',
      // An attachment-only send has no prose; the bubble shows its attachment rows.
      text: trimmed.length > 0 ? text : '',
      createdAt: new Date().toISOString(),
      pending: true,
    };
    if (freshContext === true) {
      optimistic.freshContext = true;
    }
    const optimisticAttachments: ThreadAttachment[] = toThreadAttachments(attachmentList);
    if (optimisticAttachments.length > 0) {
      optimistic.attachments = optimisticAttachments;
    }
    this.upsertMessage(optimistic);
    this.optimisticUserIds.push(messageId);
    this.emitMessagesChanged();

    const activeRunId: string | null = this.steerableRunId();
    let dispatchMode: MessageDispatchMode = { type: 'start_immediately' };
    if (activeRunId !== null) {
      if (mode === 'steer') {
        dispatchMode = { type: 'steer_active', targetRunId: activeRunId };
      } else if (mode === 'queue') {
        dispatchMode = { type: 'queue_after_active' };
      }
    }
    const command: object = buildMessageDispatchCommand({
      threadId: threadId,
      text: text,
      commandId: commandId,
      messageId: messageId,
      attachments: attachments !== undefined ? attachments : [],
      dispatchMode: dispatchMode,
      freshContext: freshContext === true,
    });
    try {
      await this.client.request(METHOD_DISPATCH_COMMAND, command);
      // The server accepted the message; the echo carries the real row from here on.
      const sent: ThreadMessage | undefined = this.messageMap.get(messageId);
      if (sent !== undefined && sent.pending) {
        sent.pending = false;
        this.emitMessagesChanged();
      }
    } catch (caught) {
      const existing: ThreadMessage | undefined = this.messageMap.get(messageId);
      if (existing !== undefined && existing.pending) {
        this.removeMessage(messageId);
        this.emitMessagesChanged();
      }
      this.forgetOptimisticUser(messageId);
      throw new Error(formatErrorMessage(caught as Object));
    }
  }

  /** Drops a sent row the server never took, so it does not linger in the feed. */
  private forgetOptimisticUser(messageId: string): void {
    const next: string[] = [];
    for (let i = 0; i < this.optimisticUserIds.length; i++) {
      if (this.optimisticUserIds[i] !== messageId) {
        next.push(this.optimisticUserIds[i]);
      }
    }
    this.optimisticUserIds = next;
  }

  /** Pins a thread to the top of the list. */
  async pinThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.pin', threadId);
  }

  /** Removes a thread from the pinned list. */
  async unpinThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.unpin', threadId);
  }

  /** Marks a thread settled, as the user closing it does. */
  async settleThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.settle', threadId);
  }

  /** Brings a settled thread back to the active list. */
  async unsettleThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.unsettle', threadId, { reason: 'user' });
  }

  /** Hides a thread until the given time. */
  async snoozeThread(threadId: string, snoozedUntilIso: string): Promise<void> {
    await this.dispatchThreadCommand('thread.snooze', threadId, { snoozedUntil: snoozedUntilIso });
  }

  /** Brings a snoozed thread back now. */
  async unsnoozeThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.unsnooze', threadId, { reason: 'user' });
  }

  /** Moves a thread out of the active list. */
  async archiveThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.archive', threadId);
  }

  /** Brings an archived thread back to the active list. */
  async unarchiveThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.unarchive', threadId);
  }

  /** Deletes a thread. */
  async deleteThread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.delete', threadId);
  }

  /** Marks a thread unread, so the list shows it as new again. */
  async markThreadUnread(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.mark-unread', threadId);
  }

  /**
   * Records that the user opened a thread. Clears Done/unread like iOS `thread.visit`:
   * bump `lastVisitedAt` locally, then dispatch so the shell watermark follows.
   */
  async visitThread(threadId: string, opened: boolean): Promise<void> {
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0) {
      return;
    }
    const visitedAt: string = new Date().toISOString();
    this.applyLocalVisit(trimmed, visitedAt);
    try {
      const extra: ThreadCommandExtra = {
        visitedAt: visitedAt,
        opened: opened,
      };
      await this.dispatchThreadCommand('thread.visit', trimmed, extra);
    } catch (caught) {
      hilog.warn(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'thread.visit failed: %{public}s',
        formatErrorMessage(caught as Object),
      );
    }
  }

  /** Optimistic lastVisitedAt so the Done badge clears before the shell delta returns. */
  private applyLocalVisit(threadId: string, visitedAt: string): void {
    const active: ThreadSummary | undefined = this.threadMap.get(threadId);
    if (active !== undefined) {
      active.lastVisitedAt = visitedAt;
      this.threadMap.set(threadId, active);
      this.emitThreadsChanged();
      return;
    }
    const archived: ThreadSummary | undefined = this.archivedThreadMap.get(threadId);
    if (archived !== undefined) {
      archived.lastVisitedAt = visitedAt;
      this.archivedThreadMap.set(threadId, archived);
      this.emitThreadsChanged();
    }
  }

  /** Renames a thread. */
  async renameThread(threadId: string, title: string): Promise<void> {
    const trimmed: string = title.trim();
    if (trimmed.length === 0) {
      throw new Error('The title must not be empty');
    }
    await this.dispatchThreadCommand('thread.metadata.update', threadId, { title: trimmed });
  }

  /** Asks the server to write a fresh title for a thread. */
  async regenerateThreadTitle(threadId: string): Promise<void> {
    await this.dispatchThreadCommand('thread.metadata.update', threadId, { regenerateTitle: true });
  }

  /**
   * Forks a thread into a new one and returns the new thread's id. Without a run
   * the fork starts from the thread's latest stable point.
   */
  async forkThread(sourceThreadId: string, runId?: string): Promise<string> {
    const source: string = sourceThreadId.trim();
    if (source.length === 0) {
      throw new Error('The source thread is missing');
    }
    const targetThreadId: string = randomUuidV4();
    const sourcePoint: ThreadForkSourcePoint = runId !== undefined && runId.length > 0
      ? { type: 'run', runId: runId }
      : { type: 'latest_stable' };
    const command: ThreadForkCommand = {
      type: 'thread.fork',
      commandId: randomUuidV4(),
      createdBy: 'user',
      creationSource: 'mobile',
      sourceThreadId: source,
      targetThreadId: targetThreadId,
      sourcePoint: sourcePoint,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
    return targetThreadId;
  }

  /**
   * Forks the current thread's latest stable point into a hidden side chat.
   * Returns the new thread id; caller should openThread + send the prompt.
   */
  async forkSideChat(sourceThreadId: string, title?: string): Promise<string> {
    const source: string = sourceThreadId.trim();
    if (source.length === 0) {
      throw new Error('The source thread is missing');
    }
    if (!this.sideChatsSupported) {
      throw new Error("Update this environment's T3 server to use side chats.");
    }
    const targetThreadId: string = randomUuidV4();
    const command: ThreadForkCommand = {
      type: 'thread.fork',
      commandId: randomUuidV4(),
      createdBy: 'user',
      creationSource: 'mobile',
      sourceThreadId: source,
      targetThreadId: targetThreadId,
      sourcePoint: { type: 'latest_stable' },
      sideChat: true,
    };
    if (title !== undefined && title.trim().length > 0) {
      command.title = title.trim();
    } else {
      command.title = 'Side chat';
    }
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
    if (this.sideChatThreadIds.indexOf(targetThreadId) < 0) {
      this.sideChatThreadIds.push(targetThreadId);
    }
    return targetThreadId;
  }

  /** Releases the queue so the next queued message starts. */
  async resumeQueue(): Promise<void> {
    await this.dispatchThreadCommand('queue.resume', this.requireThreadId());
  }

  /** Turns a queued message into a steer for the running turn. */
  async promoteQueuedRunToSteer(queuedRunId: string): Promise<void> {
    const threadId: string = this.requireThreadId();
    const targetRunId: string | null = this.steerableRunId();
    if (targetRunId === null) {
      throw new Error('No run is active to steer');
    }
    const command: QueuedMessagePromoteCommand = {
      type: 'queued-message.promote-to-steer',
      commandId: randomUuidV4(),
      threadId: threadId,
      queuedRunId: queuedRunId,
      targetRunId: targetRunId,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /** Removes a queued message. */
  async cancelQueuedRun(runId: string): Promise<void> {
    const command: QueuedRunCommand = {
      type: 'queued-run.cancel',
      commandId: randomUuidV4(),
      threadId: this.requireThreadId(),
      runId: runId,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /** Rewrites the text of a queued message. */
  async editQueuedRun(runId: string, text: string): Promise<void> {
    const command: QueuedRunEditCommand = {
      type: 'queued-run.edit',
      commandId: randomUuidV4(),
      threadId: this.requireThreadId(),
      runId: runId,
      text: text,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /** Answers an approval request the run is waiting on. */
  async respondApproval(requestId: string, decision: ApprovalDecision, feedback?: string): Promise<void> {
    const command: RuntimeRequestRespondCommand = {
      type: 'runtime-request.respond',
      commandId: randomUuidV4(),
      threadId: this.requireThreadId(),
      requestId: requestId,
      decision: decision,
    };
    if (feedback !== undefined && feedback.length > 0) {
      command.feedback = feedback;
    }
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /** Answers a question the run is waiting on. */
  async respondUserInput(requestId: string, answers: Record<string, Object>): Promise<void> {
    const command: RuntimeRequestRespondCommand = {
      type: 'runtime-request.respond',
      commandId: randomUuidV4(),
      threadId: this.requireThreadId(),
      requestId: requestId,
      answers: answers,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /** Dismisses a question the run asked. */
  async dismissUserInput(requestId: string): Promise<void> {
    const command: UserInputDismissCommand = {
      type: 'thread.user-input.dismiss',
      commandId: randomUuidV4(),
      threadId: this.requireThreadId(),
      requestId: requestId,
    };
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  /** The thread the commands act on; every command names one. */
  private requireThreadId(): string {
    const threadId: string | null = this.activeThreadId;
    if (threadId === null || threadId.length === 0) {
      throw new Error('Select a thread first');
    }
    return threadId;
  }

  /** Sends a thread command with the fields its contract names. */
  private async dispatchThreadCommand(
    type: string,
    threadId: string,
    extra?: ThreadCommandExtra,
  ): Promise<void> {
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0) {
      throw new Error('The thread is missing');
    }
    const command: ThreadCommand = {
      type: type,
      commandId: randomUuidV4(),
      threadId: trimmed,
    };
    if (extra !== undefined) {
      applyThreadCommandExtra(command, extra);
    }
    await this.client.request(METHOD_DISPATCH_COMMAND, command);
  }

  async stopThread(): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const threadId: string | null = this.activeThreadId;
    if (threadId === null || threadId.length === 0) {
      throw new Error('Select a thread first');
    }
    if (this.stopPendingValue || !this.canStopCurrentThread()) {
      return;
    }
    const runId: string | null = this.activeRunId;
    let command: RunInterruptCommand | ThreadStopCommand;
    if (runId !== null) {
      const interrupt: RunInterruptCommand = {
        type: 'run.interrupt',
        commandId: randomUuidV4(),
        threadId: threadId,
        runId: runId,
        holdQueue: true,
      };
      command = interrupt;
    } else {
      const stop: ThreadStopCommand = {
        type: 'thread.stop',
        commandId: randomUuidV4(),
        threadId: threadId,
      };
      command = stop;
    }
    const generation: number = this.openGeneration;
    this.stopPendingValue = true;
    this.stopPendingRunId = runId ?? '';
    this.emitMessagesChanged();
    try {
      await this.client.request(METHOD_DISPATCH_COMMAND, command);
    } catch (caught) {
      if (this.openGeneration === generation && this.activeRunId === runId) {
        this.stopPendingValue = false;
        this.stopPendingRunId = '';
        this.emitMessagesChanged();
      }
      throw new Error(formatErrorMessage(caught as Object));
    }
  }

  /**
   * Reads a turn item whose body the projection withheld. The reply is applied only
   * to the still-open thread and only when it is not older than the row on screen;
   * identical in-flight reads share one request.
   */
  async loadTurnItemDetail(
    displayThreadId: string,
    requestThreadId: string,
    itemId: string,
    revision: string,
  ): Promise<ThreadTurnItemDetailOutcome> {
    if (this.closed) {
      return detailOutcome('unavailable');
    }
    const display: string = displayThreadId.trim();
    const owner: string = requestThreadId.trim();
    const item: string = itemId.trim();
    if (display.length === 0 || owner.length === 0 || item.length === 0) {
      return detailOutcome('stale');
    }
    if (this.activeThreadId !== display) {
      return detailOutcome('unavailable');
    }
    const key: string = `${display}|${owner}|${item}|${revision}`;
    const existing: Promise<ThreadTurnItemDetailOutcome> | undefined =
      this.turnItemDetailRequests.get(key);
    if (existing !== undefined) {
      return existing;
    }
    const request: Promise<ThreadTurnItemDetailOutcome> =
      this.fetchTurnItemDetail(display, owner, item, revision);
    this.turnItemDetailRequests.set(key, request);
    try {
      return await request;
    } finally {
      if (this.turnItemDetailRequests.get(key) === request) {
        this.turnItemDetailRequests.delete(key);
      }
    }
  }

  private async fetchTurnItemDetail(
    displayThreadId: string,
    requestThreadId: string,
    itemId: string,
    revision: string,
  ): Promise<ThreadTurnItemDetailOutcome> {
    const payload: TurnItemDetailInput = {
      threadId: requestThreadId,
      itemId: itemId,
      revision: revision,
    };
    let raw: object = EMPTY_PAYLOAD;
    try {
      raw = await this.requestWithTimeout(METHOD_GET_TURN_ITEM, payload);
    } catch (caught) {
      return detailErrorOutcome(formatErrorMessage(caught as Object));
    }
    if (this.closed || this.activeThreadId !== displayThreadId) {
      return detailOutcome('unavailable');
    }
    const result: TurnItemDetailResult = raw as TurnItemDetailResult;
    const fetched: RawTurnItem | null | undefined = result.item;
    if (fetched === undefined || fetched === null) {
      return detailOutcome('missing');
    }
    if (typeof fetched.threadId === 'string' && fetched.threadId.length > 0 &&
      fetched.threadId !== requestThreadId) {
      return detailOutcome('stale');
    }
    const current: ThreadMessage | undefined = this.messageMap.get(itemId);
    if (current === undefined) {
      return detailOutcome('stale');
    }
    if (isStaleTurnItemDetail(fetched, current)) {
      return detailOutcome('stale');
    }
    const next: ThreadMessage | null = extractTurnItemAsMessage(
      fetched,
      '',
      new Map<string, string>(),
      this.runMap,
    );
    if (next === null) {
      return detailOutcome('stale');
    }
    // A fetched body must not erase the row's run timing, label or better detail.
    if (next.runId === undefined && current.runId !== undefined) {
      next.runId = current.runId;
    }
    if (next.runStartedAt === undefined && current.runStartedAt !== undefined) {
      next.runStartedAt = current.runStartedAt;
    }
    if (next.runCompletedAt === undefined && current.runCompletedAt !== undefined) {
      next.runCompletedAt = current.runCompletedAt;
    }
    if (next.runStatus === undefined && current.runStatus !== undefined) {
      next.runStatus = current.runStatus;
    }
    if (next.text.length === 0 && current.text.length > 0) {
      next.text = current.text;
    }
    if ((next.detail === undefined || next.detail.length === 0) &&
      current.detail !== undefined && current.detail.length > 0) {
      next.detail = current.detail;
    }
    if (next.detail !== undefined && next.detail.length > 0) {
      next.detailOmitted = false;
      this.fetchedDetails.set(next.id, next.detail);
    }
    this.upsertMessage(next);
    this.emitMessagesChanged();
    return detailOutcome('applied');
  }

  private requestWithTimeout(tag: string, payload: object): Promise<object> {
    return new Promise<object>((resolve, reject) => {
      let settled: boolean = false;
      const timerId: number = setTimeout(() => {
        if (settled) {
          return;
        }
        settled = true;
        reject(new Error('Timed out loading output'));
      }, TURN_ITEM_DETAIL_TIMEOUT_MS);
      this.client.request(tag, payload).then((value: object) => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timerId);
        resolve(value);
      }).catch((caught: Object) => {
        if (settled) {
          return;
        }
        settled = true;
        clearTimeout(timerId);
        reject(caught);
      });
    });
  }

  /**
   * Loads one page of older history and puts it in front of the rows on screen.
   * The page carries turn items, so the older messages arrive as their own rows.
   */
  async loadOlderHistory(): Promise<void> {
    const api: EnvironmentApi | undefined = this.api;
    const threadId: string | null = this.activeThreadId;
    const cursor: string | null = this.historyCursorValue;
    if (api === undefined || threadId === null || cursor === null) {
      return;
    }
    if (this.historyLoadingValue) {
      return;
    }
    const generation: number = this.openGeneration;
    const ownsHistoryRequest: () => boolean = (): boolean =>
      !this.closed && generation === this.openGeneration && this.activeThreadId === threadId;
    this.historyLoadingValue = true;
    this.emitMessagesChanged();
    try {
      const page: ThreadHistoryPage = await api.threadHistory(threadId, cursor);
      if (!ownsHistoryRequest()) {
        return;
      }
      let older: ThreadMessage[] = await this.olderMessagesFromHistory(threadId, page);
      // Detail hydration can outlive the selected thread. Its rows, cursors
      // and transcript fallback must never affect a newer open generation.
      if (!ownsHistoryRequest()) {
        return;
      }
      if (older.length === 0 &&
        page.items.every((entry: ThreadHistoryItem): boolean => entry.projectedItem === undefined)) {
        // Only legacy reference-only pages need the old transcript fallback.
        // A V2 projected page can legitimately consist of non-feed items.
        older = await this.olderMessagesFromTranscript(threadId);
        if (!ownsHistoryRequest()) {
          return;
        }
        // The transcript is the whole thread, so it names everything older no
        // matter how many rows it could fill; the control has nothing left to load.
        this.historyCursorValue = null;
        this.hasMoreHistoryValue = false;
      } else {
        // Only move the cursor once the page was actually read; an empty page
        // that still claims more history would otherwise skip the rows.
        this.historyCursorValue = page.nextCursor;
        this.hasMoreHistoryValue = page.hasMoreHistory;
      }
      if (older.length === 0) {
        return;
      }
      const olderIds: string[] = [];
      for (let i = 0; i < older.length; i++) {
        const message: ThreadMessage = older[i];
        // A page may repeat a row the feed already shows; the first copy wins.
        if (this.messageMap.has(message.id)) {
          continue;
        }
        this.messageMap.set(message.id, message);
        olderIds.push(message.id);
      }
      if (olderIds.length === 0) {
        return;
      }
      this.messageOrder = olderIds.concat(this.messageOrder);
      this.olderHistoryLoaded = true;
      this.emitMessagesChanged();
    } catch (caught) {
      if (ownsHistoryRequest()) {
        this.emitError(`Failed to load older messages: ${formatErrorMessage(caught as Object)}`);
      }
    } finally {
      if (ownsHistoryRequest()) {
        this.historyLoadingValue = false;
        this.emitMessagesChanged();
      }
    }
  }

  /**
   * V2 history pages carry projected items directly. Older reference-only
   * responses still use the thread-local detail lookup in bounded batches.
   */
  private async olderMessagesFromHistory(
    threadId: string,
    page: ThreadHistoryPage,
  ): Promise<ThreadMessage[]> {
    const items: ThreadHistoryItem[] = page.items;
    const out: ThreadMessage[] = [];
    // The page is capped by the server; still read in small batches so one slow
    // body does not start dozens of requests at once.
    for (let start = 0; start < items.length; start += HISTORY_HYDRATE_BATCH_SIZE) {
      const end: number = Math.min(start + HISTORY_HYDRATE_BATCH_SIZE, items.length);
      const reads: Array<Promise<ThreadMessage | null>> = [];
      for (let i = start; i < end; i++) {
        const row: ThreadHistoryItem = items[i];
        if (row.projectedItem !== undefined) {
          let itemMessage: ThreadMessage | null = null;
          try {
            itemMessage = extractTurnItemAsMessage(
              row.projectedItem as RawTurnItem, '', this.messageTextById, this.runMap,
            );
          } catch (_caught) {
            // A non-renderable projected row cannot suppress the rest of the page.
          }
          reads.push(Promise.resolve(itemMessage));
        } else if (row.id.length > 0) {
          reads.push(this.readHistoryMessage(threadId, row.id));
        }
      }
      const loaded: Array<ThreadMessage | null> = await Promise.all(reads);
      for (let i = 0; i < loaded.length; i++) {
        const message: ThreadMessage | null = loaded[i];
        if (message !== null) {
          out.push(message);
        }
      }
      if (this.closed || this.activeThreadId !== threadId) {
        return out;
      }
    }
    return out;
  }

  /** Reads one older turn item in full and turns it into a feed row. */
  private async readHistoryMessage(threadId: string, itemId: string): Promise<ThreadMessage | null> {
    const payload: TurnItemDetailInput = {
      threadId: threadId,
      itemId: itemId,
      revision: 'history',
    };
    try {
      const raw: object = await this.requestWithTimeout(METHOD_GET_TURN_ITEM, payload);
      if (this.closed || this.activeThreadId !== threadId) {
        return null;
      }
      const result: TurnItemDetailResult = raw as TurnItemDetailResult;
      const item: RawTurnItem | null | undefined = result.item;
      if (item === undefined || item === null) {
        return null;
      }
      return extractTurnItemAsMessage(item, '', new Map<string, string>(), this.runMap);
    } catch (_caught) {
      return null;
    }
  }

  /**
   * Reads the whole transcript and returns the rows the feed does not show yet,
   * oldest first. Used when a history page carries ids without bodies.
   */
  private async olderMessagesFromTranscript(threadId: string): Promise<ThreadMessage[]> {
    const api: EnvironmentApi | undefined = this.api;
    if (api === undefined) {
      return [];
    }
    const raw: object = await api.threadTranscript(threadId);
    if (this.closed || this.activeThreadId !== threadId) {
      return [];
    }
    const transcript: RawThreadTranscript = raw as RawThreadTranscript;
    const rows: RawProjectedTurnItem[] = Array.isArray(transcript.items) ? transcript.items : [];
    const out: ThreadMessage[] = [];
    for (let i = 0; i < rows.length; i++) {
      const item: RawTurnItem | undefined = rows[i].item;
      if (item === undefined) {
        continue;
      }
      const message: ThreadMessage | null = extractTurnItemAsMessage(
        item,
        '',
        new Map<string, string>(),
        this.runMap,
      );
      if (message !== null && !this.messageMap.has(message.id)) {
        out.push(message);
      }
    }
    return out;
  }

  close(): void {
    this.closed = true;
    this.originalRendererShellObserver = null;
    if (this.shellSubscription !== null) {
      this.shellSubscription.interrupt();
      this.shellSubscription = null;
    }
    this.closeThread();
    this.turnItemDetailRequests.clear();
    this.threadMap.clear();
    this.archivedThreadMap.clear();
    this.shellLaunchThreadHints.clear();
    this.shellLaunchProjects.clear();
  }

  private captureLaunchDefaultsFromThread(raw: RawShellThread): void {
    if (typeof raw.projectId === 'string' && raw.projectId.length > 0) {
      if (this.defaultProjectId === null) {
        this.defaultProjectId = raw.projectId;
      }
    }
    const updatedAt: string = typeof raw.updatedAt === 'string' ? raw.updatedAt : '';
    if (updatedAt > this.newestThreadAt) {
      this.newestThreadAt = updatedAt;
      if (typeof raw.projectId === 'string' && raw.projectId.length > 0) {
        this.newestThreadProjectId = raw.projectId;
      }
      if (raw.modelSelection !== undefined && raw.modelSelection !== null) {
        this.newestThreadSelection = raw.modelSelection;
      }
      // The launch defaults follow the newest thread only. Any other row - a stale
      // increment or an older page - would otherwise hand its runtime and interaction
      // mode to the next thread the user creates.
      if (typeof raw.runtimeMode === 'string' && raw.runtimeMode.length > 0) {
        this.defaultRuntimeMode = raw.runtimeMode;
      }
      if (typeof raw.interactionMode === 'string' && raw.interactionMode.length > 0) {
        this.defaultInteractionMode = raw.interactionMode;
      }
    }
    if (raw.modelSelection !== undefined && raw.modelSelection !== null) {
      if (this.newestThreadSelection === null) {
        this.newestThreadSelection = raw.modelSelection;
      }
    }
  }

  /**
   * A renamed project changes the title every thread row shows, so the rows that belong
   * to it have to be rebuilt from their raw shell thread.
   */
  private refreshThreadsForProject(project: RawShellProject): boolean {
    const projectId: string = typeof project.id === 'string' ? project.id : '';
    if (projectId.length === 0) {
      return false;
    }
    let changed: boolean = false;
    this.threadMap.forEach((summary: ThreadSummary, id: string) => {
      if (summary.projectId !== projectId) {
        return;
      }
      const raw: RawShellThread | undefined = this.shellLaunchThreadHints.get(id);
      if (raw === undefined) {
        return;
      }
      const next: ThreadSummary | null = toThreadSummary(raw, this.shellLaunchProjects);
      if (next !== null && next.projectTitle !== summary.projectTitle) {
        this.threadMap.set(id, next);
        changed = true;
      }
    });
    return changed;
  }

  private captureLaunchDefaultsFromProject(raw: RawShellProject): void {
    if (typeof raw.id === 'string' && raw.id.length > 0) {
      if (this.defaultProjectId === null) {
        this.defaultProjectId = raw.id;
      }
    }
  }

  private rememberShellThreadHint(raw: RawShellThread): void {
    if (typeof raw.id !== 'string' || raw.id.length === 0) {
      return;
    }
    this.shellLaunchThreadHints.set(raw.id, raw);
  }

  private rememberShellProjectHint(raw: RawShellProject): void {
    if (typeof raw.id !== 'string' || raw.id.length === 0) {
      return;
    }
    this.shellLaunchProjects.set(raw.id, raw);
  }

  private refreshLaunchDefaultsFromSnapshot(): void {
    if (this.defaultProjectId === null) {
      this.shellLaunchProjects.forEach((project: RawShellProject) => {
        this.captureLaunchDefaultsFromProject(project);
      });
      this.shellLaunchThreadHints.forEach((thread: RawShellThread) => {
        this.captureLaunchDefaultsFromThread(thread);
      });
    }
    if (this.newestThreadSelection === null) {
      this.shellLaunchThreadHints.forEach((thread: RawShellThread) => {
        this.captureLaunchDefaultsFromThread(thread);
      });
    }
  }

  private replaceShellThreadsFromSnapshot(list: RawShellThread[] | undefined): void {
    if (!Array.isArray(list)) {
      return;
    }
    // An empty threads[] on a metadata/enrichment-shaped frame must not delete rows the HTTP
    // seed already filled. Authoritative empty accounts are rare; prefer keeping what we have.
    if (list.length === 0 && this.threadMap.size > 0) {
      hilog.warn(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'skip empty snapshot replace; keep %{public}d threads',
        this.threadMap.size,
      );
      return;
    }
    this.debugRawThreadCount = list.length;
    const nextListedIds: Set<string> = new Set<string>();
    for (let i: number = 0; i < list.length; i++) {
      const item: RawShellThread = list[i];
      this.rememberShellThreadHint(item);
      this.captureLaunchDefaultsFromThread(item);
      if (!isListedShellThread(item)) {
        continue;
      }
      const summary: ThreadSummary | null = toThreadSummary(item, this.shellLaunchProjects);
      if (summary !== null) {
        nextListedIds.add(summary.id);
      }
    }
    const staleIds: string[] = [];
    this.threadMap.forEach((_: ThreadSummary, id: string) => {
      if (!nextListedIds.has(id)) {
        staleIds.push(id);
      }
    });
    const staleArchivedIds: string[] = [];
    this.archivedThreadMap.forEach((_: ThreadSummary, id: string) => {
      if (!nextListedIds.has(id)) {
        staleArchivedIds.push(id);
      }
    });
    for (let i: number = 0; i < staleIds.length; i++) {
      this.threadMap.delete(staleIds[i]);
    }
    for (let i: number = 0; i < staleArchivedIds.length; i++) {
      this.archivedThreadMap.delete(staleArchivedIds[i]);
    }
    for (let i: number = 0; i < list.length; i++) {
      const item: RawShellThread = list[i];
      if (!isListedShellThread(item)) {
        continue;
      }
      const summary: ThreadSummary | null = toThreadSummary(item, this.shellLaunchProjects);
      if (summary !== null) {
        if (summary.archivedAt.length > 0) {
          this.threadMap.delete(summary.id);
          this.archivedThreadMap.set(summary.id, summary);
        } else {
          this.archivedThreadMap.delete(summary.id);
          this.threadMap.set(summary.id, summary);
        }
      }
    }
  }

  private upsertListedThread(rawThread: RawShellThread, location: string | undefined): boolean {
    this.rememberShellThreadHint(rawThread);
    this.captureLaunchDefaultsFromThread(rawThread);
    const summary: ThreadSummary | null = toThreadSummary(rawThread, this.shellLaunchProjects);
    if (summary === null) {
      return false;
    }
    if (!isListedShellThread(rawThread)) {
      this.archivedThreadMap.delete(summary.id);
      return this.threadMap.delete(summary.id);
    }
    const archived: boolean = location === 'archive' || summary.archivedAt.length > 0;
    if (archived) {
      // The archive keeps its own list; the active list must not show the row.
      const removed: boolean = this.threadMap.delete(summary.id);
      this.archivedThreadMap.set(summary.id, summary);
      return removed;
    }
    this.archivedThreadMap.delete(summary.id);
    this.threadMap.set(summary.id, summary);
    if (this.activeThreadId === summary.id && this.activeRunId === null) {
      // The live run owns the status while it works; the list row only fills the gaps.
      this.activeThreadStatusValue = normalizeThreadDisplayStatus(summary.status);
    }
    return true;
  }

  private applyShellItem(raw: RawShellStreamItem): boolean {
    this.debugChunkCount = this.debugChunkCount + 1;
    const kind: string = typeof raw.kind === 'string' ? raw.kind : '';
    if (kind === 'synchronized') {
      this.shellSynchronizedValue = true;
      hilog.info(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'shell synchronized threads=%{public}d olderRemaining=%{public}d seedErrLen=%{public}d',
        this.threadMap.size,
        this.olderSettledRemaining,
        this.shellSeedError.length,
      );
      // The legacy path retains its ordinary refresh/recount. Strict startup never re-reads the seed.
      if (this.originalRendererShellObserver === null) { void this.refreshOlderSettledFromHttpIfMissing(); }
      return true;
    }
    if (kind === 'snapshot-required') {
      // The server could not replay from the held cursor: seed over HTTP once, then subscribe from that cursor.
      hilog.info(SHELL_LOG_DOMAIN, SHELL_LOG_TAG, 'shell resume refused; reseeding over HTTP');
      this.shellSynchronizedValue = false;
      const original = this.originalRendererShellObserver;
      if (original !== null) {
        try { original.snapshotRequired(); } catch (_ignored) {}
        const sub = this.shellSubscription;
        this.shellSubscription = null;
        sub?.interrupt();
        return false;
      }
      this.start().catch((_caught: Object): void => {});
      return false;
    }
    if (kind === 'snapshot' && raw.snapshot !== undefined) {
      const snapshot: RawShellSnapshot = raw.snapshot;
      const nextSequence: number = readShellSnapshotSequence(snapshot);
      const projects: RawShellProject[] | undefined = snapshot.projects;
      if (Array.isArray(projects)) {
        for (let i: number = 0; i < projects.length; i++) {
          this.rememberShellProjectHint(projects[i]);
          this.captureLaunchDefaultsFromProject(projects[i]);
        }
      }
      // A metadata-only enrichment refresh carries `resolvedRepositoryIdentityRoots`,
      // empty threads and only the projects it re-resolved. Replacing the list with its
      // empty `threads` is what emptied the list right after the real snapshot arrived.
      // Resume can also emit threads:[] without the marker when identity roots are empty;
      // treat that the same when we already hold rows from the HTTP seed.
      const markedEnrichment: boolean = Array.isArray(raw.resolvedRepositoryIdentityRoots);
      const threads: RawShellThread[] | undefined = snapshot.threads;
      const emptyThreads: boolean = !Array.isArray(threads) || threads.length === 0;
      const softEnrichment: boolean =
        emptyThreads &&
        snapshot.olderSettled === undefined &&
        this.threadMap.size > 0;
      if (markedEnrichment || softEnrichment) {
        hilog.info(
          SHELL_LOG_DOMAIN,
          SHELL_LOG_TAG,
          'skip enrichment snapshot marked=%{public}d soft=%{public}d held=%{public}d',
          markedEnrichment ? 1 : 0,
          softEnrichment ? 1 : 0,
          this.threadMap.size,
        );
        return false;
      }
      // Even an authoritative socket snapshot does not replace the verified original RN HTTP seed.
      this.shellSnapshotSequenceValue = nextSequence;
      this.replaceShellThreadsFromSnapshot(snapshot.threads);
      this.applyOlderSettledCut(snapshot.olderSettled);
      hilog.info(
        SHELL_LOG_DOMAIN,
        SHELL_LOG_TAG,
        'authoritative snapshot seq=%{public}d raw=%{public}d olderRemaining=%{public}d',
        nextSequence,
        this.debugRawThreadCount,
        this.olderSettledRemaining,
      );
      return true;
    }
    if (kind === 'thread.updated' && raw.thread !== undefined) {
      if (isStaleShellDelta(raw.sequence, this.shellSnapshotSequenceValue)) {
        return false;
      }
      if (typeof raw.sequence === 'number' && raw.sequence > this.shellSnapshotSequenceValue) {
        this.shellSnapshotSequenceValue = raw.sequence;
      }
      const location: string | undefined = typeof raw.location === 'string' ? raw.location : 'active';
      return this.upsertListedThread(raw.thread, location);
    }
    if (kind === 'thread.removed' && typeof raw.threadId === 'string') {
      if (isStaleShellDelta(raw.sequence, this.shellSnapshotSequenceValue)) {
        return false;
      }
      if (typeof raw.sequence === 'number' && raw.sequence > this.shellSnapshotSequenceValue) {
        this.shellSnapshotSequenceValue = raw.sequence;
      }
      const removedFromActive: boolean = this.threadMap.delete(raw.threadId);
      const removedFromArchive: boolean = this.archivedThreadMap.delete(raw.threadId);
      this.shellLaunchThreadHints.delete(raw.threadId);
      return removedFromActive || removedFromArchive;
    }
    if (kind === 'project.removed' && typeof raw.projectId === 'string') {
      if (isStaleShellDelta(raw.sequence, this.shellSnapshotSequenceValue)) {
        return false;
      }
      if (typeof raw.sequence === 'number' && raw.sequence > this.shellSnapshotSequenceValue) {
        this.shellSnapshotSequenceValue = raw.sequence;
      }
      const projectId: string = raw.projectId;
      this.shellLaunchProjects.delete(projectId);
      if (this.defaultProjectId === projectId) {
        this.defaultProjectId = null;
      }
      return true;
    }
    if (kind === 'project.updated' && raw.project !== undefined) {
      if (isStaleShellDelta(raw.sequence, this.shellSnapshotSequenceValue)) {
        return false;
      }
      if (typeof raw.sequence === 'number' && raw.sequence > this.shellSnapshotSequenceValue) {
        this.shellSnapshotSequenceValue = raw.sequence;
      }
      this.captureLaunchDefaultsFromProject(raw.project);
      this.rememberShellProjectHint(raw.project);
      this.refreshThreadsForProject(raw.project);
      return true;
    }
    return false;
  }

  private applyThreadItem(raw: RawThreadStreamItem): boolean {
    const kind: string = typeof raw.kind === 'string' ? raw.kind : '';
    if (kind === 'synchronized') {
      this.threadLoadingValue = false;
      return true;
    }
    if (kind === 'snapshot') {
      const projection: RawThreadProjection | null = this.resolveSnapshotProjection(raw);
      if (projection === null) {
        this.threadLoadingValue = false;
        return true;
      }
      this.applyThreadProjection(projection, raw);
      this.threadSnapshotReceived = true;
      this.threadLoadingValue = false;
      return true;
    }
    if (kind === 'event' && raw.event !== undefined) {
      return this.applyThreadEvent(raw.event as RawDomainEvent);
    }
    return false;
  }

  private resolveSnapshotProjection(raw: RawThreadStreamItem): RawThreadProjection | null {
    if (raw.projection !== undefined) {
      return raw.projection;
    }
    if (raw.snapshot !== undefined) {
      if (raw.snapshot.projection !== undefined) {
        return raw.snapshot.projection;
      }
      return raw.snapshot;
    }
    return null;
  }

  private applyThreadProjection(projection: RawThreadProjection, raw: RawThreadStreamItem): void {
    const pendingOptimistic: ThreadMessage[] = [];
    for (let i: number = 0; i < this.messageOrder.length; i++) {
      const existing: ThreadMessage | undefined = this.messageMap.get(this.messageOrder[i]);
      if (existing !== undefined && existing.role === 'user' &&
        (existing.pending || this.optimisticUserIds.indexOf(existing.id) >= 0)) {
        pendingOptimistic.push(existing);
      }
    }
    this.messageMap.clear();
    this.messageOrder = [];

    if (raw.historyCursor !== undefined) {
      this.historyCursorValue = raw.historyCursor;
    } else if (projection.historyCursor !== undefined) {
      this.historyCursorValue = projection.historyCursor;
    }
    if (typeof raw.hasMoreHistory === 'boolean') {
      this.hasMoreHistoryValue = raw.hasMoreHistory;
    } else if (typeof projection.hasMoreHistory === 'boolean') {
      this.hasMoreHistoryValue = projection.hasMoreHistory;
    }

    const snapshotThread: RawAppThread | undefined = projection.thread;
    this.liveSubagents.clear();
    if (this.activeThreadId !== null && snapshotThread?.id === this.activeThreadId &&
      Array.isArray(projection.subagents)) {
      for (let i = 0; i < projection.subagents.length; i++) {
        this.ingestLiveSubagent(projection.subagents[i]);
      }
    }
    this.guestShareSnapshotKnown = snapshotThread !== undefined && snapshotThread.id === this.activeThreadId &&
      (snapshotThread.deletedAt === undefined || snapshotThread.deletedAt === null);
    this.guestShareState = this.guestShareSnapshotKnown ? guestShareReviewState(snapshotThread?.guestShare) : null;
    if (projection.thread !== undefined && typeof projection.thread.status === 'string') {
      this.activeThreadStatusValue = normalizeThreadDisplayStatus(projection.thread.status);
    }
    this.activeThreadWorktreePath = typeof projection.thread?.worktreePath === 'string'
      ? projection.thread.worktreePath
      : null;
    this.activeThreadBranchValue = typeof projection.thread?.branch === 'string'
      ? projection.thread.branch
      : '';
    this.activeReportedModelSelection = deriveReportedModelSelection(projection);
    this.activeRunId = null;
    this.activeTurnRunId = null;
    this.runMap.clear();
    this.queuedRunMap.clear();
    this.activeThreadTurnCountValue = 0;
    const runRecords: RawRunRecord[] = [];
    if (Array.isArray(projection.runs)) {
      for (let i: number = 0; i < projection.runs.length; i++) {
        const record: RawRunRecord | null = toRunRecord(projection.runs[i]);
        if (record === null) {
          continue;
        }
        const runId: string = typeof record.id === 'string' ? record.id : '';
        if (runId.length === 0) {
          continue;
        }
        this.runMap.set(runId, record);
        runRecords.push(record);
        this.activeThreadTurnCountValue = this.activeThreadTurnCountValue + 1;
        // A queued run is not a work row; the queue bar shows it instead.
        if (record.status === 'queued' || record.status === 'prepared') {
          this.queuedRunMap.set(runId, record);
        }
      }
    }
    // A waiting run keeps the thread busy, while only an interruptible run owns the Stop.
    const activityRun: RawRunRecord | null = latestRunWithStatus(runRecords, WORKING_RUN_STATUSES);
    if (activityRun !== null && typeof activityRun.status === 'string') {
      this.activeThreadStatusValue = activityRun.status;
      this.activeTurnRunId = typeof activityRun.id === 'string' ? activityRun.id : null;
    }
    const stopTarget: RawRunRecord | null = pickStopTargetRun(runRecords);
    if (stopTarget !== null && typeof stopTarget.id === 'string') {
      this.activeRunId = stopTarget.id;
    }
    this.queuePausedValue = projection.queuePaused === true || this.hasHeldQueuedRun();
    if (this.activeRunId === null) {
      this.stopPendingValue = false;
      this.stopPendingRunId = '';
    }

    this.runtimeRequestMap.clear();
    this.planMap.clear();
    this.requestItemMap.clear();
    this.checkpointMap.clear();
    const rawRequests: RawRuntimeRequest[] = Array.isArray(projection.runtimeRequests)
      ? projection.runtimeRequests
      : [];
    for (let i: number = 0; i < rawRequests.length; i++) {
      const request: RawRuntimeRequest = rawRequests[i];
      const requestId: string = typeof request.id === 'string' ? request.id : '';
      if (requestId.length > 0) {
        this.runtimeRequestMap.set(requestId, request);
      }
    }
    const rawPlans: RawPlanArtifact[] = Array.isArray(projection.plans) ? projection.plans : [];
    for (let i: number = 0; i < rawPlans.length; i++) {
      const plan: RawPlanArtifact = rawPlans[i];
      const planId: string = typeof plan.id === 'string' ? plan.id : '';
      if (planId.length > 0) {
        this.planMap.set(planId, plan);
      }
    }
    const rawCheckpoints: RawCheckpoint[] = Array.isArray(projection.checkpoints)
      ? projection.checkpoints
      : [];
    for (let i: number = 0; i < rawCheckpoints.length; i++) {
      const checkpoint: RawCheckpoint = rawCheckpoints[i];
      const checkpointId: string = typeof checkpoint.id === 'string' ? checkpoint.id : '';
      if (checkpointId.length > 0) {
        this.checkpointMap.set(checkpointId, checkpoint);
      }
    }

    const messageTextById: Map<string, string> = new Map<string, string>();
    const rawMessages: RawConversationMessage[] = Array.isArray(projection.messages)
      ? projection.messages
      : [];
    this.messageTextById.clear();
    for (let i: number = 0; i < rawMessages.length; i++) {
      const m: RawConversationMessage = rawMessages[i];
      if (typeof m.id === 'string' && typeof m.text === 'string') {
        messageTextById.set(m.id, m.text);
        this.messageTextById.set(m.id, m.text);
      }
    }

    const visibleItems: RawProjectedTurnItem[] = Array.isArray(projection.visibleTurnItems)
      ? projection.visibleTurnItems
      : [];
    for (let i: number = 0; i < visibleItems.length; i++) {
      const entry: RawProjectedTurnItem = visibleItems[i];
      if (entry.item === undefined) {
        continue;
      }
      this.captureRequestItem(entry.item);
      let extracted: ThreadMessage | null = null;
      try {
        extracted = extractTurnItemAsMessage(
          entry.item,
          '',
          messageTextById,
          this.runMap,
        );
      } catch (_caught) {
        extracted = null;
      }
      if (extracted !== null) {
        this.upsertMessage(extracted);
      }
    }

    if (Array.isArray(projection.turnItems)) {
      // The complete item list carries the request items even when the visible
      // window trimmed them, so detail joins work for every pending request.
      for (let i: number = 0; i < projection.turnItems.length; i++) {
        this.captureRequestItem(projection.turnItems[i]);
      }
      if (visibleItems.length === 0) {
        for (let i: number = 0; i < projection.turnItems.length; i++) {
          const extracted: ThreadMessage | null = extractTurnItemAsMessage(
            projection.turnItems[i],
            '',
            messageTextById,
            this.runMap,
          );
          if (extracted !== null) {
            this.upsertMessage(extracted);
          }
        }
      }
    }

    for (let i: number = 0; i < rawMessages.length; i++) {
      const m: RawConversationMessage = rawMessages[i];
      if (typeof m.id !== 'string' || m.id.length === 0) {
        continue;
      }
      const existing: ThreadMessage | undefined = this.messageMap.get(m.id);
      if (existing !== undefined) {
        // Turn items land first without attribution; merge actor fields from the
        // conversation message so Agent/Automation pills can render.
        applyMessageAttribution(existing, m);
        if ((existing.text.length === 0) && typeof m.text === 'string' && m.text.length > 0) {
          existing.text = m.text;
        }
        const mergedRecords: object[] = readContextRecords(m.context);
        if (existing.contextRecords === undefined && mergedRecords.length > 0) {
          existing.contextRecords = mergedRecords;
        }
        this.upsertMessage(existing);
        continue;
      }
      const role: ThreadMessageRole = normalizeMessageRole(m.role);
      const streaming: boolean = m.streaming === true;
      const pending: boolean = role === 'user' ? false : streaming;
      const messageCreatedAt: string = typeof m.createdAt === 'string' ? m.createdAt : '';
      const message: ThreadMessage = {
        id: m.id,
        role: role,
        text: typeof m.text === 'string' ? m.text : '',
        createdAt: messageCreatedAt,
        updatedAt: typeof m.updatedAt === 'string' ? m.updatedAt : messageCreatedAt,
        pending: pending,
      };
      if (typeof m.runId === 'string' && m.runId.length > 0) {
        message.runId = m.runId;
      }
      applyMessageAttribution(message, m);
      const attachments: ThreadAttachment[] = toThreadAttachments(m.attachments);
      if (attachments.length > 0) {
        message.attachments = attachments;
      }
      const contextRecords: object[] = readContextRecords(m.context);
      if (contextRecords.length > 0) {
        message.contextRecords = contextRecords;
      }
      this.upsertMessage(message);
    }

    for (let i: number = 0; i < pendingOptimistic.length; i++) {
      const opt: ThreadMessage = pendingOptimistic[i];
      if (!this.messageMap.has(opt.id)) {
        this.upsertMessage(opt);
      }
    }
    // A row the snapshot now carries needs no special protection any more.
    const stillOptimistic: string[] = [];
    for (let i: number = 0; i < this.optimisticUserIds.length; i++) {
      if (!this.messageMap.has(this.optimisticUserIds[i])) {
        stillOptimistic.push(this.optimisticUserIds[i]);
      }
    }
    this.optimisticUserIds = stillOptimistic;

    // Extract active provider thread context token usage (iOS compactBeforeSendTokens).
    let usedTokens: number = 0;
    const activePtId: string = projection.thread !== undefined && typeof projection.thread.activeProviderThreadId === 'string'
      ? projection.thread.activeProviderThreadId
      : '';
    if (Array.isArray(projection.providerThreads)) {
      for (let i: number = 0; i < projection.providerThreads.length; i++) {
        const pt: RawProviderThread = projection.providerThreads[i];
        const cu: RawProviderContextUsage | null | undefined = pt.contextUsage;
        if (cu !== undefined && cu !== null && typeof cu.usedTokens === 'number' && cu.usedTokens > 0) {
          if (activePtId.length > 0 && pt.id === activePtId) {
            usedTokens = cu.usedTokens;
            break;
          }
          if (cu.usedTokens > usedTokens) {
            usedTokens = cu.usedTokens;
          }
        }
      }
    }
    this.activeContextTokens = usedTokens;

    // Stably sort messageOrder chronologically by createdAt so older rawMessages
    // outside the visibleTurnItems tail window never get appended after newer messages.
    const indexById: Map<string, number> = new Map<string, number>();
    for (let i: number = 0; i < this.messageOrder.length; i++) {
      indexById.set(this.messageOrder[i], i);
    }
    this.messageOrder.sort((aId: string, bId: string): number => {
      const aMsg: ThreadMessage | undefined = this.messageMap.get(aId);
      const bMsg: ThreadMessage | undefined = this.messageMap.get(bId);
      const aTs: number = aMsg !== undefined && aMsg.createdAt.length > 0 ? Date.parse(aMsg.createdAt) : NaN;
      const bTs: number = bMsg !== undefined && bMsg.createdAt.length > 0 ? Date.parse(bMsg.createdAt) : NaN;
      if (!isNaN(aTs) && !isNaN(bTs) && aTs !== bTs) {
        return aTs - bTs;
      }
      const aIdx: number = indexById.get(aId) ?? 0;
      const bIdx: number = indexById.get(bId) ?? 0;
      return aIdx - bIdx;
    });
    this.restoreCarriedOlderHistory();
  }

  /**
   * Puts the rows Load earlier added back in front of a reopened thread's snapshot, only
   * when the snapshot's first row is among them, so no gap can open between the two.
   */
  private restoreCarriedOlderHistory(): void {
    const carried: CarriedOlderHistory | null = this.carriedOlderHistory;
    this.carriedOlderHistory = null;
    if (carried === null || this.messageOrder.length === 0) {
      return;
    }
    const firstId: string = this.messageOrder[0];
    let overlap: number = -1;
    for (let i: number = 0; i < carried.rows.length; i++) {
      if (carried.rows[i].id === firstId) {
        overlap = i;
        break;
      }
    }
    if (overlap <= 0) {
      return;
    }
    const prefix: string[] = [];
    for (let i: number = 0; i < overlap; i++) {
      const row: ThreadMessage = carried.rows[i];
      if (!this.messageMap.has(row.id)) {
        this.messageMap.set(row.id, row);
        prefix.push(row.id);
      }
    }
    if (prefix.length === 0) {
      return;
    }
    this.messageOrder = prefix.concat(this.messageOrder);
    this.historyCursorValue = carried.cursor;
    this.hasMoreHistoryValue = carried.hasMore;
    this.olderHistoryLoaded = true;
  }

  private applyThreadEvent(event: RawDomainEvent): boolean {
    if (
      typeof event.threadId === 'string' &&
      this.activeThreadId !== null &&
      event.threadId !== this.activeThreadId
    ) {
      return false;
    }
    const eventType: string = typeof event.type === 'string' ? event.type : '';
    const occurredAt: string = typeof event.occurredAt === 'string' ? event.occurredAt : '';
    if (event.payload === undefined) {
      return false;
    }
    if (eventType === 'thread.guest-share-updated') {
      const updated: RawAppThread = event.payload as RawAppThread;
      if (this.activeThreadId !== null && updated.id === this.activeThreadId) {
        this.guestShareState = guestShareReviewState(updated.guestShare);
        this.guestShareSnapshotKnown = updated.deletedAt === undefined || updated.deletedAt === null;
        return true;
      }
      return false;
    }
    if (eventType === 'subagent.updated') {
      return this.ingestLiveSubagent(event.payload as RawSubagent);
    }
    if (eventType === 'message.updated') {
      const msg: RawConversationMessage = event.payload as RawConversationMessage;
      if (typeof msg.id !== 'string' || msg.id.length === 0) {
        return false;
      }
      const role: ThreadMessageRole = normalizeMessageRole(msg.role);
      const streaming: boolean = msg.streaming === true;
      const pending: boolean = role === 'user' ? false : streaming;
      const eventCreatedAt: string = typeof msg.createdAt === 'string' ? msg.createdAt : occurredAt;
      const eventText: string = typeof msg.text === 'string' ? msg.text : '';
      if (eventText.length > 0) {
        this.messageTextById.set(msg.id, eventText);
      }
      const eventMessage: ThreadMessage = {
        id: msg.id,
        role: role,
        text: eventText,
        createdAt: eventCreatedAt,
        updatedAt: typeof msg.updatedAt === 'string' ? msg.updatedAt : eventCreatedAt,
        pending: pending,
      };
      if (typeof msg.runId === 'string' && msg.runId.length > 0) {
        eventMessage.runId = msg.runId;
      }
      applyMessageAttribution(eventMessage, msg);
      const eventAttachments: ThreadAttachment[] = toThreadAttachments(msg.attachments);
      if (eventAttachments.length > 0) {
        eventMessage.attachments = eventAttachments;
      } else {
        const existing: ThreadMessage | undefined = this.messageMap.get(msg.id);
        if (existing !== undefined && existing.attachments !== undefined) {
          // A row that already showed its attachments keeps them on a text-only update.
          eventMessage.attachments = existing.attachments;
        }
      }
      const previous: ThreadMessage | undefined = this.messageMap.get(msg.id);
      if (eventMessage.runId === undefined && previous !== undefined && previous.runId !== undefined) {
        eventMessage.runId = previous.runId;
      }
      // A conversation message carries no phase/delivery; keep what the turn item recorded.
      if (previous !== undefined && previous.phase !== undefined) {
        eventMessage.phase = previous.phase;
      }
      if (previous !== undefined && previous.delivery !== undefined) {
        eventMessage.delivery = previous.delivery;
      }
      const eventRecords: object[] = readContextRecords(msg.context);
      if (eventRecords.length > 0) {
        eventMessage.contextRecords = eventRecords;
      } else if (previous !== undefined && previous.contextRecords !== undefined) {
        eventMessage.contextRecords = previous.contextRecords;
      }
      this.upsertMessage(eventMessage);
      return true;
    }
    if (eventType === 'runtime-request.updated') {
      const request: RawRuntimeRequest = event.payload as RawRuntimeRequest;
      const requestId: string = typeof request.id === 'string' ? request.id : '';
      if (requestId.length === 0) {
        return false;
      }
      if (request.status === 'pending') {
        this.runtimeRequestMap.set(requestId, request);
      } else {
        this.runtimeRequestMap.delete(requestId);
      }
      return true;
    }
    if (eventType === 'plan.updated') {
      const plan: RawPlanArtifact = event.payload as RawPlanArtifact;
      const planId: string = typeof plan.id === 'string' ? plan.id : '';
      if (planId.length === 0) {
        return false;
      }
      this.planMap.set(planId, plan);
      return true;
    }
    if (eventType === 'turn-item.updated') {
      const updatedItem: RawTurnItem = event.payload as RawTurnItem;
      const emptyMap: Map<string, string> = new Map<string, string>();
      const isRequestItem: boolean =
        updatedItem.type === 'approval_request' || updatedItem.type === 'user_input_request';
      this.captureRequestItem(updatedItem);
      const extracted: ThreadMessage | null = extractTurnItemAsMessage(
        updatedItem,
        occurredAt,
        emptyMap,
        this.runMap,
      );
      if (extracted === null) {
        // Request rows have no feed body, but the card above the composer changed.
        return isRequestItem;
      }
      const existing: ThreadMessage | undefined = this.messageMap.get(extracted.id);
      if (extracted.text.length === 0 && existing !== undefined && existing.text.length > 0) {
        // A metadata-only update keeps the text the row already showed.
        existing.updatedAt = extracted.updatedAt;
        existing.pending = extracted.pending;
        if (extracted.status !== undefined) {
          existing.status = extracted.status;
        }
        if (extracted.detail !== undefined) {
          existing.detail = extracted.detail;
        }
        if (extracted.runId !== undefined) {
          existing.runId = extracted.runId;
        }
        if (extracted.attachments !== undefined) {
          existing.attachments = extracted.attachments;
        }
        attachRunInfo(existing, this.runMap);
      } else {
        this.upsertMessage(extracted);
      }
      return true;
    }
    if (eventType === 'run.created' || eventType === 'run.updated') {
      const run: RawRunRecord = event.payload as RawRunRecord;
      const record: RawRunRecord | null = toRunRecord(run);
      const runId: string = record !== null && typeof record.id === 'string' ? record.id : '';
      if (record !== null && runId.length > 0) {
        const isNew: boolean = !this.runMap.has(runId);
        this.runMap.set(runId, record);
        if (isNew) {
          this.activeThreadTurnCountValue = this.activeThreadTurnCountValue + 1;
        }
        if (record.status === 'queued' || record.status === 'prepared') {
          this.queuedRunMap.set(runId, record);
        } else {
          this.queuedRunMap.delete(runId);
        }
        this.queuePausedValue = this.hasHeldQueuedRun();
        this.messageMap.forEach((message: ThreadMessage) => {
          if (message.runId === runId) {
            attachRunInfo(message, this.runMap);
          }
        });
      }
      if (typeof run.status === 'string') {
        if (!isWorkingRunStatus(run.status) && typeof run.id === 'string' &&
          this.activeTurnRunId === run.id) {
          // The working run settled; the turn is over until a new one starts.
          this.activeTurnRunId = null;
        }
        if (isWorkingRunStatus(run.status)) {
          // The thread is busy (a waiting run included), but only an interruptible run
          // takes the Stop; a waiting run is answered, not stopped.
          if (isInterruptibleRunStatus(run.status)) {
            this.activeRunId = typeof run.id === 'string' ? run.id : this.activeRunId;
          } else if (typeof run.id === 'string' && this.activeRunId === run.id) {
            this.activeRunId = null;
          }
          this.activeThreadStatusValue = run.status;
          this.activeTurnRunId = typeof run.id === 'string' ? run.id : this.activeTurnRunId;
          // A new run means the previous stop request is spent.
          if (this.stopPendingRunId.length > 0 && run.id !== this.stopPendingRunId) {
            this.stopPendingValue = false;
            this.stopPendingRunId = '';
          }
        } else if (run.status === 'queued' || run.status === 'prepared') {
          // A queued seat never takes the running run's Stop, and it never makes the
          // thread look busy; Resume releases it instead.
          this.activeThreadStatusValue = normalizeThreadDisplayStatus(this.activeThreadStatusValue);
        } else if (typeof run.id === 'string' && this.activeRunId === run.id) {
          // The Stop target settled; the queue may start the next run.
          this.activeRunId = null;
          this.activeThreadStatusValue = normalizeThreadDisplayStatus(run.status);
          this.stopPendingValue = false;
          this.stopPendingRunId = '';
        } else if (this.activeRunId === null) {
          this.stopPendingValue = false;
          this.stopPendingRunId = '';
        }
        return true;
      }
      return false;
    }
    if (eventType === 'thread.deleted') {
      this.guestShareState = null;
      this.guestShareSnapshotKnown = false;
      this.activeThreadStatusValue = 'deleted';
      this.activeRunId = null;
      this.activeTurnRunId = null;
      this.stopPendingValue = false;
      this.stopPendingRunId = '';
      return true;
    }
    return false;
  }

  private resolveActiveThreadTitle(): string {
    if (this.activeThreadId === null || this.activeThreadId.length === 0) {
      return 'T3 Code';
    }
    return this.resolveThreadNotifyTitle(this.activeThreadId);
  }

  /** Title for completion alerts; falls back across active + archived lists. */
  private resolveThreadNotifyTitle(threadId: string): string {
    if (threadId.length === 0) {
      return 'T3 Code';
    }
    const listed: ThreadSummary | undefined = this.threadMap.get(threadId);
    if (listed !== undefined && listed.title.trim().length > 0) {
      return listed.title;
    }
    const archived: ThreadSummary | undefined = this.archivedThreadMap.get(threadId);
    if (archived !== undefined && archived.title.trim().length > 0) {
      return archived.title;
    }
    return 'T3 Code';
  }

  /** Project title for iOS-aligned `Done: {project}` completion bodies. */
  private resolveThreadNotifyProject(threadId: string): string {
    if (threadId.length === 0) {
      return '';
    }
    const listed: ThreadSummary | undefined = this.threadMap.get(threadId);
    if (listed !== undefined && listed.projectTitle.trim().length > 0) {
      return listed.projectTitle;
    }
    const archived: ThreadSummary | undefined = this.archivedThreadMap.get(threadId);
    if (archived !== undefined && archived.projectTitle.trim().length > 0) {
      return archived.projectTitle;
    }
    return '';
  }

  /** True while a queued run waits for the user to release the queue. */
  private hasHeldQueuedRun(): boolean {
    let held: boolean = false;
    this.queuedRunMap.forEach((run: RawRunRecord) => {
      if (run.queueHeld === true) {
        held = true;
      }
    });
    return held;
  }

  /**
   * Keeps the approval and question turn items the runtime requests point at.
   * A request without its turn item still answers; it just carries no detail.
   */
  private captureRequestItem(item: RawTurnItem): void {
    const type: string = typeof item.type === 'string' ? item.type : '';
    if (type !== 'approval_request' && type !== 'user_input_request') {
      return;
    }
    const requestId: string = typeof item.requestId === 'string' ? item.requestId : '';
    if (requestId.length === 0) {
      return;
    }
    const prompt: string = typeof item.prompt === 'string' ? item.prompt : '';
    const requestKind: string = typeof item.requestKind === 'string' ? item.requestKind : '';
    const inputCommand: string = stringifyWorkValue(item.input);
    const captured: RawRequestTurnItem = {
      type: type,
      requestId: requestId,
      nodeId: typeof item.nodeId === 'string' ? item.nodeId : '',
      requestKind: requestKind,
      prompt: prompt,
      reason: typeof item.reason === 'string' ? item.reason : '',
      title: typeof item.title === 'string' ? item.title : null,
      appName: typeof item.appName === 'string' ? item.appName : '',
      // A command approval names no separate command field; its prompt is the command.
      command: inputCommand.length > 0 ? inputCommand : (requestKind === 'command' ? prompt : ''),
      options: item.options,
      questions: item.questions,
      responseMode: typeof item.responseMode === 'string' ? item.responseMode : '',
    };
    this.requestItemMap.set(requestId, captured);
  }

  /** Joins a runtime request with the turn item that carries its detail. */
  private toPendingRequestView(request: RawRuntimeRequest): PendingRuntimeRequestView | null {
    const requestId: string = typeof request.id === 'string' ? request.id : '';
    if (requestId.length === 0 || request.status !== 'pending') {
      return null;
    }
    const kind: string = safeString(request.kind);
    if (kind === 'auth_refresh' || kind === 'dynamic_tool_call') {
      return null;
    }
    const capability: RawRuntimeRequestCapability | undefined = request.responseCapability;
    const capabilityType: string = capability !== undefined ? safeString(capability.type) : '';
    const item: RawRequestTurnItem | undefined = this.findRequestItem(request);
    const isUserInput: boolean = kind === 'user_input';
    const options: ApprovalOptionView[] = toApprovalOptionViews(item !== undefined ? item.options : undefined);
    const questions: UserInputQuestionView[] = isUserInput
      ? toUserInputQuestionViews(item !== undefined ? item.questions : undefined)
      : [];
    if (isUserInput && questions.length === 0) {
      // A question without its item has nothing to show yet; the next event adds it.
      return null;
    }
    const view: PendingRuntimeRequestView = {
      requestId: requestId,
      nodeId: safeString(request.nodeId),
      kind: kind,
      category: isUserInput ? 'user_input' : 'approval',
      status: safeString(request.status),
      createdAt: safeString(request.createdAt),
      responseCapability: capabilityType,
      supportsFeedback: capability !== undefined && capability.supportsFeedback === true,
      dismissible: isUserInput && (capabilityType === 'message' ||
        (item !== undefined && item.responseMode === 'message')),
      title: '',
      prompt: '',
      command: '',
      reason: '',
      appName: '',
      options: options,
      questions: questions,
    };
    if (item !== undefined) {
      const title: string = safeString(item.title);
      view.title = title.length > 0 ? title : safeString(item.appName);
      view.prompt = safeString(item.prompt);
      view.command = safeString(item.command);
      view.reason = safeString(item.reason);
      view.appName = safeString(item.appName);
    }
    if (view.title.length === 0) {
      view.title = kind;
    }
    if (options.length === 0 && view.category === 'approval') {
      view.options = defaultApprovalOptions();
    }
    return view;
  }

  /** The turn item behind a request: same request id, else the same node. */
  private findRequestItem(request: RawRuntimeRequest): RawRequestTurnItem | undefined {
    const requestId: string = safeString(request.id);
    const byRequest: RawRequestTurnItem | undefined = this.requestItemMap.get(requestId);
    if (byRequest !== undefined) {
      return byRequest;
    }
    const nodeId: string = safeString(request.nodeId);
    if (nodeId.length === 0) {
      return undefined;
    }
    let found: RawRequestTurnItem | undefined = undefined;
    this.requestItemMap.forEach((item: RawRequestTurnItem) => {
      if (found === undefined && item.nodeId === nodeId) {
        found = item;
      }
    });
    return found;
  }

  private upsertMessage(message: ThreadMessage): void {
    this.applyCachedDetail(message);
    const exists: boolean = this.messageMap.has(message.id);
    this.messageMap.set(message.id, message);
    if (!exists) {
      this.messageOrder.push(message.id);
    }
  }

  /**
   * A wire projection omits a long body again even after we read it once; restore
   * the fetched text but keep `detailOmitted` so a newer revision can refresh it.
   */
  private applyCachedDetail(message: ThreadMessage): void {
    if (message.detail !== undefined && message.detail.length > 0) {
      return;
    }
    const itemType: string = message.itemType !== undefined ? message.itemType : '';
    if (itemType !== 'command_execution' && itemType !== 'dynamic_tool') {
      return;
    }
    const cached: string | undefined = this.fetchedDetails.get(message.id);
    if (cached !== undefined && cached.length > 0) {
      message.detail = cached;
    }
  }

  private removeMessage(messageId: string): void {
    if (!this.messageMap.has(messageId)) {
      return;
    }
    this.messageMap.delete(messageId);
    const nextOrder: string[] = [];
    for (let i: number = 0; i < this.messageOrder.length; i++) {
      if (this.messageOrder[i] !== messageId) {
        nextOrder.push(this.messageOrder[i]);
      }
    }
    this.messageOrder = nextOrder;
  }

  private emitThreadsChanged(): void {
    for (let i: number = 0; i < this.threadsChangedHandlers.length; i++) {
      try {
        this.threadsChangedHandlers[i]();
      } catch (_caught) {
        // Ignore UI callback exceptions so stream processing continues.
      }
    }
  }

  private emitMessagesChanged(): void {
    for (let i: number = 0; i < this.messagesChangedHandlers.length; i++) {
      try {
        this.messagesChangedHandlers[i]();
      } catch (_caught) {
        // Ignore UI callback exceptions so stream processing continues.
      }
    }
  }

  private emitError(message: string): void {
    for (let i: number = 0; i < this.errorHandlers.length; i++) {
      try {
        this.errorHandlers[i](message);
      } catch (_caught) {
        // Ignore UI callback exceptions.
      }
    }
  }
}
