import { EnvironmentApi } from '../net/EnvironmentApi';
import { RpcClient, RpcSubscription } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import {
  ShellStreamItem,
  ShellThreadSummary,
  ThreadStreamItem,
  buildMessageDispatchCommand,
} from '../model/Contracts';
import { randomUuidV4 } from '../net/Crypto';
import { formatErrorMessage, isThreadActiveStatus } from '../model/ViewModels';

const METHOD_SUBSCRIBE_SHELL: string = 'orchestration.subscribeShell';
const METHOD_SUBSCRIBE_THREAD: string = 'orchestration.subscribeThread';
const METHOD_GET_OLDER_SETTLED_THREADS: string = 'orchestration.getOlderSettledThreads';
const METHOD_DISPATCH_COMMAND: string = 'orchestration.dispatchCommand';
const METHOD_FORCE_STOP_THREAD: string = 'orchestration.forceStopThread';
const METHOD_LAUNCH_THREAD: string = 'orchestration.launchThread';
/** Older messages are only reachable once the HTTP history endpoint is wired in. */
const HISTORY_PAGING_SUPPORTED: boolean = false;
// The only wire route to the provider + model catalog; `server.getSettings` has no models.
const METHOD_GET_CONFIG: string = 'server.getConfig';
const METHOD_ENSURE_SCRATCH: string = 'projects.ensureScratch';
// OrchestrationV2GetOlderSettledThreadsInput caps `limit` at 50.
const OLDER_SETTLED_PAGE_SIZE: number = 50;

export interface ThreadSummary {
  id: string;
  title: string;
  updatedAt: string;
  status: string;
  projectId: string;
  projectTitle: string;
  environmentId: string;
  environmentLabel: string;
  branch: string;
  /** The provider instance the thread runs on; empty when the shell named none. */
  providerInstanceId: string;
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
}

/** A project the shell snapshot lists; mirrors `OrchestrationProjectShell`. */
export interface ProjectSummary {
  id: string;
  title: string;
  workspaceRoot: string;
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
  selection: ModelSelection;
  isDefault: boolean;
  isLegacy: boolean;
  unavailable: boolean;
  isUnavailable: boolean;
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
}

export type ThreadMessageRole = 'user' | 'assistant' | 'system' | 'reasoning';

export interface ThreadMessage {
  id: string;
  role: ThreadMessageRole;
  text: string;
  createdAt: string;
  /** When the message last changed; absent on optimistic sends. */
  updatedAt?: string;
  pending: boolean;
}

interface SubscribeShellPayload {
  requestCompletionMarker: boolean;
  omitIdleSubagents: boolean;
  omitOlderSettled: boolean;
  afterSequence: number;
}

interface SubscribeThreadPayload {
  threadId: string;
  requestCompletionMarker: boolean;
  acceptBoundedSnapshot: boolean;
}

interface ForceStopThreadPayload {
  threadId: string;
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

interface RawShellThread {
  id?: string;
  title?: string;
  updatedAt?: string;
  status?: string;
  projectId?: string;
  providerInstanceId?: string;
  modelSelection?: object;
  runtimeMode?: string;
  interactionMode?: string;
  lineage?: RawThreadLineage;
  branch?: string | null;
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
  hasActionableProposedPlan?: boolean;
}

interface RawPendingRuntimeRequest {
  id?: string;
  kind?: string;
  createdAt?: string;
}

interface RawShellProject {
  id?: string;
  title?: string;
  workspaceRoot?: string;
  environmentId?: string;
  environmentLabel?: string;
  archivedAt?: string | null;
  defaultModelSelection?: object | null;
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
}

interface RawProviderModelEntry {
  slug?: string;
  name?: string;
  subProvider?: string;
  isCustom?: boolean;
  isDefault?: boolean;
  isLegacy?: boolean;
}

interface RawProviderAuthEntry {
  status?: string;
}

interface RawProviderEntry {
  instanceId?: string;
  driver?: string;
  displayName?: string;
  enabled?: boolean;
  installed?: boolean;
  availability?: string;
  auth?: RawProviderAuthEntry;
  models?: RawProviderModelEntry[];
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
}

interface RawServerSettingsEntry {
  providerInstances?: Record<string, RawProviderInstanceEntry>;
  projectSettingsOverrides?: Record<string, RawProjectOverrideEntry>;
  // Null means "never configured"; defaults fill missing keys, not null.
  providerModelPreferences?: Record<string, RawModelPreferencesEntry> | null;
}

interface RawServerConfigEntry {
  providers?: RawProviderEntry[];
  settings?: RawServerSettingsEntry;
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
}

interface RawFailureInfo {
  message?: string;
}

interface RawTurnItem {
  id?: string;
  type?: string;
  messageId?: string;
  text?: string;
  markdown?: string;
  message?: string;
  streaming?: boolean;
  createdAt?: string;
  updatedAt?: string;
  failure?: RawFailureInfo;
}

interface RawProjectedTurnItem {
  position?: number;
  item?: RawTurnItem;
}

interface RawRunRecord {
  id?: string;
  status?: string;
}

interface RawAppThread {
  id?: string;
  title?: string;
  status?: string;
}

interface RawThreadProjection {
  thread?: RawAppThread;
  messages?: RawConversationMessage[];
  visibleTurnItems?: RawProjectedTurnItem[];
  turnItems?: RawTurnItem[];
  runs?: RawRunRecord[];
  projection?: RawThreadProjection;
  historyCursor?: string | null;
  hasMoreHistory?: boolean;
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

function safeInt(value: number | undefined): number {
  return typeof value === 'number' ? value : 0;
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
  const runtimeStatus: string =
    latestRunId.length > 0 ? safeString(raw.activityRunStatus ?? raw.status) : '';
  const latestRunStatus: string = latestRunId.length > 0
    ? (status === 'idle' ? 'completed' : status)
    : '';
  const requestKind: string = raw.pendingRuntimeRequest !== null && raw.pendingRuntimeRequest !== undefined
    ? safeString(raw.pendingRuntimeRequest.kind)
    : '';
  const requestCreatedAt: string = raw.pendingRuntimeRequest !== null && raw.pendingRuntimeRequest !== undefined
    ? safeString(raw.pendingRuntimeRequest.createdAt)
    : '';
  return {
    id: raw.id,
    title: title,
    updatedAt: updatedAt,
    status: status,
    projectId: projectId,
    projectTitle: project !== undefined ? safeString(project.title) : '',
    environmentId: project !== undefined ? safeString(project.environmentId) : '',
    environmentLabel: project !== undefined ? safeString(project.environmentLabel) : '',
    branch: safeString(raw.branch),
    providerInstanceId: safeString(raw.providerInstanceId),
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

function normalizeMessageRole(raw: string | undefined): ThreadMessageRole {
  if (raw === 'user' || raw === 'assistant' || raw === 'system' || raw === 'reasoning') {
    return raw;
  }
  return 'assistant';
}

function extractTurnItemAsMessage(
  rawItem: RawTurnItem,
  fallbackCreatedAt: string,
  messageTextById: Map<string, string>,
): ThreadMessage | null {
  const itemType: string = typeof rawItem.type === 'string' ? rawItem.type : '';
  const createdAt: string = typeof rawItem.createdAt === 'string'
    ? rawItem.createdAt
    : (typeof rawItem.updatedAt === 'string' ? rawItem.updatedAt : fallbackCreatedAt);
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
    return { id: id, role: 'user', text: text, createdAt: createdAt, updatedAt: updatedAt, pending: false };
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
    return {
      id: id,
      role: 'assistant',
      text: text,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: rawItem.streaming === true,
    };
  }
  if (itemType === 'proposed_plan') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    const markdown: string = typeof rawItem.markdown === 'string' ? rawItem.markdown : '';
    if (id.length === 0 || markdown.length === 0) {
      return null;
    }
    return {
      id: id,
      role: 'assistant',
      text: markdown,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: rawItem.streaming === true,
    };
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
    return { id: id, role: 'system', text: detail, createdAt: createdAt, updatedAt: updatedAt, pending: false };
  }
  if (itemType === 'reasoning') {
    const id: string = typeof rawItem.id === 'string' ? rawItem.id : '';
    const text: string = typeof rawItem.text === 'string' ? rawItem.text : '';
    if (id.length === 0 || text.length === 0) {
      return null;
    }
    const streaming: boolean = rawItem.streaming === true;
    return {
      id: id,
      role: 'reasoning',
      text: text,
      createdAt: createdAt,
      updatedAt: updatedAt,
      pending: streaming,
    };
  }
  return null;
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
  return { instanceId: instanceId, model: model };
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
  return { id: id, title: title, workspaceRoot: workspaceRoot };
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
    const displayName: string = typeof provider.displayName === 'string' ? provider.displayName.trim() : '';
    const driverLabel: string = driver.length > 0 ? driverDisplayLabel(driver) : instanceId;
    const providerLabel: string = displayName.length > 0 ? displayName : driverLabel;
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
      if (!isCustom && hidden.indexOf(slug) >= 0) {
        continue;
      }
      const name: string = typeof model.name === 'string' && model.name.trim().length > 0
        ? model.name.trim()
        : slug;
      const selection: ModelSelection = { instanceId: instanceId, model: slug };
      const isLegacy: boolean = model.isLegacy === true;
      const option: ModelOption = {
        key: `${instanceId}:${slug}`,
        label: name,
        subtitle: typeof model.subProvider === 'string' ? model.subProvider : '',
        provider: instanceId,
        providerKey: instanceId,
        providerLabel: providerLabel,
        providerDriver: driver,
        selection: selection,
        isDefault: model.isDefault === true,
        isLegacy: isLegacy,
        // Legacy models stay selectable; the default picker never seeds one.
        unavailable: false,
        isUnavailable: false,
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
      return !options[i].unavailable && !options[i].isLegacy;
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

export class ThreadStore {
  private readonly client: RpcClient;
  private readonly threadMap: Map<string, ThreadSummary> = new Map<string, ThreadSummary>();
  private readonly messageMap: Map<string, ThreadMessage> = new Map<string, ThreadMessage>();
  private messageOrder: string[] = [];
  private readonly threadsChangedHandlers: Array<() => void> = [];
  private readonly messagesChangedHandlers: Array<() => void> = [];
  private readonly errorHandlers: Array<(message: string) => void> = [];

  private shellSubscription: RpcSubscription<ShellStreamItem> | null = null;
  private threadSubscription: RpcSubscription<ThreadStreamItem> | null = null;
  private activeThreadId: string | null = null;
  private activeThreadStatusValue: string = 'idle';
  private activeRunId: string | null = null;
  private openGeneration: number = 0;
  private historyCursorValue: string | null = null;
  private hasMoreHistoryValue: boolean = false;
  private threadLoadingValue: boolean = false;
  private shellSynchronizedValue: boolean = false;
  private shellSnapshotSequenceValue: number = 0;
  private api: EnvironmentApi | undefined = undefined;
  private shellSeedError: string = '';
  private debugRawThreadCount: number = 0;
  private debugChunkCount: number = 0;
  /** The trimmed snapshot's older-settled cut, and how many rows this page has consumed. */
  private olderSettledCursor: OlderSettledCursor | null = null;
  private olderSettledRemaining: number = 0;
  private loadingOlderSettled: boolean = false;
  private defaultProjectId: string | null = null;
  // The newest thread carries a provider instance the server still accepts; older
  // project defaults can point at a provider that has since been disabled.
  private newestThreadAt: string = '';
  private newestThreadProjectId: string | null = null;
  private newestThreadSelection: object | null = null;
  private defaultRuntimeMode: string = 'full-access';
  private defaultInteractionMode: string = 'default';
  private modelOptionsCache: ModelOption[] = [];
  private modelOptionsLoaded: boolean = false;
  private modelOptionsSettings: RawServerSettingsEntry | undefined = undefined;
  private shellLaunchThreadHints: Map<string, RawShellThread> = new Map<string, RawShellThread>();
  private shellLaunchProjects: Map<string, RawShellProject> = new Map<string, RawShellProject>();
  private closed: boolean = false;

  constructor(client: RpcClient, api?: EnvironmentApi) {
    this.client = client;
    this.api = api;
  }

  async start(): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    if (this.shellSubscription !== null) {
      this.shellSubscription.interrupt();
      this.shellSubscription = null;
    }
    // The WebSocket snapshot for this account is ~6.6 MB and loses parts on device,
    // so the list is seeded over HTTP and the socket only carries deltas.
    if (this.api !== undefined) {
      try {
        const rawSnapshot: object = await this.api.shellSnapshot();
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
      } catch (caught) {
        // Fall back to the socket snapshot, but keep the reason visible.
        const failed: Error = caught as Error;
        this.shellSeedError = typeof failed.message === 'string' ? failed.message : `${caught}`;
      }
    }
    const payload: SubscribeShellPayload = {
      requestCompletionMarker: true,
      omitIdleSubagents: true,
      omitOlderSettled: true,
      afterSequence: this.shellSnapshotSequenceValue,
    };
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
        if (this.applyShellItem(items[i] as RawShellStreamItem)) {
          changed = true;
        }
      }
      if (changed) {
        this.emitThreadsChanged();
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
        return;
      }
      let lastSettledAt: string | null = null;
      let lastThreadId: string | null = null;
      for (let i: number = 0; i < rows.length; i++) {
        const row: RawShellThread = rows[i];
        this.rememberShellThreadHint(row);
        const summary: ThreadSummary | null = toThreadSummary(row, this.shellLaunchProjects);
        if (summary !== null && isListedShellThread(row)) {
          this.threadMap.set(summary.id, summary);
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

  /** Keeps the older-settled cut from the snapshot so paging starts where the trim stopped. */
  private applyOlderSettledCut(olderSettled: RawOlderSettled | undefined): void {
    if (olderSettled === undefined) {
      this.olderSettledCursor = null;
      this.olderSettledRemaining = 0;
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
    if (typeof olderSettled.before === 'string' && olderSettled.before.length > 0) {
      const start: OlderSettledCursor = { settledAt: olderSettled.before };
      this.olderSettledCursor = start;
    } else {
      this.olderSettledCursor = null;
    }
  }

  threads(): ThreadSummary[] {
    const out: ThreadSummary[] = [];
    this.threadMap.forEach((summary: ThreadSummary) => {
      out.push(summary);
    });
    out.sort((a: ThreadSummary, b: ThreadSummary) => compareIsoDesc(a.updatedAt, b.updatedAt));
    return out;
  }

  onThreadsChanged(handler: () => void): void {
    this.threadsChangedHandlers.push(handler);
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
    this.activeThreadId = threadId;
    const shellSummary: ThreadSummary | undefined = this.threadMap.get(threadId);
    this.activeThreadStatusValue = shellSummary !== undefined ? shellSummary.status : 'idle';
    this.activeRunId = null;
    this.messageMap.clear();
    this.messageOrder = [];
    this.historyCursorValue = null;
    this.hasMoreHistoryValue = false;
    this.threadLoadingValue = true;
    this.emitMessagesChanged();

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

  currentThreadId(): string | null {
    return this.activeThreadId;
  }

  currentThreadStatus(): string {
    return this.activeThreadStatusValue;
  }

  isThreadLoading(): boolean {
    return this.threadLoadingValue;
  }

  isShellSynchronized(): boolean {
    return this.shellSynchronizedValue;
  }

  private launchProjectId(): string | null {
    return this.newestThreadProjectId !== null ? this.newestThreadProjectId : this.defaultProjectId;
  }

  private projectIdForThread(threadId: string): string | null {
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

  async refreshModelOptions(): Promise<ModelOption[]> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const raw: object = await this.client.request(METHOD_GET_CONFIG, EMPTY_PAYLOAD);
    const config: RawServerConfigEntry = raw as RawServerConfigEntry;
    this.modelOptionsSettings = config.settings;
    this.modelOptionsCache = buildModelOptions(config);
    this.modelOptionsLoaded = true;
    return this.modelOptionsCache.slice();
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
      if (options[i].isDefault && !options[i].unavailable && !options[i].isLegacy) {
        return options[i].selection;
      }
    }
    for (let i: number = 0; i < options.length; i++) {
      if (!options[i].unavailable && !options[i].isLegacy) {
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
    if (text.length === 0) {
      throw new Error('The message must not be empty');
    }
    const strategy: LaunchThreadWorkspaceStrategy = { type: 'root' };
    const attachments: object[] = [];
    const initialMessage: LaunchThreadInitialMessage = {
      text: text,
      messageId: randomUuidV4(),
      attachments: attachments,
    };
    const resolvedTitle: string = input.title !== undefined && input.title.trim().length > 0
      ? input.title.trim()
      : titleSeedFrom(text);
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

  /**
   * The server's "no project" scratch project, created on first use. Its shell row
   * arrives with the next delta; a local hint keeps the draft openable meanwhile.
   */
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

  canStopCurrentThread(): boolean {
    return this.activeRunId !== null || isThreadActiveStatus(this.activeThreadStatusValue);
  }

  hasMoreHistory(): boolean {
    // The bounded snapshot only carries the newest window and the HTTP history endpoint
    // is not wired in, so the UI must not offer a control that cannot load anything.
    return HISTORY_PAGING_SUPPORTED && this.hasMoreHistoryValue;
  }

  messages(): ThreadMessage[] {
    const out: ThreadMessage[] = [];
    for (let i: number = 0; i < this.messageOrder.length; i++) {
      const msg: ThreadMessage | undefined = this.messageMap.get(this.messageOrder[i]);
      if (msg === undefined) {
        continue;
      }
      // Providers emit reasoning as several adjacent items; collapse a run into one
      // collapsible block while keeping its real position in the turn.
      const last: ThreadMessage | null = out.length > 0 ? out[out.length - 1] : null;
      if (msg.role === 'reasoning' && last !== null && last.role === 'reasoning') {
        const mergedText: string = last.text.length > 0 && msg.text.length > 0
          ? `${last.text}\n\n${msg.text}`
          : `${last.text}${msg.text}`;
        out[out.length - 1] = {
          id: last.id,
          role: 'reasoning',
          text: mergedText,
          createdAt: last.createdAt.length > 0 ? last.createdAt : msg.createdAt,
          pending: last.pending || msg.pending,
        };
        continue;
      }
      out.push(msg);
    }
    return out;
  }

  onMessagesChanged(handler: () => void): void {
    this.messagesChangedHandlers.push(handler);
  }

  onError(handler: (message: string) => void): void {
    this.errorHandlers.push(handler);
  }

  async sendMessage(text: string): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const threadId: string | null = this.activeThreadId;
    if (threadId === null || threadId.length === 0) {
      throw new Error('Select a thread first');
    }
    const trimmed: string = text.trim();
    if (trimmed.length === 0) {
      throw new Error('The message must not be empty');
    }
    const commandId: string = randomUuidV4();
    const messageId: string = randomUuidV4();
    const optimistic: ThreadMessage = {
      id: messageId,
      role: 'user',
      text: text,
      createdAt: new Date().toISOString(),
      pending: true,
    };
    this.upsertMessage(optimistic);
    this.emitMessagesChanged();

    const command: object = buildMessageDispatchCommand({
      threadId: threadId,
      text: text,
      commandId: commandId,
      messageId: messageId,
      attachments: [],
    });
    try {
      await this.client.request(METHOD_DISPATCH_COMMAND, command);
    } catch (caught) {
      const existing: ThreadMessage | undefined = this.messageMap.get(messageId);
      if (existing !== undefined && existing.pending) {
        this.removeMessage(messageId);
        this.emitMessagesChanged();
      }
      throw new Error(formatErrorMessage(caught as Object));
    }
  }

  async stopThread(): Promise<void> {
    if (this.closed) {
      throw new Error('The thread store is closed');
    }
    const threadId: string | null = this.activeThreadId;
    if (threadId === null || threadId.length === 0) {
      throw new Error('Select a thread first');
    }
    const payload: ForceStopThreadPayload = { threadId: threadId };
    await this.client.request(METHOD_FORCE_STOP_THREAD, payload);
  }

  // TODO(history): use historyCursor to load older messages once the HTTP history endpoint
  // is wired in. Until then hasMoreHistory() stays false, so no control reaches this.
  async loadOlderHistory(): Promise<void> {
    if (this.historyCursorValue === null || !this.hasMoreHistoryValue) {
      return;
    }
    return;
  }

  close(): void {
    this.closed = true;
    this.openGeneration += 1;
    if (this.shellSubscription !== null) {
      this.shellSubscription.interrupt();
      this.shellSubscription = null;
    }
    if (this.threadSubscription !== null) {
      this.threadSubscription.interrupt();
      this.threadSubscription = null;
    }
    this.activeThreadId = null;
    this.activeRunId = null;
    this.threadMap.clear();
    this.shellLaunchThreadHints.clear();
    this.shellLaunchProjects.clear();
    this.messageMap.clear();
    this.messageOrder = [];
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
    for (let i: number = 0; i < staleIds.length; i++) {
      this.threadMap.delete(staleIds[i]);
    }
    for (let i: number = 0; i < list.length; i++) {
      const item: RawShellThread = list[i];
      if (!isListedShellThread(item)) {
        continue;
      }
      const summary: ThreadSummary | null = toThreadSummary(item, this.shellLaunchProjects);
      if (summary !== null) {
        this.threadMap.set(summary.id, summary);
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
    const archiveLocation: boolean = location === 'archive';
    if (archiveLocation || !isListedShellThread(rawThread)) {
      return this.threadMap.delete(summary.id);
    }
    this.threadMap.set(summary.id, summary);
    if (this.activeThreadId === summary.id) {
      this.activeThreadStatusValue = summary.status;
    }
    return true;
  }

  private applyShellItem(raw: RawShellStreamItem): boolean {
    this.debugChunkCount = this.debugChunkCount + 1;
    const kind: string = typeof raw.kind === 'string' ? raw.kind : '';
    if (kind === 'synchronized') {
      this.shellSynchronizedValue = true;
      return true;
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
      const enrichment: boolean = Array.isArray(raw.resolvedRepositoryIdentityRoots);
      if (enrichment) {
        return false;
      }
      this.shellSnapshotSequenceValue = nextSequence;
      this.replaceShellThreadsFromSnapshot(snapshot.threads);
      this.applyOlderSettledCut(snapshot.olderSettled);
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
      const removed: boolean = this.threadMap.delete(raw.threadId);
      this.shellLaunchThreadHints.delete(raw.threadId);
      return removed;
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
      return this.refreshThreadsForProject(raw.project);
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
      if (existing !== undefined && existing.pending) {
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

    if (projection.thread !== undefined && typeof projection.thread.status === 'string') {
      this.activeThreadStatusValue = projection.thread.status;
    }
    this.activeRunId = null;
    if (Array.isArray(projection.runs)) {
      for (let i: number = 0; i < projection.runs.length; i++) {
        const run: RawRunRecord = projection.runs[i];
        if (typeof run.status === 'string' && isThreadActiveStatus(run.status)) {
          this.activeRunId = typeof run.id === 'string' ? run.id : null;
          this.activeThreadStatusValue = run.status;
        }
      }
    }

    const messageTextById: Map<string, string> = new Map<string, string>();
    const rawMessages: RawConversationMessage[] = Array.isArray(projection.messages)
      ? projection.messages
      : [];
    for (let i: number = 0; i < rawMessages.length; i++) {
      const m: RawConversationMessage = rawMessages[i];
      if (typeof m.id === 'string' && typeof m.text === 'string') {
        messageTextById.set(m.id, m.text);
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
      const extracted: ThreadMessage | null = extractTurnItemAsMessage(entry.item, '', messageTextById);
      if (extracted !== null) {
        this.upsertMessage(extracted);
      }
    }

    if (visibleItems.length === 0 && Array.isArray(projection.turnItems)) {
      for (let i: number = 0; i < projection.turnItems.length; i++) {
        const extracted: ThreadMessage | null = extractTurnItemAsMessage(
          projection.turnItems[i],
          '',
          messageTextById,
        );
        if (extracted !== null) {
          this.upsertMessage(extracted);
        }
      }
    }

    for (let i: number = 0; i < rawMessages.length; i++) {
      const m: RawConversationMessage = rawMessages[i];
      if (typeof m.id !== 'string' || m.id.length === 0) {
        continue;
      }
      if (!this.messageMap.has(m.id)) {
        const role: ThreadMessageRole = normalizeMessageRole(m.role);
        const streaming: boolean = m.streaming === true;
        const pending: boolean = role === 'user' ? false : streaming;
        const messageCreatedAt: string = typeof m.createdAt === 'string' ? m.createdAt : '';
        this.upsertMessage({
          id: m.id,
          role: role,
          text: typeof m.text === 'string' ? m.text : '',
          createdAt: messageCreatedAt,
          updatedAt: typeof m.updatedAt === 'string' ? m.updatedAt : messageCreatedAt,
          pending: pending,
        });
      }
    }

    for (let i: number = 0; i < pendingOptimistic.length; i++) {
      const opt: ThreadMessage = pendingOptimistic[i];
      if (!this.messageMap.has(opt.id)) {
        this.upsertMessage(opt);
      }
    }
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
    if (eventType === 'message.updated') {
      const msg: RawConversationMessage = event.payload as RawConversationMessage;
      if (typeof msg.id !== 'string' || msg.id.length === 0) {
        return false;
      }
      const role: ThreadMessageRole = normalizeMessageRole(msg.role);
      const streaming: boolean = msg.streaming === true;
      const pending: boolean = role === 'user' ? false : streaming;
      const eventCreatedAt: string = typeof msg.createdAt === 'string' ? msg.createdAt : occurredAt;
      this.upsertMessage({
        id: msg.id,
        role: role,
        text: typeof msg.text === 'string' ? msg.text : '',
        createdAt: eventCreatedAt,
        updatedAt: typeof msg.updatedAt === 'string' ? msg.updatedAt : eventCreatedAt,
        pending: pending,
      });
      return true;
    }
    if (eventType === 'turn-item.updated') {
      const emptyMap: Map<string, string> = new Map<string, string>();
      const extracted: ThreadMessage | null = extractTurnItemAsMessage(
        event.payload as RawTurnItem,
        occurredAt,
        emptyMap,
      );
      if (extracted === null) {
        return false;
      }
      const existing: ThreadMessage | undefined = this.messageMap.get(extracted.id);
      if (extracted.text.length === 0 && existing !== undefined && existing.text.length > 0) {
        this.upsertMessage({
          id: extracted.id,
          role: extracted.role,
          text: existing.text,
          createdAt: extracted.createdAt.length > 0 ? extracted.createdAt : existing.createdAt,
          pending: extracted.pending,
        });
      } else {
        this.upsertMessage(extracted);
      }
      return true;
    }
    if (eventType === 'run.created' || eventType === 'run.updated') {
      const run: RawRunRecord = event.payload as RawRunRecord;
      if (typeof run.status === 'string') {
        if (isThreadActiveStatus(run.status)) {
          this.activeRunId = typeof run.id === 'string' ? run.id : this.activeRunId;
          this.activeThreadStatusValue = run.status;
        } else if (typeof run.id === 'string' && this.activeRunId === run.id) {
          this.activeRunId = null;
          this.activeThreadStatusValue = run.status;
        }
        return true;
      }
      return false;
    }
    if (eventType === 'thread.deleted') {
      this.activeThreadStatusValue = 'deleted';
      this.activeRunId = null;
      return true;
    }
    return false;
  }

  private upsertMessage(message: ThreadMessage): void {
    const exists: boolean = this.messageMap.has(message.id);
    this.messageMap.set(message.id, message);
    if (!exists) {
      this.messageOrder.push(message.id);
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
