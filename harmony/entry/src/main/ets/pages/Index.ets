import { originalRendererLaunchQualified } from '../OriginalRendererLaunchGate';
import { currentRendererWindowScope } from '../renderer/RendererWindowScope';
import { RendererSessionCacheFence } from '../renderer/RendererSessionCacheFence';
import { writeWidgetAgentCount } from '../widget/WidgetSnapshot';
import {
  ThreadPullRequestBadgeView, ThreadLinkedRequestSheetPresentation, ThreadPullRequestSheetRow,
  presentThreadLinkedRequestSheet, resolveThreadPullRequestBadge, threadLinkedRequestRowTitle,
  threadPullRequestBadgeOpensList, threadPullRequestGlyph, threadPullRequestLinks,
  threadPullRequestSheetRows, visibleThreadPullRequestLinks,
} from './components/ThreadPullRequestBadge';
import { NativeIcon, NativeIcons, pullRequestBadgeIcon, pullRequestBadgeTint } from './components/NativeIcons';
import { WorkspaceCommandPalette } from './components/WorkspaceCommandPalette';
import { WorkspaceCommand, workspaceCommandById } from './components/WorkspaceCommands';
import { KeyCode } from '@kit.InputKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { PENDING_NEW_TASK_SHORTCUT_KEY, newTaskShortcutPending } from '../model/LauncherShortcut';
import { decodePendingThreadPromptLink, exactPromptLinkTarget, PENDING_THREAD_PROMPT_LINK_KEY,
  ThreadPromptLink } from '../model/ThreadPromptLink';
import { registerIncomingShareTarget } from '../model/IncomingShare';
import { ThreadPromptLinkReview } from './ThreadPromptLinkReview';
import { ProjectCloneUpdate, ProjectSourceInput, ProjectSourceResult } from './components/ProjectSourceModel';
import { scheduledTaskWriteAllowed, ScheduledTaskEditSession } from '../model/ScheduledTaskEdit';
import { GuestShareReview } from './components/GuestShareModel';
import { APP_DISPLAY_LANGUAGE_KEY, AppDisplayLanguage, appText } from '../model/AppLanguage';
import { AppLanguageStore } from '../state/AppLanguageStore';
import { BackgroundWorkItem } from './components/BackgroundWorkModel';
import { CompactShelfReturnState } from './components/CompactShelfReturnState';
import {
  FoldWorkspaceMode, FoldWorkspacePosture, WorkspaceFoldCrease, WorkspaceFoldLayout,
  overlaySidebarVisibleOnRoute, resolveWorkspaceFoldLayout,
} from './components/WorkspaceFoldLayout';
import { IosTheme } from './components/IosTheme';
import {
  applyAppearanceTokens,
  applyApplicationColorMode,
  installAppearancePreferencePersistence,
  readStoredColorScheme,
} from './components/AppearancePrefs';
import { installShelfPreferencePersistence } from './components/ShelfPrefs';
import { curves, display, KeyboardAvoidMode, window } from '@kit.ArkUI';
import { EnvironmentApi } from '../net/EnvironmentApi';
import { randomUuidV4 } from '../net/Crypto';
import { common } from '@kit.AbilityKit';
import { CredentialStore } from '../auth/CredentialStore';
import { PairedEnvironment, PairingAuth, RendererPairingOwner } from '../auth/PairingAuth';
import { T3HttpClient } from '../net/HttpClient';
import { T3WebSocket } from '../net/T3WebSocket';
import { parseOrigin } from '../net/UrlUtil';
import { RpcClient } from '../rpc/RpcClient';
import {
  DraftLaunchWorkspace,
  DraftWorkspaceMode,
  DraftWorkspaceSelection,
} from '../state/DraftWorkspaceStore';
import {
  ApprovalDecision,
  CommandExecutionItemView,
  LaunchThreadInput,
  ModelOption,
  ModelSelection,
  PendingRuntimeRequestView,
  ProjectScriptSummary,
  ProjectSummary,
  ProviderSlashMenuItem,
  ProposedPlanView,
  QueuedRunView,
  SendMessageMode,
  ThreadAttachment,
  ThreadMessage,
  ThreadStore,
  ThreadSummary,
  ThreadPullRequestLinkView,
  ThreadTurnItemDetailOutcome,
  TodoStepView,
} from '../state/ThreadStore';
import { RecentThreads, RecentThreadSnapshot, RendererLoadedThreadCache, RECENT_THREADS_SCHEMA_VERSION } from '../state/RecentThreads';
import { DiffStore } from '../state/DiffStore';
import { ThreadHeaderStore } from '../state/ThreadHeaderStore';
import { FilesConnectionRef, FilesStore, resolveAssetUrl } from '../state/FilesStore';
import { TerminalOutputStore } from '../state/TerminalOutputStore';
import { PtyTerminalSessionInfo, PtyTerminalStore } from '../state/PtyTerminalStore';
import { withDraftEnvironment, UnsentDraftsStore, UnsentTaskDraft } from '../state/UnsentDraftsStore';
import {
  AttachmentUploadStore,
  UploadedChatAttachment,
  toChatAttachmentPayloads,
  toComposerContextChips,
} from '../state/AttachmentUploadStore';
import { UsageStore } from '../state/UsageStore';
import { PullRequestEntryView, PullRequestsStore } from '../state/PullRequestsStore';
import { PullRequestDetailView } from './PullRequestDetailView';
import { ChangeRequestLinkTarget, parseChangeRequestLink } from './components/ChangeRequestLink';
import { IssueEntryView, IssuesStore } from '../state/IssuesStore';
import { ConnectionPhase, formatErrorMessage, isThreadActiveStatus } from '../model/ViewModels';
import { ComposerFollowUpBehavior } from './components/ComposerActionButton';
import { ComposerContextChipItem } from './components/ComposerContextChips';
import {
  ModelOptionItem,
  ModelSelectionPayload,
  ProviderOptionChoice,
  ProviderOptionDescriptor,
  ProviderOptionSelection,
} from './components/ComposerModelControl';
import { ComposerSlashItem } from './components/ComposerSlashSheet';
import { isClearComposerCommand, parseSideChatCommand } from './components/ComposerTriggers';
import { Connect } from './Connect';
import { ThreadList } from './ThreadList';
import { ThreadView } from './ThreadView';
import { ThreadFiles } from './ThreadFiles';
import { ThreadDiffView } from './ThreadDiffView';
import { TerminalCommandChoice, ThreadTerminalView } from './ThreadTerminalView';
import { ArchivedThreadsView } from './ArchivedThreadsView';
import { UsageView } from './UsageView';
import { SettingsView } from './SettingsView';
import { SavedEnvironmentSummary, EnvironmentRowState } from './SettingsModel';
import { durableReadString, durableWriteString } from './components/UiDurablePrefs';
import { window as ohosWindow } from '@kit.ArkUI';
import { getCachedPushRegistrationSnapshot } from '../push/PushRegistration';
import { NotificationRoute, parseNotificationRoute } from '../push/NotificationRoute';
import { StoredCredential } from '../auth/CredentialStore';
import { PullRequestProjectOption, PullRequestsView } from './PullRequestsView';
import { IssuesView } from './IssuesView';
import { WorkflowsReadView } from './WorkflowsReadView';
import { WorkspaceTabsBar } from './components/WorkspaceTabsBar';
import { WORKSPACE_NAVIGATION_PREFS_KEY, WORKSPACE_NAVIGATION_DEFAULTS,
  resolveWorkspaceStartTab } from './components/WorkspaceNavigationPrefs';
import { sweepStalePdfPreviewCacheOnce } from './components/PdfPreviewDownload';
import { ProjectScriptView, TerminalSessionSummaryView } from './components/ThreadHeaderTerminalMenu';
import {
  canPrepareTriage, prepareTriageDraft, sameTriageLease, TriageLease, TriagePreparedDraft, TriageSessionWire,
  triageDraftAllowed,
} from '../model/TriageDraft';
import { NewTaskDraft } from './NewTaskDraft';
import { NewTaskProjectPicker } from './NewTaskProjectPicker';
import { DraftEnvironmentOption, NewTaskEnvironmentPicker } from './NewTaskEnvironmentPicker';
import { draftLaunchEnvironmentId, matchProjectOnEnvironment } from './components/DraftEnvironmentSelection';
import { ThreadNavEntry, popThreadStack, pushThreadOverThread, threadBelow } from './components/ThreadNavStack';

const RECENT_THREAD_LIMIT: number = 16;
const MAX_RECONNECT_DELAY_MS: number = 30_000;
/** iOS supervisor BACKOFF_RESET_AFTER_MS: a link that held this long starts the next outage's backoff from zero. */
const BACKOFF_RESET_AFTER_MS: number = 30_000;
/** iOS supervisor RETRY_BASE_DELAY_MS / RETRY_MAX_DELAY_MS. */
const PEER_RETRY_BASE_MS: number = 1_000;
const PEER_RETRY_MAX_MS: number = 300_000;
const RECONNECT_LOG_DOMAIN: number = 0x3201;
const RECONNECT_LOG_TAG: string = 'T3Reconnect';
const RECENT_THREADS_SAVE_DELAY_MS: number = 1_000;
const ATTACHMENT_URL_CACHE_TTL_MS: number = 15 * 60 * 1000;
const ATTACHMENT_URL_CACHE_MAX_ENTRIES: number = 128;

interface CachedAttachmentUrl {
  url: string;
  expiresAtMs: number;
}

function toProjectScriptViews(scripts: ProjectScriptSummary[]): ProjectScriptView[] {
  const out: ProjectScriptView[] = [];
  for (let i: number = 0; i < scripts.length; i++) {
    const script: ProjectScriptSummary = scripts[i];
    out.push({
      id: script.id,
      name: script.name,
      command: script.command,
      icon: script.icon,
      runOnWorktreeCreate: script.runOnWorktreeCreate,
      runOnSettle: script.runOnSettle,
    });
  }
  return out;
}

function toTerminalSessionViews(sessions: PtyTerminalSessionInfo[]): TerminalSessionSummaryView[] {
  const out: TerminalSessionSummaryView[] = [];
  for (let i: number = 0; i < sessions.length; i++) {
    const session: PtyTerminalSessionInfo = sessions[i];
    out.push({
      terminalId: session.terminalId,
      status: session.status,
      cwd: session.cwd,
      hasRunningSubprocess: false,
      label: session.label,
    });
  }
  return out;
}

/** True when a label is just host:port (or a raw URL host) — not a friendly server name. */
function looksLikeHostPort(label: string): boolean {
  const trimmed: string = label.trim();
  if (trimmed.length === 0) {
    return true;
  }
  if (trimmed.indexOf(' ') >= 0) {
    return false;
  }
  const colon: number = trimmed.lastIndexOf(':');
  if (colon <= 0 || colon >= trimmed.length - 1) {
    return false;
  }
  const port: string = trimmed.substring(colon + 1);
  for (let i: number = 0; i < port.length; i++) {
    const code: number = port.charCodeAt(i);
    if (code < 48 || code > 57) {
      return false;
    }
  }
  const host: string = trimmed.substring(0, colon);
  // IPv4 or hostname-like tokens without spaces already guaranteed.
  let hasDigit: boolean = false;
  let hasDot: boolean = false;
  for (let i: number = 0; i < host.length; i++) {
    const ch: string = host.substring(i, i + 1);
    const code: number = host.charCodeAt(i);
    if (ch === '.') {
      hasDot = true;
      continue;
    }
    if (code >= 48 && code <= 57) {
      hasDigit = true;
      continue;
    }
    if ((code >= 65 && code <= 90) || (code >= 97 && code <= 122) || ch === '-' || ch === '_') {
      continue;
    }
    return false;
  }
  return hasDigit || hasDot || host.length > 0;
}

/** ThreadStore's option shape is a superset of the composer's; copy the fields it reads. */
function toModelOptionItems(options: ModelOption[]): ModelOptionItem[] {
  const out: ModelOptionItem[] = [];
  for (let i: number = 0; i < options.length; i++) {
    const option: ModelOption = options[i];
    const selection: ModelSelectionPayload = {
      instanceId: option.selection.instanceId,
      model: option.selection.model,
      options: option.selection.options,
    };
    let descriptors: ProviderOptionDescriptor[] | undefined = undefined;
    if (option.optionDescriptors !== undefined && option.optionDescriptors.length > 0) {
      const mappedDescs: ProviderOptionDescriptor[] = [];
      for (let d: number = 0; d < option.optionDescriptors.length; d++) {
        const src = option.optionDescriptors[d];
        let mappedChoices: ProviderOptionChoice[] | undefined = undefined;
        if (src.options !== undefined && src.options.length > 0) {
          const choices: ProviderOptionChoice[] = [];
          for (let c: number = 0; c < src.options.length; c++) {
            const srcChoice = src.options[c];
            const mappedChoice: ProviderOptionChoice = {
              id: srcChoice.id,
              label: srcChoice.label,
              description: srcChoice.description,
              isDefault: srcChoice.isDefault,
            };
            choices.push(mappedChoice);
          }
          mappedChoices = choices;
        }
        const descType: 'select' | 'boolean' = src.type === 'boolean' ? 'boolean' : 'select';
        const mappedDesc: ProviderOptionDescriptor = {
          id: src.id,
          label: src.label,
          description: src.description,
          type: descType,
          options: mappedChoices,
          currentValue: src.currentValue,
          promptInjectedValues: src.promptInjectedValues,
        };
        mappedDescs.push(mappedDesc);
      }
      descriptors = mappedDescs;
    }
    const slug: string = option.selection.model.trim();
    const item: ModelOptionItem = {
      key: option.key,
      label: option.label,
      // Compact chips prefer the model slug when the display name is long / noisy.
      shortName: slug.length > 0 && slug.length <= 28 ? slug : option.label,
      subtitle: option.subtitle,
      providerKey: option.providerKey,
      providerLabel: option.providerLabel,
      providerDriver: option.providerDriver,
            providerIconUrl: option.providerIconUrl,
      isDefault: option.isDefault,
      isLegacy: option.isLegacy,
      isUnavailable: option.isUnavailable,
      isFavorite: option.isFavorite === true,
      isHidden: option.isHidden === true,
      canHide: option.canHide === true,
      supportedRuntimeModes: option.supportedRuntimeModes,
      optionDescriptors: descriptors,
      selection: selection,
    };
    out.push(item);
  }
  return out;
}

function toSelectionPayload(selection: ModelSelection | null): ModelSelectionPayload | null {
  if (selection === null) {
    return null;
  }
  const options: ProviderOptionSelection[] = [];
  if (selection.options !== undefined) {
    for (let i: number = 0; i < selection.options.length; i++) {
      const option: ProviderOptionSelection = {
        id: selection.options[i].id,
        value: selection.options[i].value,
      };
      options.push(option);
    }
  }
  return {
    instanceId: selection.instanceId,
    model: selection.model,
    options: options.length > 0 ? options : undefined,
  };
}

function normalizeApprovalDecision(raw: string): ApprovalDecision {
  if (
    raw === 'accept' ||
    raw === 'acceptForSession' ||
    raw === 'acceptAlways' ||
    raw === 'decline' ||
    raw === 'cancel'
  ) {
    return raw;
  }
  return 'decline';
}

/** Same merge rule as iOS mergeComposerDraftText: keep text typed during a send. */
function mergeComposerDraftText(existing: string, incoming: string): string {
  if (incoming.length === 0) {
    return existing;
  }
  if (existing.length === 0) {
    return incoming;
  }
  if (existing === incoming || existing.endsWith(`\n\n${incoming}`)) {
    return existing;
  }
  return `${existing}\n\n${incoming}`;
}

/** Restore a failed send's attachments without duplicating chips already present. */
function appendUniqueAttachments(
  current: UploadedChatAttachment[],
  incoming: UploadedChatAttachment[],
): UploadedChatAttachment[] {
  const next: UploadedChatAttachment[] = current.slice();
  const seen: string[] = [];
  for (let i: number = 0; i < next.length; i++) {
    seen.push(next[i].id);
  }
  for (let i: number = 0; i < incoming.length; i++) {
    if (seen.indexOf(incoming[i].id) < 0) {
      next.push(incoming[i]);
      seen.push(incoming[i].id);
    }
  }
  return next;
}

function draftWorkspaceSelectionFromDraft(draft: UnsentTaskDraft): DraftWorkspaceSelection | null {
  const mode: DraftWorkspaceMode = draft.workspaceMode === 'worktree' ? 'worktree' : 'local';
  const branch: string = typeof draft.workspaceBranch === 'string' ? draft.workspaceBranch : '';
  const worktreePath: string =
    mode === 'local' && typeof draft.workspaceWorktreePath === 'string'
      ? draft.workspaceWorktreePath
      : '';
  const startFromOrigin: boolean = mode === 'worktree' && draft.workspaceStartFromOrigin === true;
  if (mode === 'local' && branch.length === 0 && worktreePath.length === 0 && !startFromOrigin) {
    return null;
  }
  return {
    mode: mode,
    branch: branch,
    worktreePath: worktreePath,
    startFromOrigin: startFromOrigin,
  };
}

/** A late callback may only touch the thread/store that started it. */
function isSameThreadTarget(
  capturedThreadId: string,
  capturedStore: ThreadStore | null,
  currentThreadId: string,
  currentStore: ThreadStore | null,
): boolean {
  return capturedThreadId.length > 0 && capturedThreadId === currentThreadId && capturedStore === currentStore;
}

/** A launch result may only clear/navigate the draft that started it. */
function isSameDraftSubmission(
  capturedDraftId: string,
  capturedVersion: number,
  currentDraftId: string,
  currentVersion: number,
): boolean {
  return capturedDraftId === currentDraftId && capturedVersion === currentVersion;
}

function toTerminalCommandChoices(items: CommandExecutionItemView[]): TerminalCommandChoice[] {
  const out: TerminalCommandChoice[] = [];
  for (let i: number = 0; i < items.length; i++) {
    out.push({
      itemId: items[i].itemId,
      label: items[i].label.length > 0 ? items[i].label : 'Command',
      status: items[i].status,
    });
  }
  return out;
}


/** A saved environment kept connected beside the active one, for its thread rows. */
interface PeerShell {
  environmentId: string;
  socket: T3WebSocket;
  store: ThreadStore;
  pullRequestsStore: PullRequestsStore;
  openedAtMs: number;
}

interface LinkedPullRequestOwner {
  threadStore: ThreadStore;
  pullRequestsStore: PullRequestsStore;
}

@Entry
@Component
struct Index {
  @StorageProp(APP_DISPLAY_LANGUAGE_KEY) appLocale: AppDisplayLanguage = 'en';
  @State @Watch('onSelectedThreadChanged') commandPaletteVisible: boolean = false;

  private canOpenCommandPalette(): boolean {
    return this.appForeground && this.phase === 'connected' && this.activeEnv !== null &&
      this.showsWorkspaceTabs() && !this.creatingThread;
  }

  private openCommandPalette(): void {
    if (this.canOpenCommandPalette()) {
      this.commandPaletteVisible = true;
    }
  }

  private dismissCommandPalette(): void {
    this.commandPaletteVisible = false;
  }

  private chooseWorkspaceCommand(id: string): void {
    this.dismissCommandPalette();
    const prefs: string = AppStorage.get<string>(WORKSPACE_NAVIGATION_PREFS_KEY) ?? WORKSPACE_NAVIGATION_DEFAULTS;
    const command: WorkspaceCommand | null = workspaceCommandById(prefs, id);
    if (command !== null) {
      this.workspacePage = command.page;
      if (command.page === 'settings') {
        void this.refreshSavedEnvironments();
      }
    }
  }
  @State serverUrl: string = 'https://t3.qiuz.site';
  @State pairingUrl: string = '';
  @State phase: ConnectionPhase = 'idle';
  @State statusMessage: string = 'Paste a pairing URL to connect';
  @State errorMessage: string = '';
  @State @Watch('onSelectedThreadChanged') showConnectView: boolean = true;

  @State threads: ThreadSummary[] = [];
  /** Rows of every saved environment together, as iOS HomeScreen lists them (no switching). */
  @State listThreads: ThreadSummary[] = [];
  private peerShells: Map<string, PeerShell> = new Map<string, PeerShell>();
  private peerConnecting: Set<string> = new Set<string>();
  private lastMachineKindByEnv: Map<string, string> = new Map<string, string>();
  private peerThreadsByEnv: Map<string, ThreadSummary[]> = new Map<string, ThreadSummary[]>();
  private peerRetryTimer: number = -1;
  @State archivedThreads: ThreadSummary[] = [];
  @State @Watch('onSelectedThreadChanged') selectedThreadId: string = '';
  /** Comma-joined saved environment ids the user switched off (iOS isEnabled = false). */
  @State disabledEnvironmentKey: string = durableReadString('t3DisabledEnvironmentIds', '');
  /** Bumped when peer shells open/close so Settings > Environments status dots refresh. */
  @State peerStateEpoch: number = 0;
  private systemBackGestureEnabled: boolean = true;
  private rightEdgeBack: boolean = false;
  /** Comma-joined saved environment ids pinned by the user (iOS environment isPinned). */
  @State pinnedEnvironmentKey: string = durableReadString('t3PinnedEnvironmentIds', '');
  /** Tablet/fold dual-pane: collapse the always-visible sidebar to full-bleed thread. */
  @State wideSidebarCollapsed: boolean = false;
  @State foldOverlaySidebarVisible: boolean = true;
  @State selectedThreadTitle: string = 'Thread';
  @State selectedThreadProjectId: string = '';
  @State selectedThreadProjectTitle: string = '';
  @State selectedThreadProjectRoot: string = '';
  @State selectedThreadProjectScripts: ProjectScriptView[] = [];
  @State selectedThreadTerminalSessions: TerminalSessionSummaryView[] = [];
  @State selectedThreadActiveTerminalId: string = '';
  @State selectedThreadStatus: string = 'idle';
  @State selectedThreadBranch: string = '';
  @State selectedThreadWorktreePath: string = '';
  @State selectedThreadTurnCount: number = 0;
  @State selectedThreadPinned: boolean = false;
  @State selectedThreadSettled: boolean = false;
  @State selectedThreadContextTokens: number = 0;
  @State selectedThreadSnoozed: boolean = false;
  @State messages: ThreadMessage[] = [];
  @State pendingRuntimeRequests: PendingRuntimeRequestView[] = [];
  @State proposedPlan: ProposedPlanView | null = null;
  @State todoSteps: TodoStepView[] = [];
  @State queuedRuns: QueuedRunView[] = [];
  @State canSteerActiveTurn: boolean = false;
  @State canResumeQueue: boolean = false;
  @State queueCount: number = 0;
  @State terminalCommandItems: TerminalCommandChoice[] = [];
  @State shellSynchronized: boolean = false;
  @State shellHasMore: boolean = false;
  @State shellOlderSettledCount: number = 0;
  @State threadLoading: boolean = false;
  @State canStopThread: boolean = false;
  @State stopPending: boolean = false;
  @State hasMoreHistory: boolean = false;
  @State creatingThread: boolean = false;

  // The new-task flow: pick a project, pick a model, then send the first message.
  @State @Watch('onDraftVisibilityChanged') draftVisible: boolean = false;
  @State @Watch('onTriagePickerChanged')
  projectPickerVisible: boolean = false;
  @State triageDraftEnvironmentId: string = '';
  private triagePickerEpoch: number = 0;
  private triagePreparing: boolean = false;
  @State @Watch('onSelectedThreadChanged') filesVisible: boolean = false;
  @State filesInitialPreviewPath: string = '';
  @State @Watch('onSelectedThreadChanged') diffVisible: boolean = false;
  @State diffInitialMode: string = 'working-tree';
  @State @Watch('onSelectedThreadChanged') terminalVisible: boolean = false;
  @State terminalInitialMode: string = 'shell';
  @State terminalInitialItemId: string = '';
  @State terminalInitialTerminalId: string = '';
  @State terminalPendingScriptCommand: string = '';
  @State terminalPendingScriptNonce: number = 0;
  @State @Watch('onSelectedThreadChanged') archiveVisible: boolean = false;
  @State savedEnvironments: SavedEnvironmentSummary[] = [];
  @State environmentPickerVisible: boolean = false;
  /** A pull request opened in the app from a thread (iOS pushes the PullRequest route). */
  @State linkedPullRequest: PullRequestEntryView | null = null;
  private linkedPullRequestStore: PullRequestsStore | null = null;
  private linkedPullRequestOwnerId: string = '';
  private linkedPullRequestBackHandler: (() => boolean) | null = null;
  /** Linked pull requests sheet opened from a list badge (iOS ThreadPullRequests sheet). */
  @State threadPullRequestsSheet: ThreadPullRequestLinkView[] = [];
  private threadPullRequestsProjectId: string = '';
  private threadPullRequestsEnvironmentId: string = '';
  @State pushStatusLabel: string = '';
  @StorageLink('t3AppearanceEpoch') appearanceEpoch: number = 0;
  @StorageLink('t3AppearanceDark') appearanceDark: boolean = false;
  @State @Watch('onSelectedThreadChanged') workspacePage: string = '';
  @State filesWorkspaceRoot: string = '';
  @State connectionEpoch: number = 0;
  @State draftProjectId: string = '';
  @State draftProjectTitle: string = '';
  @State draftProjectRoot: string = '';
  @State draftModelOptions: ModelOptionItem[] = [];
  @State draftSlashItems: ComposerSlashItem[] = [];
  @State threadSlashItems: ComposerSlashItem[] = [];
  private threadSlashRefreshKey: string = '';
  private threadSlashRefreshAt: number = 0;
  @State serverEnvironmentLabel: string = '';
  @State draftModelInstanceId: string = '';
  @State draftModelName: string = '';
  @State draftModelLabel: string = '';
  @State draftModelProvider: string = '';
  @State draftModelOptionsSelection: ProviderOptionSelection[] | undefined = undefined;
  @State draftRuntimeMode: string = 'full-access';
  @State draftSubmitting: boolean = false;
  @State unsentTaskDrafts: UnsentTaskDraft[] = [];
  @State draftInitialText: string = '';
  @State activeUnsentDraftId: string = '';
  @State draftCurrentText: string = '';
  @State draftAttachments: UploadedChatAttachment[] = [];
  @State draftInitialWorkspace: DraftWorkspaceSelection | null = null;
  @State threadInitialDraftText: string = '';
  @State undoBannerMessage: string = '';
  @State undoBannerKind: string = '';
  @State undoBannerThreadId: string = '';
  private undoBannerTimer: number = -1;
  /** Armed by /clear; next send starts a fresh provider session. */
  @State threadFreshSessionPending: boolean = false;
  @State threadAttachments: UploadedChatAttachment[] = [];

  // Model catalog and the open thread's own selection, fed to ThreadView's composer.
  @State threadModelOptions: ModelOptionItem[] = [];
  @State threadModelSelection: ModelSelectionPayload | null = null;
  @State threadReportedModelSelection: ModelSelectionPayload | null = null;
  @State threadRuntimeMode: string = 'full-access';

  @StorageProp('t3SafeAreaTopVp') safeAreaTopVp: number = 38;
  @StorageProp('t3SafeAreaBottomVp') safeAreaBottomVp: number = 28;
  @State currentBreakpoint: string = 'sm';
  @State workspaceWidthVp: number = 0;
  @State workspaceHeightVp: number = 0;
  // Whole-window size, the input iOS feeds deriveLayout (Stack.tsx:966-968 useWindowDimensions).
  @State windowWidthVp: number = 0;
  @State windowHeightVp: number = 0;
  private mainWindow: window.Window | null = null;
  private readonly onWindowSizeChange = (size: window.Size): void => {
    this.applyWindowSize(size.width, size.height);
  };
  @State isFoldableDevice: boolean = false;
  @State foldWorkspacePosture: FoldWorkspacePosture = 'ordinary';
  @State foldCrease: WorkspaceFoldCrease | null = null;
  @State windowSafeLeftVp: number = 0;
  @State windowSafeRightVp: number = 0;
  private lastFoldWorkspaceMode: FoldWorkspaceMode = 'compact';
  private readonly onFoldStatusChanged = (status: display.FoldStatus): void => {
    this.refreshFoldWorkspaceGeometry(status);
  };
  private readonly onFoldDisplayModeChanged = (mode: display.FoldDisplayMode): void => {
    this.refreshFoldWorkspaceGeometry(undefined, mode);
  };

  private httpClient: T3HttpClient | null = null;
  private credentialStore: CredentialStore | null = null;
  private pairingAuth: PairingAuth | null = null;
  private activeEnv: PairedEnvironment | null = null;
  private webSocket: T3WebSocket | null = null;
  private threadStore: ThreadStore | null = null;
  private diffStore: DiffStore | null = null;
  private threadHeaderStore: ThreadHeaderStore | null = null;
  private filesStore: FilesStore | null = null;
  /** Stable ref handed to ThreadFiles; contents follow connect / teardown. */
  private readonly filesConnectionRef: FilesConnectionRef = new FilesConnectionRef();
  private terminalOutputStore: TerminalOutputStore | null = null;
  private ptyTerminalStore: PtyTerminalStore | null = null;
  private unsentDraftsStore: UnsentDraftsStore | null = null;
  /** Environment that owns the open new-task draft (iOS draft.project.environmentId). */
  private draftEnvironmentId: string = '';
  /** Last failed connect attempt, per environment (iOS connectionError). */
  @State connectionErrorText: string = '';
  private connectionErrorEnvId: string = '';
  private attachmentUploadStore: AttachmentUploadStore | null = null;
  private filesBackHandler: (() => boolean) | null = null;
  private diffBackHandler: (() => boolean) | null = null;
  private terminalBackHandler: (() => boolean) | null = null;
  private archiveBackHandler: (() => boolean) | null = null;
  private pullRequestsBackHandler: (() => boolean) | null = null;
  private workflowRunsBackHandler: (() => boolean) | null = null;
  private issuesBackHandler: (() => boolean) | null = null;
  private settingsBackHandler: (() => boolean) | null = null;
  private threadViewBackHandler: (() => boolean) | null = null;
  private ptyChangeHandler: (() => void) | null = null;
  private terminalSessionsSignature: string = '';
  private usageStore: UsageStore | null = null;
  private pullRequestsStore: PullRequestsStore | null = null;
  private issuesStore: IssuesStore | null = null;
  private reconnectTimer: number = -1;
  /** The store of a dropped socket: the reconnect resumes it instead of seeding a new one (iOS keeps its shell state). */
  private parkedStore: ThreadStore | null = null;
  private heldStoreEnvId: string = '';
  private connectedAtMs: number = 0;
  private peerParked: Map<string, ThreadStore> = new Map<string, ThreadStore>();
  private peerRetryFailures: number = 0;
  private reconnectDelayMs: number = 0;
  private recentSaveTimer: number = -1;
  private recentThreads: RecentThreads | null = null;
  private lastEnvironmentKey: string = '';
  private readonly compactShelfReturn = new CompactShelfReturnState();
  private backgroundedAtMs: number = 0;
  // Guards late `openThread`/composer continuations from a superseded selection.
  private threadSelectionGeneration: number = 0;
  // A draft submit may outlive the draft it started from; this version rejects it.
  private draftSubmitVersion: number = 0;
  // A thread send may outlive the thread it started on; deletes must wait for it.
  private threadSendInFlight: number = 0;
  private rendererSideChatInFlight: number = 0;
  private readonly unconfirmedRendererSideOwners: Set<string> = new Set<string>();
  @State rendererSideNeedsReview: boolean = false;
  private threadSendThreadId: string = '';
  private readonly recentMessages: Map<string, ThreadMessage[]> = new Map<string, ThreadMessage[]>();
  private readonly rendererSessionCacheFence = new RendererSessionCacheFence();
  private readonly attachmentUrlCache: Map<string, CachedAttachmentUrl> =
    new Map<string, CachedAttachmentUrl>();

  @StorageLink(PENDING_NEW_TASK_SHORTCUT_KEY) @Watch('onNewTaskShortcutChanged')
  pendingNewTaskShortcutDeadline: number = 0;
  @StorageLink(PENDING_THREAD_PROMPT_LINK_KEY) @Watch('onThreadPromptLinkChanged')
  pendingThreadPromptLink: string = '';
  @State @Watch('onSelectedThreadChanged') threadPromptReview: ThreadPromptLink | null = null;
  @State promptReviewFromShare: boolean = false;
  private pendingIncomingSharePresentation: (() => void) | null = null;
  private promptReviewEpoch: number = -1;
  private promptReviewSelection: number = -1;

  @StorageLink('t3PendingPairingUrl') @Watch('onPendingPairingUrlChanged')
  pendingPairingUrl: string = '';
  @StorageLink('t3PendingNotificationRoute') @Watch('onPendingNotificationRouteChanged')
  pendingNotificationRoute: string = '';
  private notificationRouteInFlight: boolean = false;
  private notificationRouteReady: boolean = false;
  private notificationRouteRetryTimer: number = -1;
  private notificationRouteRetryDelayMs: number = 1000;
  @StorageLink('t3AppForeground') @Watch('onForegroundChanged')
  appForeground: boolean = true;
  @StorageLink('t3FollowUpBehavior')
  followUpBehaviorPref: string = 'queue';
  @StorageLink('t3UsesLargeControls')
  usesLargeControlsPref: boolean = false;

  private isWorkspacePageVisible(): boolean {
    // Keep this predicate aligned with the workspace lanes rendered by build().
    return this.workspacePage === 'settings' || this.workspacePage === 'usage' ||
      this.workspacePage === 'pull-requests' || this.workspacePage === 'issues' || this.workspacePage === 'workflows';
  }

  /**
   * HarmonyOS sends the system back gesture to the root page, which would drop the
   * whole app. The iOS client pops the thread first, so mirror that.
   */
  onBackPress(): boolean {
    if (this.threadPullRequestsSheet.length > 0) {
      this.closeThreadPullRequestsSheet();
      return true;
    }
    if (this.linkedPullRequest !== null) {
      if (this.linkedPullRequestBackHandler?.() !== true) {
        this.closeLinkedPullRequest();
      }
      return true;
    }
    if (this.commandPaletteVisible) {
      this.dismissCommandPalette();
      return true;
    }
    if (this.threadPromptReview !== null) {
      this.threadPromptReview = null;
      return true;
    }
    if (this.showConnectView) {
      if (this.canCancelConnect()) {
        this.handleCancelConnect();
        return true;
      }
      return false;
    }
    if (this.archiveVisible) {
      if (this.archiveBackHandler?.() !== true) {
        this.archiveVisible = false;
      }
      return true;
    }
    if (this.isWorkspacePageVisible()) {
      if (this.workspacePage === 'settings' && this.settingsBackHandler?.() === true) {
        return true;
      }
      if (this.workspacePage === 'pull-requests' && this.pullRequestsBackHandler?.() === true) {
        return true;
      }
      if (this.workspacePage === 'issues' && this.issuesBackHandler?.() === true) {
        return true;
      }
      if (this.workspacePage === 'workflows' && this.workflowRunsBackHandler?.() === true) {
        return true;
      }
      this.workspacePage = '';
      return true;
    }
    if (this.diffVisible) {
      if (this.diffBackHandler?.() !== true) {
        this.diffVisible = false;
      }
      return true;
    }
    if (this.terminalVisible) {
      if (this.terminalBackHandler?.() !== true) {
        this.terminalVisible = false;
        this.syncTerminalSessionsFromStore(true);
      }
      return true;
    }
    if (this.filesVisible) {
      if (this.filesBackHandler?.() !== true) {
        this.filesVisible = false;
      }
      return true;
    }
    if (this.environmentPickerVisible) {
      this.environmentPickerVisible = false;
      return true;
    }
    if (this.projectPickerVisible) {
      this.projectPickerVisible = false;
      return true;
    }
    if (this.draftVisible) {
      this.dismissDraft();
      return true;
    }
    if (this.hasFloatingFoldSidebar() && this.foldOverlaySidebarVisible) {
      this.setWideSidebarCollapsed(true);
      return true;
    }
    if (this.selectedThreadId.length > 0) {
      if (this.threadViewBackHandler?.() === true) {
        return true;
      }
      this.leaveThreadOrReturnToParent();
      return true;
    }
    return false;
  }

  aboutToAppear(): void {
    registerIncomingShareTarget(() => this.captureIncomingShareTarget());
    this.watchWindowSize();
    // Idempotent with EntryAbility; keeps prefs wired if Index remounts alone.
    try {
      const ability: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
      AppLanguageStore.load(ability);
      installAppearancePreferencePersistence(ability);
      installShelfPreferencePersistence(ability);
      applyAppearanceTokens(readStoredColorScheme());
      applyApplicationColorMode(readStoredColorScheme(), ability.getApplicationContext());
    } catch (_caught) {
      installAppearancePreferencePersistence();
      installShelfPreferencePersistence();
      applyAppearanceTokens(readStoredColorScheme());
    }

    this.getUIContext().setKeyboardAvoidMode(KeyboardAvoidMode.RESIZE);
    PersistentStorage.persistProp('t3FollowUpBehavior', 'queue');
    PersistentStorage.persistProp('t3UsesLargeControls', false);
    PersistentStorage.persistProp('t3DefaultStartTab', 'threads');
    PersistentStorage.persistProp('t3SwipeGesturesEnabled', true);
    PersistentStorage.persistProp(WORKSPACE_NAVIGATION_PREFS_KEY, WORKSPACE_NAVIGATION_DEFAULTS);
    const defaultTab: string = resolveWorkspaceStartTab(
      AppStorage.get<string>(WORKSPACE_NAVIGATION_PREFS_KEY) ?? WORKSPACE_NAVIGATION_DEFAULTS,
      AppStorage.get<string>('t3DefaultStartTab') ?? 'threads');
    if (defaultTab === 'pulls') {
      this.workspacePage = 'pull-requests';
    } else if (defaultTab === 'issues') {
      this.workspacePage = 'issues';
    } else if (defaultTab === 'usage') {
      this.workspacePage = 'usage';
    } else if (defaultTab === 'workflows') {
      this.workspacePage = 'workflows';
    }
    this.watchFoldWorkspaceGeometry();
    const sweepHost: common.Context | undefined = this.getUIContext().getHostContext();
    if (sweepHost !== undefined) {
      sweepStalePdfPreviewCacheOnce(sweepHost.cacheDir, Date.now());
    }
    const incomingPairing: string = this.pendingPairingUrl;
    if (incomingPairing.length > 0) {
      this.pendingPairingUrl = '';
      this.pairingUrl = incomingPairing;
      this.handleConnectAction();
      return;
    }
    this.initAuthAndResume();
  }

  /**
   * A pairing link that arrives while the app is alive lands in AppStorage through
   * EntryAbility.onNewWant, so the page has to watch it instead of reading it once.
   */
  private onPendingPairingUrlChanged(): void {
    const incomingPairing: string = this.pendingPairingUrl;
    if (incomingPairing.length === 0) {
      return;
    }
    this.pendingPairingUrl = '';
    this.pairingUrl = incomingPairing;
    this.handleConnectAction();
  }

  private onNewTaskShortcutChanged(): void {
    this.consumeNewTaskLauncherShortcut();
  }

  /** No backend call: only reveal the regular local New Task chooser. */
  private consumeNewTaskLauncherShortcut(): void {
    const deadline: number = this.pendingNewTaskShortcutDeadline;
    if (deadline === 0) {
      return;
    }
    if (!newTaskShortcutPending(deadline, Date.now())) {
      this.pendingNewTaskShortcutDeadline = 0;
      return;
    }
    if (!this.appForeground || this.phase !== 'connected' || this.threadStore === null || this.activeEnv === null) {
      return;
    }
    this.pendingNewTaskShortcutDeadline = 0;
    if (this.draftVisible || this.projectPickerVisible || this.showConnectView || this.filesVisible ||
      this.diffVisible || this.terminalVisible || this.archiveVisible || this.pendingNotificationRoute) {
      return;
    }
    this.workspacePage = '';
    this.projectPickerVisible = true;
  }

  private onThreadPromptLinkChanged(): void {
    this.consumeThreadPromptLink();
  }

  private showThreadPromptUnavailable(): void {
    try {
      this.getUIContext().getPromptAction().showToast({
        message: 'Open the original conversation with an empty editor to use its prompt link.',
      });
    } catch (_caught) {
    }
  }

  private captureIncomingShareTarget(): ((text: string) => void) | null {
    this.pendingIncomingSharePresentation = null;
    const target: ThreadPromptLink = {
      environmentId: this.activeEnv?.environmentId ?? '',
      threadId: this.selectedThreadId,
      prompt: '',
    };
    if (this.threadPromptReview !== null || !this.currentThreadAllowsLinkedPrompt(target, false)) {
      return null;
    }
    const epoch: number = this.connectionEpoch;
    const selection: number = this.threadSelectionGeneration;
    return (text: string): void => {
      const deadline: number = Date.now() + 5000;
      const present = (): void => {
        if (Date.now() >= deadline || this.threadPromptReview !== null || epoch !== this.connectionEpoch ||
          selection !== this.threadSelectionGeneration || !this.currentThreadAllowsLinkedPrompt(target)) {
          return;
        }
        this.promptReviewEpoch = epoch;
        this.promptReviewSelection = selection;
        this.promptReviewFromShare = true;
        this.threadPromptReview = { environmentId: target.environmentId, threadId: target.threadId, prompt: text };
      };
      if (this.appForeground) {
        present();
      } else {
        this.pendingIncomingSharePresentation = present;
        setTimeout((): void => {
          if (this.pendingIncomingSharePresentation === present) {
            this.pendingIncomingSharePresentation = null;
          }
        }, 5000);
      }
    };
  }

  private currentThreadAllowsLinkedPrompt(link: ThreadPromptLink, foregroundRequired: boolean = true): boolean {
    return (!foregroundRequired || this.appForeground) && this.phase === 'connected' && this.activeEnv !== null &&
      this.activeEnv.expiresAtMs > Date.now() && this.threadStore !== null &&
      exactPromptLinkTarget(link, this.activeEnv.environmentId, this.selectedThreadId) &&
      this.threadStore.currentThreadId() === link.threadId &&
      this.findThreadSummary(this.threads, link.threadId) !== null &&
      this.workspacePage.length === 0 && !this.showConnectView &&
      !this.pendingNotificationRoute && !this.draftVisible && !this.projectPickerVisible &&
      !this.filesVisible && !this.diffVisible && !this.terminalVisible && !this.archiveVisible &&
      this.threadSendInFlight === 0 && this.threadAttachments.length === 0 &&
      this.threadInitialDraftText.length === 0 && this.unsentDraftsStore !== null &&
      this.unsentDraftsStore.getThreadDraft(link.threadId).length === 0;
  }

  private consumeThreadPromptLink(): void {
    if (this.pendingThreadPromptLink.length === 0 || !this.appForeground || this.phase !== 'connected') {
      return;
    }
    const link: ThreadPromptLink | null = decodePendingThreadPromptLink(this.pendingThreadPromptLink, Date.now());
    this.pendingThreadPromptLink = '';
    if (link === null || this.threadPromptReview !== null || !this.currentThreadAllowsLinkedPrompt(link)) {
      this.showThreadPromptUnavailable();
      return;
    }
    this.promptReviewEpoch = this.connectionEpoch;
    this.promptReviewSelection = this.threadSelectionGeneration;
    this.promptReviewFromShare = false;
    this.threadPromptReview = link;
  }

  private applyThreadPromptReview(): void {
    const link: ThreadPromptLink | null = this.threadPromptReview;
    this.threadPromptReview = null;
    if (link === null || this.promptReviewEpoch !== this.connectionEpoch ||
      this.promptReviewSelection !== this.threadSelectionGeneration || !this.currentThreadAllowsLinkedPrompt(link)) {
      this.showThreadPromptUnavailable();
      return;
    }
    // The accepted value reaches only this visible composer. Avoid writing the legacy
    // bare-thread-ID draft store: different environments can share a thread ID.
    this.threadInitialDraftText = link.prompt;
  }

  private onPendingNotificationRouteChanged(): void {
    this.cancelNotificationRouteRetry();
    this.notificationRouteRetryDelayMs = 1000;
    void this.consumeNotificationRoute();
  }

  private cancelNotificationRouteRetry(): void {
    if (this.notificationRouteRetryTimer >= 0) {
      clearTimeout(this.notificationRouteRetryTimer);
      this.notificationRouteRetryTimer = -1;
    }
  }

  private scheduleNotificationRouteRetry(): void {
    if (this.notificationRouteRetryTimer >= 0 || !this.appForeground) {
      return;
    }
    this.notificationRouteRetryTimer = setTimeout(() => {
      this.notificationRouteRetryTimer = -1;
      void this.consumeNotificationRoute();
    }, this.notificationRouteRetryDelayMs);
    this.notificationRouteRetryDelayMs = Math.min(this.notificationRouteRetryDelayMs * 2, MAX_RECONNECT_DELAY_MS);
  }

  private showNotificationRouteUnavailable(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private finishNotificationRoute(raw: string, message: string = ''): void {
    if (raw !== this.pendingNotificationRoute) {
      return;
    }
    this.pendingNotificationRoute = '';
    if (message.length > 0) {
      this.showNotificationRouteUnavailable(message);
    }
  }

  /** A tap can arrive before credential restoration or while switching hosts. */
  private async consumeNotificationRoute(): Promise<void> {
    const raw: string = this.pendingNotificationRoute;
    if (raw.length === 0 || !this.notificationRouteReady || this.notificationRouteInFlight ||
      this.phase === 'pairing' || this.phase === 'connecting') {
      return;
    }
    const route: NotificationRoute | null = parseNotificationRoute(raw);
    if (route === null || route.environmentId.length === 0) {
      this.finishNotificationRoute(raw, 'This notification does not identify a T3 environment.');
      return;
    }
    this.notificationRouteInFlight = true;
    try {
      if (this.activeEnv === null || this.activeEnv.environmentId !== route.environmentId) {
        const auth: PairingAuth = this.ensureAuthServices();
        const env: PairedEnvironment | null = await auth.restoreSaved(route.environmentId);
        if (raw !== this.pendingNotificationRoute) {
          return;
        }
        if (env === null) {
          this.finishNotificationRoute(raw, 'Pair with the notification’s T3 environment to open this thread.');
          return;
        }
        this.setActiveEnvironment(env);
        this.restoreRecentThreads(env);
        this.serverUrl = env.httpBaseUrl;
        this.showConnectView = false;
        await this.connectWithEnvironment(env);
      }
      if (raw !== this.pendingNotificationRoute || this.activeEnv === null ||
        this.activeEnv.environmentId !== route.environmentId || this.phase !== 'connected' ||
        this.threadStore === null) {
        // The socket's normal reconnect loop will retry the still-pending tap.
        return;
      }
      // Do not persist an offline/unusable host as active. A superseding tap
      // continues from the host that actually connected, not a stale preference.
      const activated: boolean = await this.ensureAuthServices().activateSaved(route.environmentId);
      if (raw !== this.pendingNotificationRoute || this.activeEnv === null ||
        this.activeEnv.environmentId !== route.environmentId || this.phase !== 'connected' ||
        this.threadStore === null) {
        return;
      }
      if (!activated) {
        this.finishNotificationRoute(raw, 'Pair with the notification’s T3 environment to open this thread.');
        return;
      }
      this.workspacePage = '';
      // handleSelectThread initiates navigation before its first await. Do not serialize
      // newer taps behind composer loading; the thread generation guards late responses.
      void this.handleSelectThread(route.threadId);
      this.finishNotificationRoute(raw);
    } catch (_caught) {
      if (raw === this.pendingNotificationRoute) {
        this.scheduleNotificationRouteRetry();
      }
    } finally {
      this.notificationRouteInFlight = false;
      if (this.pendingNotificationRoute.length > 0 && this.pendingNotificationRoute !== raw) {
        void this.consumeNotificationRoute();
      }
    }
  }

  aboutToDisappear(): void {
    registerIncomingShareTarget(null);
    try {
      this.mainWindow?.off('windowSizeChange', this.onWindowSizeChange);
    } catch (_e) {
    }
    try {
      display.off('foldStatusChange', this.onFoldStatusChanged);
    } catch (_e) {
    }
    try {
      display.off('foldDisplayModeChange', this.onFoldDisplayModeChanged);
    } catch (_e) {
    }
    this.mainWindow = null;
    this.pendingIncomingSharePresentation = null;
    this.threadPromptReview = null;
    this.pendingThreadPromptLink = '';
    this.notificationRouteReady = false;
    this.cancelNotificationRouteRetry();
    this.flushRecentThreads();
    this.teardownSession();
    if (this.httpClient !== null) {
      this.httpClient.close();
      this.httpClient = null;
      // PairingAuth holds the closed client; a recreated page must build a new one.
      this.pairingAuth = null;
    }
  }

  private onForegroundChanged(): void {
    this.cancelReconnect();
    this.cancelNotificationRouteRetry();
    if (!this.appForeground) {
      this.threadPromptReview = null;
      this.backgroundedAtMs = Date.now();
      this.flushRecentThreads();
      return;
    }
    const presentShare: (() => void) | null = this.pendingIncomingSharePresentation;
    this.pendingIncomingSharePresentation = null;
    presentShare?.();
    const backgroundedForMs: number = this.backgroundedAtMs > 0
      ? Date.now() - this.backgroundedAtMs
      : (AppStorage.get<number>('t3LastBackgroundMs') ?? 0);
    this.backgroundedAtMs = 0;
    void this.consumeNotificationRoute();
    const socket: T3WebSocket | null = this.webSocket;
    if (socket !== null) {
      socket.resumeFromBackground(backgroundedForMs);
      return;
    }
    if (this.phase === 'disconnected') {
      this.reconnectDelayMs = 0;
      this.scheduleReconnect();
    }
  }

  private cancelReconnect(): void {
    if (this.reconnectTimer >= 0) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = -1;
    }
  }

  private scheduleReconnect(): void {
    const env: PairedEnvironment | null = this.activeEnv;
    if (env === null || this.reconnectTimer >= 0 || !this.appForeground || !this.isEnvironmentEnabled(env.environmentId)) {
      return;
    }
    if (env.expiresAtMs <= Date.now()) {
      this.requirePairing();
      return;
    }
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = -1;
      if (this.activeEnv === env && this.phase === 'disconnected' && this.appForeground) {
        this.reconnectDelayMs = Math.min(Math.max(1000, this.reconnectDelayMs * 2), MAX_RECONNECT_DELAY_MS);
        this.connectWithEnvironment(env, true);
      }
    }, this.reconnectDelayMs);
  }

  private requirePairing(): void {
    const raw: string = this.pendingNotificationRoute;
    const route: NotificationRoute | null = parseNotificationRoute(raw);
    const expiredEnvironmentId: string = this.activeEnv?.environmentId ?? '';
    if (route !== null && expiredEnvironmentId.length > 0 && route.environmentId === expiredEnvironmentId) {
      this.finishNotificationRoute(raw, 'Pair with the notification’s T3 environment to open this thread.');
    }
    // The cache belongs to the paired environment; keep it so re-pairing the same
    // host restores the rendered thread instead of a blank list.
    this.flushRecentThreads();
    this.teardownSession();
    this.activeEnv = null;
    this.phase = 'failed';
    this.statusMessage = 'Your saved credential has expired. Pair again to reconnect.';
    this.errorMessage = '';
    this.pairingUrl = '';
    this.threadLoading = false;
    this.showConnectView = true;
  }

  private watchFoldWorkspaceGeometry(): void {
    this.refreshFoldWorkspaceGeometry();
    if (!this.isFoldableDevice) {
      return;
    }
    try {
      display.on('foldStatusChange', this.onFoldStatusChanged);
    } catch (_err) {
    }
    try {
      display.on('foldDisplayModeChange', this.onFoldDisplayModeChanged);
    } catch (_err) {
    }
  }

  private refreshFoldWorkspaceGeometry(
    foldStatus?: display.FoldStatus, foldDisplayMode?: display.FoldDisplayMode,
  ): void {
    let nextPosture: FoldWorkspacePosture = deviceInfo.deviceType === 'tablet' ? 'tablet' : 'ordinary';
    let nextCrease: WorkspaceFoldCrease | null = null;
    const ui: UIContext = this.getUIContext();
    if (canIUse('SystemCapability.Window.SessionManager')) {
      try {
        this.isFoldableDevice = display.isFoldable();
        if (this.isFoldableDevice) {
          nextPosture = 'unknown';
          const status: display.FoldStatus = foldStatus ?? display.getFoldStatus();
          const displayMode: display.FoldDisplayMode = foldDisplayMode ?? display.getFoldDisplayMode();
          if (status === display.FoldStatus.FOLD_STATUS_FOLDED ||
              displayMode === display.FoldDisplayMode.FOLD_DISPLAY_MODE_MAIN ||
              displayMode === display.FoldDisplayMode.FOLD_DISPLAY_MODE_SUB) {
            nextPosture = 'cover';
          } else if (status === display.FoldStatus.FOLD_STATUS_EXPANDED ||
              (status === display.FoldStatus.FOLD_STATUS_HALF_FOLDED &&
                displayMode === display.FoldDisplayMode.FOLD_DISPLAY_MODE_FULL)) {
            nextPosture = 'inner';
          }
        }
      } catch (_err) {
        if (this.isFoldableDevice) {
          nextPosture = 'unknown';
        }
      }
    }
    const win: window.Window | null = this.mainWindow;
    if (win !== null) {
      try {
        const safe: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        this.windowSafeLeftVp = Math.max(0, ui.px2vp(safe.leftRect.width));
        this.windowSafeRightVp = Math.max(0, ui.px2vp(safe.rightRect.width));
      } catch (_err) {
      }
      if (nextPosture === 'inner') {
        try {
          const displayInfo: display.Display = display.getDefaultDisplaySync();
          const region: display.FoldCreaseRegion = display.getCurrentFoldCreaseRegion();
          const rect: window.Rect = win.getWindowProperties().windowRect;
          if (region.displayId === displayInfo.id) {
            for (const crease of region.creaseRects) {
              const top: number = crease.top - rect.top;
              const intersectionHeight: number = Math.min(rect.height, top + crease.height) - Math.max(0, top);
              if (intersectionHeight <= 0 || crease.height <= crease.width) {
                continue;
              }
              nextCrease = {
                x: ui.px2vp(crease.left - rect.left),
                width: ui.px2vp(crease.width),
                height: ui.px2vp(intersectionHeight),
              };
              break;
            }
          }
        } catch (_err) {
          // Older systems or a window not on the inner display use the no-crease geometry.
        }
      }
    }
    this.foldWorkspacePosture = nextPosture;
    this.foldCrease = nextCrease;
    this.onFoldWorkspaceLayoutChanged();
  }

  private watchWindowSize(): void {
    window.getLastWindow(getContext(this)).then((win: window.Window): void => {
      this.mainWindow = win;
      const rect: window.Rect = win.getWindowProperties().windowRect;
      this.applyWindowSize(rect.width, rect.height);
      win.on('windowSizeChange', this.onWindowSizeChange);
    }).catch((_e: Error): void => {
    });
  }

  private applyWindowSize(widthPx: number, heightPx: number): void {
    const ui: UIContext = this.getUIContext();
    const w: number = Math.round(ui.px2vp(widthPx));
    let h: number = Math.round(ui.px2vp(heightPx));
    if (w === this.windowWidthVp && h < this.windowHeightVp && this.mainWindow !== null) {
      try {
        if (this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height > 0) {
          h = this.windowHeightVp;
        }
      } catch (_err) {
      }
    }
    if (w !== this.windowWidthVp) {
      this.windowWidthVp = w;
    }
    if (h !== this.windowHeightVp) {
      this.windowHeightVp = h;
    }
    this.refreshFoldWorkspaceGeometry();
  }

  private currentFoldWorkspaceLayout(): WorkspaceFoldLayout {
    const hasWindow: boolean = this.windowWidthVp > 0 && this.windowHeightVp > 0;
    return resolveWorkspaceFoldLayout({
      width: hasWindow ? this.windowWidthVp : this.workspaceWidthVp,
      height: hasWindow ? this.windowHeightVp : this.workspaceHeightVp,
      safeLeft: this.windowSafeLeftVp,
      safeRight: this.windowSafeRightVp,
      posture: this.foldWorkspacePosture,
      crease: this.foldCrease,
      expandedBreakpoint: this.currentBreakpoint === 'md' || this.currentBreakpoint === 'lg' ||
        this.currentBreakpoint === 'xl' || this.currentBreakpoint === 'xxl',
    });
  }

  private onFoldWorkspaceLayoutChanged(): void {
    const mode: FoldWorkspaceMode = this.currentFoldWorkspaceLayout().mode;
    if (this.lastFoldWorkspaceMode === mode) {
      return;
    }
    const changesStack: boolean = this.lastFoldWorkspaceMode === 'compact' || mode === 'compact';
    this.lastFoldWorkspaceMode = mode;
    if (changesStack && this.draftVisible) {
      // A recreated NewTaskDraft reads its seed, not the text last emitted by the old editor.
      this.draftInitialText = this.draftCurrentText;
    }
    if (changesStack && this.selectedThreadId.length > 0 && this.unsentDraftsStore !== null) {
      // The next ThreadView mounts under a different native layout branch.
      this.threadInitialDraftText = this.unsentDraftsStore.getThreadDraft(this.selectedThreadId);
    }
    if (mode === 'overlay') {
      this.foldOverlaySidebarVisible = overlaySidebarVisibleOnRoute(this.selectedThreadId.length > 0, this.draftVisible);
    }
    // A gesture offset is measured in the old window. Keep the live thread and its draft, not that offset.
    this.detailOffset = 0;
    this.rightEdgeBack = false;
    this.listCovered = mode === 'compact' && this.selectedThreadId.length > 0 && !this.leavingThread;
    this.syncSystemBackGesture();
  }

  private isWideLayout(): boolean {
    return this.currentFoldWorkspaceLayout().mode !== 'compact';
  }

  private hasFloatingFoldSidebar(): boolean {
    return this.currentFoldWorkspaceLayout().mode === 'overlay';
  }

  private isWideSidebarHidden(): boolean {
    return this.hasFloatingFoldSidebar() ? !this.foldOverlaySidebarVisible : this.wideSidebarCollapsed;
  }

  private wideSidebarWidth(): number {
    return this.currentFoldWorkspaceLayout().sidebarWidth;
  }

  private wideSidebarGap(): number {
    return this.currentFoldWorkspaceLayout().sidebarGap;
  }

  private ensureAuthServices(): PairingAuth {
    if (this.httpClient === null) {
      this.httpClient = T3HttpClient.create();
    }
    if (this.credentialStore === null) {
      const hostContext: common.Context | undefined = this.getUIContext().getHostContext();
      if (hostContext === undefined) {
        throw new Error('Cannot get the AbilityContext to initialize the credential store');
      }
      this.credentialStore = CredentialStore.create(hostContext);
      if (this.recentThreads === null) {
        this.recentThreads = RecentThreads.create(hostContext);
      }
      if (this.unsentDraftsStore === null) {
        this.unsentDraftsStore = UnsentDraftsStore.create(hostContext);
        this.unsentDraftsStore.load();
        this.unsentTaskDrafts = this.unsentDraftsStore.listTaskDrafts();
      }
    }
    if (this.pairingAuth === null) {
      this.pairingAuth = new PairingAuth(this.httpClient, this.credentialStore);
    }
    return this.pairingAuth;
  }

  private async initAuthAndResume(): Promise<void> {
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const boot = currentRendererWindowScope()?.choice;
      const listFirst = boot?.rendererSwitchRestart === true || boot?.recoveredFromRn === true;
      const resumed: PairedEnvironment | null = listFirst ? auth.restoreExactRendererBinding().environment : await auth.resume();
      if (resumed === null) {
        this.pendingNewTaskShortcutDeadline = 0;
        this.pendingThreadPromptLink = '';
        if (!listFirst && await auth.hasExpiredCredential()) {
          this.statusMessage = 'Your saved credential has expired. Pair again to reconnect.';
          this.errorMessage = '';
        }
        return;
      }
      this.setActiveEnvironment(resumed);
      this.restoreRecentThreads(resumed, listFirst);
      this.serverUrl = resumed.httpBaseUrl;
      await this.connectWithEnvironment(resumed);
      if (!listFirst) { await this.refreshSavedEnvironments(); }
    } catch (caught) {
      this.phase = 'failed';
      this.errorMessage = formatErrorMessage(caught as Object);
      this.statusMessage = 'Failed to restore the saved credential';
      this.showConnectView = true;
    } finally {
      this.notificationRouteReady = true;
      void this.consumeNotificationRoute();
    }
  }

  private resolvePairingInput(): string {
    const trimmedPair: string = this.pairingUrl.trim();
    if (trimmedPair.length > 0) {
      if (trimmedPair.includes('://')) {
        return trimmedPair;
      }
      const origin: string = parseOrigin(this.serverUrl);
      if (trimmedPair.startsWith('#') || trimmedPair.startsWith('?')) {
        return `${origin}pair${trimmedPair}`;
      }
      // A scheme-less but otherwise complete pairing URL ("host/pair#token=...") must keep
      // its token; only a bare credential gets wrapped into a pairing URL.
      if (trimmedPair.includes('token=') || trimmedPair.includes('/pair')) {
        return `https://${trimmedPair}`;
      }
      return `${origin}pair#token=${encodeURIComponent(trimmedPair)}`;
    }
    const trimmedServer: string = this.serverUrl.trim();
    if (trimmedServer.includes('#token=') || trimmedServer.includes('?token=')) {
      return trimmedServer;
    }
    return '';
  }

  private async handleConnectAction(): Promise<void> {
    this.errorMessage = '';
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const pairInput: string = this.resolvePairingInput();
      if (pairInput.length > 0) {
        this.flushRecentThreads();
        this.teardownSession();
        this.phase = 'pairing';
        this.statusMessage = 'Completing pairing and exchanging the access credential…';
        const env: PairedEnvironment = await auth.pair(pairInput);
        this.pairingUrl = '';
        this.setActiveEnvironment(env);
        this.restoreRecentThreads(env);
        this.serverUrl = env.httpBaseUrl;
        await this.connectWithEnvironment(env);
        await this.refreshSavedEnvironments();
        return;
      }
      if (this.activeEnv !== null) {
        await this.connectWithEnvironment(this.activeEnv);
        await this.refreshSavedEnvironments();
        return;
      }
      this.phase = 'failed';
      this.statusMessage = 'Pairing link required';
      this.errorMessage = 'Paste a pairing URL (for example https://t3.qiuz.site/pair#token=XXXX)';
    } catch (caught) {
      this.phase = 'failed';
      this.statusMessage = 'Connection failed';
      this.errorMessage = formatErrorMessage(caught as Object);
      this.showConnectView = true;
    }
  }

  private setActiveEnvironment(env: PairedEnvironment): void {
    // A rotated access token for the same host is still the same environment: keep the
    // rendered thread/list. Only a different environment invalidates the caches.
    const environmentKey: string = `${env.environmentId}|${env.httpBaseUrl}`;
    if (this.lastEnvironmentKey.length > 0 && this.lastEnvironmentKey !== environmentKey) {
      this.compactShelfReturn.clear();
      this.recentMessages.clear();
      this.threads = [];
      this.archivedThreads = [];
      this.messages = [];
      this.pendingRuntimeRequests = [];
      this.proposedPlan = null;
      this.todoSteps = [];
      this.queuedRuns = [];
      this.canSteerActiveTurn = false;
      this.canResumeQueue = false;
      this.queueCount = 0;
      this.terminalCommandItems = [];
      this.selectedThreadId = '';
      AppStorage.setOrCreate('t3SelectedThreadId', '');
      this.selectedThreadTitle = 'Thread';
      this.selectedThreadProjectId = '';
      this.selectedThreadProjectTitle = '';
      this.selectedThreadProjectRoot = '';
      this.selectedThreadProjectScripts = [];
      this.selectedThreadTerminalSessions = [];
      this.selectedThreadActiveTerminalId = '';
      this.terminalSessionsSignature = '';
      this.terminalInitialTerminalId = '';
      this.terminalPendingScriptCommand = '';
      this.attachmentUrlCache.clear();
      this.selectedThreadStatus = 'idle';
      this.selectedThreadBranch = '';
      this.selectedThreadWorktreePath = '';
      this.selectedThreadTurnCount = 0;
      this.selectedThreadPinned = false;
      this.selectedThreadSettled = false;
      this.selectedThreadSnoozed = false;
      this.threadInitialDraftText = '';
      this.threadAttachments = [];
      this.draftAttachments = [];
      this.draftInitialWorkspace = null;
      this.threadLoading = false;
      this.canStopThread = false;
      this.stopPending = false;
      this.hasMoreHistory = false;
      this.shellSynchronized = false;
      this.shellHasMore = false;
      this.shellOlderSettledCount = 0;
      this.draftVisible = false;
      this.projectPickerVisible = false;
      this.filesVisible = false;
      this.diffVisible = false;
      this.terminalVisible = false;
      this.archiveVisible = false;
      this.workspacePage = '';
      this.threadModelSelection = null;
    this.threadReportedModelSelection = null;
      if (this.recentThreads !== null) {
        this.recentThreads.clear();
      }
    }
    this.lastEnvironmentKey = environmentKey;
    this.activeEnv = env;
    this.reconnectDelayMs = 0;
  }

  /** Cold-start hydration: render the last session before the socket answers. */
  private restoreRecentThreads(env: PairedEnvironment, listOnly: boolean = false): void {
    const cache: RecentThreads | null = this.recentThreads;
    if (cache === null) {
      return;
    }
    const snapshot: RecentThreadSnapshot | null = cache.load(env.environmentId, env.httpBaseUrl);
    if (snapshot === null) {
      return;
    }
    if (this.threads.length === 0 && snapshot.threads.length > 0) {
      this.threads = snapshot.threads.slice();
    }
    if (!listOnly && this.selectedThreadId.length === 0 && snapshot.selectedThreadId.length > 0) {
      this.threadSelectionGeneration += 1;
      this.selectedThreadId = snapshot.selectedThreadId;
      if (snapshot.selectedThreadId.length > 0) {
        AppStorage.setOrCreate('t3SelectedThreadId', snapshot.selectedThreadId);
      }
      this.selectedThreadTitle = snapshot.selectedTitle;
      this.selectedThreadProjectTitle = snapshot.selectedProjectTitle;
      this.selectedThreadStatus = snapshot.selectedStatus;
      this.threadInitialDraftText =
        this.unsentDraftsStore?.getThreadDraft(snapshot.selectedThreadId) ?? '';
      this.messages = snapshot.messages;
      if (snapshot.messages.length > 0) {
        this.cacheRenderedMessages(snapshot.selectedThreadId, snapshot.messages);
        this.threadLoading = false;
      } else {
        this.threadLoading = true;
      }
    }
    if (this.threads.length > 0 || this.selectedThreadId.length > 0) {
      // iOS opens on cached content with the connection work in the background.
      this.showConnectView = false;
    }
  }

  private scheduleRecentThreadsSave(): void {
    if (this.recentSaveTimer >= 0) {
      return;
    }
    // A streaming turn would rewrite the whole snapshot every second; the direct
    // flush on background/leave still persists it if the app goes away mid-run.
    if (isThreadActiveStatus(this.selectedThreadStatus)) {
      return;
    }
    this.recentSaveTimer = setTimeout(() => {
      this.recentSaveTimer = -1;
      this.flushRecentThreads();
    }, RECENT_THREADS_SAVE_DELAY_MS);
  }

  private flushRecentThreads(verifyForRendererRestart: boolean = false): boolean {
    if (this.recentSaveTimer >= 0) {
      clearTimeout(this.recentSaveTimer);
      this.recentSaveTimer = -1;
    }
    if (verifyForRendererRestart) {
      if (this.unsentDraftsStore?.checkpointForRendererRestart() !== true) { return false; }
    } else {
      this.unsentDraftsStore?.flush();
      // A live reducer/visibility tick cannot overwrite the handoff after prefs begin flushing.
      if (!this.rendererSessionCacheFence.canRefresh()) { return false; }
    }
    const cache: RecentThreads | null = this.recentThreads;
    const env: PairedEnvironment | null = this.activeEnv;
    if (cache === null || env === null) {
      return false;
    }
    const cached: ThreadMessage[] = this.recentMessages.get(this.selectedThreadId) ??
      (this.threadStore?.currentThreadId() === this.selectedThreadId ? this.messages : []);
    const selectedMessages: ThreadMessage[] = [];
    for (let i: number = 0; i < cached.length; i++) {
      // An optimistic send that never reached the server must not reappear on cold start.
      if (!cached[i].pending) {
        selectedMessages.push(cached[i]);
      }
    }
    let rendererLoadedThread: RendererLoadedThreadCache | undefined = undefined;
    if (verifyForRendererRestart && this.selectedThreadId.length === 0) {
      // On a phone the user returns to the list to reach Settings. Retain only a genuinely
      // loaded same-owner thread, without giving ArkTS a selected route to auto-visit.
      const keys: string[] = Array.from(this.recentMessages.keys());
      for (let i = keys.length - 1; i >= 0; i -= 1) {
        const threadId = keys[i];
        if (!this.threads.some((row: ThreadSummary): boolean => row.id === threadId)) { continue; }
        const entries: ThreadMessage[] = this.recentMessages.get(threadId) ?? [];
        const confirmed: ThreadMessage[] = entries.filter((item: ThreadMessage): boolean =>
          !item.pending && (item.role === 'user' || item.role === 'assistant')).slice(-40);
        if (confirmed.length === 0) { continue; }
        rendererLoadedThread = { threadId: threadId, messages: confirmed };
        break;
      }
    }
    const snapshot: RecentThreadSnapshot = {
      schemaVersion: RECENT_THREADS_SCHEMA_VERSION,
      environmentId: env.environmentId,
      httpBaseUrl: env.httpBaseUrl,
      savedAtMs: Date.now(),
      threads: this.threads.slice(),
      selectedThreadId: this.selectedThreadId,
      selectedTitle: this.selectedThreadTitle,
      selectedProjectTitle: this.selectedThreadProjectTitle,
      selectedStatus: this.selectedThreadStatus,
      messages: selectedMessages,
      rendererLoadedThread: rendererLoadedThread,
    };
    return cache.save(snapshot, verifyForRendererRestart);
  }

  private async connectWithEnvironment(env: PairedEnvironment, resume: boolean = false): Promise<void> {
    if (!this.isEnvironmentEnabled(env.environmentId)) {
      this.teardownSession();
      this.phase = 'disconnected';
      this.statusMessage = 'Environment is off';
      return;
    }
    if (env.expiresAtMs <= Date.now()) {
      this.requirePairing();
      return;
    }
    const auth: PairingAuth = this.ensureAuthServices();
    const current: ThreadStore | null = this.threadStore ?? this.parkedStore;
    const held: ThreadStore | null = resume && current !== null && this.heldStoreEnvId === env.environmentId ? current : null;
    this.teardownSession(held !== null);
    this.phase = 'connecting';
    this.statusMessage = `Connecting to WebSocket (${env.wsBaseUrl})…`;
    this.errorMessage = '';

    const socket: T3WebSocket = new T3WebSocket({
      env: env,
      auth: auth,
      clientSurface: 'mobile',
      clientDeviceType: this.isFoldableDevice ? 'foldable' : 'phone',
    });
    this.webSocket = socket;

    socket.onClose(() => {
      if (this.webSocket !== socket) {
        return;
      }
      // A network drop keeps the store; only switching environment, pairing or sign-out rebuilds it.
      this.teardownSession(true);
      if (this.connectedAtMs > 0 && Date.now() - this.connectedAtMs >= BACKOFF_RESET_AFTER_MS) {
        this.reconnectDelayMs = 0;
      }
      hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG,
        'active ws dropped env=%{public}s storeKept=%{public}d livedMs=%{public}d nextDelayMs=%{public}d',
        env.environmentId.substring(0, 8), this.parkedStore !== null ? 1 : 0,
        this.connectedAtMs > 0 ? Date.now() - this.connectedAtMs : -1, this.reconnectDelayMs);
      this.connectedAtMs = 0;
      this.phase = 'disconnected';
      this.statusMessage = 'Reconnecting…';
      // The rendered thread body stays untouched; only the title subtitle turns
      // into "Reconnecting…", so no stale error banner is allowed to paint here.
      this.errorMessage = '';
      this.scheduleReconnect();
    });

    try {
      await socket.connect();
      if (this.webSocket !== socket) {
        return;
      }
      const activeHttp: T3HttpClient | null = this.httpClient;
      const api: EnvironmentApi | undefined =
        activeHttp === null ? undefined : new EnvironmentApi(activeHttp, env);
      const store: ThreadStore = held !== null ? held : new ThreadStore(socket.client, api, env.environmentId);
      if (held !== null) {
        held.rebindClient(socket.client, api);
      }
      hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG,
        'active ws connected env=%{public}s storeReused=%{public}d olderRemaining=%{public}d',
        env.environmentId.substring(0, 8), held !== null ? 1 : 0, store.olderSettledCount());
      this.parkedStore = null;
      this.heldStoreEnvId = env.environmentId;
      this.threadStore = store;
      this.diffStore = new DiffStore(socket.client);
      this.threadHeaderStore = new ThreadHeaderStore(socket.client);
      this.filesStore = new FilesStore(socket.client);
      this.filesConnectionRef.filesStore = this.filesStore;
      this.filesConnectionRef.client = socket.client;
      this.terminalOutputStore = new TerminalOutputStore(socket.client);
      this.ptyTerminalStore = new PtyTerminalStore(socket.client);
      const ptyStore: PtyTerminalStore = this.ptyTerminalStore;
      const ptyHandler: () => void = (): void => {
        if (this.ptyTerminalStore !== ptyStore) {
          return;
        }
        this.syncTerminalSessionsFromStore();
      };
      this.ptyChangeHandler = ptyHandler;
      ptyStore.onChange(ptyHandler);
      this.attachmentUploadStore = api !== undefined ? AttachmentUploadStore.create(socket.client, api) : null;
      this.usageStore = new UsageStore(socket.client);
      this.pullRequestsStore = new PullRequestsStore(socket.client, api !== undefined ? api : null);
      this.issuesStore = new IssuesStore(socket.client, api ?? null);
      this.connectionEpoch += 1;
      if (held === null) {
        this.bindThreadStore(store);
      }

      // Open the thread before the shell seed so its snapshot can arrive during
      // the (possibly slow) HTTP shell download.
      if (this.selectedThreadId.length > 0) {
        await this.openThreadSafely(store, this.selectedThreadId);
      }
      await store.start();
      if (this.webSocket !== socket || this.threadStore !== store) {
        return;
      }
      this.syncThreadsFromStore(store);
      this.syncPeerShells();
      void store.loadMachineKind().then((): void => {
        this.peerStateEpoch += 1;
      }).catch((_e: Object): void => {});
      this.connectedAtMs = Date.now();
      this.phase = 'connected';
      this.connectionErrorText = '';
      this.notificationRouteReady = true;
      this.statusMessage = 'Connected';
      this.showConnectView = false;
      this.consumeNewTaskLauncherShortcut();
      this.consumeThreadPromptLink();
      void this.consumeNotificationRoute();

      if (this.selectedThreadId.length > 0) {
        await this.loadThreadComposerState(this.selectedThreadId, this.threadSelectionGeneration);
      }
    } catch (caught) {
      if (this.webSocket !== socket) {
        return;
      }
      this.teardownSession(true);
      const message: string = formatErrorMessage(caught as Object);
      if (message.startsWith('HTTP 401 ') || message.startsWith('HTTP 403 ')) {
        this.requirePairing();
        return;
      }
      this.phase = 'disconnected';
      this.statusMessage = 'Reconnecting…';
      this.errorMessage = '';
      this.connectionErrorText = message;
      this.connectionErrorEnvId = env.environmentId;
      this.scheduleReconnect();
    }
  }

  private rebuildListThreads(): void {
    const activeId: string = this.activeEnv?.environmentId ?? '';
    // Shell rows carry their project's environment id, which can be empty or not the saved id.
    // Stamp the owning saved environment so the filter and row label match iOS's saved labels.
    const labels: Map<string, string> = new Map<string, string>();
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      labels.set(this.savedEnvironments[i].environmentId, this.savedEnvironments[i].label);
    }
    const stamp = (row: ThreadSummary, envId: string): void => {
      if (envId.length === 0) {
        return;
      }
      row.environmentId = envId;
      const label: string = labels.get(envId) ?? '';
      if (label.length > 0) {
        row.environmentLabel = label;
      }
    };
    const merged: ThreadSummary[] = this.isEnvironmentEnabled(activeId) ? this.threads.slice() : [];
    const seen: Set<string> = new Set<string>();
    for (let i: number = 0; i < merged.length; i++) {
      stamp(merged[i], activeId);
      seen.add(merged[i].id);
    }
    this.peerThreadsByEnv.forEach((rows: ThreadSummary[], envId: string): void => {
      if (envId === activeId) {
        return;
      }
      for (let i: number = 0; i < rows.length; i++) {
        if (!seen.has(rows[i].id)) {
          stamp(rows[i], envId);
          seen.add(rows[i].id);
          merged.push(rows[i]);
        }
      }
    });
    this.listThreads = merged;
  }

  /** The saved environment, other than the active one, whose shell lists this thread. */
  private peerEnvironmentForThread(threadId: string): string {
    if (this.findThreadSummary(this.threads, threadId) !== null) {
      return '';
    }
    let owner: string = '';
    this.peerThreadsByEnv.forEach((rows: ThreadSummary[], envId: string): void => {
      if (owner.length > 0) {
        return;
      }
      for (let i: number = 0; i < rows.length; i++) {
        if (rows[i].id === threadId) {
          owner = envId;
          return;
        }
      }
    });
    return owner;
  }

  private storeForThread(threadId: string): ThreadStore | null {
    const owner: string = this.peerEnvironmentForThread(threadId);
    if (owner.length > 0) {
      const peer: PeerShell | undefined = this.peerShells.get(owner);
      if (peer !== undefined) {
        return peer.store;
      }
    }
    return this.threadStore;
  }

  private runThreadCommandFor(threadId: string, action: (store: ThreadStore) => Promise<void>): void {
    const store: ThreadStore | null = this.storeForThread(threadId);
    if (store === null) {
      this.errorMessage = 'Not connected to the server';
      return;
    }
    action(store).catch((caught: Object): void => {
      this.errorMessage = formatErrorMessage(caught);
    });
  }

  /** iOS keeps every saved environment connected; the active one only owns the open thread. */
  private syncPeerShells(): void {
    const activeId: string = this.activeEnv?.environmentId ?? '';
    const wanted: Set<string> = new Set<string>();
    const nowMs: number = Date.now();
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      const saved: SavedEnvironmentSummary = this.savedEnvironments[i];
      if (saved.environmentId.length > 0 && saved.environmentId !== activeId && saved.expiresAtMs > nowMs &&
        this.isEnvironmentEnabled(saved.environmentId)) {
        wanted.add(saved.environmentId);
      }
    }
    const stale: string[] = [];
    this.peerShells.forEach((_peer: PeerShell, envId: string): void => {
      if (!wanted.has(envId)) {
        stale.push(envId);
      }
    });
    for (let i: number = 0; i < stale.length; i++) {
      this.closePeerShell(stale[i], false);
    }
    const staleParked: string[] = [];
    this.peerParked.forEach((_parked: ThreadStore, envId: string): void => {
      if (!wanted.has(envId)) {
        staleParked.push(envId);
      }
    });
    for (let i: number = 0; i < staleParked.length; i++) {
      this.closePeerShell(staleParked[i], false);
    }
    const staleRows: string[] = [];
    this.peerThreadsByEnv.forEach((_rows: ThreadSummary[], envId: string): void => {
      if (!wanted.has(envId)) {
        staleRows.push(envId);
      }
    });
    for (let i: number = 0; i < staleRows.length; i++) {
      this.peerThreadsByEnv.delete(staleRows[i]);
    }
    wanted.forEach((envId: string): void => {
      if (!this.peerShells.has(envId) && !this.peerConnecting.has(envId)) {
        void this.openPeerShell(envId);
      }
    });
    this.rebuildListThreads();
  }

  /** keepRows: the socket dropped, so the store and its rows stay parked for the retry; otherwise everything goes. */
  private closePeerShell(environmentId: string, keepRows: boolean): void {
    this.closePullRequestsForEnvironment(environmentId);
    const peer: PeerShell | undefined = this.peerShells.get(environmentId);
    if (peer !== undefined) {
      this.peerShells.delete(environmentId);
      peer.socket.close();
      if (keepRows) {
        this.peerParked.set(environmentId, peer.store);
      } else {
        peer.store.close();
      }
    }
    if (!keepRows) {
      const parked: ThreadStore | undefined = this.peerParked.get(environmentId);
      if (parked !== undefined) {
        this.peerParked.delete(environmentId);
        parked.close();
      }
      if (this.peerThreadsByEnv.delete(environmentId)) {
        this.rebuildListThreads();
      }
    }
    this.peerStateEpoch += 1;
  }

  private schedulePeerRetry(): void {
    if (this.peerRetryTimer >= 0) {
      return;
    }
    // iOS supervisor retryDelayMs: jittered exponential backoff.
    const ceiling: number = Math.min(PEER_RETRY_MAX_MS, PEER_RETRY_BASE_MS * Math.pow(2, this.peerRetryFailures + 1));
    const delayMs: number = Math.round(ceiling / 2 + (ceiling / 2) * Math.random());
    this.peerRetryFailures += 1;
    this.peerRetryTimer = setTimeout((): void => {
      this.peerRetryTimer = -1;
      if (this.phase === 'connected') {
        this.syncPeerShells();
      }
    }, delayMs);
  }

  private async openPeerShell(environmentId: string): Promise<void> {
    this.peerConnecting.add(environmentId);
    let socket: T3WebSocket | null = null;
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const env: PairedEnvironment | null = await auth.restoreSaved(environmentId);
      if (env === null || env.expiresAtMs <= Date.now() ||
        environmentId === (this.activeEnv?.environmentId ?? '')) {
        return;
      }
      const peerSocket: T3WebSocket = new T3WebSocket({
        env: env,
        auth: auth,
        clientSurface: 'mobile',
        clientDeviceType: this.isFoldableDevice ? 'foldable' : 'phone',
      });
      socket = peerSocket;
      peerSocket.onClose(() => {
        const current: PeerShell | undefined = this.peerShells.get(environmentId);
        if (current === undefined || current.socket !== peerSocket) {
          return;
        }
        const livedMs: number = Date.now() - current.openedAtMs;
        if (livedMs >= BACKOFF_RESET_AFTER_MS) {
          this.peerRetryFailures = 0;
        }
        hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG,
          'peer ws dropped env=%{public}s livedMs=%{public}d failures=%{public}d',
          environmentId.substring(0, 8), livedMs, this.peerRetryFailures);
        this.closePeerShell(environmentId, true);
        this.schedulePeerRetry();
      });
      await peerSocket.connect();
      if (environmentId === (this.activeEnv?.environmentId ?? '')) {
        peerSocket.close();
        return;
      }
      const http: T3HttpClient | null = this.httpClient;
      const api: EnvironmentApi | undefined = http === null ? undefined : new EnvironmentApi(http, env);
      const parked: ThreadStore | undefined = this.peerParked.get(environmentId);
      const store: ThreadStore = parked !== undefined ? parked : new ThreadStore(peerSocket.client, api, environmentId);
      if (parked !== undefined) {
        parked.rebindClient(peerSocket.client, api);
        this.peerParked.delete(environmentId);
      }
      hilog.info(RECONNECT_LOG_DOMAIN, RECONNECT_LOG_TAG,
        'peer ws connected env=%{public}s storeReused=%{public}d olderRemaining=%{public}d',
        environmentId.substring(0, 8), parked !== undefined ? 1 : 0, store.olderSettledCount());
      const peer: PeerShell = {
        environmentId: environmentId, socket: peerSocket, store: store,
        pullRequestsStore: new PullRequestsStore(peerSocket.client, api ?? null),
        openedAtMs: Date.now(),
      };
      this.peerShells.set(environmentId, peer);
      if (parked === undefined) {
        store.onThreadsChanged(() => {
          const live: PeerShell | undefined = this.peerShells.get(environmentId);
          if (live === undefined || live.store !== store) {
            return;
          }
          const rows: ThreadSummary[] = store.threads();
          if (rows.length === 0 && !store.isShellSynchronized()) {
            return;
          }
          this.peerThreadsByEnv.set(environmentId, rows.slice());
          this.rebuildListThreads();
        });
      }
      await store.start();
      if (this.peerShells.get(environmentId) === peer) {
        this.peerThreadsByEnv.set(environmentId, store.threads().slice());
        this.rebuildListThreads();
        void store.loadMachineKind().then((): void => {
          this.peerStateEpoch += 1;
        }).catch((_e: Object): void => {});
      }
    } catch (_caught) {
      if (socket !== null) {
        const current: PeerShell | undefined = this.peerShells.get(environmentId);
        if (current !== undefined && current.socket === socket) {
          this.closePeerShell(environmentId, true);
        } else {
          socket.close();
        }
      }
      this.schedulePeerRetry();
    } finally {
      this.peerConnecting.delete(environmentId);
      this.peerStateEpoch += 1;
    }
  }

  /** Opening another environment's row makes it the active connection; iOS keeps a client per environment. */
  private async openThreadInEnvironment(environmentId: string, threadId: string): Promise<void> {
    const peerRows: ThreadSummary[] = this.peerThreadsByEnv.get(environmentId) ?? [];
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      const env: PairedEnvironment | null = await auth.resumeSaved(environmentId);
      if (env === null) {
        this.errorMessage = 'That saved environment is no longer available.';
        return;
      }
      const previousId: string = this.activeEnv?.environmentId ?? '';
      if (previousId.length > 0 && this.threads.length > 0) {
        this.peerThreadsByEnv.set(previousId, this.threads.slice());
      }
      this.flushRecentThreads();
      this.closePeerShell(environmentId, false);
      this.teardownSession();
      this.setActiveEnvironment(env);
      this.restoreRecentThreads(env);
      this.serverUrl = env.httpBaseUrl;
      if (this.threads.length === 0) {
        this.threads = peerRows.slice();
      }
      this.rebuildListThreads();
      await this.handleSelectThread(threadId);
      await this.connectWithEnvironment(env);
      await this.refreshSavedEnvironments();
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  @State rendererRestartMessage: string = '';

  private localSideOwnerKey(owner: PairedEnvironment): string {
    return JSON.stringify([owner.environmentId, owner.httpBaseUrl]);
  }

  private confirmUnresolvedSideDraftsReviewed(): void {
    const owner = this.activeEnv;
    if (owner === null || this.rendererSideChatInFlight !== 0 ||
      !this.unconfirmedRendererSideOwners.delete(this.localSideOwnerKey(owner))) {
      this.rendererRestartMessage = '请在原配对环境确认待处理的侧聊。';
      return;
    }
    this.rendererSideNeedsReview = this.unconfirmedRendererSideOwners.size > 0;
    this.rendererRestartMessage = '';
  }

  private async restartApplicationInRn(): Promise<void> {
    if (!originalRendererLaunchQualified()) {
      this.rendererRestartMessage = '此版本尚未启用原版 RN，保留现有界面。';
      return;
    }
    const scope = currentRendererWindowScope();
    const auth = this.pairingAuth;
    const env = this.activeEnv;
    if (scope === null || scope.choice.mode !== 'arkts' || auth === null || env === null) {
      this.rendererRestartMessage = '请先连接原配对环境。';
      return;
    }
    const epoch = this.connectionEpoch;
    const selection = this.threadSelectionGeneration;
    const drafts = this.unsentDraftsStore;
    let checkedDraftRevision: number = -1;
    let cachePin: number = 0;
    let submitted: boolean = false;
    const safe = (): boolean => this.appForeground && this.workspacePage === 'settings' &&
      this.activeEnv === env && this.connectionEpoch === epoch && this.threadSelectionGeneration === selection &&
      this.isEnvironmentEnabled(env.environmentId) && !this.notificationRouteInFlight &&
      this.pendingPairingUrl.length === 0 && this.pairingUrl.trim().length === 0 &&
      !this.serverUrl.includes('#') && !this.serverUrl.includes('?') &&
      drafts !== null && this.unsentDraftsStore === drafts &&
      (checkedDraftRevision < 0 || drafts.rendererDraftRevision() === checkedDraftRevision) &&
      (cachePin === 0 || this.rendererSessionCacheFence.holds(cachePin)) &&
      !this.draftVisible && !this.draftSubmitting && !this.creatingThread && !this.threadFreshSessionPending &&
      this.threadSendInFlight === 0 && this.rendererSideChatInFlight === 0 &&
      this.unconfirmedRendererSideOwners.size === 0 &&
      this.threadAttachments.length === 0 && this.draftAttachments.length === 0 && !this.stopPending && !this.messages.some((message: ThreadMessage): boolean => message.pending);
    if (this.unconfirmedRendererSideOwners.size > 0) {
      this.rendererRestartMessage = '侧聊发送尚未确认。原草稿已保留，请先处理。';
      return;
    }
    if (!safe()) {
      this.rendererRestartMessage = '请先完成配对、编辑或正在提交的操作。';
      return;
    }
    const owner: RendererPairingOwner = { environmentId: env.environmentId, httpBaseUrl: env.httpBaseUrl };
    const binding = auth.restoreExactRendererBinding(owner);
    if (binding.state !== 'ready') {
      this.rendererRestartMessage = binding.state === 'legacy-dpop'
        ? '这条旧配对暂不能安全跨进程恢复，已保留 ArkTS 和原配对。'
        : '无法确认重启后能恢复原配对，已保留当前界面。';
      return;
    }
    this.rendererRestartMessage = '';
    try {
      const result = await scope.restart('rn', (): Promise<boolean> => {
        if (!safe() || drafts === null) { return Promise.resolve(false); }
        cachePin = this.rendererSessionCacheFence.checkpoint((): boolean => this.flushRecentThreads(true));
        if (cachePin === 0) { return Promise.resolve(false); }
        checkedDraftRevision = drafts.rendererDraftRevision();
        return Promise.resolve(true);
      }, (): boolean => safe() && auth.restoreExactRendererBinding(owner).state === 'ready');
      submitted = result.status === 'restart-requested';
      if (!submitted) {
        this.rendererRestartMessage = result.status === 'checkpoint-failed'
          ? '本机草稿或会话缓存在重启前未能保存，已保留当前界面。'
          : '系统未接受重启，已保留当前界面。';
      }
    } finally {
      if (!submitted && this.rendererSessionCacheFence.release(cachePin)) { this.scheduleRecentThreadsSave(); }
    }
  }

  private bindThreadStore(store: ThreadStore): void {
    store.onThreadsChanged(() => {
      if (this.threadStore !== store) {
        return;
      }
      this.syncThreadsFromStore(store);
    });
    store.onMessagesChanged(() => {
      if (this.threadStore !== store) {
        return;
      }
      this.syncMessagesFromStore(store);
    });
    store.onError((message: string) => {
      if (this.threadStore !== store) {
        return;
      }
      if (message.startsWith('HTTP 401 ') || message.startsWith('HTTP 403 ')) {
        this.requirePairing();
        return;
      }
      // While reconnecting, the subtitle is the only connection UI; errors from the
      // previous socket must not replace the thread body with a red banner.
      if (this.phase !== 'connected') {
        return;
      }
      this.errorMessage = message;
    });
  }

  private async loadTurnItemDetail(
    displayThreadId: string,
    requestThreadId: string,
    itemId: string,
    revision: string,
  ): Promise<ThreadTurnItemDetailOutcome> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || store.currentThreadId() !== displayThreadId) {
      return { status: 'unavailable' };
    }
    return await store.loadTurnItemDetail(displayThreadId, requestThreadId, itemId, revision);
  }

  /** A thread that fails to open must not tear down a healthy socket. */
  private async openThreadSafely(store: ThreadStore, threadId: string): Promise<void> {
    try {
      await store.openThread(threadId);
    } catch (caught) {
      if (store === this.threadStore && this.phase === 'connected') {
        this.threadLoading = false;
        this.errorMessage = formatErrorMessage(caught as Object);
      }
    }
  }

  private syncThreadsFromStore(store: ThreadStore): void {
    const nextThreads: ThreadSummary[] = store.threads();
    const synchronized: boolean = store.isShellSynchronized();
    // A freshly reconnected store starts empty. An empty list before the shell says
    // it is synchronized must not wipe the rows already on screen.
    if (nextThreads.length === 0 && this.threads.length > 0 && !synchronized) {
      return;
    }
    this.threads = nextThreads.slice();
    this.rebuildListThreads();
    this.archivedThreads = store.archivedThreads();
    // Reconnect: a fresh store has not reopened the thread / re-synced the shell yet, so its
    // workspace root reads ''. Pushing '' into an open Review sheet made it show
    // "Review unavailable" (QA 0.1.20). Keep the last known root while a thread is selected;
    // leaving / switching threads clears it explicitly.
    const nextWorkspaceRoot: string = store.currentThreadWorkspaceRoot();
    if (nextWorkspaceRoot.length > 0 || this.selectedThreadId.length === 0) {
      this.filesWorkspaceRoot = nextWorkspaceRoot;
    }
    this.shellSynchronized = synchronized;
    if (synchronized && store === this.threadStore) {
      const context = this.getUIContext().getHostContext();
      if (context !== undefined) {
        const activeStatuses: string[] = ['preparing', 'queued', 'starting', 'running', 'waiting'];
        const activeCount: number = nextThreads.filter((thread: ThreadSummary): boolean =>
          activeStatuses.includes(thread.runtimeStatus) || activeStatuses.includes(thread.latestRunStatus)).length;
        writeWidgetAgentCount(context, activeCount);
      }
    }

    this.shellHasMore = store.hasMoreThreads();
    this.shellOlderSettledCount = store.olderSettledCount();
    if (this.selectedThreadId.length > 0) {
      const selected: ThreadSummary | null =
        this.findThreadSummary(nextThreads, this.selectedThreadId) ??
        this.findThreadSummary(this.archivedThreads, this.selectedThreadId);
      if (selected !== null) {
        this.applySelectedSummary(selected);
      }
      const nextProjectId: string = selected !== null
        ? selected.projectId
        : (store.projectIdForThread(this.selectedThreadId) ?? this.selectedThreadProjectId);
      this.selectedThreadProjectId = nextProjectId;
      this.selectedThreadProjectRoot = nextProjectId.length > 0
        ? (store.projectById(nextProjectId)?.workspaceRoot ?? '')
        : '';
      this.selectedThreadProjectScripts = toProjectScriptViews(
        store.projectScriptsForThread(this.selectedThreadId),
      );
      this.syncTerminalSessionsFromStore();
    }
    this.scheduleRecentThreadsSave();
  }

  private async verifyScheduledTaskWrite(ownerId: string, expectedClient: RpcClient): Promise<boolean> {
    const env: PairedEnvironment | null = this.activeEnv;
    const socket: T3WebSocket | null = this.webSocket;
    const http: T3HttpClient | null = this.httpClient;
    if (ownerId.length === 0 || env === null || socket === null || http === null) return false;
    const epoch: number = this.connectionEpoch;
    const live = (): boolean => this.appForeground && this.workspacePage === 'settings' &&
      this.phase === 'connected' && this.activeEnv === env && this.webSocket === socket &&
      socket.client === expectedClient && this.connectionEpoch === epoch && env.environmentId === ownerId;
    if (!live()) return false;
    const session: ScheduledTaskEditSession = (await new EnvironmentApi(http, env).pairedSessionState()) as ScheduledTaskEditSession;
    return live() && scheduledTaskWriteAllowed(session);
  }

  private async reviewGuestShare(threadId: string): Promise<GuestShareReview> {
    const store: ThreadStore | null = this.threadStore;
    const owner: string = this.activeEnv?.environmentId ?? '';
    const epoch: number = this.connectionEpoch;
    if (store === null || owner.length === 0 || this.phase !== 'connected' || this.selectedThreadId !== threadId) {
      throw new Error('Open the thread on its owning Desktop first.');
    }
    const review: GuestShareReview = await store.reviewGuestShare(threadId);
    if (this.threadStore !== store || this.activeEnv?.environmentId !== owner ||
      epoch !== this.connectionEpoch || this.phase !== 'connected' || this.selectedThreadId !== threadId) {
      throw new Error('The selected thread changed.');
    }
    return review;
  }

  private async createGuestShare(threadId: string, hostname: string, active: boolean): Promise<string> {
    const store: ThreadStore | null = this.threadStore;
    const owner: string = this.activeEnv?.environmentId ?? '';
    const epoch: number = this.connectionEpoch;
    if (store === null || owner.length === 0 || this.phase !== 'connected' || this.selectedThreadId !== threadId) {
      throw new Error('Open the thread on its owning Desktop first.');
    }
    const invite: string = await store.createGuestShare(threadId, hostname, active);
    if (this.threadStore !== store || this.activeEnv?.environmentId !== owner ||
      epoch !== this.connectionEpoch || this.phase !== 'connected' || this.selectedThreadId !== threadId) {
      throw new Error('The selected thread changed.');
    }
    return invite;
  }

  private visibleBackgroundWork(rows: ThreadSummary[], archived: ThreadSummary[]): BackgroundWorkItem[] {
    const store: ThreadStore | null = this.threadStore;
    if (this.phase !== 'connected' || this.activeEnv === null || store === null ||
      this.selectedThreadId.length === 0 || store.currentThreadId() !== this.selectedThreadId) return [];
    const matched: ThreadSummary | null = this.findThreadSummary(rows, this.selectedThreadId) ??
      this.findThreadSummary(archived, this.selectedThreadId);
    return matched === null ? [] : store.currentBackgroundWork();
  }

  private findThreadSummary(list: ThreadSummary[], threadId: string): ThreadSummary | null {
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].id === threadId) {
        return list[i];
      }
    }
    return null;
  }

  private applySelectedSummary(summary: ThreadSummary): void {
    this.selectedThreadTitle = summary.title;
    this.selectedThreadProjectId = summary.projectId;
    this.selectedThreadProjectTitle = summary.projectTitle;
    this.selectedThreadBranch = summary.branch;
    this.selectedThreadWorktreePath = summary.worktreePath !== undefined ? summary.worktreePath : '';
    this.selectedThreadPinned = summary.pinnedAt.length > 0;
    this.selectedThreadSettled = summary.settledOverride.length > 0 || summary.settledAt.length > 0;
    this.selectedThreadSnoozed =
      summary.snoozedUntil.length > 0 || summary.snoozedAt.length > 0;
  }

  private syncMessagesFromStore(store: ThreadStore): void {
    if (store.currentThreadId() !== this.selectedThreadId) {
      return;
    }
    this.threadLoading = store.isThreadLoading();
    this.selectedThreadStatus = store.currentThreadStatus();
    this.canStopThread = store.canStopCurrentThread();
    this.stopPending = store.isStopPending();
    // Reconnect: a fresh store has not reopened the thread / re-synced the shell yet, so its
    // workspace root reads ''. Pushing '' into an open Review sheet made it show
    // "Review unavailable" (QA 0.1.20). Keep the last known root while a thread is selected;
    // leaving / switching threads clears it explicitly.
    const nextWorkspaceRoot: string = store.currentThreadWorkspaceRoot();
    if (nextWorkspaceRoot.length > 0 || this.selectedThreadId.length === 0) {
      this.filesWorkspaceRoot = nextWorkspaceRoot;
    }
    this.hasMoreHistory = store.hasMoreHistory();
    const liveBranch: string = store.currentThreadBranch();
    if (liveBranch.length > 0) {
      this.selectedThreadBranch = liveBranch;
    }
    this.selectedThreadTurnCount = store.currentThreadTurnCount();
    this.pendingRuntimeRequests = store.pendingRuntimeRequests();
    this.proposedPlan = store.activeProposedPlan();
    this.todoSteps = store.activeTodoSteps();
    this.queuedRuns = store.queuedRuns();
    this.canSteerActiveTurn = store.canSteerActiveTurn();
    this.canResumeQueue = store.canResumeQueue();
    this.queueCount = store.queueCount();
    this.terminalCommandItems = toTerminalCommandChoices(store.currentThreadCommandItems());
    this.threadReportedModelSelection = toSelectionPayload(store.reportedModelSelectionForActiveThread());
    if (store.hasCurrentThreadSnapshot()) {
      const messages: ThreadMessage[] = store.messages();
      this.selectedThreadContextTokens = store.activeContextUsedTokens();
      this.messages = messages;
      this.cacheRenderedMessages(this.selectedThreadId, messages);
      this.scheduleRecentThreadsSave();
    }
  }

  /** The synchronous revisit cache: switching back must never wait for the server. */
  private cacheRenderedMessages(threadId: string, messages: ThreadMessage[]): void {
    if (threadId.length === 0) {
      return;
    }
    this.recentMessages.delete(threadId);
    this.recentMessages.set(threadId, messages);
    if (this.recentMessages.size > RECENT_THREAD_LIMIT) {
      const oldest: string | undefined = this.recentMessages.keys().next().value;
      if (oldest !== undefined) {
        this.recentMessages.delete(oldest);
      }
    }
  }

  private teardownSession(keepStore: boolean = false): void {
    this.cancelReconnect();
    this.diffStore = null;
    if (this.threadHeaderStore !== null) {
      this.threadHeaderStore.unwatch();
      this.threadHeaderStore = null;
    }
    this.filesStore = null;
    this.filesConnectionRef.filesStore = null;
    this.filesConnectionRef.client = null;
    if (this.ptyTerminalStore !== null) {
      if (this.ptyChangeHandler !== null) {
        this.ptyTerminalStore.removeChangeHandler(this.ptyChangeHandler);
        this.ptyChangeHandler = null;
      }
      this.ptyTerminalStore.detach();
      this.ptyTerminalStore = null;
    }
    this.selectedThreadTerminalSessions = [];
    this.selectedThreadActiveTerminalId = '';
    this.terminalSessionsSignature = '';
    this.terminalInitialTerminalId = '';
    this.terminalPendingScriptCommand = '';
    this.attachmentUrlCache.clear();
    if (this.terminalOutputStore !== null) {
      this.terminalOutputStore.unsubscribeAll();
      this.terminalOutputStore = null;
    }
    this.attachmentUploadStore = null;
    this.usageStore = null;
    if (this.linkedPullRequestStore !== null && this.linkedPullRequestStore === this.pullRequestsStore) {
      this.closeLinkedPullRequest();
    }
    this.pullRequestsStore = null;
    if (this.issuesStore !== null) {
      this.issuesStore.dispose();
      this.issuesStore = null;
    }
    this.connectionEpoch += 1;
    if (this.threadStore !== null) {
      const store: ThreadStore = this.threadStore;
      this.threadStore = null;
      if (keepStore) {
        this.parkedStore = store;
      } else {
        store.close();
      }
    }
    if (!keepStore && this.parkedStore !== null) {
      this.parkedStore.close();
      this.parkedStore = null;
    }
    if (this.webSocket !== null) {
      const socket: T3WebSocket = this.webSocket;
      this.webSocket = null;
      socket.close();
    }
  }

  /** Phone push: detail page x offset in vp (0 = fully shown, stack width = off screen right). */
  @State detailOffset: number = 0;
  private threadStackWidth: number = 0;
  /** Measured height of the workspace tab bar so the list keeps the same bottom edge under a pushed detail. */
  @State workspaceTabsHeight: number = 0;
  private leavingThread: boolean = false;

  /** iOS UINavigationController push/pop: list parallaxes ~30% left under the incoming page. */
  private listParallax(): number {
    if (this.selectedThreadId.length === 0 || this.threadStackWidth <= 0) {
      return 0;
    }
    return -(this.threadStackWidth - this.detailOffset) * 0.3;
  }

  /**
   * True once a pushed thread fully covers the list (push or settle finished). iOS's native stack
   * (createV5StackNavigator.ios.tsx:165-185) shows nothing of the covered screen; the list and its
   * tab bar stop rendering until a back swipe or pop starts, which clears this first.
   */
  @State listCovered: boolean = false;

  private coverListIfSettled(threadId: string): void {
    if (this.threadStackWidth > 0 && !this.leavingThread && this.selectedThreadId === threadId &&
      this.detailOffset === 0) {
      this.listCovered = true;
    }
  }

  private pushDimOpacity(): number {
    if (this.threadStackWidth <= 0) {
      return 0;
    }
    return 0.1 * (1 - Math.min(1, Math.max(0, this.detailOffset / this.threadStackWidth)));
  }

  private settleDetailBack(): void {
    const threadId: string = this.selectedThreadId;
    this.getUIContext().animateTo({
      curve: this.stackSpringCurve(),
      onFinish: (): void => {
        this.coverListIfSettled(threadId);
      },
    }, () => {
      this.detailOffset = 0;
    });
  }

  private onDetailPanEnd(velocityX: number): void {
    if (this.leavingThread) {
      return;
    }
    const width: number = this.threadStackWidth;
    if (width > 0 && (this.detailOffset > width * 0.35 || (velocityX > 600 && this.detailOffset > 12))) {
      if (this.threadViewBackHandler?.() === true) {
        this.settleDetailBack();
        return;
      }
      this.leaveThreadOrReturnToParent(this.stackSpringCurve());
      return;
    }
    this.settleDetailBack();
  }

  /**
   * iOS owns the edge swipe on a pushed detail page (interactive pop). While a thread is pushed on a
   * phone, hand the left-edge swipe to the app so it drags the page instead of the system back
   * gesture / side dock; the list screen gets the system gesture back.
   */
  onSelectedThreadChanged(): void {
    this.syncSystemBackGesture();
  }

  /**
   * Pages opened over a thread (diff, files, terminal, workspace, archive, palette, draft) have no app edge
   * swipe, so they keep the system back gesture. Only the thread page itself owns the left edge.
   */
  private threadCoveredByPage(): boolean {
    return this.commandPaletteVisible || this.threadPromptReview !== null || this.showConnectView ||
      this.archiveVisible || this.isWorkspacePageVisible() || this.diffVisible || this.terminalVisible ||
      this.filesVisible || this.draftVisible;
  }

  /**
   * While the thread page owns the edges (system back gesture off), a leftward swipe from the right edge is
   * still HarmonyOS back: route it through onBackPress so sheets close first and the page pops like back.
   */
  private startsAtRightEdge(event: GestureEvent): boolean {
    if (this.systemBackGestureEnabled || this.threadStackWidth <= 0 || this.detailOffset !== 0 ||
      event.fingerList.length === 0 || event.offsetX >= 0) {
      return false;
    }
    const startX: number = event.fingerList[0].localX - event.offsetX;
    return startX >= this.threadStackWidth - 24;
  }

  private onRightEdgeBackEnd(event: GestureEvent): void {
    if (!this.leavingThread && (event.offsetX < -40 || (event.velocityX < -600 && event.offsetX < -12))) {
      this.onBackPress();
    }
    if (!this.leavingThread) {
      this.settleDetailBack();
    }
  }

  private syncSystemBackGesture(): void {
    const wanted: boolean = this.selectedThreadId.length === 0 || this.isWideLayout() ||
      this.threadCoveredByPage();
    if (wanted === this.systemBackGestureEnabled) {
      return;
    }
    this.systemBackGestureEnabled = wanted;
    const host: common.Context | undefined = this.getUIContext().getHostContext();
    if (host === undefined) {
      return;
    }
    ohosWindow.getLastWindow(host).then((win: ohosWindow.Window): void => {
      win.setGestureBackEnabled(wanted).catch((): void => {});
    }).catch((): void => {});
  }

  private isEnvironmentPinned(environmentId: string): boolean {
    if (environmentId.length === 0 || this.pinnedEnvironmentKey.length === 0) {
      return false;
    }
    return this.pinnedEnvironmentKey.split(',').indexOf(environmentId) >= 0;
  }

  /** iOS onSetEnvironmentPinned: pinned environments come first in the environment lists and pickers. */
  private handleSetEnvironmentPinned(environmentId: string, pinned: boolean): void {
    const ids: string[] = this.pinnedEnvironmentKey.length > 0 ? this.pinnedEnvironmentKey.split(',') : [];
    const next: string[] = ids.filter((id: string): boolean => id !== environmentId && id.length > 0);
    if (pinned) {
      next.push(environmentId);
    }
    this.pinnedEnvironmentKey = next.join(',');
    durableWriteString('t3PinnedEnvironmentIds', this.pinnedEnvironmentKey);
    this.savedEnvironments = this.savedEnvironments.map((row: SavedEnvironmentSummary): SavedEnvironmentSummary => {
      const copy: SavedEnvironmentSummary = {
        environmentId: row.environmentId, httpBaseUrl: row.httpBaseUrl, label: row.label,
        expiresAtMs: row.expiresAtMs, pinned: this.isEnvironmentPinned(row.environmentId),
      };
      return copy;
    });
    this.peerStateEpoch += 1;
  }

  private isEnvironmentEnabled(environmentId: string): boolean {
    if (environmentId.length === 0 || this.disabledEnvironmentKey.length === 0) {
      return true;
    }
    return this.disabledEnvironmentKey.split(',').indexOf(environmentId) < 0;
  }

  /** iOS onSetEnvironmentEnabled: off disconnects the environment and drops its threads; on reconnects. */
  private async handleSetEnvironmentEnabled(environmentId: string, enabled: boolean): Promise<void> {
    const ids: string[] = this.disabledEnvironmentKey.length > 0 ? this.disabledEnvironmentKey.split(',') : [];
    const next: string[] = ids.filter((id: string): boolean => id !== environmentId && id.length > 0);
    if (!enabled) {
      next.push(environmentId);
    }
    this.disabledEnvironmentKey = next.join(',');
    durableWriteString('t3DisabledEnvironmentIds', this.disabledEnvironmentKey);
    const activeId: string = this.activeEnv?.environmentId ?? '';
    if (environmentId !== activeId) {
      if (this.phase === 'connected') {
        this.syncPeerShells();
      }
      this.rebuildListThreads();
      this.peerStateEpoch += 1;
      return;
    }
    if (!enabled) {
      let fallback: string = '';
      for (let i: number = 0; i < this.savedEnvironments.length; i++) {
        const id: string = this.savedEnvironments[i].environmentId;
        if (id !== activeId && this.isEnvironmentEnabled(id) && this.savedEnvironments[i].expiresAtMs > Date.now()) {
          fallback = id;
          break;
        }
      }
      if (fallback.length > 0) {
        await this.handleSelectSavedEnvironment(fallback);
      } else {
        this.teardownSession();
        this.phase = 'disconnected';
        this.statusMessage = 'Environment is off';
      }
      this.rebuildListThreads();
      this.peerStateEpoch += 1;
      return;
    }
    if (this.phase !== 'connected' && this.activeEnv !== null) {
      await this.connectWithEnvironment(this.activeEnv);
    }
    this.rebuildListThreads();
    this.peerStateEpoch += 1;
  }

  /** Rows for Settings > Environments (iOS ConnectionEnvironmentRow status + machine + switch). */
  private environmentRowStates(): EnvironmentRowState[] {
    const epoch: number = this.peerStateEpoch;
    void epoch;
    const activeId: string = this.activeEnv?.environmentId ?? '';
    const rows: EnvironmentRowState[] = [];
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      const id: string = this.savedEnvironments[i].environmentId;
      const enabled: boolean = this.isEnvironmentEnabled(id);
      let state: string = 'offline';
      let text: string = 'Offline';
      let isError: boolean = false;
      let machine: string = this.lastMachineKindByEnv.get(id) ?? 'server';
      if (!enabled) {
        state = 'available';
        text = 'Off';
      } else if (id === activeId) {
        const activeKind: string = this.threadStore?.machineKind() ?? 'server';
        if (activeKind !== 'server') {
          machine = activeKind;
        }
        if (this.phase === 'connected') {
          state = 'connected';
          text = 'Connected';
        } else if (this.phase === 'connecting') {
          state = 'connecting';
          text = 'Connecting';
        } else if (this.phase === 'failed') {
          state = 'error';
          text = this.errorMessage.length > 0 ? this.errorMessage : 'Connection failed';
          isError = true;
        } else if (this.phase === 'disconnected') {
          state = 'reconnecting';
          text = 'Reconnecting';
        }
      } else {
        const peer: PeerShell | undefined = this.peerShells.get(id);
        if (peer !== undefined) {
          const peerKind: string = peer.store.machineKind();
          if (peerKind !== 'server') {
            machine = peerKind;
          }
          state = 'connected';
          text = 'Connected';
        } else if (this.peerConnecting.has(id)) {
          state = 'connecting';
          text = 'Connecting';
        } else if (this.phase === 'connected') {
          state = 'reconnecting';
          text = 'Reconnecting';
        }
      }
      if (machine !== 'server') {
        this.lastMachineKindByEnv.set(id, machine);
      }
      rows.push({
        environmentId: id, enabled: enabled, pinned: this.isEnvironmentPinned(id), state: state, statusText: text,
        statusIsError: isError, machineKind: machine,
      });
    }
    return rows;
  }

  private springCurve(): ICurve {
    return curves.interpolatingSpring(0, 1, 228, 30);
  }

  // Thread push/pop. iOS uses the native stack (createV5StackNavigator.ios.tsx:165-185, no animation override), so
  // this matches UIKit's default push measured on the 18 Pro Max sim (r21/ios): ~50% at 66 ms, 90% at 163 ms,
  // 98% at 255 ms. Critically damped, omega 22 rad/s.
  private stackSpringCurve(): ICurve {
    return curves.interpolatingSpring(0, 1, 484, 44);
  }

  // Non-interactive pop (header back, system back, archive/delete). Tapping back on iOS runs UIKit's default pop
  // (RNSStackNavigationController.mm:210-219 calls super, no custom animator), measured on the 18 Pro Max sim
  // (r21/ios): 55/143/205 ms at 50/90/98%. Critically damped, omega 28 rad/s: 60/139/208 ms.
  // The interactive edge-swipe release keeps stackSpringCurve.
  private stackPopCurve(): ICurve {
    return curves.interpolatingSpring(0, 1, 784, 56);
  }

  private setWideSidebarCollapsed(collapsed: boolean): void {
    this.getUIContext().animateTo({ curve: this.springCurve() }, () => {
      if (this.hasFloatingFoldSidebar()) {
        this.foldOverlaySidebarVisible = !collapsed;
      } else {
        this.wideSidebarCollapsed = collapsed;
      }
    });
  }

  onDraftVisibilityChanged(): void {
    this.syncSystemBackGesture();
    if (this.hasFloatingFoldSidebar()) {
      this.foldOverlaySidebarVisible = overlaySidebarVisibleOnRoute(this.selectedThreadId.length > 0, this.draftVisible);
    }
  }

  private leaveThread(curve?: ICurve): void {
    if (this.leavingThread || this.selectedThreadId.length === 0) {
      return;
    }
    if (this.threadStackWidth <= 0) {
      this.finishLeaveThread();
      return;
    }
    // Phone/folded: slide the detail page off to the right (from wherever a swipe left it), then tear down.
    this.listCovered = false;
    this.leavingThread = true;
    let finished: boolean = false;
    const finish = (): void => {
      if (finished) {
        return;
      }
      finished = true;
      this.leavingThread = false;
      this.finishLeaveThread();
      this.detailOffset = 0;
    };
    this.getUIContext().animateTo({ curve: curve ?? this.stackPopCurve(), onFinish: finish }, () => {
      this.detailOffset = this.threadStackWidth;
    });
    setTimeout(finish, 900);
  }

  private finishLeaveThread(): void {
    if (this.hasFloatingFoldSidebar()) {
      this.foldOverlaySidebarVisible = true;
    }
    this.listCovered = false;
    this.threadSelectionGeneration += 1;
    this.selectedThreadId = '';
    AppStorage.setOrCreate('t3SelectedThreadId', '');
    this.selectedThreadProjectId = '';
    this.selectedThreadProjectRoot = '';
    this.selectedThreadProjectScripts = [];
    this.selectedThreadTerminalSessions = [];
    this.selectedThreadActiveTerminalId = '';
    this.terminalSessionsSignature = '';
    this.terminalInitialTerminalId = '';
    this.terminalPendingScriptCommand = '';
    this.filesVisible = false;
    this.diffVisible = false;
    this.terminalVisible = false;
    this.filesWorkspaceRoot = '';
    this.selectedThreadBranch = '';
    this.selectedThreadWorktreePath = '';
    this.selectedThreadTurnCount = 0;
    this.selectedThreadPinned = false;
    this.selectedThreadSettled = false;
    this.selectedThreadSnoozed = false;
    this.pendingRuntimeRequests = [];
    this.proposedPlan = null;
    this.todoSteps = [];
    this.queuedRuns = [];
    this.canSteerActiveTurn = false;
    this.canResumeQueue = false;
    this.queueCount = 0;
    this.terminalCommandItems = [];
    this.threadInitialDraftText = '';
    this.threadAttachments = [];
    this.threadLoading = false;
    this.stopPending = false;
    this.hasMoreHistory = false;
    this.messages = [];
    this.selectedThreadTitle = 'Thread';
    this.selectedThreadProjectTitle = '';
    this.selectedThreadStatus = 'idle';
    this.threadStore?.closeThread();
    this.scheduleRecentThreadsSave();
  }

  /** Threads underneath the open thread page (subagent children pushed over their parent). */
  private threadNavStack: ThreadNavEntry[] = [];
  private openingChildThread: boolean = false;
  private returningToParent: boolean = false;

  private currentThreadEntry(): ThreadNavEntry | null {
    if (this.selectedThreadId.length === 0) {
      return null;
    }
    const entry: ThreadNavEntry = {
      environmentId: this.activeEnv?.environmentId ?? '',
      threadId: this.selectedThreadId,
    };
    return entry;
  }

  /** A subagent / linked child thread opens over the current thread, which back returns to. */
  private async openChildThread(threadId: string): Promise<void> {
    if (threadId === this.selectedThreadId || threadId.trim().length === 0) {
      return;
    }
    const current: ThreadNavEntry | null = this.currentThreadEntry();
    const peerOwner: string = this.peerEnvironmentForThread(threadId);
    const target: ThreadNavEntry = {
      environmentId: peerOwner.length > 0 ? peerOwner : (this.activeEnv?.environmentId ?? ''),
      threadId: threadId,
    };
    const below: ThreadNavEntry | null = threadBelow(this.threadNavStack);
    const popsToBelow: boolean = below !== null && below.threadId === target.threadId;
    this.threadNavStack = pushThreadOverThread(this.threadNavStack, current, target);
    this.openingChildThread = !popsToBelow;
    this.returningToParent = popsToBelow;
    try {
      if (popsToBelow && below !== null && below.environmentId.length > 0 &&
        below.environmentId !== (this.activeEnv?.environmentId ?? '')) {
        await this.openThreadInEnvironment(below.environmentId, threadId);
      } else {
        await this.handleSelectThread(threadId);
      }
    } finally {
      this.openingChildThread = false;
      this.returningToParent = false;
    }
  }

  /** Back on a thread page: to the thread underneath if one was pushed over, else to the list. */
  private leaveThreadOrReturnToParent(curve?: ICurve): void {
    const below: ThreadNavEntry | null = threadBelow(this.threadNavStack);
    if (below === null || this.leavingThread) {
      this.threadNavStack = [];
      this.leaveThread(curve);
      return;
    }
    this.threadNavStack = popThreadStack(this.threadNavStack);
    this.returningToParent = true;
    const done = (): void => {
      this.returningToParent = false;
    };
    if (below.environmentId.length > 0 && below.environmentId !== (this.activeEnv?.environmentId ?? '')) {
      this.openThreadInEnvironment(below.environmentId, below.threadId).then(done).catch(done);
    } else {
      this.handleSelectThread(below.threadId).then(done).catch(done);
    }
  }

  private async handleSelectThread(threadId: string): Promise<void> {
    if (this.hasFloatingFoldSidebar()) {
      this.setWideSidebarCollapsed(true);
    }
    if (threadId === this.selectedThreadId) {
      return;
    }
    if (!this.openingChildThread && !this.returningToParent) {
      this.threadNavStack = [];
    }
    const keepHistory: boolean = this.openingChildThread;
    const returning: boolean = this.returningToParent;
    const peerOwner: string = this.peerEnvironmentForThread(threadId);
    if (peerOwner.length > 0) {
      await this.openThreadInEnvironment(peerOwner, threadId);
      return;
    }
    this.threadSelectionGeneration += 1;
    const generation: number = this.threadSelectionGeneration;
    this.errorMessage = '';
    this.filesVisible = false;
    this.diffVisible = false;
    this.terminalVisible = false;
    this.archiveVisible = false;
    this.filesWorkspaceRoot = '';
    this.messages = this.recentMessages.get(threadId) ?? [];
    this.pendingRuntimeRequests = [];
    this.proposedPlan = null;
    this.todoSteps = [];
    this.queuedRuns = [];
    this.canSteerActiveTurn = false;
    this.canResumeQueue = false;
    this.queueCount = 0;
    this.terminalCommandItems = [];
    this.threadAttachments = [];
    this.threadFreshSessionPending = false;
    this.threadInitialDraftText = this.unsentDraftsStore?.getThreadDraft(threadId) ?? '';
    this.threadLoading = true;
    this.hasMoreHistory = false;
    this.threadModelSelection = null;
    this.threadReportedModelSelection = null;
    this.selectedThreadTitle = 'Thread';
    this.selectedThreadProjectId = '';
    this.selectedThreadProjectTitle = '';
    this.selectedThreadProjectRoot = '';
    this.selectedThreadProjectScripts = [];
    this.selectedThreadTerminalSessions = [];
    this.selectedThreadActiveTerminalId = '';
    this.terminalSessionsSignature = '';
    this.terminalInitialTerminalId = '';
    this.terminalPendingScriptCommand = '';
    this.selectedThreadStatus = 'idle';
    this.selectedThreadBranch = '';
    this.selectedThreadWorktreePath = '';
    this.selectedThreadTurnCount = 0;
    this.selectedThreadPinned = false;
    this.selectedThreadSettled = false;
    this.selectedThreadSnoozed = false;
    this.canStopThread = false;
    this.stopPending = false;
    // Phone/folded: mount the detail off screen right, then push it in over the parallaxing list.
    this.leavingThread = false;
    this.listCovered = false;
    if (returning) {
      // Back from a child thread reveals the parent in place (iOS pop), no push from the right.
      this.detailOffset = 0;
      this.selectedThreadId = threadId;
      this.coverListIfSettled(threadId);
    } else {
      this.detailOffset = this.threadStackWidth;
      this.selectedThreadId = threadId;
      this.getUIContext().animateTo({
        curve: this.stackSpringCurve(),
        onFinish: (): void => {
          this.coverListIfSettled(threadId);
        },
      }, () => {
        this.detailOffset = 0;
      });
    }
    AppStorage.setOrCreate('t3SelectedThreadId', threadId);
    const summary: ThreadSummary | null =
      this.findThreadSummary(this.threads, threadId) ??
      this.findThreadSummary(this.archivedThreads, threadId);
    if (summary !== null) {
      const normalizedStatus: string = summary.status === 'queued' ? 'idle' : summary.status;
      this.selectedThreadStatus = normalizedStatus;
      this.canStopThread =
        normalizedStatus === 'preparing' ||
        normalizedStatus === 'starting' ||
        normalizedStatus === 'running';
      this.applySelectedSummary(summary);
    }
    const store: ThreadStore | null = this.threadStore;
    if (store !== null) {
      if (this.selectedThreadProjectId.length === 0) {
        this.selectedThreadProjectId = store.projectIdForThread(threadId) ?? '';
      }
      if (this.selectedThreadProjectId.length > 0) {
        this.selectedThreadProjectRoot = store.projectById(this.selectedThreadProjectId)?.workspaceRoot ?? '';
      }
      this.selectedThreadProjectScripts = toProjectScriptViews(
        store.projectScriptsForThread(threadId),
      );
    }
    this.syncTerminalSessionsFromStore(true);
    this.scheduleRecentThreadsSave();
    if (store === null) {
      // Offline revisit: the cached body stays visible; reconnect opens it live.
      this.threadLoading = false;
      return;
    }
    try {
      if (keepHistory) {
        store.keepHistoryForReturn();
      }
      await store.openThread(threadId);
      await this.loadThreadComposerState(threadId, generation);
    } catch (caught) {
      if (store === this.threadStore && generation === this.threadSelectionGeneration &&
        threadId === this.selectedThreadId) {
        this.threadLoading = false;
        this.errorMessage = formatErrorMessage(caught as Object);
      }
    }
  }

  /** The composer needs the catalog plus this thread's own model and runtime mode. */
  private async loadThreadComposerState(threadId: string, generation: number): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || threadId !== this.selectedThreadId ||
      generation !== this.threadSelectionGeneration) {
      return;
    }
    this.threadSlashItems = [];
    this.threadModelSelection = toSelectionPayload(store.modelSelectionForThread(threadId));
    this.threadReportedModelSelection = toSelectionPayload(store.reportedModelSelectionForActiveThread());
    this.threadRuntimeMode = store.runtimeModeForThread(threadId);
    try {
      const options: ModelOption[] = await store.modelOptions();
      if (store === this.threadStore && threadId === this.selectedThreadId &&
        generation === this.threadSelectionGeneration) {
        this.threadModelOptions = toModelOptionItems(options);
        this.syncThreadSlashCatalog(store);
      }
    } catch (_caught) {
      // Keep the last known model catalog during connection recovery.
    }
  }

  private async handleThreadSelectModel(selection: object): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || this.selectedThreadId.length === 0) {
      return;
    }
    const payload: ModelSelectionPayload = selection as ModelSelectionPayload;
    this.threadModelSelection = payload;
    this.syncThreadSlashCatalog(store);
    const options: ProviderOptionSelection[] = [];
    if (payload.options !== undefined) {
      for (let i: number = 0; i < payload.options.length; i++) {
        const option: ProviderOptionSelection = {
          id: payload.options[i].id,
          value: payload.options[i].value,
        };
        options.push(option);
      }
    }
    try {
      await store.setThreadModelSelection(this.selectedThreadId, {
        instanceId: payload.instanceId,
        model: payload.model,
        options: options.length > 0 ? options : undefined,
      });
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleToggleFavoriteModel(option: ModelOptionItem): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      return;
    }
    const wantFavorite: boolean = option.isFavorite !== true;
    // Optimistic UI flip in both catalogs that may show this model.
    const flip = (list: ModelOptionItem[]): ModelOptionItem[] => {
      const next: ModelOptionItem[] = [];
      for (let i: number = 0; i < list.length; i++) {
        const row: ModelOptionItem = list[i];
        if (row.key === option.key) {
          const copy: ModelOptionItem = {
            key: row.key,
            label: row.label,
            shortName: row.shortName,
            subtitle: row.subtitle,
            providerKey: row.providerKey,
            providerLabel: row.providerLabel,
            providerDriver: row.providerDriver,
            providerIconUrl: row.providerIconUrl,
            isDefault: row.isDefault,
            isLegacy: row.isLegacy,
            isUnavailable: row.isUnavailable,
            isHidden: row.isHidden,
            isFavorite: wantFavorite,
            supportedRuntimeModes: row.supportedRuntimeModes,
            optionDescriptors: row.optionDescriptors,
            selection: row.selection,
          };
          next.push(copy);
        } else {
          next.push(row);
        }
      }
      return next;
    };
    this.threadModelOptions = flip(this.threadModelOptions);
    this.draftModelOptions = flip(this.draftModelOptions);
    try {
      await store.toggleModelFavorite(option.selection.instanceId, option.selection.model, wantFavorite);
    } catch (caught) {
      // Revert optimistic flip on failure.
      const revertWant: boolean = !wantFavorite;
      const revertFlip = (list: ModelOptionItem[]): ModelOptionItem[] => {
        const next: ModelOptionItem[] = [];
        for (let i: number = 0; i < list.length; i++) {
          const row: ModelOptionItem = list[i];
          if (row.key === option.key) {
            const copy: ModelOptionItem = {
              key: row.key,
              label: row.label,
              shortName: row.shortName,
              subtitle: row.subtitle,
              providerKey: row.providerKey,
              providerLabel: row.providerLabel,
              providerDriver: row.providerDriver,
            providerIconUrl: row.providerIconUrl,
              isDefault: row.isDefault,
              isLegacy: row.isLegacy,
              isUnavailable: row.isUnavailable,
              isHidden: row.isHidden,
              isFavorite: revertWant,
              supportedRuntimeModes: row.supportedRuntimeModes,
              optionDescriptors: row.optionDescriptors,
              selection: row.selection,
            };
            next.push(copy);
          } else {
            next.push(row);
          }
        }
        return next;
      };
      this.threadModelOptions = revertFlip(this.threadModelOptions);
      this.draftModelOptions = revertFlip(this.draftModelOptions);
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleToggleHiddenModel(option: ModelOptionItem): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      return;
    }
    const wantHidden: boolean = option.isHidden !== true;
    const flipHidden = (list: ModelOptionItem[], nextHidden: boolean): ModelOptionItem[] => {
      const next: ModelOptionItem[] = [];
      for (let i: number = 0; i < list.length; i++) {
        const row: ModelOptionItem = list[i];
        if (row.key === option.key) {
          const copy: ModelOptionItem = {
            key: row.key,
            label: row.label,
            shortName: row.shortName,
            subtitle: row.subtitle,
            providerKey: row.providerKey,
            providerLabel: row.providerLabel,
            providerDriver: row.providerDriver,
            providerIconUrl: row.providerIconUrl,
            isDefault: row.isDefault,
            isLegacy: row.isLegacy,
            isUnavailable: row.isUnavailable,
            isHidden: nextHidden,
            canHide: row.canHide,
            isFavorite: row.isFavorite,
            supportedRuntimeModes: row.supportedRuntimeModes,
            optionDescriptors: row.optionDescriptors,
            selection: row.selection,
          };
          next.push(copy);
        } else {
          next.push(row);
        }
      }
      return next;
    };
    this.threadModelOptions = flipHidden(this.threadModelOptions, wantHidden);
    this.draftModelOptions = flipHidden(this.draftModelOptions, wantHidden);
    try {
      await store.toggleModelHidden(option.selection.instanceId, option.selection.model, wantHidden);
    } catch (caught) {
      this.threadModelOptions = flipHidden(this.threadModelOptions, !wantHidden);
      this.draftModelOptions = flipHidden(this.draftModelOptions, !wantHidden);
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleRefreshModelCatalog(): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      return;
    }
    try {
      await store.refreshModelOptions();
      if (this.selectedThreadProjectId.length > 0) {
        const threadOpts: ModelOption[] = await store.modelOptions(this.selectedThreadProjectId);
        this.threadModelOptions = toModelOptionItems(threadOpts);
      } else {
        const allOpts: ModelOption[] = await store.modelOptions();
        this.threadModelOptions = toModelOptionItems(allOpts);
      }
      if (this.draftProjectId.length > 0) {
        const draftOpts: ModelOption[] = await store.modelOptions(this.draftProjectId);
        this.draftModelOptions = toModelOptionItems(draftOpts);
      } else {
        const allOpts: ModelOption[] = await store.modelOptions();
        this.draftModelOptions = toModelOptionItems(allOpts);
      }
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleThreadUpdateRuntimeMode(mode: string): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || this.selectedThreadId.length === 0) {
      return;
    }
    this.threadRuntimeMode = mode;
    try {
      await store.setThreadRuntimeMode(this.selectedThreadId, mode);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  /**
   * iOS wantedOlderSettledPages: each environment in scope pages on its own; the next page goes to
   * the environments whose frontier is the shelf's (the newest cut), so rows merge in settle order.
   */
  private async handleLoadMoreThreads(environmentKey: string): Promise<void> {
    const activeId: string = this.activeEnv?.environmentId ?? '';
    const candidates: ThreadStore[] = [];
    const ids: string[] = [];
    const consider = (id: string, store: ThreadStore | null): void => {
      if (store === null || !store.hasMoreThreads()) {
        return;
      }
      if (environmentKey.length > 0 && id !== environmentKey) {
        return;
      }
      candidates.push(store);
      ids.push(id);
    };
    consider(activeId, this.threadStore);
    this.peerShells.forEach((peer: PeerShell, id: string): void => {
      if (id !== activeId) {
        consider(id, peer.store);
      }
    });
    let frontier: string = '';
    for (let i: number = 0; i < candidates.length; i++) {
      const at: string = candidates[i].olderSettledFrontier();
      if (at > frontier) {
        frontier = at;
      }
    }
    const loads: Promise<void>[] = [];
    for (let i: number = 0; i < candidates.length; i++) {
      if (candidates[i].olderSettledFrontier() === frontier) {
        loads.push(candidates[i].loadMoreThreads());
      }
    }
    try {
      await Promise.all(loads);
      if (this.threadStore !== null) {
        this.syncThreadsFromStore(this.threadStore);
      }
      this.peerStateEpoch += 1;
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleCreateThread(): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      this.errorMessage = 'Not connected to the server, cannot create a thread';
      return;
    }
    if (this.creatingThread) {
      return;
    }
    this.errorMessage = '';
    this.creatingThread = true;
    try {
      // The catalog drives both the model control and the project's model default;
      // refresh on entry so a provider added on the desktop shows up here.
      try {
        await store.refreshModelOptions();
      } catch (_catalogError) {
        // A missing catalog must not block the draft; the dialog then offers no model.
      }
      const projectId: string | null = store.preferredProjectId();
      if (projectId === null) {
        if (!store.isShellSynchronized() && store.projects().length === 0) {
          this.errorMessage = 'The thread list is still syncing. Try "New thread" again shortly.';
          return;
        }
        this.projectPickerVisible = true;
        return;
      }
      await this.openDraftForProject(projectId);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    } finally {
      this.creatingThread = false;
    }
  }

  private onTriagePickerChanged(): void {
    this.triagePickerEpoch += 1;
  }

  private triagePickerAvailable(): boolean {
    return this.phase === 'connected' && this.threadStore?.supportsTriage() === true &&
      (!this.draftVisible || (this.draftCurrentText.trim().length === 0 && this.draftAttachments.length === 0 &&
        !this.draftSubmitting && this.triageDraftEnvironmentId.length === 0));
  }

  private triageReviewKey(): string {
    const env: PairedEnvironment | null = this.activeEnv;
    return env !== null ? JSON.stringify([env.environmentId, this.connectionEpoch, this.triagePickerEpoch,
      this.threadSelectionGeneration]) : '';
  }

  private currentTriageLease(): TriageLease | null {
    const env: PairedEnvironment | null = this.activeEnv;
    if (env === null || !this.appForeground || !this.triagePickerAvailable() || !this.projectPickerVisible ||
      this.workspacePage.length > 0 || this.showConnectView) return null;
    return { environmentId: env.environmentId, connectionEpoch: this.connectionEpoch,
      pickerEpoch: this.triagePickerEpoch, selectionEpoch: this.threadSelectionGeneration };
  }

  private async handlePrepareTriage(pickerMounted: () => boolean): Promise<void> {
    const env: PairedEnvironment | null = this.activeEnv;
    const store: ThreadStore | null = this.threadStore;
    const socket: T3WebSocket | null = this.webSocket;
    const http: T3HttpClient | null = this.httpClient;
    const lease: TriageLease | null = this.currentTriageLease();
    if (this.triagePreparing || env === null || store === null || socket === null || http === null ||
      lease === null || !pickerMounted()) throw new Error('The selected Desktop is no longer available.');
    const current = (): boolean => pickerMounted() && env === this.activeEnv && store === this.threadStore &&
      socket === this.webSocket && sameTriageLease(lease, this.currentTriageLease());
    this.triagePreparing = true;
    try {
      const api: EnvironmentApi = new EnvironmentApi(http, env);
      const session: TriageSessionWire = (await api.triageSessionState()) as TriageSessionWire;
      if (!current() || !canPrepareTriage(session, store.supportsTriage())) {
        throw new Error('Triage requires this Desktop’s permission to operate threads.');
      }
      const prepared: TriagePreparedDraft | null = await prepareTriageDraft(
        (): Promise<string> => store.ensureScratchProject(),
        async (projectId: string): Promise<boolean> => {
          // Do not accept the placeholder inserted by ensureScratchProject.
          for (let attempt: number = 0; attempt < 40 && current(); attempt++) {
            const project: ProjectSummary | null = store.projectById(projectId);
            if (project !== null && project.workspaceRoot.trim().length > 0) return true;
            await new Promise<void>((resolve: () => void): void => { setTimeout(resolve, 250); });
          }
          return false;
        },
        (tag: string, payload: object): Promise<object> => socket.client.request(tag, payload), current);
      if (prepared === null || !current()) throw new Error('The Desktop did not confirm a triage draft.');
      await this.openDraftForProject(prepared.projectId, false, current, prepared.prompt, env.environmentId);
    } finally {
      this.triagePreparing = false;
    }
  }

  /** Opens the draft composer with the project's model default already chosen. */
  /** Workspace/branch reads for the draft go to the draft's environment, not always the active one. */
  private draftRpcClient(): RpcClient | null {
    if (this.draftOnPeerEnvironment()) {
      const peer: PeerShell | undefined = this.peerShells.get(this.currentDraftEnvironmentId() ?? '');
      return peer !== undefined ? peer.socket.client : null;
    }
    return this.phase === 'connected' ? (this.webSocket?.client ?? null) : null;
  }

  /** The store of the environment the open draft starts its thread on (iOS draft project.environmentId). */
  private draftStore(): ThreadStore | null {
    const id: string = this.currentDraftEnvironmentId() ?? '';
    const activeId: string = this.activeEnv?.environmentId ?? '';
    if (id.length === 0 || id === activeId) {
      return this.threadStore;
    }
    const peer: PeerShell | undefined = this.peerShells.get(id);
    return peer !== undefined ? peer.store : null;
  }

  private draftOnPeerEnvironment(): boolean {
    const id: string = this.currentDraftEnvironmentId() ?? '';
    return id.length > 0 && id !== (this.activeEnv?.environmentId ?? '');
  }

  private async openDraftForProject(projectId: string, preserveDraft: boolean = false,
    stillCurrent: (() => boolean) | null = null, initialText: string = '', triageOwner: string = '', draftId: string = ''): Promise<void> {
    const store: ThreadStore | null = preserveDraft && this.draftOnPeerEnvironment() ? this.draftStore() : this.threadStore;
    if (store === null) {
      throw new Error('The thread store is not ready');
    }
    // Opening an ordinary draft (or changing its project) supersedes an in-flight submit.
    if (stillCurrent === null) this.invalidateDraftSubmission();
    let options: ModelOption[] = [];
    try {
      options = await store.modelOptions(projectId);
    } catch (_catalogError) {
      options = [];
    }
    const project: ProjectSummary | null = store.projectById(projectId);
    if (stillCurrent !== null) {
      if (!stillCurrent() || store !== this.threadStore || project === null ||
        project.workspaceRoot.trim().length === 0 || this.unsentDraftsStore === null) {
        throw new Error('The triage draft could not be opened on its original Desktop.');
      }
      this.invalidateDraftSubmission();
    }
    this.draftModelOptions = toModelOptionItems(options);
    if (store === this.threadStore) {
      this.syncCatalogFromStore(store);
    } else {
      this.draftSlashItems = this.mapSlashRows(store.slashMenuItems());
    }
    const projectChanged: boolean = this.draftProjectId !== projectId;
    this.draftProjectId = projectId;
    this.draftProjectTitle = project !== null ? project.title : '';
    this.draftProjectRoot = project !== null ? project.workspaceRoot : '';
    if (!preserveDraft || projectChanged) {
      this.draftInitialWorkspace = null;
    }
    if (!preserveDraft) {
      this.activeUnsentDraftId = draftId.length > 0 ? draftId : randomUuidV4();
      this.draftEnvironmentId = this.activeEnv?.environmentId ?? '';
      this.triageDraftEnvironmentId = triageOwner;
      this.draftInitialText = initialText;
      this.draftCurrentText = initialText;
      this.draftAttachments = [];
      if (triageOwner.length > 0) this.handleDraftTextChanged(initialText);
    } else if (this.draftCurrentText.trim().length > 0 && this.unsentDraftsStore !== null) {
      if (this.activeUnsentDraftId.length === 0) {
        this.activeUnsentDraftId = randomUuidV4();
      }
      this.unsentDraftsStore.saveTaskDraft(
        this.buildUnsentTaskDraft(this.activeUnsentDraftId, this.draftCurrentText),
      );
      this.unsentTaskDrafts = this.unsentDraftsStore.listTaskDrafts();
    }
    const resolved: ModelSelection | null = store.resolveNewTaskModelSelection(projectId, options);
    this.applyDraftModel(resolved);
    this.draftRuntimeMode = store.launchRuntimeMode();
    this.draftVisible = true;
    this.projectPickerVisible = false;
  }

  private buildUnsentTaskDraft(id: string, text: string): UnsentTaskDraft {
    const workspace: DraftWorkspaceSelection | null = this.draftInitialWorkspace;
    return {
      id: id,
      projectId: this.draftProjectId,
      projectTitle: this.draftProjectTitle,
      projectRoot: this.draftProjectRoot,
      text: text,
      updatedAtMs: Date.now(),
      triageEnvironmentId: this.triageDraftEnvironmentId.length > 0 ? this.triageDraftEnvironmentId : undefined,
      environmentId: this.currentDraftEnvironmentId(),
      workspaceMode: workspace !== null ? workspace.mode : 'local',
      workspaceBranch: workspace !== null ? workspace.branch : '',
      workspaceWorktreePath: workspace !== null ? workspace.worktreePath : '',
      workspaceStartFromOrigin: workspace !== null ? workspace.startFromOrigin : false,
    };
  }

  private visibleTaskDrafts(environmentId: string): UnsentTaskDraft[] {
    const epoch: number = this.peerStateEpoch;
    void epoch;
    // iOS pending-new-tasks-model lists a draft only once its project (and environment) resolves.
    return this.unsentTaskDrafts.filter((draft: UnsentTaskDraft): boolean =>
      (draft.triageEnvironmentId ?? '').length === 0 || draft.triageEnvironmentId === environmentId)
      .map((draft: UnsentTaskDraft): UnsentTaskDraft => (draft.environmentId ?? '').length > 0 ? draft :
        withDraftEnvironment(draft, this.resolveDraftEnvironmentId(draft)))
      .filter((draft: UnsentTaskDraft): boolean => (draft.environmentId ?? '').length > 0);
  }

  /** Older settled counts per environment and project, for the filter-scoped Settled (N). */
  private olderSettledScopesKey(): string {
    const epoch: number = this.peerStateEpoch + this.shellOlderSettledCount;
    void epoch;
    const lines: string[] = [];
    const add = (environmentId: string, store: ThreadStore | null): void => {
      if (environmentId.length === 0 || store === null) {
        return;
      }
      store.olderSettledCountsByProject().forEach((count: number, projectId: string): void => {
        if (count > 0) {
          lines.push(environmentId + '\t' + projectId + '\t' + count);
        }
      });
    };
    const activeId: string = this.activeEnv?.environmentId ?? '';
    // A dropped socket parks its store; the held counts stay on screen until the resume lands.
    add(activeId, this.threadStore ?? this.parkedStore);
    this.peerShells.forEach((peer: PeerShell, id: string): void => {
      if (id !== activeId) {
        add(id, peer.store);
      }
    });
    this.peerParked.forEach((parked: ThreadStore, id: string): void => {
      if (id !== activeId && !this.peerShells.has(id)) {
        add(id, parked);
      }
    });
    return lines.join('\n');
  }

  private currentDraftEnvironmentId(): string | undefined {
    const id: string = draftLaunchEnvironmentId(this.draftEnvironmentId, this.activeEnv?.environmentId ?? '');
    return id.length > 0 ? id : undefined;
  }

  /**
   * Drafts saved before environmentId: the environment whose project list has the draft's project.
   * iOS drafts always carry project.environmentId; one this client cannot place stays unfiltered.
   */
  private resolveDraftEnvironmentId(draft: UnsentTaskDraft): string {
    const owner: string = draft.triageEnvironmentId ?? '';
    if (owner.length > 0) {
      return owner;
    }
    if (draft.projectId.length === 0) {
      return '';
    }
    const activeId: string = this.activeEnv?.environmentId ?? '';
    // A dropped socket parks its store; the draft keeps its environment through the resume.
    const activeStore: ThreadStore | null =
      this.threadStore ?? (this.heldStoreEnvId === activeId ? this.parkedStore : null);
    if (activeId.length > 0 && activeStore !== null && activeStore.projectById(draft.projectId) !== null) {
      return activeId;
    }
    let found: string = '';
    this.peerShells.forEach((peer: PeerShell, id: string): void => {
      if (found.length === 0 && peer.store.projectById(draft.projectId) !== null) {
        found = id;
      }
    });
    return found;
  }

  /** iOS connectionRetryLabel for the thread header; empty when the connection is not retrying. */
  private threadConnectionRetryLabel(): string {
    const env: PairedEnvironment | null = this.activeEnv;
    if (env === null || !this.isEnvironmentEnabled(env.environmentId)) {
      return '';
    }
    if (this.phase !== 'connecting' && this.phase !== 'disconnected') {
      return '';
    }
    return this.connectionErrorText.length > 0 && this.connectionErrorEnvId === env.environmentId
      ? 'Retrying connection…' : 'Reconnecting…';
  }

  private environmentMachineKindsKey(): string {
    const rows: EnvironmentRowState[] = this.environmentRowStates();
    const lines: string[] = [];
    for (let i: number = 0; i < rows.length; i++) {
      lines.push(rows[i].environmentId + '=' + rows[i].machineKind);
    }
    return lines.join('\n');
  }

  private async handleResumeUnsentDraft(draft: UnsentTaskDraft): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    const owner: string = draft.triageEnvironmentId ?? '';
    if (owner.length > 0) {
      if (this.phase === 'connected' && triageDraftAllowed(owner, this.activeEnv?.environmentId ?? '',
        (store?.projectById(draft.projectId)?.workspaceRoot.trim().length ?? 0) > 0)) {
        const epoch: number = this.connectionEpoch;
        const selection: number = this.threadSelectionGeneration;
        const version: number = this.draftSubmitVersion;
        // Ordinary draft resume is eager; a triage draft only commits after the same owner checks.
        try {
          await this.openDraftForProject(draft.projectId, false,
            (): boolean => this.connectionEpoch === epoch && this.threadSelectionGeneration === selection &&
              version === this.draftSubmitVersion && this.phase === 'connected' && this.threadStore === store &&
              this.activeEnv?.environmentId === owner && this.workspacePage.length === 0 && !this.draftVisible,
            draft.text, owner, draft.id);
        } catch (_stale) {
        }
      }
      return;
    }
    this.triageDraftEnvironmentId = '';
    this.invalidateDraftSubmission();
    this.errorMessage = '';
    this.draftProjectId = draft.projectId;
    this.draftProjectTitle = draft.projectTitle;
    this.draftProjectRoot = draft.projectRoot;
    this.activeUnsentDraftId = draft.id;
    this.draftEnvironmentId = (draft.environmentId ?? '').length > 0 ? (draft.environmentId ?? '') : this.resolveDraftEnvironmentId(draft);
    this.draftInitialText = draft.text;
    this.draftCurrentText = draft.text;
    this.draftAttachments = [];
    this.draftInitialWorkspace = draftWorkspaceSelectionFromDraft(draft);
    let options: ModelOption[] = [];
    if (store !== null && draft.projectId.length > 0) {
      try {
        options = await store.modelOptions(draft.projectId);
      } catch (_catalogError) {
        options = [];
      }
      this.draftModelOptions = toModelOptionItems(options);
    this.syncCatalogFromStore(store);
      const resolved: ModelSelection | null =
        store.resolveNewTaskModelSelection(draft.projectId, options);
      this.applyDraftModel(resolved);
      this.draftRuntimeMode = store.launchRuntimeMode();
    }
    this.draftVisible = true;
    this.projectPickerVisible = false;
  }

  private handleDraftTextChanged(text: string): void {
    this.draftCurrentText = text;
    const draftsStore: UnsentDraftsStore | null = this.unsentDraftsStore;
    if (draftsStore === null) {
      return;
    }
    if (text.trim().length === 0) {
      if (this.activeUnsentDraftId.length > 0) {
        draftsStore.removeTaskDraft(this.activeUnsentDraftId);
        this.unsentTaskDrafts = draftsStore.listTaskDrafts();
      }
      return;
    }
    if (this.activeUnsentDraftId.length === 0) {
      this.invalidateDraftSubmission();
      this.activeUnsentDraftId = randomUuidV4();
    }
    draftsStore.saveTaskDraft(this.buildUnsentTaskDraft(this.activeUnsentDraftId, text));
    this.unsentTaskDrafts = draftsStore.listTaskDrafts();
  }

  private handleDraftWorkspaceSelectionChanged(selection: DraftWorkspaceSelection): void {
    this.draftInitialWorkspace = selection;
    if (this.draftCurrentText.trim().length > 0 && this.unsentDraftsStore !== null) {
      if (this.activeUnsentDraftId.length === 0) {
        this.invalidateDraftSubmission();
        this.activeUnsentDraftId = randomUuidV4();
      }
      this.unsentDraftsStore.saveTaskDraft(
        this.buildUnsentTaskDraft(this.activeUnsentDraftId, this.draftCurrentText),
      );
      this.unsentTaskDrafts = this.unsentDraftsStore.listTaskDrafts();
    }
  }

  private handleDiscardUnsentDraft(draftId: string): void {
    if (this.unsentDraftsStore === null) {
      return;
    }
    this.unsentDraftsStore.removeTaskDraft(draftId);
    this.unsentTaskDrafts = this.unsentDraftsStore.listTaskDrafts();
    if (this.activeUnsentDraftId === draftId) {
      this.activeUnsentDraftId = '';
      this.draftInitialWorkspace = null;
      this.invalidateDraftSubmission();
    }
  }

  private dismissDraft(): void {
    this.handleDraftTextChanged(this.draftCurrentText);
    this.draftVisible = false;
    this.invalidateDraftSubmission();
  }

  /** Invalidate any draft submit that is still waiting on the server. */
  private invalidateDraftSubmission(): void {
    this.draftSubmitVersion += 1;
    this.draftSubmitting = false;
  }

  private applyDraftModel(selection: ModelSelection | null): void {
    if (selection === null) {
      this.draftModelInstanceId = '';
      this.draftModelName = '';
      this.draftModelLabel = '';
      this.draftModelProvider = '';
      this.draftModelOptionsSelection = undefined;
      return;
    }
    const key: string = `${selection.instanceId}:${selection.model}`;
    this.draftModelInstanceId = selection.instanceId;
    this.draftModelName = selection.model;
    this.draftModelOptionsSelection =
      selection.options !== undefined && selection.options.length > 0
        ? selection.options.slice()
        : undefined;
    let label: string = selection.model;
    let provider: string = '';
    for (let i: number = 0; i < this.draftModelOptions.length; i++) {
      const option: ModelOptionItem = this.draftModelOptions[i];
      if (option.key === key) {
        label = option.label;
        provider = option.providerLabel;
        break;
      }
    }
    this.draftModelLabel = label;
    this.draftModelProvider = provider;
  }

  private handleSelectDraftModel(selection: ModelSelectionPayload): void {
    this.applyDraftModel({
      instanceId: selection.instanceId,
      model: selection.model,
      options: selection.options !== undefined && selection.options.length > 0 ? selection.options.slice() : undefined,
    });
  }

  private handleDraftRuntimeMode(mode: string): void {
    this.draftRuntimeMode = mode;
  }



  private async persistEnvironmentLabel(label: string): Promise<void> {
    const env: PairedEnvironment | null = this.activeEnv;
    const auth = this.pairingAuth;
    if (env === null || auth === null || label.trim().length === 0) {
      return;
    }
    if (looksLikeHostPort(label)) {
      return;
    }
    try {
      const creds = await auth.listSavedCredentials();
      for (let i: number = 0; i < creds.length; i++) {
        const c = creds[i];
        if (c.environmentId !== env.environmentId) {
          continue;
        }
        const existing: string = c.label !== undefined ? c.label.trim() : '';
        if (existing === label.trim()) {
          return;
        }
        c.label = label.trim();
        const store = this.credentialStore;
        if (store === null) {
          return;
        }
        await store.save(c);
        await this.refreshSavedEnvironments();
        return;
      }
    } catch (_caught) {
    }
  }

  private async refreshThreadSlashCatalog(): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    const threadId: string = this.selectedThreadId;
    const generation: number = this.threadSelectionGeneration;
    const owner: PairedEnvironment | null = this.activeEnv;
    const provider = this.threadModelSelection ?? this.threadReportedModelSelection;
    const instanceId: string = provider !== null ? provider.instanceId.trim() : '';
    const cwd: string = this.selectedThreadWorktreePath || this.selectedThreadProjectRoot;
    if (store === null || owner === null || this.phase !== 'connected' || threadId.length === 0 ||
      instanceId.length === 0 || cwd.length === 0) {
      return;
    }
    const key: string = JSON.stringify([owner.environmentId, generation, threadId, instanceId, cwd]);
    const now: number = Date.now();
    if (key === this.threadSlashRefreshKey && now - this.threadSlashRefreshAt < 30000) {
      return;
    }
    this.threadSlashRefreshKey = key;
    this.threadSlashRefreshAt = now;
    try {
      const rows = await store.refreshThreadSlashMenu(instanceId, cwd);
      const currentProvider = this.threadModelSelection ?? this.threadReportedModelSelection;
      if (rows !== null && store === this.threadStore && owner === this.activeEnv &&
        generation === this.threadSelectionGeneration && threadId === this.selectedThreadId &&
        this.phase === 'connected' && currentProvider !== null && currentProvider.instanceId.trim() === instanceId &&
        cwd === (this.selectedThreadWorktreePath || this.selectedThreadProjectRoot)) {
        this.threadSlashItems = this.mapSlashRows(rows);
      }
    } catch (_caught) {
      // Older/read-restricted hosts keep only their existing same-provider config rows.
    }
  }

  private syncThreadSlashCatalog(store: ThreadStore): void {
    const provider = this.threadModelSelection ?? this.threadReportedModelSelection;
    const instanceId: string = provider !== null ? provider.instanceId.trim() : '';
    const cwd: string = this.selectedThreadWorktreePath || this.selectedThreadProjectRoot;
    const rows = store.slashMenuItems(instanceId, cwd);
    this.threadSlashItems = this.mapSlashRows(rows.filter((row) => instanceId.length > 0 || row.providerInstanceId.length === 0));
  }

  private syncCatalogFromStore(store: ThreadStore): void {
    const label: string = store.environmentLabel().trim();
    if (label.length > 0) {
      this.serverEnvironmentLabel = label;
      void this.persistEnvironmentLabel(label);
    }
    this.draftSlashItems = this.mapSlashRows(store.slashMenuItems());
  }

  private mapSlashRows(items: ProviderSlashMenuItem[]): ComposerSlashItem[] {
    const mapped: ComposerSlashItem[] = [];
    for (let i: number = 0; i < items.length; i++) {
      const row = items[i];
      mapped.push({ id: row.id, kind: row.kind, name: row.name, label: row.label, description: row.description });
    }
    return mapped;
  }

  /** The environment chip names the host the draft will start on. */
  /** JSON map environmentId -> snoozePresets from each environment's server settings (iOS per-environment presets). */
  private snoozePresetSettingsJson(): string {
    const epoch: number = this.peerStateEpoch;
    void epoch;
    const all: Record<string, object> = {};
    const activeId: string = this.activeEnv?.environmentId ?? '';
    const activePresets = this.threadStore !== null ? this.threadStore.snoozePresets() : undefined;
    if (activeId.length > 0 && activePresets !== undefined) {
      all[activeId] = activePresets;
    }
    this.peerShells.forEach((peer: PeerShell, envId: string): void => {
      const presets = peer.store.snoozePresets();
      if (presets !== undefined) {
        all[envId] = presets;
      }
    });
    return JSON.stringify(all);
  }

  private savedEnvironmentLabel(environmentId: string): string {
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      if (this.savedEnvironments[i].environmentId === environmentId) {
        const saved: string = this.savedEnvironments[i].label.trim();
        if (saved.length > 0) {
          return saved;
        }
      }
    }
    return environmentId.substring(0, 8);
  }

  /** The chip names the environment the draft will start on, which the Environment picker can change. */
  private draftEnvironmentLabel(): string {
    if (!this.draftOnPeerEnvironment()) {
      return this.environmentLabel();
    }
    const id: string = this.currentDraftEnvironmentId() ?? '';
    const peer: PeerShell | undefined = this.peerShells.get(id);
    const serverLabel: string = peer !== undefined ? peer.store.environmentLabel().trim() : '';
    if (serverLabel.length > 0 && !looksLikeHostPort(serverLabel)) {
      return serverLabel;
    }
    return this.savedEnvironmentLabel(id);
  }

  /** Enabled saved environments, pinned first (iOS NewTaskEnvironmentPickerRouteScreen pinned/other split). */
  private folderNameOf(root: string): string {
    const parts: string[] = root.replace(/\/+$/, '').split('/');
    return parts.length > 0 ? parts[parts.length - 1] : '';
  }

  private environmentHostsDraftProject(environmentId: string, connected: boolean): boolean {
    const base: string = this.folderNameOf(this.draftProjectRoot);
    const title: string = this.draftProjectTitle;
    if (this.draftProjectId.length === 0) {
      return connected;
    }
    if (base.length === 0 && title.length === 0) {
      return true;
    }
    const store: ThreadStore | null = this.peerShells.get(environmentId)?.store ?? null;
    if (store === null) {
      return false;
    }
    const projects: ProjectSummary[] = store.projects();
    for (let i: number = 0; i < projects.length; i++) {
      const project: ProjectSummary = projects[i];
      if (base.length > 0 && this.folderNameOf(project.workspaceRoot) === base) {
        return true;
      }
      if (title.length > 0 && project.title === title) {
        return true;
      }
    }
    return false;
  }

  private draftEnvironmentOptions(): DraftEnvironmentOption[] {
    const epoch: number = this.peerStateEpoch;
    void epoch;
    const activeId: string = this.activeEnv?.environmentId ?? '';
    const pinned: DraftEnvironmentOption[] = [];
    const other: DraftEnvironmentOption[] = [];
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      const row: SavedEnvironmentSummary = this.savedEnvironments[i];
      if (!this.isEnvironmentEnabled(row.environmentId)) {
        continue;
      }
      const isActive: boolean = row.environmentId === activeId;
      const connected: boolean = isActive ? this.phase === 'connected' : this.peerShells.has(row.environmentId);
      // iOS environments (new-task-flow-provider.tsx:898-912): only environments that host the draft's
      // repository/workspace are offered; a scratch draft offers connected environments.
      if (!isActive && row.environmentId !== this.currentDraftEnvironmentId() &&
        !this.environmentHostsDraftProject(row.environmentId, connected)) {
        continue;
      }
      const option: DraftEnvironmentOption = {
        environmentId: row.environmentId,
        label: row.environmentId === activeId ? this.environmentLabel() : this.savedEnvironmentLabel(row.environmentId),
        pinned: this.isEnvironmentPinned(row.environmentId),
        connected: connected,
        statusText: connected ? 'Connected' : 'Offline',
      };
      if (option.pinned) {
        pinned.push(option);
      } else {
        other.push(option);
      }
    }
    return pinned.concat(other);
  }

  /**
   * iOS selectEnvironment (new-task-flow-provider.tsx:625-641): move the draft to the chosen environment's
   * matching project (same workspace folder name, else same title, else its first project).
   */
  private async handleChooseDraftEnvironment(environmentId: string): Promise<void> {
    this.environmentPickerVisible = false;
    const currentId: string = this.currentDraftEnvironmentId() ?? '';
    if (environmentId === currentId) {
      return;
    }
    const target: ThreadStore | null = environmentId === (this.activeEnv?.environmentId ?? '')
      ? this.threadStore
      : (this.peerShells.get(environmentId)?.store ?? null);
    if (target === null) {
      this.errorMessage = 'That environment is not connected.';
      return;
    }
    const projects: ProjectSummary[] = target.projects().filter((project: ProjectSummary): boolean =>
      project.workspaceRoot.length > 0);
    if (projects.length === 0) {
      this.errorMessage = 'That environment has no project to start a thread in.';
      return;
    }
    const match: ProjectSummary | null = matchProjectOnEnvironment(projects, this.draftProjectRoot,
      this.draftProjectTitle) as ProjectSummary | null;
    const chosen: ProjectSummary = match !== null ? match : projects[0];
    this.draftEnvironmentId = environmentId;
    this.errorMessage = '';
    try {
      await this.openDraftForProject(chosen.id, true);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private environmentLabel(): string {
    const env: PairedEnvironment | null = this.activeEnv;
    if (env === null) {
      return 'This device';
    }
    // Prefer server-reported friendly name, then saved credential label, then host:port.
    const serverLabel: string = this.serverEnvironmentLabel.trim();
    if (serverLabel.length > 0 && !looksLikeHostPort(serverLabel)) {
      return serverLabel;
    }
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      const row = this.savedEnvironments[i];
      if (row.environmentId === env.environmentId) {
        const saved: string = row.label.trim();
        if (saved.length > 0 && !looksLikeHostPort(saved)) {
          return saved;
        }
        break;
      }
    }
    if (serverLabel.length > 0) {
      return serverLabel;
    }
    const url: string = env.httpBaseUrl;
    const withoutScheme: string = url.replace(/^https?:\/\//, '');
    const slash: number = withoutScheme.indexOf('/');
    return slash > 0 ? withoutScheme.substring(0, slash) : withoutScheme;
  }

  private draftSelectionPayload(): ModelSelectionPayload | null {
    if (this.draftModelInstanceId.length === 0 || this.draftModelName.length === 0) {
      return null;
    }
    return {
      instanceId: this.draftModelInstanceId,
      model: this.draftModelName,
      options: this.draftModelOptionsSelection,
    };
  }

  private observeProjectClone(
    projectId: string, onUpdate: (update: ProjectCloneUpdate) => void,
  ): () => void {
    const store: ThreadStore | null = this.threadStore;
    const owner: string = this.activeEnv?.environmentId ?? '';
    if (store === null || this.phase !== 'connected' || owner.length === 0) {
      onUpdate({ phase: 'unavailable', percent: -1 });
      return (): void => {};
    }
    return store.observeProjectClone(projectId, (update: ProjectCloneUpdate): void => {
      if (this.threadStore === store && this.activeEnv?.environmentId === owner) onUpdate(update);
    });
  }

  private async handleAddProjectSource(input: ProjectSourceInput): Promise<ProjectSourceResult> {
    const store: ThreadStore | null = this.threadStore;
    const owner: string = this.activeEnv?.environmentId ?? '';
    if (store === null || this.phase !== 'connected' || owner.length === 0) {
      throw new Error('Connect to the Desktop that owns the destination folder.');
    }
    const result: ProjectSourceResult = await store.addProjectSource(input);
    if (this.threadStore !== store || this.activeEnv?.environmentId !== owner) {
      throw new Error('The Desktop changed. Check the original Desktop before retrying.');
    }
    return result;
  }

  private async handleSelectProject(project: ProjectSummary): Promise<void> {
    this.errorMessage = '';
    try {
      await this.openDraftForProject(project.id, this.draftVisible);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleSelectNoProject(): Promise<void> {
    const store: ThreadStore | null = this.draftStore();
    if (store === null) {
      this.errorMessage = 'Not connected to the server, cannot create a thread';
      return;
    }
    this.errorMessage = '';
    try {
      const scratchProjectId: string = await store.ensureScratchProject();
      await this.openDraftForProject(scratchProjectId, this.draftVisible);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  /** The picker lists every project, including the scratch one once it exists. */
  private projectPickerProjects(): ProjectSummary[] {
    const store: ThreadStore | null = this.draftStore();
    if (store === null) {
      return [];
    }
    const all: ProjectSummary[] = store.projects();
    const out: ProjectSummary[] = [];
    for (let i: number = 0; i < all.length; i++) {
      if (all[i].workspaceRoot.length > 0) {
        out.push(all[i]);
      }
    }
    return out;
  }

  private async handleSubmitDraft(
    text: string,
    workspace: DraftLaunchWorkspace | null = null,
  ): Promise<void> {
    if (this.draftSubmitting) {
      return;
    }
    const store: ThreadStore | null = this.draftStore();
    if (store === null) {
      throw new Error('The thread store is not ready');
    }
    if (this.triageDraftEnvironmentId.length > 0 && !triageDraftAllowed(this.triageDraftEnvironmentId,
      this.activeEnv?.environmentId ?? '', this.phase === 'connected' &&
      (store.projectById(this.draftProjectId)?.workspaceRoot.trim().length ?? 0) > 0)) {
      throw new Error('Open this triage draft on its original Desktop.');
    }
    if (this.draftModelInstanceId.length === 0 || this.draftModelName.length === 0) {
      throw new Error('Select a model');
    }
    if (this.draftProjectId.length === 0) {
      throw new Error('Select a project');
    }
    const selection: ModelSelection = {
      instanceId: this.draftModelInstanceId,
      model: this.draftModelName,
      options: this.draftModelOptionsSelection,
    };
    const requestVersion: number = ++this.draftSubmitVersion;
    const draftId: string = this.activeUnsentDraftId;
    const draftProjectId: string = this.draftProjectId;
    const attachments: UploadedChatAttachment[] = this.draftAttachments.slice();
    this.draftSubmitting = true;
    try {
      const launchInput: LaunchThreadInput = {
        projectId: draftProjectId,
        modelSelection: selection,
        text: text,
        runtimeMode: this.draftRuntimeMode,
        attachments: toChatAttachmentPayloads(attachments),
      };
      if (workspace !== null) {
        launchInput.workspaceMode = workspace.mode;
        launchInput.branch = workspace.branch;
        launchInput.worktreePath = workspace.worktreePath;
        launchInput.startFromOrigin = workspace.startFromOrigin;
      }
      const createdId: string = await store.launchThreadWithInitialMessage(launchInput);
      const sameDraftNow: boolean = this.activeUnsentDraftId === draftId;
      const stillSameDraft: boolean = isSameDraftSubmission(
        draftId,
        requestVersion,
        this.activeUnsentDraftId,
        this.draftSubmitVersion,
      );
      if (
        draftId.length > 0 && this.unsentDraftsStore !== null &&
        (!sameDraftNow || this.draftCurrentText === text)
      ) {
        // Keep a newer body saved under the same draft id while this launch was
        // pending; only the record that actually started the launch is removed.
        this.unsentDraftsStore.removeTaskDraft(draftId);
        this.unsentTaskDrafts = this.unsentDraftsStore.listTaskDrafts();
      }
      if (!stillSameDraft) {
        // The user moved to another draft while this launch was in flight; do not
        // clear or navigate the draft now on screen.
        return;
      }
      this.activeUnsentDraftId = '';
      this.draftInitialText = '';
      this.draftCurrentText = '';
      this.draftAttachments = [];
      this.draftInitialWorkspace = null;
      this.draftVisible = false;
      const launchEnvironmentId: string = this.currentDraftEnvironmentId() ?? '';
      if (launchEnvironmentId.length > 0 && launchEnvironmentId !== (this.activeEnv?.environmentId ?? '')) {
        // The draft was switched to another environment: open the new thread there.
        await this.openThreadInEnvironment(launchEnvironmentId, createdId);
      } else {
        await this.handleSelectThread(createdId);
      }
      // The shell delta for a brand-new thread arrives later; seed the composer now.
      this.threadModelOptions = this.draftModelOptions;
      this.threadModelSelection = toSelectionPayload(selection);
      this.threadRuntimeMode = this.draftRuntimeMode;
    } finally {
      if (this.draftSubmitVersion === requestVersion) {
        this.draftSubmitting = false;
      }
    }
  }

  private async handlePickAttachments(target: string, source: string): Promise<void> {
    const uploadStore: AttachmentUploadStore | null = this.attachmentUploadStore;
    const hostContext: common.Context | undefined = this.getUIContext().getHostContext();
    if (uploadStore === null || hostContext === undefined) {
      this.errorMessage = 'Not connected to the server, cannot upload attachments';
      return;
    }
    const targetThreadId: string = this.selectedThreadId;
    const targetDraftId: string = this.activeUnsentDraftId;
    const targetStore: ThreadStore | null = this.threadStore;
    try {
      const items: UploadedChatAttachment[] = source === 'media'
        ? await uploadStore.pickPhotosAndUpload(hostContext)
        : await uploadStore.pickFilesAndUpload(hostContext);
      if (items.length === 0) {
        return;
      }
      if (target === 'draft') {
        if (!this.draftVisible || this.activeUnsentDraftId !== targetDraftId || this.draftSubmitting) {
          this.discardUploadedAttachments(uploadStore, items);
          return;
        }
        this.draftAttachments = appendUniqueAttachments(this.draftAttachments, items);
      } else {
        if (!isSameThreadTarget(targetThreadId, targetStore, this.selectedThreadId, this.threadStore)) {
          this.discardUploadedAttachments(uploadStore, items);
          return;
        }
        this.threadAttachments = appendUniqueAttachments(this.threadAttachments, items);
      }
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  /** Uploaded files whose composer target vanished are not left orphaned server-side. */
  private discardUploadedAttachments(
    uploadStore: AttachmentUploadStore,
    items: UploadedChatAttachment[],
  ): void {
    for (let i: number = 0; i < items.length; i++) {
      uploadStore.deleteAttachment(items[i].id).catch((): void => {});
    }
  }

  private handleRemoveAttachment(target: string, chip: ComposerContextChipItem): void {
    if (target === 'draft') {
      if (this.draftSubmitting) {
        return;
      }
      this.draftAttachments = this.draftAttachments.filter(
        (item: UploadedChatAttachment): boolean => item.id !== chip.id,
      );
    } else {
      if (this.threadSendInFlight > 0 && this.threadSendThreadId === this.selectedThreadId) {
        return;
      }
      this.threadAttachments = this.threadAttachments.filter(
        (item: UploadedChatAttachment): boolean => item.id !== chip.id,
      );
    }
    this.attachmentUploadStore?.deleteAttachment(chip.id).catch((): void => {});
  }

  private runThreadCommand(action: (store: ThreadStore) => Promise<void>): void {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      this.errorMessage = 'Not connected to the server';
      return;
    }
    action(store).catch((caught: Object): void => {
      this.errorMessage = formatErrorMessage(caught);
    });
  }

  private showUndoBanner(kind: string, threadId: string, message: string): void {
    if (this.undoBannerTimer >= 0) {
      clearTimeout(this.undoBannerTimer);
      this.undoBannerTimer = -1;
    }
    this.undoBannerKind = kind;
    this.undoBannerThreadId = threadId;
    this.undoBannerMessage = message;
    this.undoBannerTimer = setTimeout((): void => {
      this.undoBannerMessage = '';
      this.undoBannerKind = '';
      this.undoBannerThreadId = '';
      this.undoBannerTimer = -1;
    }, 5500);
  }

  private dismissUndoBanner(): void {
    if (this.undoBannerTimer >= 0) {
      clearTimeout(this.undoBannerTimer);
      this.undoBannerTimer = -1;
    }
    this.undoBannerMessage = '';
    this.undoBannerKind = '';
    this.undoBannerThreadId = '';
  }

  private executeUndoBanner(): void {
    const kind: string = this.undoBannerKind;
    const threadId: string = this.undoBannerThreadId;
    this.dismissUndoBanner();
    if (threadId.length === 0) {
      return;
    }
    if (kind === 'archive') {
      this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unarchiveThread(threadId));
    } else if (kind === 'settle') {
      this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unsettleThread(threadId));
    } else if (kind === 'snooze') {
      this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unsnoozeThread(threadId));
    }
  }

  private handleSettleThreadWithUndo(threadId: string): void {
    this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.settleThread(threadId));
    this.showUndoBanner('settle', threadId, 'Thread settled');
  }

  private handleSnoozeThreadWithUndo(threadId: string, isoUntil: string): void {
    this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.snoozeThread(threadId, isoUntil));
    this.showUndoBanner('snooze', threadId, 'Thread snoozed');
  }

  private handleArchiveThreadAction(threadId: string): void {
    this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.archiveThread(threadId));
    this.showUndoBanner('archive', threadId, 'Thread archived');
    if (this.selectedThreadId === threadId) {
      this.threadNavStack = [];
      this.leaveThread();
    }
  }

  private handleDeleteThreadAction(threadId: string): void {
    this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.deleteThread(threadId));
    if (this.selectedThreadId === threadId) {
      this.threadNavStack = [];
      this.leaveThread();
    }
  }

  private async handleForkThreadAction(runId: string): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null || this.selectedThreadId.length === 0) {
      return;
    }
    try {
      const forkedId: string = await store.forkThread(this.selectedThreadId, runId);
      await this.handleSelectThread(forkedId);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private handleThreadDraftTextChange(text: string): void {
    this.setThreadDraftFor(this.selectedThreadId, text);
  }

  /** Persist a draft for the thread that owned the editor, not whichever is open now. */
  private setThreadDraftFor(threadId: string, text: string): void {
    if (this.unsentDraftsStore !== null && threadId.length > 0) {
      this.unsentDraftsStore.setThreadDraft(threadId, text);
    }
  }

  /** The thread's saved draft after a failed send, merged with anything typed since. */
  private restoreThreadDraftAfterFailedSend(threadId: string, text: string): void {
    if (threadId.length === 0) {
      return;
    }
    const existing: string = this.unsentDraftsStore?.getThreadDraft(threadId) ?? '';
    const merged: string = mergeComposerDraftText(existing, text);
    this.setThreadDraftFor(threadId, merged);
    if (this.selectedThreadId === threadId) {
      this.threadInitialDraftText = merged;
    }
  }

  private async handleSendThreadMessage(
    text: string,
    mode?: ComposerFollowUpBehavior,
  ): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      throw new Error('The thread store is not ready');
    }
    const threadId: string = this.selectedThreadId;
    const sentAttachments: UploadedChatAttachment[] = this.threadAttachments.slice();
    const attachments: object[] = toChatAttachmentPayloads(sentAttachments);
    const dispatchMode: SendMessageMode = mode !== undefined ? mode : 'default';

    // /side|/btw: fork a side chat then send the prompt there (iOS composerTrigger).
    const sidePrompt: string | null = attachments.length === 0 ? parseSideChatCommand(text) : null;
    if (sidePrompt !== null) {
      if (store.activeThreadIsSideChatThread()) {
        throw new Error('Side chats cannot start side chats.');
      }
      if (!store.supportsSideChats()) {
        throw new Error("Update this environment's T3 server to use side chats.");
      }
      if (sidePrompt.length === 0) {
        throw new Error('Type the question after /side, then send it.');
      }
      const origin = this.activeEnv;
      const drafts = this.unsentDraftsStore;
      if (origin === null || drafts === null || threadId.length === 0) {
        throw new Error('The original draft cannot be kept safely for a side chat.');
      }
      const ownerKey = this.localSideOwnerKey(origin);
      const retained = mergeComposerDraftText(drafts.getThreadDraft(threadId), text);
      this.rendererSideChatInFlight += 1;
      try {
        // ThreadView cleared the input before calling us. Keep the original native draft
        // until the side chat acknowledges delivery, even if creating it changed the editor.
        drafts.setThreadDraft(threadId, retained);
        if (isSameThreadTarget(threadId, store, this.selectedThreadId, this.threadStore)) {
          this.threadAttachments = [];
          this.threadInitialDraftText = '';
        }
        const sideId: string = await store.forkSideChat(threadId, 'Side chat');
        await this.handleSelectThread(sideId);
        await store.sendMessage(sidePrompt, 'default', []);
        if (this.activeEnv === origin && this.threadStore === store &&
          drafts.getThreadDraft(threadId) === retained) { drafts.setThreadDraft(threadId, ''); }
      } catch (error) {
        // No auto-retry or second fork. A lost response is not permission to clear the draft.
        if (this.activeEnv === origin && this.threadStore === store) {
          drafts.setThreadDraft(threadId, mergeComposerDraftText(drafts.getThreadDraft(threadId), text));
        }
        this.unconfirmedRendererSideOwners.add(ownerKey);
        this.rendererSideNeedsReview = true;
        if (this.activeEnv === origin) {
          this.errorMessage = '侧聊发送尚未确认。原会话草稿已保留，没有自动重发。';
        }
        throw new Error(formatErrorMessage(error as Object));
      } finally {
        this.rendererSideChatInFlight = Math.max(0, this.rendererSideChatInFlight - 1);
      }
      return;
    }

    // /clear alone arms a fresh session instead of sending (iOS composerTrigger).
    if (attachments.length === 0 && isClearComposerCommand(text)) {
      if (!store.supportsFreshContext()) {
        throw new Error("Update this environment's T3 server to use /clear.");
      }
      if (this.selectedThreadTurnCount <= 0 && this.messages.length === 0) {
        throw new Error('Send a message before you clear the session.');
      }
      this.threadFreshSessionPending = true;
      this.setThreadDraftFor(threadId, '');
      if (isSameThreadTarget(threadId, store, this.selectedThreadId, this.threadStore)) {
        this.threadAttachments = [];
        this.threadInitialDraftText = '';
      }
      return;
    }

    const useFreshContext: boolean = this.threadFreshSessionPending === true;
    const wasCurrentThread: boolean = isSameThreadTarget(threadId, store, this.selectedThreadId, this.threadStore);
    if (wasCurrentThread) {
      // iOS clears the composer at dispatch; a text typed while the request is in
      // flight arrives through onDraftTextChange and must not be wiped by the reply.
      this.threadAttachments = [];
      this.threadFreshSessionPending = false;
    }
    this.setThreadDraftFor(threadId, '');
    this.threadSendInFlight += 1;
    this.threadSendThreadId = threadId;
    try {
      await store.sendMessage(text, dispatchMode, attachments, useFreshContext);
      if (wasCurrentThread && isSameThreadTarget(threadId, store, this.selectedThreadId, this.threadStore)) {
        // Only the thread that sent may own the next draft; a switched-to thread's
        // draft and attachments are left untouched.
        this.threadInitialDraftText = this.unsentDraftsStore?.getThreadDraft(threadId) ?? '';
      }
    } catch (caught) {
      this.restoreThreadDraftAfterFailedSend(threadId, text);
      if (isSameThreadTarget(threadId, store, this.selectedThreadId, this.threadStore)) {
        this.threadAttachments = appendUniqueAttachments(this.threadAttachments, sentAttachments);
        this.threadInitialDraftText = this.unsentDraftsStore?.getThreadDraft(threadId) ?? '';
      }
      throw new Error(formatErrorMessage(caught as Object));
    } finally {
      this.threadSendInFlight = Math.max(0, this.threadSendInFlight - 1);
      if (this.threadSendInFlight === 0) {
        this.threadSendThreadId = '';
      }
    }
  }

  private currentFollowUpBehavior(): ComposerFollowUpBehavior {
    return this.followUpBehaviorPref === 'steer' ? 'steer' : 'queue';
  }

  private canOpenThreadWorkspace(): boolean {
    return this.phase === 'connected' && this.filesWorkspaceRoot.length > 0;
  }

  private canBrowseDraftWorkspace(): boolean {
    return this.phase === 'connected' && this.draftProjectRoot.length > 0;
  }

  private openDraftFiles(): void {
    if (!this.canBrowseDraftWorkspace()) {
      return;
    }
    this.draftInitialText = this.draftCurrentText;
    this.filesVisible = true;
  }

  private openReviewView(mode: string): void {
    if (!this.canOpenThreadWorkspace()) {
      return;
    }
    this.diffInitialMode = mode.length > 0 ? mode : 'working-tree';
    this.diffVisible = true;
  }

  private syncTerminalSessionsFromStore(force: boolean = false): void {
    const ptyStore: PtyTerminalStore | null = this.ptyTerminalStore;
    if (ptyStore === null || this.selectedThreadId.length === 0) {
      if (
        this.terminalSessionsSignature.length === 0 &&
        this.selectedThreadTerminalSessions.length === 0 &&
        this.selectedThreadActiveTerminalId.length === 0
      ) {
        return;
      }
      this.terminalSessionsSignature = '';
      this.selectedThreadTerminalSessions = [];
      this.selectedThreadActiveTerminalId = '';
      return;
    }
    if (!force && this.terminalVisible) {
      return;
    }
    const sessions: PtyTerminalSessionInfo[] = ptyStore.listSessions(this.selectedThreadId);
    const activeId: string = ptyStore.activeTerminalId();
    let signature: string = activeId;
    for (let i: number = 0; i < sessions.length; i++) {
      const session: PtyTerminalSessionInfo = sessions[i];
      signature += `|${session.terminalId}:${session.status}:${session.cwd}:${session.label}`;
    }
    if (!force && signature === this.terminalSessionsSignature) {
      return;
    }
    this.terminalSessionsSignature = signature;
    this.selectedThreadTerminalSessions = toTerminalSessionViews(sessions);
    this.selectedThreadActiveTerminalId = activeId;
  }

  private async mcpRpcCall(tag: string, payload: object): Promise<object> {
    const socket: T3WebSocket | null = this.webSocket;
    if (socket === null) {
      throw new Error('Not connected to this environment.');
    }
    return socket.client.request(tag, payload);
  }

  private async resolveHtmlRenderAttachmentUrl(attachmentId: string, fileName: string): Promise<string | null> {
    const attachment: ThreadAttachment = {
      type: 'file',
      id: attachmentId,
      name: fileName,
      mimeType: 'text/html',
      sizeBytes: 0,
    };
    return this.resolveAttachmentUrl(attachment);
  }

  private async resolveAttachmentUrl(attachment: ThreadAttachment): Promise<string | null> {
    const store: FilesStore | null = this.filesStore;
    const baseUrl: string = this.activeEnv?.httpBaseUrl ?? this.serverUrl;
    const envId: string = this.activeEnv?.environmentId ?? '';
    const attachmentId: string = attachment.id.trim();
    if (store === null || baseUrl.length === 0 || attachmentId.length === 0) {
      return null;
    }
    const cacheKey: string = `${envId}|${baseUrl}|${attachmentId}|${attachment.name}|${attachment.mimeType}`;
    const cached: CachedAttachmentUrl | undefined = this.attachmentUrlCache.get(cacheKey);
    if (cached !== undefined && cached.expiresAtMs > Date.now()) {
      return cached.url;
    }
    try {
      const relativeUrl: string = await store.attachmentAssetUrl(
        attachmentId,
        attachment.name,
        attachment.mimeType,
      );
      if (this.filesStore !== store || (this.activeEnv?.environmentId ?? '') !== envId) {
        return null;
      }
      const resolved: string | null = resolveAssetUrl(baseUrl, relativeUrl);
      if (resolved !== null) {
        if (this.attachmentUrlCache.has(cacheKey)) {
          this.attachmentUrlCache.delete(cacheKey);
        } else if (this.attachmentUrlCache.size >= ATTACHMENT_URL_CACHE_MAX_ENTRIES) {
          const oldest: string | undefined = this.attachmentUrlCache.keys().next().value;
          if (oldest !== undefined) {
            this.attachmentUrlCache.delete(oldest);
          }
        }
        this.attachmentUrlCache.set(cacheKey, {
          url: resolved,
          expiresAtMs: Date.now() + ATTACHMENT_URL_CACHE_TTL_MS,
        });
      }
      return resolved;
    } catch (_caught) {
      return null;
    }
  }

  /** iOS ProposedPlanCard save (ProposedPlanCard.tsx:32-58): projects.writeFile under the thread's workspace. */
  private async savePlanToWorkspace(relativePath: string, contents: string): Promise<string> {
    const store: FilesStore | null = this.filesStore;
    const workspaceRoot: string = this.threadStore !== null ? this.threadStore.currentThreadWorkspaceRoot() : '';
    if (store === null || workspaceRoot.length === 0) {
      throw new Error('This thread has no workspace.');
    }
    return store.writeFile(workspaceRoot, relativePath, contents);
  }

  private async resolveMarkdownMediaUrl(target: string, isVideo: boolean): Promise<string | null> {
    const raw: string = target.trim();
    if (raw.length === 0) {
      return null;
    }
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return raw;
    }
    const store: FilesStore | null = this.filesStore;
    const baseUrl: string = this.activeEnv?.httpBaseUrl ?? this.serverUrl;
    const envId: string = this.activeEnv?.environmentId ?? '';
    const threadId: string = this.selectedThreadId.trim();
    if (store === null || baseUrl.length === 0 || threadId.length === 0) {
      return null;
    }
    const cacheKey: string = `md|${envId}|${threadId}|${isVideo ? 'v' : 'i'}|${raw}`;
    const cached: CachedAttachmentUrl | undefined = this.attachmentUrlCache.get(cacheKey);
    if (cached !== undefined && cached.expiresAtMs > Date.now()) {
      return cached.url;
    }
    try {
      const workspaceRoot: string = this.threadStore !== null ? this.threadStore.currentThreadWorkspaceRoot() : '';
      const relativeUrl: string = await store.threadMarkdownMediaAssetUrl(workspaceRoot, raw, threadId);
      if (this.filesStore !== store || (this.activeEnv?.environmentId ?? '') !== envId) {
        return null;
      }
      const resolved: string | null = resolveAssetUrl(baseUrl, relativeUrl);
      if (resolved !== null) {
        this.attachmentUrlCache.set(cacheKey, {
          url: resolved,
          expiresAtMs: Date.now() + ATTACHMENT_URL_CACHE_TTL_MS,
        });
      }
      return resolved;
    } catch (_caught) {
      return null;
    }
  }

  private draftDefaultWorkspaceMode(): string {
    return this.threadStore !== null
      ? this.threadStore.defaultThreadEnvModeForProject(this.draftProjectId)
      : 'local';
  }

  private draftDefaultStartFromOrigin(): boolean {
    return this.threadStore !== null
      ? this.threadStore.newWorktreesStartFromOrigin(this.draftProjectId)
      : true;
  }

  private openTerminalView(itemId: string, terminalId: string = '', scriptCommand: string = ''): void {
    if (!this.canOpenThreadWorkspace()) {
      return;
    }
    this.terminalInitialItemId = itemId;
    this.terminalInitialMode = itemId.length > 0 ? 'commands' : 'shell';
    this.terminalInitialTerminalId = terminalId;
    this.terminalPendingScriptCommand = scriptCommand;
    if (scriptCommand.trim().length > 0) {
      this.terminalPendingScriptNonce += 1;
    }
    this.terminalVisible = true;
  }

  private handleOpenNewTerminal(): void {
    if (!this.canOpenThreadWorkspace() || this.selectedThreadId.length === 0) {
      return;
    }
    const nextId: string = this.ptyTerminalStore !== null
      ? this.ptyTerminalStore.openNewSession(
        this.selectedThreadId,
        this.filesWorkspaceRoot,
        this.selectedThreadWorktreePath,
        undefined,
        undefined,
        this.selectedThreadProjectRoot,
      )
      : '';
    this.syncTerminalSessionsFromStore(true);
    this.openTerminalView('', nextId);
  }

  private handleRunProjectScript(script: ProjectScriptView): void {
    if (
      !this.canOpenThreadWorkspace() ||
      this.selectedThreadId.length === 0 ||
      script.command.trim().length === 0
    ) {
      return;
    }
    let targetId: string = 'term-1';
    const ptyStore: PtyTerminalStore | null = this.ptyTerminalStore;
    if (ptyStore !== null) {
      const existing: PtyTerminalSessionInfo[] = ptyStore.listSessions(this.selectedThreadId);
      let hasBusySession: boolean = false;
      for (let i: number = 0; i < existing.length; i++) {
        if (existing[i].status === 'running' || existing[i].status === 'starting') {
          hasBusySession = true;
          break;
        }
      }
      if (hasBusySession) {
        const createdId: string = ptyStore.openNewSession(
          this.selectedThreadId,
          this.filesWorkspaceRoot,
          this.selectedThreadWorktreePath,
          undefined,
          undefined,
          this.selectedThreadProjectRoot,
        );
        if (createdId.length > 0) {
          targetId = createdId;
        }
      }
    }
    this.syncTerminalSessionsFromStore(true);
    this.openTerminalView('', targetId, script.command);
  }

  private showsWorkspaceTabs(): boolean {
    if (this.threadPromptReview !== null) {
      return false;
    }
    if (
      this.showConnectView ||
      this.filesVisible ||
      this.diffVisible ||
      this.terminalVisible ||
      this.archiveVisible ||
      // Split view keeps the sidebar footer tabs beside the draft detail (createWorkspaceStackNavigator.ios.tsx:390).
      (this.draftVisible && !this.isWideLayout()) ||
      this.projectPickerVisible
    ) {
      return false;
    }
    return (
      this.workspacePage.length > 0 ||
      this.selectedThreadId.length === 0 ||
      this.isWideLayout()
    );
  }


  private async refreshSavedEnvironments(): Promise<void> {
    try {
      const auth = this.ensureAuthServices();
      const creds: StoredCredential[] = await auth.listSavedCredentials();
      const rows: SavedEnvironmentSummary[] = [];
      for (let i = 0; i < creds.length; i++) {
        const c: StoredCredential = creds[i];
        let host: string = c.httpBaseUrl;
        try {
          // strip scheme for compact label
          host = c.httpBaseUrl.replace('https://', '').replace('http://', '');
          while (host.endsWith('/')) {
            host = host.substring(0, host.length - 1);
          }
        } catch (_e) {
        }
        rows.push({
          environmentId: c.environmentId,
          httpBaseUrl: c.httpBaseUrl,
          label: (c.label !== undefined && c.label.length > 0) ? c.label : host,
          expiresAtMs: c.expiresAtMs,
          pinned: this.isEnvironmentPinned(c.environmentId),
        });
      }
      this.savedEnvironments = rows;
    } catch (_caught) {
      this.savedEnvironments = [];
    }
    if (this.phase === 'connected') {
      this.syncPeerShells();
    }
    const push = getCachedPushRegistrationSnapshot();
    this.pushStatusLabel = push.message;
  }

  private async handleSelectSavedEnvironment(environmentId: string): Promise<void> {
    if (this.activeEnv !== null && this.activeEnv.environmentId === environmentId) {
      return;
    }
    try {
      const auth = this.ensureAuthServices();
      const env = await auth.resumeSaved(environmentId);
      if (env === null) {
        this.errorMessage = 'That saved environment is no longer available.';
        return;
      }
      this.setActiveEnvironment(env);
      this.restoreRecentThreads(env);
      this.serverUrl = env.httpBaseUrl;
      this.showConnectView = false;
      await this.connectWithEnvironment(env);
      await this.refreshSavedEnvironments();
    } catch (caught) {
      this.phase = 'failed';
      this.errorMessage = formatErrorMessage(caught as Object);
      this.statusMessage = 'Failed to switch environment';
    }
  }

  private async handleRemoveSavedEnvironment(environmentId: string): Promise<void> {
    if (this.activeEnv !== null && this.activeEnv.environmentId === environmentId) {
      return;
    }
    try {
      const auth: PairingAuth = this.ensureAuthServices();
      await auth.removeSaved(environmentId);
      await this.refreshSavedEnvironments();
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private async handleStartThreadFromIssue(entry: IssueEntryView): Promise<void> {
    const store: ThreadStore | null = this.threadStore;
    if (store === null) {
      this.errorMessage = 'Not connected to the server, cannot create a thread';
      return;
    }
    this.workspacePage = '';
    const targetProjectId: string | null =
      entry.projectId.length > 0 && store.projectById(entry.projectId) !== null
        ? entry.projectId
        : store.preferredProjectId();
    if (targetProjectId === null) {
      this.projectPickerVisible = true;
      return;
    }
    try {
      await this.openDraftForProject(targetProjectId, false);
      const headerLine: string = `Investigate and resolve issue ${entry.displayKey}: ${entry.title}`;
      const promptText: string = entry.url.length > 0 ? `${headerLine}\n${entry.url}` : headerLine;
      this.draftInitialText = promptText;
      this.draftCurrentText = promptText;
      this.handleDraftTextChanged(promptText);
    } catch (caught) {
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  private handleSwitchConnection(): void {
    this.flushRecentThreads();
    this.teardownSession();
    this.phase = 'idle';
    this.statusMessage = 'You can change the server URL or paste a new pairing URL';
    this.errorMessage = '';
    this.pairingUrl = '';
    this.showConnectView = true;
  }

  /** The switch-connection screen only offers Cancel while a paired session exists. */
  private canCancelConnect(): boolean {
    return this.activeEnv !== null && this.phase !== 'pairing' && this.phase !== 'connecting';
  }

  /** Cancel restores the paired session instead of leaving the user stuck on the form. */
  private handleCancelConnect(): void {
    const env: PairedEnvironment | null = this.activeEnv;
    if (env === null) {
      return;
    }
    this.errorMessage = '';
    this.pairingUrl = '';
    this.showConnectView = false;
    if (this.webSocket !== null) {
      return;
    }
    this.phase = 'disconnected';
    this.statusMessage = 'Reconnecting…';
    this.reconnectDelayMs = 0;
    this.scheduleReconnect();
  }

  private pullRequestProjects(): PullRequestProjectOption[] {
    return this.projectPickerProjects().map((project: ProjectSummary): PullRequestProjectOption => ({
      id: project.id,
      title: project.title,
    }));
  }

  private async openPullRequest(entry: PullRequestEntryView): Promise<void> {
    await this.openExternalPullRequestUrl(entry.url);
  }

  private pullRequestOwner(environmentId: string): LinkedPullRequestOwner | null {
    if (environmentId.length === 0 || !this.isEnvironmentEnabled(environmentId)) {
      return null;
    }
    if (environmentId === this.activeEnv?.environmentId) {
      const store: ThreadStore | null = this.threadStore;
      const pullRequests: PullRequestsStore | null = this.pullRequestsStore;
      return this.phase === 'connected' && store !== null && pullRequests !== null
        ? { threadStore: store, pullRequestsStore: pullRequests } : null;
    }
    const peer: PeerShell | undefined = this.peerShells.get(environmentId);
    return peer === undefined ? null : { threadStore: peer.store, pullRequestsStore: peer.pullRequestsStore };
  }

  private closeLinkedPullRequest(): void {
    this.linkedPullRequest = null;
    this.linkedPullRequestOwnerId = '';
    this.linkedPullRequestStore = null;
    this.linkedPullRequestBackHandler = null;
  }

  private closeThreadPullRequestsSheet(): void {
    this.threadPullRequestsSheet = [];
    this.threadPullRequestsEnvironmentId = '';
    this.threadPullRequestsProjectId = '';
  }

  private closePullRequestsForEnvironment(environmentId: string): void {
    if (environmentId === this.linkedPullRequestOwnerId) {
      this.closeLinkedPullRequest();
    }
    if (environmentId === this.threadPullRequestsEnvironmentId) {
      this.closeThreadPullRequestsSheet();
    }
  }

  /**
   * iOS useNavigateToPullRequest starts from the originating environment and
   * project. A secondary thread's PR must never read through the active machine
   * or an unrelated first project. Keep the existing peer connection in place.
   */
  private openThreadPullRequestInApp(
    url: string, environmentId: string, projectId: string, known: ThreadPullRequestLinkView | null = null,
  ): boolean {
    const target: ChangeRequestLinkTarget | null = parseChangeRequestLink(url);
    const owner: LinkedPullRequestOwner | null = this.pullRequestOwner(environmentId);
    if (target === null || !Number.isSafeInteger(target.number) || target.number <= 0 ||
      owner === null || projectId.length === 0) {
      return false;
    }
    const project: ProjectSummary | null = owner.threadStore.projectById(projectId);
    if (project === null || (known !== null &&
      (known.number !== target.number ||
        known.repository.toLowerCase() !== target.repository.toLowerCase() ||
        (known.host.length > 0 && known.host.toLowerCase() !== target.host.toLowerCase())))) {
      return false;
    }
    const entry: PullRequestEntryView = {
      provider: '',
      host: target.host,
      projectId: project.id,
      projectTitle: project.title,
      repository: target.repository,
      number: target.number,
      title: known?.title ?? '',
      url: url.trim(),
      author: null,
      headBranch: known?.headBranch ?? '',
      baseBranch: known?.baseBranch ?? '',
      state: known?.state ?? '',
      isDraft: known?.isDraft === true,
      mergeability: '',
      additions: 0,
      deletions: 0,
      createdAt: '',
      updatedAt: known?.updatedAt ?? '',
      viewerReviewRequested: false,
      labels: [],
      reviewDecision: '',
      checksState: '',
      visibility: '',
      stackPosition: 0,
      stackSize: 0,
    };
    this.linkedPullRequestOwnerId = environmentId;
    this.linkedPullRequestStore = owner.pullRequestsStore;
    this.linkedPullRequest = entry;
    return true;
  }

  private handleThreadPullRequestUrl(url: string): void {
    if (!this.openThreadPullRequestInApp(url, this.activeEnv?.environmentId ?? '', this.selectedThreadProjectId)) {
      void this.openExternalPullRequestUrl(url);
    }
  }

  /** A single badge opens its owner-bound detail; multiple links keep the same owner in the sheet. */
  private handleOpenThreadPullRequests(thread: ThreadSummary): void {
    const links: ThreadPullRequestLinkView[] = visibleThreadPullRequestLinks(threadPullRequestLinks(thread.pullRequestsJson));
    const badge: ThreadPullRequestBadgeView | null = resolveThreadPullRequestBadge(links);
    if (badge === null) {
      return;
    }
    if (threadPullRequestBadgeOpensList(badge)) {
      this.threadPullRequestsEnvironmentId = thread.environmentId;
      this.threadPullRequestsProjectId = thread.projectId;
      this.threadPullRequestsSheet = links;
      return;
    }
    this.openLinkedPullRequestLink(links[0], thread.environmentId, thread.projectId);
  }

  private openLinkedPullRequestLink(link: ThreadPullRequestLinkView, environmentId: string, threadProjectId: string): void {
    this.closeThreadPullRequestsSheet();
    const projectId: string = link.projectId.length > 0 ? link.projectId : threadProjectId;
    if (this.openThreadPullRequestInApp(link.url, environmentId, projectId, link)) {
      return;
    }
    this.getUIContext().getPromptAction().showToast({ message: 'Could not open pull request' });
  }

  private threadPullRequestsPresentation(): ThreadLinkedRequestSheetPresentation {
    const owner: LinkedPullRequestOwner | null = this.pullRequestOwner(this.threadPullRequestsEnvironmentId);
    const project: ProjectSummary | null = owner !== null
      ? owner.threadStore.projectById(this.threadPullRequestsProjectId) : null;
    return presentThreadLinkedRequestSheet(this.threadPullRequestsSheet, project?.repositoryProvider ?? '');
  }

  @Builder
  private ThreadPullRequestsSheet() {
    if (this.threadPullRequestsSheet.length > 0) {
      Column() {
        Blank().layoutWeight(1).onClick(() => {
          this.closeThreadPullRequestsSheet();
        });
        Column({ space: 4 }) {
          Text(this.threadPullRequestsPresentation().title)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .padding({ top: 14, bottom: 6 });
          Text(this.threadPullRequestsPresentation().countLabel)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .padding({ left: 12, right: 12, bottom: 4 });
          Scroll() {
            Column() {
              ForEach(threadPullRequestSheetRows(this.threadPullRequestsSheet), (row: ThreadPullRequestSheetRow) => {
                this.ThreadLinkedRequestRow(row.link, row.depth, row.stackSize);
              }, (row: ThreadPullRequestSheetRow) => row.key);
            }
            .width('100%');
          }
          .width('100%')
          .constraintSize({ maxHeight: '68%' })
          .scrollBar(BarState.Off);
        }
        .width('100%')
        .padding({ left: 8, right: 8, bottom: 24 })
        .borderRadius({ topLeft: 18, topRight: 18 })
        .backgroundColor(IosTheme.SCREEN_BG)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#66000000');
    }
  }

  private threadLinkedRequestRowLabel(link: ThreadPullRequestLinkView, stackSize: number): string {
    const state: string = !link.hasSnapshot ? 'status pending' : (link.isDraft && link.state === 'open' ? 'draft' : link.state);
    const stack: string = stackSize > 1 ? `, stack of ${stackSize}` : '';
    return `#${link.number}, ${link.repository}, ${threadLinkedRequestRowTitle(link)}, ${state}${stack}`;
  }

  @Builder
  private ThreadLinkedRequestRow(link: ThreadPullRequestLinkView, depth: number, stackSize: number) {
    Row({ space: 10 }) {
      NativeIcon({
        name: pullRequestBadgeIcon(threadPullRequestGlyph('pull-request', link.state, link.isDraft)),
        glyphSize: 20,
        color: pullRequestBadgeTint(link.state, link.isDraft, IosTheme.FOREGROUND_MUTED),
      });
      Column({ space: 3 }) {
        Row({ space: 5 }) {
          Text(link.repository)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Text(`#${link.number}`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_TERTIARY);
          if (stackSize > 1) {
            NativeIcon({ name: NativeIcons.PR_BADGE_STACK, glyphSize: 12, color: IosTheme.FOREGROUND_MUTED });
            Text(String(stackSize))
              .fontSize(11)
              .fontFamily('monospace')
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
        Text(threadLinkedRequestRowTitle(link))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding({ left: 12 + Math.min(depth, 3) * 16, right: 12, top: 10, bottom: 10 })
    .accessibilityText(this.threadLinkedRequestRowLabel(link, stackSize))
    .onClick(() => {
      this.openLinkedPullRequestLink(link, this.threadPullRequestsEnvironmentId, this.threadPullRequestsProjectId);
    });
  }

  @Builder
  private LinkedPullRequestOverlay() {
    if (this.linkedPullRequest !== null) {
      Column() {
        PullRequestDetailView({
          store: this.linkedPullRequestStore,
          entry: this.linkedPullRequest,
          onBack: (): void => {
            this.closeLinkedPullRequest();
          },
          onOpenInBrowser: (entry: PullRequestEntryView): void => {
            void this.openExternalPullRequestUrl(entry.url);
          },
          registerBackHandler: (handler: (() => boolean) | null): void => {
            this.linkedPullRequestBackHandler = handler;
          },
        });
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.safeAreaTopVp, bottom: this.safeAreaBottomVp })
      .backgroundColor(IosTheme.SCREEN_BG);
    }
  }

  private async openExternalPullRequestUrl(url: string): Promise<void> {
    const trimmed: string = url.trim();
    if (!trimmed.startsWith('https://') && !trimmed.startsWith('http://')) {
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.openLink(trimmed, { appLinkingOnly: false });
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: 'Could not open pull request' });
    }
  }

  private isImmersiveThreadScreen(): boolean {
    return (
      !this.isWideLayout() &&
      this.activeEnv !== null &&
      this.workspacePage.length === 0 &&
      !this.filesVisible &&
      !this.diffVisible &&
      !this.terminalVisible &&
      !this.draftVisible &&
      !this.projectPickerVisible &&
      !this.archiveVisible &&
      this.selectedThreadId.length > 0
    );
  }

  @Builder
  private WorkspaceTabs() {
        WorkspaceTabsBar({
          selectedPage: this.workspacePage,
          dark: this.appearanceDark,
          showCompose: this.workspacePage.length === 0 && !this.isWideLayout(),
          canCompose: this.phase === 'connected' && !this.creatingThread,
          onSelect: (page: string): void => {
            this.workspacePage = page;
            if (page === 'settings') {
              void this.refreshSavedEnvironments();
            }
          },
          onCompose: (): void => {
            void this.handleCreateThread();
          },
        })
        .onAreaChange((_old: Area, next: Area): void => {
          this.workspaceTabsHeight = Number(next.height);
        });
  }

  /**
   * New-task draft and its pickers. iOS opens the draft as the Thread route (Stack.tsx:680-683, alias new/draft),
   * so in split view it fills the detail column; the project/environment pickers are workspace overlays
   * (workspace-overlay-routes.ts:5-41) drawn over the whole window, leaving the draft mounted underneath.
   */
  @Builder
  DraftFlowContent(includeDraft: boolean, includePickers: boolean) {
              if (includeDraft && this.draftVisible) {
                NewTaskDraft({
                  projectTitle: this.draftProjectTitle,
                  environmentLabel: this.draftEnvironmentLabel(),
                  // iOS NewTaskDraftScreen.tsx:774-781,905-922: the environment chip always opens the picker.
                  canChooseEnvironment: this.triageDraftEnvironmentId.length === 0,
                  onChooseEnvironment: (): void => {
                    this.environmentPickerVisible = true;
                  },
                  modelOptions: this.draftModelOptions,
                  selectedModel: this.draftSelectionPayload(),
                  selectedModelLabel: this.draftModelLabel,
                  slashItems: this.draftSlashItems,
                  selectedModelProvider: this.draftModelProvider,
                  runtimeMode: this.draftRuntimeMode,
                  submitting: this.draftSubmitting,
                  initialDraftText: this.draftInitialText,
                  contextChips: toComposerContextChips(this.draftAttachments),
                  supportsFiles: this.phase === 'connected',
                  canBrowseWorkspace: this.canBrowseDraftWorkspace(),
                  usesLargeControls: this.usesLargeControlsPref,
                  projectRoot: this.draftProjectRoot,
                  draftId: this.activeUnsentDraftId,
                  connectionEpoch: this.connectionEpoch,
                  initialWorkspace: this.draftInitialWorkspace,
                  defaultWorkspaceMode: this.draftDefaultWorkspaceMode(),
                  defaultStartFromOrigin: this.draftDefaultStartFromOrigin(),
                  workspaceLaunchSupported: this.triageDraftEnvironmentId.length === 0,
                  triageProjectLocked: this.triageDraftEnvironmentId.length > 0,
                  resolveClient: (): RpcClient | null => this.draftRpcClient(),
                  onWorkspaceSelectionChange: (selection: DraftWorkspaceSelection): void => {
                    this.handleDraftWorkspaceSelectionChanged(selection);
                  },
                  onBrowseWorkspace: (): void => {
                    this.openDraftFiles();
                  },
                  onSelectProject: (): void => {
                    if (this.triageDraftEnvironmentId.length === 0) this.projectPickerVisible = true;
                  },
                  onSelectModel: (selection: ModelSelectionPayload): void => {
                    this.handleSelectDraftModel(selection);
                  },
                  onToggleFavoriteModel: (option: ModelOptionItem): void => {
                    void this.handleToggleFavoriteModel(option);
                  },
                  onToggleHiddenModel: (option: ModelOptionItem): void => {
                    void this.handleToggleHiddenModel(option);
                  },
                  onRefreshModelCatalog: (): void => {
                    void this.handleRefreshModelCatalog();
                  },
                  onUpdateRuntimeMode: (mode: string): void => {
                    this.handleDraftRuntimeMode(mode);
                  },
                  onDraftTextChange: (text: string): void => {
                    this.handleDraftTextChanged(text);
                  },
                  onPickMedia: (): Promise<void> => this.handlePickAttachments('draft', 'media'),
                  onPickFiles: (): Promise<void> => this.handlePickAttachments('draft', 'files'),
                  onRemoveContextChip: (chip: ComposerContextChipItem): void => {
                    this.handleRemoveAttachment('draft', chip);
                  },
                  onSubmit: (text: string): Promise<void> => {
                    return this.handleSubmitDraft(text, null);
                  },
                  onSubmitWithWorkspace: (
                    text: string,
                    workspace: DraftLaunchWorkspace | null,
                  ): Promise<void> => {
                    return this.handleSubmitDraft(text, workspace);
                  },
                  onDismiss: (): void => {
                    this.dismissDraft();
                  },
                });
              }
              if (includePickers && this.projectPickerVisible) {
                NewTaskProjectPicker({
                  projects: this.projectPickerProjects(),
                  canAddProject: this.phase === 'connected',
                  triageAvailable: this.triagePickerAvailable(),
                  triageReviewKey: this.triageReviewKey(),
                  triageTargetLabel: this.environmentLabel(),
                  onPrepareTriage: (mounted: () => boolean): Promise<void> => this.handlePrepareTriage(mounted),
                  onAddProject: (input: ProjectSourceInput): Promise<ProjectSourceResult> =>
                    this.handleAddProjectSource(input),
                  observeClone: (id: string, onUpdate: (update: ProjectCloneUpdate) => void): (() => void) =>
                    this.observeProjectClone(id, onUpdate),
                  onSelectProject: (project: ProjectSummary): void => {
                    this.handleSelectProject(project);
                  },
                  onSelectNoProject: (): void => {
                    this.handleSelectNoProject();
                  },
                  onDismiss: (): void => {
                    this.projectPickerVisible = false;
                  },
                });
              }
              if (includePickers && this.environmentPickerVisible && this.draftVisible) {
                NewTaskEnvironmentPicker({
                  options: this.draftEnvironmentOptions(),
                  selectedEnvironmentId: this.currentDraftEnvironmentId() ?? '',
                  onSelectEnvironment: (environmentId: string): void => {
                    void this.handleChooseDraftEnvironment(environmentId);
                  },
                  onTogglePinned: (environmentId: string, pinned: boolean): void => {
                    this.handleSetEnvironmentPinned(environmentId, pinned);
                  },
                  onDismiss: (): void => {
                    this.environmentPickerVisible = false;
                  },
                });
              }
  }

  @Builder
  private WideThreadSidebar() {
    Stack({ alignContent: Alignment.BottomStart }) {
    Column() {
    ThreadList({
          olderSettledScopes: this.olderSettledScopesKey(),
      pane: 'sidebar',
      sidebarSupportsRowSwipe: true,
      bottomInset: this.workspaceTabsHeight > 0 ? this.workspaceTabsHeight + 8 : 72,
      onLoadMore: (environmentKey: string): void => {
        this.handleLoadMoreThreads(environmentKey);
      },
      threads: this.listThreads,
      selectedThreadId: this.selectedThreadId,
      isSynchronized: this.shellSynchronized,
      disconnected: this.phase !== 'connected',
      errorMessage: this.errorMessage,
      creating: this.creatingThread,
      fallbackHostLabel: this.environmentLabel(),
        snoozePresetSettingsJson: this.snoozePresetSettingsJson(),
      savedEnvironments: this.savedEnvironments,
      activeEnvironmentId: this.activeEnv?.environmentId ?? '',
      onSelectSavedEnvironment: (environmentId: string): void => {
        void this.handleSelectSavedEnvironment(environmentId);
      },
      unsentDrafts: this.visibleTaskDrafts(this.activeEnv?.environmentId ?? ''),
      environmentMachineKinds: this.environmentMachineKindsKey(),
      onSelectThread: (threadId: string): void => {
        this.handleSelectThread(threadId);
      },
      onOpenThreadPullRequests: (thread: ThreadSummary): void => {
        this.handleOpenThreadPullRequests(thread);
      },
      onCreateThread: (): void => {
        this.handleCreateThread();
      },
      onSwitchConnection: (): void => {
        this.handleSwitchConnection();
      },
      onResumeUnsentDraft: (draft: UnsentTaskDraft): void => {
        void this.handleResumeUnsentDraft(draft);
      },
      onDiscardUnsentDraft: (draftId: string): void => {
        this.handleDiscardUnsentDraft(draftId);
      },
      onPinThread: (threadId: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.pinThread(threadId));
      },
      onUnpinThread: (threadId: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unpinThread(threadId));
      },
      onSettleThread: (threadId: string): void => {
        this.handleSettleThreadWithUndo(threadId);
      },
      onUnsettleThread: (threadId: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unsettleThread(threadId));
      },
      onSnoozeThread: (threadId: string, isoUntil: string): void => {
        this.handleSnoozeThreadWithUndo(threadId, isoUntil);
      },
      onUnsnoozeThread: (threadId: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unsnoozeThread(threadId));
      },
      onMarkUnread: (threadId: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.markThreadUnread(threadId));
      },
      onRenameThread: (threadId: string, title: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.renameThread(threadId, title));
      },
      onRegenerateTitle: (threadId: string): void => {
        this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.regenerateThreadTitle(threadId));
      },
      onArchiveThread: (threadId: string): void => {
        this.handleArchiveThreadAction(threadId);
      },
      onDeleteThread: (threadId: string): void => {
        this.handleDeleteThreadAction(threadId);
      },
    })
      .width('100%')
      .layoutWeight(1);
    }
    .width('100%')
    .height('100%');
    Column() {
      if (this.showsWorkspaceTabs()) {
        // iPad split: the tab bar is the sidebar column's footer (createWorkspaceStackNavigator.ios.tsx:390).
        this.WorkspaceTabs();
      }
    }
    .width('100%');
    }
    .width('100%')
    .height('100%');
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
    Column() {
      GridRow({
        columns: 12,
        gutter: { x: 0, y: 12 },
        breakpoints: {
          value: ['320vp', '600vp', '840vp'],
          reference: BreakpointsReference.WindowSize,
        },
      }) {
        if (this.showConnectView) {
          GridCol({ span: 12 }) {
            Scroll() {
              Connect({
                serverUrl: this.serverUrl,
                pairingUrl: this.pairingUrl,
                phase: this.phase,
                statusMessage: this.statusMessage,
                errorMessage: this.errorMessage,
                canCancel: this.canCancelConnect(),
                wideLayout: this.isWideLayout(),
                onServerUrlChange: (value: string): void => {
                  this.serverUrl = value;
                },
                onPairingUrlChange: (value: string): void => {
                  this.pairingUrl = value;
                },
                onConnect: (): void => {
                  this.handleConnectAction();
                },
                onCancel: (): void => {
                  this.handleCancelConnect();
                },
              });
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Auto);
          }
          .height('100%')

        } else if (this.threadPromptReview !== null) {
          GridCol({ span: 12 }) {
            ThreadPromptLinkReview({
              fromShare: this.promptReviewFromShare,
              prompt: this.threadPromptReview?.prompt ?? '',
              threadTitle: this.selectedThreadTitle,
              onCancel: (): void => { this.threadPromptReview = null; },
              onUse: (): void => { this.applyThreadPromptReview(); },
            });
          }
          .height('100%');
        } else if (this.archiveVisible) {
          GridCol({ span: 12 }) {
            ArchivedThreadsView({
              archivedThreads: this.archivedThreads,
              fallbackHostLabel: this.environmentLabel(),
              loading: !this.shellSynchronized && this.archivedThreads.length === 0,
              errorMessage: this.errorMessage,
              onBack: (): void => {
                this.archiveVisible = false;
              },
              onSelectThread: (threadId: string): void => {
                this.archiveVisible = false;
                this.workspacePage = '';
                void this.handleSelectThread(threadId);
              },
              onUnarchiveThread: (threadId: string): void => {
                this.runThreadCommand(
                  (store: ThreadStore): Promise<void> => store.unarchiveThread(threadId),
                );
              },
              onDeleteThread: (threadId: string): void => {
                this.handleDeleteThreadAction(threadId);
              },
              registerBackHandler: (handler: (() => boolean) | null): void => {
                this.archiveBackHandler = handler;
              },
            });
          }
          .height('100%')
        } else if (this.workspacePage === 'settings') {
          GridCol({ span: 12 }) {
            Column() {
              Column({ space: 4 }) {
                Text('应用渲染方式：ArkTS').fontSize(14).fontColor(IosTheme.FOREGROUND);
                Button('切换到 RN 并重启').id('t3-full-arkts-switch-rn')
                  .accessibilityText('切换到 RN 并重启')
                  .onClick((): void => { void this.restartApplicationInRn(); });
                if (this.rendererSideNeedsReview) {
                  Text('侧聊尚未确认送达。原草稿已保留，请先核对。')
                    .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED);
                  Button('已核对本环境的待确认侧聊').id('t3-renderer-resolve-side')
                    .onClick((): void => { this.confirmUnresolvedSideDraftsReviewed(); });
                }
                if (this.rendererRestartMessage.length > 0) {
                  Text(this.rendererRestartMessage).fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED);
                }
              }.width('100%').padding({ bottom: 8 });
              ForEach([`${this.connectionEpoch}|${this.phase === 'connected'}`], (_key: string) => {
                SettingsView({
                  verifyScheduledTaskWrite: (owner: string, expected: RpcClient): Promise<boolean> =>
                    this.verifyScheduledTaskWrite(owner, expected),
                  client: this.phase === 'connected' ? this.webSocket?.client ?? null : null,
                  serverUrl: this.serverUrl,
                  environmentId: this.activeEnv?.environmentId ?? '',
                  credentialExpiresAtMs: this.activeEnv?.expiresAtMs ?? 0,
                  phase: this.phase,
                  projects: this.projectPickerProjects(),
                  archivedCount: this.archivedThreads.length,
                  onOpenArchive: (): void => {
                    this.archiveVisible = true;
                  },
                  onFollowUpBehaviorChange: (mode: string): void => {
                    this.followUpBehaviorPref = mode === 'steer' ? 'steer' : 'queue';
                  },
                  onUsesLargeControlsChange: (large: boolean): void => {
                    this.usesLargeControlsPref = large;
                  },
                  savedEnvironments: this.savedEnvironments,
                  liveEnvironmentRows: this.environmentRowStates(),
                  onSetEnvironmentPinned: (environmentId: string, pinned: boolean): void => {
                    this.handleSetEnvironmentPinned(environmentId, pinned);
                  },
                  onSetEnvironmentEnabled: (environmentId: string, enabled: boolean): void => {
                    void this.handleSetEnvironmentEnabled(environmentId, enabled);
                  },
                  pushStatusLabel: this.pushStatusLabel,
                  onSwitchConnection: (): void => {
                    this.handleSwitchConnection();
                  },
                  onSelectSavedEnvironment: (environmentId: string): void => {
                    void this.handleSelectSavedEnvironment(environmentId);
                  },
                  onRemoveSavedEnvironment: (environmentId: string): void => {
                    void this.handleRemoveSavedEnvironment(environmentId);
                  },
                  registerBackHandler: (handler: (() => boolean) | null): void => {
                    this.settingsBackHandler = handler;
                  },
                });
              }, (key: string): string => key);
            }
            .width('100%')
            .height('100%');
          }
          .height('100%');
        } else if (this.workspacePage === 'usage') {
          GridCol({ span: 12 }) {
            if (this.phase === 'connected') {
              UsageView({ store: this.usageStore });
            } else {
              UsageView();
            }
          }
          .height('100%')
        } else if (this.workspacePage === 'pull-requests') {
          GridCol({ span: 12 }) {
            Column() {
              ForEach([`${this.connectionEpoch}|${this.phase === 'connected'}`], (key: string) => {
                PullRequestsView({
                  store: this.pullRequestsStore,
                  reloadKey: key,
                  environmentLabel: this.environmentLabel(),
                  projects: this.pullRequestProjects(),
                  connected: this.phase === 'connected',
                  onOpenPullRequest: (entry: PullRequestEntryView): void => {
                    void this.openPullRequest(entry);
                  },
                  registerBackHandler: (handler: (() => boolean) | null): void => {
                    this.pullRequestsBackHandler = handler;
                  },
                });
              }, (key: string): string => key);
            }
            .width('100%')
            .height('100%');
          }
          .height('100%')
        } else if (this.workspacePage === 'workflows') {
          GridCol({ span: 12 }) {
            Column() {
              ForEach([`${this.connectionEpoch}|${this.phase === 'connected'}`], (_key: string) => {
                WorkflowsReadView({
                  client: this.phase === 'connected' ? this.webSocket?.client ?? null : null,
                  online: this.phase === 'connected',
                  registerBack: (handler: (() => boolean) | null): void => {
                    this.workflowRunsBackHandler = handler;
                  },
                  showHeading: true,
                });
              }, (key: string): string => key);
            }
            .width('100%')
            .height('100%');
          }
          .height('100%');
        } else if (this.workspacePage === 'issues') {
          GridCol({ span: 12 }) {
            Column() {
              ForEach([`${this.connectionEpoch}|${this.phase === 'connected'}`], (key: string) => {
                IssuesView({
                  store: this.issuesStore,
                  desktopLabel: this.environmentLabel(),
                  environmentId: this.activeEnv?.environmentId ?? '',
                  reloadKey: key,
                  connected: this.phase === 'connected',
                  onOpenExternalUrl: (url: string): void => {
                    void this.openExternalPullRequestUrl(url);
                  },
                  onStartThreadFromIssue: (entry: IssueEntryView): void => {
                    void this.handleStartThreadFromIssue(entry);
                  },
                  registerBackHandler: (handler: (() => boolean) | null): void => {
                    this.issuesBackHandler = handler;
                  },
                });
              }, (key: string): string => key);
            }
            .width('100%')
            .height('100%');
          }
          .height('100%')
        } else if (this.diffVisible) {
          GridCol({ span: 12 }) {
            ThreadDiffView({
              cwd: this.filesWorkspaceRoot,
              threadId: this.selectedThreadId,
              contextKey: `${this.connectionEpoch}|${this.selectedThreadId}|${this.filesWorkspaceRoot}`,
              branchName: this.selectedThreadBranch,
              turnCount: this.selectedThreadTurnCount,
              initialMode: this.diffInitialMode,
              diffStore: this.diffStore,
              registerBackHandler: (handler: (() => boolean) | null): void => {
                this.diffBackHandler = handler;
              },
              onSendReviewComments: (prompt: string): void => {
                this.diffVisible = false;
                void this.handleSendThreadMessage(prompt);
              },
              onBack: (): void => {
                this.diffVisible = false;
              },
            });
          }
          .height('100%');
        } else if (this.terminalVisible) {
          GridCol({ span: 12 }) {
            ThreadTerminalView({
              cwd: this.filesWorkspaceRoot,
              threadId: this.selectedThreadId,
              contextKey: `${this.connectionEpoch}|${this.selectedThreadId}|${this.filesWorkspaceRoot}`,
              worktreePath: this.selectedThreadWorktreePath,
              projectRoot: this.selectedThreadProjectRoot,
              branchLabel: this.selectedThreadBranch,
              initialMode: this.terminalInitialMode,
              initialItemId: this.terminalInitialItemId,
              initialTerminalId: this.terminalInitialTerminalId,
              pendingScriptCommand: this.terminalPendingScriptCommand,
              pendingScriptNonce: this.terminalPendingScriptNonce,
              commandItems: this.terminalCommandItems,
              ptyStore: this.ptyTerminalStore,
              outputStore: this.terminalOutputStore,
              registerBackHandler: (handler: (() => boolean) | null): void => {
                this.terminalBackHandler = handler;
              },
              onBack: (): void => {
                this.terminalVisible = false;
                this.syncTerminalSessionsFromStore(true);
              },
            });
          }
          .height('100%');
        } else if (this.filesVisible) {
          GridCol({ span: 12 }) {
            ThreadFiles({
              cwd: this.draftVisible ? this.draftProjectRoot : this.filesWorkspaceRoot,
              projectName: this.draftVisible ? this.draftProjectTitle : this.selectedThreadProjectTitle,
              contextKey: this.draftVisible
                ? `${this.connectionEpoch}|draft|${this.draftProjectId}|${this.draftProjectRoot}`
                : `${this.connectionEpoch}|thread|${this.selectedThreadId}|${this.filesWorkspaceRoot}`,
              threadId: this.draftVisible ? '' : this.selectedThreadId,
              httpBaseUrl: this.activeEnv?.httpBaseUrl ?? this.serverUrl,
              initialPreviewPath: this.filesInitialPreviewPath,
              filesStore: this.filesStore,
              filesConnectionRef: this.filesConnectionRef,
              client: this.phase === 'connected' ? this.webSocket?.client ?? null : null,
              registerBackHandler: (handler: (() => boolean) | null): void => {
                this.filesBackHandler = handler;
              },
              onBack: (): void => {
                this.filesVisible = false;
                this.filesInitialPreviewPath = '';
              },
            });
          }
          .height('100%');
        } else if ((this.draftVisible || this.projectPickerVisible) && !this.isWideLayout()) {
          GridCol({ span: 12 }) {
            Stack({ alignContent: Alignment.TopStart }) {
              // The draft stays mounted under the picker so a typed prompt survives a project switch.
              this.DraftFlowContent(true, true);
            }
            .width('100%')
            .height('100%');
          }
          .height('100%')
        } else if (this.isWideLayout()) {
          GridCol({ span: 12 }) {
            Stack({ alignContent: Alignment.TopStart }) {
              Row() {
                if (!this.hasFloatingFoldSidebar() && !this.isWideSidebarHidden()) {
                  Column() { this.WideThreadSidebar(); }
                    .width(this.wideSidebarWidth())
                    .height('100%');
                  if (this.wideSidebarGap() > 0) {
                    Blank().width(this.wideSidebarGap()).height('100%');
                  }
                }
            Column() {
            if (this.draftVisible) {
              this.DraftFlowContent(true, false);
            } else if (this.selectedThreadId.length > 0) {
              ThreadView({
                environmentId: this.activeEnv?.environmentId ?? '',
                threadId: this.selectedThreadId,
                threadTitle: this.selectedThreadTitle,
                threadStatus: this.selectedThreadStatus,
                backgroundWork: this.visibleBackgroundWork(this.threads, this.archivedThreads),
                guestShareConnectionEpoch: this.connectionEpoch,
                onReviewGuestShare: (threadId: string): Promise<GuestShareReview> => this.reviewGuestShare(threadId),
                onCreateGuestShare: (threadId: string, host: string, active: boolean): Promise<string> =>
                  this.createGuestShare(threadId, host, active),
                projectLabel: this.selectedThreadProjectTitle,
                hostLabel: this.environmentLabel(),
                messages: this.messages,
                loading: this.threadLoading,
                canStop: this.canStopThread,
                stopPending: this.stopPending,
                hasMoreHistory: this.hasMoreHistory,
                disconnected: this.phase !== 'connected',
                connectionRetryLabel: this.threadConnectionRetryLabel(),
                errorMessage: this.errorMessage,
                showBackButton: false,
                foldableEdgeGlass: this.isFoldableDevice,
                workspaceOwnsSystemInsets: this.isFoldableDevice && !this.isImmersiveThreadScreen(),
                sidebarToggleVisible: true,
                sidebarCollapsed: this.isWideSidebarHidden(),
                onToggleSidebar: (): void => {
                  this.setWideSidebarCollapsed(!this.isWideSidebarHidden());
                },
                modelOptions: this.threadModelOptions,
                slashItems: this.threadSlashItems,
                onOpenSlashCatalog: (): void => { void this.refreshThreadSlashCatalog(); },
                currentModelSelection: this.threadModelSelection,
                reportedModelSelection: this.threadReportedModelSelection,
                htmlPreviewHttpBaseUrl: this.activeEnv?.httpBaseUrl ?? this.serverUrl,
                resolveHtmlAttachmentUrl: (attachmentId: string, fileName: string): Promise<string | null> =>
                  this.resolveHtmlRenderAttachmentUrl(attachmentId, fileName),
                runtimeMode: this.threadRuntimeMode,
                usesLargeControls: this.usesLargeControlsPref,
                canSteerActiveTurn: this.canSteerActiveTurn,
                followUpBehavior: this.currentFollowUpBehavior(),
                canResumeQueue: this.canResumeQueue,
                queueCount: this.queueCount,
                contextChips: toComposerContextChips(this.threadAttachments),
                supportsFiles: this.filesWorkspaceRoot.length > 0,
                pendingRuntimeRequests: this.pendingRuntimeRequests,
                proposedPlan: this.proposedPlan,
                todoSteps: this.todoSteps,
                queuedRuns: this.queuedRuns,
                canOpenReview: this.canOpenThreadWorkspace(),
                canOpenTerminal: this.canOpenThreadWorkspace(),
                projectId: this.selectedThreadProjectId,
                projectScripts: this.selectedThreadProjectScripts,
                terminalSessions: this.selectedThreadTerminalSessions,
                activeTerminalId: this.selectedThreadActiveTerminalId,
                connectionEpoch: this.connectionEpoch,
                threadHeaderStore: this.threadHeaderStore,
                resolveThreadHeaderStore: (): ThreadHeaderStore | null => this.threadHeaderStore,
                threadBranch: this.selectedThreadBranch,
                threadWorkspaceRoot: this.filesWorkspaceRoot,
                filesVisible: this.filesVisible,
                isSettled: this.selectedThreadSettled,
                compactBeforeSendTokens: this.selectedThreadContextTokens >= 100000 ? this.selectedThreadContextTokens : 0,
                initialDraftText: this.threadInitialDraftText,
                mcpRpc: (tag: string, payload: object): Promise<object> => this.mcpRpcCall(tag, payload),
                resolveAttachmentUrl: (attachment: ThreadAttachment): Promise<string | null> =>
                  this.resolveAttachmentUrl(attachment),
                resolveMarkdownMediaUrl: (target: string, isVideo: boolean): Promise<string | null> =>
                  this.resolveMarkdownMediaUrl(target, isVideo),
                savePlanToWorkspace: (relativePath: string, contents: string): Promise<string> =>
                  this.savePlanToWorkspace(relativePath, contents),
                resolveThreadTitle: (threadId: string): string => {
                  const summary: ThreadSummary | null = this.findThreadSummary(this.threads, threadId);
                  return summary !== null ? summary.title : '';
                },
                onOpenSubagentThread: (threadId: string): void => {
                  void this.openChildThread(threadId);
                },
                onSelectModel: (selection: object): void => {
                  this.handleThreadSelectModel(selection);
                },
                onUpdateRuntimeMode: (mode: string): void => {
                  this.handleThreadUpdateRuntimeMode(mode);
                },
                onToggleFavoriteModel: (option: ModelOptionItem): void => {
                  void this.handleToggleFavoriteModel(option);
                },
                onToggleHiddenModel: (option: ModelOptionItem): void => {
                  void this.handleToggleHiddenModel(option);
                },
                onRefreshModelCatalog: (): void => {
                  void this.handleRefreshModelCatalog();
                },
                onOpenFiles: (): void => {
                  this.filesInitialPreviewPath = '';
                  this.filesVisible = this.filesWorkspaceRoot.length > 0;
                },
                onOpenFilePath: (path: string): void => {
                  if (this.filesWorkspaceRoot.length > 0) {
                    this.filesInitialPreviewPath = path;
                    this.filesVisible = true;
                  }
                },
                onOpenReview: (mode: string): void => {
                  this.openReviewView(mode);
                },
                onOpenTerminal: (itemId: string): void => {
                  this.openTerminalView(itemId);
                },
                onOpenTerminalSession: (terminalId: string): void => {
                  this.openTerminalView('', terminalId);
                },
                onOpenNewTerminal: (): void => {
                  this.handleOpenNewTerminal();
                },
                onRunProjectScript: (script: ProjectScriptView): void => {
                  this.handleRunProjectScript(script);
                },
                onOpenPullRequest: (url: string): void => {
                  this.handleThreadPullRequestUrl(url);
                },
                registerBackHandler: (handler: (() => boolean) | null): void => {
                  this.threadViewBackHandler = handler;
                },
                onPickMedia: (): Promise<void> => this.handlePickAttachments('thread', 'media'),
                onPickFiles: (): Promise<void> => this.handlePickAttachments('thread', 'files'),
                onRemoveContextChip: (chip: ComposerContextChipItem): void => {
                  this.handleRemoveAttachment('thread', chip);
                },
                freshSessionPending: this.threadFreshSessionPending,
                onDismissFreshSession: (): void => {
                  this.threadFreshSessionPending = false;
                },
                onSendMessage: async (text: string): Promise<void> => {
                  await this.handleSendThreadMessage(text);
                },
                onSendFollowUp: async (text: string, mode: ComposerFollowUpBehavior): Promise<void> => {
                  await this.handleSendThreadMessage(text, mode);
                },
                onStopThread: async (): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.stopThread();
                },
                onResumeQueue: async (): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.resumeQueue();
                },
                onRespondApproval: async (
                  requestId: string,
                  decision: string,
                  feedback: string,
                ): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.respondApproval(
                    requestId,
                    normalizeApprovalDecision(decision),
                    feedback,
                  );
                },
                onRespondUserInput: async (
                  requestId: string,
                  answers: Record<string, Object>,
                ): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.respondUserInput(requestId, answers);
                },
                onDismissUserInput: async (requestId: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.dismissUserInput(requestId);
                },
                onImplementPlan: async (_planId: string): Promise<void> => {
                  await this.handleSendThreadMessage('Implement the proposed plan.');
                },
                onSteerQueuedRun: async (runId: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.promoteQueuedRunToSteer(runId);
                },
                onEditQueuedRun: async (runId: string, text: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.editQueuedRun(runId, text);
                },
                onCancelQueuedRun: async (runId: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.cancelQueuedRun(runId);
                },
                onForkAssistantMessage: (runId: string): void => {
                  void this.handleForkThreadAction(runId);
                },
                onSettleToggle: (): void => {
                  const targetId: string = this.selectedThreadId;
                  if (this.selectedThreadSettled) {
                    this.runThreadCommand((store: ThreadStore): Promise<void> => store.unsettleThread(targetId));
                  } else {
                    this.handleSettleThreadWithUndo(targetId);
                  }
                },
                onArchiveThread: (): void => {
                  this.handleArchiveThreadAction(this.selectedThreadId);
                },
                onDraftTextChange: (text: string): void => {
                  this.handleThreadDraftTextChange(text);
                },
                onLoadOlderHistory: async (): Promise<void> => {
                  if (this.threadStore !== null) {
                    await this.threadStore.loadOlderHistory();
                  }
                },
                onLoadTurnItemDetail: (displayId: string, ownerId: string, itemId: string, revision: string):
                  Promise<ThreadTurnItemDetailOutcome> => this.loadTurnItemDetail(displayId, ownerId, itemId, revision),
              });
            } else {
              // iOS empty detail keeps a sidebar affordance when no thread header is mounted.
              Stack({ alignContent: Alignment.TopStart }) {
              Column() {
              Column({ space: 12 }) {
                NativeIcon({ name: NativeIcons.SIDEBAR_LEFT, glyphSize: 34, color: IosTheme.FOREGROUND_MUTED });
                Text(appText(this.appLocale, 'Select a thread'))
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(IosTheme.FOREGROUND)
                  .textAlign(TextAlign.Center);
                Text(appText(this.appLocale, 'Choose a thread from the sidebar or start a new task.'))
                  .fontSize(14)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .textAlign(TextAlign.Center);
              }
              .constraintSize({ maxWidth: 360 })
              .padding({ left: 24, right: 24 })
              .alignItems(HorizontalAlign.Center);
              }
              .width('100%')
              .height('100%')
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor(IosTheme.SUBTLE_BG)
              .borderRadius(12);
              Button({ type: ButtonType.Normal }) {
                NativeIcon({ name: NativeIcons.SIDEBAR_LEFT, glyphSize: 22, color: IosTheme.FOREGROUND });
              }
              .width(44)
              .height(44)
              .backgroundColor(IosTheme.SUBTLE_BG)
              .borderRadius(22)
              .margin({ left: 8, top: 8 })
              .accessibilityText(this.isWideSidebarHidden() ? 'Show sidebar' : 'Hide sidebar')
              .onClick((): void => {
                this.setWideSidebarCollapsed(!this.isWideSidebarHidden());
              });
              }
              .width('100%')
              .height('100%');
            }
            }
            .layoutWeight(1)
            .height('100%');
              }
              .width('100%')
              .height('100%');
              if (this.hasFloatingFoldSidebar() && !this.isWideSidebarHidden()) {
                // The dimmed detail dismisses by tap or Back; no pan steals row swipes in the sidebar.
                Column()
                  .width('100%')
                  .height('100%')
                  .backgroundColor('#33000000')
                  .accessibilityText('Close sidebar')
                  .onClick((): void => { this.setWideSidebarCollapsed(true); });
                Column() { this.WideThreadSidebar(); }
                  .width(this.wideSidebarWidth())
                  .height('100%')
                  .backgroundColor(IosTheme.DRAWER_BG);
              }
            }
            .width('100%')
            .height('100%');
          }
          .height('100%')
        } else {
          GridCol({ span: 12 }) {
            Stack({ alignContent: Alignment.TopStart }) {
              ThreadList({
                    olderSettledScopes: this.olderSettledScopesKey(),
                pane: 'screen',
                bottomInset: 12,
                compactShelfReturn: this.compactShelfReturn,
                compactWorkspaceKey: this.lastEnvironmentKey,
                onLoadMore: (environmentKey: string): void => {
                  this.handleLoadMoreThreads(environmentKey);
                },
                threads: this.listThreads,
                selectedThreadId: this.selectedThreadId,
                isSynchronized: this.shellSynchronized,
                disconnected: this.phase !== 'connected',
                errorMessage: this.errorMessage,
                creating: this.creatingThread,
                fallbackHostLabel: this.environmentLabel(),
                snoozePresetSettingsJson: this.snoozePresetSettingsJson(),
                savedEnvironments: this.savedEnvironments,
                activeEnvironmentId: this.activeEnv?.environmentId ?? '',
                onSelectSavedEnvironment: (environmentId: string): void => {
                  void this.handleSelectSavedEnvironment(environmentId);
                },
                unsentDrafts: this.visibleTaskDrafts(this.activeEnv?.environmentId ?? ''),
              environmentMachineKinds: this.environmentMachineKindsKey(),
                onSelectThread: (threadId: string): void => {
                  this.handleSelectThread(threadId);
                },
                onOpenThreadPullRequests: (thread: ThreadSummary): void => {
                  this.handleOpenThreadPullRequests(thread);
                },
                onCreateThread: (): void => {
                  this.handleCreateThread();
                },
                onSwitchConnection: (): void => {
                  this.handleSwitchConnection();
                },
                onResumeUnsentDraft: (draft: UnsentTaskDraft): void => {
                  void this.handleResumeUnsentDraft(draft);
                },
                onDiscardUnsentDraft: (draftId: string): void => {
                  this.handleDiscardUnsentDraft(draftId);
                },
                onPinThread: (threadId: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.pinThread(threadId));
                },
                onUnpinThread: (threadId: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unpinThread(threadId));
                },
                onSettleThread: (threadId: string): void => {
                  this.handleSettleThreadWithUndo(threadId);
                },
                onUnsettleThread: (threadId: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unsettleThread(threadId));
                },
                onSnoozeThread: (threadId: string, isoUntil: string): void => {
                  this.handleSnoozeThreadWithUndo(threadId, isoUntil);
                },
                onUnsnoozeThread: (threadId: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.unsnoozeThread(threadId));
                },
                onMarkUnread: (threadId: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.markThreadUnread(threadId));
                },
                onRenameThread: (threadId: string, title: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.renameThread(threadId, title));
                },
                onRegenerateTitle: (threadId: string): void => {
                  this.runThreadCommandFor(threadId, (store: ThreadStore): Promise<void> => store.regenerateThreadTitle(threadId));
                },
                onArchiveThread: (threadId: string): void => {
                  this.handleArchiveThreadAction(threadId);
                },
                onDeleteThread: (threadId: string): void => {
                  this.handleDeleteThreadAction(threadId);
                },
              })
                .width('100%')
                .height('100%')
                // While the detail page is up the outer column drops its safe-area padding (immersive);
                // keep the list underneath exactly where it rests so push/pop never jumps.
                .padding({
                  top: this.isImmersiveThreadScreen() ? this.safeAreaTopVp : 0,
                  bottom: this.isImmersiveThreadScreen() ? this.safeAreaBottomVp + this.workspaceTabsHeight : 0,
                })
                .translate({ x: this.listParallax() })
                .visibility(this.listCovered ? Visibility.None : Visibility.Visible);
            if (this.isImmersiveThreadScreen()) {
              // iOS: the home tab bar belongs to the list screen, so it is uncovered together with the
              // list during an interactive pop instead of appearing after the pop finishes.
              Column() {
                Blank().layoutWeight(1);
                WorkspaceTabsBar({
                  selectedPage: '',
                  dark: this.appearanceDark,
                  showCompose: true,
                  canCompose: this.phase === 'connected' && !this.creatingThread,
                  onSelect: (_page: string): void => {},
                  onCompose: (): void => {},
                });
              }
              .width('100%')
              .height('100%')
              .padding({ bottom: this.safeAreaBottomVp })
              .translate({ x: this.listParallax() })
              .visibility(this.listCovered ? Visibility.None : Visibility.Visible)
              .hitTestBehavior(HitTestMode.Transparent);
            }
            if (this.selectedThreadId.length > 0) {
              Column()
                .width('100%')
                .height('100%')
                .backgroundColor(Color.Black)
                .opacity(this.pushDimOpacity())
                .hitTestBehavior(HitTestMode.Transparent);
              ThreadView({
                environmentId: this.activeEnv?.environmentId ?? '',
                threadId: this.selectedThreadId,
                threadTitle: this.selectedThreadTitle,
                threadStatus: this.selectedThreadStatus,
                backgroundWork: this.visibleBackgroundWork(this.threads, this.archivedThreads),
                guestShareConnectionEpoch: this.connectionEpoch,
                onReviewGuestShare: (threadId: string): Promise<GuestShareReview> => this.reviewGuestShare(threadId),
                onCreateGuestShare: (threadId: string, host: string, active: boolean): Promise<string> =>
                  this.createGuestShare(threadId, host, active),
                projectLabel: this.selectedThreadProjectTitle,
                hostLabel: this.environmentLabel(),
                messages: this.messages,
                loading: this.threadLoading,
                canStop: this.canStopThread,
                stopPending: this.stopPending,
                hasMoreHistory: this.hasMoreHistory,
                disconnected: this.phase !== 'connected',
                connectionRetryLabel: this.threadConnectionRetryLabel(),
                errorMessage: this.errorMessage,
                showBackButton: true,
                foldableEdgeGlass: this.isFoldableDevice,
                workspaceOwnsSystemInsets: this.isFoldableDevice && !this.isImmersiveThreadScreen(),
                modelOptions: this.threadModelOptions,
                slashItems: this.threadSlashItems,
                onOpenSlashCatalog: (): void => { void this.refreshThreadSlashCatalog(); },
                currentModelSelection: this.threadModelSelection,
                reportedModelSelection: this.threadReportedModelSelection,
                htmlPreviewHttpBaseUrl: this.activeEnv?.httpBaseUrl ?? this.serverUrl,
                resolveHtmlAttachmentUrl: (attachmentId: string, fileName: string): Promise<string | null> =>
                  this.resolveHtmlRenderAttachmentUrl(attachmentId, fileName),
                runtimeMode: this.threadRuntimeMode,
                usesLargeControls: this.usesLargeControlsPref,
                canSteerActiveTurn: this.canSteerActiveTurn,
                followUpBehavior: this.currentFollowUpBehavior(),
                canResumeQueue: this.canResumeQueue,
                queueCount: this.queueCount,
                contextChips: toComposerContextChips(this.threadAttachments),
                supportsFiles: this.filesWorkspaceRoot.length > 0,
                pendingRuntimeRequests: this.pendingRuntimeRequests,
                proposedPlan: this.proposedPlan,
                todoSteps: this.todoSteps,
                queuedRuns: this.queuedRuns,
                canOpenReview: this.canOpenThreadWorkspace(),
                canOpenTerminal: this.canOpenThreadWorkspace(),
                projectId: this.selectedThreadProjectId,
                projectScripts: this.selectedThreadProjectScripts,
                terminalSessions: this.selectedThreadTerminalSessions,
                activeTerminalId: this.selectedThreadActiveTerminalId,
                connectionEpoch: this.connectionEpoch,
                threadHeaderStore: this.threadHeaderStore,
                resolveThreadHeaderStore: (): ThreadHeaderStore | null => this.threadHeaderStore,
                threadBranch: this.selectedThreadBranch,
                threadWorkspaceRoot: this.filesWorkspaceRoot,
                filesVisible: this.filesVisible,
                isSettled: this.selectedThreadSettled,
                compactBeforeSendTokens: this.selectedThreadContextTokens >= 100000 ? this.selectedThreadContextTokens : 0,
                initialDraftText: this.threadInitialDraftText,
                mcpRpc: (tag: string, payload: object): Promise<object> => this.mcpRpcCall(tag, payload),
                resolveAttachmentUrl: (attachment: ThreadAttachment): Promise<string | null> =>
                  this.resolveAttachmentUrl(attachment),
                resolveMarkdownMediaUrl: (target: string, isVideo: boolean): Promise<string | null> =>
                  this.resolveMarkdownMediaUrl(target, isVideo),
                savePlanToWorkspace: (relativePath: string, contents: string): Promise<string> =>
                  this.savePlanToWorkspace(relativePath, contents),
                resolveThreadTitle: (threadId: string): string => {
                  const summary: ThreadSummary | null = this.findThreadSummary(this.threads, threadId);
                  return summary !== null ? summary.title : '';
                },
                onOpenSubagentThread: (threadId: string): void => {
                  void this.openChildThread(threadId);
                },
                onSelectModel: (selection: object): void => {
                  this.handleThreadSelectModel(selection);
                },
                onUpdateRuntimeMode: (mode: string): void => {
                  this.handleThreadUpdateRuntimeMode(mode);
                },
                onToggleFavoriteModel: (option: ModelOptionItem): void => {
                  void this.handleToggleFavoriteModel(option);
                },
                onToggleHiddenModel: (option: ModelOptionItem): void => {
                  void this.handleToggleHiddenModel(option);
                },
                onRefreshModelCatalog: (): void => {
                  void this.handleRefreshModelCatalog();
                },
                onOpenFiles: (): void => {
                  this.filesInitialPreviewPath = '';
                  this.filesVisible = this.filesWorkspaceRoot.length > 0;
                },
                onOpenFilePath: (path: string): void => {
                  if (this.filesWorkspaceRoot.length > 0) {
                    this.filesInitialPreviewPath = path;
                    this.filesVisible = true;
                  }
                },
                onOpenReview: (mode: string): void => {
                  this.openReviewView(mode);
                },
                onOpenTerminal: (itemId: string): void => {
                  this.openTerminalView(itemId);
                },
                onOpenTerminalSession: (terminalId: string): void => {
                  this.openTerminalView('', terminalId);
                },
                onOpenNewTerminal: (): void => {
                  this.handleOpenNewTerminal();
                },
                onRunProjectScript: (script: ProjectScriptView): void => {
                  this.handleRunProjectScript(script);
                },
                onOpenPullRequest: (url: string): void => {
                  this.handleThreadPullRequestUrl(url);
                },
                registerBackHandler: (handler: (() => boolean) | null): void => {
                  this.threadViewBackHandler = handler;
                },
                onBack: (): void => {
                  // Phone/folded: detail page pops to the thread underneath (child thread) or to ThreadList.
                  this.leaveThreadOrReturnToParent();
                },
                onPickMedia: (): Promise<void> => this.handlePickAttachments('thread', 'media'),
                onPickFiles: (): Promise<void> => this.handlePickAttachments('thread', 'files'),
                onRemoveContextChip: (chip: ComposerContextChipItem): void => {
                  this.handleRemoveAttachment('thread', chip);
                },
                freshSessionPending: this.threadFreshSessionPending,
                onDismissFreshSession: (): void => {
                  this.threadFreshSessionPending = false;
                },
                onSendMessage: async (text: string): Promise<void> => {
                  await this.handleSendThreadMessage(text);
                },
                onSendFollowUp: async (text: string, mode: ComposerFollowUpBehavior): Promise<void> => {
                  await this.handleSendThreadMessage(text, mode);
                },
                onStopThread: async (): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.stopThread();
                },
                onResumeQueue: async (): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.resumeQueue();
                },
                onRespondApproval: async (
                  requestId: string,
                  decision: string,
                  feedback: string,
                ): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.respondApproval(
                    requestId,
                    normalizeApprovalDecision(decision),
                    feedback,
                  );
                },
                onRespondUserInput: async (
                  requestId: string,
                  answers: Record<string, Object>,
                ): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.respondUserInput(requestId, answers);
                },
                onDismissUserInput: async (requestId: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.dismissUserInput(requestId);
                },
                onImplementPlan: async (_planId: string): Promise<void> => {
                  await this.handleSendThreadMessage('Implement the proposed plan.');
                },
                onSteerQueuedRun: async (runId: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.promoteQueuedRunToSteer(runId);
                },
                onEditQueuedRun: async (runId: string, text: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.editQueuedRun(runId, text);
                },
                onCancelQueuedRun: async (runId: string): Promise<void> => {
                  if (this.threadStore === null) {
                    throw new Error('The thread store is not ready');
                  }
                  await this.threadStore.cancelQueuedRun(runId);
                },
                onForkAssistantMessage: (runId: string): void => {
                  void this.handleForkThreadAction(runId);
                },
                onSettleToggle: (): void => {
                  const targetId: string = this.selectedThreadId;
                  if (this.selectedThreadSettled) {
                    this.runThreadCommand((store: ThreadStore): Promise<void> => store.unsettleThread(targetId));
                  } else {
                    this.handleSettleThreadWithUndo(targetId);
                  }
                },
                onArchiveThread: (): void => {
                  this.handleArchiveThreadAction(this.selectedThreadId);
                },
                onDraftTextChange: (text: string): void => {
                  this.handleThreadDraftTextChange(text);
                },
                onLoadOlderHistory: async (): Promise<void> => {
                  if (this.threadStore !== null) {
                    await this.threadStore.loadOlderHistory();
                  }
                },
                onLoadTurnItemDetail: (displayId: string, ownerId: string, itemId: string, revision: string):
                  Promise<ThreadTurnItemDetailOutcome> => this.loadTurnItemDetail(displayId, ownerId, itemId, revision),
              })
                .width('100%')
                .height('100%')
                .translate({ x: this.detailOffset })
                .shadow({ radius: 24, color: 'rgba(0, 0, 0, 0.12)', offsetX: -4, offsetY: 0 })
                .gesture(
                  PanGesture({ direction: PanDirection.Horizontal, distance: 8 })
                    .onActionStart((event: GestureEvent): void => {
                      this.listCovered = false;
                      this.rightEdgeBack = this.startsAtRightEdge(event);
                    })
                    .onActionUpdate((event: GestureEvent): void => {
                      if (!this.leavingThread && !this.rightEdgeBack) {
                        this.detailOffset = Math.max(0, event.offsetX);
                      }
                    })
                    .onActionEnd((event: GestureEvent): void => {
                      if (this.rightEdgeBack) {
                        this.rightEdgeBack = false;
                        this.onRightEdgeBackEnd(event);
                        return;
                      }
                      this.onDetailPanEnd(event.velocityX);
                    })
                    .onActionCancel((): void => {
                      this.rightEdgeBack = false;
                      this.settleDetailBack();
                    })
                );
            }
            }
            .width('100%')
            .height('100%')
            .clip(true)
            .onAreaChange((_old: Area, next: Area): void => {
              this.threadStackWidth = Number(next.width);
            });
          }
          .height('100%')
        }
      }
      .width('100%')
      .layoutWeight(1)
      .onBreakpointChange((breakpoint: string): void => {
        this.currentBreakpoint = breakpoint;
        this.onFoldWorkspaceLayoutChanged();
      })
      .onAreaChange((_old: Area, next: Area): void => {
        const nextWidth: number = Number(next.width);
        const nextHeight: number = Number(next.height);
        // Ignore sub-vp noise so isWideLayout does not flap around the 720x600 threshold.
        if (Math.abs(nextWidth - this.workspaceWidthVp) >= 1) {
          this.workspaceWidthVp = nextWidth;
        }
        if (Math.abs(nextHeight - this.workspaceHeightVp) >= 1) {
          this.workspaceHeightVp = nextHeight;
        }
        if (this.windowWidthVp <= 0) {
          this.onFoldWorkspaceLayoutChanged();
        }
      });
      if (this.undoBannerMessage.length > 0) {
        Row({ space: 12 }) {
          Text(this.undoBannerMessage)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text('Undo')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor('#60A5FA')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .onClick(() => {
              this.executeUndoBanner();
            });
          Text('✕')
            .fontSize(13)
            .fontColor('#A1A1AA')
            .padding(4)
            .onClick(() => {
              this.dismissUndoBanner();
            });
        }
        .width('92%')
        .padding({ left: 16, right: 12, top: 10, bottom: 10 })
        .margin({ bottom: 8 })
        .borderRadius(14)
        .backgroundColor('#18181B')
        .alignItems(VerticalAlign.Center);
      }
      if (this.commandPaletteVisible && this.canOpenCommandPalette()) {
        Column() {
          WorkspaceCommandPalette({
            onDismiss: (): void => { this.dismissCommandPalette(); },
            onSelect: (id: string): void => { this.chooseWorkspaceCommand(id); },
          });
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 8 });
      }
      if (this.showsWorkspaceTabs() && !this.isWideLayout()) {
        this.WorkspaceTabs();
      }
    }
    .width('100%')
    .height('100%')
    .padding({
      top: this.isImmersiveThreadScreen() ? 0 : this.safeAreaTopVp,
      bottom: this.isImmersiveThreadScreen() ? 0 : this.safeAreaBottomVp,
    })
    .backgroundColor(this.appearanceDark || this.appearanceEpoch >= 0 ? IosTheme.SCREEN_BG : IosTheme.SCREEN_BG)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM]);
    if (this.isWideLayout() && (this.projectPickerVisible || (this.environmentPickerVisible && this.draftVisible))) {
      // Split view: pickers cover the window (iOS workspace overlay routes); the draft column stays mounted below.
      Column() {
        Stack({ alignContent: Alignment.TopStart }) {
          this.DraftFlowContent(false, true);
        }
        .width('100%')
        .height('100%');
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.safeAreaTopVp, bottom: this.safeAreaBottomVp })
      .backgroundColor(IosTheme.SCREEN_BG);
    }
    this.ThreadPullRequestsSheet();
    this.LinkedPullRequestOverlay();
    if (this.isWideLayout() && this.isWideSidebarHidden() && this.showsWorkspaceTabs()) {
      // Sidebar hidden: iOS draws the same bar over the page at the column's width (WorkspaceTabDock.ios.tsx:28-30, 54-56).
      Column() {
        this.WorkspaceTabs();
      }
      .width(this.wideSidebarWidth())
      .height('100%')
      .padding({ bottom: this.safeAreaBottomVp })
      .justifyContent(FlexAlign.End)
      .hitTestBehavior(HitTestMode.Transparent);
    }
    }
    .width('100%')
    .height('100%');
  }

}
