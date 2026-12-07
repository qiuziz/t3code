import { IosTheme } from './components/IosTheme';
import { formatRelativeTimeLabel } from './components/ThreadListModel';
import { PullRequestDetailView } from './PullRequestDetailView';
import {
  filterPullRequestEntries,
  pullRequestFacets,
  pullRequestLabelColor,
  sortPullRequestEntries,
  PullRequestEntryView,
  PullRequestFacets,
  PullRequestInvolvement,
  PullRequestLabelView,
  PullRequestListControls,
  PullRequestListState,
  PullRequestProjectErrorView,
  PullRequestSort,
  PullRequestsStore,
} from '../state/PullRequestsStore';

export interface PullRequestProjectOption {
  id: string;
  title: string;
}

interface PullRequestPanelRow {
  label: string;
  selected: boolean;
  action: string;
}

const STATE_ROWS: PullRequestListState[] = ['all', 'open', 'closed', 'merged'];
const INVOLVEMENT_ROWS: PullRequestInvolvement[] = ['all', 'reviewing', 'authored'];
const SORT_ROWS: PullRequestSort[] = ['updated', 'created', 'oldest'];

/**
 * Standalone ArkUI pull request list. Owns its search field, the state/involvement/label/author
 * filter panels, pull-to-refresh, pagination, loading, error and empty states. The controller
 * only constructs the store and passes it in; opening a pull request stays inside the page,
 * which mounts the change request screen over the list.
 */
@Component
export struct PullRequestsView {
  /** The mounted controller supplies the connected store; without it the page shows empty state. */
  store: PullRequestsStore | null = null;
  @Prop @Watch('onReloadKeyChanged') reloadKey: string = '';
  @Prop environmentLabel: string = '';
  @Prop projects: PullRequestProjectOption[] = [];
  @Prop connected: boolean = true;
  onOpenPullRequest: (entry: PullRequestEntryView) => void = () => {};
  /**
   * The host registers the handler that answers the system back gesture. The page spends it
   * on the open change request first, so back returns to the list instead of leaving it.
   */
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State stateFilter: PullRequestListState = 'open';
  @State involvementFilter: PullRequestInvolvement = 'all';
  @State sortFilter: PullRequestSort = 'updated';
  @State draftFilter: string = '';
  @State reviewFilter: string = '';
  @State checksFilter: string = '';
  @State authorFilter: string = '';
  @State labelsFilter: string[][] = [];
  @State excludedLabelsFilter: string[] = [];
  @State projectFilterId: string = '';
  @State searchQuery: string = '';
  @State searchVisible: boolean = false;
  @State entries: PullRequestEntryView[] = [];
  @State labelFacets: PullRequestLabelView[] = [];
  @State authorFacets: string[] = [];
  @State projectErrors: PullRequestProjectErrorView[] = [];
  @State expandedErrorIndex: number = -1;
  @State loading: boolean = false;
  @State refreshing: boolean = false;
  @State loadingMore: boolean = false;
  @State loadMoreError: string = '';
  @State errorMessage: string = '';
  @State hasMore: boolean = false;
  @State viewerLogin: string = '';
  /** Host → viewer login, as the list host reports it; `me` filters resolve per row's host. */
  private viewers: Record<string, string> = {};
  @State panelMode: string = '';
  /** The pull request the page opened; '' means the list is showing. */
  @State selectedEntry: PullRequestEntryView | null = null;

  private searchTimer: number = -1;
  private storeChangeHandler: () => void = (): void => {};
  /** The open change request's own back layer (review or merge sheet), when it has one. */
  private detailBackHandler: (() => boolean) | null = null;

  aboutToAppear(): void {
    const store: PullRequestsStore | null = this.store;
    if (store !== null) {
      this.storeChangeHandler = (): void => {
        this.syncFromStore();
      };
      store.onChange(this.storeChangeHandler);
    }
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.syncFromStore();
    this.reload();
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
    const store: PullRequestsStore | null = this.store;
    if (store !== null) {
      store.removeChangeHandler(this.storeChangeHandler);
    }
    this.detailBackHandler = null;
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  /**
   * Back peels one layer at a time: the change request's sheet, then the change request, then
   * the filter panel, then the search field. The list itself leaves back to the host.
   */
  private handleInnerBack(): boolean {
    if (this.selectedEntry !== null) {
      const detailBack: (() => boolean) | null = this.detailBackHandler;
      if (detailBack !== null && detailBack()) {
        return true;
      }
      this.selectedEntry = null;
      return true;
    }
    if (this.panelMode.length > 0) {
      this.panelMode = '';
      return true;
    }
    if (this.searchVisible) {
      if (this.searchQuery.length > 0) {
        this.clearSearch();
      } else {
        this.searchVisible = false;
      }
      return true;
    }
    return false;
  }

  /** The identity of the open pull request; it keys the detail screen so it reloads. */
  private selectedEntryKey(): string {
    const entry: PullRequestEntryView | null = this.selectedEntry;
    if (entry === null) {
      return '';
    }
    return `${entry.host}:${entry.repository}:${entry.number}`;
  }

  /** Public: the controller calls this after reconnecting or re-pairing. */
  reload(): void {
    const store: PullRequestsStore | null = this.store;
    if (store === null) {
      return;
    }
    store.load(this.controlsView(), this.searchQuery);
  }

  private loadMore(): void {
    const store: PullRequestsStore | null = this.store;
    if (store === null || !this.hasMore || this.loadingMore) {
      return;
    }
    store.loadMore(this.controlsView(), this.searchQuery);
  }

  private refresh(): void {
    const store: PullRequestsStore | null = this.store;
    if (store === null) {
      this.refreshing = false;
      return;
    }
    store.refresh(this.controlsView(), this.searchQuery);
  }

  private onReloadKeyChanged(): void {
    this.reload();
  }

  private syncFromStore(): void {
    const store: PullRequestsStore | null = this.store;
    if (store === null) {
      this.entries = [];
      return;
    }
    const facets: PullRequestFacets = pullRequestFacets(store.entriesView());
    const nextLabels: PullRequestLabelView[] = [];
    for (let i: number = 0; i < facets.labels.length; i++) {
      const name: string = facets.labels[i];
      nextLabels.push({
        name: name,
        color: facets.labelColors[name.toLowerCase()] ?? '',
      });
    }
    this.labelFacets = nextLabels;
    this.authorFacets = facets.authors;
    this.viewerLogin = store.viewerLogin();
    this.viewers = store.viewersView();
    this.projectErrors = store.errorsView();
    this.errorMessage = store.getError();
    this.loading = store.isLoading();
    this.refreshing = store.isRefreshing();
    this.loadingMore = store.isLoadingMore();
    this.loadMoreError = store.getLoadMoreError();
    this.hasMore = store.hasMore();
    this.rebuildEntries();
  }

  private rebuildEntries(): void {
    const store: PullRequestsStore | null = this.store;
    if (store === null) {
      this.entries = [];
      return;
    }
    const filtered: PullRequestEntryView[] = filterPullRequestEntries(
      store.entriesView(),
      this.controlsView(),
      this.viewers,
      this.searchQuery,
      store.localSearchHosts(),
    );
    this.entries = sortPullRequestEntries(filtered, this.sortFilter);
  }

  private controlsView(): PullRequestListControls {
    return {
      state: this.stateFilter,
      involvement: this.involvementFilter,
      sort: this.sortFilter,
      projectId: this.projectFilterId,
      filters: {
        draft: this.draftFilter,
        review: this.reviewFilter,
        checks: this.checksFilter,
        author: this.authorFilter,
        labels: this.labelsFilter,
        excludedLabels: this.excludedLabelsFilter,
      },
    };
  }

  private filterCount(): number {
    let count: number = 0;
    if (this.stateFilter !== 'open') {
      count += 1;
    }
    if (this.involvementFilter !== 'all') {
      count += 1;
    }
    if (this.draftFilter.length > 0) {
      count += 1;
    }
    if (this.reviewFilter.length > 0) {
      count += 1;
    }
    if (this.checksFilter.length > 0) {
      count += 1;
    }
    if (this.authorFilter.length > 0) {
      count += 1;
    }
    if (this.labelsFilter.length > 0) {
      count += 1;
    }
    if (this.projectFilterId.length > 0) {
      count += 1;
    }
    return count;
  }

  private resetFilters(): void {
    this.stateFilter = 'open';
    this.involvementFilter = 'all';
    this.sortFilter = 'updated';
    this.draftFilter = '';
    this.reviewFilter = '';
    this.checksFilter = '';
    this.authorFilter = '';
    this.labelsFilter = [];
    this.excludedLabelsFilter = [];
    this.projectFilterId = '';
    this.panelMode = '';
    this.reload();
  }

  private selectStateFilter(next: PullRequestListState): void {
    this.stateFilter = next;
    this.panelMode = '';
    this.reload();
  }

  private selectInvolvementFilter(next: PullRequestInvolvement): void {
    this.involvementFilter = next;
    this.panelMode = '';
    this.reload();
  }

  private selectSortFilter(next: PullRequestSort): void {
    this.sortFilter = next;
    this.panelMode = '';
    this.rebuildEntries();
  }

  private selectDraftFilter(next: string): void {
    this.draftFilter = next;
    this.panelMode = '';
    this.reload();
  }

  private selectReviewFilter(next: string): void {
    this.reviewFilter = next;
    this.panelMode = '';
    this.reload();
  }

  private selectChecksFilter(next: string): void {
    this.checksFilter = next;
    this.panelMode = '';
    this.reload();
  }

  private selectAuthorFilter(next: string): void {
    this.authorFilter = next;
    this.panelMode = '';
    this.reload();
  }

  private toggleLabelFilter(name: string): void {
    const next: string[][] = [];
    let present: boolean = false;
    for (let i: number = 0; i < this.labelsFilter.length; i++) {
      const group: string[] = this.labelsFilter[i];
      if (group.length > 0 && group[0] === name) {
        present = true;
        continue;
      }
      next.push(group);
    }
    if (!present && next.length < 10) {
      next.push([name]);
    }
    this.labelsFilter = next;
    this.reload();
  }

  private isLabelSelected(name: string): boolean {
    for (let i: number = 0; i < this.labelsFilter.length; i++) {
      const group: string[] = this.labelsFilter[i];
      for (let j: number = 0; j < group.length; j++) {
        if (group[j] === name) {
          return true;
        }
      }
    }
    return false;
  }

  private onSearchChange(value: string): void {
    this.searchQuery = value;
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
    }
    this.searchTimer = setTimeout(() => {
      this.searchTimer = -1;
      this.reload();
    }, 250);
  }

  private clearSearch(): void {
    this.searchQuery = '';
    this.searchVisible = false;
    this.reload();
  }

  private stateLabel(): string {
    if (this.stateFilter === 'all') {
      return 'All states';
    }
    if (this.stateFilter === 'open') {
      return 'Open';
    }
    if (this.stateFilter === 'closed') {
      return 'Closed';
    }
    return 'Merged';
  }

  private involvementLabel(): string {
    if (this.involvementFilter === 'all') {
      return 'All PRs';
    }
    if (this.involvementFilter === 'reviewing') {
      return 'Your review';
    }
    return 'By you';
  }

  private stateColor(entry: PullRequestEntryView): string {
    if (entry.isDraft && entry.state === 'open') {
      return IosTheme.FOREGROUND_MUTED;
    }
    if (entry.state === 'open') {
      return IosTheme.EMERALD;
    }
    if (entry.state === 'merged') {
      return IosTheme.INDIGO;
    }
    if (entry.state === 'closed') {
      return IosTheme.DANGER_FG;
    }
    return IosTheme.FOREGROUND_TERTIARY;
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

  private formatDiffNumber(value: number): string {
    const raw: string = `${value}`;
    let out: string = '';
    for (let i: number = 0; i < raw.length; i++) {
      if (i > 0 && (raw.length - i) % 3 === 0) {
        out += ',';
      }
      out += raw.charAt(i);
    }
    return out;
  }

  private hasActiveFilters(): boolean {
    return this.filterCount() > 0 || this.searchQuery.length > 0;
  }

  @Builder
  private SearchGlyph() {
    Stack() {
      Column()
        .width(13)
        .height(13)
        .borderRadius(6.5)
        .border({ width: 1.6, color: IosTheme.FOREGROUND_MUTED })
        .offset({ x: -1.8, y: -1.8 });
      Column()
        .width(6)
        .height(1.8)
        .borderRadius(1)
        .backgroundColor(IosTheme.FOREGROUND_MUTED)
        .rotate({ angle: 45 })
        .offset({ x: 5, y: 5 });
    }
    .width(20)
    .height(20);
  }

  @Builder
  private ChevronGlyph() {
    Stack() {
      Column()
        .width(1.4)
        .height(7)
        .backgroundColor(IosTheme.FOREGROUND_MUTED)
        .rotate({ angle: 45 })
        .offset({ x: -2, y: 1 });
      Column()
        .width(1.4)
        .height(7)
        .backgroundColor(IosTheme.FOREGROUND_MUTED)
        .rotate({ angle: -45 })
        .offset({ x: 2, y: 1 });
    }
    .width(12)
    .height(12);
  }

  @Builder
  private ChipFace(label: string, active: boolean, showChevron: boolean) {
    Row({ space: 5 }) {
      Text(label)
        .fontSize(13)
        .fontColor(active ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
        .fontWeight(active ? FontWeight.Medium : FontWeight.Normal)
        .maxLines(1);
      if (showChevron) {
        this.ChevronGlyph();
      }
    }
    .height(28)
    .padding({ left: 11, right: 11 })
    .borderRadius(14)
    .backgroundColor(active ? IosTheme.PRIMARY : IosTheme.CARD_BG)
    .border({ width: active ? 0 : 1, color: IosTheme.BORDER })
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private FilterChip() {
    Row({ space: 5 }) {
      Column({ space: 2.5 }) {
        Column()
          .width(13)
          .height(1.6)
          .backgroundColor(this.filterCount() > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED);
        Column()
          .width(10)
          .height(1.6)
          .backgroundColor(this.filterCount() > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED);
        Column()
          .width(6)
          .height(1.6)
          .backgroundColor(this.filterCount() > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED);
      }
      .alignItems(HorizontalAlign.Center);
      Text(this.filterCount() > 0 ? `Filters ${this.filterCount()}` : 'Filters')
        .fontSize(13)
        .fontColor(this.filterCount() > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
        .maxLines(1);
    }
    .height(28)
    .padding({ left: 10, right: 11 })
    .borderRadius(14)
    .backgroundColor(this.filterCount() > 0 ? IosTheme.PRIMARY : IosTheme.CARD_BG)
    .border({ width: this.filterCount() > 0 ? 0 : 1, color: IosTheme.BORDER })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.panelMode = 'filters';
    });
  }

  @Builder
  private StateChip() {
    Row() {
      this.ChipFace(this.stateLabel(), this.stateFilter !== 'open', true);
    }
    .onClick(() => {
      this.panelMode = 'state';
    });
  }

  @Builder
  private InvolvementChip() {
    Row() {
      this.ChipFace(this.involvementLabel(), this.involvementFilter !== 'all', true);
    }
    .onClick(() => {
      this.panelMode = 'involvement';
    });
  }

  @Builder
  private LabelsChip() {
    Row() {
      this.ChipFace(
        this.labelsFilter.length > 0 ? `Labels ${this.labelsFilter.length}` : 'Labels',
        this.labelsFilter.length > 0,
        true,
      );
    }
    .onClick(() => {
      this.panelMode = 'labels';
    });
  }

  @Builder
  private AuthorChip() {
    Row() {
      this.ChipFace(
        this.authorFilter === 'me'
          ? 'By you'
          : this.authorFilter.length > 0
            ? this.authorFilter
            : 'Author',
        this.authorFilter.length > 0,
        true,
      );
    }
    .onClick(() => {
      this.panelMode = 'author';
    });
  }

  @Builder
  private Header() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('Pull requests')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1);
        Blank();
        Row() {
          this.SearchGlyph();
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.searchVisible ? IosTheme.PRIMARY : IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.searchVisible = !this.searchVisible;
          if (!this.searchVisible && this.searchQuery.length > 0) {
            this.clearSearch();
          }
        });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.searchVisible) {
        Row({ space: 8 }) {
          TextInput({ placeholder: 'Search pull requests', text: this.searchQuery })
            .layoutWeight(1)
            .height(34)
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND)
            .placeholderColor(IosTheme.FOREGROUND_MUTED)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .borderRadius(10)
            .onChange((value: string) => {
              this.onSearchChange(value);
            });
          Text('Cancel')
            .fontSize(13)
            .fontColor(IosTheme.PRIMARY)
            .onClick(() => {
              this.clearSearch();
            });
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }

      Scroll() {
        Row({ space: 8 }) {
          this.FilterChip();
          if (this.environmentLabel.length > 0) {
            this.ChipFace(this.environmentLabel, false, false);
          }
          this.StateChip();
          this.InvolvementChip();
          if (this.labelFacets.length > 0) {
            this.LabelsChip();
          }
          if (this.authorFacets.length > 0) {
            this.AuthorChip();
          }
        }
        .padding({ left: 14, right: 14, top: 2, bottom: 2 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
      .height(30);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 4 });
  }

  @Builder
  private ErrorRow(error: PullRequestProjectErrorView, index: number) {
    Column({ space: 2 }) {
      Row({ space: 8 }) {
        Column()
          .width(1.4)
          .height(10)
          .backgroundColor(IosTheme.WARNING_FG)
          .rotate({ angle: 45 })
          .offset({ x: -3, y: 0 });
        Text(
          `${error.projectTitle.length > 0 ? error.projectTitle : error.projectId}: ${error.message}`,
        )
          .fontSize(12)
          .fontColor(IosTheme.WARNING_FG)
          .layoutWeight(1)
          .maxLines(this.expandedErrorIndex === index ? 8 : 1)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
        this.ChevronGlyph();
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 8, bottom: 8 })
    .onClick(() => {
      this.expandedErrorIndex = this.expandedErrorIndex === index ? -1 : index;
    });
  }

  @Builder
  private StateGlyph(entry: PullRequestEntryView) {
    Stack() {
      Column()
        .width(1.6)
        .height(9)
        .backgroundColor(this.stateColor(entry))
        .offset({ x: -5, y: 1 });
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.stateColor(entry))
        .offset({ x: -5, y: -6 });
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.stateColor(entry))
        .offset({ x: -5, y: 6 });
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.stateColor(entry))
        .offset({ x: 5, y: -6 });
      Column()
        .width(1.6)
        .height(7)
        .backgroundColor(this.stateColor(entry))
        .rotate({ angle: -45 })
        .offset({ x: 2, y: 2 });
      if (entry.state === 'closed') {
        Column()
          .width(12)
          .height(1.6)
          .backgroundColor(IosTheme.DANGER_FG)
          .rotate({ angle: 45 })
          .offset({ x: 0, y: 6 });
        Column()
          .width(12)
          .height(1.6)
          .backgroundColor(IosTheme.DANGER_FG)
          .rotate({ angle: -45 })
          .offset({ x: 0, y: 6 });
      }
    }
    .width(20)
    .height(20);
  }

  @Builder
  private Avatar(entry: PullRequestEntryView) {
    Column() {
      Text(
        entry.author !== null && entry.author.login.length > 0
          ? entry.author.login.substring(0, 1).toUpperCase()
          : '?',
      )
        .fontSize(9)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .fontWeight(FontWeight.Bold);
    }
    .width(16)
    .height(16)
    .borderRadius(8)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private CheckGlyph(state: string) {
    Stack() {
      Column()
        .width(13)
        .height(13)
        .borderRadius(6.5)
        .border({
          width: 1.4,
          color: state === 'passing'
            ? IosTheme.EMERALD
            : state === 'failing'
              ? IosTheme.DANGER_FG
              : IosTheme.WARNING_FG,
        });
      if (state === 'passing') {
        Column()
          .width(5)
          .height(1.4)
          .backgroundColor(IosTheme.EMERALD)
          .rotate({ angle: 45 })
          .offset({ x: -1.5, y: 1 });
        Column()
          .width(8)
          .height(1.4)
          .backgroundColor(IosTheme.EMERALD)
          .rotate({ angle: -45 })
          .offset({ x: 1.5, y: 0 });
      } else if (state === 'failing') {
        Column()
          .width(7)
          .height(1.4)
          .backgroundColor(IosTheme.DANGER_FG)
          .rotate({ angle: 45 });
        Column()
          .width(7)
          .height(1.4)
          .backgroundColor(IosTheme.DANGER_FG)
          .rotate({ angle: -45 });
      } else {
        Column()
          .width(1.4)
          .height(4)
          .backgroundColor(IosTheme.WARNING_FG)
          .offset({ x: 0, y: -1.5 });
        Column()
          .width(1.4)
          .height(1.4)
          .backgroundColor(IosTheme.WARNING_FG)
          .offset({ x: 0, y: 2.5 });
      }
    }
    .width(15)
    .height(15);
  }

  @Builder
  private ReviewGlyph(decision: string, viewerRequested: boolean) {
    Stack() {
      Column()
        .width(12)
        .height(12)
        .borderRadius(6)
        .border({
          width: 1.4,
          color: decision === 'approved'
            ? IosTheme.EMERALD
            : decision === 'changes-requested'
              ? IosTheme.DANGER_FG
              : IosTheme.WARNING_FG,
        });
      if (decision === 'approved') {
        Column()
          .width(4)
          .height(1.4)
          .backgroundColor(IosTheme.EMERALD)
          .rotate({ angle: 45 })
          .offset({ x: -1, y: 1 });
        Column()
          .width(6)
          .height(1.4)
          .backgroundColor(IosTheme.EMERALD)
          .rotate({ angle: -45 })
          .offset({ x: 1, y: 0 });
      } else if (decision === 'changes-requested') {
        Column()
          .width(6)
          .height(1.4)
          .backgroundColor(IosTheme.DANGER_FG)
          .rotate({ angle: 45 });
        Column()
          .width(6)
          .height(1.4)
          .backgroundColor(IosTheme.DANGER_FG)
          .rotate({ angle: -45 });
      } else {
        Column()
          .width(2)
          .height(2)
          .borderRadius(1)
          .backgroundColor(viewerRequested ? IosTheme.WARNING_FG : IosTheme.FOREGROUND_MUTED);
      }
    }
    .width(14)
    .height(14);
  }

  @Builder
  private LockGlyph() {
    Stack() {
      Column()
        .width(8)
        .height(4)
        .borderRadius(0)
        .border({ width: 1.2, color: IosTheme.FOREGROUND_TERTIARY })
        .offset({ x: 0, y: -3 });
      Column()
        .width(9)
        .height(6)
        .borderRadius(1)
        .backgroundColor(IosTheme.FOREGROUND_TERTIARY)
        .offset({ x: 0, y: 2 });
    }
    .width(12)
    .height(12);
  }

  @Builder
  private DiffStats(entry: PullRequestEntryView) {
    Row({ space: 5 }) {
      if (entry.additions > 0) {
        Text(`+${this.formatDiffNumber(entry.additions)}`)
          .fontSize(11)
          .fontColor(IosTheme.EMERALD)
          .fontWeight(FontWeight.Medium);
      }
      if (entry.deletions > 0) {
        Text(`−${this.formatDiffNumber(entry.deletions)}`)
          .fontSize(11)
          .fontColor(IosTheme.DANGER_FG)
          .fontWeight(FontWeight.Medium);
      }
    }
    .alignItems(VerticalAlign.Center);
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
        .fontSize(10)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(1);
    }
    .height(18)
    .padding({ left: 5, right: 6 })
    .borderRadius(5)
    .backgroundColor(this.labelBackground(label.color))
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private PullRequestRow(entry: PullRequestEntryView) {
    Row({ space: 10 }) {
      this.StateGlyph(entry);
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          this.Avatar(entry);
          Text(`${entry.repository.toLowerCase()} #${entry.number}`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          if (entry.visibility === 'private') {
            this.LockGlyph();
          }
          if (entry.stackSize > 1) {
            Text(`${entry.stackPosition}/${entry.stackSize}`)
              .fontSize(10)
              .fontColor(IosTheme.FOREGROUND_TERTIARY);
          }
          Blank();
          Text(formatRelativeTimeLabel(entry.updatedAt))
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_TERTIARY);
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);

        Text(entry.title)
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');

        Row({ space: 6 }) {
          Row({ space: 4 }) {
            ForEach(entry.labels.slice(0, 2), (label: PullRequestLabelView) => {
              this.LabelChip(label);
            }, (label: PullRequestLabelView) => label.name);
            if (entry.labels.length > 2) {
              Text(`+${entry.labels.length - 2}`)
                .fontSize(10)
                .fontColor(IosTheme.FOREGROUND_TERTIARY);
            }
          }
          .alignItems(VerticalAlign.Center);
          Blank();
          if (entry.checksState.length > 0) {
            this.CheckGlyph(entry.checksState);
          }
          if (entry.reviewDecision.length > 0 || entry.viewerReviewRequested) {
            this.ReviewGlyph(entry.reviewDecision, entry.viewerReviewRequested);
          }
          if (entry.additions > 0 || entry.deletions > 0) {
            this.DiffStats(entry);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center);
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Top)
    .border({ width: { bottom: 1 }, color: IosTheme.BORDER_SUBTLE })
    .onClick(() => {
      this.selectedEntry = entry;
    });
  }

  @Builder
  private PanelCheckRow(row: PullRequestPanelRow) {
    Row({ space: 8 }) {
      Text(row.label)
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND)
        .layoutWeight(1)
        .maxLines(1);
      if (row.selected) {
        Text('✓')
          .fontSize(15)
          .fontColor(IosTheme.PRIMARY)
          .fontWeight(FontWeight.Bold);
      }
    }
    .width('100%')
    .height(40)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onPanelRowSelect(row.action);
    });
  }

  private onPanelRowSelect(action: string): void {
    if (action === 'reset') {
      this.resetFilters();
      return;
    }
    const parts: string[] = action.split(':');
    const key: string = parts[0];
    const value: string = parts.length > 1 ? parts[1] : '';
    if (key === 'state') {
      this.selectStateFilter(value as PullRequestListState);
      return;
    }
    if (key === 'involvement') {
      this.selectInvolvementFilter(value as PullRequestInvolvement);
      return;
    }
    if (key === 'sort') {
      this.selectSortFilter(value as PullRequestSort);
      return;
    }
    if (key === 'draft') {
      this.selectDraftFilter(value);
      return;
    }
    if (key === 'review') {
      this.selectReviewFilter(value);
      return;
    }
    if (key === 'checks') {
      this.selectChecksFilter(value);
      return;
    }
    if (key === 'author') {
      this.selectAuthorFilter(value);
      return;
    }
    if (key === 'label') {
      this.toggleLabelFilter(value);
      return;
    }
    if (key === 'project') {
      this.projectFilterId = value;
      this.panelMode = '';
      this.reload();
    }
  }

  private panelTitle(): string {
    if (this.panelMode === 'filters') {
      return 'Filters';
    }
    if (this.panelMode === 'state') {
      return 'Filter by state';
    }
    if (this.panelMode === 'involvement') {
      return 'Filter by involvement';
    }
    if (this.panelMode === 'labels') {
      return 'Filter by label';
    }
    if (this.panelMode === 'author') {
      return 'Filter by author';
    }
    if (this.panelMode === 'project') {
      return 'Filter by project';
    }
    return '';
  }

  private panelRows(): PullRequestPanelRow[] {
    const rows: PullRequestPanelRow[] = [];
    if (this.panelMode === 'state') {
      for (let i: number = 0; i < STATE_ROWS.length; i++) {
        const value: PullRequestListState = STATE_ROWS[i];
        const label: string =
          value === 'all' ? 'All states' : value === 'open' ? 'Open' : value === 'closed' ? 'Closed' : 'Merged';
        rows.push({ label: label, selected: this.stateFilter === value, action: `state:${value}` });
      }
      return rows;
    }
    if (this.panelMode === 'involvement') {
      for (let i: number = 0; i < INVOLVEMENT_ROWS.length; i++) {
        const value: PullRequestInvolvement = INVOLVEMENT_ROWS[i];
        const label: string =
          value === 'all' ? 'All PRs' : value === 'reviewing' ? 'Your review' : 'By you';
        rows.push({
          label: label,
          selected: this.involvementFilter === value,
          action: `involvement:${value}`,
        });
      }
      return rows;
    }
    if (this.panelMode === 'filters') {
      rows.push({ label: 'All drafts', selected: this.draftFilter === '', action: 'draft:' });
      rows.push({ label: 'Drafts only', selected: this.draftFilter === 'only', action: 'draft:only' });
      rows.push({ label: 'Hide drafts', selected: this.draftFilter === 'hide', action: 'draft:hide' });
      rows.push({ label: 'All reviews', selected: this.reviewFilter === '', action: 'review:' });
      rows.push({
        label: 'Approved',
        selected: this.reviewFilter === 'approved',
        action: 'review:approved',
      });
      rows.push({
        label: 'Changes requested',
        selected: this.reviewFilter === 'changes-requested',
        action: 'review:changes-requested',
      });
      rows.push({
        label: 'Review required',
        selected: this.reviewFilter === 'review-required',
        action: 'review:review-required',
      });
      rows.push({ label: 'No reviews', selected: this.reviewFilter === 'none', action: 'review:none' });
      rows.push({ label: 'All checks', selected: this.checksFilter === '', action: 'checks:' });
      rows.push({
        label: 'Passing checks',
        selected: this.checksFilter === 'passing',
        action: 'checks:passing',
      });
      rows.push({
        label: 'Failing checks',
        selected: this.checksFilter === 'failing',
        action: 'checks:failing',
      });
      for (let i: number = 0; i < SORT_ROWS.length; i++) {
        const value: PullRequestSort = SORT_ROWS[i];
        const label: string =
          value === 'updated'
            ? 'Recently updated'
            : value === 'created'
              ? 'Newest created'
              : 'Oldest updated';
        rows.push({ label: label, selected: this.sortFilter === value, action: `sort:${value}` });
      }
      for (let i: number = 0; i < this.projects.length; i++) {
        const project: PullRequestProjectOption = this.projects[i];
        rows.push({
          label: project.title.length > 0 ? project.title : project.id,
          selected: this.projectFilterId === project.id,
          action: `project:${project.id}`,
        });
      }
      rows.push({ label: 'Reset filters', selected: false, action: 'reset' });
      return rows;
    }
    if (this.panelMode === 'labels') {
      for (let i: number = 0; i < this.labelFacets.length; i++) {
        const label: PullRequestLabelView = this.labelFacets[i];
        rows.push({
          label: label.name,
          selected: this.isLabelSelected(label.name),
          action: `label:${label.name}`,
        });
      }
      rows.push({ label: 'Reset labels', selected: false, action: 'reset' });
      return rows;
    }
    if (this.panelMode === 'author') {
      rows.push({ label: 'All authors', selected: this.authorFilter === '', action: 'author:' });
      if (this.viewerLogin.length > 0) {
        rows.push({ label: 'By you', selected: this.authorFilter === 'me', action: 'author:me' });
      }
      for (let i: number = 0; i < this.authorFacets.length; i++) {
        const author: string = this.authorFacets[i];
        rows.push({
          label: author,
          selected: this.authorFilter === author,
          action: `author:${author}`,
        });
      }
      return rows;
    }
    if (this.panelMode === 'project') {
      rows.push({ label: 'All projects', selected: this.projectFilterId === '', action: 'project:' });
      for (let i: number = 0; i < this.projects.length; i++) {
        const project: PullRequestProjectOption = this.projects[i];
        rows.push({
          label: project.title.length > 0 ? project.title : project.id,
          selected: this.projectFilterId === project.id,
          action: `project:${project.id}`,
        });
      }
      return rows;
    }
    return rows;
  }

  @Builder
  private FilterPanel() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.panelMode = '';
        });
      Column({ space: 0 }) {
        Row({ space: 8 }) {
          Text(this.panelTitle())
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .layoutWeight(1);
          Text('Close')
            .fontSize(14)
            .fontColor(IosTheme.PRIMARY)
            .onClick(() => {
              this.panelMode = '';
            });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })
        .alignItems(VerticalAlign.Center);
        Divider()
          .strokeWidth(1)
          .color(IosTheme.BORDER);
        Scroll() {
          Column({ space: 0 }) {
            ForEach(
              this.panelRows(),
              (row: PullRequestPanelRow) => {
                this.PanelCheckRow(row);
              },
              (row: PullRequestPanelRow) => `${row.action}:${row.selected}`,
            );
          }
          .width('100%');
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .width('100%');
      }
      .width('100%')
      .height('60%')
      .borderRadius({ topLeft: 16, topRight: 16 })
      .backgroundColor(IosTheme.SCREEN_BG)
      .clip(true);
    }
    .width('100%')
    .height('100%');
  }

  @Builder
  private EmptyState() {
    Column({ space: 8 }) {
      if (this.loading) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Loading pull requests')
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      } else if (this.errorMessage.length > 0) {
        Text("Couldn't load pull requests")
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
      } else if (!this.connected) {
        Text('Environment offline')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Text('Reconnect to load pull requests.')
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center);
      } else {
        Text(this.hasActiveFilters() ? 'No matching pull requests' : 'No pull requests')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Text(
          this.hasActiveFilters()
            ? 'No pull requests match the current filters.'
            : 'Pull requests from the selected repository appear here.',
        )
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center);
        if (this.hasActiveFilters()) {
          Button('Reset filters')
            .height(32)
            .fontSize(13)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .fontColor(IosTheme.FOREGROUND)
            .onClick(() => {
              this.resetFilters();
            });
        }
      }
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 48, bottom: 48 })
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private Footer() {
    if (this.loadingMore) {
      Row() {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .padding(12)
      .justifyContent(FlexAlign.Center);
    } else if (this.loadMoreError.length > 0) {
      Row({ space: 8 }) {
        Text(this.loadMoreError)
          .fontSize(11)
          .fontColor(IosTheme.DANGER_FG)
          .maxLines(2)
          .layoutWeight(1);
        Button('Retry')
          .height(28)
          .fontSize(12)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.loadMore();
          });
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center);
    } else if (this.hasMore) {
      Row() {
        Button('Load more')
          .height(32)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.loadMore();
          });
      }
      .width('100%')
      .padding(10)
      .justifyContent(FlexAlign.Center);
    }
  }

  build() {
    Stack() {
      if (this.selectedEntry !== null) {
        // The key recreates the screen when another pull request is opened, so it reloads.
        ForEach([this.selectedEntryKey()], (_key: string) => {
          PullRequestDetailView({
            store: this.store,
            entry: this.selectedEntry,
            onBack: (): void => {
              this.selectedEntry = null;
            },
            onOpenInBrowser: (entry: PullRequestEntryView): void => {
              this.onOpenPullRequest(entry);
            },
            onChanged: (): void => {
              this.reload();
            },
            registerBackHandler: (handler: (() => boolean) | null): void => {
              // A closing detail only clears the layer while no detail is replacing it.
              if (handler !== null || this.selectedEntry === null) {
                this.detailBackHandler = handler;
              }
            },
          });
        }, (key: string): string => key);
      } else {
        Column() {
          this.Header();
          Divider()
            .strokeWidth(1)
            .color(IosTheme.BORDER);
          if (this.projectErrors.length > 0 && this.entries.length > 0) {
            Column({ space: 0 }) {
              ForEach(
                this.projectErrors,
                (error: PullRequestProjectErrorView, index: number) => {
                  this.ErrorRow(error, index);
                },
                (error: PullRequestProjectErrorView) => `${error.projectId}:${error.message}`,
              );
            }
            .width('100%')
            .backgroundColor(IosTheme.WARNING_BG);
          }
          if (this.entries.length === 0) {
            this.EmptyState();
          } else {
            Refresh({ refreshing: $$this.refreshing }) {
              List({ space: 0 }) {
                ForEach(
                  this.entries,
                  (entry: PullRequestEntryView) => {
                    ListItem() {
                      this.PullRequestRow(entry);
                    }
                  },
                  (entry: PullRequestEntryView) =>
                    `${entry.host}:${entry.repository}:${entry.number}:${entry.updatedAt}`,
                );
                ListItem() {
                  this.Footer();
                }
              }
              .width('100%')
              .height('100%')
              .scrollBar(BarState.Off)
              .onReachEnd(() => {
                this.loadMore();
              });
            }
            .layoutWeight(1)
            .width('100%')
            .onRefreshing(() => {
              this.refresh();
            });
          }
        }
        .width('100%')
        .height('100%')
        .backgroundColor(IosTheme.SCREEN_BG);
      }

      if (this.panelMode.length > 0) {
        this.FilterPanel();
      }
    }
    .width('100%')
    .height('100%');
  }
}