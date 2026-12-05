import { ThreadSummary } from '../state/ThreadStore';
import { IosTheme } from './components/IosTheme';
import {
  ThreadListFilterBar,
  ThreadListRowCard,
  ThreadListSectionHeader,
  ThreadListShowMoreRow,
} from './components/ThreadListComponents';
import {
  FilterOption,
  SETTLED_INITIAL_COUNT,
  SETTLED_PAGE_COUNT,
  ThreadFilterOptionsResult,
  ThreadListBuildResult,
  ThreadListDataSource,
  ThreadListEntry,
  ThreadListSectionKind,
  buildThreadListEntries,
  collectFilterOptions,
} from './components/ThreadListModel';

@Component
export struct ThreadList {
  @Prop @Watch('onPropsChanged') threads: ThreadSummary[] = [];
  @Prop hasMore: boolean = false;
  onLoadMore: () => void = (): void => {};
  @Prop @Watch('onPropsChanged') selectedThreadId: string = '';
  @Prop isSynchronized: boolean = false;
  @Prop disconnected: boolean = false;
  @Prop errorMessage: string = '';
  @Prop creating: boolean = false;
  /** Wide two-pane layouts style rows as sidebar cards; single-column layouts as full-screen rows. */
  @Prop pane: string = 'screen';

  @State searchVisible: boolean = false;
  @State searchQuery: string = '';
  @State selectedEnvironmentKey: string = '';
  @State selectedProjectKey: string = '';
  @State settledLimit: number = SETTLED_INITIAL_COUNT;

  @State workingExpanded: boolean = true;
  @State snoozedExpanded: boolean = false;
  @State settledExpanded: boolean = false;

  @State filterEnvironments: FilterOption[] = [];
  @State filterProjects: FilterOption[] = [];
  @State totalVisibleThreads: number = 0;

  private readonly dataSource: ThreadListDataSource = new ThreadListDataSource();

  onSelectThread: (threadId: string) => void = (_threadId: string): void => {};
  onCreateThread: () => void = (): void => {};
  onReconnect: () => void = (): void => {};
  onSwitchConnection: () => void = (): void => {};

  aboutToAppear(): void {
    this.rebuildListData();
  }

  onPropsChanged(): void {
    this.rebuildListData();
  }

  private rebuildListData(): void {
    const options: ThreadFilterOptionsResult = collectFilterOptions(this.threads);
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
    });
    this.totalVisibleThreads = result.totalVisibleThreads;
    this.dataSource.replaceData(result.entries);
  }

  private toggleSection(sectionKind: ThreadListSectionKind): void {
    if (sectionKind === 'working') {
      this.workingExpanded = !this.workingExpanded;
    } else if (sectionKind === 'snoozed') {
      this.snoozedExpanded = !this.snoozedExpanded;
    } else if (sectionKind === 'settled') {
      this.settledExpanded = !this.settledExpanded;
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

  @Builder
  private SearchIcon(color: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(13)
        .height(13)
        .borderRadius(6.5)
        .border({ width: 1.6, color: color })
        .offset({ x: -1.8, y: -1.8 });
      Column()
        .width(6)
        .height(1.8)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: 45 })
        .offset({ x: 5, y: 5 });
    }
    .width(20)
    .height(20);
  }

  @Builder
  private PlusIcon(color: string) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(14)
        .height(1.8)
        .borderRadius(1)
        .backgroundColor(color);
      Column()
        .width(1.8)
        .height(14)
        .borderRadius(1)
        .backgroundColor(color);
    }
    .width(18)
    .height(18);
  }

  build() {
    Column() {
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
          Text('BETA')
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
          this.SearchIcon(this.searchVisible ? IosTheme.PRIMARY : IosTheme.FOREGROUND);
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(this.searchVisible ? '#E0E6F7' : IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.searchVisible = !this.searchVisible;
          if (!this.searchVisible && this.searchQuery.length > 0) {
            this.searchQuery = '';
            this.settledLimit = SETTLED_INITIAL_COUNT;
            this.rebuildListData();
          }
        });

        Row() {
          if (this.creating) {
            LoadingProgress()
              .width(16)
              .height(16)
              .color(IosTheme.PRIMARY);
          } else {
            this.PlusIcon(this.disconnected ? IosTheme.FOREGROUND_TERTIARY : IosTheme.FOREGROUND);
          }
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .enabled(!this.disconnected && !this.creating)
        .opacity(this.disconnected || this.creating ? 0.45 : 1)
        .onClick(() => {
          this.onCreateThread();
        });

      }
      .width('100%')
      .padding({
        left: IosTheme.LIST_HORIZONTAL_PADDING,
        right: 16,
        top: 10,
        bottom: 6,
      })
      .backgroundColor(IosTheme.SCREEN_BG);

      if (this.searchVisible) {
        Row({ space: 10 }) {
          Row({ space: 8 }) {
            this.SearchIcon(IosTheme.FOREGROUND_TERTIARY);
            TextInput({ placeholder: 'Search threads', text: this.searchQuery })
              .layoutWeight(1)
              .fontSize(14)
              .fontColor(IosTheme.FOREGROUND)
              .placeholderColor(IosTheme.FOREGROUND_MUTED)
              .backgroundColor(Color.Transparent)
              .padding({ left: 0, right: 0, top: 4, bottom: 4 })
              .onChange((value: string) => {
                this.searchQuery = value;
                this.settledLimit = SETTLED_INITIAL_COUNT;
                this.rebuildListData();
              });
            if (this.searchQuery.length > 0) {
              Text('✕')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_TERTIARY)
                .padding({ left: 4, right: 4 })
                .onClick(() => {
                  this.searchQuery = '';
                  this.settledLimit = SETTLED_INITIAL_COUNT;
                  this.rebuildListData();
                });
            }
          }
          .layoutWeight(1)
          .height(36)
          .padding({ left: 10, right: 8 })
          .borderRadius(10)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .alignItems(VerticalAlign.Center);

          Text('Cancel')
            .fontSize(14)
            .fontColor(IosTheme.PRIMARY)
            .onClick(() => {
              this.searchVisible = false;
              if (this.searchQuery.length > 0) {
                this.searchQuery = '';
                this.settledLimit = SETTLED_INITIAL_COUNT;
                this.rebuildListData();
              }
            });
        }
        .width('100%')
        .padding({
          left: IosTheme.LIST_HORIZONTAL_PADDING,
          right: IosTheme.LIST_HORIZONTAL_PADDING,
          top: 2,
          bottom: 8,
        })
        .backgroundColor(IosTheme.SCREEN_BG);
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

      if (this.disconnected) {
        Row({ space: 8 }) {
          Text('Connection lost. Thread list may be outdated.')
            .fontSize(12)
            .fontColor(IosTheme.WARNING_FG)
            .layoutWeight(1);
          Button('Reconnect')
            .height(28)
            .fontSize(12)
            .backgroundColor(IosTheme.WARNING_FG)
            .fontColor(IosTheme.PRIMARY_FOREGROUND)
            .onClick(() => {
              this.onReconnect();
            });
        }
        .padding({ left: IosTheme.LIST_HORIZONTAL_PADDING, right: 16, top: 8, bottom: 8 })
        .width('100%')
        .backgroundColor(IosTheme.WARNING_BG);
      }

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

      if (this.threads.length === 0) {
        Column({ space: 10 }) {
          if (!this.isSynchronized && this.threads.length === 0 && this.errorMessage.length === 0) {
            LoadingProgress()
              .width(26)
              .height(26)
              .color(IosTheme.FOREGROUND_MUTED);
            Text('Loading threads')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND);
            Text('Fetching thread and project snapshot from server')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          } else if (this.errorMessage.length > 0) {
            Text('Could not load threads')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.DANGER_FG);
            Text(this.errorMessage)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center)
              .copyOption(CopyOptions.LocalDevice);
            Button('Retry')
              .height(36)
              .fontSize(13)
              .backgroundColor(IosTheme.PRIMARY)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .onClick(() => {
                this.onReconnect();
              });
          } else {
            Text('No threads yet')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text('Tap "+" to create a thread. Add projects on desktop first if none exist.')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
            Button(this.creating ? 'Creating…' : 'New thread')
              .height(36)
              .fontSize(13)
              .backgroundColor(IosTheme.PRIMARY)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .enabled(!this.disconnected && !this.creating)
              .onClick(() => {
                this.onCreateThread();
              });
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(32);
      } else if (this.totalVisibleThreads === 0) {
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
      } else {
        List({ space: 0 }) {
          LazyForEach(
            this.dataSource,
            (entry: ThreadListEntry) => {
              ListItem() {
                if (entry.kind === 'section') {
                  ThreadListSectionHeader({
                    label: entry.sectionLabel,
                    expanded: entry.sectionExpanded,
                    isSnoozed: entry.sectionKind === 'snoozed',
                    pane: entry.pane,
                    onToggle: (): void => {
                      this.toggleSection(entry.sectionKind);
                    },
                  });
                } else if (entry.kind === 'show-more') {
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
                } else {
                  ThreadListRowCard({
                    thread: entry.thread,
                    metadata: entry.metadata,
                    variant: entry.variant,
                    pane: entry.pane,
                    selected: entry.selected,
                    showTrailingDivider: entry.showTrailingDivider,
                    onSelect: (): void => {
                      if (entry.thread !== null) {
                        this.onSelectThread(entry.thread.id);
                      }
                    },
                  });
                }
              };
            },
            (entry: ThreadListEntry): string => entry.renderKey,
          );
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(this.pane === 'sidebar' ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
        .edgeEffect(EdgeEffect.Spring);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pane === 'sidebar' ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG);
  }
}
