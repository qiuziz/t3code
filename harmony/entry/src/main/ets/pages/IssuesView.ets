import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { IssueSavedView, issueSavedViewsKey, appendIssueSavedView, readIssueSavedViews } from '../model/IssueSavedViews';
import { issueEditPayload, sameIssueEditRef } from '../model/IssueTextEdit';
import { IosTheme } from './components/IosTheme';
import { formatRelativeTimeLabel } from './components/ThreadListModel';
import { formatErrorMessage } from '../model/ViewModels';
import {
  IssueCommentView,
  IssueDetailData,
  IssueEntryView,
  IssueInvolvementFilter,
  IssueLabelView,
  IssueListControls,
  IssueListStateFilter,
  IssueProjectErrorView,
  IssueStateView,
  IssuesStore,
  issueLabelHex,
} from '../state/IssuesStore';

/**
 * Native Issues list & detail view for HarmonyOS (GitHub / Linear / Jira via server issues.* RPC).
 */
@Component
export struct IssuesView {
  store: IssuesStore | null = null;
  @Prop @Watch('onReloadKeyChanged') reloadKey: string = '';
  @Prop connected: boolean = true;
  @Prop desktopLabel: string = '';
  @StorageLink('t3AppForeground') foreground: boolean = true;
  @Prop @Watch('onIssueEnvironmentChanged') environmentId: string = '';
  onOpenExternalUrl: (url: string) => void = (_url: string): void => {};
  onStartThreadFromIssue: (entry: IssueEntryView) => void = (_entry: IssueEntryView): void => {};
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State stateFilter: IssueListStateFilter = 'open';
  @State involvementFilter: IssueInvolvementFilter = 'all';
  @State searchQuery: string = '';
  @State searchVisible: boolean = false;
  @State issueViewsVisible: boolean = false;
  @State issueViewName: string = '';
  @State issueViewFeedback: string = '';
  @State issueViews: IssueSavedView[] = [];
  @State entries: IssueEntryView[] = [];
  @State projectErrors: IssueProjectErrorView[] = [];
  @State loading: boolean = false;
  @State refreshing: boolean = false;
  @State errorMessage: string = '';

  // Detail state
  @State selectedEntry: IssueEntryView | null = null;
  @State detail: IssueDetailData | null = null;
  @State detailLoading: boolean = false;
  @State detailError: string = '';
  @State editRefConfirmed: boolean = false;
  @State commentDraft: string = '';
  @State submittingComment: boolean = false;
  @State changingState: boolean = false;
  @State actionFeedback: string = '';

  @State editField: string = '';
  @State editText: string = '';
  @State editOriginal: string = '';
  @State editReview: boolean = false;
  @State editBusy: boolean = false;
  @State editInfo: string = '';
  private mounted: boolean = false;
  private issueSelection: number = 0;
  private editGeneration: number = 0;
  private searchTimer: number = -1;
  private storeChangeHandler: () => void = (): void => {};

  aboutToAppear(): void {
    this.mounted = true;
    const store: IssuesStore | null = this.store;
    if (store !== null) {
      this.storeChangeHandler = (): void => {
        this.syncFromStore();
      };
      store.onChange(this.storeChangeHandler);
    }
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.onIssueEnvironmentChanged();
    this.syncFromStore();
    this.reload();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.resetIssueEditor();
    this.issueSelection += 1;
    this.registerBackHandler(null);
    const store: IssuesStore | null = this.store;
    if (store !== null) {
      store.removeChangeHandler(this.storeChangeHandler);
    }
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  private handleInnerBack(): boolean {
    if (this.editField.length > 0) {
      if (this.editReview && !this.editBusy) this.editReview = false;
      else this.resetIssueEditor();
      return true;
    }
    if (this.selectedEntry !== null) {
      this.closeDetail();
      return true;
    }
    if (this.issueViewsVisible) {
      this.issueViewsVisible = false;
      return true;
    }
    if (this.searchVisible) {
      this.searchVisible = false;
      if (this.searchQuery.length > 0) {
        this.searchQuery = '';
        this.reload();
      }
      return true;
    }
    return false;
  }

  private issueViewPrefs(): preferences.Preferences | null {
    try {
      const host: common.Context | undefined = this.getUIContext().getHostContext();
      return host === undefined ? null : preferences.getPreferencesSync(host, { name: 't3.issue-views' });
    } catch (_caught) {
      return null;
    }
  }

  private onIssueEnvironmentChanged(): void {
    this.closeDetail();
    this.issueViews = [];
    this.issueViewsVisible = false;
    this.issueViewName = '';
    this.issueViewFeedback = '';
    const key: string = issueSavedViewsKey(this.environmentId);
    const store: preferences.Preferences | null = this.issueViewPrefs();
    if (key.length === 0 || store === null) {
      return;
    }
    try {
      const raw: preferences.ValueType = store.getSync(key, '[]');
      this.issueViews = typeof raw === 'string' ? readIssueSavedViews(raw) : [];
    } catch (_caught) {
      this.issueViews = [];
    }
  }

  private persistIssueViews(next: IssueSavedView[]): void {
    const key: string = issueSavedViewsKey(this.environmentId);
    const store: preferences.Preferences | null = this.issueViewPrefs();
    if (key.length === 0 || store === null) {
      this.issueViewFeedback = 'Could not save views locally for this environment.';
      return;
    }
    try {
      store.putSync(key, JSON.stringify(next));
      store.flushSync();
      this.issueViews = next;
      this.issueViewName = '';
      this.issueViewFeedback = '';
    } catch (_caught) {
      this.issueViewFeedback = 'Could not save views locally for this environment.';
    }
  }

  private saveCurrentIssueView(): void {
    const draft: IssueSavedView = {
      name: this.issueViewName, query: this.searchQuery,
      state: this.stateFilter, involvement: this.involvementFilter,
    };
    const rows: IssueSavedView[] | null = appendIssueSavedView(this.issueViews, draft);
    if (rows === null) {
      this.issueViewFeedback = 'Choose a unique name and filters, or remove an existing saved view.';
      return;
    }
    this.persistIssueViews(rows);
  }

  private applyIssueView(saved: IssueSavedView): void {
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
    this.searchQuery = saved.query;
    this.searchVisible = saved.query.length > 0;
    this.stateFilter = saved.state;
    this.involvementFilter = saved.involvement;
    this.issueViewsVisible = false;
    this.reload();
  }

  private onReloadKeyChanged(): void {
    this.reload();
  }

  private controls(): IssueListControls {
    return {
      state: this.stateFilter,
      involvement: this.involvementFilter,
      projectId: '',
      query: this.searchQuery,
    };
  }

  private reload(isRefresh: boolean = false): void {
    const store: IssuesStore | null = this.store;
    if (store === null) {
      this.refreshing = false;
      return;
    }
    void store.load(this.controls(), isRefresh);
  }

  private syncFromStore(): void {
    const store: IssuesStore | null = this.store;
    if (store === null) {
      this.entries = [];
      return;
    }
    this.entries = store.entriesView();
    this.projectErrors = store.errorsView();
    this.loading = store.isLoading();
    this.refreshing = store.isRefreshing();
    this.errorMessage = store.getError();
  }

  private onSearchChange(value: string): void {
    this.searchQuery = value;
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
    }
    this.searchTimer = setTimeout(() => {
      this.searchTimer = -1;
      this.reload();
    }, 280);
  }

  private async openDetail(entry: IssueEntryView, refresh: boolean = false): Promise<void> {
    const selection: number = ++this.issueSelection;
    const environment: string = this.environmentId;
    const reload: string = this.reloadKey;
    this.resetIssueEditor();
    this.selectedEntry = entry;
    this.detail = null;
    this.editRefConfirmed = false;
    this.detailLoading = true;
    this.detailError = '';
    this.actionFeedback = '';
    const store: IssuesStore | null = this.store;
    if (store === null) {
      this.detailLoading = false;
      this.detailError = 'Not connected.';
      return;
    }
    const current = (): boolean => this.mounted && this.issueSelection === selection &&
      this.environmentId === environment && this.reloadKey === reload && this.store === store;
    try {
      const loaded: IssueDetailData = await store.loadDetail(entry, refresh);
      if (current() && loaded.entry.key === entry.key && loaded.entry.scope === entry.scope) {
        this.editRefConfirmed = sameIssueEditRef(loaded.entry, entry);
        this.detail = loaded;
        this.selectedEntry = loaded.entry;
      } else if (current()) {
        this.detailError = 'The selected issue was not confirmed by this Desktop.';
      }
    } catch (caught) {
      if (current()) this.detailError = formatErrorMessage(caught as Object);
    } finally {
      if (current()) this.detailLoading = false;
    }
  }

  private closeDetail(): void {
    this.issueSelection += 1;
    this.resetIssueEditor();
    this.selectedEntry = null;
    this.detail = null;
    this.editRefConfirmed = false;
    this.detailError = '';
    this.detailLoading = false;
    this.commentDraft = '';
    this.actionFeedback = '';
  }

  private resetIssueEditor(): void {
    this.editGeneration += 1;
    this.editField = '';
    this.editText = '';
    this.editOriginal = '';
    this.editReview = false;
    this.editBusy = false;
    this.editInfo = '';
  }

  private canEditIssueText(): boolean {
    const detail: IssueDetailData | null = this.detail;
    const entry: IssueEntryView | null = this.selectedEntry;
    return this.foreground && this.editRefConfirmed && this.connected && this.environmentId.length > 0 && this.store !== null && !this.detailLoading &&
      !this.changingState && !this.submittingComment && detail !== null && entry !== null &&
      detail.writable && detail.editCapability && detail.viewerPermissions.edit && sameIssueEditRef(entry, detail.entry);
  }

  private startIssueEditor(field: string): void {
    const detail: IssueDetailData | null = this.detail;
    if (detail === null || !this.canEditIssueText() || (field !== 'title' && field !== 'body')) return;
    this.resetIssueEditor();
    this.editField = field;
    this.editOriginal = field === 'title' ? detail.entry.title : detail.body;
    this.editText = this.editOriginal;
  }

  private issueEditValid(): boolean {
    const entry: IssueEntryView | null = this.selectedEntry;
    return entry !== null && this.canEditIssueText() && !this.editBusy &&
      issueEditPayload(entry, this.editField, this.editOriginal, this.editText) !== null;
  }

  private async confirmIssueEdit(): Promise<void> {
    const store: IssuesStore | null = this.store;
    const entry: IssueEntryView | null = this.selectedEntry;
    if (store === null || entry === null || !this.editReview || !this.issueEditValid()) return;
    const region: string = this.environmentId;
    const routeKey: string = this.reloadKey;
    const selection: number = this.issueSelection;
    const editor: number = this.editGeneration;
    const field: string = this.editField;
    const original: string = this.editOriginal;
    const proposed: string = this.editText;
    this.editBusy = true;
    this.editInfo = '';
    const current = (): boolean => this.mounted && this.foreground && this.connected && this.store === store &&
      region === this.environmentId && routeKey === this.reloadKey && selection === this.issueSelection &&
      editor === this.editGeneration && this.editReview && this.editField === field && this.editText === proposed &&
      this.selectedEntry !== null && sameIssueEditRef(this.selectedEntry, entry);
    try {
      const updated: boolean = await store.editIssueText(entry, field, original, proposed, current);
      if (!current()) return;
      if (!updated) {
        this.editInfo = 'No update was sent. Check permissions or reopen the issue to review its latest text.';
        return;
      }
      this.resetIssueEditor();
      const refreshSelection: number = this.issueSelection + 1;
      await this.openDetail(entry, true);
      if (this.mounted && this.connected && this.store === store && this.environmentId === region &&
        this.reloadKey === routeKey && this.issueSelection === refreshSelection) {
        if (this.detailError.length === 0) this.actionFeedback = 'Issue updated.';
        this.reload(true);
      }
    } catch (_caught) {
      if (current()) this.editInfo = 'The Desktop did not confirm the update. Reopen the issue before retrying.';
    } finally {
      if (editor === this.editGeneration && this.mounted) this.editBusy = false;
    }
  }

  private async submitComment(): Promise<void> {
    const store: IssuesStore | null = this.store;
    const entry: IssueEntryView | null = this.selectedEntry;
    const body: string = this.commentDraft.trim();
    if (store === null || entry === null || body.length === 0 || this.submittingComment) {
      return;
    }
    this.submittingComment = true;
    this.actionFeedback = '';
    try {
      await store.postComment(entry, body);
      this.commentDraft = '';
      this.actionFeedback = 'Comment posted.';
      await this.openDetail(entry, true);
    } catch (caught) {
      this.actionFeedback = formatErrorMessage(caught as Object);
    } finally {
      this.submittingComment = false;
    }
  }

  private async transitionState(stateName: string): Promise<void> {
    const store: IssuesStore | null = this.store;
    const entry: IssueEntryView | null = this.selectedEntry;
    if (store === null || entry === null || this.changingState) {
      return;
    }
    this.changingState = true;
    this.actionFeedback = '';
    try {
      await store.setState(entry, stateName);
      this.actionFeedback = `State updated to ${stateName}.`;
      await this.openDetail(entry, true);
      this.reload(true);
    } catch (caught) {
      this.actionFeedback = formatErrorMessage(caught as Object);
    } finally {
      this.changingState = false;
    }
  }

  private stateBadgeColor(category: string): string {
    if (category === 'closed') {
      return IosTheme.INDIGO;
    }
    return IosTheme.EMERALD;
  }

  @Builder
  private FilterPill(label: string, active: boolean, onTap: () => void) {
    Text(label)
      .fontSize(13)
      .fontWeight(active ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(active ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND)
      .padding({ left: 11, right: 11, top: 5, bottom: 5 })
      .borderRadius(14)
      .backgroundColor(active ? IosTheme.PRIMARY : IosTheme.CARD_BG)
      .border({ width: active ? 0 : 1, color: IosTheme.BORDER })
      .onClick(() => {
        onTap();
      });
  }

  @Builder
  private LabelChip(label: IssueLabelView) {
    Text(label.name)
      .fontSize(10)
      .fontColor(issueLabelHex(label.color).length > 0 ? issueLabelHex(label.color) : IosTheme.FOREGROUND_MUTED)
      .padding({ left: 6, right: 6, top: 2, bottom: 2 })
      .borderRadius(5)
      .backgroundColor(
        issueLabelHex(label.color).length > 0
          ? `#20${issueLabelHex(label.color).substring(1)}`
          : IosTheme.SUBTLE_BG,
      )
      .maxLines(1);
  }

  @Builder
  private IssueViewsPanel() {
    Column({ space: 6 }) {
      ForEach(this.issueViews, (saved: IssueSavedView) => {
        Row({ space: 6 }) {
          Button(saved.name)
            .layoutWeight(1)
            .onClick((): void => { this.applyIssueView(saved); });
          Button('Remove')
            .accessibilityText('Remove saved view ' + saved.name)
            .onClick((): void => {
              this.persistIssueViews(this.issueViews.filter((item: IssueSavedView): boolean => item.name !== saved.name));
            });
        }
        .width('100%');
      }, (saved: IssueSavedView): string => saved.name);
      TextInput({ text: this.issueViewName, placeholder: 'Name for these filters' })
        .maxLength(40)
        .onChange((value: string): void => { this.issueViewName = value; });
      Button('Save current filters')
        .enabled(this.issueViewName.trim().length > 0)
        .onClick((): void => { this.saveCurrentIssueView(); });
      if (this.issueViewFeedback.length > 0) {
        Text(this.issueViewFeedback).fontColor(IosTheme.FOREGROUND_MUTED).fontSize(12);
      }
    }
    .padding({ top: 6, bottom: 6 })
    .width('100%');
  }

  @Builder
  private ListHeader() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('Issues')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND);
        Blank();
        if (this.connected && this.environmentId.length > 0) {
          Button(this.issueViewsVisible ? 'Close views' : 'Saved views')
            .fontSize(12)
            .onClick((): void => { this.issueViewsVisible = !this.issueViewsVisible; });
        }
        Text(this.searchVisible ? 'Done' : 'Search')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.PRIMARY)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .borderRadius(12)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .onClick(() => {
            this.searchVisible = !this.searchVisible;
            if (!this.searchVisible && this.searchQuery.length > 0) {
              this.searchQuery = '';
              this.reload();
            }
          });
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.issueViewsVisible) {
        this.IssueViewsPanel();
      }
      if (this.searchVisible) {
        TextInput({ placeholder: 'Search issues…', text: this.searchQuery })
          .width('100%')
          .height(34)
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .borderRadius(10)
          .onChange((value: string) => {
            this.onSearchChange(value);
          });
      }

      Scroll() {
        Row({ space: 6 }) {
          this.FilterPill('Open', this.stateFilter === 'open', (): void => {
            this.stateFilter = 'open';
            this.reload();
          });
          this.FilterPill('Closed', this.stateFilter === 'closed', (): void => {
            this.stateFilter = 'closed';
            this.reload();
          });
          this.FilterPill('All', this.stateFilter === 'all', (): void => {
            this.stateFilter = 'all';
            this.reload();
          });
          this.FilterPill('Assigned', this.involvementFilter === 'assigned', (): void => {
            this.involvementFilter = this.involvementFilter === 'assigned' ? 'all' : 'assigned';
            this.reload();
          });
          this.FilterPill('Authored', this.involvementFilter === 'authored', (): void => {
            this.involvementFilter = this.involvementFilter === 'authored' ? 'all' : 'authored';
            this.reload();
          });
        }
        .padding({ top: 2, bottom: 2 });
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%');
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 8, bottom: 6 });
  }

  @Builder
  private IssueRow(entry: IssueEntryView) {
    Row({ space: 10 }) {
      Column()
        .width(10)
        .height(10)
        .borderRadius(5)
        .backgroundColor(this.stateBadgeColor(entry.state.category))
        .margin({ top: 5 });
      Column({ space: 4 }) {
        Row({ space: 6 }) {
          Text(`${entry.scope.length > 0 ? entry.scope : entry.projectTitle} ${entry.displayKey}`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Text(formatRelativeTimeLabel(entry.updatedAt))
            .fontSize(11)
            .fontColor(IosTheme.FOREGROUND_TERTIARY);
        }
        .width('100%');

        Text(entry.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');

        Row({ space: 6 }) {
          if (entry.state.name.length > 0) {
            Text(entry.state.name)
              .fontSize(10)
              .fontColor(this.stateBadgeColor(entry.state.category))
              .padding({ left: 6, right: 6, top: 2, bottom: 2 })
              .borderRadius(5)
              .backgroundColor(IosTheme.SUBTLE_BG);
          }
          ForEach(entry.labels.slice(0, 3), (label: IssueLabelView) => {
            this.LabelChip(label);
          }, (label: IssueLabelView): string => label.name);
          Blank();
          if (entry.commentCount > 0) {
            Text(`${entry.commentCount} comments`)
              .fontSize(11)
              .fontColor(IosTheme.FOREGROUND_TERTIARY);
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
      void this.openDetail(entry);
    });
  }

  @Builder
  private DetailView(entry: IssueEntryView) {
    Column() {
      Row({ space: 10 }) {
        Text('← Back')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.PRIMARY)
          .padding({ left: 6, right: 6, top: 6, bottom: 6 })
          .onClick(() => {
            this.closeDetail();
          });
        Text(entry.displayKey)
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1)
          .maxLines(1);
        if (entry.url.length > 0) {
          Text('Open')
            .fontSize(13)
            .fontColor(IosTheme.PRIMARY)
            .padding({ left: 8, right: 8, top: 6, bottom: 6 })
            .borderRadius(10)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .onClick(() => {
              this.onOpenExternalUrl(entry.url);
            });
        }
        Text('Start thread')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .borderRadius(10)
          .backgroundColor(IosTheme.PRIMARY)
          .onClick(() => {
            this.onStartThreadFromIssue(entry);
          });
      }
      .width('100%')
      .padding({ left: 10, right: 14, top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center);

      Divider().strokeWidth(1).color(IosTheme.BORDER);

      Scroll() {
        Column({ space: 14 }) {
          Text(entry.title)
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .width('100%');

          Row({ space: 8 }) {
            Text(entry.state.name.length > 0 ? entry.state.name : entry.state.category)
              .fontSize(12)
              .fontWeight(FontWeight.Medium)
              .fontColor(IosTheme.PRIMARY_FOREGROUND)
              .padding({ left: 8, right: 8, top: 4, bottom: 4 })
              .borderRadius(8)
              .backgroundColor(this.stateBadgeColor(entry.state.category));
            if (entry.author !== null) {
              Text(`by ${entry.author.login}`)
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
            if (entry.projectTitle.length > 0) {
              Text(`· ${entry.projectTitle}`)
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center);

          if (this.detailLoading) {
            Row({ space: 8 }) {
              LoadingProgress().width(18).height(18).color(IosTheme.FOREGROUND_MUTED);
              Text('Loading issue details…')
                .fontSize(13)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            }
            .width('100%');
          }

          if (this.detailError.length > 0) {
            Text(this.detailError)
              .fontSize(13)
              .fontColor(IosTheme.DANGER_FG)
              .width('100%');
          }

          if (this.actionFeedback.length > 0) {
            Text(this.actionFeedback)
              .fontSize(13)
              .fontColor(IosTheme.PRIMARY)
              .width('100%');
          }

          if (this.canEditIssueText()) {
            Row({ space: 8 }) {
              Button('Edit title').onClick((): void => { this.startIssueEditor('title'); });
              Button('Edit description').onClick((): void => { this.startIssueEditor('body'); });
            }.width('100%');
          }

          if (this.detail !== null && this.detail.body.length > 0) {
            Column({ space: 6 }) {
              Text('Description')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .width('100%');
              Text(this.detail.body)
                .fontSize(14)
                .fontColor(IosTheme.FOREGROUND)
                .lineHeight(20)
                .width('100%')
                .copyOption(CopyOptions.LocalDevice);
            }
            .width('100%')
            .padding(12)
            .borderRadius(12)
            .backgroundColor(IosTheme.CARD_BG);
          }

          if (this.detail !== null && this.detail.viewerPermissions.setState && this.detail.states.length > 0) {
            Column({ space: 8 }) {
              Text('Change state')
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .width('100%');
              Row({ space: 8 }) {
                ForEach(this.detail.states, (st: IssueStateView) => {
                  Button(st.name)
                    .height(32)
                    .fontSize(12)
                    .fontColor(
                      st.name === entry.state.name
                        ? IosTheme.PRIMARY_FOREGROUND
                        : IosTheme.FOREGROUND,
                    )
                    .backgroundColor(
                      st.name === entry.state.name
                        ? IosTheme.PRIMARY
                        : IosTheme.ROW_HOVER_BG,
                    )
                    .enabled(!this.changingState && st.name !== entry.state.name)
                    .onClick(() => {
                      void this.transitionState(st.name);
                    });
                }, (st: IssueStateView): string => `${st.category}:${st.name}`);
              }
              .width('100%');
            }
            .width('100%');
          }

          if (this.detail !== null) {
            Column({ space: 8 }) {
              Text(`Comments (${this.detail.comments.length})`)
                .fontSize(12)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .width('100%');
              if (this.detail.comments.length === 0) {
                Text('No comments yet.')
                  .fontSize(13)
                  .fontColor(IosTheme.FOREGROUND_TERTIARY)
                  .width('100%');
              } else {
                ForEach(this.detail.comments, (comment: IssueCommentView) => {
                  Column({ space: 4 }) {
                    Row({ space: 6 }) {
                      Text(comment.author !== null ? comment.author.login : 'User')
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(IosTheme.FOREGROUND);
                      Blank();
                      Text(formatRelativeTimeLabel(comment.createdAt))
                        .fontSize(11)
                        .fontColor(IosTheme.FOREGROUND_TERTIARY);
                    }
                    .width('100%');
                    Text(comment.body)
                      .fontSize(13)
                      .fontColor(IosTheme.FOREGROUND)
                      .lineHeight(19)
                      .width('100%')
                      .copyOption(CopyOptions.LocalDevice);
                  }
                  .width('100%')
                  .padding(10)
                  .borderRadius(10)
                  .backgroundColor(IosTheme.CARD_BG);
                }, (comment: IssueCommentView): string => comment.id);
              }
            }
            .width('100%');
          }

          if (this.detail !== null && this.detail.viewerPermissions.comment) {
            Column({ space: 8 }) {
              TextArea({ placeholder: 'Write a comment…', text: this.commentDraft })
                .width('100%')
                .height(84)
                .fontSize(14)
                .fontColor(IosTheme.FOREGROUND)
                .placeholderColor(IosTheme.FOREGROUND_MUTED)
                .backgroundColor(IosTheme.CARD_BG)
                .borderRadius(10)
                .onChange((value: string) => {
                  this.commentDraft = value;
                });
              Row() {
                Blank();
                Button(this.submittingComment ? 'Posting…' : 'Post comment')
                  .height(34)
                  .fontSize(13)
                  .backgroundColor(IosTheme.PRIMARY)
                  .fontColor(IosTheme.PRIMARY_FOREGROUND)
                  .enabled(!this.submittingComment && this.commentDraft.trim().length > 0)
                  .onClick(() => {
                    void this.submitComment();
                  });
              }
              .width('100%');
            }
            .width('100%');
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 32 });
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off);
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private IssueTextEditor() {
    Column({ space: 12 }) {
      Row() {
        Button(this.editReview ? 'Back' : 'Cancel')
          .onClick((): void => { this.handleInnerBack(); });
        Text(this.editReview ? 'Review issue edit' : this.editField === 'title' ? 'Edit title' : 'Edit description')
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1).margin({ left: 12 });
      }.width('100%');
      Text(`${this.selectedEntry?.displayKey ?? ''} · ${this.selectedEntry?.scope ?? ''}`)
        .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
      if (this.editReview) {
        Text('Saving sends only this field to the tracker through ' +
          (this.desktopLabel.length > 0 ? this.desktopLabel : 'the selected Desktop') + '.')
          .fontSize(13).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
        Scroll() {
          Column({ space: 8 }) {
            Text('Current').fontSize(13).fontWeight(FontWeight.Bold).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
            Text(this.editOriginal.length === 0 ? '(empty)' : this.editOriginal)
              .fontSize(14).fontColor(IosTheme.FOREGROUND).width('100%');
            Text('Proposed').fontSize(13).fontWeight(FontWeight.Bold).fontColor(IosTheme.FOREGROUND_MUTED).width('100%');
            Text(this.editText.length === 0 ? '(clear description)' : this.editField === 'title'
              ? this.editText.trim() : this.editText).fontSize(14).fontColor(IosTheme.FOREGROUND).width('100%');
          }.width('100%');
        }.width('100%').layoutWeight(1);
      } else if (this.editField === 'title') {
        TextInput({ text: this.editText, placeholder: 'Issue title' }).maxLength(1024).width('100%')
          .onChange((value: string): void => { this.editText = value; });
      } else {
        TextArea({ text: this.editText, placeholder: 'Write in Markdown…' }).maxLength(65536)
          .width('100%').layoutWeight(1)
          .onChange((value: string): void => { this.editText = value; });
      }
      if (this.editInfo.length > 0) {
        Text(this.editInfo).fontSize(13).fontColor(IosTheme.DANGER_FG).width('100%');
      }
      if (this.editReview) {
        Button(this.editBusy ? 'Saving…' : 'Save to tracker').enabled(this.issueEditValid()).width('100%')
          .onClick((): void => { void this.confirmIssueEdit(); });
      } else {
        Button('Review edit').enabled(this.issueEditValid()).width('100%')
          .onClick((): void => { this.editInfo = ''; this.editReview = true; });
        if (this.editField === 'title') Blank();
      }
    }.width('100%').height('100%').padding(16).backgroundColor(IosTheme.SCREEN_BG);
  }

  build() {
    if (this.editField.length > 0) {
      this.IssueTextEditor();
    } else if (this.selectedEntry !== null) {
      this.DetailView(this.selectedEntry as IssueEntryView);
    } else {
      Column() {
        this.ListHeader();
        Divider().strokeWidth(1).color(IosTheme.BORDER);
        if (this.projectErrors.length > 0 && this.entries.length > 0) {
          Column({ space: 4 }) {
            ForEach(this.projectErrors, (err: IssueProjectErrorView) => {
              Text(`${err.projectTitle.length > 0 ? err.projectTitle : err.projectId}: ${err.message}`)
                .fontSize(12)
                .fontColor(IosTheme.WARNING_FG)
                .maxLines(2)
                .width('100%');
            }, (err: IssueProjectErrorView): string => `${err.projectId}:${err.message}`);
          }
          .width('100%')
          .padding({ left: 14, right: 14, top: 6, bottom: 6 })
          .backgroundColor(IosTheme.WARNING_BG);
        }

        if (this.entries.length === 0) {
          Column({ space: 8 }) {
            if (this.loading) {
              LoadingProgress().width(26).height(26).color(IosTheme.FOREGROUND_MUTED);
              Text('Loading issues…')
                .fontSize(14)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            } else if (this.errorMessage.length > 0) {
              Text("Couldn't load issues")
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.DANGER_FG);
              Text(this.errorMessage)
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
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
              Text('Reconnect to load issues.')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
            } else {
              Text('No issues found')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.FOREGROUND);
              Text('Issues from connected GitHub, Linear, or Jira trackers appear here.')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .textAlign(TextAlign.Center);
            }
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 24, right: 24, top: 48, bottom: 48 })
          .justifyContent(FlexAlign.Center);
        } else {
          Refresh({ refreshing: $$this.refreshing }) {
            List({ space: 0 }) {
              ForEach(this.entries, (entry: IssueEntryView) => {
                ListItem() {
                  this.IssueRow(entry);
                }
              }, (entry: IssueEntryView): string =>
                `${entry.tracker}:${entry.scope}:${entry.key}:${entry.updatedAt}`);
            }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off);
          }
          .layoutWeight(1)
          .width('100%')
          .onRefreshing(() => {
            this.reload(true);
          });
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(IosTheme.SCREEN_BG);
    }
  }
}
