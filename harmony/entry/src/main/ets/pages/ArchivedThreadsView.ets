import { ThreadSummary } from '../state/ThreadStore';
import { IosTheme } from './components/IosTheme';
import { NativeIcon, NativeIcons } from './components/NativeIcons';
import {
  formatMessageTimestamp,
  formatRelativeTimeLabel,
  resolveAvatarBgColor,
  resolveAvatarTextColor,
} from './components/ThreadListModel';

interface ArchivedThreadRowModel {
  thread: ThreadSummary;
  renderKey: string;
  projectLabel: string;
  hostLabel: string;
  avatarInitial: string;
  avatarSeed: string;
  archivedAt: string;
  archivedRelativeLabel: string;
  archivedDateLabel: string;
}

const EMPTY_THREAD: ThreadSummary = {
  id: '',
  title: '',
  updatedAt: '',
  status: 'idle',
  projectId: '',
  projectTitle: '',
  environmentId: '',
  environmentLabel: '',
  branch: '',
  worktreePath: '',
  providerInstanceId: '',
  pinnedAt: '',
  settledOverride: '',
  settledAt: '',
  snoozedUntil: '',
  snoozedAt: '',
  archivedAt: '',
  lastVisitedAt: '',
  latestUserMessageAt: '',
  lastError: '',
  lastErrorClass: '',
  runtimeStatus: '',
  blockedOnThreadWait: false,
  activeRunId: '',
  latestRunId: '',
  latestRunStatus: '',
  latestRunRequestedAt: '',
  latestRunStartedAt: '',
  latestRunCompletedAt: '',
  activityRunStartedAt: '',
  pendingRuntimeRequestKind: '',
  pendingRuntimeRequestCreatedAt: '',
  pendingGuestMessageCount: 0,
  interactionMode: '',
  hasActionableProposedPlan: false,
};

const EMPTY_ARCHIVED_ROW: ArchivedThreadRowModel = {
  thread: EMPTY_THREAD,
  renderKey: '',
  projectLabel: '',
  hostLabel: '',
  avatarInitial: 'T',
  avatarSeed: '',
  archivedAt: '',
  archivedRelativeLabel: '',
  archivedDateLabel: '',
};

function parseIsoMs(iso: string): number {
  const trimmed: string = iso.trim();
  if (trimmed.length === 0) {
    return 0;
  }
  const ms: number = Date.parse(trimmed);
  return Number.isNaN(ms) ? 0 : ms;
}

function resolveArchivedAt(thread: ThreadSummary): string {
  const archived: string = thread.archivedAt.trim();
  if (archived.length > 0) {
    return archived;
  }
  return thread.updatedAt.trim();
}

function buildArchivedRows(
  threads: ThreadSummary[],
  searchQuery: string,
  sortOrder: string,
  fallbackHostLabel: string,
  nowMs: number,
): ArchivedThreadRowModel[] {
  const needle: string = searchQuery.trim().toLowerCase();
  const fallbackHost: string = fallbackHostLabel.trim();
  const rows: ArchivedThreadRowModel[] = [];

  for (let i: number = 0; i < threads.length; i++) {
    const t: ThreadSummary = threads[i];
    const projectLabel: string = t.projectTitle.trim().length > 0 ? t.projectTitle.trim() : t.projectId.trim();
    const rawHost: string = t.environmentLabel.trim();
    const hostLabel: string = rawHost.length > 0 ? rawHost : fallbackHost;
    if (needle.length > 0) {
      const matchTitle: boolean = t.title.toLowerCase().includes(needle);
      const matchProject: boolean = projectLabel.toLowerCase().includes(needle);
      const matchBranch: boolean = t.branch.toLowerCase().includes(needle);
      const matchHost: boolean = hostLabel.toLowerCase().includes(needle);
      const matchId: boolean = t.id.toLowerCase().includes(needle);
      if (!matchTitle && !matchProject && !matchBranch && !matchHost && !matchId) {
        continue;
      }
    }
    const archivedAt: string = resolveArchivedAt(t);
    const seed: string = projectLabel.length > 0 ? projectLabel : t.title;
    const trimmedSeed: string = seed.trim();
    const initial: string = trimmedSeed.length > 0 ? trimmedSeed.substring(0, 1).toUpperCase() : 'T';
    const relativeLabel: string = formatRelativeTimeLabel(archivedAt, nowMs);
    const dateLabel: string = formatMessageTimestamp(archivedAt);
    rows.push({
      thread: t,
      renderKey:
        `arch:${t.id}:${t.title}:${archivedAt}:${t.updatedAt}:${projectLabel}:` +
        `${t.branch}:${hostLabel}:${relativeLabel}`,
      projectLabel: projectLabel,
      hostLabel: hostLabel,
      avatarInitial: initial,
      avatarSeed: seed,
      archivedAt: archivedAt,
      archivedRelativeLabel: relativeLabel,
      archivedDateLabel: dateLabel,
    });
  }

  rows.sort((a: ArchivedThreadRowModel, b: ArchivedThreadRowModel): number => {
    const leftMs: number = parseIsoMs(a.archivedAt);
    const rightMs: number = parseIsoMs(b.archivedAt);
    if (sortOrder === 'oldest') {
      return leftMs - rightMs;
    }
    return rightMs - leftMs;
  });

  return rows;
}

@Component
struct ArchiveSwipeTile {
  @Prop iconName: string = NativeIcons.DOT;
  @Prop label: string = '';
  @Prop bgColor: string = IosTheme.PRIMARY;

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
    .width(74)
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
struct ArchivedThreadRowCard {
  @Prop row: ArchivedThreadRowModel = EMPTY_ARCHIVED_ROW;
  @Prop showTrailingDivider: boolean = true;

  onSelect: () => void = (): void => {};
  onUnarchive: () => void = (): void => {};
  onRequestDelete: () => void = (): void => {};

  private subtitleText(): string {
    const parts: string[] = [];
    if (this.row.projectLabel.length > 0) {
      parts.push(this.row.projectLabel);
    }
    if (this.row.archivedDateLabel.length > 0) {
      parts.push(this.row.archivedDateLabel);
    } else if (this.row.archivedRelativeLabel.length > 0) {
      parts.push(this.row.archivedRelativeLabel);
    }
    return parts.join(' · ');
  }

  @Builder
  private RowContextMenu() {
    Menu() {
      MenuItem({ content: 'Open thread' })
        .onClick(() => {
          this.onSelect();
        });
      MenuItem({ content: 'Unarchive' })
        .onClick(() => {
          this.onUnarchive();
        });
      MenuItem({ content: 'Delete' })
        .contentFontColor(IosTheme.DANGER_FG)
        .onClick(() => {
          this.onRequestDelete();
        });
    }
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Stack({ alignContent: Alignment.Center }) {
          Text(this.row.avatarInitial)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(resolveAvatarTextColor(this.row.avatarSeed));
        }
        .width(28)
        .height(28)
        .borderRadius(7)
        .backgroundColor(resolveAvatarBgColor(this.row.avatarSeed));

        Column({ space: 3 }) {
          Row({ space: 8 }) {
            Text(this.row.thread.title.length > 0 ? this.row.thread.title : 'Untitled thread')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);

            if (this.row.archivedRelativeLabel.length > 0) {
              Text(this.row.archivedRelativeLabel)
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_TERTIARY);
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          Row({ space: 6 }) {
            if (this.subtitleText().length > 0) {
              Text(this.subtitleText())
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1);
            } else {
              Blank();
            }

            if (this.row.thread.branch.length > 0) {
              Row({ space: 3 }) {
                NativeIcon({ name: NativeIcons.BRANCH, glyphSize: 11, color: IosTheme.FOREGROUND_TERTIARY });
                Text(this.row.thread.branch)
                  .fontSize(11)
                  .fontColor(IosTheme.FOREGROUND_TERTIARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 110 });
              }
              .alignItems(VerticalAlign.Center);
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        Row() {
          Text('Unarchive')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.PRIMARY);
        }
        .height(30)
        .padding({ left: 10, right: 10 })
        .borderRadius(15)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onUnarchive();
        });
      }
      .width('100%')
      .padding({
        left: IosTheme.LIST_HORIZONTAL_PADDING,
        right: IosTheme.LIST_HORIZONTAL_PADDING,
        top: 12,
        bottom: 12,
      })
      .alignItems(VerticalAlign.Center);

      if (this.showTrailingDivider) {
        Row() {
          Divider()
            .strokeWidth('1px')
            .color(IosTheme.BORDER_SUBTLE)
            .width('100%');
        }
        .width('100%')
        .padding({ left: IosTheme.LIST_HORIZONTAL_PADDING });
      }
    }
    .width('100%')
    .backgroundColor(IosTheme.SCREEN_BG)
    .bindContextMenu(this.RowContextMenu, ResponseType.LongPress)
    .onClick(() => {
      this.onSelect();
    });
  }
}

/**
 * Archived threads list aligned with apps/mobile ArchivedThreadsRouteScreen.
 *
 * Mount contract:
 *   ArchivedThreadsView({
 *     archivedThreads: this.threads.filter((t: ThreadSummary): boolean => t.archivedAt.length > 0),
 *     fallbackHostLabel: this.environmentLabel(),
 *     onBack: (): void => { this.archiveVisible = false; },
 *     onSelectThread: (threadId: string): void => { this.openThread(threadId); },
 *     onUnarchiveThread: (threadId: string): void => { this.unarchiveThread(threadId); },
 *     onDeleteThread: (threadId: string): void => { this.deleteThread(threadId); },
 *     registerBackHandler: (handler: (() => boolean) | null): void => { this.archiveBackHandler = handler; },
 *   })
 */
@Component
export struct ArchivedThreadsView {
  @Prop @Watch('onPropsChanged') archivedThreads: ThreadSummary[] = [];
  @Prop @Watch('onPropsChanged') fallbackHostLabel: string = '';
  @Prop loading: boolean = false;
  @Prop errorMessage: string = '';

  onBack: () => void = (): void => {};
  onSelectThread: (threadId: string) => void = (_threadId: string): void => {};
  onUnarchiveThread: (threadId: string) => void = (_threadId: string): void => {};
  onDeleteThread: (threadId: string) => void = (_threadId: string): void => {};
  onRefresh: () => void = (): void => {};
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State searchQuery: string = '';
  @State sortOrder: string = 'newest';
  @State rows: ArchivedThreadRowModel[] = [];

  private readonly listScroller: ListScroller = new ListScroller();

  aboutToAppear(): void {
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.rebuildRows();
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
  }

  onPropsChanged(): void {
    this.rebuildRows();
  }

  private handleInnerBack(): boolean {
    if (this.searchQuery.length > 0) {
      this.searchQuery = '';
      this.rebuildRows();
      return true;
    }
    return false;
  }

  private rebuildRows(): void {
    this.rows = buildArchivedRows(
      this.archivedThreads,
      this.searchQuery,
      this.sortOrder,
      this.fallbackHostLabel,
      Date.now(),
    );
  }

  private toggleSortOrder(): void {
    this.sortOrder = this.sortOrder === 'newest' ? 'oldest' : 'newest';
    this.rebuildRows();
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

  @Builder
  private TopHeader() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Row() {
          NativeIcon({ name: NativeIcons.BACK, glyphSize: 18, color: IosTheme.FOREGROUND });
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Back')
        .onClick(() => {
          this.onBack();
        });

        Text('Archive')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .layoutWeight(1);

        Row({ space: 4 }) {
          Text(this.sortOrder === 'newest' ? 'Newest' : 'Oldest')
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.toggleSortOrder();
        });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Row({ space: 8 }) {
        NativeIcon({ name: NativeIcons.SEARCH, glyphSize: 16, color: IosTheme.FOREGROUND_MUTED });
        TextInput({ placeholder: 'Search archived threads', text: this.searchQuery })
          .layoutWeight(1)
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .padding({ left: 0, right: 0, top: 4, bottom: 4 })
          .onChange((value: string) => {
            this.searchQuery = value;
            this.rebuildRows();
          });

        if (this.searchQuery.length > 0) {
          Row() {
            NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 14, color: IosTheme.FOREGROUND_MUTED });
          }
          .width(28)
          .height(28)
          .borderRadius(14)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .justifyContent(FlexAlign.Center)
          .accessibilityText('Clear search')
          .onClick(() => {
            this.searchQuery = '';
            this.rebuildRows();
          });
        }
      }
      .width('100%')
      .height(42)
      .padding({ left: 14, right: 10 })
      .borderRadius(21)
      .backgroundColor(IosTheme.CARD_BG)
      .border({ width: 1, color: IosTheme.BORDER })
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .padding({
      left: IosTheme.LIST_HORIZONTAL_PADDING,
      right: IosTheme.LIST_HORIZONTAL_PADDING,
      top: 10,
      bottom: 10,
    })
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private RowStartSwipeActions(row: ArchivedThreadRowModel) {
    Row() {
      ArchiveSwipeTile({
        iconName: NativeIcons.REFRESH,
        label: 'Unarchive',
        bgColor: IosTheme.PRIMARY,
        onTap: (): void => {
          this.listScroller.closeAllSwipeActions();
          this.onUnarchiveThread(row.thread.id);
        },
      });
    }
    .height('100%');
  }

  @Builder
  private RowEndSwipeActions(row: ArchivedThreadRowModel) {
    Row() {
      ArchiveSwipeTile({
        iconName: NativeIcons.TRASH,
        label: 'Delete',
        bgColor: IosTheme.DANGER_FG,
        onTap: (): void => {
          this.listScroller.closeAllSwipeActions();
          this.confirmDeleteThread(row.thread);
        },
      });
    }
    .height('100%');
  }

  @Builder
  private EmptyStateView(isSearchEmpty: boolean) {
    Column({ space: 10 }) {
      NativeIcon({
        name: isSearchEmpty ? NativeIcons.SEARCH : NativeIcons.FOLDER,
        glyphSize: 30,
        color: IosTheme.FOREGROUND_TERTIARY,
      });
      Text(isSearchEmpty ? 'No matching threads' : 'No archived threads')
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND);
      Text(
        isSearchEmpty
          ? `No archived threads matching "${this.searchQuery.trim()}"`
          : 'Threads you archive will appear here.',
      )
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center);

      if (isSearchEmpty) {
        Button('Clear search')
          .height(34)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.searchQuery = '';
            this.rebuildRows();
          });
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(32);
  }

  build() {
    Column() {
      this.TopHeader();

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      if (this.errorMessage.length > 0) {
        Row({ space: 8 }) {
          Text(this.errorMessage)
            .fontSize(12)
            .fontColor(IosTheme.DANGER_FG)
            .layoutWeight(1);
          Text('Retry')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.PRIMARY)
            .onClick(() => {
              this.onRefresh();
            });
        }
        .width('100%')
        .padding({ left: IosTheme.LIST_HORIZONTAL_PADDING, right: 16, top: 8, bottom: 8 })
        .backgroundColor(IosTheme.DANGER_BG);
      }

      if (this.loading && this.archivedThreads.length === 0) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(26)
            .height(26)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Loading archive…')
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else if (this.rows.length === 0) {
        this.EmptyStateView(this.archivedThreads.length > 0 && this.searchQuery.trim().length > 0);
      } else {
        List({ space: 0, scroller: this.listScroller }) {
          ForEach(
            this.rows,
            (row: ArchivedThreadRowModel, index: number) => {
              ListItem() {
                ArchivedThreadRowCard({
                  row: row,
                  showTrailingDivider: index < this.rows.length - 1,
                  onSelect: (): void => {
                    this.onSelectThread(row.thread.id);
                  },
                  onUnarchive: (): void => {
                    this.onUnarchiveThread(row.thread.id);
                  },
                  onRequestDelete: (): void => {
                    this.confirmDeleteThread(row.thread);
                  },
                });
              }
              .swipeAction({
                start: {
                  builder: () => {
                    this.RowStartSwipeActions(row);
                  },
                },
                end: {
                  builder: () => {
                    this.RowEndSwipeActions(row);
                  },
                },
                edgeEffect: SwipeEdgeEffect.Spring,
              });
            },
            (row: ArchivedThreadRowModel): string => row.renderKey,
          );
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(IosTheme.SCREEN_BG)
        .edgeEffect(EdgeEffect.Spring);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
