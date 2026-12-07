import { DraftWorkspaceRef, filterDraftBranchRefs } from '../../state/DraftWorkspaceStore';
import { ComposerTokens } from './ComposerSurface';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

/**
 * Branch sheet for the new-task draft. Mirrors apps/mobile BranchPickerScreen:
 * a searchable, paginated list with current / worktree / remote / default badges,
 * and the worktree-only "Start from remote" toggle. Typing reports the query
 * upward, where the server answers it after a debounce; this sheet filters the
 * loaded refs locally in the meantime so typing never feels stalled. Selecting a
 * row reports an explicit user action; this component itself never writes Git.
 */
@Component
export struct DraftWorkspaceBranchSheet {
  @Prop title: string = 'Branch';
  @Prop mode: string = 'local';
  @Prop refs: DraftWorkspaceRef[] = [];
  @Prop selectedBranch: string = '';
  @Prop loading: boolean = false;
  @Prop error: string = '';
  @Prop switchingBranch: string = '';
  @Prop startFromOrigin: boolean = false;
  /** Server total for the applied query, used for the "Showing X of Y" footer. */
  @Prop totalCount: number = 0;
  @Prop hasMore: boolean = false;
  @Prop loadingMore: boolean = false;

  @State query: string = '';

  onSelect: (ref: DraftWorkspaceRef) => void = (_ref: DraftWorkspaceRef): void => {};
  onRefresh: () => void = (): void => {};
  onToggleStartFromOrigin: (value: boolean) => void = (_value: boolean): void => {};
  onQueryChange: (value: string) => void = (_value: string): void => {};
  onLoadMore: () => void = (): void => {};
  onClose: () => void = (): void => {};

  private filteredRefs(): DraftWorkspaceRef[] {
    return filterDraftBranchRefs(this.refs, this.query);
  }

  private shownCount(): number {
    return this.filteredRefs().length;
  }

  private totalLabel(): number {
    const total: number = this.totalCount > 0 ? this.totalCount : this.refs.length;
    const shown: number = this.shownCount();
    return total > shown ? total : shown;
  }

  private badgeFor(ref: DraftWorkspaceRef): string {
    if (ref.current) {
      return 'CURRENT';
    }
    if (ref.worktreePath.length > 0) {
      return 'WORKTREE';
    }
    if (ref.isRemote) {
      return 'REMOTE';
    }
    if (ref.isDefault) {
      return 'DEFAULT';
    }
    return '';
  }

  @Builder
  private BranchRow(ref: DraftWorkspaceRef) {
    Row({ space: 10 }) {
      NativeIcon({ name: NativeIcons.BRANCH, glyphSize: 16, color: IosTheme.FOREGROUND_MUTED });
      Column({ space: 2 }) {
        Text(ref.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
        if (this.badgeFor(ref).length > 0) {
          Text(this.badgeFor(ref))
            .fontSize(10)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_TERTIARY)
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      if (this.switchingBranch === ref.name) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color(IosTheme.FOREGROUND_MUTED);
      } else if (this.selectedBranch === ref.name) {
        Text('✓')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.PRIMARY);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 46 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .opacity(this.switchingBranch.length > 0 && this.switchingBranch !== ref.name ? 0.4 : 1)
    .onClick(() => {
      if (this.switchingBranch.length === 0) {
        this.onSelect(ref);
      }
    });
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Text(this.title)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .layoutWeight(1);
        Row() {
          NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 14, color: IosTheme.FOREGROUND });
        }
        .width(34)
        .height(34)
        .borderRadius(17)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onClose();
        });
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 12, bottom: 8 });

      Row({ space: 8 }) {
        NativeIcon({ name: NativeIcons.SEARCH, glyphSize: 14, color: IosTheme.FOREGROUND_MUTED });
        TextInput({ placeholder: 'Find a branch', text: this.query })
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .fontColor(IosTheme.FOREGROUND)
          .placeholderColor(IosTheme.FOREGROUND_MUTED)
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => {
            this.query = value;
            this.onQueryChange(value);
          });
        if (this.query.length > 0) {
          Row() {
            NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 12, color: IosTheme.FOREGROUND_MUTED });
          }
          .width(26)
          .height(26)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.query = '';
            this.onQueryChange('');
          });
        }
        Row() {
          NativeIcon({ name: NativeIcons.REFRESH, glyphSize: 14, color: IosTheme.FOREGROUND_MUTED });
        }
        .width(30)
        .height(30)
        .borderRadius(15)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .opacity(this.switchingBranch.length > 0 ? 0.4 : 1)
        .onClick(() => {
          if (this.switchingBranch.length === 0) {
            this.onRefresh();
          }
        });
      }
      .width('100%')
      .padding({ left: 12, right: 8 })
      .margin({ left: 16, right: 16, bottom: 8 })
      .borderRadius(12)
      .backgroundColor(ComposerTokens.GROUPED_CARD_BG)
      .alignItems(VerticalAlign.Center);

      if (this.mode === 'worktree') {
        Row() {
          Text('Start from remote')
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND)
            .layoutWeight(1);
          Toggle({ type: ToggleType.Switch, isOn: this.startFromOrigin })
            .selectedColor(IosTheme.PRIMARY)
            .onChange((isOn: boolean) => {
              this.onToggleStartFromOrigin(isOn);
            });
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .padding({ left: 16, right: 16, top: 4, bottom: 4 })
        .backgroundColor(IosTheme.CARD_BG)
        .borderRadius(16)
        .margin({ left: 16, right: 16, bottom: 8 });
      }

      if (this.error.length > 0) {
        Row({ space: 8 }) {
          Text(this.error)
            .fontSize(12)
            .fontColor(IosTheme.DANGER_FG)
            .maxLines(4)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
          Button('Try again')
            .height(28)
            .fontSize(12)
            .backgroundColor(IosTheme.DANGER_BG)
            .fontColor(IosTheme.DANGER_FG)
            .onClick(() => {
              this.onRefresh();
            });
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 6, bottom: 6 })
        .alignItems(VerticalAlign.Center);
      }

      if (this.loading && this.refs.length === 0) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(22)
            .height(22)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Loading branches…')
            .fontSize(14)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else if (this.filteredRefs().length === 0) {
        Column({ space: 8 }) {
          Text(this.query.trim().length > 0 ? 'No matching branches' : 'No branches available')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
          Text(
            this.query.trim().length > 0
              ? 'Try another search'
              : 'Check that this project is a Git repository and try again',
          )
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else {
        Column() {
          List() {
            ForEach(
              this.filteredRefs(),
              (ref: DraftWorkspaceRef) => {
                ListItem() {
                  this.BranchRow(ref);
                }
              },
              (ref: DraftWorkspaceRef): string => `${ref.isRemote ? 'r' : 'l'}:${ref.name}:${ref.worktreePath}`,
            );
          }
          .width('100%')
          .layoutWeight(1)
          .padding({ left: 16, right: 16 })
          .scrollBar(BarState.Auto)
          .edgeEffect(EdgeEffect.Spring);

          if (this.hasMore) {
            Column({ space: 8 }) {
              Text(`Showing ${this.shownCount()} of ${this.totalLabel()}`)
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED);
              Button(this.loadingMore ? 'Loading…' : 'Load more branches')
                .height(32)
                .fontSize(13)
                .backgroundColor(IosTheme.ROW_HOVER_BG)
                .fontColor(IosTheme.FOREGROUND)
                .enabled(!this.loadingMore)
                .onClick(() => {
                  if (!this.loadingMore) {
                    this.onLoadMore();
                  }
                });
            }
            .width('100%')
            .alignItems(HorizontalAlign.Center)
            .padding({ left: 16, right: 16, top: 8, bottom: 16 });
          }
        }
        .width('100%')
        .layoutWeight(1);
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
