import { ThreadSummary } from '../state/ThreadStore';
import { UnsentTaskDraft } from '../state/UnsentDraftsStore';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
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
  buildThreadListEntries,
  collectFilterOptions,
} from './components/ThreadListModel';

const ARCHIVE_SWIPE_BG: string = '#52525B';

@Component
struct ThreadSwipeActionTile {
  @Prop iconName: string = NativeIcons.DOT;
  @Prop label: string = '';
  @Prop bgColor: string = IosTheme.PRIMARY;
  @Prop cellWidth: number = 64;

  onTap: () => void = (): void => {};

  build() {
    Column({ space: 4 }) {
      NativeIcon({ name: this.iconName, glyphSize: 16, color: IosTheme.PRIMARY_FOREGROUND });
      Text(this.label)
        .fontSize(11)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.PRIMARY_FOREGROUND)
        .maxLines(1);
    }
    .width(this.cellWidth)
    .height('100%')
    .backgroundColor(this.bgColor)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.onTap();
    });
  }
}

@Component
export struct ThreadList {
  @Prop @Watch('onPropsChanged') threads: ThreadSummary[] = [];
  @Prop hasMore: boolean = false;
  /** Trimmed older settled count from the shell snapshot (iOS Settled (N)). */
  @Prop @Watch('onPropsChanged') unloadedSettledCount: number = 0;
  onLoadMore: () => void = (): void => {};
  @Prop @Watch('onPropsChanged') selectedThreadId: string = '';
  @Prop isSynchronized: boolean = false;
  @Prop disconnected: boolean = false;
  @Prop errorMessage: string = '';
  @Prop creating: boolean = false;
  /** Wide two-pane layouts style rows as sidebar cards; single-column layouts as full-screen rows. */
  @Prop pane: string = 'screen';
  /** Room the floating tab bar needs below the last row. Ignored in the sidebar pane. */
  @Prop bottomInset: number = 88;
  /** Environment host name fallback when thread.environmentLabel is empty. */
  @Prop @Watch('onPropsChanged') fallbackHostLabel: string = '';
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

  private readonly dataSource: ThreadListDataSource = new ThreadListDataSource();
  private readonly searchController: SearchController = new SearchController();
  private readonly listScroller: ListScroller = new ListScroller();

  onSelectThread: (threadId: string) => void = (_threadId: string): void => {};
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
    if (!this.swipeActionsEnabled()) {
      try {
        this.listScroller.closeAllSwipeActions();
      } catch (_caught) {
      }
    }
    this.rebuildListData();
  }

  onPropsChanged(): void {
    this.rebuildListData();
  }

  private rebuildListData(): void {
    const options: ThreadFilterOptionsResult = collectFilterOptions(
      this.threads,
      Date.now(),
      this.fallbackHostLabel,
    );
    this.filterEnvironments = options.environments;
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
      unsentExpanded: this.unsentExpanded,
      unloadedSettledCount: this.unloadedSettledCount,
    });
    this.totalVisibleThreads = result.totalVisibleThreads;
    this.totalVisibleUnsent = result.totalVisibleUnsent;
    this.totalNonArchivedThreads = result.totalNonArchivedThreads;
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
      if (this.settledExpanded && this.hasMore) {
        this.onLoadMore();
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

  private swipeActionWidth(): number {
    return this.pane === 'sidebar' ? 56 : 64;
  }

  /**
   * Drawer sidebar shares left-pan dismiss with row swipe actions. On device,
   * ListItem swipeAction wins the gesture arena even under an ancestor
   * priorityGesture (QA 0.1.13/0.1.16: row left-swipe still revealed
   * Settle/Snooze/Archive). Omit swipeAction entirely when `pane === 'sidebar'`
   * so left-pan closes the drawer; keep swipe on the full-screen list.
   */
  private swipeActionsEnabled(): boolean {
    return this.pane !== 'sidebar';
  }

  private openSnoozeSheet(thread: ThreadSummary): void {
    this.actionTargetThread = thread;
    this.snoozePresets = buildSnoozePresetOptions(Date.now());
    this.actionSheetMode = 'snooze';
    this.actionSheetVisible = true;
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
        placeholder: 'Search threads',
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
      .accessibilityText('Search threads')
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
          cellWidth: this.swipeActionWidth(),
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

  @Builder
  private ThreadStartSwipeActions(entry: ThreadListEntry) {
    Row() {
      if (entry.thread !== null && entry.metadata !== null) {
        ThreadSwipeActionTile({
          iconName: NativeIcons.PIN,
          label: entry.metadata.isPinned ? 'Unpin' : 'Pin',
          bgColor: IosTheme.AMBER,
          cellWidth: this.swipeActionWidth(),
          onTap: (): void => {
            this.listScroller.closeAllSwipeActions();
            if (entry.thread !== null && entry.metadata !== null) {
              if (entry.metadata.isPinned) {
                this.onUnpinThread(entry.thread.id);
              } else {
                this.onPinThread(entry.thread.id);
              }
            }
          },
        });
        ThreadSwipeActionTile({
          iconName: NativeIcons.BELL,
          label: 'Unread',
          bgColor: IosTheme.PRIMARY,
          cellWidth: this.swipeActionWidth(),
          onTap: (): void => {
            this.listScroller.closeAllSwipeActions();
            if (entry.thread !== null) {
              this.onMarkUnread(entry.thread.id);
            }
          },
        });
      }
    }
    .height('100%');
  }

  @Builder
  private ThreadEndSwipeActions(entry: ThreadListEntry) {
    Row() {
      if (entry.thread !== null && entry.metadata !== null) {
        ThreadSwipeActionTile({
          iconName: entry.metadata.isSettled ? NativeIcons.REFRESH : NativeIcons.STATUS_DONE,
          label: entry.metadata.isSettled ? 'Unsettle' : 'Settle',
          bgColor: IosTheme.EMERALD,
          cellWidth: this.swipeActionWidth(),
          onTap: (): void => {
            this.listScroller.closeAllSwipeActions();
            if (entry.thread !== null && entry.metadata !== null) {
              if (entry.metadata.isSettled) {
                this.onUnsettleThread(entry.thread.id);
              } else {
                this.onSettleThread(entry.thread.id);
              }
            }
          },
        });
        ThreadSwipeActionTile({
          iconName: NativeIcons.CLOCK,
          label: entry.metadata.isSnoozed ? 'Wake' : 'Snooze',
          bgColor: IosTheme.INDIGO,
          cellWidth: this.swipeActionWidth(),
          onTap: (): void => {
            this.listScroller.closeAllSwipeActions();
            if (entry.thread !== null && entry.metadata !== null) {
              if (entry.metadata.isSnoozed) {
                this.onUnsnoozeThread(entry.thread.id);
              } else {
                this.openSnoozeSheet(entry.thread);
              }
            }
          },
        });
        ThreadSwipeActionTile({
          iconName: NativeIcons.FOLDER,
          label: 'Archive',
          bgColor: ARCHIVE_SWIPE_BG,
          cellWidth: this.swipeActionWidth(),
          onTap: (): void => {
            this.listScroller.closeAllSwipeActions();
            if (entry.thread !== null) {
              this.onArchiveThread(entry.thread.id);
            }
          },
        });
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
              .onClick(() => {
                const target: ThreadSummary | null = this.actionTargetThread;
                this.closeActionSheet();
                if (target !== null) {
                  this.onSnoozeThread(target.id, preset.snoozedUntil);
                }
              });
            },
            (preset: SnoozePresetOption): string => `${preset.id}:${preset.snoozedUntil}`,
          );
        }
        .width('100%');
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
      Text('No threads yet')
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
      Text(this.searchQuery.trim().length > 0 ? 'No results' : 'No threads in this filter')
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
        List({ space: 0, scroller: this.listScroller }) {
          LazyForEach(
            this.dataSource,
            (entry: ThreadListEntry) => {
              if (entry.kind === 'section') {
                ListItem() {
                  ThreadListSectionHeader({
                    label: entry.sectionLabel,
                    expanded: entry.sectionExpanded,
                    isSnoozed: entry.sectionKind === 'snoozed',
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
                      this.onLoadMore();
                    },
                  });
                };
              } else if (entry.kind === 'unsent') {
                if (this.swipeActionsEnabled()) {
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
              } else if (this.swipeActionsEnabled()) {
                ListItem() {
                  ThreadListRowCard({
                    thread: entry.thread,
                    metadata: entry.metadata,
                    fallbackHostLabel: this.fallbackHostLabel,
                    variant: entry.variant,
                    pane: entry.pane,
                    selected: entry.selected,
                    showTrailingDivider: entry.showTrailingDivider,
                    onSelect: (): void => {
                      if (entry.thread !== null) {
                        this.onSelectThread(entry.thread.id);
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
                  start: {
                    builder: () => {
                      this.ThreadStartSwipeActions(entry);
                    },
                  },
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
                    variant: entry.variant,
                    pane: entry.pane,
                    selected: entry.selected,
                    showTrailingDivider: entry.showTrailingDivider,
                    onSelect: (): void => {
                      if (entry.thread !== null) {
                        this.onSelectThread(entry.thread.id);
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
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.pane === 'sidebar' ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
        .contentEndOffset(this.pane === 'sidebar' ? 12 : this.bottomInset)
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
