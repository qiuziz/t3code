import { ThreadSummary } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import {
  FilterOption,
  ThreadListStatusKind,
  ThreadMetadata,
  ThreadStatusBadge,
  formatProjectInitial,
  formatRelativeTimeLabel,
  resolveAvatarBgColor,
  resolveAvatarTextColor,
  resolveThreadStatusBadge,
} from './ThreadListModel';

@Component
export struct ThreadListFilterBar {
  @Prop environments: FilterOption[] = [];
  @Prop projects: FilterOption[] = [];
  @Prop selectedEnvironmentKey: string = '';
  @Prop selectedProjectKey: string = '';

  onSelectEnvironment: (key: string) => void = (_key: string): void => {};
  onSelectProject: (key: string) => void = (_key: string): void => {};
  onResetFilters: () => void = (): void => {};

  private selectedEnvLabel(): string {
    if (this.selectedEnvironmentKey.length === 0) {
      return 'All environments';
    }
    for (let i: number = 0; i < this.environments.length; i++) {
      if (this.environments[i].key === this.selectedEnvironmentKey) {
        return this.environments[i].label;
      }
    }
    return this.selectedEnvironmentKey;
  }

  private selectedProjectLabel(): string {
    if (this.selectedProjectKey.length === 0) {
      return 'All projects';
    }
    for (let i: number = 0; i < this.projects.length; i++) {
      if (this.projects[i].key === this.selectedProjectKey) {
        return this.projects[i].label;
      }
    }
    return this.selectedProjectKey;
  }

  private buildEnvironmentMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({
      value: 'All environments',
      action: (): void => {
        this.onSelectEnvironment('');
      },
    });
    for (let i: number = 0; i < this.environments.length; i++) {
      const opt: FilterOption = this.environments[i];
      items.push({
        value: opt.label,
        action: (): void => {
          this.onSelectEnvironment(opt.key);
        },
      });
    }
    return items;
  }

  private buildProjectMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({
      value: 'All projects',
      action: (): void => {
        this.onSelectProject('');
      },
    });
    for (let i: number = 0; i < this.projects.length; i++) {
      const opt: FilterOption = this.projects[i];
      items.push({
        value: opt.label,
        action: (): void => {
          this.onSelectProject(opt.key);
        },
      });
    }
    return items;
  }

  build() {
    Scroll() {
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          Text(this.selectedEnvLabel())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.selectedEnvironmentKey.length > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .constraintSize({ maxWidth: 160 })
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text('▾')
            .fontSize(10)
            .fontColor(this.selectedEnvironmentKey.length > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_TERTIARY);
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor(this.selectedEnvironmentKey.length > 0 ? IosTheme.PRIMARY : IosTheme.ROW_HOVER)
        .bindMenu(this.buildEnvironmentMenu());

        Row({ space: 6 }) {
          Text(this.selectedProjectLabel())
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.selectedProjectKey.length > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .constraintSize({ maxWidth: 160 })
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          Text('▾')
            .fontSize(10)
            .fontColor(this.selectedProjectKey.length > 0 ? IosTheme.PRIMARY_FOREGROUND : IosTheme.FOREGROUND_TERTIARY);
        }
        .height(32)
        .padding({ left: 12, right: 12 })
        .borderRadius(16)
        .backgroundColor(this.selectedProjectKey.length > 0 ? IosTheme.PRIMARY : IosTheme.ROW_HOVER)
        .bindMenu(this.buildProjectMenu());

        if (this.selectedEnvironmentKey.length > 0 || this.selectedProjectKey.length > 0) {
          Row() {
            Text('✕')
              .fontSize(10)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.FOREGROUND_MUTED);
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(IosTheme.ROW_HOVER)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onResetFilters();
          });
        }
      }
      .padding({ left: IosTheme.LIST_HORIZONTAL_PADDING, right: IosTheme.LIST_HORIZONTAL_PADDING, top: 4, bottom: 10 });
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%');
  }
}

@Component
export struct ThreadListSectionHeader {
  @Prop label: string = '';
  @Prop expanded: boolean = true;
  @Prop isSnoozed: boolean = false;
  @Prop pane: string = 'screen';

  onToggle: () => void = (): void => {};

  private isSidebarPane(): boolean {
    return this.pane === 'sidebar';
  }

  private labelColor(): string {
    if (this.isSidebarPane()) {
      return IosTheme.DRAWER_FG_MUTED;
    }
    return this.isSnoozed ? IosTheme.FOREGROUND_MUTED : IosTheme.FOREGROUND_TERTIARY;
  }

  private dividerColor(): string {
    if (this.isSnoozed) {
      return '#331B4ED8';
    }
    return this.isSidebarPane() ? IosTheme.DRAWER_BORDER : IosTheme.BORDER;
  }

  build() {
    Row({ space: 10 }) {
      Text(this.label)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.labelColor());

      Divider()
        .strokeWidth('1px')
        .color(this.dividerColor())
        .layoutWeight(1);

      Text(this.expanded ? '▾' : '▸')
        .fontSize(10)
        .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED);
    }
    .width('100%')
    .padding({
      left: this.isSidebarPane() ? IosTheme.SIDEBAR_CARD_PADDING_H : IosTheme.LIST_HORIZONTAL_PADDING,
      right: this.isSidebarPane() ? IosTheme.SIDEBAR_CARD_PADDING_H : IosTheme.LIST_HORIZONTAL_PADDING,
      top: 16,
      bottom: 6,
    })
    .backgroundColor(this.isSidebarPane() ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
    .onClick(() => {
      this.onToggle();
    });
  }
}

@Component
export struct ThreadListRowCard {
  @Prop thread: ThreadSummary | null = null;
  @Prop metadata: ThreadMetadata | null = null;
  @Prop variant: string = 'card';
  @Prop pane: string = 'screen';
  @Prop selected: boolean = false;
  @Prop showTrailingDivider: boolean = true;

  onSelect: () => void = (): void => {};

  private safeTitle(): string {
    return this.thread !== null ? this.thread.title : '';
  }

  private projectLabel(): string {
    return this.metadata !== null ? this.metadata.projectLabel : '';
  }

  private branchLabel(): string {
    return this.metadata !== null ? this.metadata.branch : '';
  }

  private envLabel(): string {
    return this.metadata !== null ? this.metadata.environmentLabel : '';
  }

  private isPinnedRow(): boolean {
    return this.metadata !== null && this.metadata.isPinned;
  }

  private lastErrorText(): string {
    return this.metadata !== null ? this.metadata.lastError : '';
  }

  private statusKind(): ThreadListStatusKind {
    return this.metadata !== null ? this.metadata.status : 'ready';
  }

  private isWorkingOrWaiting(): boolean {
    return this.statusKind() === 'working' || this.statusKind() === 'waiting';
  }

  private isSidebarPane(): boolean {
    return this.pane === 'sidebar';
  }

  private rowForegroundColor(): string {
    if (this.selected) {
      return this.isSidebarPane() ? IosTheme.THREAD_SELECTED_FG : IosTheme.FOREGROUND;
    }
    return this.isSidebarPane() ? IosTheme.DRAWER_FG : IosTheme.FOREGROUND;
  }

  private mutedColor(): string {
    return this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_TERTIARY;
  }

  private avatarSeed(): string {
    const proj: string = this.projectLabel();
    return proj.length > 0 ? proj : this.safeTitle();
  }

  private avatarInitial(): string {
    if (this.thread === null) {
      return 'T';
    }
    return formatProjectInitial(this.thread, this.metadata);
  }

  private hasSubtitle(): boolean {
    // The mobile client shows branch and environment; the project is the leading avatar.
    return this.branchLabel().length > 0 || this.envLabel().length > 0;
  }

  /** Branch reads in monospace, the environment or project name beside it in body text. */
  @Builder
  private Subtitle() {
    Row({ space: 4 }) {
      if (this.branchLabel().length > 0) {
        Text(this.branchLabel())
          .fontSize(12)
          .fontFamily('monospace')
          .fontColor(this.mutedColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: '55%' });
      }
      if (this.branchLabel().length > 0 && (this.envLabel().length > 0 || this.projectLabel().length > 0)) {
        Text('·')
          .fontSize(12)
          .fontColor(this.mutedColor());
      }
      if (this.envLabel().length > 0) {
        Text(this.envLabel())
          .fontSize(12)
          .fontColor(this.mutedColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center);
  }

  private badge(): ThreadStatusBadge {
    return resolveThreadStatusBadge(this.statusKind());
  }

  private hasBadge(): boolean {
    const kind: string = this.statusKind();
    return kind !== 'ready';
  }

  private badgeColor(): string {
    if (this.selected && this.isSidebarPane()) {
      return IosTheme.THREAD_SELECTED_FG;
    }
    return this.badge().color;
  }

  private durationText(): string {
    return this.metadata !== null ? this.metadata.durationText : '';
  }

  private timeText(): string {
    const activityAt: string = this.metadata !== null ? this.metadata.activityAt : '';
    return formatRelativeTimeLabel(activityAt);
  }

  /** Pinned rows keep a pin glyph; the section carries no header. */
  @Builder
  private PinGlyph() {
    // A filled head with a diagonal stem reads as a pin; a straight stem looked like ♀.
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor(this.mutedColor());
      Column()
        .width(1.3)
        .height(5)
        .backgroundColor(this.mutedColor())
        .offset({ x: 3.2, y: 4.4 })
        .rotate({ angle: -38 });
    }
    .width(10)
    .height(12);
  }

  /** Working is a dashed ring, Waiting a ring with an inset dot; both read as icon only. */
  @Builder
  private StatusDot() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(10)
        .height(10)
        .borderRadius(5)
        .border({ width: 1.4, color: this.badgeColor() });
      if (this.statusKind() === 'waiting') {
        Column()
          .width(4)
          .height(4)
          .borderRadius(2)
          .backgroundColor(this.badgeColor());
      }
    }
    .width(12)
    .height(12);
  }

  @Builder
  private ProjectAvatar(faded: boolean) {
    Column() {
      Text(this.avatarInitial())
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(resolveAvatarTextColor(this.avatarSeed()));
    }
    .width(IosTheme.PROJECT_ICON_SIZE)
    .height(IosTheme.PROJECT_ICON_SIZE)
    .borderRadius(IosTheme.PROJECT_ICON_SIZE / 2)
    .backgroundColor(resolveAvatarBgColor(this.avatarSeed()))
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .opacity(faded ? 0.4 : 1);
  }

  /** Trailing slot: status badge, else the relative time. Fixed width prevents title overlap. */
  @Builder
  private TrailingSlot() {
    Row({ space: 4 }) {
      if (this.isPinnedRow()) {
        this.PinGlyph();
      }
      if (this.hasBadge()) {
        if (this.isWorkingOrWaiting()) {
          this.StatusDot();
          if (this.durationText().length > 0) {
            Text(this.durationText())
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(this.badgeColor());
          }
        } else {
          Text(this.badge().label)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.badgeColor());
        }
      } else {
        Text(this.timeText())
          .fontSize(12)
          .fontColor(this.mutedColor());
      }
    }
    .width(this.isSidebarPane() ? 56 : 68)
    .height(22)
    .justifyContent(FlexAlign.End)
    .alignItems(VerticalAlign.Center);
  }

  @Builder
  private SlimRow() {
    Row({ space: IosTheme.PROJECT_ICON_GAP }) {
      this.ProjectAvatar(true);

      Column({ space: 2 }) {
        Text(this.safeTitle())
          .fontSize(16)
          .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');

        if (this.hasSubtitle()) {
          this.Subtitle();
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);

      Text(this.timeText())
        .fontSize(13)
        .fontColor(this.mutedColor());
    }
    .width('100%')
    .constraintSize({ minHeight: IosTheme.SLIM_ROW_MIN_HEIGHT })
    .padding(this.slimPadding())
    .alignItems(VerticalAlign.Center);
  }

  private slimPadding(): Padding {
    if (this.isSidebarPane()) {
      return {
        left: IosTheme.SIDEBAR_CARD_PADDING_H,
        right: IosTheme.SIDEBAR_CARD_PADDING_H,
        top: 8,
        bottom: 8,
      };
    }
    return {
      left: IosTheme.LIST_HORIZONTAL_PADDING,
      right: IosTheme.LIST_HORIZONTAL_PADDING,
      top: 8,
      bottom: 8,
    };
  }

  private cardPadding(): Padding {
    if (this.isSidebarPane()) {
      return {
        left: IosTheme.SIDEBAR_CARD_PADDING_H,
        right: IosTheme.SIDEBAR_CARD_PADDING_H,
        top: IosTheme.SIDEBAR_CARD_PADDING_V,
        bottom: IosTheme.SIDEBAR_CARD_PADDING_V,
      };
    }
    return {
      left: IosTheme.LIST_HORIZONTAL_PADDING,
      right: IosTheme.LIST_HORIZONTAL_PADDING,
      top: IosTheme.ROW_VERTICAL_PADDING,
      bottom: IosTheme.ROW_VERTICAL_PADDING,
    };
  }

  @Builder
  private CardRow() {
    Column({ space: 4 }) {
      Row({ space: IosTheme.PROJECT_ICON_GAP }) {
        Column() {
          this.ProjectAvatar(false);
        }
        .height(22)
        .justifyContent(FlexAlign.Center);

        Text(this.safeTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.rowForegroundColor())
          .lineHeight(22)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        this.TrailingSlot();
      }
      .width('100%')
      .alignItems(VerticalAlign.Top);

      Row({ space: 6 }) {
        if ((this.statusKind() === 'failed' || this.statusKind() === 'limited') && this.lastErrorText().length > 0) {
          Text(this.lastErrorText())
            .fontSize(12)
            .fontColor(this.statusKind() === 'limited' ? IosTheme.WARNING_FG : IosTheme.DANGER_FG)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        } else if (this.hasSubtitle()) {
          Row() {
            this.Subtitle();
          }
          .layoutWeight(1);
        }
      }
      .width('100%')
      .padding({ left: IosTheme.PROJECT_ICON_SIZE + IosTheme.PROJECT_ICON_GAP });
    }
    .width('100%')
    .constraintSize({ minHeight: this.isSidebarPane() ? IosTheme.SIDEBAR_ROW_MIN_HEIGHT : IosTheme.CARD_ROW_MIN_HEIGHT })
    .padding(this.cardPadding());
  }

  private rowBackground(): string {
    if (this.isSidebarPane()) {
      if (this.selected) {
        return IosTheme.THREAD_SELECTED;
      }
      return IosTheme.DRAWER_BG;
    }
    return IosTheme.SCREEN_BG;
  }

  build() {
    Column() {
      if (this.variant === 'slim') {
        this.SlimRow();
      } else {
        this.CardRow();
      }

      // The screen pane separates rows with a hairline; the sidebar card does not.
      if (this.showTrailingDivider && !this.isSidebarPane()) {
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
    .borderRadius(this.isSidebarPane() ? IosTheme.SIDEBAR_CARD_RADIUS : 0)
    .clip(this.isSidebarPane())
    .backgroundColor(this.rowBackground())
    .opacity(this.metadata !== null && this.metadata.recede && !this.selected ? 0.55 : 1)
    .onClick(() => {
      this.onSelect();
    });
  }
}

@Component
export struct ThreadListShowMoreRow {
  @Prop hiddenCount: number = 0;
  @Prop pane: string = 'screen';

  onPress: () => void = (): void => {};

  build() {
    Column() {
      Row() {
        Text(`Show more (${this.hiddenCount} settled hidden)`)
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.pane === 'sidebar' ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .padding({ top: 10, bottom: 10 })
      .borderRadius(10)
      .border({
        width: 1,
        style: BorderStyle.Dashed,
        color: IosTheme.BORDER,
      })
      .justifyContent(FlexAlign.Center)
      .onClick(() => {
        this.onPress();
      });
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 16 });
  }
}
