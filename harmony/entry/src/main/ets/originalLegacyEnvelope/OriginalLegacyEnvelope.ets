/*
 * Narrow Harmony counterpart for the original T3 legacy presentation envelope.
 * Navigation/NavDestination and the genuine RNOH ContentSlot attachment follow
 * CPF-RN rntpc_react-native-screens 5f423586910ac0ea548547995184ba1b6a081bf9.
 * See THIRD-PARTY-LICENSES.txt for the upstream MIT notice.
 */
import { ComponentBuilderContext, Descriptor, RNOHPackage, RNComponentContext, RNViewBase } from '@rnoh/react-native-openharmony';
import { Content } from '@ohos.arkui.node';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { LegacyHeaderInput, LegacyRoute, LegacyRouteRow, legacyRoutePlan, matchedPrefix, supportedLegacyHeader, wantsLegacyHeaderBack } from './LegacyEnvelopePolicy';
import { RNSScreen } from './generated/components/RNSScreen';
import { RNSScreenStack } from './generated/components/RNSScreenStack';
import { RNSScreenStackHeaderConfig } from './generated/components/RNSScreenStackHeaderConfig';
import { RNSScreenStackHeaderSubview } from './generated/components/RNSScreenStackHeaderSubview';

class EmptyLegacyEvent {}
class HeaderHeightEvent {
  public headerHeight: number;
  constructor(height: number) { this.headerHeight = height; }
}
class BodyViewport {
  public bodyWidth: number;
  public bodyHeight: number;
  public measureSequence: number;
  constructor(width: number, height: number, sequence: number) {
    this.bodyWidth = width;
    this.bodyHeight = height;
    this.measureSequence = sequence;
  }
}
type RNSScreenWithBody = Descriptor<'RNSScreen', RNSScreen.Props, BodyViewport, RNSScreen.RawProps>;
type HeaderDescriptor = RNSScreenStackHeaderConfig.Descriptor;
type TagSubscription = () => void;
type NativeTopCheck = (route: LegacyRoute) => boolean;
type NativePathDepth = () => number;

interface ResolvedSheetSpec {
  detents: number[];
  initialIndex: number;
  grabberVisible: boolean;
  contentBgColor: string;
}

class LegacyDestinationSlot {
  public identity: LegacyRoute;
  public content: Content;
  public isFullScreen: boolean;
  public sheetDetents: number[];
  public initialDetentIndex: number;
  public grabberVisible: boolean;
  public contentBgColor: string;
  constructor(
    identity: LegacyRoute,
    content: Content,
    isFullScreen: boolean = false,
    sheetDetents: number[] = [0.8],
    initialDetentIndex: number = 0,
    grabberVisible: boolean = true,
    contentBgColor: string = '',
  ) {
    this.identity = identity;
    this.content = content;
    this.isFullScreen = isFullScreen;
    this.sheetDetents = sheetDetents;
    this.initialDetentIndex = initialDetentIndex;
    this.grabberVisible = grabberVisible;
    this.contentBgColor = contentBgColor;
  }
}

function resolveSheetSpec(raw: Object | undefined): ResolvedSheetSpec {
  const parsedDetents: number[] = [];
  let initialIndex: number = 0;
  let grabberVisible: boolean = true;
  let contentBgColor: string = '';

  if (raw && typeof raw === 'object') {
    const rawRecord = raw as Record<string, Object>;
    const detents: Object | undefined = rawRecord['sheetAllowedDetents'];
    if (Array.isArray(detents)) {
      const arr = detents as Object[];
      for (let i = 0; i < arr.length; i++) {
        const v: Object = arr[i];
        if (typeof v === 'number' && Number.isFinite(v) && v > 0) {
          parsedDetents.push(v >= 0.99 ? 1.0 : Math.max(0.25, Math.min(0.98, v)));
        }
      }
    }
    const rawInitIdx: Object | undefined = rawRecord['sheetInitialDetentIndex'];
    if (typeof rawInitIdx === 'number' && Number.isFinite(rawInitIdx) && rawInitIdx >= 0) {
      initialIndex = Math.floor(rawInitIdx);
    }
    if (rawRecord['sheetGrabberVisible'] === false) {
      grabberVisible = false;
    }
    const contentStyle: Object | undefined = rawRecord['contentStyle'];
    if (contentStyle && typeof contentStyle === 'object') {
      const csRec = contentStyle as Record<string, Object>;
      if (typeof csRec['backgroundColor'] === 'string' && csRec['backgroundColor'].length > 0) {
        contentBgColor = csRec['backgroundColor'];
      }
    }
  }

  if (parsedDetents.length === 0) {
    parsedDetents.push(0.8);
  }
  parsedDetents.sort((a: number, b: number) => a - b);
  if (initialIndex >= parsedDetents.length) {
    initialIndex = parsedDetents.length - 1;
  }
  return {
    detents: parsedDetents,
    initialIndex: initialIndex,
    grabberVisible: grabberVisible,
    contentBgColor: contentBgColor,
  };
}

@Component
struct OriginalDetachedSheetHost {
  public ctx!: RNComponentContext;
  public slot!: LegacyDestinationSlot;
  @State private activeDetentIndex: number = 0;
  @State private dragDeltaVp: number = 0;
  private seenSize?: BodyViewport;
  private headerZeroTimer: number = -1;

  private emitZeroHeaderHeight(): void {
    try {
      new RNSScreen.EventEmitter(this.ctx.rnInstance, this.slot.identity.tag)
        .emit('headerHeightChange', new HeaderHeightEvent(0));
    } catch (_e) {
    }
  }

  private noteBody(area: Area): void {
    const route = this.slot.identity;
    const screen = liveScreen(this.ctx, route);
    const width = dimension(area.width);
    const height = dimension(area.height);
    if (screen === undefined || width === 0 || height === 0) return;
    if (this.seenSize !== undefined && this.seenSize.bodyWidth === width && this.seenSize.bodyHeight === height) return;
    const sequence = Math.max(screen.state.measureSequence ?? 0, this.seenSize?.measureSequence ?? 0) + 1;
    this.seenSize = new BodyViewport(width, height, sequence);
    this.ctx.rnInstance.updateState(RNSScreen.NAME, route.tag, this.seenSize);
    this.emitZeroHeaderHeight();
  }

  aboutToAppear(): void {
    this.activeDetentIndex = this.slot.initialDetentIndex;
    this.emitZeroHeaderHeight();
    this.headerZeroTimer = setTimeout(() => {
      this.emitZeroHeaderHeight();
    }, 80);
  }

  aboutToDisappear(): void {
    if (this.headerZeroTimer !== -1) {
      clearTimeout(this.headerZeroTimer);
      this.headerZeroTimer = -1;
    }
  }

  private isDarkMode(): boolean {
    try {
      const uiCtx = getContext(this) as common.UIAbilityContext;
      return uiCtx.config?.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } catch (_e) {
    }
    return false;
  }

  private resolveModalBg(): ResourceColor {
    if (this.slot.identity.isTransparent) return Color.Transparent;
    if (this.slot.contentBgColor.length > 0) return this.slot.contentBgColor;
    return this.isDarkMode() ? '#FF0F0F10' : '#FFFFFFFF';
  }

  private currentHeightPercent(): string {
    const detents = this.slot.sheetDetents;
    const idx = Math.max(0, Math.min(detents.length - 1, this.activeDetentIndex));
    const ratio = detents[idx];
    return `${Math.round(ratio * 100)}%`;
  }

  private dismissSheet(): void {
    try {
      this.ctx.rnInstance.emitDeviceEvent('hardwareBackPress', {});
    } catch (_e) {
    }
  }

  private finishVerticalDrag(offsetY: number): void {
    this.dragDeltaVp = 0;
    const detents = this.slot.sheetDetents;
    if (offsetY < -48 && this.activeDetentIndex < detents.length - 1) {
      this.activeDetentIndex += 1;
    } else if (offsetY > 56) {
      if (this.activeDetentIndex > 0) {
        this.activeDetentIndex -= 1;
      } else {
        this.dismissSheet();
      }
    }
  }

  build() {
    if (this.slot.isFullScreen) {
      Column() {
        RNViewBase({ ctx: this.ctx, tag: this.slot.identity.tag }) {
          ContentSlot(this.slot.content)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.resolveModalBg())
    } else {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => {
            this.dismissSheet();
          })
        Column() {
          Row() {
            if (this.slot.grabberVisible) {
              Row()
                .width(36)
                .height(5)
                .borderRadius(2.5)
                .backgroundColor('#668E8E93')
            }
          }
          .width('100%')
          .height(24)
          .backgroundColor(this.resolveModalBg())
          .borderRadius({ topLeft: 28, topRight: 28 })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .gesture(
            PanGesture({ direction: PanDirection.Vertical, distance: 8 })
              .onActionUpdate((event: GestureEvent) => {
                this.dragDeltaVp = Math.max(-80, Math.min(200, event.offsetY));
              })
              .onActionEnd((event: GestureEvent) => {
                this.finishVerticalDrag(event.offsetY);
              })
          )

          Column() {
            RNViewBase({ ctx: this.ctx, tag: this.slot.identity.tag }) {
              ContentSlot(this.slot.content)
            }
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor(this.resolveModalBg())
          .onAreaChange((_old: Area, area: Area): void => {
            this.noteBody(area);
          })
        }
        .width('100%')
        .height(this.currentHeightPercent())
        .borderRadius({ topLeft: 28, topRight: 28 })
        .clip(true)
        .translate({ y: Math.max(0, this.dragDeltaVp) })
        .backgroundColor(this.resolveModalBg())
        .animation({ duration: 220, curve: Curve.EaseOut })
      }
      .width('100%')
      .height('100%')
    }
  }
}

function liveScreen(ctx: RNComponentContext, route: LegacyRoute): RNSScreenWithBody | undefined {
  const reg = ctx.descriptorRegistry;
  if ((reg.getDescriptor(route.tag) === undefined)) return undefined;
  const d = reg.getDescriptor<RNSScreenWithBody>(route.tag);
  return d.type === RNSScreen.NAME && d.parentTag === route.owner ? d : undefined;
}

function headerProjection(h: HeaderDescriptor): LegacyHeaderInput {
  const p = h.rawProps;
  const items = (p.headerLeftBarButtonItems?.length ?? 0) + (p.headerRightBarButtonItems?.length ?? 0) +
    (p.headerCenterBarButtonItems?.length ?? 0) + (p.headerToolbarItems?.length ?? 0);
  return {
    hidden: p.hidden === true,
    title: p.title ?? '',
    hideBackButton: p.hideBackButton === true,
    hasSubviewOrNativeItems: h.childrenTags.length > 0 || items > 0,
    translucent: p.translucent === true,
    largeTitle: p.largeTitle === true,
    direction: p.direction ?? 'ltr',
    hasOtherChrome: (p.blurEffect !== undefined && p.blurEffect !== 'none') || (p.subtitle ?? '') !== '',
  };
}

function colorText(color: number | undefined, fallback: string): string {
  return color === undefined ? fallback : '#' + (color >>> 0).toString(16).padStart(8, '0');
}

function dimension(length: Length): number {
  const n = Number(length);
  return Number.isFinite(n) && n > 0 && n <= 32768 ? n : 0;
}

@Component
struct OriginalLegacyPushDestination {
  public ctx!: RNComponentContext;
  public slot!: LegacyDestinationSlot;
  public isNativeTop!: NativeTopCheck;
  public pathDepth!: NativePathDepth;
  @State private showHeader: boolean = false;
  @State private title: string = '';
  @State private titleSize: number = 18;
  @State private titleColor: string = '#FF171717';
  @State private accent: string = '#FF171717';
  @State private headerBackground: string = '#00000000';
  @State private headerBack: boolean = false;
  private appearSeen: boolean = false;
  private lastBackAt: number = -1000;
  private reported: boolean = false;
  private seenSize?: BodyViewport;
  private measuredHeaderHeight: number = 0;
  private lastHeaderHeight: number = -1;
  private unsubscribe?: TagSubscription;
  private unsubscribeHeader?: TagSubscription;
  private headerTag: number = 0;
  // Reactive mirror of isNativeTop so the destination re-evaluates hit blocking
  // whenever the host publishes a new stack top revision.
  @StorageProp('t3OriginalLegacyStackTopRevision') @Watch('syncNativeTop') private stackTopRevision: number = 0;
  @State private nativeTop: boolean = true;

  private syncNativeTop(): void {
    const next = this.isNativeTop(this.slot.identity);
    if (this.nativeTop !== next) this.nativeTop = next;
  }

  aboutToAppear(): void {
    const registry = this.ctx.descriptorRegistry;
    this.unsubscribe = registry.subscribeToDescriptorChanges(this.slot.identity.tag, (_d: Descriptor): void => {
      this.projectHeader();
      this.finishIfMeasured();
    });
    this.projectHeader();
    this.syncNativeTop();
  }

  aboutToDisappear(): void {
    this.unsubscribe?.();
    this.unsubscribeHeader?.();
    this.unsubscribe = undefined;
    this.unsubscribeHeader = undefined;
    this.appearSeen = false;
  }

  private emitter(): RNSScreen.EventEmitter | undefined {
    return liveScreen(this.ctx, this.slot.identity) === undefined ? undefined :
      new RNSScreen.EventEmitter(this.ctx.rnInstance, this.slot.identity.tag);
  }

  private projectHeader(): void {
    const route = this.slot.identity;
    const screen = liveScreen(this.ctx, route);
    if (!screen) return;
    const reg = this.ctx.descriptorRegistry;
    const slots = screen.childrenTags.filter((tag: number): boolean =>
      (reg.getDescriptor(tag) !== undefined) && reg.getDescriptor(tag)?.type === RNSScreenStackHeaderConfig.NAME);
    const tag = slots.length === 1 ? slots[0] : 0;
    if (tag !== this.headerTag) {
      this.unsubscribeHeader?.();
      this.unsubscribeHeader = tag === 0 ? undefined : reg.subscribeToDescriptorChanges(tag, (_d: Descriptor): void => {
        this.projectHeader();
      });
      this.headerTag = tag;
    }
    if (tag === 0) return;
    const header = reg.getDescriptor<HeaderDescriptor>(tag);
    if (header.parentTag !== route.tag || header.type !== RNSScreenStackHeaderConfig.NAME) return;
    const props = headerProjection(header);
    if (!supportedLegacyHeader(props)) {
      // Preserve the scene; do not invent an alternative header for a new unsupported configuration.
      // Still emit headerHeightChange(0) so useBarInset()/useBarOverlap() do not fall back to
      // insets.top + IOS_NAV_BAR_HEIGHT (~192px blank space in ThreadSettingsSheet.tsx:1254).
      this.showHeader = false;
      this.measuredHeaderHeight = 0;
      this.headerBack = false;
      this.reportHeaderHeight();
      return;
    }
    this.showHeader = !props.hidden;
    if (!this.showHeader) this.measuredHeaderHeight = 0;
    this.title = props.title;
    const font = header.rawProps.titleFontSize ?? 18;
    this.titleSize = font >= 1 && font <= 72 ? font : 18;
    this.titleColor = colorText(header.rawProps.titleColor, '#FF171717');
    this.accent = colorText(header.rawProps.color, this.titleColor);
    this.headerBackground = colorText(header.rawProps.backgroundColor, '#00000000');
    this.headerBack = wantsLegacyHeaderBack(props, this.pathDepth(), this.isNativeTop(route));
    this.reportHeaderHeight();
  }

  private reportHeaderHeight(): void {
    if (!this.appearSeen || !this.isNativeTop(this.slot.identity)) return;
    const height = this.showHeader ? this.measuredHeaderHeight : 0;
    if ((this.showHeader && height === 0) || height === this.lastHeaderHeight) return;
    this.lastHeaderHeight = height;
    this.emitter()?.emit('headerHeightChange', new HeaderHeightEvent(height));
  }

  private noteBody(area: Area): void {
    const route = this.slot.identity;
    const screen = liveScreen(this.ctx, route);
    const width = dimension(area.width);
    const height = dimension(area.height);
    if (screen === undefined || width === 0 || height === 0) return;
    if (this.seenSize !== undefined && this.seenSize.bodyWidth === width && this.seenSize.bodyHeight === height) return;
    const sequence = Math.max(screen.state.measureSequence ?? 0, this.seenSize?.measureSequence ?? 0) + 1;
    this.seenSize = new BodyViewport(width, height, sequence);
    this.ctx.rnInstance.updateState(RNSScreen.NAME, route.tag, this.seenSize);
    this.finishIfMeasured();
  }

  private finishIfMeasured(): void {
    const route = this.slot.identity;
    const current = liveScreen(this.ctx, route);
    const observed = this.seenSize;
    if (!this.appearSeen || this.reported || !this.isNativeTop(route) || current === undefined ||
      observed === undefined || current.state.measureSequence !== observed.measureSequence ||
      Math.abs(current.state.bodyWidth - observed.bodyWidth) > 0.01 ||
      Math.abs(current.state.bodyHeight - observed.bodyHeight) > 0.01) return;
    const host = this.ctx.descriptorRegistry.getDescriptor(route.owner);
    if (host.type !== RNSScreenStack.NAME || host.childrenTags.indexOf(route.tag) < 0) return;
    this.reported = true;
    this.emitter()?.emit('appear', new EmptyLegacyEvent());
    new RNSScreenStack.EventEmitter(this.ctx.rnInstance, route.owner).emit('finishTransitioning', new EmptyLegacyEvent());
  }

  // iOS edge back: nested-stacks.tsx:23 gestureEnabled: true, and
  // createV5StackNavigator.ios.tsx:188 disables the native pop only when gestureEnabled === false
  // or preventRemove is set. The gesture asks React to go back through the same hardwareBackPress
  // path as the system Back key, so preventRemove stays owned by React. It is not interactive.
  private edgeBackStartXVp: number = -1;
  // PanGesture onActionStart runs after the 12vp recognition distance, so fingerList globalX is
  // already ~12vp right of the touch-down point. Record the down point from onTouch instead.
  private edgeBackDownXVp: number = -1;

  private onEdgeBackTouch(event: TouchEvent): void {
    if (!event || event.type !== TouchType.Down) return;
    const touches = event.touches;
    if (!touches || touches.length === 0) return;
    this.edgeBackDownXVp = touches[0].windowX;
  }

  private onEdgeBackStart(event: GestureEvent): void {
    this.edgeBackStartXVp = this.edgeBackDownXVp;
    if (this.edgeBackStartXVp >= 0) return;
    if (!event || !event.fingerList || event.fingerList.length === 0) return;
    try {
      this.edgeBackStartXVp = event.fingerList[0].globalX;
    } catch (_err) {
      this.edgeBackStartXVp = -1;
    }
  }

  private onEdgeBackEnd(event: GestureEvent): void {
    const startX = this.edgeBackStartXVp;
    this.edgeBackStartXVp = -1;
    if (startX < 0 || startX > 55) return;
    if (!event || event.offsetX < 60) return;
    if (!this.isNativeTop(this.slot.identity) || this.pathDepth() <= 1) return;
    if (liveScreen(this.ctx, this.slot.identity) === undefined) return;
    const desc = this.ctx.descriptorRegistry.getDescriptor(this.slot.identity.tag);
    const raw = (desc ? desc.rawProps : undefined) as Record<string, Object> | undefined;
    if (raw !== undefined && (raw['gestureEnabled'] === false || raw['preventNativeDismiss'] === true)) return;
    const now = Date.now();
    if (now - this.lastBackAt < 200) return;
    this.lastBackAt = now;
    this.ctx.rnInstance.emitDeviceEvent('hardwareBackPress', new EmptyLegacyEvent());
  }

  private requestHeaderBack(): void {
    if (this.headerBack && this.isNativeTop(this.slot.identity) && this.pathDepth() > 1) {
      // NativeStackView dispatches POP with its exact React source/target. It
      // also owns preventRemove, so never pop ArkUI here or emit dismissed as well.
      this.emitter()?.emit('headerBackButtonClicked', new EmptyLegacyEvent());
    }
  }

  build() {
    NavDestination() {
      Column() {
        if (this.showHeader) {
          Row() {
            if (this.headerBack) {
              Stack({ alignContent: Alignment.Center }) {
                Button({ type: ButtonType.Circle, stateEffect: true }) {
                  SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor([this.accent])
                }
                .width(40).height(40)
                .backgroundColor('#18808080')
                .backgroundBlurStyle(BlurStyle.Thin)
                .border({ width: 1, color: '#1F808080' })
                .accessibilityText('Back')
                .onClick((): void => { this.requestHeaderBack(); })
              }.width(44).height(44)
            }
            Text(this.title)
              .fontColor(this.titleColor).fontSize(this.titleSize).fontWeight(FontWeight.Bold)
              .textAlign(TextAlign.Center)
              .textOverflow({ overflow: TextOverflow.Ellipsis }).maxLines(1).layoutWeight(1)
              .padding({ left: this.headerBack ? 4 : 16, right: this.headerBack ? 48 : 16 })
          }
          .width('100%').height(52)
          .padding({ left: 12, right: 12 })
          .backgroundColor(this.headerBackground)
          .backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: { bottom: 0.5 }, color: '#1A808080' })
          .onAreaChange((_old: Area, current: Area): void => {
            this.measuredHeaderHeight = dimension(current.height);
            this.reportHeaderHeight();
          })
        }
        Stack({ alignContent: Alignment.TopStart }) {
          RNViewBase({ ctx: this.ctx, tag: this.slot.identity.tag }) {
            ContentSlot(this.slot.content)
          }
        }
        .width('100%').layoutWeight(1)
        .onAreaChange((_old: Area, current: Area): void => { this.noteBody(current); })
      }
      .width('100%').height('100%')
    }
    .mode(this.slot.identity.isTransparent ? NavDestinationMode.DIALOG : NavDestinationMode.STANDARD)
    .hideTitleBar(true)
    .backgroundColor(Color.Transparent)
    // Only the top destination may receive hits; covered pages must not catch
    // touches that pass through transparent content above them.
    .enabled(this.nativeTop)
    .hitTestBehavior(this.nativeTop ? HitTestMode.Default : HitTestMode.None)
    .onWillShow((): void => {
      this.syncNativeTop();
      this.reported = false;
      this.emitter()?.emit('willAppear', new EmptyLegacyEvent());
    })
    .onShown((): void => {
      this.appearSeen = true;
      this.projectHeader();
      this.reportHeaderHeight();
      this.finishIfMeasured();
    })
    .onWillHide((): void => { this.emitter()?.emit('willDisappear', new EmptyLegacyEvent()); })
    .onHidden((): void => {
      this.appearSeen = false;
      this.emitter()?.emit('disappear', new EmptyLegacyEvent());
    })
    .onTouch((event: TouchEvent): void => { this.onEdgeBackTouch(event); })
    .parallelGesture(
      PanGesture({ direction: PanDirection.Right, distance: 12 })
        .onActionStart((event: GestureEvent): void => { this.onEdgeBackStart(event); })
        .onActionEnd((event: GestureEvent): void => { this.onEdgeBackEnd(event); })
    )
    .onBackPressed((): boolean => {
      // CPF's system Back goes through RNOH's standard BackHandler, allowing
      // the original React navigator (including its nested v5) to decide.
      if (this.isNativeTop(this.slot.identity) && liveScreen(this.ctx, this.slot.identity) !== undefined) {
        const now = Date.now();
        if (now - this.lastBackAt >= 200) {
          this.lastBackAt = now;
          this.ctx.rnInstance.emitDeviceEvent('hardwareBackPress', new EmptyLegacyEvent());
        }
      }
      return true; // ArkUI never mutates the path behind React Navigation.
    })
  }
}

function publishLegacyStackTopRevision(): void {
  const rev = AppStorage.get<number>('t3OriginalLegacyStackTopRevision') ?? 0;
  AppStorage.setOrCreate<number>('t3OriginalLegacyStackTopRevision', rev + 1);
}

const detachedSheetHosts: Set<number> = new Set();

export function isDetachedLegacySheetVisible(): boolean {
  return detachedSheetHosts.size > 0;
}

@Component
struct OriginalLegacyEnvelopeHost {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  private nav: NavPathStack = new NavPathStack();
  private presented: LegacyRoute[] = [];
  private subscriptions: Map<number, TagSubscription> = new Map();
  private syncTimer: number = -1;
  private retry: boolean = false;
  private visible: boolean = false;
  // Active presented screens that never entered the native path stay in the
  // invisible mount anchor. Show their real content as a bottom sheet.
  @State private detachedSheets: LegacyDestinationSlot[] = [];

  aboutToAppear(): void {
    this.visible = true;
    this.watchTag(this.tag);
    this.schedule(true);
  }

  aboutToDisappear(): void {
    this.visible = false;
    detachedSheetHosts.delete(this.tag);
    if (this.syncTimer !== -1) clearTimeout(this.syncTimer);
    this.syncTimer = -1;
    for (const unsubscribe of this.subscriptions.values()) unsubscribe();
    this.subscriptions.clear();
  }

  private watchTag(tag: number): void {
    if (!this.subscriptions.has(tag)) {
      const unsubscribe = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(tag, (_d: Descriptor): void => {
        this.schedule(true);
      });
      this.subscriptions.set(tag, unsubscribe);
    }
  }

  private schedule(allowOneRetry: boolean): void {
    if (allowOneRetry) this.retry = true;
    if (!this.visible || this.syncTimer !== -1) return;
    this.syncTimer = setTimeout((): void => {
      this.syncTimer = -1;
      if (this.visible) this.reconcile();
    }, 0);
  }

  private waitForRealSlots(): void {
    if (this.retry) {
      this.retry = false;
      this.schedule(false);
    }
  }

  private reconcile(): void {
    const reg = this.ctx.descriptorRegistry;
    if ((reg.getDescriptor(this.tag) === undefined)) return;
    const host = reg.getDescriptor<RNSScreenStack.Descriptor>(this.tag);
    if (host.type !== RNSScreenStack.NAME) return;
    const used: Set<number> = new Set([this.tag]);
    const rows: LegacyRouteRow[] = [];
    let ready = true;
    for (const tag of host.childrenTags) {
      this.watchTag(tag);
      used.add(tag);
      if ((reg.getDescriptor(tag) === undefined)) { ready = false; continue; }
      const screen = reg.getDescriptor<RNSScreenWithBody>(tag);
      let scene = false;
      let headerSeen = false;
      if ((screen.type === RNSScreen.NAME || screen.type === 'RNSModalScreen') && screen.rawProps.activityState === 2) {
        for (const childTag of screen.childrenTags) {
          this.watchTag(childTag);
          used.add(childTag);
          if ((reg.getDescriptor(childTag) === undefined)) { ready = false; continue; }
          const child = reg.getDescriptor(childTag);
          if (child.parentTag !== tag) { ready = false; continue; }
          if (child.type === RNSScreenStackHeaderConfig.NAME) {
            headerSeen = true;
          } else if (child.type !== RNSScreenStackHeaderSubview.NAME) {
            scene = true;
          }
        }
      }
      rows.push({ owner: screen.parentTag ?? 0, tag: tag, type: screen.type,
        activity: screen.rawProps.activityState, presentation: screen.rawProps.stackPresentation, hasRealScene: scene });
    }
    for (const key of this.subscriptions.keys()) {
      if (!used.has(key)) {
        this.subscriptions.get(key)?.();
        this.subscriptions.delete(key);
      }
    }
    const request = ready ? legacyRoutePlan(this.tag, rows) : null;
    if (request === null) {
      this.publishDetachedSheets(rows, this.presented);
      this.waitForRealSlots();
      return;
    }

    const slots: LegacyDestinationSlot[] = [];
    for (const item of request) {
      const content = this.ctx.getContentForTag(item.tag);
      if (content === undefined) { this.publishDetachedSheets(rows, this.presented); this.waitForRealSlots(); return; }
      slots.push(new LegacyDestinationSlot(item, content));
    }

    const prefix = matchedPrefix(this.presented, request);
    if (prefix === this.presented.length && prefix === request.length) {
      this.publishDetachedSheets(rows, this.presented);
      return;
    }
    // Reuse the CPF native one-to-one destination topology, but only commit
    // React-ordered suffixes. No UIKit gesture emulation or optimistic pop.
    if (!this.observeCurrentPaths(this.presented)) {
      this.publishDetachedSheets(rows, this.presented);
      return;
    }
    const animateTransition = this.presented.length > 0 && slots.length > 0;
    for (let i = this.presented.length; i > prefix; i--) {
      this.nav.pop(animateTransition && i === prefix + 1);
    }
    for (let i = prefix; i < slots.length; i++) {
      this.nav.pushPathByName(slots[i].identity.pathName, slots[i], animateTransition && i === slots.length - 1);
    }
    if (this.observeCurrentPaths(request)) this.presented = request;
    publishLegacyStackTopRevision();
    this.publishDetachedSheets(rows, this.presented);
  }

  private publishDetachedSheets(rows: LegacyRouteRow[], presented: LegacyRoute[]): void {
    const shown: Set<number> = new Set();
    for (const route of presented) shown.add(route.tag);
    console.info(`[LegacyEnvelope][diag] hostTag=${this.tag} rows=${rows.length}`);
    for (const row of rows) {
      const rowPresentation = row.presentation ?? 'push';
      const rowIsModal = row.type === 'RNSModalScreen';
      const rowIsSheet = rowPresentation === 'formSheet' || rowPresentation === 'pageSheet' ||
        rowPresentation === 'modal' || rowPresentation === 'fullScreenModal' ||
        rowPresentation === 'containedModal' || rowPresentation === 'transparentModal' ||
        rowPresentation === 'containedTransparentModal';
      const rowContentExists = this.ctx.getContentForTag(row.tag) !== undefined;
      const rowPassesFilter = row.owner === this.tag && row.activity === 2 &&
        (rowIsModal || row.type === 'RNSScreen') && (rowIsSheet || rowIsModal) &&
        !shown.has(row.tag) && (rowIsModal || row.hasRealScene) && rowContentExists;
      console.info(`[LegacyEnvelope][diag] hostTag=${this.tag} rowTag=${row.tag} owner=${row.owner} activity=${row.activity} presentation=${rowPresentation} type=${row.type} hasRealScene=${row.hasRealScene} contentExists=${rowContentExists} passesFilter=${rowPassesFilter}`);
    }
    const next: LegacyDestinationSlot[] = [];
    for (const row of rows) {
      if (row.owner !== this.tag || row.activity !== 2) continue;
      const pres = row.presentation ?? 'push';
      const modalScreen = row.type === 'RNSModalScreen';
      const isTransparent = pres === 'transparentModal' || pres === 'containedTransparentModal';
      const sheet = pres === 'formSheet' || pres === 'pageSheet' || pres === 'modal' ||
        pres === 'fullScreenModal' || pres === 'containedModal' || isTransparent;
      if (!modalScreen && row.type !== 'RNSScreen') continue;
      if (!sheet && !modalScreen) continue;
      if (shown.has(row.tag)) continue;
      if (!modalScreen && !row.hasRealScene) continue;
      const content = this.ctx.getContentForTag(row.tag);
      if (content === undefined) continue;
      const screenDesc = this.ctx.descriptorRegistry.getDescriptor<RNSScreenWithBody>(row.tag);
      const spec = resolveSheetSpec(screenDesc?.rawProps);
      const initialDetent = spec.detents[spec.initialIndex];
      const isFullScreen = pres === 'fullScreenModal' || pres === 'containedModal' || isTransparent ||
        (spec.detents.length === 1 && initialDetent >= 0.99);
      next.push(new LegacyDestinationSlot(
        { owner: row.owner, tag: row.tag, pathName: String(row.tag), isTransparent: isTransparent },
        content,
        isFullScreen,
        spec.detents,
        spec.initialIndex,
        spec.grabberVisible,
        spec.contentBgColor,
      ));
    }
    console.info(`[LegacyEnvelope][diag] hostTag=${this.tag} detachedSheetsNext=${next.length} tags=${next.map((slot: LegacyDestinationSlot): string => String(slot.identity.tag)).join(',')}`);
    const same = next.length === this.detachedSheets.length &&
      next.every((slot: LegacyDestinationSlot, i: number): boolean => slot.identity.tag === this.detachedSheets[i].identity.tag);
    if (!same) this.detachedSheets = next;
    if (this.detachedSheets.length > 0) {
      detachedSheetHosts.add(this.tag);
    } else {
      detachedSheetHosts.delete(this.tag);
    }
  }

  private observeCurrentPaths(expected: LegacyRoute[]): boolean {
    const paths = this.nav.getAllPathName();
    return paths.length === expected.length &&
      paths.every((path: string, index: number): boolean => path === expected[index].pathName);
  }

  @Builder
  private destination(_name: string, payload: Object): void {
    OriginalLegacyPushDestination({
      ctx: this.ctx, slot: payload as LegacyDestinationSlot,
      isNativeTop: (route: LegacyRoute): boolean => {
        const current = this.nav.getAllPathName();
        // Empty native path means the stack has not committed yet; keep the first screen interactive.
        if (current.length === 0) return true;
        return this.visible && route.owner === this.tag &&
          current[current.length - 1] === route.pathName;
      },
      pathDepth: (): number => this.nav.getAllPathName().length,
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Navigation(this.nav)
        .backgroundColor(Color.Transparent)
        .mode(NavigationMode.Stack)
        .navDestination(this.destination)
        .titleMode(NavigationTitleMode.Mini)
        .hideNavBar(true)
        .hideTitleBar(true)
        .width('100%')
        .height('100%')
      ForEach(this.detachedSheets, (slot: LegacyDestinationSlot) => {
        OriginalDetachedSheetHost({ ctx: this.ctx, slot: slot })
      }, (slot: LegacyDestinationSlot) => String(slot.identity.tag))
    }
    .width('100%')
    .height('100%')
  }
}

// Every RNOH ArkTS fallback requires a concrete FrameNode. Scene anchors only
// hold lifetime; the real React child NodeContent is consumed exactly once by
// its owning NavDestination above. Header config and its descendants remain
// metadata here, and unsupported visible native subviews never count as ready.
@Component
struct LegacyEnvelopeMountAnchor {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  public type: string = '';
  aboutToAppear(): void {
    if (this.ctx.descriptorRegistry.getDescriptor(this.tag).type !== this.type ||
      this.ctx.getContentForTag(this.tag) === undefined) {
      throw new Error('Invalid original legacy stack tag');
    }
  }
  build() {
    Stack()
      .width(0).height(0).visibility(Visibility.None).hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
  }
}

@Builder function buildEnvelopeHost(ctx: ComponentBuilderContext): void {
  OriginalLegacyEnvelopeHost({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}
@Builder function buildLegacyScreen(ctx: ComponentBuilderContext): void {
  LegacyEnvelopeMountAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, type: RNSScreen.NAME })
}
@Builder function buildLegacyModalScreen(ctx: ComponentBuilderContext): void {
  LegacyEnvelopeMountAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, type: 'RNSModalScreen' })
}
@Builder function buildLegacyHeader(ctx: ComponentBuilderContext): void {
  LegacyEnvelopeMountAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, type: RNSScreenStackHeaderConfig.NAME })
}
@Builder function buildLegacyHeaderSubview(ctx: ComponentBuilderContext): void {
  LegacyEnvelopeMountAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, type: RNSScreenStackHeaderSubview.NAME })
}

export class OriginalLegacyEnvelopePackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const result: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    result.set(RNSScreenStack.NAME, wrapBuilder(buildEnvelopeHost));
    result.set(RNSScreen.NAME, wrapBuilder(buildLegacyScreen));
    result.set('RNSModalScreen', wrapBuilder(buildLegacyModalScreen));
    result.set(RNSScreenStackHeaderConfig.NAME, wrapBuilder(buildLegacyHeader));
    result.set(RNSScreenStackHeaderSubview.NAME, wrapBuilder(buildLegacyHeaderSubview));
    return result;
  }
}
