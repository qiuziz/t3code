import {
  IOS_THREAD_HEADER_FONT_SIZE, threadBodyFontVp, threadOwnedSystemInset, THREAD_SYSTEM_FONT_SCALE_KEY,
} from './components/ThreadChromePresentation';
import { pasteboard } from '@kit.BasicServicesKit';
import { closeVisibleNotificationThread, openVisibleNotificationThread,
  updateVisibleNotificationThread } from '../push/NotificationPresentation';
import { parseChangeRequestLink } from './components/ChangeRequestLink';
import { GuestShareReview } from './components/GuestShareModel';
import { BackgroundWorkItem, BackgroundWorkLine, presentBackgroundWorkLine } from './components/BackgroundWorkModel';
import { type McpRpcCaller } from './components/McpAppHostBridge';
import { KeyCode } from '@kit.InputKit';
import { LengthMetrics } from '@kit.ArkUI';
import {
  PendingRuntimeRequestView,
  ProposedPlanView,
  QueuedRunView,
  ThreadAttachment,
  ThreadMessage,
  ThreadTurnItemDetailOutcome,
  TodoStepView,
} from '../state/ThreadStore';
import {
  formatErrorMessage,
  formatThreadStatusLabel,
  isThreadActiveStatus,
} from '../model/ViewModels';
import {
  PendingUserInputCard,
  PendingApprovalCard,
} from './components/ThreadInteractiveCards';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
import {
  ComposerActionButton,
  ComposerActionPresentation,
  ComposerFollowUpBehavior,
  resolveComposerActionState,
} from './components/ComposerActionButton';
import { VoiceInputButton } from './components/VoiceInputButton';
import { VoiceDraftSnapshot } from '../voice/VoiceInputTypes';
import { ComposerAttachmentButton } from './components/ComposerAttachmentButton';
import {
  ComposerContextChipItem,
  ComposerContextChips,
} from './components/ComposerContextChips';
import {
  ComposerModelControl,
  ModelOptionItem,
  ModelSelectionPayload,
  formatCompactTokenCount,
  resolveCurrentModelOption,
} from './components/ComposerModelControl';
import { ComposerSurface, ComposerTokens } from './components/ComposerSurface';
import { ModelPickerSheet } from './components/ModelPickerSheet';
import {
  FeedbackRequestCard,
  LinkRequestCard,
  SecretRequestCard,
  ThreadAgentsSheet,
} from './components/RuntimeRequestCards';
import {
  SubagentPillSegment,
  SubagentRowItem,
  extractTurnSubagents,
  resolveSubagentPillSegment,
} from './components/SubagentPresentation';
import {
  ComposerSlashItem,
  ComposerSlashSheet,
  slashInsertionText,
  insertLeadingSlashSkill,
  slashPopoverMode,
  shouldShowSlashPopover,
} from './components/ComposerSlashSheet';
import { ThreadHeaderActions } from './components/ThreadHeaderActions';
import {
  ProjectScriptView,
  TerminalSessionSummaryView,
  ThreadHeaderTerminalButton,
} from './components/ThreadHeaderTerminalMenu';
import { ThreadAttachmentPreviewModal } from './components/ThreadAttachmentPreviewModal';
import { ThreadHeaderStore } from '../state/ThreadHeaderStore';
import {
  AssistantMessageView,
  type AttachmentUrlResolver,
  type MarkdownMediaUrlResolver,
  ScrollToBottomButton,
  SystemMessageView,
  ThreadDetailFetchState,
  ThreadRunFoldRow,
  ThreadThinkingRow,
  ThreadThoughtGroup,
  ThreadTimelineDataSource,
  ThreadTimelineItem,
  ThreadTimelineOptions,
  ThreadContextDivider,
  ThreadNotificationRow,
  ProposedPlanCard,
  ThreadRequestCard,
  ThreadSubagentCard,
  ThreadSubagentGroupCard,
  ViewedImagesGrid,
  ThreadWorkGroupRow,
  ThreadWorkRow,
  UserMessageBubble,
  buildThreadTimeline,
} from './components/ThreadViewComponents';
import { ThreadHtmlWebPreview } from './components/ThreadHtmlWebPreview';
import { ThreadFileImagePreview } from './components/ThreadFileImagePreview';
import { ThreadSettingsSheet } from './components/ThreadSettingsSheet';
import { finishThreadMessageJump, pendingThreadMessageJump, subscribeThreadMessageJump } from '../model/ThreadMessageJump';
import { ThreadTunnelPreviewModal, extractPreviewUrlsFromText } from './components/ThreadTunnelPreviewModal';
import {
  ThreadScrollAnchor,
  ThreadScrollTarget,
  resolveThreadScrollTarget,
  threadScrollKey,
  threadScrollMemory,
} from './ThreadScrollPosition';

function addUniqueValue(values: string[], value: string): string[] {
  if (value.length === 0 || values.indexOf(value) >= 0) {
    return values.slice();
  }
  const next: string[] = values.slice();
  next.push(value);
  return next;
}

function removeValue(values: string[], value: string): string[] {
  const next: string[] = [];
  for (let i: number = 0; i < values.length; i++) {
    if (values[i] !== value) {
      next.push(values[i]);
    }
  }
  return next;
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

@Component
export struct ThreadView {
  @Prop backgroundWork: BackgroundWorkItem[] = [];
  @Prop @Watch('onGuestShareEpochChanged') guestShareConnectionEpoch: number = 0;
  onReviewGuestShare: ((threadId: string) => Promise<GuestShareReview>) | null = null;
  onCreateGuestShare: ((threadId: string, hostname: string, active: boolean) => Promise<string>) | null = null;
  @State guestShareSheetVisible: boolean = false;
  @State guestShareLoading: boolean = false;
  @State guestShareCreating: boolean = false;
  @State guestShareReview: GuestShareReview | null = null;
  @State guestShareInviteUrl: string = '';
  @State guestShareError: string = '';
  @State guestShareCopied: boolean = false;
  private guestShareNonce: number = 0;
  private notificationThreadLease: number = 0;
  @Prop @Watch('onThreadChanged') threadId: string = '';
  @Prop threadTitle: string = 'Thread';
  @Prop @Watch('onThreadStatusChanged') threadStatus: string = 'idle';
  @Prop @Watch('onMessagesUpdated') messages: ThreadMessage[] = [];
  @Prop loading: boolean = false;
  @Prop @Watch('onCanStopChanged') canStop: boolean = false;
  /** The store already dispatched the stop and is waiting for the server to settle. */
  @Prop @Watch('onCanStopChanged') stopPending: boolean = false;
  @Prop hasMoreHistory: boolean = false;
  @Prop disconnected: boolean = false;
  /** iOS connectionRetryLabel: "Retrying connection…" after a failed attempt, else "Reconnecting…"; empty when not retrying. */
  @Prop connectionRetryLabel: string = '';
  @Prop errorMessage: string = '';
  @Prop showBackButton: boolean = false;
  @Prop foldableEdgeGlass: boolean = false;
  @Prop workspaceOwnsSystemInsets: boolean = false;
  /** Wide split: iOS puts the sidebar toggle in the content header as an icon (useSidebarToggle.ts:7-23). */
  sidebarToggleVisible: boolean = false;
  /** Width of this pane in vp, for the wide split's centred reading column. */
  @State paneWidthVp: number = 0;
  sidebarCollapsed: boolean = false;
  onToggleSidebar: () => void = (): void => {};
  /** The project the thread belongs to; shown under the title. */
  @Prop projectLabel: string = '';
  /** The host the thread runs on; shown under the title. */
  @Prop hostLabel: string = '';
  /** The connected environment; scroll memory and cached rows are scoped to it. */
  @Prop @Watch('onEnvironmentChanged') environmentId: string = '';

  // TODO(W-C): Wire these props from ThreadStore / Index.ets; defaults preserve existing callers.
  @Prop modelOptions: ModelOptionItem[] = [];
  @Prop slashItems: ComposerSlashItem[] = [];
  onOpenSlashCatalog: () => void = (): void => {};
  @Prop @Watch('onModelSelectionPropChanged') currentModelSelection: ModelSelectionPayload | null = null;
  /** iOS reportedSelection from providerThreads nativeMetadata. */
  @Prop reportedModelSelection: ModelSelectionPayload | null = null;
  /** Absolute http base for minting html_render attachment URLs. */
  @Prop htmlPreviewHttpBaseUrl: string = '';
  resolveHtmlAttachmentUrl: (attachmentId: string, fileName: string) => Promise<string | null> =
    async (_attachmentId: string, _fileName: string): Promise<string | null> => null;
  mcpRpc: McpRpcCaller | null = null;
  @Prop @Watch('onRuntimeModePropChanged') runtimeMode: string = 'approval-required';
  @Prop usesLargeControls: boolean = false;
  @Prop canOperateThread: boolean = true;
  @Prop canSteerActiveTurn: boolean = false;
  @Prop followUpBehavior: ComposerFollowUpBehavior = 'queue';
  @Prop canResumeQueue: boolean = false;
  @Prop queueCount: number = 0;
  @Prop compactBeforeSendTokens: number = 0;
  @Prop keepFullHistory: boolean = false;
  @Prop contextChips: ComposerContextChipItem[] = [];
  @Prop supportsFiles: boolean = true;
  @Prop pendingRuntimeRequests: PendingRuntimeRequestView[] = [];
  @Prop proposedPlan: ProposedPlanView | null = null;
  @Prop todoSteps: TodoStepView[] = [];
  @Prop queuedRuns: QueuedRunView[] = [];
  @Prop canOpenReview: boolean = false;
  @Prop canOpenTerminal: boolean = false;
  @Prop projectId: string = '';
  @Prop projectScripts: ProjectScriptView[] = [];
  @Prop terminalSessions: TerminalSessionSummaryView[] = [];
  @Prop activeTerminalId: string = '';
  /** The branch the thread shell reports; the top bar uses it until live VCS status lands. */
  @Prop threadBranch: string = '';
  /** The thread's workspace root; the top bar's Git menu watches VCS status for it. */
  @Prop threadWorkspaceRoot: string = '';
  @Prop filesVisible: boolean = false;
  @Prop connectionEpoch: number = 0;
  @Prop isSettled: boolean = false;
  @Prop @Watch('onInitialDraftTextChanged') initialDraftText: string = '';
  /** Armed by /clear; next send starts a fresh provider session. */
  @Prop freshSessionPending: boolean = false;

  @State draftText: string = '';
  @State sending: boolean = false;
  @State stopping: boolean = false;
  @State resumingQueue: boolean = false;
  @State localError: string = '';
  @State isAtBottom: boolean = true;
  @State showScrollToBottom: boolean = false;
  @State loadingOlderHistory: boolean = false;
  @StorageProp('t3SafeAreaTopVp') safeAreaTopVp: number = 38;
  @StorageProp('t3SafeAreaBottomVp') safeAreaBottomVp: number = 28;
  @State topOverlayHeight: number = 104;
  @State bottomOverlayHeight: number = 88;
  /** iOS keeps the feed invisible until its first position settles; this is that window. */
  @State scrollRestoring: boolean = false;
  @State editorFocused: boolean = false;
  @StorageProp(THREAD_SYSTEM_FONT_SCALE_KEY) threadSystemFontScale: number = 1;
  /** Mirrored expand flag so draft-driven expand can animate like focus. */
  @State composerChromeExpanded: boolean = false;
  @State showModelPicker: boolean = false;
  @State showAgentsSheet: boolean = false;
  @State showThreadSettingsSheet: boolean = false;
  @State showTunnelPreviewSheet: boolean = false;
  @State tunnelPreviewInitialUrl: string = '';
  @State previewImageUrl: string = '';
  @State previewImageTitle: string = '';
  @State showSlashSheet: boolean = false;
  @State localModelSelection: ModelSelectionPayload | null = null;
  @State localRuntimeMode: string = 'approval-required';
  // Expansion lives here so list updates during streaming do not reset it.
  @State expandedRunKeys: string[] = [];
  @State collapsedRunKeys: string[] = [];
  @State expandedGroupKeys: string[] = [];
  @State expandedWorkRowIds: string[] = [];
  @State expandedThoughtIds: string[] = [];
  @State collapsedThoughtIds: string[] = [];
  @State voiceActive: boolean = false;
  @State voiceBusy: boolean = false;
  @State voiceError: string = '';
  @State previewAttachment: ThreadAttachment | null = null;

  onBack: () => void = (): void => {};
  onOpenFiles: () => void = (): void => {};
  onOpenFilePath: (path: string) => void = (_path: string): void => {};
  onOpenReview: (mode: string) => void = (_mode: string): void => {};
  onOpenTerminal: (itemId: string) => void = (_itemId: string): void => {};
  onOpenTerminalSession: (terminalId: string) => void = (_terminalId: string): void => {};
  onOpenNewTerminal: () => void = (): void => {};
  onRunProjectScript: (script: ProjectScriptView) => void = (_script: ProjectScriptView): void => {};
  onOpenPullRequest: (url: string) => void = (_url: string): void => {};
  resolveAttachmentUrl: AttachmentUrlResolver | null = null;
  resolveMarkdownMediaUrl: MarkdownMediaUrlResolver | null = null;
  /** Writes a plan into the thread's workspace via projects.writeFile (iOS ProposedPlanCard.tsx:32-58). */
  savePlanToWorkspace: ((relativePath: string, contents: string) => Promise<string>) | null = null;
  /** Opens a nested subagent child thread (iOS SubagentRow). */
  onOpenSubagentThread: ((threadId: string) => void) | null = null;
  /** Thread title by id; an agent message names its sender thread (iOS ThreadFeed.tsx:1777-1781). */
  resolveThreadTitle: ((threadId: string) => string) | null = null;
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};
  onSendMessage: (text: string) => Promise<void> = async (_text: string): Promise<void> => {};
  onSendFollowUp: ((text: string, mode: ComposerFollowUpBehavior) => Promise<void>) | null = null;
  onStopThread: () => Promise<void> = async (): Promise<void> => {};
  onResumeQueue: () => Promise<void> = async (): Promise<void> => {};
  onRespondApproval: (requestId: string, decision: string, feedback: string) => Promise<void> =
    async (): Promise<void> => {};
  onRespondUserInput: (requestId: string, answers: Record<string, Object>) => Promise<void> =
    async (): Promise<void> => {};
  onDismissUserInput: (requestId: string) => Promise<void> = async (): Promise<void> => {};
  onImplementPlan: (planId: string) => Promise<void> = async (): Promise<void> => {};
  onSteerQueuedRun: (runId: string) => Promise<void> = async (): Promise<void> => {};
  onEditQueuedRun: (runId: string, text: string) => Promise<void> = async (): Promise<void> => {};
  onCancelQueuedRun: (runId: string) => Promise<void> = async (): Promise<void> => {};
  onForkAssistantMessage: (runId: string) => void = (_runId: string): void => {};
  onSettleToggle: () => void = (): void => {};
  onArchiveThread: () => void = (): void => {};
  onDraftTextChange: (text: string) => void = (_text: string): void => {};
  onDismissFreshSession: () => void = (): void => {};
  onLoadOlderHistory: () => Promise<void> = async (): Promise<void> => {};
  onLoadTurnItemDetail: (
    displayThreadId: string,
    requestThreadId: string,
    itemId: string,
    revision: string,
  ) => Promise<ThreadTurnItemDetailOutcome> = async (): Promise<ThreadTurnItemDetailOutcome> => {
    return { status: 'unavailable' };
  };
  onSelectModel: (selection: object) => void = (_selection: object): void => {};
  onUpdateRuntimeMode: (mode: string) => void = (_mode: string): void => {};
  onToggleFavoriteModel: (option: ModelOptionItem) => void = (_option: ModelOptionItem): void => {};
  onToggleHiddenModel: (option: ModelOptionItem) => void = (_option: ModelOptionItem): void => {};
  onRefreshModelCatalog: () => void = (): void => {};
  onToggleKeepFullHistory: () => void = (): void => {};
  onPickMedia: () => Promise<void> = async (): Promise<void> => {};
  onPickFiles: () => Promise<void> = async (): Promise<void> => {};
  onPressContextChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};
  onRemoveContextChip: (chip: ComposerContextChipItem) => void = (_chip: ComposerContextChipItem): void => {};

  /** Not @Prop: a class instance passed at construction; the props drive reloads. */
  threadHeaderStore: ThreadHeaderStore | null = null;
  resolveThreadHeaderStore: () => ThreadHeaderStore | null =
    (): ThreadHeaderStore | null => this.threadHeaderStore;

  private readonly scroller: Scroller = new Scroller();
  private readonly timelineDataSource: ThreadTimelineDataSource = new ThreadTimelineDataSource();
  private unsubscribeMessageJump: (() => void) | null = null;
  private readonly detailState: ThreadDetailFetchState = new ThreadDetailFetchState();
  private readonly draftController: TextAreaController = new TextAreaController();
  // -1 until the editor reports a caret; dictation then appends instead of replacing the start.
  private draftSelectionStart: number = -1;
  private draftSelectionEnd: number = -1;
  private pendingVoiceCaret: number = -1;
  private userScrolledUp: boolean = false;
  private lastSyncedInitialDraft: string = '';
  private lastEmittedDraftText: string = '';
  // Bumped when a send/stop/resume starts or the component switches threads. A
  // callback may finish after the user left the thread; only the newest request
  // may clear state or show an error for the thread still on screen.
  private sendRequestVersion: number = 0;
  private stopRequestVersion: number = 0;
  private resumeRequestVersion: number = 0;

  // Scroll memory keyed by environment and thread; rows are addressed by id.
  private activeScrollKey: string = '';
  private activeThreadId: string = '';
  private visibleStartIndex: number = -1;
  private followingEnd: boolean = true;
  private restorePending: boolean = false;
  private restoreAnchor: ThreadScrollAnchor | null = null;
  private restorePassCount: number = 0;
  private restorePassTimer: number = -1;
  private restoreDeadlineTimer: number = -1;
  private lastSavedAnchorRowId: string = '';
  private lastSavedAnchorOffset: number = -1;
  private lastSavedAnchorAtEnd: boolean = true;
  private pendingHistoryAnchor: ThreadScrollAnchor | null = null;
  private historyRowCount: number = 0;
  private historyFirstRowId: string = '';
  private historyRequestId: number = 0;
  private reloadAnchor: ThreadScrollAnchor | null = null;
  private reloadAnchorTimer: number = -1;
  /** Which thread the data source currently holds; a switch is not a cache splice. */
  private timelineThreadId: string = '';

  /** The project and host name iOS puts under the thread title. */
  private subtitleText(): string {
    if (this.disconnected && this.connectionRetryLabel.length > 0) {
      return this.connectionRetryLabel;
    }
    const project: string = this.projectLabel.trim();
    const host: string = this.hostLabel.trim();
    if (project.length > 0 && host.length > 0) {
      return `${project} · ${host}`;
    }
    if (project.length > 0) {
      return project;
    }
    if (host.length > 0) {
      return host;
    }
    return formatThreadStatusLabel(this.threadStatus);
  }

  private isThreadWorking(): boolean {
    return this.canStop || isThreadActiveStatus(this.threadStatus);
  }

  /** iOS providerStarting: preparing/queued/starting before the first turn item streams. */
  private isProviderStartingPhase(): boolean {
    const status: string = this.threadStatus;
    return status === 'preparing' || status === 'queued' || status === 'starting';
  }

  private providerStartingDriver(): string {
    if (!this.isProviderStartingPhase()) {
      return '';
    }
    const option: ModelOptionItem | null = this.activeModelOption();
    if (option === null) {
      return '';
    }
    return option.providerDriver;
  }

  private providerStartingLabel(): string {
    if (!this.isProviderStartingPhase()) {
      return '';
    }
    const option: ModelOptionItem | null = this.activeModelOption();
    let name: string = '';
    if (option !== null) {
      if (option.providerLabel.length > 0) {
        name = option.providerLabel;
      } else if (option.providerDriver.length > 0) {
        name = option.providerDriver;
      }
    }
    if (name.length === 0) {
      return 'Starting…';
    }
    // iOS threadExecution: "Starting {provider}"
    return `Starting ${name}`;
  }

  /**
   * Rebuilds the flat feed rows. The list data source only notifies the rows that
   * actually changed, so a streaming turn item does not reload a long history.
   */
  private refreshTimeline(): void {
    const options: ThreadTimelineOptions = {
      threadActive: this.isThreadWorking(),
      expandedRunKeys: this.expandedRunKeys,
      collapsedRunKeys: this.collapsedRunKeys,
      expandedGroupKeys: this.expandedGroupKeys,
      expandedRowIds: this.expandedWorkRowIds,
      expandedThoughtIds: this.expandedThoughtIds,
      collapsedThoughtIds: this.collapsedThoughtIds,
      detailLoadingIds: this.detailState.loading(),
      detailErrors: this.detailState.errors(),
      detailMissingIds: this.detailState.missing(),
      detailAppliedIds: this.detailState.applied(),
    };
    const rows: ThreadTimelineItem[] = buildThreadTimeline(this.messages, options);
    // A different first row means the feed was spliced (cache/live or older history).
    // Keep the reader's row instead of letting the reload put a new one under the top.
    const sameThread: boolean = this.timelineThreadId === this.threadId;
    const previousCount: number = this.timelineDataSource.totalCount();
    const previousFirst: string = previousCount > 0 ? this.timelineDataSource.getData(0).id : '';
    const nextFirst: string = rows.length > 0 ? rows[0].id : '';
    const splicedAnchor: ThreadScrollAnchor | null = sameThread &&
      previousFirst.length > 0 &&
      nextFirst.length > 0 &&
      previousFirst !== nextFirst &&
      !this.followingEnd &&
      !this.scrollRestoring
      ? this.captureScrollAnchor()
      : null;
    this.timelineThreadId = this.threadId;
    this.timelineDataSource.replaceData(rows);
    this.applyPendingMessageJump();
    if (splicedAnchor !== null) {
      this.scheduleReloadAnchor(splicedAnchor);
    }
  }

  /**
   * Starts the on-demand body read for every open row that still says its body was
   * withheld. Both the state object and the store dedupe in-flight work, so this can
   * run after every message update without asking twice.
   */
  private ensureDetailFetches(): void {
    if (this.disconnected || this.threadId.length === 0) {
      return;
    }
    for (let i: number = 0; i < this.messages.length; i++) {
      const message: ThreadMessage = this.messages[i];
      const revision: string = this.detailState.next(
        this.threadId,
        message,
        this.expandedWorkRowIds.indexOf(message.id) >= 0,
      );
      if (revision.length === 0) {
        continue;
      }
      const requestThreadId: string = message.sourceThreadId !== undefined &&
        message.sourceThreadId.length > 0
        ? message.sourceThreadId
        : this.threadId;
      this.startDetailFetch(this.threadId, requestThreadId, message.id, revision);
    }
  }

  private startDetailFetch(
    displayThreadId: string,
    requestThreadId: string,
    itemId: string,
    revision: string,
  ): void {
    this.detailState.begin(displayThreadId, itemId, revision);
    this.refreshTimeline();
    this.onLoadTurnItemDetail(displayThreadId, requestThreadId, itemId, revision)
      .then((outcome: ThreadTurnItemDetailOutcome) => {
        if (this.threadId !== displayThreadId) {
          return;
        }
        const error: string = outcome.message !== undefined ? outcome.message : '';
        this.detailState.finish(displayThreadId, itemId, revision, outcome.status, error);
        this.refreshTimeline();
        if (outcome.status !== 'unavailable') {
          // An unavailable store/thread retries on the next message update, not now.
          this.ensureDetailFetches();
        }
      }).catch((caught: Object) => {
        if (this.threadId !== displayThreadId) {
          return;
        }
        this.detailState.finish(displayThreadId, itemId, revision, 'error', formatErrorMessage(caught));
        this.refreshTimeline();
        this.ensureDetailFetches();
      });
  }

  private toggleRun(runKey: string, currentlyExpanded: boolean): void {
    if (runKey.length === 0) {
      return;
    }
    if (currentlyExpanded) {
      this.expandedRunKeys = removeValue(this.expandedRunKeys, runKey);
      this.collapsedRunKeys = addUniqueValue(this.collapsedRunKeys, runKey);
    } else {
      this.collapsedRunKeys = removeValue(this.collapsedRunKeys, runKey);
      this.expandedRunKeys = addUniqueValue(this.expandedRunKeys, runKey);
    }
    this.refreshTimeline();
  }

  private toggleWorkGroup(runKey: string, currentlyExpanded: boolean): void {
    if (runKey.length === 0) {
      return;
    }
    this.expandedGroupKeys = currentlyExpanded
      ? removeValue(this.expandedGroupKeys, runKey)
      : addUniqueValue(this.expandedGroupKeys, runKey);
    this.refreshTimeline();
  }

  private toggleWorkRow(rowId: string, currentlyExpanded: boolean): void {
    if (rowId.length === 0) {
      return;
    }
    this.expandedWorkRowIds = currentlyExpanded
      ? removeValue(this.expandedWorkRowIds, rowId)
      : addUniqueValue(this.expandedWorkRowIds, rowId);
    this.refreshTimeline();
    this.ensureDetailFetches();
  }

  private toggleThoughtGroup(thoughtId: string, currentlyExpanded: boolean): void {
    if (thoughtId.length === 0) {
      return;
    }
    if (currentlyExpanded) {
      this.expandedThoughtIds = removeValue(this.expandedThoughtIds, thoughtId);
      this.collapsedThoughtIds = addUniqueValue(this.collapsedThoughtIds, thoughtId);
    } else {
      this.collapsedThoughtIds = removeValue(this.collapsedThoughtIds, thoughtId);
      this.expandedThoughtIds = addUniqueValue(this.expandedThoughtIds, thoughtId);
    }
    this.refreshTimeline();
  }

  private openAttachmentPreview(attachment: ThreadAttachment): void {
    this.previewAttachment = attachment;
  }

  private openSubagentThread(threadId: string): void {
    const id: string = threadId.trim();
    if (id.length === 0) {
      return;
    }
    const handler = this.onOpenSubagentThread;
    if (handler !== null) {
      handler(id);
    }
  }

  private handleInnerBack(): boolean {
    if (this.previewAttachment !== null) {
      this.previewAttachment = null;
      return true;
    }
    if (this.showSlashSheet) {
      this.showSlashSheet = false;
      return true;
    }
    if (this.showModelPicker) {
      this.showModelPicker = false;
      return true;
    }
    return false;
  }

  aboutToAppear(): void {
    this.notificationThreadLease = openVisibleNotificationThread(this.environmentId, this.threadId);
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.localModelSelection = this.currentModelSelection;
    this.localRuntimeMode = this.runtimeMode;
    this.lastSyncedInitialDraft = this.initialDraftText;
    this.draftText = this.initialDraftText;
    this.lastEmittedDraftText = this.initialDraftText;
    this.syncComposerChromeExpanded(false);
    this.draftSelectionStart = this.initialDraftText.length;
    this.draftSelectionEnd = this.initialDraftText.length;
    this.beginScrollSession();
    this.refreshTimeline();
    this.ensureDetailFetches();
    this.resumeScrollRestore();
    this.unsubscribeMessageJump = subscribeThreadMessageJump((): void => {
      // A newer request owns scrolling even while its earlier page is not loaded.
      this.messageJumpGeneration += 1;
      this.applyPendingMessageJump();
    });
    this.applyPendingMessageJump();
  }

  aboutToDisappear(): void {
    closeVisibleNotificationThread(this.notificationThreadLease);
    this.notificationThreadLease = 0;
    this.messageJumpGeneration += 1;
    this.registerBackHandler(null);
    if (this.unsubscribeMessageJump !== null) {
      this.unsubscribeMessageJump();
      this.unsubscribeMessageJump = null;
    }
    this.persistScrollAnchor();
    this.cancelScrollTimers();
  }

  onInitialDraftTextChanged(): void {
    if (this.initialDraftText !== this.lastSyncedInitialDraft) {
      this.lastSyncedInitialDraft = this.initialDraftText;
      if (this.initialDraftText !== this.lastEmittedDraftText) {
        this.draftText = this.initialDraftText;
        this.lastEmittedDraftText = this.initialDraftText;
        this.draftSelectionStart = this.initialDraftText.length;
        this.draftSelectionEnd = this.initialDraftText.length;
        this.syncComposerChromeExpanded(false);
      }
    }
  }

  /** Open Glass command/skill popover from / or $ (iOS ComposerCommandPopover), not from +. */
  private syncSlashSheetFromDraft(value: string): void {
    const open: boolean = shouldShowSlashPopover(value);
    if (open) {
      if (!this.showSlashSheet && value.startsWith('/') && !this.disconnected) {
        this.onOpenSlashCatalog();
      }
      this.showSlashSheet = true;
    } else if (this.showSlashSheet) {
      this.showSlashSheet = false;
    }
  }

  private emitDraftTextIfChanged(text: string): void {
    if (text !== this.lastEmittedDraftText) {
      this.lastEmittedDraftText = text;
      this.onDraftTextChange(text);
    }
  }

  onModelSelectionPropChanged(): void {
    this.localModelSelection = this.currentModelSelection;
  }

  onRuntimeModePropChanged(): void {
    this.localRuntimeMode = this.runtimeMode;
  }

  onThreadStatusChanged(): void {
    this.refreshTimeline();
  }

  onCanStopChanged(): void {
    this.refreshTimeline();
  }

  /** The same thread id on another host is a different history; never reuse its anchor. */
  onEnvironmentChanged(): void {
    updateVisibleNotificationThread(this.notificationThreadLease, this.environmentId, this.threadId);
    this.messageJumpGeneration += 1;
    if (this.activeThreadId !== this.threadId) {
      return;
    }
    this.previewAttachment = null;
    this.persistScrollAnchor();
    this.cancelScrollTimers();
    this.beginScrollSession();
    this.refreshTimeline();
    this.resumeScrollRestore();
  }

  onThreadChanged(): void {
    updateVisibleNotificationThread(this.notificationThreadLease, this.environmentId, this.threadId);
    this.messageJumpGeneration += 1;
    this.clearGuestShare();
    // The prop already names the new thread; save the old one under its own key first.
    this.previewAttachment = null;
    this.persistScrollAnchor();
    this.cancelScrollTimers();
    this.localError = '';
    this.voiceError = '';
    this.expandedRunKeys = [];
    this.collapsedRunKeys = [];
    this.expandedGroupKeys = [];
    this.expandedWorkRowIds = [];
    this.expandedThoughtIds = [];
    this.collapsedThoughtIds = [];
    this.detailState.reset();
    this.resetComposerInFlight();
    this.localModelSelection = this.currentModelSelection;
    this.localRuntimeMode = this.runtimeMode;
    this.lastSyncedInitialDraft = this.initialDraftText;
    this.draftText = this.initialDraftText;
    this.lastEmittedDraftText = this.initialDraftText;
    this.draftSelectionStart = this.initialDraftText.length;
    this.draftSelectionEnd = this.initialDraftText.length;
    this.beginScrollSession();
    this.refreshTimeline();
    this.ensureDetailFetches();
    this.resumeScrollRestore();
  }

  onMessagesUpdated(): void {
    // A prop can land before the matching thread watch; that watch owns the rebuild.
    if (this.activeThreadId !== this.threadId) {
      return;
    }
    this.refreshTimeline();
    this.ensureDetailFetches();
    if (this.messages.length === 0) {
      this.showScrollToBottom = false;
      return;
    }
    if (this.restorePending) {
      if (this.scrollRestoring) {
        this.scheduleRestorePass(0);
      } else {
        this.resumeScrollRestore();
      }
      return;
    }
    if (this.pendingHistoryAnchor !== null) {
      this.applyHistoryAnchor();
    }
    if (this.followingEnd) {
      this.scrollToBottomDeferred();
    }
  }

  /**
   * iOS opens a thread at the end, but a thread the reader left mid-history reopens on
   * the same row. Either way the position is resolved by row id and applied before the
   * feed is revealed, so cached rows never flash at the top and then jump.
   */
  private beginScrollSession(): void {
    this.activeThreadId = this.threadId;
    this.activeScrollKey = this.threadId.length > 0
      ? threadScrollKey(this.environmentId, this.threadId)
      : '';
    this.visibleStartIndex = -1;
    this.restoreAnchor = this.activeScrollKey.length > 0
      ? threadScrollMemory.read(this.activeScrollKey)
      : null;
    this.restorePending = this.threadId.length > 0;
    this.restorePassCount = 0;
    this.scrollRestoring = false;
    this.followingEnd = this.restoreAnchor === null ? true : this.restoreAnchor.atEnd;
    this.userScrolledUp = !this.followingEnd;
    this.isAtBottom = this.followingEnd;
    this.showScrollToBottom = false;
    this.lastSavedAnchorRowId = '';
    this.lastSavedAnchorOffset = -1;
    this.lastSavedAnchorAtEnd = true;
  }

  private resumeScrollRestore(): void {
    if (!this.restorePending || this.timelineDataSource.totalCount() === 0) {
      return;
    }
    this.scrollRestoring = true;
    this.restorePassCount = 0;
    this.scheduleRestorePass(0);
    if (this.restoreDeadlineTimer < 0) {
      // iOS reveals the feed after at most a second even if end following stalls.
      this.restoreDeadlineTimer = setTimeout(() => {
        this.restoreDeadlineTimer = -1;
        this.finishScrollRestore();
      }, 600);
    }
  }

  private scheduleRestorePass(delay: number): void {
    if (!this.restorePending || this.restorePassTimer >= 0) {
      return;
    }
    this.restorePassTimer = setTimeout(() => {
      this.restorePassTimer = -1;
      this.runRestorePass();
    }, delay);
  }

  private runRestorePass(): void {
    if (!this.restorePending) {
      return;
    }
    const target: ThreadScrollTarget | null = resolveThreadScrollTarget(
      this.scrollRowIds(),
      this.restoreAnchor,
    );
    if (target === null) {
      this.finishScrollRestore();
      return;
    }
    this.applyScrollTarget(target);
    this.restorePassCount += 1;
    if (this.restorePassCount < 3) {
      // LazyForEach measures rows across frames; repeat until the reveal check passes.
      this.scheduleRestorePass(40);
      return;
    }
    this.restorePassTimer = setTimeout(() => {
      this.restorePassTimer = -1;
      this.maybeSettleRestore();
    }, 40);
  }

  private applyScrollTarget(target: ThreadScrollTarget): void {
    this.followingEnd = target.atEnd;
    this.userScrolledUp = !target.atEnd;
    this.isAtBottom = target.atEnd;
    this.scrollToTarget(target);
  }

  private scrollToTarget(target: ThreadScrollTarget): void {
    try {
      if (target.atEnd) {
        this.scroller.scrollEdge(Edge.Bottom);
        return;
      }
      this.scroller.scrollToIndex(this.listIndexForRow(target.index), false, ScrollAlign.START, {
        extraOffset: LengthMetrics.vp(target.offsetWithinRow),
      });
    } catch (_caught) {
      // The List is not mounted yet; the next pass retries.
    }
  }

  /** Reveals the feed once the remembered row or the end actually sits under the top. */
  private maybeSettleRestore(): void {
    if (!this.restorePending || !this.scrollRestoring) {
      return;
    }
    const target: ThreadScrollTarget | null = resolveThreadScrollTarget(
      this.scrollRowIds(),
      this.restoreAnchor,
    );
    if (target === null) {
      this.finishScrollRestore();
      return;
    }
    try {
      if (target.atEnd) {
        if (this.scroller.isAtEnd()) {
          this.finishScrollRestore();
        }
        return;
      }
      const rect: RectResult = this.scroller.getItemRect(this.listIndexForRow(target.index));
      const visibleOffset: number = rect.y < 0 ? -rect.y : 0;
      if (Math.abs(visibleOffset - target.offsetWithinRow) <= 2) {
        this.finishScrollRestore();
      }
    } catch (_caught) {
      // Not laid out yet; the pass timer or the deadline ends the window.
    }
  }

  /** Invalidates deferred scroll after a second jump, a route change or dismissal. */
  private messageJumpGeneration: number = 0;

  private findMessageJumpIndex(messageId: string): number {
    const rowId: string = 'message:' + messageId;
    for (let i: number = 0; i < this.timelineDataSource.totalCount(); i++) {
      const row: ThreadTimelineItem = this.timelineDataSource.getData(i);
      if (row.id === rowId || (row.message !== null && row.message.id === messageId)) {
        return i;
      }
    }
    return -1;
  }

  private applyPendingMessageJump(): void {
    const environmentId: string = this.environmentId;
    const threadId: string = this.threadId;
    if (this.activeThreadId !== threadId) {
      return;
    }
    const messageId: string | null = pendingThreadMessageJump(environmentId, threadId);
    if (messageId === null || this.timelineDataSource.totalCount() === 0) {
      return;
    }
    const index: number = this.findMessageJumpIndex(messageId);
    if (index < 0) {
      // Older rows can appear after the user chooses Load Earlier Activity.
      if (!this.loading && !this.hasMoreHistory) {
        finishThreadMessageJump(environmentId, threadId, messageId);
      }
      return;
    }
    this.messageJumpGeneration += 1;
    const generation: number = this.messageJumpGeneration;
    finishThreadMessageJump(environmentId, threadId, messageId);
    if (this.restorePending || this.scrollRestoring) {
      this.finishScrollRestore();
    }
    const target: ThreadScrollTarget = { index: index, offsetWithinRow: 0, atEnd: false };
    this.applyScrollTarget(target);
    // Lazy rows may relayout or prepend. Resolve the same message again, only
    // while the exact original route and jump still own the scroll.
    setTimeout((): void => {
      if (generation !== this.messageJumpGeneration || this.environmentId !== environmentId ||
        this.threadId !== threadId || this.activeThreadId !== threadId) {
        return;
      }
      const currentIndex: number = this.findMessageJumpIndex(messageId);
      if (currentIndex >= 0) {
        this.scrollToTarget({ index: currentIndex, offsetWithinRow: 0, atEnd: false });
      }
    }, 60);
  }

  private finishScrollRestore(): void {
    this.restorePending = false;
    this.restoreAnchor = null;
    this.restorePassCount = 0;
    this.scrollRestoring = false;
    this.showScrollToBottom = !this.followingEnd && this.timelineDataSource.totalCount() > 0;
    if (this.restorePassTimer >= 0) {
      clearTimeout(this.restorePassTimer);
      this.restorePassTimer = -1;
    }
    if (this.restoreDeadlineTimer >= 0) {
      clearTimeout(this.restoreDeadlineTimer);
      this.restoreDeadlineTimer = -1;
    }
    this.persistScrollAnchor();
  }

  private cancelScrollTimers(): void {
    if (this.restorePassTimer >= 0) {
      clearTimeout(this.restorePassTimer);
      this.restorePassTimer = -1;
    }
    if (this.restoreDeadlineTimer >= 0) {
      clearTimeout(this.restoreDeadlineTimer);
      this.restoreDeadlineTimer = -1;
    }
    if (this.reloadAnchorTimer >= 0) {
      clearTimeout(this.reloadAnchorTimer);
      this.reloadAnchorTimer = -1;
    }
    this.scrollRestoring = false;
    this.restorePending = false;
    this.restoreAnchor = null;
    this.reloadAnchor = null;
    this.pendingHistoryAnchor = null;
    this.historyRequestId += 1;
  }

  /**
   * The "Load earlier activity" control is the first List child when older history exists
   * (iOS ThreadFeedLoadEarlierControl sits at the top of the feed and scrolls away).
   */
  private loadEarlierOffset(): number {
    return this.hasMoreHistory ? 1 : 0;
  }

  private listIndexForRow(rowIndex: number): number {
    return rowIndex + this.loadEarlierOffset();
  }

  private rowIndexForListIndex(listIndex: number): number {
    const row: number = listIndex - this.loadEarlierOffset();
    return row < 0 ? 0 : row;
  }

  /** iOS ThreadFeedLoadEarlierControl (ThreadFeed.tsx:5274-5302): secondary Button with chevron.up (Button.tsx:41-73). */
  @Builder
  private LoadEarlierControl() {
    Row() {
      Row({ space: 8 }) {
        if (this.loadingOlderHistory) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(IosTheme.FOREGROUND_MUTED);
        } else {
          NativeIcon({ name: NativeIcons.CHEVRON_UP, glyphSize: 18, color: IosTheme.SECONDARY_FG });
        }
        Text(this.loadingOlderHistory ? 'Loading earlier activity…' : 'Load earlier activity')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.loadingOlderHistory ? IosTheme.FOREGROUND_MUTED : IosTheme.SECONDARY_FG)
          .maxLines(1);
      }
      .constraintSize({ minHeight: 44 })
      .padding({ left: 24, right: 24 })
      .borderRadius(22)
      .backgroundColor(this.loadingOlderHistory ? IosTheme.SUBTLE_STRONG_BG : IosTheme.SECONDARY_BG)
      .alignItems(VerticalAlign.Center)
      .justifyContent(FlexAlign.Center)
      // iOS ThreadFeed.tsx:5289 accessibilityLabel stays 'Load earlier activity' while loading.
      .accessibilityGroup(true)
      .accessibilityText('Load earlier activity')
      .onClick(() => {
        if (!this.loadingOlderHistory) {
          this.handleLoadOlderHistory();
        }
      });
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .padding({ left: 8, right: 8, bottom: 12 });
  }

  private scrollRowIds(): string[] {
    const ids: string[] = [];
    const count: number = this.timelineDataSource.totalCount();
    for (let i: number = 0; i < count; i++) {
      ids.push(this.timelineDataSource.getData(i).id);
    }
    return ids;
  }

  /** Anchors on the first visible row, which is still the row under the top edge. */
  private captureScrollAnchor(): ThreadScrollAnchor | null {
    const count: number = this.timelineDataSource.totalCount();
    if (count === 0) {
      return null;
    }
    if (this.followingEnd) {
      return {
        rowId: this.timelineDataSource.getData(count - 1).id,
        offsetWithinRow: 0,
        atEnd: true,
      };
    }
    let index: number = this.visibleStartIndex;
    if (index < 0 || index >= count) {
      return null;
    }
    let offset: number = 0;
    try {
      const rect: RectResult = this.scroller.getItemRect(this.listIndexForRow(index));
      offset = rect.y < 0 ? -rect.y : 0;
    } catch (_caught) {
      return null;
    }
    return {
      rowId: this.timelineDataSource.getData(index).id,
      offsetWithinRow: offset,
      atEnd: false,
    };
  }

  private persistScrollAnchor(): void {
    if (this.activeScrollKey.length === 0 || this.scrollRestoring) {
      return;
    }
    const anchor: ThreadScrollAnchor | null = this.captureScrollAnchor();
    if (anchor === null) {
      return;
    }
    const sameRow: boolean = anchor.rowId === this.lastSavedAnchorRowId;
    const sameEnd: boolean = anchor.atEnd === this.lastSavedAnchorAtEnd;
    if (sameRow && sameEnd && Math.abs(anchor.offsetWithinRow - this.lastSavedAnchorOffset) < 4) {
      return;
    }
    threadScrollMemory.save(this.activeScrollKey, anchor);
    this.lastSavedAnchorRowId = anchor.rowId;
    this.lastSavedAnchorOffset = anchor.offsetWithinRow;
    this.lastSavedAnchorAtEnd = anchor.atEnd;
  }

  private scheduleReloadAnchor(anchor: ThreadScrollAnchor): void {
    this.reloadAnchor = anchor;
    if (this.reloadAnchorTimer >= 0) {
      clearTimeout(this.reloadAnchorTimer);
    }
    this.reloadAnchorTimer = setTimeout(() => {
      this.reloadAnchorTimer = -1;
      this.applyReloadAnchor();
    }, 32);
  }

  /** A cache/live splice rebuilt the rows while the reader was above the end. */
  private applyReloadAnchor(): void {
    const anchor: ThreadScrollAnchor | null = this.reloadAnchor;
    if (anchor === null) {
      return;
    }
    this.reloadAnchor = null;
    const target: ThreadScrollTarget | null = resolveThreadScrollTarget(this.scrollRowIds(), anchor);
    if (target === null || target.atEnd) {
      // The row is gone from the cache; leave the reader where the list put them.
      return;
    }
    this.scrollToTarget(target);
  }

  private handleLoadOlderHistory(): void {
    // Loading history prepends rows, so hold the current row instead of the index.
    this.pendingHistoryAnchor = this.captureScrollAnchor();
    this.historyRowCount = this.timelineDataSource.totalCount();
    this.historyFirstRowId = this.historyRowCount > 0
      ? this.timelineDataSource.getData(0).id
      : '';
    this.historyRequestId += 1;
    const requestId: number = this.historyRequestId;
    // A load that returns nothing must not keep intercepting later message updates.
    setTimeout(() => {
      if (this.historyRequestId === requestId) {
        this.pendingHistoryAnchor = null;
      }
    }, 2000);
    this.loadingOlderHistory = true;
    this.onLoadOlderHistory().catch((_caught: Object) => {
      if (this.historyRequestId === requestId) {
        this.pendingHistoryAnchor = null;
      }
    }).finally(() => {
      if (this.historyRequestId === requestId) {
        this.loadingOlderHistory = false;
      }
    });
  }

  private applyHistoryAnchor(): void {
    const anchor: ThreadScrollAnchor | null = this.pendingHistoryAnchor;
    if (anchor === null) {
      return;
    }
    const count: number = this.timelineDataSource.totalCount();
    if (count <= this.historyRowCount) {
      return;
    }
    // Only a new first row means the older page was prepended; streamed appends wait.
    const firstRowId: string = this.timelineDataSource.getData(0).id;
    if (firstRowId === this.historyFirstRowId) {
      return;
    }
    this.pendingHistoryAnchor = null;
    // Wait one layout so the prepended rows are the ones the scroll is resolved against.
    this.scheduleReloadAnchor(anchor);
  }

  private scrollToBottomDeferred(): void {
    if (this.timelineDataSource.totalCount() === 0) {
      return;
    }
    this.scrollToBottomNow();
    // Follow up after LazyForEach lays out newly appended/streamed items.
    setTimeout(() => {
      if (this.followingEnd) {
        this.scrollToBottomNow();
      }
    }, 32);
  }

  private scrollToBottomNow(): void {
    try {
      this.scroller.scrollEdge(Edge.Bottom);
    } catch (_caught) {
      // Ignore scroll attempts before the List mounts.
    }
  }

  private handleScrollToBottomAction(): void {
    this.finishScrollRestore();
    this.followingEnd = true;
    this.userScrolledUp = false;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    this.scrollToBottomDeferred();
    this.persistScrollAnchor();
  }

  private async handleSendWithMode(followUpMode?: ComposerFollowUpBehavior): Promise<void> {
    const textToSend: string = this.draftText;
    const hasAttachment: boolean = this.attachmentChipCount() > 0;
    if ((textToSend.trim().length === 0 && !hasAttachment) ||
      this.sending || this.voiceBusy || this.disconnected || !this.canOperateThread) {
      return;
    }
    const sentThreadId: string = this.threadId;
    const requestVersion: number = ++this.sendRequestVersion;
    this.sending = true;
    this.localError = '';
    this.finishScrollRestore();
    this.followingEnd = true;
    this.userScrolledUp = false;
    this.isAtBottom = true;
    this.showScrollToBottom = false;
    // iOS clears the sent draft when the request starts; anything typed while the
    // request is in flight belongs to the next message and must survive.
    this.draftText = '';
    this.draftSelectionStart = 0;
    this.draftSelectionEnd = 0;
    this.emitDraftTextIfChanged('');
    try {
      if (followUpMode !== undefined && this.onSendFollowUp !== null) {
        await this.onSendFollowUp(textToSend, followUpMode);
      } else {
        await this.onSendMessage(textToSend);
      }
      if (requestVersion === this.sendRequestVersion && this.threadId === sentThreadId) {
        this.scrollToBottomDeferred();
      }
    } catch (caught) {
      if (requestVersion === this.sendRequestVersion && this.threadId === sentThreadId) {
        this.restoreSentDraft(textToSend);
        this.localError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (requestVersion === this.sendRequestVersion && this.threadId === sentThreadId) {
        this.sending = false;
      }
    }
  }

  /** Put a failed send back without dropping text typed while it was in flight. */
  private restoreSentDraft(sentText: string): void {
    if (sentText.length === 0) {
      return;
    }
    const merged: string = mergeComposerDraftText(this.draftText, sentText);
    this.draftText = merged;
    this.draftSelectionStart = merged.length;
    this.draftSelectionEnd = merged.length;
    this.emitDraftTextIfChanged(merged);
  }

  private backgroundWorkLine(): BackgroundWorkLine {
    return presentBackgroundWorkLine(this.backgroundWork) ?? { title: '', waiting: false, accessibilityLabel: '' };
  }

  // iOS ThreadDetailScreen.tsx:862-864: disabled when the thread cannot be operated or a Stop is pending.
  private backgroundStopDisabled(): boolean {
    return !this.canOperateThread || this.stopping || this.stopPending || this.disconnected;
  }

  private async handleStop(): Promise<void> {
    if (this.stopping || this.stopPending || this.disconnected || !this.canOperateThread) {
      return;
    }
    const stoppedThreadId: string = this.threadId;
    const requestVersion: number = ++this.stopRequestVersion;
    this.stopping = true;
    this.localError = '';
    try {
      await this.onStopThread();
    } catch (caught) {
      if (requestVersion === this.stopRequestVersion && this.threadId === stoppedThreadId) {
        this.localError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (requestVersion === this.stopRequestVersion && this.threadId === stoppedThreadId) {
        this.stopping = false;
      }
    }
  }

  private async handleResumeQueue(): Promise<void> {
    if (this.resumingQueue || this.disconnected || !this.canOperateThread) {
      return;
    }
    const resumedThreadId: string = this.threadId;
    const requestVersion: number = ++this.resumeRequestVersion;
    this.resumingQueue = true;
    this.localError = '';
    try {
      await this.onResumeQueue();
    } catch (caught) {
      if (requestVersion === this.resumeRequestVersion && this.threadId === resumedThreadId) {
        this.localError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (requestVersion === this.resumeRequestVersion && this.threadId === resumedThreadId) {
        this.resumingQueue = false;
      }
    }
  }

  /** A thread switch supersedes every composer callback from the old thread. */
  private resetComposerInFlight(): void {
    this.sendRequestVersion += 1;
    this.stopRequestVersion += 1;
    this.resumeRequestVersion += 1;
    this.sending = false;
    this.stopping = false;
    this.resumingQueue = false;
  }

  private attachmentChipCount(): number {
    let count: number = 0;
    for (let i: number = 0; i < this.contextChips.length; i++) {
      if (this.contextChips[i].kind === 'attachment') {
        count += 1;
      }
    }
    return count;
  }

  private computeActionState(): ComposerActionPresentation {
    const isRunning: boolean = this.canStop || this.stopping || this.stopPending ||
      isThreadActiveStatus(this.threadStatus);
    return resolveComposerActionState({
      draftText: this.draftText,
      attachmentCount: this.attachmentChipCount(),
      running: isRunning,
      canStopThread: this.canStop || this.stopping || this.stopPending,
      canSteerActiveTurn: this.canSteerActiveTurn,
      followUpBehavior: this.followUpBehavior,
      canResumeQueue: this.canResumeQueue,
      resumingQueue: this.resumingQueue,
      editingQueuedMessage: false,
      deliveryDeferred: this.queueCount > 0,
      canOperateThread: this.canOperateThread,
      disconnected: this.disconnected,
      sending: this.sending,
      stopping: this.stopping || this.stopPending,
    });
  }

  private handlePrimaryComposerAction(action: ComposerActionPresentation): void {
    if (action.disabled) {
      return;
    }
    if (action.kind === 'stop') {
      this.handleStop();
    } else if (action.kind === 'resume') {
      this.handleResumeQueue();
    } else if (action.kind === 'queue' || action.kind === 'steer') {
      this.handleSendWithMode(action.kind);
    } else {
      this.handleSendWithMode();
    }
  }

    private desiredComposerExpanded(): boolean {
    // iOS expands from content overflow / focus, not from opening Thread settings.
    // Keeping showModelPicker out avoids the compact row jumping under the sheet.
    return (
      this.editorFocused ||
      this.draftText.includes('\n') ||
      this.draftText.length > 24
    );
  }

  private isComposerExpanded(): boolean {
    return this.composerChromeExpanded;
  }

  private syncComposerChromeExpanded(animated: boolean = true): void {
    const next: boolean = this.desiredComposerExpanded();
    if (next === this.composerChromeExpanded) {
      return;
    }
    if (!animated) {
      this.composerChromeExpanded = next;
      return;
    }
    this.getUIContext().animateTo(
      { duration: ComposerTokens.TRANSITION_DURATION_MS, curve: Curve.EaseOut },
      () => {
        this.composerChromeExpanded = next;
      },
    );
  }

  private activeModelOption(): ModelOptionItem | null {
    return resolveCurrentModelOption(this.modelOptions, this.localModelSelection);
  }

  private setEditorFocusedAnimated(focused: boolean): void {
    if (this.editorFocused === focused) {
      return;
    }
    this.getUIContext().animateTo(
      { duration: ComposerTokens.TRANSITION_DURATION_MS, curve: Curve.EaseOut },
      () => {
        this.editorFocused = focused;
        this.composerChromeExpanded = this.desiredComposerExpanded();
      },
    );
  }

  /** Dictation targets this thread's draft; the session captures text and caret at start. */
  private voiceOwnerKey(): string {
    return `thread:${this.threadId}`;
  }

  private readVoiceDraft(): VoiceDraftSnapshot | null {
    const fallback: number = this.draftText.length;
    const start: number = Math.min(
      this.draftSelectionStart >= 0 ? this.draftSelectionStart : fallback,
      this.draftText.length,
    );
    const end: number = Math.max(
      start,
      Math.min(this.draftSelectionEnd >= 0 ? this.draftSelectionEnd : fallback, this.draftText.length),
    );
    return {
      ownerKey: this.voiceOwnerKey(),
      text: this.draftText,
      selectionStart: start,
      selectionEnd: end,
    };
  }

  private isShiftHeld(event: KeyEvent): boolean {
    if (event.getModifierKeyState === undefined) {
      return false;
    }
    try {
      return event.getModifierKeyState(['shift']);
    } catch (_caught) {
      return false;
    }
  }

  private handleEditorKeyPreIme(event: KeyEvent): boolean {
    if (event.type !== KeyType.Down) {
      return false;
    }
    if (event.keyCode !== KeyCode.KEYCODE_ENTER && event.keyCode !== KeyCode.KEYCODE_NUMPAD_ENTER) {
      return false;
    }
    const action: ComposerActionPresentation = this.computeActionState();
    if (this.isShiftHeld(event) || action.disabled || action.kind === 'stop' || action.kind === 'resume') {
      return false;
    }
    this.handlePrimaryComposerAction(action);
    return true;
  }

  private commitVoiceDraft(text: string, cursor: number): void {
    this.draftText = text;
    this.draftSelectionStart = cursor;
    this.draftSelectionEnd = cursor;
    this.emitDraftTextIfChanged(text);
    // The transcript lands while the editor is still hidden by dictation; place the
    // caret once the row is laid out again, or it clamps against the old text.
    this.pendingVoiceCaret = cursor;
    setTimeout(() => {
      if (this.pendingVoiceCaret >= 0) {
        this.draftController.caretPosition(this.pendingVoiceCaret);
        this.pendingVoiceCaret = -1;
      }
    }, 50);
  }

  private handleVoiceActiveChange(active: boolean): void {
    this.voiceActive = active;
  }

  private handleVoiceBusyChange(busy: boolean): void {
    this.voiceBusy = busy;
  }

  @Builder
  private SlashPopover() {
    ComposerSlashSheet({
      items: this.disconnected ? [] : this.slashItems,
      showSkillsInSlashMenu: true,
      mode: slashPopoverMode(this.draftText),
      draftText: this.draftText,
      onSelect: (item: ComposerSlashItem): void => {
        const insertion: string = slashInsertionText(item);
        const current: string = this.draftText;
        if (item.kind === 'skill' && current.startsWith('/')) {
          this.draftText = insertLeadingSlashSkill(current, insertion);
        } else if (current.length === 0 || current === '/' || current.startsWith('/') || current.startsWith('$')) {
          this.draftText = insertion;
        } else {
          this.draftText = `${insertion}${current}`;
        }
        this.emitDraftTextIfChanged(this.draftText);
        this.showSlashSheet = false;
        this.setEditorFocusedAnimated(true);
        this.draftController.caretPosition(item.kind === 'skill' && current.startsWith('/')
          ? insertion.length : this.draftText.length);
      },
    });
  }

@Builder
  private ModelPickerSheetBuilder() {
    ModelPickerSheet({
      modelOptions: this.modelOptions,
      currentSelection: this.localModelSelection,
      reportedSelection: this.reportedModelSelection,
      currentRuntimeMode: this.localRuntimeMode,
      prompt: this.draftText,
      onSelectModel: (selection: object): void => {
        this.localModelSelection = selection as ModelSelectionPayload;
        this.onSelectModel(selection);
      },
      onUpdateRuntimeMode: (mode: string): void => {
        this.localRuntimeMode = mode;
        this.onUpdateRuntimeMode(mode);
      },
      onToggleFavorite: (option: ModelOptionItem): void => {
        this.onToggleFavoriteModel(option);
      },
      onToggleHidden: (option: ModelOptionItem): void => {
        this.onToggleHiddenModel(option);
      },
      onRefreshCatalog: (): void => {
        this.onRefreshModelCatalog();
      },
      onPromptChange: (text: string): void => {
        this.draftText = text;
        this.emitDraftTextIfChanged(text);
      },
      onClose: (): void => {
        this.showModelPicker = false;
      },
    });
  }

  private collectSubagentItems(): SubagentRowItem[] {
    return extractTurnSubagents(this.messages, this.isThreadWorking());
  }

  private subagentPillSegment(): SubagentPillSegment | null {
    return resolveSubagentPillSegment(this.messages, this.isThreadWorking());
  }

  private detectedPreviewUrls(): string[] {
    const texts: string[] = [];
    for (let i: number = 0; i < this.messages.length; i++) {
      if (this.messages[i].text.length > 0) {
        texts.push(this.messages[i].text);
      }
    }
    return extractPreviewUrlsFromText(texts);
  }

  @Builder
  private ThreadSettingsSheetBuilder() {
    ThreadSettingsSheet({
      threadId: this.threadId,
      threadTitle: this.threadTitle,
      projectLabel: this.projectLabel,
      hostLabel: this.hostLabel,
      threadBranch: this.threadBranch,
      currentRuntimeMode: this.localRuntimeMode,
      canShareGuest: this.onReviewGuestShare !== null && this.threadId.length > 0 && !this.disconnected,
      canOperate: this.canOperateThread && !this.disconnected,
      previewUrlCount: this.detectedPreviewUrls().length,
      onUpdateRuntimeMode: (mode: string): void => {
        this.localRuntimeMode = mode;
        this.onUpdateRuntimeMode(mode);
      },
      onOpenModelPicker: (): void => {
        this.showModelPicker = true;
      },
      onOpenTunnelPreview: (): void => {
        this.showTunnelPreviewSheet = true;
      },
      onOpenGuestShare: (): void => {
        void this.openGuestShareSheet();
      },
      onArchiveThread: (): void => {
        this.onArchiveThread();
      },
      onClose: (): void => {
        this.showThreadSettingsSheet = false;
      },
    });
  }

  @Builder
  private TunnelPreviewSheetBuilder() {
    ThreadTunnelPreviewModal({
      initialUrl: this.tunnelPreviewInitialUrl,
      candidateUrls: this.detectedPreviewUrls(),
      onClose: (): void => {
        this.showTunnelPreviewSheet = false;
        this.tunnelPreviewInitialUrl = '';
      },
    });
  }

  private handleOpenLink(url: string): void {
    const trimmed: string = url.trim();
    if (trimmed.length === 0) {
      return;
    }
    // iOS opens a pull request / merge request link in the feed in the in-app PullRequest route
    // (ThreadFeed.tsx:3816-3823 -> useOpenPullRequest).
    if (parseChangeRequestLink(trimmed) !== null) {
      this.onOpenPullRequest(trimmed);
      return;
    }
    this.tunnelPreviewInitialUrl = trimmed;
    this.showTunnelPreviewSheet = true;
  }

  private handleOpenFileLink(path: string): void {
    const raw: string = path.trim();
    if (raw.length === 0) {
      return;
    }
    const clean: string = raw.split('#')[0].replace(/:\d+(?::\d+)?$/, '');
    const lower: string = clean.toLowerCase();
    if (lower.endsWith('.png') || lower.endsWith('.jpg') || lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') || lower.endsWith('.gif')) {
      const resolver = this.resolveMarkdownMediaUrl;
      if (resolver !== null) {
        const slash: number = Math.max(clean.lastIndexOf('/'), clean.lastIndexOf('\\'));
        const name: string = slash >= 0 ? clean.substring(slash + 1) : clean;
        void resolver(clean, false).then((url: string | null) => {
          if (url !== null && url.length > 0) {
            this.previewImageTitle = name;
            this.previewImageUrl = url;
          } else {
            this.onOpenFilePath(clean);
          }
        }).catch(() => {
          this.onOpenFilePath(clean);
        });
        return;
      }
    }
    this.onOpenFilePath(clean);
  }

  @Builder
  private AgentsSheetBuilder() {
    ThreadAgentsSheet({
      agents: this.collectSubagentItems(),
      onOpenSubagent: (threadId: string): void => {
        this.openSubagentThread(threadId);
      },
      onClose: (): void => {
        this.showAgentsSheet = false;
      },
    });
  }

  @Builder
  private CompactHistoryControl() {
    if (this.isSettled && this.compactBeforeSendTokens > 0 && this.computeActionState().kind !== 'resume') {
      Row({ space: 3 }) {
        SymbolGlyph($r('sys.symbol.arrow_down_right_and_arrow_up_left'))
          .fontSize(11)
          .fontColor([!this.keepFullHistory ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED]);
        Text(formatCompactTokenCount(this.compactBeforeSendTokens))
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(!this.keepFullHistory ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED);
      }
      .height(30)
      .padding({ left: 5, right: 5 })
      .borderRadius(12)
      .backgroundColor(!this.keepFullHistory ? '#E0E6F7' : Color.Transparent)
      .alignItems(VerticalAlign.Center)
      .enabled(this.canOperateThread && !this.disconnected)
      .opacity(this.canOperateThread && !this.disconnected ? 1 : 0.45)
      .onClick(() => {
        this.onToggleKeepFullHistory();
      });
    }
  }

  @Builder
  private ComposerContent() {
    Column({ space: 2 }) {
      ComposerContextChips({
        chips: this.contextChips,
        canRemove: !this.sending,
        onPressChip: (chip: ComposerContextChipItem): void => {
          this.onPressContextChip(chip);
        },
        onRemoveChip: (chip: ComposerContextChipItem): void => {
          this.onRemoveContextChip(chip);
        },
      });

      if (this.voiceError.length > 0 && !this.voiceActive) {
        Row({ space: 8 }) {
          Text(this.voiceError)
            .fontSize(12)
            .fontColor(IosTheme.DANGER_FG)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Text('✕')
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .padding(4)
            .onClick(() => {
              this.voiceError = '';
            });
        }
        .width('100%')
        .padding({ left: 10, right: 8, top: 4, bottom: 2 })
        .alignItems(VerticalAlign.Center);
      }

      // Keep a single TextArea mounted across compact↔expanded so focus/IME survive.
      // Compact: one row (attach | editor | history | model-icon | mic | send).
      // Expanded (iOS): editor on its own row; toolbar row with full model chip.
      Row({ space: 2 }) {
        if (!this.voiceActive && !this.isComposerExpanded()) {
          ComposerAttachmentButton({
            disabled: this.disconnected || this.sending || !this.canOperateThread,
            usesLargeControls: this.usesLargeControls,
            supportsFiles: this.supportsFiles,
            onPickMedia: async (): Promise<void> => {
              await this.onPickMedia();
            },
            onPickFiles: async (): Promise<void> => {
              await this.onPickFiles();
            },
          });
        }

        TextArea({ placeholder: 'Ask anything', text: $$this.draftText, controller: this.draftController })
          .layoutWeight(1)
          .fontSize(threadBodyFontVp(this.threadSystemFontScale))
          .placeholderFont({ size: threadBodyFontVp(this.threadSystemFontScale) })
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .padding({ left: 2, right: 2, top: 8, bottom: 8 })
          .constraintSize({ minHeight: 36, maxHeight: 132 })
          .enabled(!this.disconnected && !this.voiceBusy)
          .onKeyPreIme((event: KeyEvent): boolean => this.handleEditorKeyPreIme(event))
          .onTextSelectionChange((start: number, end: number) => {
            if (this.voiceActive) {
              return;
            }
            this.draftSelectionStart = start;
            this.draftSelectionEnd = end;
          })
          .onChange((value: string) => {
            this.draftText = value;
            this.emitDraftTextIfChanged(value);
            this.syncSlashSheetFromDraft(value);
            this.syncComposerChromeExpanded(true);
          })
          .onFocus(() => {
            this.setEditorFocusedAnimated(true);
          })
          .onBlur(() => {
            this.setEditorFocusedAnimated(false);
          })
          .visibility(this.voiceActive ? Visibility.None : Visibility.Visible);

        if (!this.voiceActive && !this.isComposerExpanded()) {
          this.CompactHistoryControl();

          ComposerModelControl({
            modelOption: this.activeModelOption(),
            selection: this.localModelSelection,
            reportedSelection: this.reportedModelSelection,
            prompt: this.draftText,
            disabled: this.disconnected,
            usesLargeControls: this.usesLargeControls,
            compactMode: true,
            onPress: (): void => {
              this.showModelPicker = true;
            },
          });
        }

        // 1:1 with iOS ThreadComposer compact row: show VoiceInputButton beside Send.
        if (this.voiceActive) {
          Row() {
            VoiceInputButton({
              ownerKey: this.voiceOwnerKey(),
              disabled: this.disconnected || this.sending || !this.canOperateThread,
              usesLargeControls: this.usesLargeControls,
              readDraft: (): VoiceDraftSnapshot | null => this.readVoiceDraft(),
              commitDraft: (text: string, cursor: number): void => {
                this.commitVoiceDraft(text, cursor);
              },
              onActiveChange: (active: boolean): void => {
                this.handleVoiceActiveChange(active);
              },
              onBusyChange: (busy: boolean): void => {
                this.handleVoiceBusyChange(busy);
              },
              onErrorChange: (error: string): void => {
                this.voiceError = error;
              },
            });
          }
          .layoutWeight(1);
        } else if (!this.isComposerExpanded()) {
          VoiceInputButton({
            ownerKey: this.voiceOwnerKey(),
            disabled: this.disconnected || this.sending || !this.canOperateThread,
            usesLargeControls: this.usesLargeControls,
            readDraft: (): VoiceDraftSnapshot | null => this.readVoiceDraft(),
            commitDraft: (text: string, cursor: number): void => {
              this.commitVoiceDraft(text, cursor);
            },
            onActiveChange: (active: boolean): void => {
              this.handleVoiceActiveChange(active);
            },
            onBusyChange: (busy: boolean): void => {
              this.handleVoiceBusyChange(busy);
            },
            onErrorChange: (error: string): void => {
              this.voiceError = error;
            },
          });
        }

        if ((!this.voiceActive || this.computeActionState().kind === 'stop') &&
          !this.isComposerExpanded()) {
          ComposerActionButton({
            usesLargeControls: this.usesLargeControls,
            kind: this.computeActionState().kind,
            variant: this.computeActionState().variant,
            disabled: this.computeActionState().kind === 'stop'
              ? this.computeActionState().disabled
              : this.computeActionState().disabled || this.voiceBusy,
            busy: this.sending || this.resumingQueue,
            iconGlyph: this.computeActionState().iconGlyph,
            offersFollowUpChoice: this.computeActionState().offersFollowUpChoice,
            alternateKind: this.computeActionState().alternateKind,
            onAction: (): void => {
              this.handlePrimaryComposerAction(this.computeActionState());
            },
            onAlternateAction: (mode: ComposerFollowUpBehavior): void => {
              this.handleSendWithMode(mode);
            },
          });
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.isComposerExpanded() && !this.voiceActive) {
        Row({ space: 2 }) {
          ComposerAttachmentButton({
            disabled: this.disconnected || this.sending || !this.canOperateThread,
            usesLargeControls: this.usesLargeControls,
            supportsFiles: this.supportsFiles,
            onPickMedia: async (): Promise<void> => {
              await this.onPickMedia();
            },
            onPickFiles: async (): Promise<void> => {
              await this.onPickFiles();
            },
          });

          this.CompactHistoryControl();

          Row() {
            ComposerModelControl({
              modelOption: this.activeModelOption(),
              selection: this.localModelSelection,
              reportedSelection: this.reportedModelSelection,
              prompt: this.draftText,
              disabled: this.disconnected,
              usesLargeControls: this.usesLargeControls,
              compactMode: false,
              onPress: (): void => {
                this.showModelPicker = true;
              },
            });
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Start);

          VoiceInputButton({
            ownerKey: this.voiceOwnerKey(),
            disabled: this.disconnected || this.sending || !this.canOperateThread,
            usesLargeControls: this.usesLargeControls,
            readDraft: (): VoiceDraftSnapshot | null => this.readVoiceDraft(),
            commitDraft: (text: string, cursor: number): void => {
              this.commitVoiceDraft(text, cursor);
            },
            onActiveChange: (active: boolean): void => {
              this.handleVoiceActiveChange(active);
            },
            onBusyChange: (busy: boolean): void => {
              this.handleVoiceBusyChange(busy);
            },
            onErrorChange: (error: string): void => {
              this.voiceError = error;
            },
          });

          if (!this.voiceActive || this.computeActionState().kind === 'stop') {
            ComposerActionButton({
              usesLargeControls: this.usesLargeControls,
              kind: this.computeActionState().kind,
              variant: this.computeActionState().variant,
              disabled: this.computeActionState().kind === 'stop'
                ? this.computeActionState().disabled
                : this.computeActionState().disabled || this.voiceBusy,
              busy: this.sending || this.resumingQueue,
              iconGlyph: this.computeActionState().iconGlyph,
              offersFollowUpChoice: this.computeActionState().offersFollowUpChoice,
              alternateKind: this.computeActionState().alternateKind,
              onAction: (): void => {
                this.handlePrimaryComposerAction(this.computeActionState());
              },
              onAlternateAction: (mode: ComposerFollowUpBehavior): void => {
                this.handleSendWithMode(mode);
              },
            });
          }
        }
        .width('100%')
        .padding({ top: 2, bottom: 2 })
        .alignItems(VerticalAlign.Center);
      }
    }
    .width('100%');
  }


  private combinedError(): string {
    if (this.localError.length > 0 && this.errorMessage.length > 0) {
      return `${this.localError}\n${this.errorMessage}`;
    }
    return this.localError.length > 0 ? this.localError : this.errorMessage;
  }

  private forkHandler(message: ThreadMessage | null): (() => void) | null {
    if (message === null || message.runId === undefined || message.runId.length === 0) {
      return null;
    }
    const runId: string = message.runId;
    return (): void => {
      this.onForkAssistantMessage(runId);
    };
  }

  private commandTerminalHandler(): ((itemId: string, label: string) => void) | null {
    if (!this.canOpenTerminal) {
      return null;
    }
    return (itemId: string, _label: string): void => {
      this.onOpenTerminal(itemId);
    };
  }

  /**
   * iOS only pins pending approval / user-input above the composer.
   * Todo lists, proposed plans and the queue live in the feed or composer
   * controls — never as a permanent card stacked on the input.
   */
  private hasComposerPinnedCards(): boolean {
    return this.pendingRuntimeRequests.length > 0;
  }

  private statusColor(): string {
    if (isThreadActiveStatus(this.threadStatus)) {
      return IosTheme.STATUS_SKY;
    }
    if (this.threadStatus === 'failed') {
      return IosTheme.DANGER_FG;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  /** The subtitle carries the status colour only when it has no project or host. */
  private subtitleColor(): string {
    if (this.projectLabel.trim().length > 0 || this.hostLabel.trim().length > 0) {
      return IosTheme.FOREGROUND_MUTED;
    }
    return this.statusColor();
  }

  @Builder
  private BackIcon() {
    SymbolGlyph($r('sys.symbol.chevron_left'))
      .fontSize(18)
      .fontColor([IosTheme.FOREGROUND]);
  }

  @Builder
  private ComposeIcon() {
    SymbolGlyph($r('sys.symbol.square_and_pencil'))
      .fontSize(18)
      .fontColor([IosTheme.FOREGROUND]);
  }

  private clearGuestShare(): void {
    this.guestShareNonce += 1;
    this.guestShareSheetVisible = false;
    this.guestShareLoading = false;
    this.guestShareCreating = false;
    this.guestShareReview = null;
    this.guestShareInviteUrl = '';
    this.guestShareError = '';
    this.guestShareCopied = false;
  }

  onGuestShareEpochChanged(): void {
    this.clearGuestShare();
  }

  private async openGuestShareSheet(): Promise<void> {
    if (this.onReviewGuestShare === null || this.threadId.length === 0 || this.disconnected) {
      return;
    }
    const nonce: number = this.guestShareNonce + 1;
    this.guestShareNonce = nonce;
    const ownerThreadId: string = this.threadId;
    const ownerEpoch: number = this.guestShareConnectionEpoch;
    this.guestShareSheetVisible = true;
    this.guestShareLoading = true;
    this.guestShareCreating = false;
    this.guestShareReview = null;
    this.guestShareInviteUrl = '';
    this.guestShareError = '';
    this.guestShareCopied = false;
    try {
      const review: GuestShareReview = await this.onReviewGuestShare(ownerThreadId);
      if (this.guestShareNonce !== nonce || this.threadId !== ownerThreadId ||
        this.guestShareConnectionEpoch !== ownerEpoch) {
        return;
      }
      this.guestShareReview = review;
    } catch (err) {
      if (this.guestShareNonce !== nonce) {
        return;
      }
      this.guestShareError = formatErrorMessage(err);
    } finally {
      if (this.guestShareNonce === nonce) {
        this.guestShareLoading = false;
      }
    }
  }

  private async confirmCreateGuestShare(): Promise<void> {
    const review: GuestShareReview | null = this.guestShareReview;
    if (this.onCreateGuestShare === null || review === null || this.guestShareCreating) {
      return;
    }
    const nonce: number = this.guestShareNonce;
    const ownerThreadId: string = this.threadId;
    const ownerEpoch: number = this.guestShareConnectionEpoch;
    this.guestShareCreating = true;
    this.guestShareError = '';
    this.guestShareCopied = false;
    try {
      const inviteUrl: string = await this.onCreateGuestShare(ownerThreadId, review.hostname, review.active);
      if (this.guestShareNonce !== nonce || this.threadId !== ownerThreadId ||
        this.guestShareConnectionEpoch !== ownerEpoch) {
        return;
      }
      this.guestShareInviteUrl = inviteUrl;
    } catch (err) {
      if (this.guestShareNonce !== nonce) {
        return;
      }
      this.guestShareError = formatErrorMessage(err);
    } finally {
      if (this.guestShareNonce === nonce) {
        this.guestShareCreating = false;
      }
    }
  }

  private copyGuestInviteUrl(): void {
    if (this.guestShareInviteUrl.length === 0) {
      return;
    }
    try {
      const data: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, this.guestShareInviteUrl);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.guestShareCopied = true;
    } catch (_err) {
      this.guestShareError = 'Could not copy link to clipboard.';
    }
  }

  @Builder
  private GuestShareSheetBuilder() {
    Column({ space: 14 }) {
      Row() {
        Text('Share thread')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);
        Row() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(15)
            .fontColor([IosTheme.FOREGROUND_MUTED]);
        }
        .width(32)
        .height(32)
        .borderRadius(16)
        .backgroundColor(IosTheme.CARD_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          this.guestShareSheetVisible = false;
        });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.guestShareLoading) {
        Row({ space: 10 }) {
          LoadingProgress()
            .width(18)
            .height(18)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Checking guest sharing permissions...')
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 });
      } else if (this.guestShareError.length > 0) {
        Text(this.guestShareError)
          .fontSize(14)
          .fontColor(IosTheme.DANGER_FG)
          .width('100%')
          .padding(12)
          .borderRadius(12)
          .backgroundColor(IosTheme.DANGER_BG);
      } else if (this.guestShareInviteUrl.length > 0) {
        Column({ space: 10 }) {
          Text('Guest invite link created')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%');
          Text(this.guestShareInviteUrl)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(IosTheme.CARD_BG)
            .border({ width: 1, color: IosTheme.BORDER_SUBTLE })
            .copyOption(CopyOptions.LocalDevice);
          Button(this.guestShareCopied ? 'Copied' : 'Copy link', { type: ButtonType.Capsule })
            .width('100%')
            .height(44)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .onClick((): void => {
              this.copyGuestInviteUrl();
            });
        }
        .width('100%');
      } else if (this.guestShareReview !== null) {
        Column({ space: 12 }) {
          Text(this.guestShareReview.active
            ? `Active guest link via ${this.guestShareReview.hostname}. Creating a new link replaces the previous invite.`
            : `Create a read-only guest link for this thread via ${this.guestShareReview.hostname}. One use, expires in 24 hours.`)
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .lineHeight(20)
            .width('100%');
          Button(this.guestShareCreating ? 'Creating...' : 'Create guest link', { type: ButtonType.Capsule })
            .width('100%')
            .height(44)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .enabled(!this.guestShareCreating && !this.guestShareReview.pending)
            .onClick((): void => {
              void this.confirmCreateGuestShare();
            });
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 28 })
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  /**
   * Feed side padding. Phone: 16. Wide split: at least 20, and centred once the pane is wider than
   * the 960 reading column (iOS ThreadFeed.tsx:3545-3553, lib/layout.ts:328-346, layout.ts:16;
   * ThreadDetailScreen.tsx:1363-1367).
   */
  private feedHorizontalPadding(): number {
    if (!this.sidebarToggleVisible) {
      return 16;
    }
    const width: number = this.paneWidthVp;
    if (width <= 0) {
      return 20;
    }
    return 20 + Math.max(0, (width - 960) / 2);
  }

  private threadTopSystemInset(): number {
    return threadOwnedSystemInset(this.workspaceOwnsSystemInsets, this.safeAreaTopVp);
  }

  private threadBottomSystemInset(): number {
    return threadOwnedSystemInset(this.workspaceOwnsSystemInsets, this.safeAreaBottomVp);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.TopStart }) {
        // Layer 1: Full-bleed edge-to-edge message feed (scrolls smoothly behind top & bottom glass bars).
          Column() {
            if (this.messages.length === 0) {
              Column() {
                if (this.loading && !this.disconnected) {
                  LoadingProgress()
                    .width(28)
                    .height(28)
                    .color(IosTheme.FOREGROUND_MUTED);
                }
              }
              .width('100%')
              .layoutWeight(1)
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center);
            } else {
              List({ space: 2, scroller: this.scroller }) {
                if (this.hasMoreHistory) {
                  ListItem() {
                    this.LoadEarlierControl();
                  };
                }
                LazyForEach(
                  this.timelineDataSource,
                  (row: ThreadTimelineItem) => {
                    ListItem() {
                      if (row.kind === 'session-divider') {
                        ThreadContextDivider({ label: row.label.length > 0 ? row.label : 'New session' });
                      } else if (row.kind === 'viewed-images') {
                        ViewedImagesGrid({
                          paths: row.viewedImages !== undefined ? row.viewedImages : [],
                          resolveMediaUrl: this.resolveMarkdownMediaUrl,
                          onPreviewImage: (url: string, title: string): void => {
                            this.previewImageTitle = title;
                            this.previewImageUrl = url;
                          },
                        });
                      } else if (row.kind === 'subagent-group') {
                        ThreadSubagentGroupCard({
                          agents: row.subagents !== undefined ? row.subagents : [],
                          expanded: row.expanded,
                          onToggle: (): void => {
                            this.toggleWorkGroup(row.runKey, row.expanded);
                          },
                          onOpenSubagent: (childId: string): void => {
                            this.openSubagentThread(childId);
                          },
                        });
                      } else if (row.kind === 'subagent-card') {
                        ThreadSubagentCard({
                          title: row.label.length > 0 ? row.label : 'Subagent',
                          status: row.detail,
                          pending: row.pending,
                          childThreadId: (row.message !== null &&
                            row.message.senderThreadId !== undefined)
                            ? row.message.senderThreadId
                            : '',
                          onOpen: (): void => {
                            const childId: string = (row.message !== null &&
                              row.message.senderThreadId !== undefined)
                              ? row.message.senderThreadId
                              : '';
                            this.openSubagentThread(childId);
                          },
                        });
                      } else if (row.kind === 'user') {
                        UserMessageBubble({
                          message: row.message,
                          environmentId: this.environmentId,
                          threadId: this.threadId,
                          showTimestamp: row.showTimestamp,
                          continuesSteer: row.continuesSteer === true,
                          resolveAttachmentUrl: this.resolveAttachmentUrl,
                          onOpenAttachment: (attachment: ThreadAttachment): void => {
                            this.openAttachmentPreview(attachment);
                          },
                          onOpenThreadRef: (targetThreadId: string): void => {
                            this.openSubagentThread(targetThreadId);
                          },
                          resolveThreadTitle: this.resolveThreadTitle,
                          resolveMediaUrl: this.resolveMarkdownMediaUrl,
                          onPreviewImage: (url: string, title: string): void => {
                            this.previewImageTitle = title;
                            this.previewImageUrl = url;
                          },
                          onOpenLink: (url: string): void => {
                            this.handleOpenLink(url);
                          },
                          onOpenFile: (path: string): void => {
                            this.handleOpenFileLink(path);
                          },
                        });
                      } else if (row.kind === 'system') {
                        SystemMessageView({ message: row.message });
                      } else if (row.kind === 'assistant') {
                        AssistantMessageView({
                          message: row.message,
                          showTimestamp: row.showTimestamp,
                          onFork: row.showTimestamp ? this.forkHandler(row.message) : null,
                          resolveAttachmentUrl: this.resolveAttachmentUrl,
                          onOpenAttachment: (attachment: ThreadAttachment): void => {
                            this.openAttachmentPreview(attachment);
                          },
                          resolveMediaUrl: this.resolveMarkdownMediaUrl,
                          onPreviewImage: (url: string, title: string): void => {
                            this.previewImageTitle = title;
                            this.previewImageUrl = url;
                          },
                          onOpenLink: (url: string): void => {
                            this.handleOpenLink(url);
                          },
                          onOpenFile: (path: string): void => {
                            this.handleOpenFileLink(path);
                          },
                        });
                      } else if (row.kind === 'run-fold') {
                        ThreadRunFoldRow({
                          label: row.label,
                          expanded: row.expanded,
                          active: row.pending,
                          startedAt: row.kind === 'run-fold' ? row.detail : '',
                          onToggle: (): void => {
                            this.toggleRun(row.runKey, row.expanded);
                          },
                        });
                      } else if (row.kind === 'work-group') {
                        ThreadWorkGroupRow({
                          label: row.label,
                          expanded: row.expanded,
                          thought: row.thought,
                          hasFailure: row.hasFailure,
                          shimmer: row.shimmer,
                          onToggle: (): void => {
                            this.toggleWorkGroup(row.runKey, row.expanded);
                          },
                        });
                      } else if (row.kind === 'plan') {
                        ProposedPlanCard({
                          markdown: row.message !== null ? row.message.text : '',
                          canSave: this.threadWorkspaceRoot.length > 0 && this.savePlanToWorkspace !== null,
                          onSave: this.savePlanToWorkspace,
                          resolveMediaUrl: this.resolveMarkdownMediaUrl,
                          onPreviewImage: (url: string, title: string): void => {
                            this.previewImageTitle = title;
                            this.previewImageUrl = url;
                          },
                          onOpenLink: (url: string): void => {
                            this.handleOpenLink(url);
                          },
                          onOpenFile: (path: string): void => {
                            this.handleOpenFileLink(path);
                          },
                        });
                      } else if (row.kind === 'request') {
                        ThreadRequestCard({ message: row.message });
                      } else if (row.kind === 'question') {
                        ThreadWorkRow({
                          message: row.message,
                          label: row.label,
                          answerPreview: row.message !== null && row.message.answerPreview !== undefined
                            ? row.message.answerPreview : '',
                          detail: this.expandedWorkRowIds.indexOf(row.id) >= 0 ? row.detail : '',
                          expanded: this.expandedWorkRowIds.indexOf(row.id) >= 0,
                          pending: false,
                          onToggle: (): void => {
                            this.toggleWorkRow(row.id, this.expandedWorkRowIds.indexOf(row.id) >= 0);
                          },
                          onOpenCommandTerminal: null,
                        });
                      } else if (row.kind === 'notification') {
                        ThreadNotificationRow({
                          label: row.label,
                          detail: row.detail,
                          sourceKind: row.message !== null && row.message.notificationSource !== undefined
                            ? row.message.notificationSource : '',
                          childThreadId: row.message !== null && row.message.notificationChildThreadId !== undefined
                            ? row.message.notificationChildThreadId : '',
                          expanded: this.expandedWorkRowIds.indexOf(row.id) >= 0,
                          onToggle: (): void => {
                            this.toggleWorkRow(row.id, this.expandedWorkRowIds.indexOf(row.id) >= 0);
                          },
                          onOpenSubagent: (childId: string): void => {
                            this.openSubagentThread(childId);
                          },
                        });
                      } else if (row.kind === 'work-row') {
                        ThreadWorkRow({
                          message: row.message,
                          label: row.label,
                          detail: row.detail,
                          expanded: row.expanded,
                          pending: row.pending,
                          onToggle: (): void => {
                            this.toggleWorkRow(row.id, row.expanded);
                          },
                          onOpenCommandTerminal: this.commandTerminalHandler(),
                        });
                      } else if (row.kind === 'html-render') {
                        ThreadHtmlWebPreview({
                          title: row.label,
                          pending: row.pending,
                          detail: row.detail,
                          mode: 'html-render',
                          httpBaseUrl: this.htmlPreviewHttpBaseUrl,
                          resolveAttachmentUrl: this.resolveHtmlAttachmentUrl,
                        });
                      } else if (row.kind === 'mcp-app') {
                        ThreadHtmlWebPreview({
                          title: row.label,
                          pending: row.pending,
                          detail: row.detail,
                          mode: 'mcp-app',
                          httpBaseUrl: this.htmlPreviewHttpBaseUrl,
                          resolveAttachmentUrl: this.resolveHtmlAttachmentUrl,
                          mcpRpc: this.mcpRpc,
                          mcpThreadId: (row.message !== null && row.message.sourceThreadId !== undefined &&
                            row.message.sourceThreadId.length > 0) ? row.message.sourceThreadId : this.threadId,
                          mcpItemId: row.message !== null ? row.message.id : '',
                          mcpSendMessage: (text: string): Promise<void> => this.onSendMessage(text),
                        });
                      } else if (row.kind === 'thought-group') {
                        ThreadThoughtGroup({
                          label: row.label.length > 0 ? row.label : 'Thought',
                          detail: row.detail,
                          expanded: row.expanded,
                          pending: row.pending,
                          onToggle: (): void => {
                            this.toggleThoughtGroup(row.id, row.expanded);
                          },
                        });
                      } else {
                        ThreadThinkingRow({
                          label: row.label,
                          shimmer: row.shimmer || row.pending,
                          providerStartingLabel: this.providerStartingLabel(),
                          providerStartingDriver: this.providerStartingDriver(),
                        });
                      }
                    };
                  },
                  (row: ThreadTimelineItem): string => `${row.id}|${row.revision}`,
                );

                // iOS ThreadDetailScreen.tsx:839-865 backgroundLine, rendered by ThreadFeed.tsx:5189-5190 as the first
                // ThreadStatusLine (thread-context-divider.tsx:68-117) at the end of the feed.
                if (!this.disconnected && this.backgroundWork.length > 0 && this.timelineDataSource.totalCount() > 0) {
                  ListItem() {
                    Row({ space: 6 }) {
                      NativeIcon({
                        name: this.backgroundWorkLine().waiting ? NativeIcons.PEOPLE : NativeIcons.TERMINAL,
                        glyphSize: 13,
                        color: IosTheme.FOREGROUND_MUTED,
                      });
                      Text(this.backgroundWorkLine().title)
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(IosTheme.FOREGROUND_MUTED)
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .flexShrink(1)
                        .accessibilityText(this.backgroundWorkLine().accessibilityLabel);
                      Text('·')
                        .fontSize(12)
                        .fontColor(IosTheme.FOREGROUND_MUTED);
                      Text(this.stopping || this.stopPending ? 'Stopping...' : 'Stop')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(IosTheme.FOREGROUND)
                        .opacity(this.backgroundStopDisabled() ? 0.5 : 1)
                        .enabled(!this.backgroundStopDisabled())
                        .accessibilityText('Stop background work')
                        .onClick(() => {
                          void this.handleStop();
                        });
                    }
                    .width('100%')
                    .justifyContent(FlexAlign.Start)
                    .alignItems(VerticalAlign.Center)
                    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
                    .margin({ bottom: 12 });
                  };
                }

                if (this.isSettled && !isThreadActiveStatus(this.threadStatus) && this.timelineDataSource.totalCount() > 0) {
                  ListItem() {
                    Row({ space: 6 }) {
                      SymbolGlyph($r('sys.symbol.checkmark_circle'))
                        .fontSize(13)
                        .fontColor([IosTheme.FOREGROUND_MUTED]);
                      Text('Settled')
                        .fontSize(12)
                        .fontColor(IosTheme.FOREGROUND_MUTED);
                      Text('·')
                        .fontSize(12)
                        .fontColor(IosTheme.FOREGROUND_MUTED);
                      Text('Un-settle')
                        .fontSize(12)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(IosTheme.FOREGROUND)
                        .onClick(() => {
                          this.onSettleToggle();
                        });
                    }
                    .width('100%')
                    .justifyContent(FlexAlign.Start)
                    .alignItems(VerticalAlign.Center)
                    .padding({ left: 4, right: 4, top: 4, bottom: 4 })
                    .margin({ bottom: 12 });
                  };
                }

                ListItem() {
                  Column()
                    .width('100%')
                    .height(this.showScrollToBottom || this.subagentPillSegment() !== null ? 58 : 8);
                };
              }
              .width('100%')
              .layoutWeight(1)
              .padding({ left: this.feedHorizontalPadding(), right: this.feedHorizontalPadding() })
              .contentStartOffset(this.topOverlayHeight + 6)
              .onAreaChange((_oldArea: Area, newArea: Area): void => {
                const w: number = Number(newArea.width);
                if (w > 0 && Math.abs(w - this.paneWidthVp) > 0.5) {
                  this.paneWidthVp = w;
                }
              })
              .contentEndOffset(this.bottomOverlayHeight + 8)
              .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
              .backgroundColor(IosTheme.SCREEN_BG)
              .edgeEffect(EdgeEffect.Spring)
              // Keep the reader's row when older history is inserted above it.
              .maintainVisibleContentPosition(true)
              // Hidden while the first position settles, as in the iOS feed.
              .opacity(this.scrollRestoring ? 0 : 1)
              .onScrollFrameBegin((offset: number, state: ScrollState): OnScrollFrameBeginHandlerResult => {
                if (offset < -2 && state !== ScrollState.Idle && !this.scrollRestoring) {
                  this.userScrolledUp = true;
                  this.followingEnd = false;
                  this.isAtBottom = false;
                  this.showScrollToBottom = true;
                }
                return { offsetRemain: offset };
              })
              .onScrollVisibleContentChange((start: VisibleListContentInfo, end: VisibleListContentInfo) => {
                if (this.scrollRestoring) {
                  if (start.index >= 0) {
                    this.visibleStartIndex = this.rowIndexForListIndex(start.index);
                  }
                  this.maybeSettleRestore();
                  return;
                }
                const rowCount: number = this.timelineDataSource.totalCount();
                if (rowCount === 0) {
                  return;
                }
                const startRow: number = this.rowIndexForListIndex(start.index);
                if (start.index >= 0 && startRow < rowCount) {
                  this.visibleStartIndex = startRow;
                }
                if (!this.followingEnd && this.rowIndexForListIndex(end.index) < rowCount - 1) {
                  this.isAtBottom = false;
                  this.showScrollToBottom = true;
                }
                if (this.followingEnd) {
                  // A fold or streamed row changed the height; keep the live end pinned.
                  let atEnd: boolean = true;
                  try {
                    atEnd = this.scroller.isAtEnd();
                  } catch (_caught) {
                    atEnd = true;
                  }
                  if (!atEnd) {
                    this.scrollToBottomNow();
                  }
                }
                this.persistScrollAnchor();
              })
              .onReachEnd(() => {
                if (this.scrollRestoring) {
                  const target: ThreadScrollTarget | null = resolveThreadScrollTarget(
                    this.scrollRowIds(),
                    this.restoreAnchor,
                  );
                  if (target !== null && target.atEnd) {
                    this.finishScrollRestore();
                  } else {
                    this.maybeSettleRestore();
                  }
                  return;
                }
                // Re-arm end following only at the end itself; a short release must not snap.
                this.followingEnd = true;
                this.userScrolledUp = false;
                this.isAtBottom = true;
                this.showScrollToBottom = false;
                this.persistScrollAnchor();
              })
              .onScrollStop(() => {
                if (this.scrollRestoring) {
                  this.maybeSettleRestore();
                  return;
                }
                if (this.timelineDataSource.totalCount() === 0) {
                  return;
                }
                let atEnd: boolean = false;
                try {
                  atEnd = this.scroller.isAtEnd();
                } catch (_caught) {
                  atEnd = false;
                }
                if (atEnd) {
                  this.followingEnd = true;
                  this.userScrolledUp = false;
                  this.isAtBottom = true;
                  this.showScrollToBottom = false;
                }
                this.persistScrollAnchor();
              })
              .onAreaChange((_oldArea: Area, _newArea: Area) => {
                if (this.scrollRestoring) {
                  this.maybeSettleRestore();
                  return;
                }
                // Keep the latest message visible above the keyboard when the viewport shrinks.
                if (this.followingEnd && this.messages.length > 0) {
                  this.scrollToBottomNow();
                }
              });
            }
          }
          .width('100%')
          .height('100%')
          .backgroundColor(IosTheme.SCREEN_BG);


        // Layer 2: Floating translucent top header. Keep the system status strip legible
        // independently of the glass over the scrolling conversation.
        Column() {
        if (this.foldableEdgeGlass && this.threadTopSystemInset() > 0) {
          Row() {}
            .width('100%')
            .height(this.threadTopSystemInset())
            .backgroundColor(IosTheme.SCREEN_BG);
        }

        Row({ space: 8 }) {
          if (this.sidebarToggleVisible) {
            Row() {
              // iOS useSidebarToggle.ts:21: expanded with the sidebar shown -> arrow.up.left.and.arrow.down.right;
              // sidebar hidden -> sidebar.left. Both traced from the macOS SF Symbols.
              NativeIcon({
                name: this.sidebarCollapsed ? NativeIcons.SIDEBAR_LEFT : NativeIcons.SIDEBAR_MAXIMIZE,
                glyphSize: 18,
                color: IosTheme.FOREGROUND,
              });
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .backgroundColor(ComposerTokens.GLASS_SURFACE)
            .backgroundBlurStyle(BlurStyle.Thin, { colorMode: IosTheme.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT, adaptiveColor: AdaptiveColor.DEFAULT, scale: 1.0 })
            .border({ width: 0.5, color: IosTheme.isDark ? 'rgba(255, 255, 255, 0.11)' : IosTheme.BORDER_SUBTLE })
            .id('t3-native-thread-sidebar-toggle')
            .accessibilityText(this.sidebarCollapsed ? 'Show sidebar' : 'Maximize content')
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.onToggleSidebar();
            });
          } else if (this.showBackButton) {
            Row() {
              this.BackIcon();
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .backgroundColor(ComposerTokens.GLASS_SURFACE)
            .backgroundBlurStyle(BlurStyle.Thin, { colorMode: IosTheme.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT, adaptiveColor: AdaptiveColor.DEFAULT, scale: 1.0 })
            .shadow({ radius: 12, color: ComposerTokens.SHADOW, offsetX: 0, offsetY: 3 })
            .border({ width: 0.5, color: IosTheme.isDark ? 'rgba(255, 255, 255, 0.11)' : IosTheme.BORDER_SUBTLE })
            .id('t3-native-thread-back-to-list')
            .accessibilityText('Back')
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              // The single column layout uses this button to leave the thread.
              this.onBack();
            });
          }

          Column({ space: 1 }) {
            Text(this.threadTitle.length > 0 ? this.threadTitle : 'Thread')
              .fontSize(IOS_THREAD_HEADER_FONT_SIZE)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
            Text(this.subtitleText())
              .fontSize(12)
              .fontColor(this.subtitleColor())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%');
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          .onClick((): void => {
            if (this.threadId.length > 0) {
              this.showThreadSettingsSheet = true;
            }
          })
          .bindSheet($$this.showThreadSettingsSheet, this.ThreadSettingsSheetBuilder(), {
            height: SheetSize.LARGE,
            showClose: false,
            backgroundColor: IosTheme.SCREEN_BG,
            dragBar: true,
            onDisappear: (): void => {
              this.showThreadSettingsSheet = false;
            },
          });

          // iOS ThreadHeader capsule order as rendered on iPhone 18 Pro Max: Terminal | Git | Files.
          Row({ space: 2 }) {
            ThreadHeaderTerminalButton({
              canOpenTerminal: this.canOpenTerminal,
              canOperate: this.canOpenTerminal && this.canOperateThread && !this.disconnected,
              projectScripts: this.projectScripts,
              terminalSessions: this.terminalSessions,
              activeTerminalId: this.activeTerminalId,
              onOpenTerminal: (terminalId: string): void => {
                this.onOpenTerminalSession(terminalId);
              },
              onOpenNewTerminal: (): void => {
                this.onOpenNewTerminal();
              },
              onRunProjectScript: (script: ProjectScriptView): void => {
                this.onRunProjectScript(script);
              },
            });
            ThreadHeaderActions({
              workspaceRoot: this.threadWorkspaceRoot,
              connectionEpoch: this.connectionEpoch,
              branchLabel: this.threadBranch,
              canOpenFiles: this.supportsFiles,
              filesVisible: this.filesVisible,
              canOpenTerminal: false,
              canOpenReview: this.canOpenReview,
              threadId: this.threadId,
              projectId: this.projectId,
              headerStore: this.threadHeaderStore,
              resolveHeaderStore: (): ThreadHeaderStore | null => this.resolveThreadHeaderStore(),
              onOpenFiles: (): void => {
                this.onOpenFiles();
              },
              onOpenReview: (): void => {
                this.onOpenReview('working-tree');
              },
              onOpenPullRequest: (url: string): void => {
                this.onOpenPullRequest(url);
              },
            });
            Row() {}
              .width(0)
              .height(0)
              .bindSheet($$this.guestShareSheetVisible, this.GuestShareSheetBuilder(), {
                detents: [SheetSize.FIT_CONTENT],
                backgroundColor: IosTheme.SCREEN_BG,
                dragBar: true,
                onDisappear: (): void => {
                  this.guestShareSheetVisible = false;
                },
              });
            Row() {}
              .width(0)
              .height(0)
              .bindSheet($$this.showTunnelPreviewSheet, this.TunnelPreviewSheetBuilder(), {
                height: SheetSize.LARGE,
                showClose: false,
                backgroundColor: IosTheme.SCREEN_BG,
                dragBar: true,
                onDisappear: (): void => {
                  this.showTunnelPreviewSheet = false;
                },
              });
          }
          .height(44)
          .padding({ left: 2, right: 2 })
          .borderRadius(22)
          .backgroundColor(ComposerTokens.GLASS_SURFACE)
          .backgroundBlurStyle(BlurStyle.Thin, { colorMode: IosTheme.isDark ? ThemeColorMode.DARK : ThemeColorMode.LIGHT, adaptiveColor: AdaptiveColor.DEFAULT, scale: 1.0 })
          .shadow({ radius: 12, color: ComposerTokens.SHADOW, offsetX: 0, offsetY: 3 })
          .border({ width: 0.5, color: IosTheme.isDark ? 'rgba(255, 255, 255, 0.11)' : IosTheme.BORDER_SUBTLE })
          .alignItems(VerticalAlign.Center);
        }
        .padding({ left: 12, right: 14, top: (this.foldableEdgeGlass ? 0 : this.threadTopSystemInset()) + 6, bottom: 18 })
        .width('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        .linearGradient({
          angle: 180,
          // On a foldable, restore the softened scroll edge instead of hiding the feed
          // underneath every glass pill with an opaque background. The status strip above is solid.
          colors: this.foldableEdgeGlass ? [
            [ComposerTokens.GRADIENT_BOTTOM, 0.0],
            [ComposerTokens.GRADIENT_MID, 0.65],
            [ComposerTokens.GRADIENT_TOP, 1.0],
          ] : [
            [IosTheme.SCREEN_BG, 0.0],
            [IosTheme.SCREEN_BG, 0.9],
            [ComposerTokens.GRADIENT_TOP, 1.0],
          ],
        });

        if (this.combinedError().length > 0) {
          Row({ space: 8 }) {
            Text(this.combinedError())
              .fontSize(12)
              .fontColor(IosTheme.DANGER_FG)
              .copyOption(CopyOptions.LocalDevice)
              .layoutWeight(1);
            if (this.localError.length > 0) {
              Text('✕')
                .fontSize(12)
                .fontColor(IosTheme.DANGER_FG)
                .padding(4)
                .onClick(() => {
                  this.localError = '';
                });
            }
          }
          .padding({ left: 16, right: 14, top: 6, bottom: 6 })
          .width('100%')
          .backgroundColor(IosTheme.DANGER_BG);
        }

        }
        .width('100%')
        .zIndex(30)
        .hitTestBehavior(HitTestMode.Transparent)
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          const h: number = Number(newArea.height);
          if (h > 0 && Math.abs(h - this.topOverlayHeight) >= 1) {
            this.topOverlayHeight = h;
          }
        });

        // Layer 3: Floating translucent bottom overlay (subagent/scroll pills + interactive cards + glass composer).
        Column() {
          if (this.subagentPillSegment() !== null || this.showScrollToBottom) {
            Row({ space: 16 }) {
              if (this.subagentPillSegment() !== null) {
                Row({ space: 6 }) {
                  SymbolGlyph($r('sys.symbol.person_2'))
                    .fontSize(13)
                    .fontColor([IosTheme.FOREGROUND]);
                  Text(this.subagentPillSegment()!.label)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(IosTheme.FOREGROUND)
                    .maxLines(1);
                }
                .height(44)
                .padding({ left: 13, right: 13 })
                .borderRadius(22)
                .backgroundColor(ComposerTokens.SURFACE)
                .border({ width: 0.5, color: ComposerTokens.BORDER })
                .alignItems(VerticalAlign.Center)
                .justifyContent(FlexAlign.Center)
                .shadow({ radius: 10, color: '#33000000', offsetX: 0, offsetY: 2 })
                .accessibilityText(this.subagentPillSegment()!.accessibilityLabel)
                .onClick(() => {
                  this.showAgentsSheet = true;
                });
              }

              if (this.showScrollToBottom) {
                ScrollToBottomButton({
                  onPress: (): void => {
                    this.handleScrollToBottomAction();
                  },
                });
              }
            }
            .zIndex(20)
            .margin({ bottom: 10 })
            .alignItems(VerticalAlign.Center)
            .hitTestBehavior(HitTestMode.Transparent);
          }
        if (this.hasComposerPinnedCards()) {
          Scroll() {
            Column({ space: 8 }) {
              ForEach(
                this.pendingRuntimeRequests,
                (request: PendingRuntimeRequestView) => {
                  if (request.kind === 'secret' || request.kind === 'secret_request') {
                    SecretRequestCard({
                      request: request,
                      canRespond: request.responseCapability === 'live' && !this.disconnected,
                      onSubmit: (requestId: string, answers: Record<string, Object>): Promise<void> =>
                        this.onRespondUserInput(requestId, answers),
                      onDismiss: (requestId: string): Promise<void> =>
                        this.onDismissUserInput(requestId),
                    });
                  } else if (request.kind === 'link' || request.kind === 'oauth' || request.kind === 'url') {
                    LinkRequestCard({
                      request: request,
                      canRespond: request.responseCapability === 'live' && !this.disconnected,
                      onRespond: (requestId: string, decision: string, feedback: string): Promise<void> =>
                        this.onRespondApproval(requestId, decision, feedback),
                    });
                  } else if (request.kind === 'feedback' || request.kind === 'rating') {
                    FeedbackRequestCard({
                      request: request,
                      canRespond: request.responseCapability === 'live' && !this.disconnected,
                      onRespond: (requestId: string, decision: string, feedback: string): Promise<void> =>
                        this.onRespondApproval(requestId, decision, feedback),
                    });
                  } else if (request.category === 'user_input') {
                    PendingUserInputCard({
                      request: request,
                      canRespond: request.responseCapability === 'live',
                      canOperate: this.canOperateThread,
                      offline: this.disconnected,
                      onStop: (): void => {
                        this.handleStop().catch(() => {});
                      },
                      onSubmit: (requestId: string, answers: Record<string, Object>): Promise<void> =>
                        this.onRespondUserInput(requestId, answers),
                      onDismiss: (requestId: string): Promise<void> =>
                        this.onDismissUserInput(requestId),
                    });
                  } else {
                    PendingApprovalCard({
                      request: request,
                      canRespond: request.responseCapability === 'live',
                      canOperate: this.canOperateThread,
                      offline: this.disconnected,
                      onRespond: (requestId: string, decision: string, feedback: string): Promise<void> =>
                        this.onRespondApproval(requestId, decision, feedback),
                    });
                  }
                },
                (request: PendingRuntimeRequestView): string =>
                  `${request.requestId}|${request.status}|${request.responseCapability}`,
              );

              // ProposedPlan / TodoSteps / Queue: not pinned above composer (iOS parity).
              // Queue resume stays on ComposerActionButton; plan/todo belong in the feed.
            }
            .width('100%')
            .padding({ left: this.feedHorizontalPadding(), right: this.feedHorizontalPadding(), top: 6, bottom: 6 });
          }
          .width('100%')
          .constraintSize({ maxHeight: 420 })
          .scrollBar(BarState.Off)
          .backgroundColor(Color.Transparent);
        }

      if (this.freshSessionPending) {
        Row({ space: 10 }) {
          Text("Your next message starts a fresh session. The agent won't see earlier messages in this thread.")
            .fontSize(13)
            .fontColor(IosTheme.WARNING_FG)
            .layoutWeight(1);
          Button('Keep')
            .fontSize(13)
            .height(32)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .onClick((): void => {
              this.onDismissFreshSession();
            });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .backgroundColor(IosTheme.WARNING_BG);
      }

      if (this.showSlashSheet) {
        Column() {
          this.SlashPopover();
        }
        .width('100%')
        .padding({ left: 12, right: 12, bottom: 8 });
      }

      ComposerSurface({
        usesLargeControls: this.usesLargeControls,
        bottomInset: this.foldableEdgeGlass ? 0 : this.threadBottomSystemInset(),
        translucentThreadBackdrop: this.foldableEdgeGlass,
      }) {
        this.ComposerContent();
      }
      if (this.foldableEdgeGlass && this.threadBottomSystemInset() > 0) {
        Row() {}
          .width('100%')
          .height(this.threadBottomSystemInset())
          .backgroundColor(IosTheme.SCREEN_BG);
      }
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .position({ x: 0, y: '100%' })
        .markAnchor({ x: 0, y: '100%' })
        .zIndex(30)
        .hitTestBehavior(HitTestMode.Transparent)
        .onAreaChange((_oldArea: Area, newArea: Area): void => {
          const h: number = Number(newArea.height);
          if (h > 0 && Math.abs(h - this.bottomOverlayHeight) >= 1) {
            this.bottomOverlayHeight = h;
          }
        });
      }
      .width('100%')
      .height('100%')
      .backgroundColor(IosTheme.SCREEN_BG)
      // ArkUI keys a bindSheet by its host node. The model picker owns the
      // root Stack; binding Agents here keeps its false state from closing it.
      .bindSheet($$this.showAgentsSheet, this.AgentsSheetBuilder(), {
        height: SheetSize.MEDIUM,
        showClose: false,
        backgroundColor: IosTheme.SCREEN_BG,
        onDisappear: (): void => {
          this.showAgentsSheet = false;
        },
      });

      if (this.previewAttachment !== null) {
        ThreadAttachmentPreviewModal({
          attachment: this.previewAttachment,
          resolveAttachmentUrl: this.resolveAttachmentUrl,
          onClose: (): void => {
            this.previewAttachment = null;
          },
        });
      }

      if (this.previewImageUrl.length > 0) {
        Column() {
          Row({ space: 10 }) {
            Text(this.previewImageTitle.length > 0 ? this.previewImageTitle : 'Image')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
            Row() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(16)
                .fontColor(['#FFFFFF']);
            }
            .width(36)
            .height(36)
            .borderRadius(18)
            .backgroundColor('rgba(255, 255, 255, 0.16)')
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.previewImageUrl = '';
              this.previewImageTitle = '';
            });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 44, bottom: 12 })
          .alignItems(VerticalAlign.Center);

          Column() {
            ThreadFileImagePreview({
              uri: this.previewImageUrl,
              name: this.previewImageTitle,
            });
          }
          .width('100%')
          .layoutWeight(1)
          .onClick(() => {
            this.previewImageUrl = '';
            this.previewImageTitle = '';
          });
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#E6000000')
        .zIndex(120);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
    .bindSheet($$this.showModelPicker, this.ModelPickerSheetBuilder(), {
      height: SheetSize.LARGE,
      showClose: false,
      backgroundColor: ComposerTokens.SHEET_BG,
      onDisappear: (): void => {
        this.showModelPicker = false;
      },
    });
  }
}
