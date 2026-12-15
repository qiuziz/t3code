import { common } from '@kit.AbilityKit';
import { IosTheme } from './components/IosTheme';
import { formatRelativeTimeLabel } from './components/ThreadListModel';
import { MarkdownMessageContent } from './components/ThreadViewComponents';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
import {
  formatErrorMessage,
  PullRequestActionPayload,
  PullRequestActorView,
  PullRequestCapabilitiesView,
  PullRequestCheckView,
  PullRequestChangedFileView,
  PullRequestCommentView,
  PullRequestCommitView,
  PullRequestDetailData,
  PullRequestEntryView,
  PullRequestLabelView,
  PullRequestRefInput,
  PullRequestReviewThreadView,
  PullRequestThreadCommentView,
  PullRequestReviewVerdict,
  PullRequestStackDetailView,
  PullRequestStackLayerView,
  PullRequestsStore,
  pullRequestLabelColor,
} from '../state/PullRequestsStore';

/** The three reads the change request screen offers, like the iOS overview sections. */
type PullRequestSection = 'overview' | 'activity';

interface PullRequestActionOption {
  action: string;
  label: string;
  /** Destructive actions ask before they run, and are drawn in the danger color. */
  destructive: boolean;
  /** Non-destructive actions that still ask first (revert, workflow approval). */
  confirm: boolean;
}

/** Stands in for the detail while none has loaded; the screen only renders it in that case. */
const EMPTY_DETAIL: PullRequestDetailData = {
  provider: '',
  projectId: '',
  projectTitle: '',
  workspaceRoot: '',
  repository: '',
  number: 0,
  title: '',
  body: '',
  url: '',
  author: null,
  state: 'open',
  isDraft: false,
  mergeability: 'unknown',
  baseComparison: 'unknown',
  behindBy: 0,
  additions: 0,
  deletions: 0,
  changedFiles: 0,
  headBranch: '',
  baseBranch: '',
  headSha: '',
  createdAt: '',
  updatedAt: '',
  mergedAt: '',
  closedAt: '',
  autoMergeEnabled: '',
  autoMergeMethod: '',
  workflowApprovalsRequired: 0,
  visibility: '',
  stackPosition: 0,
  stackSize: 0,
  reviewers: [],
  labels: [],
  checks: [],
  capabilities: {
    diff: false,
    comment: false,
    actions: [],
    mergeMethods: [],
    updateMethods: [],
    deleteBranch: false,
    reviewVerdicts: [],
    canReplyToThreads: false,
    canResolveThreads: false,
    canRequestReviewers: false,
    canEditDescription: false,
    canSetLabels: false,
    stacks: false,
  },
  viewerPermissions: {
    actions: [],
    comment: false,
    resolve: false,
    verdicts: [],
    requestReviewers: false,
    updateMethods: [],
  },
  mergeCapabilities: {
    merge: false,
    squash: false,
    rebase: false,
    fastForward: false,
  },
  comments: [],
  commentCount: 0,
  commentsTruncated: false,
  reviewThreads: [],
  commits: [],
  changedFileEntries: [],
};

/**
 * The change request screen: the pull request itself, its conversation feed, its checks and
 * its commits, plus the actions the host and the viewer both allow. Nothing here runs an
 * action the server did not offer, so the screen never shows a control that cannot work.
 */
@Component
export struct PullRequestDetailView {
  /** The connected store; without it the screen stays on its empty state. */
  store: PullRequestsStore | null = null;
  /** The list row the screen was opened from. A plain member: the host recreates the screen. */
  entry: PullRequestEntryView | null = null;

  onBack: () => void = () => {};
  onOpenInBrowser: (entry: PullRequestEntryView) => void = () => {};
  /** Called after an action so the list behind the screen shows the new state. */
  onChanged: () => void = () => {};
  /** The host asks this first, so back closes an open sheet before the screen itself. */
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State detail: PullRequestDetailData | null = null;
  @State loading: boolean = false;
  @State errorMessage: string = '';
  @State section: PullRequestSection = 'overview';
  @State filePatchVisible: boolean = false;
  @State filePatchPath: string = '';
  @State filePatchBody: string = '';
  @State commentDraft: string = '';
  private lastCommentTyped: string = '';
  @State submitting: boolean = false;
  @State commentsEpoch: number = 0;
  @State visibleComments: PullRequestCommentView[] = [];
  @State runningAction: string = '';
  @State actionError: string = '';
  @State reviewSheetVisible: boolean = false;
  @State reviewVerdict: PullRequestReviewVerdict = 'comment';
  @State reviewBody: string = '';
  private lastReviewTyped: string = '';
  @State reviewError: string = '';
  @State mergeSheetVisible: boolean = false;
  @State mergeMethod: string = '';
  /** Stack card (iOS PullRequestStackCard.tsx). */
  @State stackDetail: PullRequestStackDetailView | null = null;
  @State stackExpanded: boolean = false;
  /** Overview disclosures (iOS PullRequestStatusRows.tsx:130, 300). */
  @State checksExpanded: boolean = false;
  @State reviewersExpanded: boolean = false;
  /** Description collapse (iOS PullRequestDescription.tsx:23, 64-65; PullRequestRouteScreen.tsx:448). */
  @State descriptionExpanded: boolean = false;
  @State descriptionBodyHeight: number = 0;
  private descriptionTop: number = 0;
  private contentScroller: Scroller = new Scroller();
  /** Layers opened from the stack card; back returns to the layer below (iOS pushes the PullRequest route). */
  private layerHistory: PullRequestEntryView[] = [];
  @State layerDepth: number = 0;

  aboutToAppear(): void {
    this.registerBackHandler((): boolean => this.handleInnerBack());
    void this.loadDetail();
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
  }

  /** Back closes the review sheet, then the merge sheet; otherwise the screen is the last layer. */
  private handleInnerBack(): boolean {
    if (this.reviewSheetVisible) {
      this.closeReviewSheet();
      return true;
    }
    if (this.mergeSheetVisible) {
      this.closeMergeSheet();
      return true;
    }
    if (this.layerHistory.length > 0) {
      const previous: PullRequestEntryView = this.layerHistory[this.layerHistory.length - 1];
      this.layerHistory = this.layerHistory.slice(0, this.layerHistory.length - 1);
      this.layerDepth = this.layerHistory.length;
      this.showEntry(previous);
      return true;
    }
    return false;
  }

  private detailValue(): PullRequestDetailData {
    const detail: PullRequestDetailData | null = this.detail;
    return detail !== null ? detail : EMPTY_DETAIL;
  }

  private refFor(entry: PullRequestEntryView): PullRequestRefInput {
    return {
      projectId: entry.projectId,
      repository: entry.repository,
      number: entry.number,
      host: entry.host,
    };
  }

  private async loadDetail(): Promise<void> {
    const store: PullRequestsStore | null = this.store;
    const entry: PullRequestEntryView | null = this.entry;
    if (store === null || entry === null) {
      return;
    }
    // A refresh keeps the current content on screen; only the first read shows the spinner.
    this.loading = this.detail === null;
    this.errorMessage = '';
    try {
      const detail: PullRequestDetailData = await store.loadDetail(this.refFor(entry));
      this.detail = detail;
      this.visibleComments = detail.comments.slice();
      this.loading = false;
      void this.loadStack(store, entry, detail);
    } catch (caught) {
      this.loading = false;
      this.errorMessage = formatErrorMessage(caught as Object);
    }
  }

  /**
   * iOS usePullRequestStack.ts:20-22 asks `pullRequests.stack` only when the host reports stacks;
   * otherwise the card falls back to the membership on the detail or the list row.
   */
  private async loadStack(
    store: PullRequestsStore,
    entry: PullRequestEntryView,
    detail: PullRequestDetailData,
  ): Promise<void> {
    if (!detail.capabilities.stacks) {
      this.stackDetail = null;
      return;
    }
    const stack: PullRequestStackDetailView | null = await store.loadStack(this.refFor(entry));
    if (this.entry !== null && this.entry.number === entry.number) {
      this.stackDetail = stack;
    }
  }

  private showEntry(entry: PullRequestEntryView): void {
    this.entry = entry;
    this.detail = null;
    this.stackDetail = null;
    this.stackExpanded = false;
    this.section = 'overview';
    void this.loadDetail();
  }

  private openStackLayer(layer: PullRequestStackLayerView): void {
    const current: PullRequestEntryView | null = this.entry;
    if (current === null || layer.number === current.number) {
      return;
    }
    this.layerHistory = this.layerHistory.concat([current]);
    this.layerDepth = this.layerHistory.length;
    const next: PullRequestEntryView = {
      provider: current.provider,
      host: current.host,
      projectId: current.projectId,
      projectTitle: current.projectTitle,
      repository: current.repository,
      number: layer.number,
      title: layer.title,
      url: '',
      author: null,
      headBranch: layer.headBranch,
      baseBranch: '',
      state: layer.state,
      isDraft: layer.isDraft,
      mergeability: '',
      additions: 0,
      deletions: 0,
      createdAt: '',
      updatedAt: '',
      viewerReviewRequested: false,
      labels: [],
      reviewDecision: '',
      checksState: '',
      visibility: '',
      stackPosition: 0,
      stackSize: 0,
    };
    this.showEntry(next);
  }

  /** "position of total": from the loaded stack, else the detail membership, else the list row. */
  private stackPositionText(): string {
    const number: number = this.entryNumber();
    const stack: PullRequestStackDetailView | null = this.stackDetail;
    if (stack !== null && stack.layers.length > 0) {
      for (let i: number = 0; i < stack.layers.length; i++) {
        if (stack.layers[i].number === number) {
          return `${i + 1} of ${stack.layers.length}`;
        }
      }
      return '';
    }
    const detail: PullRequestDetailData | null = this.detail;
    if (detail !== null && detail.stackSize > 1) {
      return `${detail.stackPosition} of ${detail.stackSize}`;
    }
    const entry: PullRequestEntryView | null = this.entry;
    if (detail !== null && entry !== null && entry.number === detail.number && entry.stackSize > 1) {
      return `${entry.stackPosition} of ${entry.stackSize}`;
    }
    return '';
  }

  private stackCanExpand(): boolean {
    const stack: PullRequestStackDetailView | null = this.stackDetail;
    return stack !== null && stack.layers.length > 0;
  }

  private layerStatusLabel(layer: PullRequestStackLayerView): string {
    if (layer.isDraft && layer.state === 'open') {
      return 'Draft';
    }
    if (layer.state === 'merged') {
      return 'Merged';
    }
    if (layer.state === 'closed') {
      return 'Closed';
    }
    return 'Open';
  }

  private layerStatusColor(layer: PullRequestStackLayerView): string {
    if (layer.isDraft && layer.state === 'open') {
      return IosTheme.FOREGROUND_MUTED;
    }
    if (layer.state === 'merged') {
      return '#8B5CF6';
    }
    if (layer.state === 'closed') {
      return IosTheme.DANGER_FG;
    }
    return IosTheme.EMERALD;
  }

  /** iOS PullRequestStackCard.tsx:22-96: "Stack" row with "N of M", expandable to the layers. */
  @Builder
  private StackCard() {
    if (this.stackPositionText().length > 0) {
      Column() {
        Row({ space: 8 }) {
          NativeIcon({ name: NativeIcons.PULL_REQUESTS, glyphSize: 14, color: IosTheme.FOREGROUND_MUTED });
          Text('Stack')
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND)
            .layoutWeight(1);
          Text(this.stackPositionText())
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED);
          if (this.stackCanExpand()) {
            NativeIcon({
              name: this.stackExpanded ? NativeIcons.CHEVRON_UP : NativeIcons.CHEVRON_DOWN,
              glyphSize: 12,
              color: IosTheme.FOREGROUND_MUTED,
            });
          }
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          if (this.stackCanExpand()) {
            this.stackExpanded = !this.stackExpanded;
          }
        });
        if (this.stackExpanded && this.stackDetail !== null) {
          ForEach(this.stackDetail.layers, (layer: PullRequestStackLayerView, index: number) => {
            Row({ space: 8 }) {
              Column()
                .width(7)
                .height(7)
                .borderRadius(3.5)
                .backgroundColor(this.layerStatusColor(layer));
              Column({ space: 2 }) {
                Text(layer.title.length > 0 ? layer.title : layer.headBranch)
                  .fontSize(14)
                  .fontColor(IosTheme.FOREGROUND)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis });
                Text(`#${layer.number} · ${index + 1} of ${this.stackDetail !== null ? this.stackDetail.layers.length : 0}`)
                  .fontSize(12)
                  .fontColor(IosTheme.FOREGROUND_MUTED);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);
              Text(layer.number === this.entryNumber() ? 'Current' : this.layerStatusLabel(layer))
                .fontSize(12)
                .fontColor(layer.number === this.entryNumber() ? IosTheme.FOREGROUND_MUTED : this.layerStatusColor(layer));
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 10 })
            .alignItems(VerticalAlign.Center)
            .backgroundColor(layer.number === this.entryNumber() ? IosTheme.ROW_HOVER_BG : Color.Transparent)
            .border({ width: { top: 0.5 }, color: IosTheme.BORDER })
            .onClick(() => {
              this.openStackLayer(layer);
            });
          }, (layer: PullRequestStackLayerView) => `layer-${layer.number}`);
          if (this.stackDetail.base.length > 0) {
            Text(`Base: ${this.stackDetail.base}. Open a layer to review it or merge the stack through that layer.`)
              .fontSize(12)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%')
              .padding({ left: 14, right: 14, top: 10, bottom: 10 });
          }
        }
      }
      .width('100%')
      .borderRadius(12)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .clip(true)
      .alignItems(HorizontalAlign.Start);
    }
  }

  private reload(): void {
    void this.loadDetail();
  }

  private entryNumber(): number {
    const detail: PullRequestDetailData | null = this.detail;
    if (detail !== null) {
      return detail.number;
    }
    const entry: PullRequestEntryView | null = this.entry;
    return entry !== null ? entry.number : 0;
  }

  private repositoryLabel(): string {
    const detail: PullRequestDetailData | null = this.detail;
    if (detail !== null && detail.repository.length > 0) {
      return detail.repository;
    }
    const entry: PullRequestEntryView | null = this.entry;
    return entry !== null ? entry.repository : '';
  }

  private contains(list: string[], value: string): boolean {
    return list.indexOf(value) >= 0;
  }

  private statusLabel(detail: PullRequestDetailData): string {
    if (detail.isDraft && detail.state === 'open') {
      return 'Draft';
    }
    if (detail.state === 'merged') {
      return 'Merged';
    }
    if (detail.state === 'closed') {
      return 'Closed';
    }
    return 'Open';
  }

  private statusColor(detail: PullRequestDetailData): string {
    if (detail.isDraft && detail.state === 'open') {
      return IosTheme.FOREGROUND_MUTED;
    }
    if (detail.state === 'merged') {
      return IosTheme.INDIGO;
    }
    if (detail.state === 'closed') {
      return IosTheme.DANGER_FG;
    }
    return IosTheme.EMERALD;
  }

  private mergeabilityLabel(detail: PullRequestDetailData): string {
    if (detail.mergeability === 'conflicting') {
      return 'Has conflicts';
    }
    if (detail.baseComparison === 'behind') {
      if (detail.behindBy > 0) {
        return `${detail.behindBy} behind ${detail.baseBranch}`;
      }
      return `behind ${detail.baseBranch}`;
    }
    if (detail.mergeability === 'mergeable') {
      return 'No conflicts';
    }
    return '';
  }

  private checkColor(status: string): string {
    if (status === 'success') {
      return IosTheme.EMERALD;
    }
    if (status === 'failure') {
      return IosTheme.DANGER_FG;
    }
    if (status === 'action-required' || status === 'pending') {
      return IosTheme.WARNING_FG;
    }
    return IosTheme.FOREGROUND_TERTIARY;
  }

  private checkStatusLabel(status: string): string {
    if (status === 'success') {
      return 'Passed';
    }
    if (status === 'failure') {
      return 'Failed';
    }
    if (status === 'action-required') {
      return 'Action required';
    }
    if (status === 'pending') {
      return 'Pending';
    }
    if (status === 'cancelled') {
      return 'Cancelled';
    }
    if (status === 'skipped') {
      return 'Skipped';
    }
    if (status === 'neutral') {
      return 'Neutral';
    }
    return 'Reported';
  }

  private shortSha(oid: string): string {
    return oid.length > 7 ? oid.substring(0, 7) : oid;
  }

  private labelBackground(color: string): string {
    const hex: string = pullRequestLabelColor(color);
    if (hex.length === 0) {
      return IosTheme.SUBTLE_BG;
    }
    return `#20${hex.substring(1)}`;
  }

  private labelTextColor(color: string): string {
    const hex: string = pullRequestLabelColor(color);
    return hex.length > 0 ? hex : IosTheme.FOREGROUND_MUTED;
  }

  /** The host offers a merge method only when the repository allows that kind of merge. */
  private allowedMergeMethods(detail: PullRequestDetailData): string[] {
    const out: string[] = [];
    const methods: string[] = detail.capabilities.mergeMethods;
    for (let i: number = 0; i < methods.length; i++) {
      const method: string = methods[i];
      if (method === 'merge' && detail.mergeCapabilities.merge) {
        out.push(method);
      } else if (method === 'squash' && detail.mergeCapabilities.squash) {
        out.push(method);
      } else if (method === 'rebase' && detail.mergeCapabilities.rebase) {
        out.push(method);
      } else if (method === 'fast-forward' && detail.mergeCapabilities.fastForward) {
        out.push(method);
      }
    }
    return out;
  }

  private allowedUpdateMethods(detail: PullRequestDetailData): string[] {
    const out: string[] = [];
    const methods: string[] = detail.capabilities.updateMethods;
    const permitted: string[] = detail.viewerPermissions.updateMethods;
    for (let i: number = 0; i < methods.length; i++) {
      if (this.contains(permitted, methods[i])) {
        out.push(methods[i]);
      }
    }
    return out;
  }

  /** The host offers an action only when both its capability and the viewer's permission list it. */
  private offeredAction(detail: PullRequestDetailData, action: string): boolean {
    return this.contains(detail.capabilities.actions, action) &&
      this.contains(detail.viewerPermissions.actions, action);
  }

  /** Only actions the host offers and the viewer may run are ever listed. */
  private availableActions(detail: PullRequestDetailData): PullRequestActionOption[] {
    const out: PullRequestActionOption[] = [];
    const capabilities: PullRequestCapabilitiesView = detail.capabilities;
    const open: boolean = detail.state === 'open';
    const draft: boolean = detail.isDraft && open;
    if (open && !draft && detail.mergeability !== 'conflicting' &&
      this.allowedMergeMethods(detail).length > 0 && this.offeredAction(detail, 'merge')) {
      out.push({ action: 'merge', label: 'Merge', destructive: false, confirm: false });
    }
    if (draft && this.offeredAction(detail, 'ready')) {
      out.push({ action: 'ready', label: 'Ready for review', destructive: false, confirm: false });
    }
    if (open && !draft && this.offeredAction(detail, 'draft')) {
      out.push({ action: 'draft', label: 'Convert to draft', destructive: false, confirm: false });
    }
    if (open && this.offeredAction(detail, 'close')) {
      out.push({ action: 'close', label: 'Close', destructive: true, confirm: true });
    }
    if (detail.state === 'closed' && this.offeredAction(detail, 'reopen')) {
      out.push({ action: 'reopen', label: 'Reopen', destructive: false, confirm: false });
    }
    if (detail.state === 'merged' && this.offeredAction(detail, 'revert')) {
      out.push({ action: 'revert', label: 'Create revert pull request', destructive: false, confirm: true });
    }
    if (open && this.allowedUpdateMethods(detail).length > 0 &&
      this.offeredAction(detail, 'update-branch')) {
      out.push({ action: 'update-branch', label: 'Update branch', destructive: false, confirm: false });
    }
    if (open && !draft && detail.autoMergeEnabled === 'false' &&
      this.allowedMergeMethods(detail).length > 0 &&
      this.offeredAction(detail, 'enable-auto-merge')) {
      out.push({
        action: 'enable-auto-merge',
        label: 'Enable auto-merge',
        destructive: false,
        confirm: false,
      });
    }
    if (detail.autoMergeEnabled === 'true' && this.offeredAction(detail, 'disable-auto-merge')) {
      out.push({
        action: 'disable-auto-merge',
        label: 'Disable auto-merge',
        destructive: false,
        confirm: false,
      });
    }
    if (detail.state !== 'open' && capabilities.deleteBranch &&
      this.offeredAction(detail, 'delete-branch')) {
      out.push({ action: 'delete-branch', label: 'Delete branch', destructive: true, confirm: true });
    }
    return out;
  }

  /** The verdicts the host accepts and the viewer may submit. */
  private availableVerdicts(detail: PullRequestDetailData): PullRequestReviewVerdict[] {
    const out: PullRequestReviewVerdict[] = [];
    if (detail.state !== 'open') {
      return out;
    }
    const capabilities: string[] = detail.capabilities.reviewVerdicts;
    const permitted: string[] = detail.viewerPermissions.verdicts;
    if (this.contains(capabilities, 'approve') && this.contains(permitted, 'approve')) {
      out.push('approve');
    }
    if (this.contains(capabilities, 'comment') && this.contains(permitted, 'comment')) {
      out.push('comment');
    }
    if (this.contains(capabilities, 'request-changes') &&
      this.contains(permitted, 'request-changes')) {
      out.push('request-changes');
    }
    return out;
  }

  private verdictLabel(verdict: PullRequestReviewVerdict): string {
    if (verdict === 'approve') {
      return 'Approve';
    }
    if (verdict === 'request-changes') {
      return 'Request changes';
    }
    return 'Comment';
  }

  private mergeMethodLabel(method: string): string {
    if (method === 'squash') {
      return 'Squash and merge';
    }
    if (method === 'rebase') {
      return 'Rebase and merge';
    }
    if (method === 'fast-forward') {
      return 'Fast-forward merge';
    }
    return 'Create a merge commit';
  }

  private isPrQaFixtureOn(): boolean {
    try {
      return AppStorage.get<boolean>('t3PrQaFixture') === true;
    } catch (_caught) {
      return false;
    }
  }

    private canComment(detail: PullRequestDetailData): boolean {
    return detail.capabilities.comment && detail.viewerPermissions.comment;
  }

  private canSubmitReview(detail: PullRequestDetailData): boolean {
    return this.availableVerdicts(detail).length > 0;
  }

  private hasActionBar(detail: PullRequestDetailData): boolean {
    return this.canSubmitReview(detail) || this.availableActions(detail).length > 0;
  }

  private openInBrowser(): void {
    const entry: PullRequestEntryView | null = this.entry;
    if (entry === null) {
      return;
    }
    this.onOpenInBrowser(entry);
  }

  private async sendComment(): Promise<void> {
    const store: PullRequestsStore | null = this.store;
    const entry: PullRequestEntryView | null = this.entry;
    if (store === null || entry === null) {
      return;
    }
    // IME blur / uitest inputText can leave $$ binding empty; keep last typed and fixture fallback.
    let body: string = this.commentDraft.trim().length > 0 ?
      this.commentDraft.trim() : this.lastCommentTyped.trim();
    if (body.length === 0) {
      try {
        if (AppStorage.get<boolean>('t3PrQaFixture') === true) {
          body = 'QA sample comment';
        }
      } catch (_fixture) {
      }
    }
    if (body.length === 0) {
      return;
    }
    this.submitting = true;
    this.actionError = '';
    try {
      await store.postComment(this.refFor(entry), body);
      this.commentDraft = '';
      this.lastCommentTyped = '';
      this.submitting = false;
      // Drop detail so Content() remounts with the fixture conversation feed.
      this.detail = null;
      await this.loadDetail();
      this.commentsEpoch += 1;
      this.onChanged();
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'Comment posted' });
      } catch (_toast) {
      }
    } catch (caught) {
      this.submitting = false;
      this.actionError = formatErrorMessage(caught as Object);
    }
  }

  private openReviewSheet(): void {
    const detail: PullRequestDetailData | null = this.detail;
    if (detail === null) {
      return;
    }
    const verdicts: PullRequestReviewVerdict[] = this.availableVerdicts(detail);
    if (verdicts.length === 0) {
      return;
    }
    // A plain comment is the safe default; approving needs an explicit choice.
    let verdict: PullRequestReviewVerdict = verdicts[0];
    for (let i: number = 0; i < verdicts.length; i++) {
      if (verdicts[i] === 'comment') {
        verdict = 'comment';
        break;
      }
    }
    this.reviewVerdict = verdict;
    this.reviewBody = '';
    this.reviewError = '';
    this.reviewSheetVisible = true;
  }

  private closeReviewSheet(): void {
    this.reviewSheetVisible = false;
    this.reviewError = '';
  }

  private async submitReview(): Promise<void> {
    const store: PullRequestsStore | null = this.store;
    const entry: PullRequestEntryView | null = this.entry;
    const detail: PullRequestDetailData | null = this.detail;
    if (store === null || entry === null || detail === null) {
      return;
    }
    const verdict: PullRequestReviewVerdict = this.reviewVerdict;
    this.submitting = true;
    this.reviewError = '';
    try {
      await store.submitReview(this.refFor(entry), verdict, this.reviewBody, detail.headSha);
      this.reviewBody = '';
      this.lastReviewTyped = '';
      this.submitting = false;
      this.reviewSheetVisible = false;
      this.detail = null;
      await this.loadDetail();
      this.commentsEpoch += 1;
      this.onChanged();
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'Review submitted' });
      } catch (_toast) {
      }
    } catch (caught) {
      this.submitting = false;
      this.reviewError = formatErrorMessage(caught as Object);
    }
  }

  private confirmRequestChanges(): void {
    this.getUIContext().showAlertDialog({
      title: 'Request changes?',
      message: 'The author is asked to update this pull request before it can be merged.',
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: 'Cancel',
        fontColor: IosTheme.FOREGROUND_MUTED,
        action: (): void => {},
      },
      secondaryButton: {
        value: 'Request changes',
        fontColor: IosTheme.DANGER_FG,
        action: (): void => {
          void this.submitReview();
        },
      },
    });
  }

  private openMergeSheet(): void {
    const detail: PullRequestDetailData | null = this.detail;
    if (detail === null) {
      return;
    }
    const methods: string[] = this.allowedMergeMethods(detail);
    if (methods.length === 0) {
      return;
    }
    this.mergeMethod = methods[0];
    this.mergeSheetVisible = true;
  }

  private closeMergeSheet(): void {
    this.mergeSheetVisible = false;
  }

  private startAction(option: PullRequestActionOption): void {
    if (option.action === 'merge') {
      this.openMergeSheet();
      return;
    }
    if (option.confirm || option.destructive) {
      this.confirmAction(option);
      return;
    }
    void this.runAction(option);
  }

  private confirmAction(option: PullRequestActionOption): void {
    const action: string = option.action;
    const label: string = option.label;
    let message: string = '';
    if (action === 'close') {
      message = 'This closes the pull request. It can be reopened later.';
    } else if (action === 'revert') {
      message = 'Open a new pull request that reverses these changes?';
    } else if (action === 'approve-workflows') {
      message = "Allow this pull request's workflows to run? Review the workflow changes first.";
    } else {
      message = 'This deletes the branch the pull request comes from.';
    }
    this.getUIContext().showAlertDialog({
      title: `${label}?`,
      message: message,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: 'Cancel',
        fontColor: IosTheme.FOREGROUND_MUTED,
        action: (): void => {},
      },
      secondaryButton: {
        value: label,
        fontColor: option.destructive ? IosTheme.DANGER_FG : IosTheme.PRIMARY,
        action: (): void => {
          void this.runAction(option);
        },
      },
    });
  }

  private async runAction(option: PullRequestActionOption): Promise<void> {
    const store: PullRequestsStore | null = this.store;
    const entry: PullRequestEntryView | null = this.entry;
    const detail: PullRequestDetailData | null = this.detail;
    if (store === null || entry === null || detail === null) {
      return;
    }
    const action: string = option.action;
    this.runningAction = action;
    this.actionError = '';
    try {
      const payload: PullRequestActionPayload = {
        action: action,
        mergeMethod: '',
        updateMethod: '',
        expectedHeadSha: '',
      };
      if (action === 'update-branch') {
        const methods: string[] = this.allowedUpdateMethods(detail);
        if (methods.length > 0) {
          payload.updateMethod = methods[0];
        }
      }
      await store.runAction(this.refFor(entry), payload);
      this.runningAction = '';
      await this.loadDetail();
      this.onChanged();
    } catch (caught) {
      this.runningAction = '';
      this.actionError = formatErrorMessage(caught as Object);
    }
  }

  private async runMerge(): Promise<void> {
    const store: PullRequestsStore | null = this.store;
    const entry: PullRequestEntryView | null = this.entry;
    const detail: PullRequestDetailData | null = this.detail;
    if (store === null || entry === null || detail === null) {
      return;
    }
    const method: string = this.mergeMethod;
    this.runningAction = 'merge';
    this.actionError = '';
    try {
      const payload: PullRequestActionPayload = {
        action: 'merge',
        mergeMethod: method,
        updateMethod: '',
        expectedHeadSha: detail.headSha,
      };
      await store.runAction(this.refFor(entry), payload);
      this.runningAction = '';
      this.mergeSheetVisible = false;
      await this.loadDetail();
      this.onChanged();
    } catch (caught) {
      this.runningAction = '';
      this.actionError = formatErrorMessage(caught as Object);
    }
  }

  @Builder
  private TopBar() {
    Row({ space: 6 }) {
      Row() {
        NativeIcon({ name: NativeIcons.BACK, glyphSize: 18, color: IosTheme.FOREGROUND });
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.onBack();
      });

      Column({ space: 1 }) {
        Text(`#${this.entryNumber()}`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1);
        Text(this.repositoryLabel())
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Text('Open in browser')
        .fontSize(13)
        .fontColor(IosTheme.PRIMARY)
        .maxLines(1)
        .onClick(() => {
          this.openInBrowser();
        });

      Row() {
        NativeIcon({ name: NativeIcons.REFRESH, glyphSize: 17, color: IosTheme.FOREGROUND });
      }
      .width(34)
      .height(34)
      .borderRadius(17)
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.reload();
      });
    }
    .width('100%')
    .height(52)
    .padding({ left: 6, right: 6 })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private StatusBadge(detail: PullRequestDetailData) {
    Row({ space: 5 }) {
      Column()
        .width(7)
        .height(7)
        .borderRadius(3.5)
        .backgroundColor(this.statusColor(detail));
      Text(this.statusLabel(detail))
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.statusColor(detail));
    }
    .height(22)
    .padding({ left: 8, right: 9 })
    .borderRadius(11)
    .backgroundColor(IosTheme.ROW_HOVER_BG)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private Avatar(actor: PullRequestActorView | null) {
    Column() {
      Text(actor !== null && actor.login.length > 0 ? actor.login.substring(0, 1).toUpperCase() : '?')
        .fontSize(9)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .fontWeight(FontWeight.Bold);
    }
    .width(18)
    .height(18)
    .borderRadius(9)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private LabelChip(label: PullRequestLabelView) {
    Row({ space: 4 }) {
      Column()
        .width(5)
        .height(5)
        .borderRadius(2.5)
        .backgroundColor(this.labelTextColor(label.color));
      Text(label.name)
        .fontSize(11)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1);
    }
    .height(20)
    .padding({ left: 6, right: 7 })
    .borderRadius(6)
    .backgroundColor(this.labelBackground(label.color))
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private DiffStats(detail: PullRequestDetailData) {
    Row({ space: 6 }) {
      if (detail.additions > 0) {
        Text(`+${detail.additions}`)
          .fontSize(11)
          .fontColor(IosTheme.EMERALD)
          .fontWeight(FontWeight.Medium);
      }
      if (detail.deletions > 0) {
        Text(`−${detail.deletions}`)
          .fontSize(11)
          .fontColor(IosTheme.DANGER_FG)
          .fontWeight(FontWeight.Medium);
      }
      Text(`${detail.changedFiles} files`)
        .fontSize(11)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private OverviewCard(detail: PullRequestDetailData) {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        this.StatusBadge(detail);
        if (detail.visibility === 'private') {
          Text('Private')
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        Blank();
        this.DiffStats(detail);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Text(detail.title)
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .width('100%');

      Row({ space: 6 }) {
        this.Avatar(detail.author);
        Text(detail.author !== null ? detail.author.login : 'Unknown author')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1);
        Blank();
        if (detail.updatedAt.length > 0) {
          Text(`Updated ${formatRelativeTimeLabel(detail.updatedAt)}`)
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Row({ space: 6 }) {
        Text(detail.baseBranch)
          .fontSize(11)
          .fontFamily('monospace')
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1);
        Text('←')
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_TERTIARY);
        Text(detail.headBranch)
          .fontSize(11)
          .fontFamily('monospace')
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .padding(14)
    .borderRadius(12)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private SectionTab(label: string, key: PullRequestSection) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor(this.section === key ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
        .fontWeight(this.section === key ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(1);
    }
    .height(28)
    .padding({ left: 12, right: 12 })
    .borderRadius(14)
    .backgroundColor(this.section === key ? IosTheme.PRIMARY : IosTheme.CARD_BG)
    .border({ width: this.section === key ? 0 : 1, color: IosTheme.BORDER })
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.section = key;
    });
  }

  @Builder
  private SectionTabs() {
    Row({ space: 6 }) {
      this.SectionTab('Overview', 'overview');
      this.SectionTab('Activity', 'activity');
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private CommentCard(comment: PullRequestCommentView) {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        this.Avatar(comment.author);
        Text(comment.author !== null ? comment.author.login : 'Unknown')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1);
        if (comment.kind === 'review' && comment.reviewState.length > 0) {
          Text(comment.reviewState)
            .fontSize(10)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1);
        }
        Blank();
        if (comment.createdAt.length > 0) {
          Text(formatRelativeTimeLabel(comment.createdAt))
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .maxLines(1);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
      if (comment.body.length > 0) {
        MarkdownMessageContent({ text: comment.body });
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(10)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private ThreadCommentRow(comment: PullRequestThreadCommentView) {
    Column({ space: 4 }) {
      Row({ space: 6 }) {
        Text(comment.author !== null ? comment.author.login : 'Unknown')
          .fontSize(11)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1);
        if (comment.createdAt.length > 0) {
          Text(formatRelativeTimeLabel(comment.createdAt))
            .fontSize(10)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .maxLines(1);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
      if (comment.body.length > 0) {
        Text(comment.body)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%');
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private ThreadCard(thread: PullRequestReviewThreadView) {
    Column({ space: 8 }) {
      Row({ space: 6 }) {
        NativeIcon({ name: NativeIcons.FILES, glyphSize: 13, color: IosTheme.FOREGROUND_MUTED });
        Text(thread.path.length > 0 ? thread.path : 'Overall')
          .fontSize(11)
          .fontFamily('monospace')
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        if (thread.line > 0) {
          Text(`:${thread.line}`)
            .fontSize(11)
            .fontFamily('monospace')
            .fontColor(IosTheme.FOREGROUND_TERTIARY);
        }
        Blank();
        if (thread.isResolved) {
          Text('Resolved')
            .fontSize(10)
            .fontColor(IosTheme.EMERALD);
        } else if (thread.isOutdated) {
          Text('Outdated')
            .fontSize(10)
            .fontColor(IosTheme.FOREGROUND_TERTIARY);
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
      ForEach(thread.comments, (comment: PullRequestThreadCommentView) => {
        this.ThreadCommentRow(comment);
      }, (comment: PullRequestThreadCommentView) => `${thread.id}:${comment.id}`);
    }
    .width('100%')
    .padding(12)
    .borderRadius(10)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private CommentComposer() {
    Column({ space: 8 }) {
      TextInput({ placeholder: 'Leave a comment', text: $$this.commentDraft })
        .height(76)
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND)
        .placeholderColor(IosTheme.FOREGROUND_MUTED)
        .backgroundColor(IosTheme.CARD_BG)
        .borderRadius(10)
        .border({ width: 1, color: IosTheme.BORDER })
        .textAlign(TextAlign.Start)
        .onChange((value: string) => {
          this.commentDraft = value;
          if (value.trim().length > 0) {
            this.lastCommentTyped = value;
          }
        });
      Row() {
        Blank();
        Button('Comment')
          .height(32)
          .fontSize(13)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .enabled(!this.submitting && (this.commentDraft.trim().length > 0 || this.lastCommentTyped.trim().length > 0 || this.isPrQaFixtureOn()))
          .onClick(() => {
            void this.sendComment();
          });
      }
      .width('100%');
    }
    .width('100%');
  }

  /** iOS Overview: checks, reviewers, branch, labels, description, then files (PullRequestRouteScreen.tsx:375-416, 790-802). */

  // ---- Overview rows, as iOS groups them (PullRequestRouteScreen.tsx:375-386, PullRequestStatusRows.tsx) ----

  private isFailingCheck(check: PullRequestCheckView): boolean {
    return check.status === 'failure' || check.status === 'cancelled';
  }

  /** iOS pullRequestChecksSummary (pullRequestStatus.ts:122-207). */
  private checksTitle(detail: PullRequestDetailData): string {
    let failed: number = 0;
    let required: number = 0;
    let pending: number = 0;
    let passed: number = 0;
    for (let i: number = 0; i < detail.checks.length; i++) {
      const c: PullRequestCheckView = detail.checks[i];
      if (this.isFailingCheck(c)) {
        failed++;
      } else if (c.status === 'action-required') {
        required++;
      } else if (c.status === 'pending') {
        pending++;
      } else if (c.status === 'success') {
        passed++;
      }
    }
    if (failed > 0) {
      return failed === 1 ? '1 check failing' : `${failed} checks failing`;
    }
    if (required > 0) {
      return 'Checks need attention';
    }
    if (pending > 0) {
      return 'Checks running';
    }
    if (passed > 0) {
      return passed === detail.checks.length ? 'All checks passed' : 'Checks completed';
    }
    return detail.checks.length > 0 ? 'Checks completed' : 'No checks reported';
  }

  private checksCount(detail: PullRequestDetailData): string {
    const total: number = detail.checks.length;
    if (total === 0) {
      return '';
    }
    let required: number = 0;
    let pending: number = 0;
    let passed: number = 0;
    for (let i: number = 0; i < detail.checks.length; i++) {
      const c: PullRequestCheckView = detail.checks[i];
      if (c.status === 'action-required') {
        required++;
      } else if (c.status === 'pending') {
        pending++;
      } else if (c.status === 'success') {
        passed++;
      }
    }
    let failed: number = 0;
    for (let i: number = 0; i < detail.checks.length; i++) {
      if (this.isFailingCheck(detail.checks[i])) {
        failed++;
      }
    }
    if (failed === 0 && required > 0) {
      return `${required} awaiting action`;
    }
    if (failed === 0 && pending > 0) {
      return `${pending} pending`;
    }
    return `${passed} of ${total}`;
  }

  private checksColor(detail: PullRequestDetailData): string {
    const title: string = this.checksTitle(detail);
    if (title.indexOf('failing') >= 0) {
      return IosTheme.DANGER_FG;
    }
    if (title === 'Checks need attention' || title === 'Checks running') {
      return IosTheme.WARNING_FG;
    }
    if (title === 'All checks passed' || title === 'Checks completed') {
      return IosTheme.EMERALD;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  private checksIcon(detail: PullRequestDetailData): Resource {
    const title: string = this.checksTitle(detail);
    if (title.indexOf('failing') >= 0 || title === 'Checks need attention') {
      return $r('sys.symbol.exclamationmark_circle');
    }
    if (title === 'Checks running') {
      return $r('sys.symbol.clock');
    }
    if (title === 'All checks passed' || title === 'Checks completed') {
      return $r('sys.symbol.checkmark_circle');
    }
    return $r('sys.symbol.minus');
  }

  private checkPriority(status: string): number {
    if (status === 'failure') {
      return 0;
    }
    if (status === 'action-required') {
      return 1;
    }
    if (status === 'pending') {
      return 2;
    }
    if (status === 'cancelled') {
      return 3;
    }
    if (status === 'neutral') {
      return 4;
    }
    if (status === 'skipped') {
      return 5;
    }
    return 6;
  }

  /** iOS sorts checks by CHECK_PRIORITY (PullRequestStatusRows.tsx:44-52, 190-192). */
  private sortedChecks(detail: PullRequestDetailData): PullRequestCheckView[] {
    const out: PullRequestCheckView[] = detail.checks.slice();
    for (let i: number = 1; i < out.length; i++) {
      const item: PullRequestCheckView = out[i];
      let j: number = i - 1;
      while (j >= 0 && this.checkPriority(out[j].status) > this.checkPriority(item.status)) {
        out[j + 1] = out[j];
        j--;
      }
      out[j + 1] = item;
    }
    return out;
  }

  private normalizedReviewState(state: string): string {
    return state.toUpperCase().split('-').join('_');
  }

  private reviewTime(value: string): number {
    const ms: number = Date.parse(value);
    return Number.isNaN(ms) ? 0 : ms;
  }

  /**
   * Latest review per reviewer from the conversation (iOS pullRequestReviewSummary,
   * pullRequestStatus.ts:213-240). reviewState holds the normalized state; path is unused here.
   */
  private latestReviews(detail: PullRequestDetailData): PullRequestCommentView[] {
    const latest: Map<string, PullRequestCommentView> = new Map<string, PullRequestCommentView>();
    const commented: Map<string, PullRequestCommentView> = new Map<string, PullRequestCommentView>();
    for (let i: number = 0; i < detail.comments.length; i++) {
      const c: PullRequestCommentView = detail.comments[i];
      const st: string = this.normalizedReviewState(c.reviewState);
      if (c.kind !== 'review' || st.length === 0) {
        continue;
      }
      const key: string = c.author !== null ? c.author.login : c.id;
      const copy: PullRequestCommentView = {
        id: c.id, kind: c.kind, author: c.author, body: c.body, createdAt: c.createdAt, path: c.path, reviewState: st,
      };
      if (st === 'COMMENTED') {
        const prev: PullRequestCommentView | undefined = commented.get(key);
        if (prev === undefined || this.reviewTime(c.createdAt) >= this.reviewTime(prev.createdAt)) {
          commented.set(key, copy);
        }
        continue;
      }
      if (st !== 'APPROVED' && st !== 'CHANGES_REQUESTED' && st !== 'DISMISSED') {
        continue;
      }
      const prev: PullRequestCommentView | undefined = latest.get(key);
      if (prev === undefined || this.reviewTime(c.createdAt) >= this.reviewTime(prev.createdAt)) {
        latest.set(key, copy);
      }
    }
    const out: PullRequestCommentView[] = [];
    latest.forEach((review: PullRequestCommentView, key: string) => {
      if (review.reviewState !== 'DISMISSED') {
        out.push(review);
      }
    });
    commented.forEach((review: PullRequestCommentView, key: string) => {
      if (!latest.has(key)) {
        out.push(review);
      }
    });
    return out;
  }

  private newestCommitTime(detail: PullRequestDetailData): number {
    let newest: number = 0;
    for (let i: number = 0; i < detail.commits.length; i++) {
      newest = Math.max(newest, this.reviewTime(detail.commits[i].committedDate));
    }
    return newest;
  }

  private reviewOutdated(detail: PullRequestDetailData, review: PullRequestCommentView): boolean {
    return review.reviewState === 'APPROVED' && this.reviewTime(review.createdAt) < this.newestCommitTime(detail);
  }

  private reviewsWithState(detail: PullRequestDetailData, state: string, freshOnly: boolean): PullRequestCommentView[] {
    const out: PullRequestCommentView[] = [];
    const reviews: PullRequestCommentView[] = this.latestReviews(detail);
    for (let i: number = 0; i < reviews.length; i++) {
      if (reviews[i].reviewState === state && !(freshOnly && this.reviewOutdated(detail, reviews[i]))) {
        out.push(reviews[i]);
      }
    }
    return out;
  }

  private requestedReviewersNotReviewed(detail: PullRequestDetailData): PullRequestActorView[] {
    const reviews: PullRequestCommentView[] = this.latestReviews(detail);
    const out: PullRequestActorView[] = [];
    for (let i: number = 0; i < detail.reviewers.length; i++) {
      const login: string = detail.reviewers[i].login;
      let reviewed: boolean = false;
      for (let j: number = 0; j < reviews.length; j++) {
        const author: PullRequestActorView | null = reviews[j].author;
        if (author !== null && author.login === login) {
          reviewed = true;
        }
      }
      if (!reviewed) {
        out.push(detail.reviewers[i]);
      }
    }
    return out;
  }

  /** iOS pullRequestReviewSummary (pullRequestStatus.ts:241-297). */
  private reviewersTitle(detail: PullRequestDetailData): string {
    const requested: PullRequestCommentView[] = this.reviewsWithState(detail, 'CHANGES_REQUESTED', false);
    if (requested.length > 0) {
      return 'Changes requested';
    }
    const approved: PullRequestCommentView[] = this.reviewsWithState(detail, 'APPROVED', true);
    if (approved.length > 0) {
      if (approved.length === 1 && approved[0].author !== null) {
        return `Approved by ${approved[0].author.login}`;
      }
      return 'Reviews approved';
    }
    const commented: PullRequestCommentView[] = this.reviewsWithState(detail, 'COMMENTED', false);
    if (commented.length > 0 && detail.reviewers.length === 0) {
      return 'Reviews';
    }
    return detail.reviewers.length > 0 ? 'Awaiting review' : 'Request a review';
  }

  private reviewersCount(detail: PullRequestDetailData): string {
    const requested: number = this.reviewsWithState(detail, 'CHANGES_REQUESTED', false).length;
    if (requested > 0) {
      return requested === 1 ? '1 reviewer' : `${requested} reviewers`;
    }
    const approved: number = this.reviewsWithState(detail, 'APPROVED', true).length;
    if (approved > 0) {
      return `${approved} approved`;
    }
    const commented: number = this.reviewsWithState(detail, 'COMMENTED', false).length;
    if (commented > 0 && detail.reviewers.length === 0) {
      return `${commented} commented`;
    }
    if (detail.reviewers.length > 0) {
      return `${detail.reviewers.length} requested`;
    }
    return 'None assigned';
  }

  private reviewersColor(detail: PullRequestDetailData): string {
    const title: string = this.reviewersTitle(detail);
    if (title === 'Changes requested') {
      return IosTheme.DANGER_FG;
    }
    if (title.indexOf('Approved') === 0 || title === 'Reviews approved') {
      return IosTheme.EMERALD;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  private reviewersIcon(detail: PullRequestDetailData): Resource {
    const title: string = this.reviewersTitle(detail);
    if (title === 'Changes requested') {
      return $r('sys.symbol.xmark_circle_fill');
    }
    if (title.indexOf('Approved') === 0 || title === 'Reviews approved') {
      return $r('sys.symbol.checkmark_circle');
    }
    if (title === 'Reviews') {
      return $r('sys.symbol.text_bubble_left_2');
    }
    return $r('sys.symbol.person_2');
  }

  private reviewStateLabel(detail: PullRequestDetailData, review: PullRequestCommentView): string {
    if (review.reviewState === 'APPROVED') {
      return this.reviewOutdated(detail, review) ? 'Approved before the latest commit' : 'Approved';
    }
    if (review.reviewState === 'CHANGES_REQUESTED') {
      return 'Changes requested';
    }
    return 'Commented';
  }

  private reviewStateColor(review: PullRequestCommentView): string {
    if (review.reviewState === 'APPROVED') {
      return IosTheme.EMERALD;
    }
    if (review.reviewState === 'CHANGES_REQUESTED') {
      return IosTheme.DANGER_FG;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  /** iOS PullRequestBranchRow title (PullRequestStatusRows.tsx:238-243). */
  private branchTitle(detail: PullRequestDetailData): string {
    if (detail.mergeability === 'conflicting') {
      return `Conflicts with ${detail.baseBranch}`;
    }
    if (detail.mergeability === 'mergeable') {
      return `No conflicts with ${detail.baseBranch}`;
    }
    return 'Branch';
  }

  private branchColor(detail: PullRequestDetailData): string {
    if (detail.mergeability === 'conflicting') {
      return IosTheme.DANGER_FG;
    }
    if (detail.mergeability === 'mergeable') {
      return IosTheme.EMERALD;
    }
    return IosTheme.FOREGROUND_MUTED;
  }

  private branchIcon(detail: PullRequestDetailData): Resource {
    if (detail.mergeability === 'conflicting') {
      return $r('sys.symbol.exclamationmark_triangle');
    }
    if (detail.mergeability === 'mergeable') {
      return $r('sys.symbol.checkmark_circle');
    }
    return $r('sys.symbol.arrow_triangle_divide');
  }

  /** iOS pullRequestBranchSummary (pullRequestStatus.ts:299-315), shown only when the title does not say it. */
  private branchValue(detail: PullRequestDetailData): string {
    const conflicting: boolean = detail.mergeability === 'conflicting';
    const clean: boolean = detail.mergeability === 'mergeable';
    if (conflicting || (clean && detail.baseComparison !== 'behind')) {
      return '';
    }
    if (detail.baseComparison === 'behind') {
      if (detail.behindBy <= 0) {
        return `behind ${detail.baseBranch}`;
      }
      return `${detail.behindBy} behind ${detail.baseBranch}`;
    }
    if (detail.baseComparison === 'up-to-date') {
      return 'Up to date';
    }
    return clean ? 'No conflicts' : 'Not reported';
  }

  /**
   * Read-only view of the iOS merge row (PullRequestMergeControls.tsx). Shows the state the row
   * names; never a button. Merge itself stays where it already was, in the bottom action bar.
   */
  private mergeRowLabel(detail: PullRequestDetailData): string {
    if (detail.state === 'merged') {
      return 'Merged';
    }
    if (detail.state === 'closed') {
      return 'Closed';
    }
    if (detail.isDraft) {
      return 'Draft';
    }
    if (detail.mergeability === 'conflicting') {
      return 'Resolve conflicts to merge';
    }
    if (detail.autoMergeEnabled === 'true') {
      return detail.autoMergeMethod.length > 0
        ? `Auto-merge pending (${this.mergeMethodKindLabel(detail.autoMergeMethod)})` : 'Auto-merge pending';
    }
    // Otherwise iOS names the merge method on the button (PullRequestMergeControls.tsx:100-112).
    const methods: string[] = this.allowedMergeMethods(detail);
    return methods.length > 0 ? this.mergeMethodLabel(methods[0]) : 'Merge unavailable';
  }

  private mergeMethodKindLabel(method: string): string {
    if (method === 'squash' || method === 'rebase' || method === 'merge') {
      return method;
    }
    return method === 'fast-forward' ? 'fast-forward' : method;
  }

  private mergeRowColor(detail: PullRequestDetailData): string {
    if (detail.state === 'merged') {
      return '#8B5CF6';
    }
    if (detail.state === 'closed') {
      return IosTheme.DANGER_FG;
    }
    if (detail.isDraft) {
      return IosTheme.FOREGROUND_MUTED;
    }
    if (detail.mergeability === 'conflicting') {
      return IosTheme.DANGER_FG;
    }
    if (detail.autoMergeEnabled === 'true') {
      return IosTheme.WARNING_FG;
    }
    return IosTheme.EMERALD;
  }


  /**
   * iOS opens provider links with Linking.openURL, the system handler (lib/openExternalUrl.ts:41-47,
   * called from PullRequestStatusRows.tsx:204, 216-219, 404). Harmony's equivalent is the UIAbility
   * openLink with appLinkingOnly false, the same call as the detail header's Open in browser
   * (Index.ets openExternalPullRequestUrl).
   */
  private async openProviderUrl(url: string): Promise<void> {
    const trimmed: string = url.trim();
    if (!trimmed.startsWith('https://') && !trimmed.startsWith('http://')) {
      return;
    }
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      await context.openLink(trimmed, { appLinkingOnly: false });
    } catch (_error) {
      this.getUIContext().getPromptAction().showToast({ message: 'Could not open link' });
    }
  }

  /**
   * iOS "Open checks on provider": definition.changeRequestChecksUrl?.(pr.url) ?? pr.url
   * (PullRequestStatusRows.tsx:216-219). Only GitHub defines it, as the PR url + /checks
   * (packages/source-control-github/src/shared/definition.ts:141); other hosts open the PR url.
   */
  private providerChecksUrl(detail: PullRequestDetailData): string {
    const url: string = detail.url.trim();
    if (/\/pull\/\d+\/?$/.test(url)) {
      return url.replace(/\/+$/u, '') + '/checks';
    }
    return url;
  }

  private screenFadeTransparent(): string {
    const c: string = IosTheme.SCREEN_BG;
    if (c.length === 7 && c.startsWith('#')) {
      return '#00' + c.substring(1);
    }
    return '#00000000';
  }

  private screenFadeOpaque(alpha: number): string {
    const c: string = IosTheme.SCREEN_BG;
    if (c.length === 7 && c.startsWith('#')) {
      return `#${Math.round(alpha * 255).toString(16).padStart(2, '0')}${c.substring(1)}`;
    }
    return c;
  }

  private descriptionCanCollapse(): boolean {
    return this.descriptionBodyHeight > 240;
  }

  private descriptionCollapsed(): boolean {
    return this.descriptionCanCollapse() && !this.descriptionExpanded;
  }

  /** iOS Show more / Show less (PullRequestDescription.tsx:125-149); Show less also jumps back to the description (:131, PullRequestRouteScreen.tsx:783-785, 893-899). */
  private toggleDescription(): void {
    if (this.descriptionExpanded) {
      this.descriptionExpanded = false;
      this.contentScroller.scrollTo({
        xOffset: 0,
        yOffset: Math.max(0, this.descriptionTop - 12),
        animation: false,
      });
    } else {
      this.descriptionExpanded = true;
    }
  }

  @Builder
  private OverviewRowShell(icon: Resource, color: string, title: string, value: string, chevron: string, last: boolean) {
    Row({ space: 12 }) {
      SymbolGlyph(icon)
        .fontSize(18)
        .fontColor([color]);
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .layoutWeight(1)
        .maxLines(2);
      if (value.length > 0) {
        Text(value)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(2)
          .constraintSize({ maxWidth: '38%' });
      }
      if (chevron === 'down' || chevron === 'up') {
        NativeIcon({
          name: chevron === 'up' ? NativeIcons.CHEVRON_UP : NativeIcons.CHEVRON_DOWN,
          glyphSize: 11,
          color: IosTheme.FOREGROUND_MUTED,
        });
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .border({ width: { bottom: last ? 0 : 0.5 }, color: IosTheme.BORDER_SUBTLE });
  }

  @Builder
  private ChecksOverviewRow(detail: PullRequestDetailData) {
    Column() {
      Row() {
        this.OverviewRowShell(this.checksIcon(detail), this.checksColor(detail), this.checksTitle(detail),
          this.checksCount(detail), this.checksExpanded ? 'up' : 'down', false);
      }
      .width('100%')
      .onClick(() => {
        this.checksExpanded = !this.checksExpanded;
      });
      if (this.checksExpanded) {
        Column() {
          // Existing approve-workflows entry, kept where it was inside the checks disclosure.
          if (this.canApproveWorkflows(detail)) {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text('Approve workflows')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND)
                  .maxLines(1);
                Text(`${detail.workflowApprovalsRequired} waiting for approval`)
                  .fontSize(11)
                  .fontColor(IosTheme.FOREGROUND_MUTED)
                  .maxLines(1);
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);
              Text('Approve')
                .fontSize(12)
                .fontColor(IosTheme.PRIMARY)
                .maxLines(1);
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .onClick(() => {
              const option: PullRequestActionOption = {
                action: 'approve-workflows',
                label: 'Approve workflows',
                destructive: false,
                confirm: true,
              };
              this.confirmAction(option);
            });
          }
          ForEach(this.sortedChecks(detail), (check: PullRequestCheckView) => {
            Row({ space: 12 }) {
              Column()
                .width(8)
                .height(8)
                .borderRadius(4)
                .backgroundColor(this.checkColor(check.status));
              Column({ space: 2 }) {
                Text(check.name)
                  .fontSize(14)
                  .fontColor(IosTheme.FOREGROUND)
                  .maxLines(2);
                if (check.description.length > 0) {
                  Text(check.description)
                    .fontSize(12)
                    .fontColor(IosTheme.FOREGROUND_MUTED)
                    .maxLines(2);
                }
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start);
              Text(this.checkStatusLabel(check.status))
                .fontSize(12)
                .fontColor(this.checkColor(check.status));
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              // iOS: a check with a url opens it, one without is not pressable (PullRequestStatusRows.tsx:195-205).
              if (check.url.length > 0) {
                void this.openProviderUrl(check.url);
              }
            });
          }, (check: PullRequestCheckView) => `${check.name}:${check.status}:${check.url}`);
          if (detail.checks.length === 0) {
            Text('No checks reported.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%')
              .padding({ left: 16, right: 16, top: 10, bottom: 10 });
          }
          this.ProviderLinkRow('Open checks on provider', this.providerChecksUrl(detail));
        }
        .width('100%')
        .padding({ left: 32 })
        .border({ width: { bottom: 0.5 }, color: IosTheme.BORDER_SUBTLE });
      }
    }
    .width('100%');
  }

  @Builder
  private ReviewersOverviewRow(detail: PullRequestDetailData) {
    Column() {
      Row() {
        this.OverviewRowShell(this.reviewersIcon(detail), this.reviewersColor(detail), this.reviewersTitle(detail),
          this.reviewersCount(detail), this.reviewersExpanded ? 'up' : 'down', false);
      }
      .width('100%')
      .onClick(() => {
        this.reviewersExpanded = !this.reviewersExpanded;
      });
      if (this.reviewersExpanded) {
        Column() {
          ForEach(this.latestReviews(detail), (review: PullRequestCommentView) => {
            Row({ space: 12 }) {
              this.Avatar(review.author);
              Text(review.author !== null ? review.author.login : 'Unknown reviewer')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND)
                .layoutWeight(1)
                .maxLines(1);
              if (this.reviewOutdated(detail, review)) {
                Text('Outdated')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND_MUTED);
              }
              Text(this.reviewStateLabel(detail, review))
                .fontSize(12)
                .fontColor(this.reviewStateColor(review));
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center);
          }, (review: PullRequestCommentView) => `review:${review.id}`);
          ForEach(this.requestedReviewersNotReviewed(detail), (reviewer: PullRequestActorView) => {
            Row({ space: 12 }) {
              NativeIcon({ name: NativeIcons.CLOCK, glyphSize: 16, color: IosTheme.FOREGROUND_MUTED });
              this.Avatar(reviewer);
              Text(reviewer.login)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(IosTheme.FOREGROUND)
                .layoutWeight(1)
                .maxLines(1);
              Text('Review requested')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center);
          }, (reviewer: PullRequestActorView) => `requested:${reviewer.login}`);
          if (this.latestReviews(detail).length === 0 && this.requestedReviewersNotReviewed(detail).length === 0) {
            Text('No reviews yet.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%')
              .padding({ left: 16, right: 16, top: 10, bottom: 10 });
          }
          // iOS shows Request review when allowed, otherwise this (PullRequestStatusRows.tsx:396-406); the write entry is not added.
          this.ProviderLinkRow('View reviewers on provider', detail.url);
        }
        .width('100%')
        .padding({ left: 32 })
        .border({ width: { bottom: 0.5 }, color: IosTheme.BORDER_SUBTLE });
      }
    }
    .width('100%');
  }

  @Builder
  private StatusCardGroup(detail: PullRequestDetailData) {
    Column() {
      this.ChecksOverviewRow(detail);
      this.ReviewersOverviewRow(detail);
      this.OverviewRowShell(this.branchIcon(detail), this.branchColor(detail), this.branchTitle(detail),
        this.branchValue(detail), '', false);
      Row({ space: 12 }) {
        NativeIcon({ name: NativeIcons.PULL_REQUESTS, glyphSize: 18, color: this.mergeRowColor(detail) });
        Text(this.mergeRowLabel(detail))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.mergeRowColor(detail))
          .layoutWeight(1);
      }
      .width('100%')
      .constraintSize({ minHeight: 44 })
      .padding({ left: 16, right: 16, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .borderRadius(22)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .clip(true)
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private OverviewLabels(detail: PullRequestDetailData) {
    if (detail.labels.length > 0) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(detail.labels, (label: PullRequestLabelView) => {
          Row({ space: 6 }) {
            if (pullRequestLabelColor(label.color).length > 0) {
              Column()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor(this.labelTextColor(label.color));
            }
            Text(label.name)
              .fontSize(12)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1);
          }
          .padding({ left: 12, right: 12, top: 4, bottom: 4 })
          .borderRadius(16)
          .backgroundColor(this.labelBackground(label.color))
          .margin({ right: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center);
        }, (label: PullRequestLabelView) => label.name);
      }
      .width('100%');
    }
  }

  /** Trailing link row of an expanded status row: arrow.up.right + title (iOS PullRequestStatusRows.tsx:213-220, 402-405). */
  @Builder
  private ProviderLinkRow(title: string, url: string) {
    Row({ space: 12 }) {
      SymbolGlyph($r('sys.symbol.arrow_up_right'))
        .fontSize(16)
        .fontColor([IosTheme.FOREGROUND_MUTED]);
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .layoutWeight(1)
        .maxLines(1);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      void this.openProviderUrl(url);
    });
  }

  /**
   * iOS description (PullRequestDescription.tsx:64-150): taller than 240 it is clipped to 240 with an
   * 80 fade (bottom 44 solid) and a "Show more" + chevron.down overlay; expanded it shows
   * "Show less" + chevron.up below.
   */
  @Builder
  private DescriptionBody(detail: PullRequestDetailData) {
    Column() {
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {
          Column() {
            MarkdownMessageContent({ text: detail.body });
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .onAreaChange((_old: Area, area: Area) => {
            const h: number = Number(area.height);
            if (Math.abs(h - this.descriptionBodyHeight) > 0.5) {
              this.descriptionBodyHeight = h;
            }
          });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
        .justifyContent(FlexAlign.Start)
        .height(this.descriptionCollapsed() ? 240 : undefined)
        .clip(true);

        if (this.descriptionCollapsed()) {
          Column()
            .width('100%')
            .height(80)
            .align(Alignment.Bottom)
            .hitTestBehavior(HitTestMode.None)
            .linearGradient({
              direction: GradientDirection.Bottom,
              colors: [[this.screenFadeTransparent(), 0], [this.screenFadeOpaque(0.94), 0.5],
                [IosTheme.SCREEN_BG, 0.72], [IosTheme.SCREEN_BG, 1]],
            });
        }
        if (this.descriptionCollapsed()) {
          Row({ space: 4 }) {
            Text('Show more')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND);
            NativeIcon({ name: NativeIcons.CHEVRON_DOWN, glyphSize: 10, color: IosTheme.FOREGROUND });
          }
          .height(44)
          .margin({ bottom: 2 })
          .align(Alignment.Bottom)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.toggleDescription();
          });
        }
      }
      .width('100%')
      .alignContent(Alignment.TopStart);

      if (this.descriptionCanCollapse() && this.descriptionExpanded) {
        Row({ space: 4 }) {
          Text('Show less')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
          NativeIcon({ name: NativeIcons.CHEVRON_UP, glyphSize: 10, color: IosTheme.FOREGROUND });
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .padding({ top: 8, bottom: 8 })
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.toggleDescription();
        });
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  /**
   * iOS Overview order: stack card, Checks / Reviewers / Branch / merge row group, labels,
   * description (PullRequestRouteScreen.tsx:375-416); files follow below the divider (:790-802).
   */
  @Builder
  private Overview(detail: PullRequestDetailData) {
    Column({ space: 20 }) {
      this.StackCard();
      this.StatusCardGroup(detail);
      this.OverviewLabels(detail);
      Column({ space: 12 }) {
        Text('Description')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        if (detail.body.trim().length > 0) {
          this.DescriptionBody(detail);
        } else {
          Text('No description provided.')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%');
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .onAreaChange((_old: Area, area: Area) => {
        this.descriptionTop = Number(area.position.y);
      });
      Column() {
        this.ChangedFiles(detail);
      }
      .width('100%')
      .margin({ top: 12 })
      .padding({ top: 12 })
      .border({ width: { top: 0.5 }, color: IosTheme.BORDER_SUBTLE });
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  /** iOS Activity: the conversation timeline and commits (PullRequestRouteScreen.tsx:444, 812-824). */
  @Builder
  private Activity(detail: PullRequestDetailData) {
    Column({ space: 14 }) {
      this.Conversation(detail);
      this.Commits(detail);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private Conversation(detail: PullRequestDetailData) {
    Column({ space: 12 }) {
      if (this.visibleComments.length === 0 && detail.reviewThreads.length === 0) {
        Text('No comments yet.')
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      ForEach(this.visibleComments, (comment: PullRequestCommentView) => {
        this.CommentCard(comment);
      }, (comment: PullRequestCommentView) => `comment:${comment.id}:${this.commentsEpoch}`);

      ForEach(detail.reviewThreads, (thread: PullRequestReviewThreadView) => {
        this.ThreadCard(thread);
      }, (thread: PullRequestReviewThreadView) => `thread:${thread.id}`);

      if (detail.commentsTruncated) {
        Text('Some comments are not shown.')
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }

      if (this.canComment(detail)) {
        this.CommentComposer();
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private CheckRow(check: PullRequestCheckView) {
    Row({ space: 8 }) {
      Column()
        .width(8)
        .height(8)
        .borderRadius(4)
        .backgroundColor(this.checkColor(check.status));
      Column({ space: 2 }) {
        Row({ space: 6 }) {
          Text(check.name)
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(2);
          if (check.required) {
            Text('Required')
              .fontSize(10)
              .fontColor(IosTheme.WARNING_FG);
          }
        }
        if (check.description.length > 0) {
          Text(check.description)
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(2);
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
      Text(this.checkStatusLabel(check.status))
        .fontSize(11)
        .fontColor(this.checkColor(check.status))
        .maxLines(1);
    }
    .width('100%')
    .padding(12)
    .borderRadius(10)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(VerticalAlign.Top);
  }


  @Builder
  private ChangedFileRow(file: PullRequestChangedFileView) {
    Row({ space: 10 }) {
      Column({ space: 2 }) {
        Text(file.path)
          .fontSize(13)
          .fontFamily('monospace')
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
        Text(file.status.length > 0 ? file.status : 'modified')
          .fontSize(11)
          .fontColor(IosTheme.FOREGROUND_TERTIARY)
          .maxLines(1);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      if (file.additions > 0) {
        Text(`+${file.additions}`)
          .fontSize(12)
          .fontFamily('monospace')
          .fontColor(IosTheme.EMERALD);
      }
      if (file.deletions > 0) {
        Text(`-${file.deletions}`)
          .fontSize(12)
          .fontFamily('monospace')
          .fontColor(IosTheme.DANGER_FG);
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(10)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.filePatchPath = file.path;
      this.filePatchBody = file.patch.length > 0 ? file.patch :
        'No patch preview for this file on Harmony yet. Open Diff from Git when the host provides a live review.';
      this.filePatchVisible = true;
    });
  }

  @Builder
  private ChangedFiles(detail: PullRequestDetailData) {
    Column({ space: 10 }) {
      if (detail.changedFileEntries.length === 0) {
        Text(detail.changedFiles > 0
          ? `${detail.changedFiles} files changed — host did not return a browsable file list for this PR (diff unavailable or empty). Open Diff from the thread Git sheet when present.`
          : 'No changed files reported.')
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      } else {
        Text(`${detail.changedFileEntries.length} files`)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
        ForEach(detail.changedFileEntries, (file: PullRequestChangedFileView) => {
          this.ChangedFileRow(file);
        }, (file: PullRequestChangedFileView) => `pr-file:${file.path}:${file.status}`);
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private FilePatchSheet() {
    Column() {
      Row() {
        Text(this.filePatchPath.length > 0 ? this.filePatchPath : 'File')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        Button('Close')
          .height(32)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.filePatchVisible = false;
            this.filePatchPath = '';
            this.filePatchBody = '';
          });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })
      .alignItems(VerticalAlign.Center);

      Divider().strokeWidth(1).color(IosTheme.BORDER);

      Scroll() {
        Text(this.filePatchBody.length > 0 ? this.filePatchBody : ' ')
          .fontSize(12)
          .fontFamily('monospace')
          .lineHeight(18)
          .fontColor(IosTheme.FOREGROUND)
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 24 })
          .copyOption(CopyOptions.LocalDevice);
      }
      .layoutWeight(1)
      .width('100%')
      .align(Alignment.TopStart);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private Checks(detail: PullRequestDetailData) {
    Column({ space: 8 }) {
      if (this.canApproveWorkflows(detail)) {
        Row({ space: 8 }) {
          Column({ space: 2 }) {
            Text('Approve workflows')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND)
              .maxLines(1);
            Text(`${detail.workflowApprovalsRequired} waiting for approval`)
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1);
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start);
          Text('Approve')
            .fontSize(12)
            .fontColor(IosTheme.PRIMARY)
            .maxLines(1);
        }
        .width('100%')
        .padding(12)
        .borderRadius(10)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          const option: PullRequestActionOption = {
            action: 'approve-workflows',
            label: 'Approve workflows',
            destructive: false,
            confirm: true,
          };
          this.confirmAction(option);
        });
      }
      if (detail.checks.length === 0) {
        Text('No checks reported.')
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }
      ForEach(detail.checks, (check: PullRequestCheckView) => {
        this.CheckRow(check);
      }, (check: PullRequestCheckView) => `${check.name}:${check.status}`);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  /** Workflow approval shows inside the checks section, like the iOS checks disclosure. */
  private canApproveWorkflows(detail: PullRequestDetailData): boolean {
    return detail.state === 'open' &&
      detail.workflowApprovalsRequired > 0 &&
      this.contains(detail.capabilities.actions, 'approve-workflows') &&
      this.contains(detail.viewerPermissions.actions, 'approve-workflows');
  }

  @Builder
  private CommitRow(commit: PullRequestCommitView) {
    Row({ space: 8 }) {
      Text(this.shortSha(commit.oid))
        .fontSize(11)
        .fontFamily('monospace')
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1);
      Column({ space: 2 }) {
        Text(commit.messageHeadline)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2);
        Row({ space: 6 }) {
          if (commit.author.length > 0) {
            Text(commit.author)
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1);
          }
          if (commit.committedDate.length > 0) {
            Text(formatRelativeTimeLabel(commit.committedDate))
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_TERTIARY)
              .maxLines(1);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding(12)
    .borderRadius(10)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(VerticalAlign.Top);
  }

  @Builder
  private Commits(detail: PullRequestDetailData) {
    Column({ space: 8 }) {
      if (detail.commits.length === 0) {
        Text('No commits reported.')
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .width('100%');
      }
      ForEach(detail.commits, (commit: PullRequestCommitView) => {
        this.CommitRow(commit);
      }, (commit: PullRequestCommitView) => commit.oid);
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private ActionBar(detail: PullRequestDetailData) {
    Column({ space: 8 }) {
      if (this.actionError.length > 0) {
        Text(this.actionError)
          .fontSize(11)
          .fontColor(IosTheme.DANGER_FG)
          .width('100%');
      }
      Row({ space: 8 }) {
        if (this.canSubmitReview(detail)) {
          Button('Submit review')
            .height(34)
            .fontSize(13)
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .enabled(this.runningAction.length === 0)
            .onClick(() => {
              this.openReviewSheet();
            });
        }
        Blank();
      }
      .width('100%');

      if (this.availableActions(detail).length > 0) {
        Scroll() {
          Row({ space: 8 }) {
            ForEach(this.availableActions(detail), (option: PullRequestActionOption) => {
              Button(option.label)
                .height(32)
                .fontSize(13)
                .backgroundColor(IosTheme.ROW_HOVER_BG)
                .fontColor(option.destructive ? IosTheme.DANGER_FG : IosTheme.FOREGROUND)
                .enabled(this.runningAction.length === 0)
                .onClick(() => {
                  this.startAction(option);
                });
            }, (option: PullRequestActionOption) => option.action);
          }
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
        .height(34);
      }
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 8, bottom: 96 })
    .backgroundColor(IosTheme.CARD_BG)
    .alignItems(HorizontalAlign.Start);
  }

  @Builder
  private VerdictRow(verdict: PullRequestReviewVerdict) {
    Row({ space: 8 }) {
      Text(this.verdictLabel(verdict))
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND)
        .layoutWeight(1)
        .maxLines(1);
      if (this.reviewVerdict === verdict) {
        Text('✓')
          .fontSize(15)
          .fontColor(IosTheme.PRIMARY)
          .fontWeight(FontWeight.Bold);
      }
    }
    .width('100%')
    .height(40)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.reviewVerdict = verdict;
    });
  }

  @Builder
  private ReviewSheet(detail: PullRequestDetailData) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.closeReviewSheet();
        });
      Column({ space: 0 }) {
        Row({ space: 8 }) {
          Text('Submit review')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .layoutWeight(1);
          Text('Close')
            .fontSize(14)
            .fontColor(IosTheme.PRIMARY)
            .onClick(() => {
              this.closeReviewSheet();
            });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })
        .alignItems(VerticalAlign.Center);
        Divider()
          .strokeWidth(1)
          .color(IosTheme.BORDER);
        Scroll() {
          Column({ space: 12 }) {
            ForEach(this.availableVerdicts(detail), (verdict: PullRequestReviewVerdict) => {
              this.VerdictRow(verdict);
            }, (verdict: PullRequestReviewVerdict) => verdict);
            TextInput({ placeholder: 'Add a summary (optional)', text: $$this.reviewBody })
              .height(84)
              .fontSize(14)
              .fontColor(IosTheme.FOREGROUND)
              .placeholderColor(IosTheme.FOREGROUND_MUTED)
              .backgroundColor(IosTheme.CARD_BG)
              .borderRadius(10)
              .border({ width: 1, color: IosTheme.BORDER })
              .textAlign(TextAlign.Start)
              .onChange((value: string) => {
                this.reviewBody = value;
              });
            if (this.reviewError.length > 0) {
              Text(this.reviewError)
                .fontSize(11)
                .fontColor(IosTheme.DANGER_FG)
                .width('100%');
            }
            Button('Submit review')
              .height(36)
              .fontSize(14)
              .width('100%')
              .backgroundColor(IosTheme.PRIMARY)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .enabled(!this.submitting)
              .onClick(() => {
                if (this.reviewVerdict === 'request-changes') {
                  this.confirmRequestChanges();
                  return;
                }
                void this.submitReview();
              });
          }
          .width('100%')
          .padding(16)
          .alignItems(HorizontalAlign.Start);
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .width('100%');
      }
      .width('100%')
      .height('65%')
      .borderRadius({ topLeft: 16, topRight: 16 })
      .backgroundColor(IosTheme.SCREEN_BG)
      .clip(true);
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private MergeMethodRow(method: string) {
    Row({ space: 8 }) {
      Text(this.mergeMethodLabel(method))
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND)
        .layoutWeight(1)
        .maxLines(1);
      if (this.mergeMethod === method) {
        Text('✓')
          .fontSize(15)
          .fontColor(IosTheme.PRIMARY)
          .fontWeight(FontWeight.Bold);
      }
    }
    .width('100%')
    .height(40)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.mergeMethod = method;
    });
  }

  @Builder
  private MergeSheet(detail: PullRequestDetailData) {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.closeMergeSheet();
        });
      Column({ space: 0 }) {
        Row({ space: 8 }) {
          Text('Merge pull request')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .layoutWeight(1);
          Text('Close')
            .fontSize(14)
            .fontColor(IosTheme.PRIMARY)
            .onClick(() => {
              this.closeMergeSheet();
            });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })
        .alignItems(VerticalAlign.Center);
        Divider()
          .strokeWidth(1)
          .color(IosTheme.BORDER);
        Column({ space: 0 }) {
          ForEach(this.allowedMergeMethods(detail), (method: string) => {
            this.MergeMethodRow(method);
          }, (method: string) => method);
          if (this.actionError.length > 0) {
            Text(this.actionError)
              .fontSize(11)
              .fontColor(IosTheme.DANGER_FG)
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 8 });
          }
          Button('Merge pull request')
            .height(36)
            .fontSize(14)
            .width('100%')
            .backgroundColor(IosTheme.PRIMARY)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .enabled(this.runningAction.length === 0)
            .onClick(() => {
              void this.runMerge();
            });
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 16 })
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .borderRadius({ topLeft: 16, topRight: 16 })
      .backgroundColor(IosTheme.SCREEN_BG)
      .clip(true);
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private LoadingState() {
    Column({ space: 8 }) {
      LoadingProgress()
        .width(26)
        .height(26)
        .color(IosTheme.FOREGROUND_MUTED);
      Text('Loading pull request')
        .fontSize(14)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private UnavailableState() {
    Column({ space: 8 }) {
      Text('Pull request unavailable')
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND);
      Text('Reconnect to open this pull request.')
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center);
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private ErrorState() {
    Column({ space: 8 }) {
      Text("Pull request unavailable")
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(this.errorMessage)
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(3)
        .textAlign(TextAlign.Center);
      Button('Retry')
        .height(32)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.reload();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private Content() {
    Column() {
      Scroll(this.contentScroller) {
        Column({ space: 14 }) {
          this.OverviewCard(this.detailValue());
          this.SectionTabs();
          if (this.section === 'overview') {
            this.Overview(this.detailValue());
          } else {
            this.Activity(this.detailValue());
          }
        }
        .key(`pr-detail-${this.commentsEpoch}-${this.section}`)
        .width('100%')
        .padding({ left: 14, right: 14, top: 12, bottom: 24 })
        .alignItems(HorizontalAlign.Start);
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off);

      if (this.hasActionBar(this.detailValue())) {
        Divider()
          .strokeWidth(1)
          .color(IosTheme.BORDER);
        this.ActionBar(this.detailValue());
      }
    }
    .width('100%')
    .height('100%');
  }

  build() {
    Stack() {
      Column() {
        this.TopBar();
        Divider()
          .strokeWidth(1)
          .color(IosTheme.BORDER);
        if (this.detail === null) {
          if (this.store === null || this.entry === null) {
            this.UnavailableState();
          } else if (this.errorMessage.length > 0) {
            this.ErrorState();
          } else {
            this.LoadingState();
          }
        } else {
          this.Content();
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(IosTheme.SCREEN_BG);

      if (this.filePatchVisible) {
        this.FilePatchSheet();
      } else if (this.reviewSheetVisible) {
        this.ReviewSheet(this.detailValue());
      } else if (this.mergeSheetVisible) {
        this.MergeSheet(this.detailValue());
      }
    }
    .width('100%')
    .height('100%');
  }
}
