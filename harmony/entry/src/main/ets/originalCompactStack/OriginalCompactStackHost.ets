import { ComponentBuilderContext, Descriptor, RNOHPackage, RNComponentContext, RNViewBase } from '@rnoh/react-native-openharmony';
import { Content } from '@ohos.arkui.node';
import { OriginalV5NativeHeader } from '../originalWorkspaceHeader/OriginalV5NativeHeader';
import { isDetachedLegacySheetVisible } from '../originalLegacyEnvelope/OriginalLegacyEnvelope';
import { RNSStackHost } from './generated/components/RNSStackHost';
import { RNSStackScreen } from './generated/components/RNSStackScreen';
import { commonPrefix, compactRoutes, observedPathEquals, sameRoute, StackRouteIdentity, StackRouteProps } from './CompactStackPolicy';

class CompactLifecyclePayload {}
class CompactBodyMeasure {
  public viewportWidth: number;
  public viewportHeight: number;
  public headerHeight: number;
  public viewportSequence: number;
  constructor(width: number, height: number, headerHeight: number, sequence: number) {
    this.viewportWidth = width;
    this.viewportHeight = height;
    this.headerHeight = headerHeight;
    this.viewportSequence = sequence;
  }
}
type CompactScreenWithViewport = Descriptor<'RNSStackScreen', RNSStackScreen.Props, CompactBodyMeasure, RNSStackScreen.RawProps>;
class CompactDismissPayload {
  public readonly isNativeDismiss: boolean;
  constructor(isNativeDismiss: boolean) {
    this.isNativeDismiss = isNativeDismiss;
  }
}

class DestinationContent {
  public readonly identity: StackRouteIdentity;
  public readonly content: Content;
  constructor(identity: StackRouteIdentity, content: Content) {
    this.identity = identity;
    this.content = content;
  }
}

interface ActiveBackHandler {
  readonly depth: () => number;
  readonly isInteractive: () => boolean;
  readonly dispatch: () => void;
  shownSeq: number;
}
const activeCompactBackHandlers: Map<number, ActiveBackHandler> = new Map();
let activeCompactBackSeq: number = 0;

export function dispatchActiveCompactStackBack(): boolean {
  let best: ActiveBackHandler | undefined = undefined;
  let bestDepth: number = 1;
  let bestSeq: number = -1;
  for (const h of activeCompactBackHandlers.values()) {
    if (!h.isInteractive()) continue;
    const d = h.depth();
    if (d > bestDepth || (d === bestDepth && d > 1 && h.shownSeq > bestSeq)) {
      best = h;
      bestDepth = d;
      bestSeq = h.shownSeq;
    }
  }
  if (best !== undefined) {
    best.dispatch();
    return true;
  }
  return false;
}

function liveScreen(ctx: RNComponentContext, owner: number, identity: StackRouteIdentity): RNSStackScreen.Descriptor | undefined {
  if ((ctx.descriptorRegistry.getDescriptor(identity.tag) === undefined)) {
    return undefined;
  }
  const screen = ctx.descriptorRegistry.getDescriptor<RNSStackScreen.Descriptor>(identity.tag);
  return screen.type === RNSStackScreen.NAME && screen.parentTag === owner &&
    screen.rawProps.screenKey === identity.screenKey ? screen : undefined;
}

@Component
struct CompactStackDestination {
  public ctx!: RNComponentContext;
  public owner: number = 0;
  public destination!: DestinationContent;
  public isTop!: () => boolean;
  public routeDepth!: () => number;
  @State private headerHeight: number = 0;
  private lastViewport?: CompactBodyMeasure;
  private shown: boolean = false;
  // Guards against late NavDestination onWillDisappear after dismiss(true) already popped the route,
  // which would otherwise re-arm V5CardStackView.nativePopSource and deadlock threadSelectionDeferral.hold(true).
  private dismissEmitted: boolean = false;
  private lastBackAt: number = -1000;
  // Header search state lives in the native V5 header; system Back closes search before routing.
  private headerBackDismiss?: () => boolean = undefined;
  // iOS edge back: nested-stacks.tsx:23 gestureEnabled: true; createV5StackNavigator.ios.tsx:188
  // disables the native pop only for gestureEnabled === false or preventRemove. Settings pages are
  // V5 compact stack screens, so the gesture lives here and reuses the header/system Back path.
  // fingerList globalX and PanGesture offsetX are both in vp.
  private edgeBackStartXVp: number = -1;
  // PanGesture onActionStart runs after the 12vp recognition distance, so fingerList globalX is
  // already ~12vp right of the touch-down point. Record the down point from onTouch instead.
  private edgeBackDownXVp: number = -1;
  @State private edgeBackOffsetX: number = 0;

  private onEdgeBackTouch(event: TouchEvent): void {
    if (!event || event.type !== TouchType.Down) return;
    const touches = event.touches;
    if (!touches || touches.length === 0) return;
    this.edgeBackDownXVp = touches[0].windowX;
  }

  private onEdgeBackStart(event: GestureEvent): void {
    this.edgeBackStartXVp = this.edgeBackDownXVp;
    if (this.edgeBackStartXVp < 0 && event && event.fingerList && event.fingerList.length > 0) {
      this.edgeBackStartXVp = event.fingerList[0].globalX;
    }
    this.edgeBackOffsetX = 0;
  }

  private onEdgeBackUpdate(event: GestureEvent): void {
    if (this.edgeBackStartXVp < 0 || this.edgeBackStartXVp > 55) return;
    if (this.routeDepth() <= 1 || !this.topNow) return;
    if (!event) return;
    this.edgeBackOffsetX = Math.max(0, event.offsetX);
  }

  private resetEdgeBackOffset(): void {
    if (this.edgeBackOffsetX === 0) return;
    animateTo({ duration: 180, curve: Curve.EaseOut }, (): void => {
      this.edgeBackOffsetX = 0;
    });
  }

  private onEdgeBackCancel(): void {
    this.edgeBackStartXVp = -1;
    this.resetEdgeBackOffset();
  }

  private onEdgeBackEnd(event: GestureEvent): void {
    const startX = this.edgeBackStartXVp;
    this.edgeBackStartXVp = -1;
    if (startX < 0 || startX > 55 || this.routeDepth() <= 1) {
      this.resetEdgeBackOffset();
      return;
    }
    const offsetX = event ? event.offsetX : 0;
    if (offsetX < 60) {
      this.resetEdgeBackOffset();
      return;
    }
    this.edgeBackOffsetX = 0;
    this.forwardOriginalBack();
  }
  // Reactive mirror of isTop so the destination re-evaluates hit blocking
  // whenever the host publishes a new stack top revision.
  @StorageProp('t3OriginalCompactStackTopRevision') @Watch('syncTop') private stackTopRevision: number = 0;
  @State private topNow: boolean = true;

  private syncTop(): void {
    const next = this.isTop();
    if (this.topNow !== next) this.topNow = next;
  }

  aboutToAppear(): void {
    activeCompactBackSeq += 1;
    activeCompactBackHandlers.set(this.destination.identity.tag, {
      depth: (): number => this.routeDepth(),
      isInteractive: (): boolean => this.isHeaderInteractive(),
      dispatch: (): void => { this.forwardOriginalBack(); },
      shownSeq: activeCompactBackSeq,
    });
    this.syncTop();
  }

  aboutToDisappear(): void {
    activeCompactBackHandlers.delete(this.destination.identity.tag);
  }

  private isHeaderInteractive(): boolean {
    const screen = liveScreen(this.ctx, this.owner, this.destination.identity);
    return this.isTop() && screen?.rawProps.activityMode === 'attached';
  }

  private canDispatchBack(): boolean {
    const screen = liveScreen(this.ctx, this.owner, this.destination.identity);
    return this.shown && this.isTop() && screen?.rawProps.activityMode === 'attached';
  }

  private forwardOriginalBack(): void {
    if (!this.isHeaderInteractive()) return;
    const now = Date.now();
    const elapsed = now - this.lastBackAt;
    if (elapsed >= 0 && elapsed < 200) return;
    this.lastBackAt = now;
    const screen = liveScreen(this.ctx, this.owner, this.destination.identity);
    if (this.routeDepth() > 1 && screen !== undefined) {
      // V5 iOS stack listens to RNSStackScreen dismiss / nativeDismissPrevented rather than hardwareBackPress.
      if (screen.rawProps.preventNativeDismiss === true) {
        this.getEmitter()?.emit('nativeDismissPrevented', new CompactLifecyclePayload());
      } else {
        // Match UIKit pop lifecycle order (willDisappear -> didDisappear -> dismiss(true)) so
        // createV5StackNavigator.ios.tsx:204-256 never leaks nativePopSource / threadSelectionDeferral.hold(true).
        this.dismissEmitted = true;
        const emitter = this.getEmitter();
        emitter?.emit('willDisappear', new CompactLifecyclePayload());
        emitter?.emit('didDisappear', new CompactLifecyclePayload());
        emitter?.emit('dismiss', new CompactDismissPayload(true));
      }
      return;
    }
    this.ctx.rnInstance.emitDeviceEvent('hardwareBackPress', new CompactLifecyclePayload());
  }

  private commitViewport(width: number, height: number, headerHeight: number): void {
    const tag = this.destination.identity.tag;
    if (liveScreen(this.ctx, this.owner, this.destination.identity) === undefined) return;
    const topInset = Number.isFinite(headerHeight) && headerHeight > 0 && headerHeight <= 1024 ? headerHeight : 0;
    if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0 ||
      width > 32768 || height > 32768 ||
      (this.lastViewport?.viewportWidth === width && this.lastViewport?.viewportHeight === height &&
        this.lastViewport?.headerHeight === topInset)) return;
    const screen = this.ctx.descriptorRegistry.getDescriptor<CompactScreenWithViewport>(tag);
    const next = Math.max(screen.state.viewportSequence ?? 0, this.lastViewport?.viewportSequence ?? 0) + 1;
    this.lastViewport = new CompactBodyMeasure(width, height, topInset, next);
    this.ctx.rnInstance.updateState(RNSStackScreen.NAME, tag, this.lastViewport);
  }

  private updateBody(real: Area): void {
    this.commitViewport(Number(real.width), Number(real.height), this.headerHeight);
  }

  private updateHeaderHeight(height: number): void {
    const nextHeight = Number.isFinite(height) && height > 0 && height <= 1024 ? height : 0;
    if (this.headerHeight === nextHeight) return;
    this.headerHeight = nextHeight;
    if (this.lastViewport !== undefined) {
      this.commitViewport(this.lastViewport.viewportWidth, this.lastViewport.viewportHeight, nextHeight);
    }
  }

  private getEmitter(): RNSStackScreen.EventEmitter | undefined {
    return liveScreen(this.ctx, this.owner, this.destination.identity) !== undefined ?
      new RNSStackScreen.EventEmitter(this.ctx.rnInstance, this.destination.identity.tag) : undefined;
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        Column() {

          Stack({ alignContent: Alignment.TopStart }) {
            RNViewBase({ ctx: this.ctx, tag: this.destination.identity.tag }) {
              ContentSlot(this.destination.content)
            }
          }
          .width('100%').layoutWeight(1).clip(true)
          .onAreaChange((_prior: Area, real: Area): void => { this.updateBody(real); })
        }.width('100%').height('100%')
        OriginalV5NativeHeader({
          ctx: this.ctx, owner: this.owner, screenTag: this.destination.identity.tag,
          screenKey: this.destination.identity.screenKey,
          isCurrent: (): boolean => this.isHeaderInteractive(),
          nativeDepth: this.routeDepth,
          requestBack: (): void => { this.forwardOriginalBack(); },
          reserveBodyTop: (height: number): void => { this.updateHeaderHeight(height); },
          registerBackDismiss: (handler: () => boolean): void => { this.headerBackDismiss = handler; },
        })
      }.width('100%').height('100%').translate({ x: this.edgeBackOffsetX })
    }
      .hideTitleBar(true)
      .backgroundColor(Color.Transparent)
      // Top destination blocks hits so transparent content cannot pass through to the page below;
      // covered destinations are disabled and pass hits through to nothing beneath them.
      .enabled(this.topNow)
      .hitTestBehavior(this.topNow ? HitTestMode.Default : HitTestMode.None)
      .onWillAppear((): void => {
        this.syncTop();
        this.getEmitter()?.emit('willAppear', new CompactLifecyclePayload());
      })
      .onShown((): void => {
        this.shown = true;
        this.dismissEmitted = false;
        this.syncTop();
        const entry = activeCompactBackHandlers.get(this.destination.identity.tag);
        if (entry !== undefined) {
          activeCompactBackSeq += 1;
          entry.shownSeq = activeCompactBackSeq;
        }
        this.getEmitter()?.emit('didAppear', new CompactLifecyclePayload());
      })
      .onWillDisappear((): void => {
        if (!this.dismissEmitted) {
          this.getEmitter()?.emit('willDisappear', new CompactLifecyclePayload());
        }
      })
      .onHidden((): void => {
        this.shown = false;
        if (!this.dismissEmitted) {
          this.getEmitter()?.emit('didDisappear', new CompactLifecyclePayload());
        }
      })
      .onTouch((event: TouchEvent): void => { this.onEdgeBackTouch(event); })
      .parallelGesture(
        PanGesture({ direction: PanDirection.Right, distance: 12 })
          .onActionStart((event: GestureEvent): void => { this.onEdgeBackStart(event); })
          .onActionUpdate((event: GestureEvent): void => { this.onEdgeBackUpdate(event); })
          .onActionEnd((event: GestureEvent): void => { this.onEdgeBackEnd(event); })
          .onActionCancel((): void => { this.onEdgeBackCancel(); })
      )
      .onBackPressed((): boolean => {
        if (isDetachedLegacySheetVisible()) {
          this.ctx.rnInstance.emitDeviceEvent('hardwareBackPress', new CompactLifecyclePayload());
          return true;
        }
        if (this.headerBackDismiss !== undefined && this.headerBackDismiss()) {
          return true;
        }
        if (this.routeDepth() <= 1 && dispatchActiveCompactStackBack()) {
          return true;
        }
        this.forwardOriginalBack();
        return true;
      })
  }
}

function publishCompactStackTopRevision(): void {
  const rev = AppStorage.get<number>('t3OriginalCompactStackTopRevision') ?? 0;
  AppStorage.setOrCreate<number>('t3OriginalCompactStackTopRevision', rev + 1);
}

@Component
struct OriginalCompactStackHost {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  private nativePath: NavPathStack = new NavPathStack();
  private unsubscribeHost?: () => void;
  private unsubscribeByTag: Map<number, () => void> = new Map();
  private applied: StackRouteIdentity[] = [];
  private syncTimer: number = -1;
  private present: boolean = false;
  private slotReadyRetry: boolean = false;

  aboutToAppear(): void {
    this.present = true;
    this.unsubscribeHost = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (_next: Descriptor): void => {
      this.scheduleSync(true);
    });
    this.scheduleSync(true);
  }

  aboutToDisappear(): void {
    this.present = false;
    if (this.syncTimer !== -1) {
      clearTimeout(this.syncTimer);
      this.syncTimer = -1;
    }
    this.unsubscribeHost?.();
    this.unsubscribeHost = undefined;
    for (const drop of this.unsubscribeByTag.values()) {
      drop();
    }
    this.unsubscribeByTag.clear();
  }

  private scheduleSync(allowRetry: boolean): void {
    if (allowRetry) {
      this.slotReadyRetry = true;
    }
    if (!this.present || this.syncTimer !== -1) {
      return;
    }
    // RNOH updates ArkTS descriptors before its C++ CREATE attaches the
    // tag's NodeContent. Read after that Fabric mutation batch.
    this.syncTimer = setTimeout((): void => {
      this.syncTimer = -1;
      if (this.present) this.syncFabricRoutes();
    }, 0);
  }

  private syncFabricRoutes(): void {
    const registry = this.ctx.descriptorRegistry;
    if ((registry.getDescriptor(this.tag) === undefined)) {
      return;
    }
    const parent = registry.getDescriptor<RNSStackHost.Descriptor>(this.tag);
    if (parent.type !== RNSStackHost.NAME || parent.rawProps.headlessModeEnabled === true ||
      (parent.rawProps.colorScheme !== undefined && parent.rawProps.colorScheme !== 'inherit')) {
      throw new Error('Original compact stack requires non-headless inherited appearance');
    }

    const rows: StackRouteProps[] = [];
    const nextTags: Set<number> = new Set();
    for (const tag of parent.childrenTags) {
      const d = registry.getDescriptor<RNSStackScreen.Descriptor>(tag);
      if (!this.unsubscribeByTag.has(tag)) {
        const drop = registry.subscribeToDescriptorChanges(tag, (_next: Descriptor): void => { this.scheduleSync(true); });
        this.unsubscribeByTag.set(tag, drop);
      }
      const raw = d.rawProps;
      const row: StackRouteProps = {
        stackTag: d.parentTag ?? 0, tag: tag, nativeType: d.type,
        screenKey: raw.screenKey, mode: raw.activityMode, reportsFrame: raw.reportsFrameToShadowTree
      };
      rows.push(row);
      nextTags.add(tag);
    }
    for (const key of this.unsubscribeByTag.keys()) {
      if (!nextTags.has(key)) {
        this.unsubscribeByTag.get(key)?.();
        this.unsubscribeByTag.delete(key);
      }
    }

    const desired = compactRoutes(this.tag, rows);
    const renderSlots: DestinationContent[] = [];
    for (const identity of desired) {
      const content = this.ctx.getContentForTag(identity.tag);
      if (content === undefined) {
        // Keep the previously mounted path intact if any real slot is missing.
        // Never create a blank React stand-in or attach a different tag.
        if (this.slotReadyRetry) {
          this.slotReadyRetry = false;
          this.scheduleSync(false);
          return;
        }
        throw new Error('Original compact stack Screen content is not registered');
      }
      renderSlots.push(new DestinationContent(identity, content));
    }
    const before = this.applied;
    const prefix = commonPrefix(before, desired);
    if (prefix === before.length && prefix === desired.length) {
      return;
    }
    // API 13 supports the real native suffix operations, not setPathStack.
    // Nonanimated here; custom/interactive animation is a separate integration gate.
    const animateTransition = before.length > 0 && renderSlots.length > 0;
    for (let i = before.length; i > prefix; i--) {
      this.nativePath.pop(animateTransition && i === prefix + 1);
    }
    for (let i = prefix; i < renderSlots.length; i++) {
      const slot = renderSlots[i];
      this.nativePath.pushPathByName(slot.identity.screenKey, slot, animateTransition && i === renderSlots.length - 1);
    }
    if (!observedPathEquals(this.nativePath.getAllPathName(), desired)) {
      throw new Error('Original compact stack native path did not commit');
    }
    this.applied = desired;
    publishCompactStackTopRevision();
    for (const old of before) {
      if (!desired.some((wanted: StackRouteIdentity): boolean => sameRoute(wanted, old)) &&
        liveScreen(this.ctx, this.tag, old)?.rawProps.activityMode === 'detached') {
        // This was explicit JS detach and the native path no longer contains it.
        new RNSStackScreen.EventEmitter(this.ctx.rnInstance, old.tag).emit('dismiss', new CompactDismissPayload(false));
      }
    }
  }

  @Builder
  private buildNativeDestination(_name: string, payload: Object): void {
    CompactStackDestination({
      ctx: this.ctx, owner: this.tag, destination: payload as DestinationContent,
      isTop: (): boolean => {
        const item = (payload as DestinationContent).identity;
        const routeNames = this.nativePath.getAllPathName();
        const top = this.applied[this.applied.length - 1];
        // Before the first native commit the stack top is unknown; never lock the first screen.
        if (!this.present || top === undefined || routeNames.length === 0) return true;
        return sameRoute(top, item) && routeNames[routeNames.length - 1] === item.screenKey;
      },
      routeDepth: (): number => {
        const item = (payload as DestinationContent).identity;
        return this.nativePath.getAllPathName().indexOf(item.screenKey) + 1;
      },
    })
  }

  build() {
    Navigation(this.nativePath)
      .mode(NavigationMode.Stack)
      .hideNavBar(true)
      .hideTitleBar(true)
      .backgroundColor(Color.Transparent)
      .navDestination(this.buildNativeDestination)
      .width('100%')
      .height('100%')
  }
}

// RNOH 0.86 requires a concrete FrameNode for every C-API fallback tag,
// creates that tag's NodeContent before calling the registered builder, and
// feeds its React children to that NodeContent. This invisible mount anchor
// exists solely for that lifetime; it never consumes the content. The owning
// native NavDestination above is the single visible consumer of the real slot.
@Component
struct CompactStackScreenMountAnchor {
  public ctx!: RNComponentContext;
  public tag: number = 0;

  aboutToAppear(): void {
    if (this.ctx.descriptorRegistry.getDescriptor(this.tag).type !== RNSStackScreen.NAME ||
      this.ctx.getContentForTag(this.tag) === undefined) {
      throw new Error('Original compact stack rejected a foreign Fabric mount anchor');
    }
  }

  build() {
    Stack()
      .width(0)
      .height(0)
      .visibility(Visibility.None)
      .hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
  }
}

@Builder
function buildOriginalCompactStackHost(ctx: ComponentBuilderContext): void {
  OriginalCompactStackHost({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}

@Builder
function buildOriginalCompactStackScreen(ctx: ComponentBuilderContext): void {
  CompactStackScreenMountAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}

export class OriginalCompactStackPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const components: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    components.set(RNSStackHost.NAME, wrapBuilder(buildOriginalCompactStackHost));
    components.set(RNSStackScreen.NAME, wrapBuilder(buildOriginalCompactStackScreen));
    return components;
  }
}
