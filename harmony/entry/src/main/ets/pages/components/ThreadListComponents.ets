import { ThreadSummary } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import {
  FilterOption,
  RowTrailingSlot,
  ThreadListStatusKind,
  ThreadMetadata,
  ThreadStatusBadge,
  formatProjectInitial,
  formatRelativeTimeLabel,
  resolveAvatarBgColor,
  resolveAvatarTextColor,
  resolveProviderBadgeColor,
  resolveRowTrailingSlot,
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

  /** A stroked chevron; the reference draws it, not a filled triangle. */
  @Builder
  private ChevronGlyph(color: string, size: number) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(size * 0.45)
        .height(1.3)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: 45 })
        .offset({ x: -size * 0.16, y: size * 0.12 });
      Column()
        .width(size * 0.45)
        .height(1.3)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: -45 })
        .offset({ x: size * 0.16, y: size * 0.12 });
    }
    .width(size)
    .height(size);
  }

  build() {
    Scroll() {
      Row({ space: 8 }) {
        Row({ space: 6 }) {
          Text(this.selectedEnvLabel())
            .fontSize(14)
            .fontWeight(this.selectedEnvironmentKey.length > 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selectedEnvironmentKey.length > 0 ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .constraintSize({ maxWidth: 160 })
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          this.ChevronGlyph(IosTheme.FOREGROUND_MUTED, 12);
        }
        .height(30)
        .padding({ left: 14, right: 12 })
        .borderRadius(15)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center)
        .bindMenu(this.buildEnvironmentMenu());

        Row({ space: 6 }) {
          Text(this.selectedProjectLabel())
            .fontSize(14)
            .fontWeight(this.selectedProjectKey.length > 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selectedProjectKey.length > 0 ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .constraintSize({ maxWidth: 160 })
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          this.ChevronGlyph(IosTheme.FOREGROUND_MUTED, 12);
        }
        .height(30)
        .padding({ left: 14, right: 12 })
        .borderRadius(15)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center)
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
      .padding({ left: IosTheme.LIST_HORIZONTAL_PADDING, right: IosTheme.LIST_HORIZONTAL_PADDING, top: 2, bottom: 10 });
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

  /** A stroked chevron; the reference draws it, not a filled triangle. */
  @Builder
  private ChevronGlyph(color: string, size: number, rotation: number) {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(size * 0.45)
        .height(1.3)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: 45 })
        .offset({ x: -size * 0.16, y: size * 0.12 });
      Column()
        .width(size * 0.45)
        .height(1.3)
        .borderRadius(1)
        .backgroundColor(color)
        .rotate({ angle: -45 })
        .offset({ x: size * 0.16, y: size * 0.12 });
    }
    .width(size)
    .height(size)
    .rotate({ angle: rotation });
  }

  build() {
    Row({ space: 12 }) {
      Text(this.label)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(this.labelColor());

      Divider()
        .strokeWidth('1px')
        .color(this.dividerColor())
        .layoutWeight(1);

      this.ChevronGlyph(this.labelColor(), 12, this.expanded ? 180 : 0);
    }
    .width('100%')
    .padding({
      left: this.isSidebarPane() ? IosTheme.SIDEBAR_CARD_PADDING_H : IosTheme.LIST_HORIZONTAL_PADDING,
      right: this.isSidebarPane() ? IosTheme.SIDEBAR_CARD_PADDING_H : IosTheme.LIST_HORIZONTAL_PADDING,
      top: 14,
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

  private lastErrorText(): string {
    return this.metadata !== null ? this.metadata.lastError : '';
  }

  private statusKind(): ThreadListStatusKind {
    return this.metadata !== null ? this.metadata.status : 'ready';
  }

  /** The status before the "already seen" downgrade; iOS shows the error row for it. */
  private rawStatusKind(): ThreadListStatusKind {
    return this.metadata !== null ? this.metadata.rawStatus : 'ready';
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

  private providerLabel(): string {
    return this.metadata !== null ? this.metadata.providerLabel : '';
  }

  private providerBadgeText(): string {
    return this.metadata !== null ? this.metadata.providerBadgeText : '';
  }

  private hasProvider(): boolean {
    return this.providerLabel().length > 0;
  }

  private providerBadgeColor(): string {
    return resolveProviderBadgeColor(this.providerLabel());
  }

  /** The provider chip: a rounded square with the provider initials. */
  @Builder
  private ProviderBadge() {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.providerBadgeText())
        .fontSize(9)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.PRIMARY_FOREGROUND)
        .maxLines(1);
    }
    .constraintSize({ minWidth: 16 })
    .height(16)
    .padding({ left: 3, right: 3 })
    .borderRadius(4)
    .backgroundColor(this.providerBadgeColor());
  }

  /** The provider line sits under the title, right aligned like iOS. */
  @Builder
  private ProviderLine() {
    Row({ space: 5 }) {
      this.ProviderBadge();
      Text(this.providerLabel())
        .fontSize(12)
        .fontColor(this.mutedColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 140 });
    }
    .alignItems(VerticalAlign.Center);
  }

  private badge(): ThreadStatusBadge {
    return resolveThreadStatusBadge(this.statusKind());
  }

  private badgeColor(): string {
    if (this.selected && this.isSidebarPane()) {
      return IosTheme.THREAD_SELECTED_FG;
    }
    return this.badge().color;
  }

  private timeText(): string {
    const activityAt: string = this.metadata !== null ? this.metadata.activityAt : '';
    return formatRelativeTimeLabel(activityAt);
  }

  private trailing(): RowTrailingSlot {
    if (this.metadata === null) {
      return {
        showPin: false,
        showStatusIcon: false,
        showBadge: false,
        badgeLabel: '',
        badgeColor: '',
        timeText: '',
      };
    }
    return resolveRowTrailingSlot(this.metadata, Date.now());
  }

  /** Pinned rows keep a thin pin glyph; the section carries no header. */
  @Builder
  private PinGlyph() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width(7)
        .height(5)
        .borderRadius(1.5)
        .border({ width: 1.2, color: this.mutedColor() })
        .offset({ x: 1.5, y: 0 });
      Column()
        .width(1.2)
        .height(4.5)
        .backgroundColor(this.mutedColor())
        .offset({ x: 4.4, y: 4.2 });
    }
    .width(10)
    .height(10);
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

  /** The project badge is a rounded square, like the iOS row. */
  @Builder
  private ProjectAvatar(faded: boolean) {
    Stack({ alignContent: Alignment.Center }) {
      Text(this.avatarInitial())
        .fontSize(11)
        .fontWeight(FontWeight.Bold)
        .fontColor(resolveAvatarTextColor(this.avatarSeed()));
    }
    .width(IosTheme.PROJECT_ICON_SIZE)
    .height(IosTheme.PROJECT_ICON_SIZE)
    .borderRadius(6)
    .backgroundColor(resolveAvatarBgColor(this.avatarSeed()))
    .opacity(faded ? 0.4 : 1);
  }

  /** A green tick marks the Done badge, like the iOS row. */
  @Builder
  private CheckGlyph() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width(12)
        .height(12)
        .borderRadius(6)
        .border({ width: 1.4, color: this.badgeColor() });
      Column()
        .width(5)
        .height(1.4)
        .borderRadius(1)
        .backgroundColor(this.badgeColor())
        .rotate({ angle: 45 })
        .offset({ x: -1.2, y: 0.6 });
      Column()
        .width(7)
        .height(1.4)
        .borderRadius(1)
        .backgroundColor(this.badgeColor())
        .rotate({ angle: -45 })
        .offset({ x: 1.2, y: -0.6 });
    }
    .width(14)
    .height(14);
  }

  /** Trailing slot: pin, badge or time. Fixed width keeps the title clear of it. */
  @Builder
  private TrailingSlot() {
    Row({ space: 4 }) {
      if (this.trailing().showPin) {
        this.PinGlyph();
      }
      if (this.trailing().showStatusIcon) {
        this.StatusDot();
        if (this.trailing().timeText.length > 0) {
          Text(this.trailing().timeText)
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.badgeColor());
        }
      } else if (this.trailing().showBadge) {
        if (this.statusKind() === 'done') {
          this.CheckGlyph();
        }
        Text(this.trailing().badgeLabel)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.trailing().badgeColor);
      } else if (this.trailing().timeText.length > 0) {
        Text(this.trailing().timeText)
          .fontSize(13)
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
    Column({ space: 2 }) {
      Row({ space: IosTheme.PROJECT_ICON_GAP }) {
        this.ProjectAvatar(true);

        Text(this.safeTitle())
          .fontSize(16)
          .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        Text(this.timeText())
          .fontSize(13)
          .fontColor(this.mutedColor());
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if (this.hasProvider()) {
        Row() {
          Blank();
          this.ProviderLine();
        }
        .width('100%');
      }
    }
    .width('100%')
    .constraintSize({ minHeight: IosTheme.SLIM_ROW_MIN_HEIGHT })
    .padding(this.slimPadding());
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
        if ((this.rawStatusKind() === 'failed' || this.rawStatusKind() === 'limited') && this.lastErrorText().length > 0) {
          Text(this.lastErrorText())
            .fontSize(12)
            .fontColor(this.rawStatusKind() === 'limited' ? IosTheme.WARNING_FG : IosTheme.DANGER_FG)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);
        } else {
          Blank();
        }
        if (this.hasProvider()) {
          this.ProviderLine();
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
