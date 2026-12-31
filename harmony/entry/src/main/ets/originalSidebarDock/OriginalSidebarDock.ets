import { ComponentBuilderContext, Descriptor, RNComponentContext, RNOHPackage, RNViewBase } from '@rnoh/react-native-openharmony';
import { ViewManagerAdapter_T3NativeControls_SidebarTabBar as NativeSidebar } from './generated/components/ViewManagerAdapter_T3NativeControls_SidebarTabBar';
import { DockPlan, DockWire, DOCK_ROW_VP, DOCK_TARGET_VP, controlledTab, dockAvoidanceOverlap, dockLabel, dockThemeColor, knownDockTab,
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
      this.showsComposeForCurrentTab(), this.dock.compact);
    if (this.bottomOverlap !== overlay) this.bottomOverlap = overlay;
    if (next?.tabsWidth !== this.plan?.tabsWidth || next?.eachWidth !== this.plan?.eachWidth ||
      next?.composeSlot !== this.plan?.composeSlot || next?.scrolls !== this.plan?.scrolls ||
      next?.vertical !== this.plan?.vertical) this.plan = next;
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

  private showsComposeForCurrentTab(): boolean {
    return this.dock.showsCompose && this.dock.selectedTab === 'threads';
  }

  private onNativeCompose(): void {
    if (this.canEmit() !== undefined && this.showsComposeForCurrentTab() && (this.plan?.composeSlot ?? 0) > 0) {
      new NativeSidebar.EventEmitter(this.ctx.rnInstance, this.tag).emit('compose', new ComposeEvent());
    }
  }

  private tabColor(tab: string): number {
    return dockThemeColor(this.dock.selectedTab === tab, this.dock.selectedColor, this.dock.appearance);
  }

  private isDark(): boolean {
    return this.dock.appearance === 'dark';
  }

  private pillBg(): string {
    return this.isDark() ? '#D91E2024' : '#E6FFFFFF';
  }

  private pillBorder(): string {
    return this.isDark() ? '#33FFFFFF' : '#1F000000';
  }

  private pillShadow(): string {
    return this.isDark() ? '#59000000' : '#1F000000';
  }

  private activeTabBg(): string {
    return this.isDark() ? '#2BFFFFFF' : '#14000000';
  }

  private outerMargin(): number {
    return this.dock.compact ? 12 : 16;
  }

  private composeGap(): number {
    return (this.plan?.composeSlot ?? 0) > 0 ? 10 : 0;
  }

  private pillWidth(): number {
    const composeDiameter = (this.plan?.composeSlot ?? 0) > 0 ? DOCK_ROW_VP : 0;
    return Math.max(44, this.boxWidth - this.outerMargin() * 2 - this.composeGap() - composeDiameter);
  }

  private pillTabWidth(): number {
    const count = Math.max(1, this.dock.tabs.length);
    return Math.max(40, (this.pillWidth() - 8) / count);
  }

  private floatingLift(): number {
    const desired = this.bottomOverlap + 6;
    return this.boxHeight >= DOCK_ROW_VP + desired ? desired : this.bottomOverlap;
  }

  private tabSvgResource(tab: string, selected: boolean): Resource | undefined {
    if (tab === 'threads') return selected ? $r('app.media.t3_tab_threads_fill') : $r('app.media.t3_tab_threads');
    if (tab === 'pullRequests') return $r('app.media.t3_tab_pull_request');
    if (tab === 'usage') return $r('app.media.t3_tab_usage');
    if (tab === 'settings') return selected ? $r('app.media.t3_tab_settings_fill') : $r('app.media.t3_tab_settings');
    return undefined;
  }

  private horizontalBackdropColors(): Array<[ResourceColor, number]> {
    return this.isDark()
      ? [['#000F0F10', 0.0], ['#CC0F0F10', 0.28], ['#F70F0F10', 0.52], ['#FF0F0F10', 0.72], ['#FF0F0F10', 1.0]]
      : [['#00FFFFFF', 0.0], ['#CCFFFFFF', 0.28], ['#F7FFFFFF', 0.52], ['#FFFFFFFF', 0.72], ['#FFFFFFFF', 1.0]];
  }

  @Builder
  private tabItem(tab: string): void {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      Stack({ alignContent: Alignment.Center }) {
        if (this.tabSvgResource(tab, this.dock.selectedTab === tab) !== undefined) {
          Image(this.tabSvgResource(tab, this.dock.selectedTab === tab) as Resource)
            .width(22).height(22).objectFit(ImageFit.Contain)
            .fillColor(colorText(this.tabColor(tab)))
            .accessibilityLevel('no')
        } else if (tab === 'issues') {
          Image($r('app.media.t3_sidebar_dock_issue'))
            .width(22).height(22).objectFit(ImageFit.Contain)
            .colorFilter(new ColorFilter(templatePngTint(this.tabColor(tab))))
            .accessibilityLevel('no')
        } else {
          SymbolGlyph(harmonySymbol(tab, this.dock.selectedTab === tab))
            .fontSize(22).fontColor([colorText(this.tabColor(tab))]).accessibilityLevel('no')
        }
      }
      .width(Math.max(36, this.pillTabWidth() - 4))
      .height(DOCK_ROW_VP - 8)
      .borderRadius((DOCK_ROW_VP - 8) / 2)
      .backgroundColor(this.dock.selectedTab === tab ? this.activeTabBg() : Color.Transparent)
      .animation({ duration: 200, curve: Curve.EaseOut })
    }
    .id('workspace-tab-' + tab)
    .width(this.pillTabWidth()).height(DOCK_ROW_VP)
    .backgroundColor(Color.Transparent)
    .accessibilityText(dockLabel(tab)).accessibilitySelected(this.dock.selectedTab === tab)
    .onClick((): void => { this.onNativeTab(tab); })
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Stack({ alignContent: this.plan !== null && this.plan.vertical ? Alignment.BottomEnd : Alignment.BottomStart }) {
        if (this.plan !== null && this.plan.vertical) {
          Column({ space: 10 }) {
            if (this.plan.composeSlot > 0) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(22)
                  .fontColor([colorText(dockThemeColor(false, undefined, this.dock.appearance))])
                  .accessibilityLevel('no')
              }
              .id('workspace-compose-vertical').width(DOCK_ROW_VP).height(DOCK_ROW_VP)
              .backgroundColor(this.pillBg())
              .backgroundBlurStyle(BlurStyle.Thin)
              .border({ width: 1, color: this.pillBorder() })
              .shadow({ radius: 18, color: this.pillShadow(), offsetX: 0, offsetY: 6 })
              .accessibilityText('New chat')
              .onClick((): void => { this.onNativeCompose(); })
            }
            Scroll() {
              Column({ space: 4 }) {
                ForEach(this.dock.tabs, (tab: string): void => {
                  Button({ type: ButtonType.Normal, stateEffect: true }) {
                    Stack({ alignContent: Alignment.Center }) {
                      if (this.tabSvgResource(tab, this.dock.selectedTab === tab) !== undefined) {
                        Image(this.tabSvgResource(tab, this.dock.selectedTab === tab) as Resource)
                          .width(22).height(22).objectFit(ImageFit.Contain)
                          .fillColor(colorText(this.tabColor(tab)))
                          .accessibilityLevel('no')
                      } else if (tab === 'issues') {
                        Image($r('app.media.t3_sidebar_dock_issue'))
                          .width(22).height(22).objectFit(ImageFit.Contain)
                          .colorFilter(new ColorFilter(templatePngTint(this.tabColor(tab))))
                          .accessibilityLevel('no')
                      } else {
                        SymbolGlyph(harmonySymbol(tab, this.dock.selectedTab === tab))
                          .fontSize(22).fontColor([colorText(this.tabColor(tab))]).accessibilityLevel('no')
                      }
                    }
                    .width(DOCK_ROW_VP - 8).height(DOCK_TARGET_VP)
                    .borderRadius((DOCK_ROW_VP - 8) / 2)
                    .backgroundColor(this.dock.selectedTab === tab ? this.activeTabBg() : Color.Transparent)
                    .animation({ duration: 200, curve: Curve.EaseOut })
                  }
                  .id('workspace-tab-' + tab)
                  .width(DOCK_ROW_VP).height(DOCK_TARGET_VP + 4)
                  .backgroundColor(Color.Transparent)
                  .accessibilityText(dockLabel(tab)).accessibilitySelected(this.dock.selectedTab === tab)
                  .onClick((): void => { this.onNativeTab(tab); })
                }, (tab: string): string => tab)
              }
              .width(DOCK_ROW_VP)
              .padding({ top: 4, bottom: 4 })
            }
            .width(DOCK_ROW_VP)
            .constraintSize({ maxHeight: Math.max(DOCK_ROW_VP, this.boxHeight - this.floatingLift() - (this.plan.composeSlot > 0 ? DOCK_ROW_VP + 10 : 0) - 8) })
            .scrollable(this.plan.scrolls ? ScrollDirection.Vertical : ScrollDirection.None)
            .scrollBar(BarState.Off)
            .clip(true)
            .borderRadius(DOCK_ROW_VP / 2)
            .backgroundColor(this.pillBg())
            .backgroundBlurStyle(BlurStyle.Thin)
            .border({ width: 1, color: this.pillBorder() })
            .shadow({ radius: 18, color: this.pillShadow(), offsetX: 0, offsetY: 6 })
            if (this.floatingLift() > 0) {
              Blank().width(1).height(this.floatingLift())
                .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
            }
          }
          .padding({ right: 8 })
          .hitTestBehavior(HitTestMode.Transparent)
        } else if (this.plan !== null) {
          Column() {
            Row({ space: this.composeGap() }) {
              Scroll() {
                Row() {
                  ForEach(this.dock.tabs, (tab: string): void => { this.tabItem(tab); }, (tab: string): string => tab)
                }.height(DOCK_ROW_VP).padding({ left: 4, right: 4 })
              }
              .width(this.pillWidth()).height(DOCK_ROW_VP)
              .borderRadius(DOCK_ROW_VP / 2)
              .backgroundColor(this.pillBg())
              .backgroundBlurStyle(BlurStyle.Thin)
              .border({ width: 1, color: this.pillBorder() })
              .shadow({ radius: 18, color: this.pillShadow(), offsetX: 0, offsetY: 6 })
              .scrollable(this.pillTabWidth() * this.dock.tabs.length > this.pillWidth() - 7.9 ? ScrollDirection.Horizontal : ScrollDirection.None)
              .scrollBar(BarState.Off).clip(true)
              if (this.plan.composeSlot > 0) {
                Button({ type: ButtonType.Circle, stateEffect: true }) {
                  SymbolGlyph($r('sys.symbol.square_and_pencil')).fontSize(22)
                    .fontColor([colorText(dockThemeColor(false, undefined, this.dock.appearance))])
                    .accessibilityLevel('no')
                }
                .id('workspace-compose').width(DOCK_ROW_VP).height(DOCK_ROW_VP)
                .backgroundColor(this.pillBg())
              .backgroundBlurStyle(BlurStyle.Thin)
                .border({ width: 1, color: this.pillBorder() })
                .shadow({ radius: 18, color: this.pillShadow(), offsetX: 0, offsetY: 6 })
                .accessibilityText('New chat')
                .onClick((): void => { this.onNativeCompose(); })
              }
            }
            .height(DOCK_ROW_VP).width('100%')
            .padding({ left: this.outerMargin(), right: this.outerMargin() })
            .justifyContent(FlexAlign.SpaceBetween)
            .alignItems(VerticalAlign.Center)
            if (this.floatingLift() > 0) {
              Blank().width('100%').height(this.floatingLift())
                .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
            }
          }
          .width('100%')
          .padding({ top: 18 })
          .linearGradient({
            direction: GradientDirection.Bottom,
            colors: this.horizontalBackdropColors()
          })
          .hitTestBehavior(HitTestMode.Transparent)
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
