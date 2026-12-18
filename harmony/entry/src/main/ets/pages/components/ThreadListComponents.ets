import { pasteboard } from '@kit.BasicServicesKit';
import { ThreadSummary } from '../../state/ThreadStore';
import {
  ThreadPullRequestBadgeView, resolveThreadPullRequestBadge, threadPullRequestBadgeActionLabel,
  threadPullRequestGlyph, threadPullRequestLinks,
} from './ThreadPullRequestBadge';
import { UnsentTaskDraft } from '../../state/UnsentDraftsStore';
import { IosTheme } from './IosTheme';
import { ProviderIcon } from './ProviderIcon';
import { ThreadListProviderPresentation, ThreadListProviderVisual } from '../../model/ThreadProviderPresentation';
import { NativeIcon, NativeIcons, pullRequestBadgeIcon, pullRequestBadgeTint } from './NativeIcons';
import {
  FilterOption,
  RowTrailingSlot,
  ThreadListStatusKind,
  ThreadMetadata,
  ThreadStatusBadge,
  formatProjectInitial,
  formatRelativeTimeLabel,
  snoozeWakeLabel,
  resolveAvatarBgColor,
  resolveAvatarTextColor,
  resolveRowTrailingSlot,
  resolveThreadStatusBadge,
} from './ThreadListModel';

/** The semantic icon key a status badge draws (see NativeIcons). */
export function resolveStatusIconName(status: ThreadListStatusKind): string {
  switch (status) {
    case 'working':
      return NativeIcons.STATUS_WORKING;
    case 'waiting':
      return NativeIcons.STATUS_WAITING;
    case 'done':
      return NativeIcons.STATUS_DONE;
    case 'failed':
    case 'limited':
      return NativeIcons.STATUS_FAILED;
    case 'approval':
      return NativeIcons.STATUS_APPROVAL;
    case 'input':
      return NativeIcons.STATUS_INPUT;
    case 'request':
      return NativeIcons.STATUS_REQUEST;
    default:
      return NativeIcons.DOT;
  }
}

@Component
export struct ThreadListFilterBar {
  @Prop environments: FilterOption[] = [];
  @Prop projects: FilterOption[] = [];
  @Prop selectedEnvironmentKey: string = '';
  @Prop selectedProjectKey: string = '';

  onSelectEnvironment: (key: string) => void = (_key: string): void => {};
  onSelectProject: (key: string) => void = (_key: string): void => {};
  onResetFilters: () => void = (): void => {};
  @State private environmentMenuShown: boolean = false;
  @State private projectMenuShown: boolean = false;

  /** iOS home-list-filter-menu: a titled section, the selected option carries a checkmark. */
  @Builder
  private FilterMenuRow(label: string, selected: boolean, onTap: () => void) {
    this.FilterMenuIconRow(label, selected, onTap, '');
  }

  /** iOS menu item: checkmark, title, then the item's symbol on the trailing edge. */
  @Builder
  private FilterMenuIconRow(label: string, selected: boolean, onTap: () => void, icon: string) {
    Row({ space: 8 }) {
      Row() {
        if (selected) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(16)
            .fontColor([IosTheme.FOREGROUND]);
        }
      }
      .width(18)
      .justifyContent(FlexAlign.Center);
      Text(label)
        .fontSize(16)
        .fontColor(IosTheme.FOREGROUND)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1);
      if (icon.length > 0) {
        NativeIcon({ name: icon, glyphSize: 16, color: IosTheme.FOREGROUND });
      }
    }
    .width('100%')
    .height(44)
    .padding({ left: 14, right: 16 })
    .onClick((): void => {
      onTap();
    });
  }

  @Builder
  private EnvironmentMenu() {
    Column() {
      Text('Filter threads by environment')
        .textAlign(TextAlign.Start)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%')
        .padding({ left: 40, right: 96, top: 12, bottom: 6 });
      this.FilterMenuRow('All environments', this.selectedEnvironmentKey.length === 0, (): void => {
        this.environmentMenuShown = false;
        this.onSelectEnvironment('');
      });
      ForEach(this.environments, (opt: FilterOption) => {
        this.FilterMenuIconRow(opt.label, opt.key === this.selectedEnvironmentKey, (): void => {
          this.environmentMenuShown = false;
          this.onSelectEnvironment(opt.key);
        }, opt.icon ?? '');
      }, (opt: FilterOption): string => opt.key + ':' + (opt.icon ?? ''));
    }
    .width(250)
    .padding({ bottom: 6 });
  }

  @Builder
  private ProjectMenu() {
    Column() {
      Text('Filter threads by project')
        .textAlign(TextAlign.Start)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%')
        .padding({ left: 40, right: 96, top: 12, bottom: 6 });
      this.FilterMenuRow('All projects', this.selectedProjectKey.length === 0, (): void => {
        this.projectMenuShown = false;
        this.onSelectProject('');
      });
      ForEach(this.projects, (opt: FilterOption) => {
        this.FilterMenuRow(opt.label, opt.key === this.selectedProjectKey, (): void => {
          this.projectMenuShown = false;
          this.onSelectProject(opt.key);
        });
      }, (opt: FilterOption): string => opt.key + ':' + (opt.icon ?? ''));
    }
    .width(250)
    .padding({ bottom: 6 });
  }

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
            .fontWeight(this.selectedEnvironmentKey.length > 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selectedEnvironmentKey.length > 0 ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .constraintSize({ maxWidth: 160 })
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          NativeIcon({ name: NativeIcons.CHEVRON_DOWN, glyphSize: 11, color: IosTheme.FOREGROUND_MUTED });
        }
        .height(30)
        .padding({ left: 14, right: 12 })
        .borderRadius(15)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          // bindMenu(isShow) opens only on a false -> true change. Re-arm so every tap opens,
          // as the iOS Menu-wrapped chip does even when an environment is selected
          // (ListFilterMenu.tsx:19-38).
          this.environmentMenuShown = false;
          setTimeout((): void => {
            this.environmentMenuShown = true;
          }, 0);
        })
        .bindMenu(this.environmentMenuShown, this.EnvironmentMenu(), {
          onDisappear: (): void => {
            this.environmentMenuShown = false;
          },
        });

        Row({ space: 6 }) {
          Text(this.selectedProjectLabel())
            .fontSize(14)
            .fontWeight(this.selectedProjectKey.length > 0 ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.selectedProjectKey.length > 0 ? IosTheme.FOREGROUND : IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .constraintSize({ maxWidth: 160 })
            .textOverflow({ overflow: TextOverflow.Ellipsis });
          NativeIcon({ name: NativeIcons.CHEVRON_DOWN, glyphSize: 11, color: IosTheme.FOREGROUND_MUTED });
        }
        .height(30)
        .padding({ left: 14, right: 12 })
        .borderRadius(15)
        .backgroundColor(IosTheme.CARD_BG)
        .border({ width: 1, color: IosTheme.BORDER })
        .alignItems(VerticalAlign.Center)
        .onClick((): void => {
          this.projectMenuShown = false;
          setTimeout((): void => {
            this.projectMenuShown = true;
          }, 0);
        })
        .bindMenu(this.projectMenuShown, this.ProjectMenu(), {
          onDisappear: (): void => {
            this.projectMenuShown = false;
          },
        });

        if (this.selectedEnvironmentKey.length > 0 || this.selectedProjectKey.length > 0) {
          Row() {
            NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 11, color: IosTheme.FOREGROUND_MUTED });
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
    .align(Alignment.Start)
    .width('100%');
  }
}

@Component
export struct ThreadListSectionHeader {
  @Prop label: string = '';
  @Prop count: number = 0;
  @Prop expanded: boolean = true;
  /** iOS ThreadListV2Section: a plain label + rule (Unsent); shelves get ThreadListV2ShelfHeader. */
  @Prop divider: boolean = false;
  @Prop pane: string = 'screen';
  @State pressed: boolean = false;

  onToggle: () => void = (): void => {};

  private isSidebarPane(): boolean {
    return this.pane === 'sidebar';
  }

  private horizontalPadding(): number {
    return this.isSidebarPane() ? 12 : 20;
  }

  build() {
    if (this.divider) {
      Row({ space: 10 }) {
        Text(this.label)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_TERTIARY);
        Divider()
          .strokeWidth('1px')
          .color(this.isSidebarPane() ? IosTheme.DRAWER_BORDER : IosTheme.BORDER)
          .layoutWeight(1);
      }
      .width('100%')
      .padding({ left: this.horizontalPadding(), right: this.horizontalPadding(), top: 16, bottom: 6 })
      .backgroundColor(this.isSidebarPane() ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG);
    } else {
      Row({ space: 8 }) {
        Text(this.label)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .maxLines(1)
          .layoutWeight(1)
          .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED);
        Text(String(this.count))
          .fontSize(13)
          .fontFeature('"tnum" on')
          .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED);
        Stack() {
          NativeIcon({
            name: NativeIcons.CHEVRON_DOWN,
            glyphSize: 12,
            color: this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED,
          });
        }
        .rotate({ angle: this.expanded ? 0 : -90 });
      }
      .width('100%')
      .constraintSize({ minHeight: 32 })
      .padding({ left: this.horizontalPadding(), right: this.horizontalPadding() })
      .alignItems(VerticalAlign.Center)
      .opacity(this.pressed ? 0.6 : 1)
      .backgroundColor(this.isSidebarPane() ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.pressed = true;
        } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
          this.pressed = false;
        }
      })
      .onClick(() => {
        this.onToggle();
      });
    }
  }
}

@Component
export struct ThreadListRowCard {
  @Prop thread: ThreadSummary | null = null;
  @Prop metadata: ThreadMetadata | null = null;
  @Prop fallbackHostLabel: string = '';
  @Prop showHostLine: boolean = false;
  @Prop variant: string = 'card';
  @Prop pane: string = 'screen';
  @Prop selected: boolean = false;
  @Prop showTrailingDivider: boolean = true;

  onSelect: () => void = (): void => {};
  onPin: () => void = (): void => {};
  onUnpin: () => void = (): void => {};
  onSettle: () => void = (): void => {};
  onUnsettle: () => void = (): void => {};
  onOpenSnooze: () => void = (): void => {};
  onUnsnooze: () => void = (): void => {};
  onMarkUnread: () => void = (): void => {};
  onOpenRename: () => void = (): void => {};
  onRegenerateTitle: () => void = (): void => {};
  onArchive: () => void = (): void => {};
  onRequestDelete: () => void = (): void => {};
  /** iOS row pull request badge press (thread-list-v2-items.tsx:1859-1862). */
  onOpenPullRequests: () => void = (): void => {};

  private pullRequestBadge(): ThreadPullRequestBadgeView | null {
    if (this.metadata === null) {
      return null;
    }
    return resolveThreadPullRequestBadge(threadPullRequestLinks(this.metadata.pullRequestsJson));
  }

  /** iOS thread-list-v2-items.tsx:2026–2073: independent state glyph and mono label. */
  @Builder
  private PullRequestBadge() {
    if (this.pullRequestBadge() !== null) {
      this.PullRequestBadgeContents(this.pullRequestBadge() as ThreadPullRequestBadgeView);
    }
  }

  @Builder
  private PullRequestBadgeContents(badge: ThreadPullRequestBadgeView) {
    Row({ space: 3 }) {
      NativeIcon({
        name: pullRequestBadgeIcon(threadPullRequestGlyph(badge.kind, badge.state, badge.isDraft)),
        glyphSize: 12,
        color: pullRequestBadgeTint(badge.state, badge.isDraft, this.mutedColor()),
      });
      Text(badge.label)
        .fontSize(12)
        .fontFamily('monospace')
        .fontColor(pullRequestBadgeTint(badge.state, badge.isDraft, this.mutedColor()));
    }
    .alignItems(VerticalAlign.Center)
    .padding({ left: 4, right: 2 })
    .accessibilityText(threadPullRequestBadgeActionLabel(badge))
    .onClick(() => {
      this.onOpenPullRequests();
    });
  }

  private safeTitle(): string {
    return this.thread !== null ? this.thread.title : '';
  }

  private projectLabel(): string {
    return this.metadata !== null ? this.metadata.projectLabel : '';
  }

  private lastErrorText(): string {
    return this.metadata !== null ? this.metadata.lastError : '';
  }

  private hostLabel(): string {
    const label: string = this.metadata !== null ? this.metadata.environmentLabel : '';
    if (label.length > 0) {
      return label;
    }
    return this.fallbackHostLabel.trim();
  }

  private isPinned(): boolean {
    return this.metadata !== null && this.metadata.isPinned;
  }

  private isSettled(): boolean {
    return this.metadata !== null && this.metadata.isSettled;
  }

  private isSnoozed(): boolean {
    return this.metadata !== null && this.metadata.isSnoozed;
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

  private providerIdentity(): ThreadListProviderPresentation | null {
    return this.metadata !== null ? this.metadata.providerIdentity : null;
  }

  private hasProvider(): boolean {
    return this.providerIdentity() !== null;
  }

  /** Pinned iOS agents slot: previous clipped glyphs, driver glyph, and optional instance badge/name. */
  @Builder
  private AgentIdentity(providers: ThreadListProviderPresentation) {
    Row({ space: 1 }) {
      ForEach(providers.earlier, (provider: ThreadListProviderVisual) => {
        Row() {
          ProviderIcon({ driver: provider.driver, iconUrl: provider.iconUrl, iconSize: 12 });
        }
        .width(5)
        .height(14)
        .clip(true)
        .justifyContent(FlexAlign.Start)
        .opacity(0.30)
        .accessibilityLevel('no');
      }, (provider: ThreadListProviderVisual): string => provider.instanceId);
      Stack({ alignContent: Alignment.BottomEnd }) {
        ProviderIcon({ driver: providers.current.driver, iconUrl: providers.current.iconUrl, iconSize: 14 })
          .opacity(0.60);
        if (providers.current.showBadge && providers.current.initials.length > 0) {
          Text(providers.current.initials)
            .height(12)
            .constraintSize({ minWidth: 12 })
            .padding({ left: 2, right: 2 })
            .fontSize(7)
            .fontWeight(FontWeight.Medium)
            .fontColor(providers.current.accentColor.length > 0
              ? providers.current.accentForeground : this.mutedColor())
            .textAlign(TextAlign.Center)
            .maxLines(1)
            .borderRadius(12)
            .border({ width: 1, color: this.rowBackground() })
            .backgroundColor(providers.current.accentColor.length > 0 ? providers.current.accentColor : IosTheme.CARD_BG)
            .translate({ x: 3, y: 3 })
            .accessibilityLevel('no');
        }
      }
      .height(14);
      if (providers.current.nameLabel.length > 0) {
        Text(providers.current.nameLabel)
          .padding({ left: 5 })
          .fontSize(12)
          .fontColor(this.mutedColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .constraintSize({ maxWidth: 140 });
      }
    }
    .alignItems(VerticalAlign.Center)
    .accessibilityText(providers.current.displayName);
  }

  /** The host line: the machine glyph plus the environment label, like iOS. */
  @Builder
  private HostLine() {
    Row({ space: 5 }) {
      NativeIcon({ name: NativeIcons.HOST, glyphSize: 12, color: this.mutedColor() });
      Text(this.hostLabel())
        .fontSize(13)
        .fontColor(this.mutedColor())
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: 200 });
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
    // iOS snoozed rows show the time until wake, not last activity (threadListV2.ts:562-565, 513-519).
    if (this.metadata !== null && this.metadata.isSnoozed && this.metadata.snoozedUntil.length > 0) {
      return snoozeWakeLabel(this.metadata.snoozedUntil);
    }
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

  /** Pinned rows keep a pin glyph before the time, like iOS. */
  @Builder
  private PinGlyph() {
    NativeIcon({ name: NativeIcons.PIN, glyphSize: 11, color: this.mutedColor() });
  }

  /** The status glyph: dashed ring while working, check when done, and so on. */
  @Builder
  private StatusGlyph() {
    NativeIcon({ name: resolveStatusIconName(this.statusKind()), glyphSize: 13, color: this.badgeColor() });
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

  /** Trailing slot: pin, badge or time. The agents slot is on the bottom line. */
  @Builder
  private TrailingSlot() {
    Row({ space: 4 }) {
      if (this.trailing().showPin) {
        this.PinGlyph();
      }
      if (this.trailing().showStatusIcon) {
        this.StatusGlyph();
        if (this.trailing().timeText.length > 0) {
          Text(this.trailing().timeText)
            .fontSize(13)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.badgeColor());
        }
      } else if (this.trailing().showBadge) {
        this.StatusGlyph();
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
    .constraintSize({ minWidth: this.isSidebarPane() ? 48 : 56, maxWidth: this.isSidebarPane() ? 92 : 112 })
    .height(23)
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

        this.PullRequestBadge();
        if (this.isSnoozed()) {
          NativeIcon({ name: NativeIcons.ALARM, glyphSize: 12, color: IosTheme.SKY });
        }
        Text(this.timeText())
          .fontSize(13)
          .fontColor(this.isSnoozed() ? IosTheme.SKY : this.mutedColor());
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      if ((this.showHostLine && this.hostLabel().length > 0) || this.hasProvider()) {
        Row({ space: 8 }) {
          if (this.showHostLine && this.hostLabel().length > 0) {
            Row() {
              this.HostLine();
            }
            .layoutWeight(1);
          } else {
            Blank().layoutWeight(1);
          }
          if (this.hasProvider()) {
            this.AgentIdentity(this.providerIdentity() as ThreadListProviderPresentation);
          }
        }
        .width('100%')
        .padding({ left: IosTheme.PROJECT_ICON_SIZE + IosTheme.PROJECT_ICON_GAP })
        .alignItems(VerticalAlign.Center);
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

  private hasRowSecondLine(): boolean {
    const hasErr: boolean = (this.rawStatusKind() === 'failed' || this.rawStatusKind() === 'limited') &&
      this.lastErrorText().length > 0;
    return hasErr || (this.showHostLine && this.hostLabel().length > 0) || this.hasProvider() ||
      this.pullRequestBadge() !== null;
  }

  @Builder
  private CardRow() {
    Column({ space: 3 }) {
      Row({ space: IosTheme.PROJECT_ICON_GAP }) {
        Column() {
          this.ProjectAvatar(false);
        }
        .height(23)
        .justifyContent(FlexAlign.Center);

        // Mobile default row layout is "title:wrap" -> two lines (threadRowLayout.ts:107-108,
        // thread-list-v2-items.tsx:2459-2463); icon and trailing items stay on the first line.
        Text(this.safeTitle())
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.rowForegroundColor())
          .lineHeight(23)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1);

        this.TrailingSlot();
      }
      .width('100%')
      .alignItems(VerticalAlign.Top);

      if (this.hasRowSecondLine()) {
        Row({ space: 8 }) {
          if ((this.rawStatusKind() === 'failed' || this.rawStatusKind() === 'limited') && this.lastErrorText().length > 0) {
            Text(this.lastErrorText())
              .fontSize(13)
              .fontColor(this.rawStatusKind() === 'limited' ? IosTheme.WARNING_FG : IosTheme.DANGER_FG)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1);
          } else if (this.showHostLine && this.hostLabel().length > 0) {
            Row() {
              this.HostLine();
            }
            .layoutWeight(1);
          } else {
            Blank().layoutWeight(1);
          }

          this.PullRequestBadge();
          if (this.hasProvider()) {
            this.AgentIdentity(this.providerIdentity() as ThreadListProviderPresentation);
          }
        }
        .width('100%')
        .padding({ left: IosTheme.PROJECT_ICON_SIZE + IosTheme.PROJECT_ICON_GAP })
        .alignItems(VerticalAlign.Center);
      }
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

  // iOS threadRuntimeCanArchive (packages/client-runtime/src/state/models.ts:174-181).
  private runtimeCanArchive(): boolean {
    const thread: ThreadSummary | null = this.thread;
    if (thread === null) {
      return true;
    }
    if (thread.runtimeStatus === 'queued') {
      return thread.activeRunId.length === 0;
    }
    return thread.runtimeStatus !== 'preparing' && thread.runtimeStatus !== 'starting' &&
      thread.runtimeStatus !== 'running';
  }

  // iOS secondaryMetaItems: Mark unread only after a completed run (thread-list-v2-items.tsx:1476-1480).
  private canMarkUnread(): boolean {
    return this.thread !== null && this.thread.latestRunCompletedAt.length > 0 && this.runtimeCanArchive();
  }

  private copyThreadId(): void {
    const id: string = this.thread !== null ? this.thread.id : '';
    if (id.length === 0) {
      return;
    }
    const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, id);
    pasteboard.getSystemPasteboard().setData(data).then(() => {
      try {
        this.getUIContext().getPromptAction().showToast({ message: 'Copied' });
      } catch (_caught) {
        // A toast is best-effort feedback.
      }
    }).catch(() => {});
  }

  // iOS "More" submenu (packages/client-runtime/src/state/threadListV2.ts layoutThreadListV2RowMenuActions):
  // secondary meta, then trailing copy actions and Archive.
  @Builder
  private MoreContextMenu() {
    Menu() {
      if (this.canMarkUnread()) {
        MenuItem({ content: 'Mark unread' })
          .onClick(() => {
            this.onMarkUnread();
          });
      }
      MenuItem({ content: 'Regenerate title' })
        .onClick(() => {
          this.onRegenerateTitle();
        });
      MenuItem({ content: 'Copy thread ID' })
        .onClick(() => {
          this.copyThreadId();
        });
      MenuItem({ content: 'Archive' })
        .onClick(() => {
          this.onArchive();
        });
    }
  }

  // iOS row menu (thread-list-v2-items.tsx:1572-1630): primary state action, Snooze, Pin, Rename, More, Delete.
  @Builder
  private RowContextMenu() {
    Menu() {
      if (this.isSnoozed()) {
        MenuItem({ content: 'Wake thread' })
          .onClick(() => {
            this.onUnsnooze();
          });
      } else if (this.isSettled()) {
        MenuItem({ content: 'Un-settle' })
          .onClick(() => {
            this.onUnsettle();
          });
      } else {
        MenuItem({ content: 'Settle' })
          .onClick(() => {
            this.onSettle();
          });
        MenuItem({ content: 'Snooze' })
          .onClick(() => {
            this.onOpenSnooze();
          });
      }
      if (!this.isSnoozed()) {
        MenuItem({ content: this.isPinned() ? 'Unpin' : 'Pin' })
          .onClick(() => {
            if (this.isPinned()) {
              this.onUnpin();
            } else {
              this.onPin();
            }
          });
      }
      MenuItem({ content: 'Rename' })
        .onClick(() => {
          this.onOpenRename();
        });
      MenuItem({ content: 'More', builder: (): void => this.MoreContextMenu() });
      MenuItem({ content: 'Delete' })
        .contentFontColor(IosTheme.DANGER_FG)
        .onClick(() => {
          this.onRequestDelete();
        });
    }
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
    .bindContextMenu(this.RowContextMenu, ResponseType.LongPress)
    .onClick(() => {
      this.onSelect();
    });
  }
}

@Component
export struct UnsentDraftRowCard {
  @Prop draft: UnsentTaskDraft | null = null;
  @Prop fallbackHostLabel: string = '';
  @Prop pane: string = 'screen';
  @Prop showTrailingDivider: boolean = true;

  onSelect: () => void = (): void => {};
  onDiscard: () => void = (): void => {};

  private isSidebarPane(): boolean {
    return this.pane === 'sidebar';
  }

  private projectTitle(): string {
    return this.draft !== null ? this.draft.projectTitle.trim() : '';
  }

  private previewText(): string {
    if (this.draft === null) {
      return '';
    }
    const text: string = this.draft.text.trim();
    if (text.length > 0) {
      return text;
    }
    const project: string = this.projectTitle();
    return project.length > 0 ? project : 'Untitled draft';
  }

  private avatarSeed(): string {
    const project: string = this.projectTitle();
    return project.length > 0 ? project : 'Draft';
  }

  private avatarInitial(): string {
    const seed: string = this.avatarSeed().trim();
    return seed.length > 0 ? seed.substring(0, 1).toUpperCase() : 'D';
  }

  private hostLabel(): string {
    return this.fallbackHostLabel.trim();
  }

  private timeText(): string {
    if (this.draft === null || this.draft.updatedAtMs <= 0) {
      return '';
    }
    return formatRelativeTimeLabel(new Date(this.draft.updatedAtMs).toISOString());
  }

  private rowPadding(): Padding {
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
  private DraftContextMenu() {
    Menu() {
      // iOS DRAFT_TASK_MENU_ACTIONS (thread-list-v2-items.tsx:774-781).
      MenuItem({ content: 'Discard' })
        .contentFontColor(IosTheme.DANGER_FG)
        .onClick(() => {
          this.onDiscard();
        });
    }
  }

  build() {
    Column() {
      Column({ space: 4 }) {
        Row({ space: IosTheme.PROJECT_ICON_GAP }) {
          Column() {
            Stack({ alignContent: Alignment.Center }) {
              Text(this.avatarInitial())
                .fontSize(11)
                .fontWeight(FontWeight.Bold)
                .fontColor(resolveAvatarTextColor(this.avatarSeed()));
            }
            .width(IosTheme.PROJECT_ICON_SIZE)
            .height(IosTheme.PROJECT_ICON_SIZE)
            .borderRadius(6)
            .backgroundColor(resolveAvatarBgColor(this.avatarSeed()));
          }
          .height(22)
          .justifyContent(FlexAlign.Center);

          Text(this.previewText())
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG : IosTheme.FOREGROUND)
            .lineHeight(22)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1);

          Row({ space: 4 }) {
            NativeIcon({ name: NativeIcons.COMPOSE, glyphSize: 13, color: IosTheme.AMBER });
            Text('Draft')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
              .fontColor(IosTheme.AMBER);
          }
          .height(22)
          .alignItems(VerticalAlign.Center);
        }
        .width('100%')
        .alignItems(VerticalAlign.Top);

        if (this.hostLabel().length > 0 || this.projectTitle().length > 0 || this.timeText().length > 0) {
          Row({ space: 6 }) {
            if (this.hostLabel().length > 0) {
              Row({ space: 5 }) {
                NativeIcon({
                  name: NativeIcons.HOST,
                  glyphSize: 12,
                  color: this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_TERTIARY,
                });
                Text(this.hostLabel())
                  .fontSize(13)
                  .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_TERTIARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .constraintSize({ maxWidth: 180 });
              }
              .alignItems(VerticalAlign.Center);
            } else if (this.projectTitle().length > 0) {
              Text(this.projectTitle())
                .fontSize(13)
                .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_TERTIARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis });
            }
            Blank();
            if (this.timeText().length > 0) {
              Text(this.timeText())
                .fontSize(13)
                .fontColor(this.isSidebarPane() ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_TERTIARY);
            }
          }
          .width('100%')
          .padding({ left: IosTheme.PROJECT_ICON_SIZE + IosTheme.PROJECT_ICON_GAP });
        }
      }
      .width('100%')
      .constraintSize({ minHeight: this.isSidebarPane() ? IosTheme.SIDEBAR_ROW_MIN_HEIGHT : IosTheme.CARD_ROW_MIN_HEIGHT })
      .padding(this.rowPadding());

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
    .backgroundColor(this.isSidebarPane() ? IosTheme.DRAWER_BG : IosTheme.SCREEN_BG)
    .bindContextMenu(this.DraftContextMenu, ResponseType.LongPress)
    .onClick(() => {
      this.onSelect();
    });
  }
}

@Component
export struct ThreadListShowMoreRow {
  @Prop hiddenCount: number = 0;
  @Prop pane: string = 'screen';
  @State pressed: boolean = false;

  onPress: () => void = (): void => {};

  /** iOS ThreadListV2ShowMoreRow: the label names the next page, min(hidden, 25). */
  private nextPageCount(): number {
    return Math.min(this.hiddenCount, 25);
  }

  build() {
    Row({ space: 10 }) {
      NativeIcon({
        name: NativeIcons.CHEVRON_DOWN,
        glyphSize: 14,
        color: this.pane === 'sidebar' ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED,
      });
      Text('Show ' + this.nextPageCount() + ' more')
        .fontSize(14)
        .layoutWeight(1)
        .fontColor(this.pane === 'sidebar' ? IosTheme.DRAWER_FG_MUTED : IosTheme.FOREGROUND_MUTED);
    }
    .width('100%')
    .constraintSize({ minHeight: 36 })
    .padding({ left: this.pane === 'sidebar' ? 12 : 20, right: this.pane === 'sidebar' ? 12 : 20 })
    .alignItems(VerticalAlign.Center)
    .opacity(this.pressed ? 0.6 : 1)
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .accessibilityText('Show ' + this.nextPageCount() + (this.nextPageCount() === 1 ? ' more settled thread' : ' more settled threads'))
    .onClick(() => {
      this.onPress();
    });
  }
}
