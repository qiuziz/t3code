import { APP_DISPLAY_LANGUAGE_KEY, AppDisplayLanguage, appText } from '../model/AppLanguage';
import {
  ThreadSwipeActionKind, ThreadSwipeAuthorization, ThreadSwipePolicy,
  canShowThreadSnoozeSwipe, resolveThreadSwipePolicy, threadSwipeRenderKey,
} from './components/ThreadListSwipePolicy';
import { LengthMetrics } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  CompactShelfAnchor, CompactShelfFilters, CompactShelfReturnState, CompactShelfTarget, CompactShelfVisit,
  compactShelfScope, resolveCompactShelfTarget,
} from './components/CompactShelfReturnState';
import { ThreadSummary } from '../state/ThreadStore';
import { SavedEnvironmentSummary } from './SettingsModel';
import { UnsentTaskDraft } from '../state/UnsentDraftsStore';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons, machineIconNameForKind } from './components/NativeIcons';
import {
  ThreadListFilterBar,
  ThreadListRowCard,
  ThreadListSectionHeader,
  ThreadListShowMoreRow,
  UnsentDraftRowCard,
} from './components/ThreadListComponents';
import {
  persistShelfExpanded,
  SHELF_SETTLED_KEY,
  SHELF_SNOOZED_KEY,
  SHELF_UNSENT_KEY,
  SHELF_WORKING_KEY,
} from './components/ShelfPrefs';

import {
  FilterOption,
  SETTLED_INITIAL_COUNT,
  SETTLED_PAGE_COUNT,
  SnoozePresetOption,
  ThreadFilterOptionsResult,
  ThreadListBuildResult,
  ThreadListDataSource,
  ThreadListEntry,
  ThreadListSectionKind,
  buildSnoozePresetOptions,
  SnoozePresetSetting,
  buildThreadListEntries,
  collectFilterOptions,
} from './components/ThreadListModel';

@Component
struct ThreadSwipeActionTile {
  @Prop iconName: string = NativeIcons.DOT;
  @Prop label: string = '';
  @Prop bgColor: string = IosTheme.PRIMARY;
  @Prop iconColor: string = IosTheme.PRIMARY_FOREGROUND;
  @Prop compact: boolean = false;
  @Prop interactionEnabled: boolean = true;
  @Prop accessibilityLabel: string = '';
  @Prop cellWidth: number = 58;

  onTap: () => void = (): void => {};

  build() {
    Column({ space: this.compact ? 0 : 2 }) {
      Row() {
        NativeIcon({ name: this.iconName, glyphSize: this.compact ? 13 : 15, color: this.iconColor });
      }
      .width(this.compact ? 28 : 36)
      .height(this.compact ? 28 : 36)
      .borderRadius(this.compact ? 14 : 18)
      .backgroundColor(this.bgColor)
      .justifyContent(FlexAlign.Center);
      Text(this.label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1);
    }
    .width(this.cellWidth)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .enabled(this.interactionEnabled)
    .opacity(this.interactionEnabled ? 1 : 0.45)
    .focusable(this.interactionEnabled)
    .accessibilityText(this.accessibilityLabel.length > 0 ? this.accessibilityLabel : this.label)
    .onClick(() => {
      if (this.interactionEnabled) {
        this.onTap();
      }
    });
  }
}

@Component
export struct ThreadList {
  @StorageProp(APP_DISPLAY_LANGUAGE_KEY) appLocale: AppDisplayLanguage = 'en';
  @Prop @Watch('onPropsChanged') threads: ThreadSummary[] = [];
  /** Trimmed older settled count from the shell snapshot (iOS Settled (N)). */
  /** Unloaded older settled counts, one 'environmentId<TAB>projectId<TAB>count' line each (iOS OlderSettled per environment). */
  @Prop @Watch('onPropsChanged') olderSettledScopes: string = '';
  /** Next older settled page for the environments the filter keeps ('' = all). */
  onLoadMore: (environmentKey: string) => void = (_environmentKey: string): void => {};
  @Prop @Watch('onPropsChanged') selectedThreadId: string = '';
  @Prop isSynchronized: boolean = false;
  @Prop disconnected: boolean = false;
  /** Standalone full-pair defaults; an owner can restrict these per capability/authorization. */
  @Prop @Watch('onSwipeAvailabilityChanged') threadSettlementSupported: boolean = true;
  @Prop @Watch('onSwipeAvailabilityChanged') threadSnoozeSupported: boolean = true;
  @Prop @Watch('onSwipeAvailabilityChanged') threadSwipeAuthorization: ThreadSwipeAuthorization = 'operate';
  @Prop errorMessage: string = '';
  @Prop creating: boolean = false;
  /** Wide two-pane layouts style rows as sidebar cards; single-column layouts as full-screen rows. */
  @Prop @Watch('onSwipeAvailabilityChanged') pane: string = 'screen';
  /** A sidebar opts in only if its presentation installs no competing dismissal pan. */
  @Prop @Watch('onSwipeAvailabilityChanged') sidebarSupportsRowSwipe: boolean = false;
  // Only compact navigation unmounts the shelf.
  compactShelfReturn: CompactShelfReturnState | null = null;
  @Prop compactWorkspaceKey: string = '';
  /** Room the floating tab bar needs below the last row. Ignored in the sidebar pane. */
  @Prop bottomInset: number = 88;
  /** Environment host name fallback when thread.environmentLabel is empty. */
  @Prop @Watch('onPropsChanged') fallbackHostLabel: string = '';
  @Prop @Watch('onPropsChanged') savedEnvironments: SavedEnvironmentSummary[] = [];
  @Prop @Watch('onPropsChanged') activeEnvironmentId: string = '';
  /** JSON map environmentId -> that environment's snoozePresets setting (server settings). */
  @Prop snoozePresetSettingsJson: string = '';
  /** "environmentId=machineKind" lines from the server configs (iOS machineByEnvironmentId). */
  @Prop @Watch('onPropsChanged') environmentMachineKinds: string = '';
  onSelectSavedEnvironment: (environmentId: string) => void = (_environmentId: string): void => {};
  /** Local unsent new-task drafts rendered in the collapsible Unsent section. */
  @Prop @Watch('onPropsChanged') unsentDrafts: UnsentTaskDraft[] = [];

  @State searchVisible: boolean = false;
  @State searchQuery: string = '';
  @State selectedEnvironmentKey: string = '';
  @State selectedProjectKey: string = '';
  @State settledLimit: number = SETTLED_INITIAL_COUNT;

  // Backed by PersistentStorage (see ShelfPrefs) so returning from a thread keeps shelves.
  @StorageLink(SHELF_UNSENT_KEY) unsentExpanded: boolean = true;
  @StorageLink(SHELF_WORKING_KEY) workingExpanded: boolean = false;
  @StorageLink(SHELF_SNOOZED_KEY) snoozedExpanded: boolean = false;
  @StorageLink(SHELF_SETTLED_KEY) settledExpanded: boolean = false;
  @StorageProp('t3SwipeGesturesEnabled') @Watch('onSwipePreferenceChanged')
  swipeGesturesEnabled: boolean = true;

  @State filterEnvironments: FilterOption[] = [];
  @State filterProjects: FilterOption[] = [];
  @State totalVisibleThreads: number = 0;
  @State totalVisibleUnsent: number = 0;
  @State totalNonArchivedThreads: number = 0;

  @State actionSheetVisible: boolean = false;
  @State actionSheetMode: string = '';
  @State actionTargetThread: ThreadSummary | null = null;
  @State renameInputText: string = '';
  @State snoozePresets: SnoozePresetOption[] = [];
  @State snoozeCustomExpanded: boolean = false;
  @State customSnoozeDate: Date = new Date(Date.now() + 2 * 60 * 60 * 1000);

  private readonly dataSource: ThreadListDataSource = new ThreadListDataSource();
  private readonly searchController: SearchController = new SearchController();
  private readonly listScroller: ListScroller = new ListScroller();
  @State compactInitialIndex: number = 0;
  private firstVisibleIndex: number = -1;
  private compactRestore: CompactShelfAnchor | null = null;

  onSelectThread: (threadId: string) => void = (_threadId: string): void => {};
  onOpenThreadPullRequests: (thread: ThreadSummary) => void = (_thread: ThreadSummary): void => {};
  onCreateThread: () => void = (): void => {};
  onSwitchConnection: () => void = (): void => {};
  onResumeUnsentDraft: (draft: UnsentTaskDraft) => void = (_draft: UnsentTaskDraft): void => {};
  onDiscardUnsentDraft: (draftId: string) => void = (_draftId: string): void => {};
  onPinThread: (threadId: string) => void = (_threadId: string): void => {};
  onUnpinThread: (threadId: string) => void = (_threadId: string): void => {};
  onSettleThread: (threadId: string) => void = (_threadId: string): void => {};
  onUnsettleThread: (threadId: string) => void = (_threadId: string): void => {};
  onSnoozeThread: (threadId: string, isoUntil: string) => void = (_threadId: string, _isoUntil: string): void => {};
  onUnsnoozeThread: (threadId: string) => void = (_threadId: string): void => {};
  onMarkUnread: (threadId: string) => void = (_threadId: string): void => {};
  onRenameThread: (threadId: string, title: string) => void = (_threadId: string, _title: string): void => {};
  onRegenerateTitle: (threadId: string) => void = (_threadId: string): void => {};
  onArchiveThread: (threadId: string) => void = (_threadId: string): void => {};
  onDeleteThread: (threadId: string) => void = (_threadId: string): void => {};

  aboutToAppear(): void {
    const visit: CompactShelfVisit | null = this.compactShelfReturn?.take(this.compactWorkspaceKey) ?? null;
    if (visit !== null) {
      this.selectedEnvironmentKey = visit.filters.environmentFilter;
      this.selectedProjectKey = visit.filters.projectFilter;
      this.searchQuery = visit.filters.query;
      this.searchVisible = visit.filters.searching;
      this.settledLimit = visit.filters.settledLimit;
      this.compactRestore = visit.anchor;
    }
    this.rebuildListData();
    this.compactInitialIndex = this.compactRestoreTarget()?.index ?? 0;
  }

  private shelfFilters(): CompactShelfFilters {
    return {
      environmentFilter: this.selectedEnvironmentKey, projectFilter: this.selectedProjectKey,
      query: this.searchQuery, searching: this.searchVisible, settledLimit: this.settledLimit,
    };
  }

  private shelfScope(): string {
    return compactShelfScope(this.compactWorkspaceKey, this.shelfFilters(),
      [this.unsentExpanded, this.workingExpanded, this.snoozedExpanded, this.settledExpanded]);
  }

  private compactRowIdentity(index: number): string {
    if (index < 0 || index >= this.dataSource.totalCount()) {
      return '';
    }
    const entry: ThreadListEntry = this.dataSource.getData(index);
    // Unlike renderKey, time and unread/selection styling are not identity.
    return JSON.stringify([entry.kind, entry.sectionKind, entry.thread?.id ?? entry.draft?.id ?? '']);
  }

  private compactRestoreTarget(): CompactShelfTarget | null {
    const anchor: CompactShelfAnchor | null = this.compactRestore;
    if (anchor === null || this.dataSource.totalCount() === 0) {
      return null;
    }
    const rows: string[] = [];
    for (let i: number = 0; i < this.dataSource.totalCount(); i++) {
      rows.push(this.compactRowIdentity(i));
    }
    return resolveCompactShelfTarget(anchor, this.shelfScope(), rows);
  }

  private applyCompactRestore(): void {
    const target: CompactShelfTarget | null = this.compactRestoreTarget();
    this.compactRestore = null;
    if (target === null) {
      return;
    }
    try {
      this.listScroller.scrollToIndex(target.index, false, ScrollAlign.START, {
        extraOffset: LengthMetrics.vp(target.offsetVp),
      });
    } catch (_caught) {
      // Native initialIndex still restores the row if clipped offset is unsupported.
    }
  }

  private openFromShelf(threadId: string): void {
    const memory: CompactShelfReturnState | null = this.compactShelfReturn;
    if (memory !== null) {
      const index: number = this.firstVisibleIndex;
      let offset: number = 0;
      if (index >= 0 && index < this.dataSource.totalCount()) {
        try {
          const rect: RectResult = this.listScroller.getItemRect(index);
          offset = Math.max(0, -rect.y);
        } catch (_caught) {
          // Some layouts cannot provide a rectangle; still remember the first visible row.
        }
      }
      memory.save({
        workspace: this.compactWorkspaceKey, filters: this.shelfFilters(),
        anchor: {
          scope: this.shelfScope(), row: this.compactRowIdentity(index),
          nextRow: index >= 0 ? this.compactRowIdentity(index + 1) : '',
          previousRow: this.compactRowIdentity(index - 1), offsetVp: offset,
        },
      });
    }
    this.onSelectThread(threadId);
  }

  private closeSwipeActions(): void {
    try {
      this.listScroller.closeAllSwipeActions();
    } catch (_caught) {
      // The list may not be mounted yet; its data still receives the latest state.
    }
  }

  private onSwipePreferenceChanged(): void {
    if (!this.swipeActionsEnabled()) {
      this.closeSwipeActions();
    }
    this.rebuildListData();
  }

  private onSwipeAvailabilityChanged(): void {
    this.closeSwipeActions();
    this.rebuildListData();
  }

  onPropsChanged(): void {
    this.rebuildListData();
  }

  /** iOS homeListFilterEnvironments: machineByEnvironmentId.get(id) ?? "server". */
  /** iOS unloadedOlderSettledCount: only the environments and project the filter keeps. */
  private unloadedSettledInScope(): number {
    let total: number = 0;
    const lines: string[] = this.olderSettledScopes.split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const parts: string[] = lines[i].split('\t');
      if (parts.length < 3) {
        continue;
      }
      if (this.selectedEnvironmentKey.length > 0 && parts[0] !== this.selectedEnvironmentKey) {
        continue;
      }
      if (this.selectedProjectKey.length > 0 && parts[1] !== this.selectedProjectKey) {
        continue;
      }
      const count: number = Number(parts[2]);
      if (count > 0) {
        total += count;
      }
    }
    return total;
  }

  private machineIconFor(environmentId: string): string {
    const lines: string[] = this.environmentMachineKinds.split('\n');
    for (let i: number = 0; i < lines.length; i++) {
      const at: number = lines[i].indexOf('=');
      if (at > 0 && lines[i].substring(0, at) === environmentId) {
        return machineIconNameForKind(lines[i].substring(at + 1));
      }
    }
    return machineIconNameForKind('server');
  }

  private rebuildListData(): void {
    const options: ThreadFilterOptionsResult = collectFilterOptions(
      this.threads,
      Date.now(),
      this.fallbackHostLabel,
    );
    const mergedEnvs: FilterOption[] = [];
    const seenEnvKeys: Set<string> = new Set<string>();
    const labelCounts: Map<string, number> = new Map<string, number>();
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      const lbl: string = this.savedEnvironments[i].label.trim();
      labelCounts.set(lbl, (labelCounts.get(lbl) ?? 0) + 1);
    }
    const seenLabels: Set<string> = new Set<string>();
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      const saved: SavedEnvironmentSummary = this.savedEnvironments[i];
      if (saved.environmentId.length > 0 && !seenEnvKeys.has(saved.environmentId)) {
        seenEnvKeys.add(saved.environmentId);
        const baseLabel: string = saved.label.trim().length > 0 ? saved.label.trim() : saved.environmentId;
        seenLabels.add(baseLabel);
        // iOS home-list-filter-menu: the saved label as is; selection is the menu's checkmark.
        mergedEnvs.push({ key: saved.environmentId, label: baseLabel, icon: this.machineIconFor(saved.environmentId) });
      }
    }
    if (this.activeEnvironmentId.length > 0 && !seenEnvKeys.has(this.activeEnvironmentId)) {
      seenEnvKeys.add(this.activeEnvironmentId);
      const label: string = this.fallbackHostLabel.trim().length > 0 ? this.fallbackHostLabel.trim() : this.activeEnvironmentId;
      seenLabels.add(label);
      mergedEnvs.push({ key: this.activeEnvironmentId, label: label, icon: this.machineIconFor(this.activeEnvironmentId) });
    }
    for (let i: number = 0; i < options.environments.length; i++) {
      const opt: FilterOption = options.environments[i];
      if (opt.key.length > 0 && !seenEnvKeys.has(opt.key) && !seenLabels.has(opt.label.trim())) {
        seenEnvKeys.add(opt.key);
        mergedEnvs.push(opt);
      }
    }
    // iOS orderPinnedEnvironmentsFirst: stable, pinned environments lead the menu.
    const pinnedKeys: Set<string> = new Set<string>();
    for (let i: number = 0; i < this.savedEnvironments.length; i++) {
      if (this.savedEnvironments[i].pinned) {
        pinnedKeys.add(this.savedEnvironments[i].environmentId);
      }
    }
    const pinnedFirst: FilterOption[] = mergedEnvs.filter((opt: FilterOption): boolean => pinnedKeys.has(opt.key));
    const restEnvs: FilterOption[] = mergedEnvs.filter((opt: FilterOption): boolean => !pinnedKeys.has(opt.key));
    this.filterEnvironments = pinnedFirst.concat(restEnvs);
    this.filterProjects = options.projects;

    const result: ThreadListBuildResult = buildThreadListEntries({
      threads: this.threads,
      selectedThreadId: this.selectedThreadId,
      selectedEnvironmentKey: this.selectedEnvironmentKey,
      selectedProjectKey: this.selectedProjectKey,
      searchQuery: this.searchQuery,
      settledLimit: this.settledLimit,
      workingExpanded: this.workingExpanded,
      snoozedExpanded: this.snoozedExpanded,
      settledExpanded: this.settledExpanded,
      pane: this.pane === 'sidebar' ? 'sidebar' : 'screen',
      fallbackHostLabel: this.fallbackHostLabel,
      unsentDrafts: this.unsentDrafts,
      unsentExpanded: true,
      unloadedSettledCount: this.unloadedSettledInScope(),
    });
    this.totalVisibleThreads = result.totalVisibleThreads;
    this.totalVisibleUnsent = result.totalVisibleUnsent;
    this.totalNonArchivedThreads = result.totalNonArchivedThreads;
    // LazyForEach may keep a cached ListItem when a reload returns the same key.
    // Key its native swipe registration by permission/presentation changes, not
    // transient connection phase; a reconnect must not discard an open gesture.
    // Disconnected tiles are disabled separately. Compact anchor identity is stable.
    for (const entry of result.entries) {
      if (entry.kind === 'thread') {
        entry.swipePresentation = this.threadSwipePolicy(entry);
        entry.renderKey = threadSwipeRenderKey(entry.renderKey, entry.swipePresentation);
      } else if (entry.kind === 'unsent') {
        entry.renderKey += this.unsentSwipeActionsEnabled() ? ':swipe:discard' : ':swipe:none';
      }
    }
    hilog.info(0x3201, 'ThreadListScroll', 'reload entries=%{public}d', result.entries.length);
    this.dataSource.replaceData(result.entries);
  }

  private toggleSection(sectionKind: ThreadListSectionKind): void {
    if (sectionKind === 'unsent') {
      this.unsentExpanded = !this.unsentExpanded;
      persistShelfExpanded(SHELF_UNSENT_KEY, this.unsentExpanded);
    } else if (sectionKind === 'working') {
      this.workingExpanded = !this.workingExpanded;
      persistShelfExpanded(SHELF_WORKING_KEY, this.workingExpanded);
    } else if (sectionKind === 'snoozed') {
      this.snoozedExpanded = !this.snoozedExpanded;
      persistShelfExpanded(SHELF_SNOOZED_KEY, this.snoozedExpanded);
    } else if (sectionKind === 'settled') {
      this.settledExpanded = !this.settledExpanded;
      persistShelfExpanded(SHELF_SETTLED_KEY, this.settledExpanded);
      // Expanding Settled with only trimmed rows must page them in (iOS olderSettledShelf).
      if (this.settledExpanded && this.unloadedSettledInScope() > 0) {
        this.onLoadMore(this.selectedEnvironmentKey);
      }
    }
    this.rebuildListData();
  }

  private resetSearchAndFilters(): void {
    this.searchQuery = '';
    this.selectedEnvironmentKey = '';
    this.selectedProjectKey = '';
    this.settledLimit = SETTLED_INITIAL_COUNT;
    this.rebuildListData();
  }

  private clearSearchQuery(): void {
    this.searchQuery = '';
    this.settledLimit = SETTLED_INITIAL_COUNT;
    this.rebuildListData();
  }

  private canCreate(): boolean {
    return !this.disconnected && !this.creating;
  }

  private hasActiveFilter(): boolean {
    return (
      this.searchQuery.trim().length > 0 ||
      this.selectedEnvironmentKey.length > 0 ||
      this.selectedProjectKey.length > 0
    );
  }

  /** A fixed column or a tap-dismissed fold overlay leaves the pan to the native row. */
  private swipeActionsEnabled(): boolean {
    return this.swipeGesturesEnabled &&
      (this.pane === 'screen' || (this.pane === 'sidebar' && this.sidebarSupportsRowSwipe));
  }

  private unsentSwipeActionsEnabled(): boolean {
    return this.swipeGesturesEnabled && this.pane === 'screen';
  }

  private threadSwipePolicy(entry: ThreadListEntry): ThreadSwipePolicy {
    const thread: ThreadSummary | null = entry.thread;
    if (!this.swipeActionsEnabled() || thread === null || entry.metadata === null) {
      return { primary: null, secondary: null };
    }
    return resolveThreadSwipePolicy({
      variant: entry.variant, settlementSupported: this.threadSettlementSupported,
      snoozeSupported: this.threadSnoozeSupported, snoozed: entry.metadata.isSnoozed,
      authorization: this.threadSwipeAuthorization,
      snoozable: canShowThreadSnoozeSwipe({
        pendingApproval: entry.metadata.rawStatus === 'approval', pendingRequestKind: thread.pendingRuntimeRequestKind,
        pendingThreadWait: thread.blockedOnThreadWait, pendingGuestMessageCount: thread.pendingGuestMessageCount,
        runtimeStatus: thread.runtimeStatus, latestUserMessageAt: thread.latestUserMessageAt,
        latestRunRequestedAt: thread.latestRunRequestedAt, latestRunStartedAt: thread.latestRunStartedAt,
        latestRunCompletedAt: thread.latestRunCompletedAt,
      }, Date.now()),
    });
  }

  private canUseSnoozeAction(): boolean {
    return !this.disconnected && this.threadSnoozeSupported && this.threadSwipeAuthorization !== 'read-only';
  }

  private snoozePresetSettingsFor(thread: ThreadSummary): SnoozePresetSetting[] | undefined {
    if (this.snoozePresetSettingsJson.length === 0) {
      return undefined;
    }
    try {
      const all: Record<string, SnoozePresetSetting[]> =
        JSON.parse(this.snoozePresetSettingsJson) as Record<string, SnoozePresetSetting[]>;
      const own: SnoozePresetSetting[] | undefined = all[thread.environmentId];
      return Array.isArray(own) ? own : undefined;
    } catch (_caught) {
      return undefined;
    }
  }

  private openSnoozeSheet(thread: ThreadSummary): void {
    if (!this.canUseSnoozeAction()) {
      return;
    }
    this.actionTargetThread = thread;
    this.snoozePresets = buildSnoozePresetOptions(Date.now(), this.snoozePresetSettingsFor(thread));
    this.snoozeCustomExpanded = false;
    this.customSnoozeDate = new Date(Date.now() + 2 * 60 * 60 * 1000);
    this.actionSheetMode = 'snooze';
    this.actionSheetVisible = true;
  }

  private formatCustomSnoozeLabel(date: Date): string {
    const mm: string = `${date.getMonth() + 1}`.padStart(2, '0');
    const dd: string = `${date.getDate()}`.padStart(2, '0');
    const hh: string = `${date.getHours()}`.padStart(2, '0');
    const mi: string = `${date.getMinutes()}`.padStart(2, '0');
    return `${mm}-${dd} ${hh}:${mi}`;
  }

  private applyCustomSnoozeOffset(minutes: number): void {
    const until: Date = new Date(Date.now() + minutes * 60 * 1000);
    this.commitSnoozeAction(until.toISOString());
  }

  private commitSnoozeAction(iso: string): void {
    const target: ThreadSummary | null = this.actionTargetThread;
    if (!this.canUseSnoozeAction() || target === null) {
      return;
    }
    this.closeActionSheet();
    this.onSnoozeThread(target.id, iso);
  }

  private openRenameSheet(thread: ThreadSummary): void {
    this.actionTargetThread = thread;
    this.renameInputText = thread.title;
    this.actionSheetMode = 'rename';
    this.actionSheetVisible = true;
  }

  private closeActionSheet(): void {
    this.actionSheetVisible = false;
    this.actionSheetMode = '';
    this.actionTargetThread = null;
  }

  private commitRename(): void {
    const target: ThreadSummary | null = this.actionTargetThread;
    const trimmed: string = this.renameInputText.trim();
    if (target === null || trimmed.length === 0) {
      return;
    }
    const threadId: string = target.id;
    this.closeActionSheet();
    if (trimmed !== target.title.trim()) {
      this.onRenameThread(threadId, trimmed);
    }
  }

  private confirmDeleteThread(thread: ThreadSummary): void {
    const threadId: string = thread.id;
    const title: string = thread.title.trim().length > 0 ? thread.title : 'Untitled thread';
    this.getUIContext().showAlertDialog({
      title: 'Delete thread?',
      message: `“${title}” will be permanently deleted, including its terminal history.`,
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: 'Cancel',
        fontColor: IosTheme.FOREGROUND_MUTED,
        action: (): void => {},
      },
      secondaryButton: {
        value: 'Delete',
        fontColor: IosTheme.DANGER_FG,
        action: (): void => {
          this.onDeleteThread(threadId);
        },
      },
    });
  }

  /** The pane background; the sidebar column is the drawer tint. */
  private paneBg(): string {
    return this.pane === 'sidebar' ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG;
  }

  /** The iOS search field plus its circular close button, replacing the brand row. */
  @Builder
  private SearchBar() {
    // A6: EnterKeyType.Search is set; some Harmony IMEs still paint the return key as
    // "Done"/"完成" instead of "搜索". That glyph is owned by the system IME — documented
    // as a platform limit when the key still says Done after this wiring.
    Row({ space: 10 }) {
      Search({
        value: this.searchQuery,
        placeholder: appText(this.appLocale, 'Search threads'),
        controller: this.searchController,
      })
        .layoutWeight(1)
        .height(48)
        .backgroundColor(IosTheme.CARD_BG)
        .placeholderColor(IosTheme.FOREGROUND_MUTED)
        .fontColor(IosTheme.FOREGROUND)
        .textFont({ size: 16 })
        .searchIcon({ size: 16, color: IosTheme.FOREGROUND_MUTED })
        // Hint the IME/search affordance in Chinese when the vendor honors it.
        .searchButton('搜索')
        .enterKeyType(EnterKeyType.Search)
        .defaultFocus(true)
        .border({ width: 1, color: IosTheme.BORDER, radius: 24 })
        .onChange((value: string) => {
          this.searchQuery = value;
          this.settledLimit = SETTLED_INITIAL_COUNT;
          this.rebuildListData();
        })
        .onSubmit((_value: string) => {
          // Soft-keyboard Search / 搜索; filtering already runs onChange.
        });

      Row() {
        NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 16, color: IosTheme.FOREGROUND });
      }
      .width(48)
      .height(48)
      .borderRadius(24)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Close search')
      .onClick(() => {
        this.searchVisible = false;
        this.clearSearchQuery();
      });
    }
    .width('100%')
    .padding({
      left: IosTheme.LIST_HORIZONTAL_PADDING,
      right: IosTheme.LIST_HORIZONTAL_PADDING,
      top: 8,
      bottom: 8,
    })
    .backgroundColor(this.paneBg());
  }

  /** Brand row: T3 Code NIGHTLY on the left (iOS Preview stage), the round search button on the right. */
  @Builder
  private BrandHeader() {
    Row({ space: 10 }) {
      // Without a weight the title column collapsed and the brand wrapped per glyph.
      Row({ space: 6 }) {
        Text('T3')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Text('Code')
          .fontSize(22)
          .fontWeight(FontWeight.Normal)
          .fontColor(IosTheme.FOREGROUND_MUTED);
        Text('NIGHTLY')
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .borderRadius(6)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .margin({ left: 2 });
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center);

      Row() {
        NativeIcon({ name: NativeIcons.SEARCH, glyphSize: 18, color: IosTheme.FOREGROUND });
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText(appText(this.appLocale, 'Search threads'))
      .onClick(() => {
        this.searchVisible = true;
      });

      // The bottom bar owns compose on phones; the sidebar column keeps its own entry.
      if (this.pane === 'sidebar') {
        Row() {
          if (this.creating) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(IosTheme.PRIMARY);
          } else {
            NativeIcon({
              name: NativeIcons.COMPOSE,
              glyphSize: 17,
              color: this.disconnected ? IosTheme.FOREGROUND_TERTIARY : IosTheme.FOREGROUND,
            });
          }
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .enabled(this.canCreate())
        .opacity(this.canCreate() ? 1 : 0.45)
        .accessibilityText('New thread')
        .onClick(() => {
          this.onCreateThread();
        });
      }
    }
    .width('100%')
    .padding({
      left: IosTheme.LIST_HORIZONTAL_PADDING,
      right: IosTheme.LIST_HORIZONTAL_PADDING,
      top: 10,
      bottom: 6,
    })
    .backgroundColor(this.paneBg());
  }

  @Builder
  private UnsentEndSwipeActions(entry: ThreadListEntry) {
    Row() {
      if (entry.draft !== null) {
        ThreadSwipeActionTile({
          iconName: NativeIcons.TRASH,
          label: 'Discard',
          bgColor: IosTheme.DANGER_FG,
          accessibilityLabel: 'Discard draft',
          onTap: (): void => {
            this.listScroller.closeAllSwipeActions();
            if (entry.draft !== null) {
              this.onDiscardUnsentDraft(entry.draft.id);
            }
          },
        });
      }
    }
    .height('100%');
  }

  private swipeLabel(kind: ThreadSwipeActionKind): string {
    switch (kind) {
      case 'settle': return 'Settle';
      case 'unsettle': return 'Un-settle';
      case 'unsnooze': return 'Wake';
      case 'archive': return 'Archive';
      default: return 'Snooze';
    }
  }

  private swipeIcon(kind: ThreadSwipeActionKind): string {
    switch (kind) {
      case 'settle': return NativeIcons.STATUS_DONE;
      case 'unsettle': return NativeIcons.REFRESH;
      case 'archive': return NativeIcons.FOLDER;
      default: return NativeIcons.CLOCK;
    }
  }

  private invokeThreadSwipe(entry: ThreadListEntry, action: ThreadSwipeActionKind): void {
    // Do not collapse or dispatch an action while a brief reconnect is ongoing.
    if (this.disconnected) {
      return;
    }
    const thread: ThreadSummary | null = entry.thread;
    const policy: ThreadSwipePolicy = this.threadSwipePolicy(entry);
    if (thread === null || (policy.primary !== action && policy.secondary !== action)) {
      this.listScroller.closeAllSwipeActions();
      return;
    }
    this.listScroller.closeAllSwipeActions();
    switch (action) {
      case 'settle': this.onSettleThread(thread.id); break;
      case 'unsettle': this.onUnsettleThread(thread.id); break;
      case 'unsnooze': this.onUnsnoozeThread(thread.id); break;
      case 'archive': this.onArchiveThread(thread.id); break;
      case 'snooze': this.openSnoozeSheet(thread); break;
    }
  }

  @Builder
  private TrailingThreadAction(entry: ThreadListEntry, action: ThreadSwipeActionKind, secondary: boolean) {
    ThreadSwipeActionTile({
      iconName: this.swipeIcon(action),
      label: this.swipeLabel(action),
      bgColor: secondary ? IosTheme.ROW_HOVER_BG : IosTheme.PRIMARY,
      iconColor: secondary ? IosTheme.FOREGROUND : IosTheme.PRIMARY_FOREGROUND,
      compact: entry.variant === 'slim',
      interactionEnabled: !this.disconnected,
      accessibilityLabel: this.swipeLabel(action) + ' ' + (entry.thread?.title ?? ''),
      onTap: (): void => {
        this.invokeThreadSwipe(entry, action);
      },
    });
  }

  @Builder
  private ThreadEndSwipeActions(entry: ThreadListEntry) {
    Row() {
      if (entry.swipePresentation !== undefined && entry.swipePresentation.primary !== null) {
        this.TrailingThreadAction(entry, entry.swipePresentation.primary, false);
      }
      if (entry.swipePresentation !== undefined && entry.swipePresentation.secondary !== null) {
        this.TrailingThreadAction(entry, entry.swipePresentation.secondary, true);
      }
    }
    .height('100%');
  }

  @Builder
  private ActionSheetBuilder() {
    Column({ space: 12 }) {
      Row({ space: 10 }) {
        Column({ space: 2 }) {
          Text(this.actionSheetMode === 'rename' ? 'Rename thread' : 'Snooze until')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND);
          if (this.actionTargetThread !== null) {
            Text(this.actionTargetThread.title)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis });
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        Row() {
          NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 16, color: IosTheme.FOREGROUND });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .accessibilityText('Close')
        .onClick(() => {
          this.closeActionSheet();
        });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      if (this.actionSheetMode === 'snooze') {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(
              this.snoozePresets,
              (preset: SnoozePresetOption) => {
                Row({ space: 12 }) {
                  NativeIcon({ name: NativeIcons.CLOCK, glyphSize: 16, color: IosTheme.INDIGO });
                  Text(preset.label)
                    .fontSize(15)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(IosTheme.FOREGROUND)
                    .layoutWeight(1);
                  Text(preset.whenLabel)
                    .fontSize(13)
                    .fontColor(IosTheme.FOREGROUND_MUTED);
                }
                .width('100%')
                .height(48)
                .padding({ left: 14, right: 14 })
                .borderRadius(12)
                .backgroundColor(IosTheme.CARD_BG)
                .border({ width: 1, color: IosTheme.BORDER })
                .alignItems(VerticalAlign.Center)
                .enabled(this.canUseSnoozeAction())
                .onClick(() => {
                  this.commitSnoozeAction(preset.snoozedUntil);
                });
              },
              (preset: SnoozePresetOption): string => `${preset.id}:${preset.snoozedUntil}`,
            );

            Row({ space: 8 }) {
              Button('+30m')
                .layoutWeight(1)
                .height(34)
                .fontSize(12)
                .backgroundColor(IosTheme.ROW_HOVER_BG)
                .fontColor(IosTheme.FOREGROUND)
                .enabled(this.canUseSnoozeAction())
                .onClick(() => {
                  this.applyCustomSnoozeOffset(30);
                });
              Button('+2h')
                .layoutWeight(1)
                .height(34)
                .fontSize(12)
                .backgroundColor(IosTheme.ROW_HOVER_BG)
                .fontColor(IosTheme.FOREGROUND)
                .enabled(this.canUseSnoozeAction())
                .onClick(() => {
                  this.applyCustomSnoozeOffset(120);
                });
              Button('+6h')
                .layoutWeight(1)
                .height(34)
                .fontSize(12)
                .backgroundColor(IosTheme.ROW_HOVER_BG)
                .fontColor(IosTheme.FOREGROUND)
                .enabled(this.canUseSnoozeAction())
                .onClick(() => {
                  this.applyCustomSnoozeOffset(360);
                });
              Button(this.snoozeCustomExpanded ? 'Hide picker' : 'Custom…')
                .layoutWeight(1.3)
                .height(34)
                .fontSize(12)
                .backgroundColor(this.snoozeCustomExpanded ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
                .fontColor(this.snoozeCustomExpanded ? IosTheme.PRIMARY_FOREGROUND : IosTheme.PRIMARY)
                .onClick(() => {
                  this.snoozeCustomExpanded = !this.snoozeCustomExpanded;
                });
            }
            .width('100%')
            .padding({ top: 4 });

            if (this.snoozeCustomExpanded) {
              Column({ space: 8 }) {
                DatePicker({
                  start: new Date(),
                  end: new Date(Date.now() + 365 * 24 * 60 * 60 * 1000),
                  selected: this.customSnoozeDate,
                })
                  .height(110)
                  .onDateChange((value: Date) => {
                    const next: Date = new Date(this.customSnoozeDate.getTime());
                    next.setFullYear(value.getFullYear(), value.getMonth(), value.getDate());
                    this.customSnoozeDate = next;
                  });

                TimePicker({ selected: this.customSnoozeDate })
                  .useMilitaryTime(true)
                  .height(110)
                  .onChange((value: TimePickerResult) => {
                    const next: Date = new Date(this.customSnoozeDate.getTime());
                    next.setHours(value.hour, value.minute, 0, 0);
                    this.customSnoozeDate = next;
                  });

                Button(`Snooze until ${this.formatCustomSnoozeLabel(this.customSnoozeDate)}`)
                  .width('100%')
                  .height(42)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .backgroundColor(IosTheme.PRIMARY)
                  .fontColor(IosTheme.PRIMARY_FOREGROUND)
                  .borderRadius(12)
                  .enabled(this.canUseSnoozeAction())
                  .onClick(() => {
                    this.commitSnoozeAction(this.customSnoozeDate.toISOString());
                  });
              }
              .width('100%')
              .padding(12)
              .borderRadius(12)
              .backgroundColor(IosTheme.CARD_BG)
              .border({ width: 1, color: IosTheme.BORDER });
            }
          }
          .width('100%');
        }
        .width('100%')
        .constraintSize({ maxHeight: 420 })
        .scrollBar(BarState.Off);
      } else if (this.actionSheetMode === 'rename') {
        Column({ space: 14 }) {
          TextInput({ placeholder: 'Thread title', text: this.renameInputText })
            .width('100%')
            .height(44)
            .fontSize(16)
            .fontColor(IosTheme.FOREGROUND)
            .placeholderColor(IosTheme.FOREGROUND_MUTED)
            .backgroundColor(IosTheme.CARD_BG)
            .borderRadius(12)
            .border({ width: 1, color: IosTheme.BORDER })
            .padding({ left: 14, right: 14 })
            .onChange((value: string) => {
              this.renameInputText = value;
            })
            .onSubmit(() => {
              this.commitRename();
            });

          Row({ space: 10 }) {
            Button('Cancel')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .backgroundColor(IosTheme.ROW_HOVER_BG)
              .fontColor(IosTheme.FOREGROUND)
              .onClick(() => {
                this.closeActionSheet();
              });

            Button('Save')
              .layoutWeight(1)
              .height(42)
              .fontSize(15)
              .backgroundColor(IosTheme.PRIMARY)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .enabled(this.renameInputText.trim().length > 0)
              .opacity(this.renameInputText.trim().length > 0 ? 1 : 0.45)
              .onClick(() => {
                this.commitRename();
              });
          }
          .width('100%');
        }
        .width('100%');
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 24 })
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private LoadingState() {
    Column({ space: 10 }) {
      LoadingProgress()
        .width(26)
        .height(26)
        .color(IosTheme.FOREGROUND_MUTED);
      Text('Loading threads')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND);
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32);
  }

  @Builder
  private LoadErrorState() {
    Column({ space: 10 }) {
      Text('Could not load threads')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(this.errorMessage)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32);
  }

  @Builder
  private NoThreadsState() {
    Column({ space: 10 }) {
      Text(appText(this.appLocale, 'No threads yet'))
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND);
      Text('Tap compose to start a thread. Create projects on desktop first if the list is empty.')
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center);
      Button(this.creating ? 'Creating…' : 'New thread')
        .height(36)
        .fontSize(13)
        .backgroundColor(IosTheme.PRIMARY)
        .fontColor(IosTheme.PRIMARY_FOREGROUND)
        .enabled(this.canCreate())
        .onClick(() => {
          this.onCreateThread();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32);
  }

  @Builder
  private NoMatchesState() {
    Column({ space: 10 }) {
      Text(appText(this.appLocale, this.searchQuery.trim().length > 0 ? 'No results' : 'No threads in this filter'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND);
      Text(
        this.searchQuery.trim().length > 0
          ? `No threads matching "${this.searchQuery.trim()}"`
          : 'Try switching environment/project or reset filters',
      )
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center);
      Button('Reset filters')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.resetSearchAndFilters();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32);
  }

  build() {
    Column() {
      if (this.searchVisible) {
        this.SearchBar();
      } else {
        this.BrandHeader();
      }

      ThreadListFilterBar({
        environments: this.filterEnvironments,
        projects: this.filterProjects,
        selectedEnvironmentKey: this.selectedEnvironmentKey,
        selectedProjectKey: this.selectedProjectKey,
        onSelectEnvironment: (key: string): void => {
          // iOS filters the merged list by environment; it never switches the connection.
          this.selectedEnvironmentKey = key;
          this.settledLimit = SETTLED_INITIAL_COUNT;
          this.rebuildListData();
        },
        onSelectProject: (key: string): void => {
          this.selectedProjectKey = key;
          this.settledLimit = SETTLED_INITIAL_COUNT;
          this.rebuildListData();
        },
        onResetFilters: (): void => {
          this.resetSearchAndFilters();
        },
      });

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      if (this.errorMessage.length > 0 && this.threads.length > 0) {
        Column({ space: 4 }) {
          Text(this.errorMessage)
            .fontSize(12)
            .fontColor(IosTheme.DANGER_FG)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%');
        }
        .padding({ left: IosTheme.LIST_HORIZONTAL_PADDING, right: 16, top: 8, bottom: 8 })
        .width('100%')
        .backgroundColor(IosTheme.DANGER_BG);
      }

      if (this.totalVisibleThreads > 0 || this.totalVisibleUnsent > 0) {
        List({ space: 0, scroller: this.listScroller, initialIndex: this.compactInitialIndex }) {
          LazyForEach(
            this.dataSource,
            (entry: ThreadListEntry) => {
              if (entry.kind === 'section') {
                ListItem() {
                  ThreadListSectionHeader({
                    label: entry.sectionLabel,
                    count: entry.sectionCount,
                    expanded: entry.sectionExpanded,
                    divider: entry.sectionKind === 'unsent',
                    pane: entry.pane,
                    onToggle: (): void => {
                      this.toggleSection(entry.sectionKind);
                    },
                  });
                };
              } else if (entry.kind === 'show-more') {
                ListItem() {
                  ThreadListShowMoreRow({
                    hiddenCount: entry.hiddenSettledCount,
                    pane: entry.pane,
                    onPress: (): void => {
                      this.settledLimit += SETTLED_PAGE_COUNT;
                      this.rebuildListData();
                      // The trimmed shell snapshot only carries the newest slice,
                      // so the row also asks the store for the next server page.
                      this.onLoadMore(this.selectedEnvironmentKey);
                    },
                  });
                };
              } else if (entry.kind === 'unsent') {
                if (this.unsentSwipeActionsEnabled()) {
                  ListItem() {
                    UnsentDraftRowCard({
                      draft: entry.draft,
                      fallbackHostLabel: entry.draftHostLabel,
                      pane: entry.pane,
                      showTrailingDivider: entry.showTrailingDivider,
                      onSelect: (): void => {
                        if (entry.draft !== null) {
                          this.onResumeUnsentDraft(entry.draft);
                        }
                      },
                      onDiscard: (): void => {
                        if (entry.draft !== null) {
                          this.onDiscardUnsentDraft(entry.draft.id);
                        }
                      },
                    });
                  }
                  .swipeAction({
                    end: {
                      builder: () => {
                        this.UnsentEndSwipeActions(entry);
                      },
                    },
                    edgeEffect: SwipeEdgeEffect.Spring,
                  });
                } else {
                  ListItem() {
                    UnsentDraftRowCard({
                      draft: entry.draft,
                      fallbackHostLabel: entry.draftHostLabel,
                      pane: entry.pane,
                      showTrailingDivider: entry.showTrailingDivider,
                      onSelect: (): void => {
                        if (entry.draft !== null) {
                          this.onResumeUnsentDraft(entry.draft);
                        }
                      },
                      onDiscard: (): void => {
                        if (entry.draft !== null) {
                          this.onDiscardUnsentDraft(entry.draft.id);
                        }
                      },
                    });
                  }
                }
              } else if (entry.swipePresentation !== undefined && entry.swipePresentation.primary !== null) {
                ListItem() {
                  ThreadListRowCard({
                    thread: entry.thread,
                    metadata: entry.metadata,
                    fallbackHostLabel: this.fallbackHostLabel,
                    showHostLine: this.savedEnvironments.length > 1,
                    variant: entry.variant,
                    pane: entry.pane,
                    selected: entry.selected,
                    showTrailingDivider: entry.showTrailingDivider,
                    onSelect: (): void => {
                      if (entry.thread !== null) {
                        this.openFromShelf(entry.thread.id);
                      }
                    },
                    onOpenPullRequests: (): void => {
                      if (entry.thread !== null) {
                        this.onOpenThreadPullRequests(entry.thread);
                      }
                    },
                    onPin: (): void => {
                      if (entry.thread !== null) {
                        this.onPinThread(entry.thread.id);
                      }
                    },
                    onUnpin: (): void => {
                      if (entry.thread !== null) {
                        this.onUnpinThread(entry.thread.id);
                      }
                    },
                    onSettle: (): void => {
                      if (entry.thread !== null) {
                        this.onSettleThread(entry.thread.id);
                      }
                    },
                    onUnsettle: (): void => {
                      if (entry.thread !== null) {
                        this.onUnsettleThread(entry.thread.id);
                      }
                    },
                    onOpenSnooze: (): void => {
                      if (entry.thread !== null) {
                        this.openSnoozeSheet(entry.thread);
                      }
                    },
                    onUnsnooze: (): void => {
                      if (entry.thread !== null) {
                        this.onUnsnoozeThread(entry.thread.id);
                      }
                    },
                    onMarkUnread: (): void => {
                      if (entry.thread !== null) {
                        this.onMarkUnread(entry.thread.id);
                      }
                    },
                    onOpenRename: (): void => {
                      if (entry.thread !== null) {
                        this.openRenameSheet(entry.thread);
                      }
                    },
                    onRegenerateTitle: (): void => {
                      if (entry.thread !== null) {
                        this.onRegenerateTitle(entry.thread.id);
                      }
                    },
                    onArchive: (): void => {
                      if (entry.thread !== null) {
                        this.onArchiveThread(entry.thread.id);
                      }
                    },
                    onRequestDelete: (): void => {
                      if (entry.thread !== null) {
                        this.confirmDeleteThread(entry.thread);
                      }
                    },
                  });
                }
                .swipeAction({
                  end: {
                    builder: () => {
                      this.ThreadEndSwipeActions(entry);
                    },
                  },
                  edgeEffect: SwipeEdgeEffect.Spring,
                });
              } else {
                ListItem() {
                  ThreadListRowCard({
                    thread: entry.thread,
                    metadata: entry.metadata,
                    fallbackHostLabel: this.fallbackHostLabel,
                    showHostLine: this.savedEnvironments.length > 1,
                    variant: entry.variant,
                    pane: entry.pane,
                    selected: entry.selected,
                    showTrailingDivider: entry.showTrailingDivider,
                    onSelect: (): void => {
                      if (entry.thread !== null) {
                        this.openFromShelf(entry.thread.id);
                      }
                    },
                    onOpenPullRequests: (): void => {
                      if (entry.thread !== null) {
                        this.onOpenThreadPullRequests(entry.thread);
                      }
                    },
                    onPin: (): void => {
                      if (entry.thread !== null) {
                        this.onPinThread(entry.thread.id);
                      }
                    },
                    onUnpin: (): void => {
                      if (entry.thread !== null) {
                        this.onUnpinThread(entry.thread.id);
                      }
                    },
                    onSettle: (): void => {
                      if (entry.thread !== null) {
                        this.onSettleThread(entry.thread.id);
                      }
                    },
                    onUnsettle: (): void => {
                      if (entry.thread !== null) {
                        this.onUnsettleThread(entry.thread.id);
                      }
                    },
                    onOpenSnooze: (): void => {
                      if (entry.thread !== null) {
                        this.openSnoozeSheet(entry.thread);
                      }
                    },
                    onUnsnooze: (): void => {
                      if (entry.thread !== null) {
                        this.onUnsnoozeThread(entry.thread.id);
                      }
                    },
                    onMarkUnread: (): void => {
                      if (entry.thread !== null) {
                        this.onMarkUnread(entry.thread.id);
                      }
                    },
                    onOpenRename: (): void => {
                      if (entry.thread !== null) {
                        this.openRenameSheet(entry.thread);
                      }
                    },
                    onRegenerateTitle: (): void => {
                      if (entry.thread !== null) {
                        this.onRegenerateTitle(entry.thread.id);
                      }
                    },
                    onArchive: (): void => {
                      if (entry.thread !== null) {
                        this.onArchiveThread(entry.thread.id);
                      }
                    },
                    onRequestDelete: (): void => {
                      if (entry.thread !== null) {
                        this.confirmDeleteThread(entry.thread);
                      }
                    },
                  });
                }
              }
            },
            (entry: ThreadListEntry): string => entry.renderKey,
          );
        }
        .contentEndOffset(92)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.pane === 'sidebar' ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
        .contentEndOffset(this.pane === 'sidebar' ? this.bottomInset : this.bottomInset)
        // iOS sidebar list content is inset 8 on each side, top 6 (ThreadNavigationSidebar.tsx:834-837, 929-931).
        .padding(this.pane === 'sidebar' ? { left: 8, right: 8, top: 6 } : {})
        .onScrollVisibleContentChange((start: VisibleListContentInfo, _end: VisibleListContentInfo) => {
          this.firstVisibleIndex = start.index;
        })
        .onAreaChange((_oldArea: Area, newArea: Area) => {
          if (this.compactRestore !== null && Number(newArea.height) > 0) {
            this.applyCompactRestore();
          }
        })
        .edgeEffect(EdgeEffect.Spring);
      } else if (this.hasActiveFilter() && (this.totalNonArchivedThreads > 0 || this.unsentDrafts.length > 0)) {
        this.NoMatchesState();
      } else if (this.threads.length === 0 && !this.isSynchronized && this.errorMessage.length === 0) {
        this.LoadingState();
      } else if (this.threads.length === 0 && this.errorMessage.length > 0) {
        this.LoadErrorState();
      } else if (this.hasActiveFilter()) {
        this.NoMatchesState();
      } else {
        this.NoThreadsState();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pane === 'sidebar' ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
    .bindSheet($$this.actionSheetVisible, this.ActionSheetBuilder(), {
      height: SheetSize.MEDIUM,
      showClose: false,
      backgroundColor: IosTheme.SCREEN_BG,
      onDisappear: (): void => {
        this.closeActionSheet();
      },
    });
  }
}
