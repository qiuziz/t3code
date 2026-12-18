import { ComponentBuilderContext, Descriptor, RNComponentContext, RNOHPackage, RNViewBase } from '@rnoh/react-native-openharmony';
import { Content } from '@ohos.arkui.node';
import { RNSTabsHostIOS } from './generated/components/RNSTabsHostIOS';
import { RNSTabsScreenIOS } from './generated/components/RNSTabsScreenIOS';
import {
  OriginalTabRow, OriginalTabsProtocol, TabDecision, TabIdentity, TabVisualFence,
  originalBarHeight, presentationIndex, sameTab, validateOriginalTabs
} from './OriginalTabsPolicy';
import { publishOriginalWorkspaceVisibility } from './OriginalWorkspaceVisibilityFence';

class TabContentBinding {
  readonly id: TabIdentity;
  readonly content: Content;
  readonly label: string;
  constructor(id: TabIdentity, content: Content, label: string) {
    this.id = id;
    this.content = content;
    this.label = label;
  }
}

class TabLifecyclePayload {}
class TabSelectedPayload {
  readonly selectedScreenKey: string;
  readonly provenance: number;
  readonly isRepeated: boolean;
  readonly hasTriggeredSpecialEffect: boolean;
  readonly actionOrigin: string;
  constructor(event: TabDecision) {
    this.selectedScreenKey = event.selectedScreenKey;
    this.provenance = event.provenance;
    this.isRepeated = event.isRepeated;
    this.hasTriggeredSpecialEffect = event.hasTriggeredSpecialEffect;
    this.actionOrigin = event.actionOrigin;
  }
}
class TabRejectedPayload {
  readonly selectedScreenKey: string;
  readonly provenance: number;
  readonly rejectedScreenKey: string;
  readonly rejectedBaseProvenance: number;
  readonly rejectionReason: string;
  constructor(event: TabDecision) {
    this.selectedScreenKey = event.selectedScreenKey;
    this.provenance = event.provenance;
    this.rejectedScreenKey = event.rejectedScreenKey;
    this.rejectedBaseProvenance = event.rejectedBaseProvenance;
    this.rejectionReason = event.rejectionReason;
  }
}
class TabPreventedPayload {
  readonly selectedScreenKey: string;
  readonly provenance: number;
  readonly preventedScreenKey: string;
  constructor(event: TabDecision) {
    this.selectedScreenKey = event.selectedScreenKey;
    this.provenance = event.provenance;
    this.preventedScreenKey = event.preventedScreenKey;
  }
}

@Component
struct OriginalWorkspaceTabsHost {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  private controller: TabsController = new TabsController();
  private protocol: OriginalTabsProtocol = new OriginalTabsProtocol();
  private authority: TabVisualFence = new TabVisualFence();
  private lifecycle: Map<number, string> = new Map();
  private areaRatios: Map<number, number> = new Map();
  private rows: OriginalTabRow[] = [];
  @State private slots: TabContentBinding[] = [];
  @State private barHidden: boolean = false;
  private initialIndex: number = 0;
  private visualIndex: number = -1;
  private mountEpoch: number = 0;
  private committedVisible?: TabIdentity;
  private inputLocked: boolean = true;
  private nativeFault: boolean = false;
  private mounted: boolean = false;
  private tabsReady: boolean = false;
  private syncTimer: number = -1;
  private alignTimer: number = -1;
  private ackTimer: number = -1;
  private canRetrySlot: boolean = false;
  private stopHost?: () => void;
  private stopScreens: Map<number, () => void> = new Map();

  aboutToAppear(): void {
    this.mounted = true;
    this.stopHost = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (_d: Descriptor): void => {
      this.queueProps(true);
    });
    this.queueProps(true);
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.tabsReady = false;
    this.inputLocked = true;
    if (this.syncTimer !== -1) clearTimeout(this.syncTimer);
    if (this.alignTimer !== -1) clearTimeout(this.alignTimer);
    if (this.ackTimer !== -1) clearTimeout(this.ackTimer);
    this.syncTimer = -1;
    this.alignTimer = -1;
    this.ackTimer = -1;
    this.authority.invalidate();
    this.stopHost?.();
    for (const stop of this.stopScreens.values()) stop();
    this.stopScreens.clear();
    this.lifecycle.clear();
    this.areaRatios.clear();
  }

  private queueProps(canRetry: boolean): void {
    if (canRetry) this.canRetrySlot = true;
    if (!this.mounted || this.syncTimer !== -1) return;
    // NodeContent is populated by the CAPI mounting pass after the ArkTS
    // descriptor callbacks. Never substitute an empty View for a missing tag.
    this.syncTimer = setTimeout((): void => {
      this.syncTimer = -1;
      if (this.mounted) this.syncProps();
    }, 0);
  }

  private syncProps(): void {
    const registry = this.ctx.descriptorRegistry;
    if ((registry.getDescriptor(this.tag) === undefined)) return;
    const host = registry.getDescriptor<RNSTabsHostIOS.Descriptor>(this.tag);
    const raw = host.rawProps;
    if (host.type !== RNSTabsHostIOS.NAME || raw.tabBarControllerMode === 'tabSidebar' ||
      (raw.prominentScreenKey !== undefined && raw.prominentScreenKey.length > 0)) {
      this.inputLocked = true;
      throw new Error('Original compact tabs cannot route sidebar or prominent tab');
    }

    const latestRows: OriginalTabRow[] = [];
    const next: TabContentBinding[] = [];
    const tags: Set<number> = new Set();
    for (const tag of host.childrenTags) {
      tags.add(tag);
      const screen = registry.getDescriptor<RNSTabsScreenIOS.Descriptor>(tag);
      if (!this.stopScreens.has(tag)) {
        this.stopScreens.set(tag, registry.subscribeToDescriptorChanges(tag, (_d: Descriptor): void => {
          this.queueProps(true);
        }));
      }
      const config = screen.rawProps;
      const row: OriginalTabRow = {
        parentTag: screen.parentTag ?? 0, tag: tag, nativeType: screen.type,
        screenKey: config.screenKey, contentReady: config.contentReady !== false,
        preventNativeSelection: config.preventNativeSelection === true
      };
      latestRows.push(row);
    }
    validateOriginalTabs(this.tag, latestRows);
    for (const existing of this.stopScreens.keys()) {
      if (!tags.has(existing)) {
        this.stopScreens.get(existing)?.();
        this.stopScreens.delete(existing);
      }
    }

    for (const row of latestRows) {
      const content = this.ctx.getContentForTag(row.tag);
      if (content === undefined) {
        this.inputLocked = true;
        if (this.canRetrySlot) {
          this.canRetrySlot = false;
          this.queueProps(false);
          return;
        }
        throw new Error('Original tabs native Screen child slot is not registered');
      }
      const d = registry.getDescriptor<RNSTabsScreenIOS.Descriptor>(row.tag);
      const title = d.rawProps.title;
      const label = typeof title === 'string' && title.length > 0 ? title :
        d.rawProps.tabBarItemAccessibilityLabel ?? '';
      next.push(new TabContentBinding(new TabIdentity(row.tag, row.screenKey), content, label));
    }
    if (this.slots.length > 0 && (this.slots.length !== next.length ||
      !this.slots.every((current: TabContentBinding, index: number): boolean =>
        sameTab(current.id, next[index].id) && current.content === next[index].content))) {
      // The compact candidate does not pretend that an in-flight ArkUI index
      // belongs to a freshly reconfigured slot. A separate verified remount
      // handshake is required for live add/remove/reorder or tag replacement.
      this.inputLocked = true;
      this.authority.invalidate();
      this.ctx.logger.warn('Original compact tabs withheld a changed live Fabric slot topology');
      return;
    }

    const req = raw.navStateRequest;
    if (req === undefined || next.length === 0) return;

    const decision = this.protocol.submitJs(req.selectedScreenKey, req.baseProvenance,
      raw.rejectStaleNavStateUpdates === true, latestRows);
    this.rows = latestRows;
    this.barHidden = raw.tabBarHidden === true;
    if (this.slots.length === 0) {
      const chosen = presentationIndex(latestRows, this.protocol.selectedScreenKey, undefined);
      if (chosen < 0) return;
      this.initialIndex = chosen;
      this.mountEpoch += 1;
      this.slots = next;
    }
    this.inputLocked = this.nativeFault;
    this.emitSelection(decision);
    for (const bound of this.slots) this.completeVisibleLifecycle(bound);
    this.queueAlignment();
  }

  private emitSelection(e: TabDecision): void {
    const emitter = new RNSTabsHostIOS.EventEmitter(this.ctx.rnInstance, this.tag);
    if (e.kind === 'selected') {
      emitter.emit('tabSelected', new TabSelectedPayload(e));
    } else if (e.kind === 'rejected') {
      emitter.emit('tabSelectionRejected', new TabRejectedPayload(e));
    } else if (e.kind === 'prevented') {
      emitter.emit('tabSelectionPrevented', new TabPreventedPayload(e));
    }
  }

  private tabBarTap(index: number): void {
    if (this.inputLocked || !this.tabsReady || this.syncTimer !== -1 || index < 0 || index >= this.slots.length ||
      !this.screenIsLive(this.slots[index])) return;
    this.emitSelection(this.protocol.nativeTap(this.slots[index].id.screenKey, this.barHidden, this.rows));
    // Apply measured selection separately from the native click callback,
    // after ArkUI's own click-driven index proposal has been intercepted.
    this.queueAlignment();
  }

  private admitArkUIIndex(index: number): boolean {
    if (this.inputLocked || index < 0 || index >= this.slots.length || !this.screenIsLive(this.slots[index])) return false;
    return this.authority.permits(this.mountEpoch, index, this.slots[index].id);
  }

  private tabsDidAppear(): void {
    this.tabsReady = true;
    this.visualIndex = this.initialIndex;
    this.queueAlignment();
  }

  private tabsDidChange(index: number): void {
    if (!this.tabsReady || index < 0 || index >= this.slots.length) return;
    if (index === this.visualIndex && !this.authority.hasPending()) return;
    if (!this.authority.observe(this.mountEpoch, index, this.slots[index].id)) {
      this.quarantineVisualCallback();
      return;
    }
    if (this.ackTimer !== -1) clearTimeout(this.ackTimer);
    this.ackTimer = -1;
    this.visualIndex = index;
    // Physical onChange acknowledges the controlled shift only. It must
    // never produce a second user event or feed navigation state back to JS.
    this.queueAlignment();
  }

  private quarantineVisualCallback(): void {
    this.nativeFault = true;
    this.inputLocked = true;
    this.authority.invalidate();
    this.ctx.logger.warn('Original compact tabs withheld an unmatched ArkUI index callback');
  }

  private queueAlignment(): void {
    if (!this.tabsReady || this.inputLocked || this.alignTimer !== -1) return;
    this.alignTimer = setTimeout((): void => {
      this.alignTimer = -1;
      if (!this.mounted || !this.tabsReady || this.inputLocked || this.authority.hasPending()) return;
      const shown = this.committedVisible ?? (this.visualIndex >= 0 ? this.slots[this.visualIndex]?.id : undefined);
      const desired = presentationIndex(this.rows, this.protocol.selectedScreenKey, shown);
      if (desired < 0 || desired === this.visualIndex) return;
      if (!this.authority.begin(this.mountEpoch, desired, this.slots[desired].id)) return;
      this.ackTimer = setTimeout((): void => {
        this.ackTimer = -1;
        if (this.authority.hasPending()) this.quarantineVisualCallback();
      }, 1000);
      this.controller.changeIndex(desired);
    }, 0);
  }

  private screenIsLive(slot: TabContentBinding): boolean {
    const registry = this.ctx.descriptorRegistry;
    if ((registry.getDescriptor(slot.id.tag) === undefined)) return false;
    const d = registry.getDescriptor<RNSTabsScreenIOS.Descriptor>(slot.id.tag);
    return d.type === RNSTabsScreenIOS.NAME && d.parentTag === this.tag && d.rawProps.screenKey === slot.id.screenKey;
  }

  private onWillShowTab(slot: TabContentBinding): void {
    if (!this.screenIsLive(slot)) return;
    this.lifecycle.set(slot.id.tag, 'showing');
    this.completeVisibleLifecycle(slot);
  }

  private onWillHideTab(slot: TabContentBinding): void {
    if (!this.screenIsLive(slot)) return;
    if (this.lifecycle.get(slot.id.tag) === 'visible') {
      this.lifecycle.set(slot.id.tag, 'hiding');
      new RNSTabsScreenIOS.EventEmitter(this.ctx.rnInstance, slot.id.tag).emit('willDisappear', new TabLifecyclePayload());
    } else {
      this.lifecycle.delete(slot.id.tag);
    }
  }

  private onTabVisibleArea(slot: TabContentBinding, _crossingUp: boolean, ratio: number): void {
    if (!this.screenIsLive(slot)) return;
    this.areaRatios.set(slot.id.tag, Number.isFinite(ratio) && ratio >= 0 && ratio <= 1 ? ratio : 0);
    this.completeVisibleLifecycle(slot);
  }

  private completeVisibleLifecycle(slot: TabContentBinding): void {
    if (!this.screenIsLive(slot)) return;
    const phase = this.lifecycle.get(slot.id.tag);
    const ratio = this.areaRatios.get(slot.id.tag) ?? 0;
    const ready = this.rows.some((r: OriginalTabRow): boolean =>
      r.tag === slot.id.tag && r.screenKey === slot.id.screenKey && r.contentReady);
    const emitter = new RNSTabsScreenIOS.EventEmitter(this.ctx.rnInstance, slot.id.tag);
    if (phase === 'showing' && ratio > 0 && ready) {
      this.lifecycle.set(slot.id.tag, 'visible');
      this.committedVisible = slot.id;
      emitter.emit('willAppear', new TabLifecyclePayload());
      emitter.emit('didAppear', new TabLifecyclePayload());
      publishOriginalWorkspaceVisibility(this.ctx.rnInstance);
    } else if (phase === 'hiding' && ratio === 0) {
      this.lifecycle.delete(slot.id.tag);
      emitter.emit('didDisappear', new TabLifecyclePayload());
    }
  }

  @Builder
  private realTab(slot: TabContentBinding): void {
    TabContent() {
      Column() {
        RNViewBase({ ctx: this.ctx, tag: slot.id.tag }) {
          ContentSlot(slot.content)
        }
      }
        .width('100%')
        .height('100%')
        .onVisibleAreaChange([0.0, 1.0], (visible: boolean, ratio: number): void => {
          this.onTabVisibleArea(slot, visible, ratio);
        })
    }
      .tabBar(slot.label)
      .onWillShow((): void => { this.onWillShowTab(slot); })
      .onWillHide((): void => { this.onWillHideTab(slot); })
  }

  build() {
    if (this.slots.length > 0) {
      Tabs({ barPosition: BarPosition.End, index: this.initialIndex, controller: this.controller }) {
        ForEach(this.slots, (slot: TabContentBinding): void => { this.realTab(slot); },
          (slot: TabContentBinding): string => slot.id.tag.toString() + ':' + slot.id.screenKey)
      }
        // The property applies to the genuine ArkUI TabBar, not TabContent.
        .barHeight(originalBarHeight(this.barHidden))
        .scrollable(false)
        .animationDuration(0)
        .onAppear((): void => { this.tabsDidAppear(); })
        .onTabBarClick((index: number): void => { this.tabBarTap(index); })
        .onContentWillChange((_current: number, next: number): boolean => { return this.admitArkUIIndex(next); })
        .onChange((index: number): void => { this.tabsDidChange(index); })
        .width('100%')
        .height('100%')
    }
  }
}

@Component
struct OriginalTabScreenMountAnchor {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  aboutToAppear(): void {
    if (this.ctx.descriptorRegistry.getDescriptor(this.tag).type !== RNSTabsScreenIOS.NAME ||
      this.ctx.getContentForTag(this.tag) === undefined) {
      throw new Error('Original tabs rejected a foreign Fabric mount anchor');
    }
  }
  build() {
    // Required per-tag FrameNode for the RNOH CAPI fallback factory. It
    // never consumes child NodeContent; the matching TabContent above does.
    Stack().width(0).height(0).visibility(Visibility.None).hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
  }
}

@Builder
function buildOriginalWorkspaceTabsHost(ctx: ComponentBuilderContext): void {
  OriginalWorkspaceTabsHost({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}
@Builder
function buildOriginalWorkspaceTabsScreen(ctx: ComponentBuilderContext): void {
  OriginalTabScreenMountAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}

export class OriginalWorkspaceTabsPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const result: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    result.set(RNSTabsHostIOS.NAME, wrapBuilder(buildOriginalWorkspaceTabsHost));
    result.set(RNSTabsScreenIOS.NAME, wrapBuilder(buildOriginalWorkspaceTabsScreen));
    return result;
  }
}
