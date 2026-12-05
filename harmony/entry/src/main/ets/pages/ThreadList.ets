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
  @Prop debugLabel: string = '';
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
  @State settledExpanded: boolean = true;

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
        .width(12)
        .height(12)
        .borderRadius(6)
        .border({ width: 1.6, color: color })
        .offset({ x: -1.5, y: -1.5 });
      Column()
        .width(5.5)
        .height(1.8)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: 45 })
        .offset({ x: 4.5, y: 4.5 });
    }
    .width(18)
    .height(18);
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
      // Keep debug diagnostics row intact for coordinator verification.
      Text(this.debugLabel)
        .fontSize(11)
        .fontColor('#EF4444')
        .width('100%')
        .padding({ left: 12, right: 12, top: 4 });

      Row({ space: 8 }) {
        Text('会话')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);

        Row() {
          this.SearchIcon(this.searchVisible ? IosTheme.PRIMARY : IosTheme.FOREGROUND);
        }
        .width(34)
        .height(34)
        .borderRadius(17)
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
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .enabled(!this.disconnected && !this.creating)
        .opacity(this.disconnected || this.creating ? 0.45 : 1)
        .onClick(() => {
          this.onCreateThread();
        });

        Row() {
          Text('换源')
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .height(34)
        .padding({ left: 10, right: 10 })
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.onSwitchConnection();
        });
      }
      .width('100%')
      .padding({
        left: IosTheme.LIST_HORIZONTAL_PADDING,
        right: 16,
        top: 10,
        bottom: 10,
      })
      .backgroundColor(IosTheme.SCREEN_BG);

      if (this.searchVisible) {
        Row({ space: 10 }) {
          Row({ space: 8 }) {
            this.SearchIcon(IosTheme.FOREGROUND_TERTIARY);
            TextInput({ placeholder: '搜索会话', text: this.searchQuery })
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

          Text('取消')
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
          this.selectedEnvironmentKey = '';
          this.selectedProjectKey = '';
          this.settledLimit = SETTLED_INITIAL_COUNT;
          this.rebuildListData();
        },
      });

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      if (this.disconnected) {
        Row({ space: 8 }) {
          Text('连接已断开，会话列表可能不是最新状态')
            .fontSize(12)
            .fontColor(IosTheme.WARNING_FG)
            .layoutWeight(1);
          Button('重连')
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
          if (!this.isSynchronized && this.errorMessage.length === 0) {
            LoadingProgress()
              .width(26)
              .height(26)
              .color(IosTheme.FOREGROUND_MUTED);
            Text('正在同步会话列表…')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.FOREGROUND);
            Text('正在从服务端拉取会话与项目快照')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
          } else if (this.errorMessage.length > 0) {
            Text('会话加载失败')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.DANGER_FG);
            Text(this.errorMessage)
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center)
              .copyOption(CopyOptions.LocalDevice);
            Button('重新连接')
              .height(36)
              .fontSize(13)
              .backgroundColor(IosTheme.PRIMARY)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .onClick(() => {
                this.onReconnect();
              });
          } else {
            Text('暂无会话')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND);
            Text('点击右上角「+」新建会话；若无可用项目请先在桌面端创建')
              .fontSize(13)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .textAlign(TextAlign.Center);
            Button(this.creating ? '创建中…' : '新建会话')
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
          Text(this.searchQuery.trim().length > 0 ? '无匹配结果' : '该筛选条件下暂无会话')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND);
          Text(
            this.searchQuery.trim().length > 0
              ? `未找到包含「${this.searchQuery.trim()}」的会话`
              : '请尝试切换环境/项目或重置筛选条件',
          )
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
          Button('重置筛选')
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
