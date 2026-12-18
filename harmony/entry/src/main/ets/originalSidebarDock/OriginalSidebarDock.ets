import { ComponentBuilderContext, Descriptor, RNComponentContext, RNOHPackage, RNViewBase } from '@rnoh/react-native-openharmony';
import { ViewManagerAdapter_T3NativeControls_SidebarTabBar as NativeSidebar } from './generated/components/ViewManagerAdapter_T3NativeControls_SidebarTabBar';
import { DockPlan, DockWire, DOCK_ROW_VP, controlledTab, dockAvoidanceOverlap, dockLabel, dockThemeColor, knownDockTab,
  liveDockShape, normalizeDockTabs, planNativeDock, templatePngTint } from './SidebarDockPolicy';

class DockEvent {
  public readonly tab: string;
  constructor(tab: string) { this.tab = tab; }
}
class ComposeEvent {}
class DockProps implements DockWire {
  public tabs: string[] = [];
  public selectedTab: string = '';
  public selectedColor: number | undefined = undefined;
  public appearance: string = 'light';
  public showsCompose: boolean = false;
  public compact: boolean = false;
}

function fromDescriptor(d: NativeSidebar.Descriptor): DockProps {
  const p = d.rawProps;
  const out = new DockProps();
  out.tabs = normalizeDockTabs(Array.from(p.tabs ?? []));
  out.selectedTab = controlledTab(out.tabs, p.selectedTab ?? '');
  out.selectedColor = p.selectedColor;
  out.appearance = p.appearance === 'dark' ? 'dark' : 'light';
  out.showsCompose = p.showsCompose === true;
  out.compact = p.compact === true;
  return out;
}

function colorText(argb: number): string {
  return '#' + (argb >>> 0).toString(16).padStart(8, '0');
}

function harmonySymbol(tab: string, selected: boolean): Resource {
  switch (tab) {
    case 'threads': return selected ? $r('sys.symbol.message_fill') : $r('sys.symbol.message');
    case 'workflows': return $r('sys.symbol.arrow_triangle_merge');
    case 'usage': return $r('sys.symbol.histogram');
    default: return $r('sys.symbol.gearshape');
  }
}

@Component
struct OriginalHarmonySidebarDock {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private dock: DockProps = new DockProps();
  @State private plan: DockPlan | null = null;
  @State private bottomOverlap: number = 0;
  private boxWidth: number = 0;
  private boxHeight: number = 0;
  private mounted: boolean = false;
  private parentInsetsReady: boolean = false;
  private stopProps?: () => void;
  private stopSafeArea?: () => void;
  private positionRetry: number = -1;

  aboutToAppear(): void {
    this.mounted = true;
    this.stopProps = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (_: Descriptor): void => {
      this.syncDock();
    });
    const provider = this.ctx.safeAreaInsetsProvider;
    this.stopSafeArea = provider.eventEmitter.subscribe('SAFE_AREA_INSETS_CHANGE', (): void => {
      this.parentInsetsReady = true;
      this.updateGeometry(true);
    });
    provider.ready.then((): void => {
      if (!this.mounted) return;
      this.parentInsetsReady = true;
      this.updateGeometry(true);
    });
    this.syncDock();
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.parentInsetsReady = false;
    this.stopProps?.();
    this.stopSafeArea?.();
    this.stopProps = undefined;
    this.stopSafeArea = undefined;
    if (this.positionRetry !== -1) clearTimeout(this.positionRetry);
    this.positionRetry = -1;
  }

  private scope(): NativeSidebar.Descriptor | undefined {
    const reg = this.ctx.descriptorRegistry;
    if (!this.mounted || (reg.getDescriptor(this.tag) === undefined)) return undefined;
    const d = reg.getDescriptor<NativeSidebar.Descriptor>(this.tag);
    // The original Expo SidebarTabBar is a data-only view, not a container.
    return d.type === NativeSidebar.NAME && d.tag === this.tag && d.childrenTags.length === 0 ? d : undefined;
  }

  private syncDock(): void {
    const d = this.scope();
    if (d === undefined) {
      this.plan = null;
      return;
    }
    const props = fromDescriptor(d);
    if (!liveDockShape(this.dock, props)) this.dock = props;
    this.updateGeometry(true);
  }

  private measuredWindowY(): number {
    try {
      // onAreaChange globalPosition is page-relative. Use our own attached
      // FrameNode's window coordinates with RNOH's real same-window height.
      const local = this.getUIContext().getFrameNodeById(this.geometryId());
      return local === null ? Number.NaN : Number(local.getPositionToWindow().y);
    } catch (_) {
      return Number.NaN;
    }
  }

  private geometryId(): string {
    return 't3-original-sidebar-dock:' + this.ctx.rnInstance.getId() + ':' + this.tag;
  }

  private updateGeometry(retryPosition: boolean): void {
    if (!this.mounted || !this.scope() || this.boxWidth <= 0 || this.boxHeight <= 0) {
      this.plan = null;
      return;
    }
    const windowPx = this.ctx.getDisplayMetrics().windowPhysicalPixels;
    const bottom = this.parentInsetsReady ? this.ctx.safeAreaInsetsProvider.safeAreaInsets.bottom : 0;
    const measured = dockAvoidanceOverlap(this.measuredWindowY(), this.boxHeight,
      windowPx.height / windowPx.scale, bottom);
    const overlay = measured !== null ? measured : Math.min(Math.max(0, bottom), Math.max(0, this.boxHeight - DOCK_ROW_VP));
    if (measured === null && retryPosition && this.positionRetry === -1) {
      this.positionRetry = setTimeout((): void => {
        this.positionRetry = -1;
        this.updateGeometry(false);
      }, 0);
    }
    const next = planNativeDock(this.boxWidth, this.boxHeight, overlay, this.dock.tabs.length,
      this.dock.showsCompose, this.dock.compact);
    if (this.bottomOverlap !== overlay) this.bottomOverlap = overlay;
    if (next?.tabsWidth !== this.plan?.tabsWidth || next?.eachWidth !== this.plan?.eachWidth ||
      next?.composeSlot !== this.plan?.composeSlot || next?.scrolls !== this.plan?.scrolls) this.plan = next;
  }

  private canEmit(): NativeSidebar.Descriptor | undefined {
    const live = this.scope();
    return this.plan !== null && live !== undefined && liveDockShape(this.dock, fromDescriptor(live)) ? live : undefined;
  }

  private onNativeTab(tab: string): void {
    const live = this.canEmit();
    if (live !== undefined && knownDockTab(tab) && this.dock.tabs.indexOf(tab) !== -1) {
      // No speculative selection, command or route write here. The actual
      // original Expo callback owns navigation, including repeated taps.
      new NativeSidebar.EventEmitter(this.ctx.rnInstance, this.tag).emit('selectionChange', new DockEvent(tab));
    }
  }

  private onNativeCompose(): void {
    if (this.canEmit() !== undefined && this.dock.showsCompose && (this.plan?.composeSlot ?? 0) > 0) {
      new NativeSidebar.EventEmitter(this.ctx.rnInstance, this.tag).emit('compose', new ComposeEvent());
    }
  }

  private tabColor(tab: string): number {
    return dockThemeColor(this.dock.selectedTab === tab, this.dock.selectedColor, this.dock.appearance);
  }

  @Builder
  private tabItem(tab: string): void {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      if (tab === 'pullRequests') {
        Image($r('app.media.t3_sidebar_dock_pull_request'))
          .width(24).height(24).objectFit(ImageFit.Contain)
          .colorFilter(new ColorFilter(templatePngTint(this.tabColor(tab))))
          .accessibilityLevel('no')
      } else if (tab === 'issues') {
        Image($r('app.media.t3_sidebar_dock_issue'))
          .width(24).height(24).objectFit(ImageFit.Contain)
          .colorFilter(new ColorFilter(templatePngTint(this.tabColor(tab))))
          .accessibilityLevel('no')
      } else {
        SymbolGlyph(harmonySymbol(tab, this.dock.selectedTab === tab))
          .fontSize(24).fontColor([colorText(this.tabColor(tab))]).accessibilityLevel('no')
      }
    }
    .id('workspace-tab-' + tab)
    .width(this.plan?.eachWidth ?? 0).height(DOCK_ROW_VP)
    .backgroundColor(Color.Transparent)
    .accessibilityText(dockLabel(tab)).accessibilitySelected(this.dock.selectedTab === tab)
    .onClick((): void => { this.onNativeTab(tab); })
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack({ alignContent: Alignment.BottomStart }) {
        if (this.plan !== null) {
          Column() {
            Row() {
              Scroll() {
                Row() {
                  ForEach(this.dock.tabs, (tab: string): void => { this.tabItem(tab); }, (tab: string): string => tab)
                }.height(DOCK_ROW_VP)
              }
              .width(this.plan.tabsWidth).height(DOCK_ROW_VP)
              .scrollable(this.plan.scrolls ? ScrollDirection.Horizontal : ScrollDirection.None)
              .scrollBar(BarState.Off).clip(true)
              if (this.plan.composeSlot > 0) {
                Row() {
                  Button({ type: ButtonType.Normal, stateEffect: true }) {
                    SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(24)
                      .fontColor([colorText(dockThemeColor(false, undefined, this.dock.appearance))])
                      .accessibilityLevel('no')
                  }
                  .id('workspace-compose').width(48).height(48)
                  .backgroundColor(Color.Transparent).accessibilityText('New chat')
                  .onClick((): void => { this.onNativeCompose(); })
                }.width(this.plan.composeSlot).height(DOCK_ROW_VP).justifyContent(FlexAlign.Center)
              }
            }
            .height(DOCK_ROW_VP).width('100%')
            .backgroundColor(this.dock.appearance === 'dark' ? '#FF202124' : '#FFF5F6F8')
            if (this.bottomOverlap > 0) {
              Blank().width('100%').height(this.bottomOverlap)
                .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
            }
          }.width('100%').hitTestBehavior(HitTestMode.Transparent)
        }
      }
      .id(this.geometryId()).width('100%').height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
      .onAreaChange((_old: Area, area: Area): void => {
        this.boxWidth = Number(area.width);
        this.boxHeight = Number(area.height);
        this.updateGeometry(true);
      })
    }
  }
}

@Builder function buildSidebarDock(ctx: ComponentBuilderContext): void {
  OriginalHarmonySidebarDock({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}

export class OriginalSidebarDockPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const rows: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    rows.set(NativeSidebar.NAME, wrapBuilder(buildSidebarDock));
    return rows;
  }
}
