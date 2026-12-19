import { IosTheme } from '../pages/components/IosTheme';
import { ComponentBuilderContext, Descriptor, RNComponentContext, RNOHPackage, RNViewBase } from '@rnoh/react-native-openharmony';
import { Content } from '@ohos.arkui.node';
import { RNSSplitHost } from './generated/components/RNSSplitHost';
import { RNSSplitScreen } from './generated/components/RNSSplitScreen';
import {
  identifySplitSlots, isMeasuredBox, matchesMeasuredSplit, OriginalSplitChild,
  OriginalSplitPolicy, SplitChildSlot, SplitPlan, SplitPreferences, SplitRole,
  SplitViewport, splitStageEvent
} from './OriginalSplitPolicy';

class SplitFabricBinding {
  public readonly slot: SplitChildSlot;
  public readonly content: Content;
  constructor(slot: SplitChildSlot, content: Content) {
    this.slot = slot;
    this.content = content;
  }
}
class SplitEmptyEvent {}
class SplitDisplayEvent {
  readonly currentDisplayMode: string;
  readonly nextDisplayMode: string;
  constructor(current: string, next: string) {
    this.currentDisplayMode = current;
    this.nextDisplayMode = next;
  }
}

interface MeasuredSplitAck {
  readonly measureSequence?: number;
  readonly measuredWidth?: number;
  readonly measuredHeight?: number;
}
class MeasuredColumn {
  public width: number = 0;
  public height: number = 0;
  public visible: boolean = false;
  public visibilityObserved: boolean = false;
  public sequence: number = 0;
}
class MeasuredColumnPayload {
  readonly measuredWidth: number;
  readonly measuredHeight: number;
  readonly measureSequence: number;
  constructor(width: number, height: number, sequence: number) {
    this.measuredWidth = width;
    this.measuredHeight = height;
    this.measureSequence = sequence;
  }
}

function vpFromArea(length: Length): number {
  if (typeof length === 'number') return length;
  if (typeof length === 'string' && /^\d+(\.\d+)?vp$/.test(length)) {
    return Number(length.substring(0, length.length - 2));
  }
  return 0; // No font/pixel/percent coercion and no posture guess.
}

@Component
struct OriginalWorkspaceSplitHost {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  @State private primary: SplitFabricBinding | undefined = undefined;
  @State private secondary: SplitFabricBinding | undefined = undefined;
  @State private wanted: SplitPlan | undefined = undefined;
  private inspectorTag: number = 0;
  private applied?: SplitPlan;
  private hostWidth: number = 0;
  private hostHeight: number = 0;
  private measureSequence: number = 0;
  private observed: Map<number, MeasuredColumn> = new Map();
  private policy: OriginalSplitPolicy = new OriginalSplitPolicy();
  private stopHost?: () => void;
  private stopScreens: Map<number, () => void> = new Map();
  private stopCommands: (() => void)[] = [];
  private mounted: boolean = false;
  private canRetrySlot: boolean = false;
  private commandsAllowed: boolean = false;
  private wantSync: number = -1;

  aboutToAppear(): void {
    this.mounted = true;
    this.stopHost = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (_d: Descriptor): void => {
      this.queueSync(true);
    });
    const commands = new RNSSplitHost.CommandReceiver(this.ctx.componentCommandReceiver, this.tag);
    this.stopCommands.push(commands.subscribe('showColumn', (args: [string]): void => {
      this.handleCommand('showColumn', args);
    }));
    this.stopCommands.push(commands.subscribe('hideColumn', (args: [string]): void => {
      this.handleCommand('hideColumn', args);
    }));
    this.queueSync(true);
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.commandsAllowed = false;
    if (this.wantSync !== -1) clearTimeout(this.wantSync);
    this.wantSync = -1;
    this.stopHost?.();
    for (const drop of this.stopCommands) drop();
    this.stopCommands = [];
    for (const drop of this.stopScreens.values()) drop();
    this.stopScreens.clear();
    this.observed.clear();
    this.applied = undefined;
    this.wanted = undefined;
    this.hostWidth = 0;
    this.hostHeight = 0;
  }

  private handleCommand(name: string, args: [string]): void {
    if (!this.mounted || !this.commandsAllowed || !Array.isArray(args) || args.length !== 1 || typeof args[0] !== 'string' ||
      this.primary === undefined || this.secondary === undefined ||
      !this.isLive(this.primary) || !this.isLive(this.secondary)) return;
    if (this.policy.command(name, args[0], this.wanted)) this.queueSync(false);
  }

  private queueSync(canRetry: boolean): void {
    if (canRetry) this.canRetrySlot = true;
    if (!this.mounted || this.wantSync !== -1) return;
    this.wantSync = setTimeout((): void => {
      this.wantSync = -1;
      if (this.mounted) this.syncFabric();
    }, 0);
  }

  private readViewport(area: Area): void {
    const width = vpFromArea(area.width);
    const height = vpFromArea(area.height);
    if (!isMeasuredBox(width, height) || (width === this.hostWidth && height === this.hostHeight)) return;
    this.hostWidth = width;
    this.hostHeight = height;
    this.queueSync(false);
  }

  private isLive(binding: SplitFabricBinding): boolean {
    const r = this.ctx.descriptorRegistry;
    if ((r.getDescriptor(binding.slot.tag) === undefined)) return false;
    const d = r.getDescriptor<RNSSplitScreen.Descriptor>(binding.slot.tag);
    return d.type === RNSSplitScreen.NAME && d.parentTag === this.tag && d.rawProps.columnType !== 'inspector';
  }

  private syncFabric(): void {
    const registry = this.ctx.descriptorRegistry;
    if ((registry.getDescriptor(this.tag) === undefined)) return;
    const host = registry.getDescriptor<RNSSplitHost.Descriptor>(this.tag);
    if (host.type !== RNSSplitHost.NAME) return;
    const children: OriginalSplitChild[] = [];
    const tags: Set<number> = new Set();

    for (const tag of host.childrenTags) {
      const screen = registry.getDescriptor<RNSSplitScreen.Descriptor>(tag);
      const row: OriginalSplitChild = { parent: screen.parentTag ?? 0, tag: tag, nativeName: screen.type, type: screen.rawProps.columnType };
      children.push(row);
      tags.add(tag);
      if (!this.stopScreens.has(tag)) {
        this.stopScreens.set(tag, registry.subscribeToDescriptorChanges(tag, (_d: Descriptor): void => {
          this.queueSync(true);
        }));
      }
    }
    for (const tag of this.stopScreens.keys()) {
      if (!tags.has(tag)) {
        this.stopScreens.get(tag)?.();
        this.stopScreens.delete(tag);
        this.observed.delete(tag);
      }
    }
    this.commandsAllowed = false;
    const slots = identifySplitSlots(this.tag, children);
    if (slots.length < 2) return;
    const left = slots.find((x: SplitChildSlot): boolean => x.role === 'primary');
    const right = slots.find((x: SplitChildSlot): boolean => x.role === 'secondary');
    const aux = slots.find((x: SplitChildSlot): boolean => x.role === 'inspector');
    if (left === undefined || right === undefined) return;
    if ((this.primary !== undefined && this.primary.slot.tag !== left.tag) ||
        (this.secondary !== undefined && this.secondary.slot.tag !== right.tag)) {
      this.ctx.logger.warn('Original split requires a fresh host for changed Fabric columns');
      this.primary = undefined;
      this.secondary = undefined;
      this.wanted = undefined;
      this.applied = undefined;
      this.observed.clear();
      return;
    }

    const a = this.ctx.getContentForTag(left.tag);
    const b = this.ctx.getContentForTag(right.tag);
    if (a === undefined || b === undefined) {
      if (this.canRetrySlot) {
        this.canRetrySlot = false;
        this.queueSync(false);
      } else {
        this.ctx.logger.warn('Original split withheld missing real Fabric column content');
      }
      return;
    }
    if (this.primary === undefined) this.primary = new SplitFabricBinding(left, a);
    if (this.secondary === undefined) this.secondary = new SplitFabricBinding(right, b);

    const raw = host.rawProps;
    if (raw.showInspector === true) {
      // Closed Inspector descriptors are allowed and retained by Fabric,
      // but not consumed by this 2-column port. Never claim a dismissal.
      if (this.inspectorTag !== (aux?.tag ?? -1)) {
        this.ctx.logger.warn('Original split inspector presentation is not registered');
        this.inspectorTag = aux?.tag ?? -1;
      }
      return;
    }
    this.inspectorTag = 0;
    const metrics = raw.columnMetrics;
    const prefs: SplitPreferences = {
      preferredMode: raw.preferredDisplayMode ?? 'automatic',
      preferredBehavior: raw.preferredSplitBehavior ?? 'automatic',
      portraitMode: raw.portraitPreferredDisplayMode ?? 'automatic',
      portraitBehavior: raw.portraitPreferredSplitBehavior ?? 'automatic',
      compactTop: raw.topColumnForCollapsing ?? 'default',
      minimumPrimary: metrics?.minimumPrimaryColumnWidth,
      maximumPrimary: metrics?.maximumPrimaryColumnWidth,
      preferredPrimary: metrics?.preferredPrimaryColumnWidthOrFraction,
      minimumSecondary: metrics?.minimumSecondaryColumnWidth,
      trailing: raw.primaryEdge === 'trailing'
    };
    this.policy.acceptPreferred(prefs);
    const box: SplitViewport = { width: this.hostWidth, height: this.hostHeight };
    const plan = this.policy.plan(box, prefs);
    if (plan === undefined) return;
    this.commandsAllowed = true;
    if (this.wanted === undefined || this.planChanged(this.wanted, plan)) {
      const current = this.applied;
      const events = new RNSSplitHost.EventEmitter(this.ctx.rnInstance, this.tag);
      if (current !== undefined && !current.collapsed && !plan.collapsed && current.mode !== plan.mode) {
        events.emit('displayModeWillChange', new SplitDisplayEvent(current.mode, plan.mode));
      }
      if (this.primary !== undefined) this.willChangeVisibility(this.primary, current?.primaryVisible ?? false, plan.primaryVisible);
      if (this.secondary !== undefined) this.willChangeVisibility(this.secondary, current?.secondaryVisible ?? false, plan.secondaryVisible);
      this.wanted = plan;
      AppStorage.setOrCreate<boolean>('t3OriginalWideSplitActive', !plan.collapsed && plan.viewportWidth >= 720);
    }
    this.applyLayoutReceipt();
  }

  private planChanged(a: SplitPlan, b: SplitPlan): boolean {
    return a.variant !== b.variant || a.mode !== b.mode || a.primaryVisible !== b.primaryVisible ||
      a.secondaryVisible !== b.secondaryVisible || a.primaryWidth !== b.primaryWidth ||
      a.secondaryWidth !== b.secondaryWidth || a.viewportWidth !== b.viewportWidth ||
      a.viewportHeight !== b.viewportHeight || a.trailing !== b.trailing;
  }

  private willChangeVisibility(b: SplitFabricBinding, prev: boolean, next: boolean): void {
    if (prev === next || !this.isLive(b)) return;
    const emitter = new RNSSplitScreen.EventEmitter(this.ctx.rnInstance, b.slot.tag);
    emitter.emit(next ? 'willAppear' : 'willDisappear', new SplitEmptyEvent());
  }

  private stateFor(b: SplitFabricBinding): MeasuredColumn {
    let current = this.observed.get(b.slot.tag);
    if (current === undefined) {
      current = new MeasuredColumn();
      this.observed.set(b.slot.tag, current);
    }
    return current;
  }

  private observeColumnBox(b: SplitFabricBinding, area: Area): void {
    if (!this.mounted || !this.isLive(b)) return;
    const width = vpFromArea(area.width);
    const height = vpFromArea(area.height);
    const plan = this.wanted;
    if (plan === undefined || !isMeasuredBox(width, height)) return;
    const shouldShow = b.slot.role === 'primary' ? plan.primaryVisible : plan.secondaryVisible;
    const targetWidth = b.slot.role === 'primary' ? plan.primaryWidth : plan.secondaryWidth;
    if (!shouldShow || Math.abs(width - targetWidth) > 2 || Math.abs(height - plan.viewportHeight) > 2) return;
    const receipt = this.stateFor(b);
    if (receipt.width !== width || receipt.height !== height || receipt.sequence === 0) {
      this.measureSequence += 1;
      receipt.width = width;
      receipt.height = height;
      receipt.sequence = this.measureSequence;
      this.ctx.rnInstance.updateState(RNSSplitScreen.NAME, b.slot.tag,
        new MeasuredColumnPayload(width, height, receipt.sequence));
    }
    this.applyLayoutReceipt();
  }

  private observeColumnVisibility(b: SplitFabricBinding, ratio: number): void {
    if (!this.mounted || !this.isLive(b) || !Number.isFinite(ratio) || ratio < 0 || ratio > 1) return;
    const measurement = this.stateFor(b);
    measurement.visible = ratio > 0;
    measurement.visibilityObserved = true;
    this.applyLayoutReceipt();
  }

  private sidebarShown(visible: boolean): void {
    // Native callback, not an assumption from a requested state. The primary
    // column also reports a real area/visibility receipt independently.
    if (this.primary === undefined || !this.isLive(this.primary) || this.wanted?.primaryVisible !== visible) return;
    if (!visible) this.observeColumnVisibility(this.primary, 0);
  }

  private measuredAndFabricAcked(b: SplitFabricBinding, visible: boolean): MeasuredColumn | undefined {
    const box = this.observed.get(b.slot.tag);
    if (!this.isLive(b) || box === undefined || !box.visibilityObserved) return undefined;
    if (!visible) return box;
    const d = this.ctx.descriptorRegistry.getDescriptor<RNSSplitScreen.Descriptor>(b.slot.tag);
    const ack = d.state as MeasuredSplitAck;
    if (box.sequence <= 0 || ack.measureSequence !== box.sequence ||
      ack.measuredWidth !== box.width || ack.measuredHeight !== box.height) return undefined;
    return box;
  }

  private applyLayoutReceipt(): void {
    if (!this.mounted || !this.commandsAllowed) return;
    const plan = this.wanted;
    if (plan === undefined || this.primary === undefined || this.secondary === undefined) return;
    const prev = this.applied;
    if (prev !== undefined && !this.planChanged(prev, plan)) return;
    const a = this.measuredAndFabricAcked(this.primary, plan.primaryVisible);
    const b = this.measuredAndFabricAcked(this.secondary, plan.secondaryVisible);
    if (!matchesMeasuredSplit(plan, a, b)) return;
    this.applied = plan;
    const host = new RNSSplitHost.EventEmitter(this.ctx.rnInstance, this.tag);
    const transition = splitStageEvent(prev, plan);
    if (transition === 'collapse') host.emit('collapse', new SplitEmptyEvent());
    if (transition === 'expand') host.emit('expand', new SplitEmptyEvent());
    if (prev?.primaryVisible !== plan.primaryVisible) this.didChangeVisibility(this.primary, plan.primaryVisible, prev !== undefined);
    if (prev?.secondaryVisible !== plan.secondaryVisible) this.didChangeVisibility(this.secondary, plan.secondaryVisible, prev !== undefined);
  }

  private didChangeVisibility(binding: SplitFabricBinding, visible: boolean, hadPrior: boolean): void {
    if ((!visible && !hadPrior) || !this.isLive(binding)) return;
    new RNSSplitScreen.EventEmitter(this.ctx.rnInstance, binding.slot.tag).emit(
      visible ? 'didAppear' : 'didDisappear', new SplitEmptyEvent());
  }

  @Builder
  private realColumn(binding: SplitFabricBinding, active: boolean): void {
    Column() {
      RNViewBase({ ctx: this.ctx, tag: binding.slot.tag }) {
        ContentSlot(binding.content)
      }
    }
      .width('100%')
      .height('100%')
      .backgroundColor(binding.slot.role === 'primary'
        ? (IosTheme.isDark ? '#FF151518' : '#FFEDEAF4')
        : (IosTheme.isDark ? '#FF0B0B0D' : '#FFF8F7F9'))
      .enabled(active)
      .hitTestBehavior(active ? HitTestMode.Default : HitTestMode.None)
      .accessibilityLevel(active ? 'auto' : 'no-hide-descendants')
      .onAreaChange((_old: Area, area: Area): void => { this.observeColumnBox(binding, area); })
      .onVisibleAreaChange([0.0, 1.0], (_up: boolean, ratio: number): void => {
        this.observeColumnVisibility(binding, ratio);
      })
  }

  @Builder
  private secondaryColumn(): void {
    if (this.secondary !== undefined && this.wanted !== undefined) {
      Stack() {
        this.realColumn(this.secondary, this.wanted.secondaryVisible && this.wanted.mode !== 'oneOverSecondary')
        if (this.wanted.mode === 'oneOverSecondary') {
          Blank()
            .width('100%')
            .height('100%')
            .backgroundColor(0x29000000)
            .accessibilityLevel('no')
            .transition(TransitionEffect.OPACITY.animation({ duration: 180, curve: Curve.EaseOut }))
            .onClick((): void => { this.handleCommand('hideColumn', ['primary']); })
        }
      }
        .width('100%')
        .height('100%')
        .visibility(this.wanted.secondaryVisible ? Visibility.Visible : Visibility.None)
    }
  }

  private sideBarType(): SideBarContainerType {
    if (this.wanted === undefined || this.wanted.collapsed || this.wanted.mode === 'oneOverSecondary') {
      return SideBarContainerType.Overlay;
    }
    return SideBarContainerType.Embed;
  }
  private requestedBarWidth(): number {
    const width = this.wanted?.primaryWidth ?? 0;
    return width > 0 ? width : 1;
  }

  build() {
    Stack() {
      if (this.primary !== undefined && this.secondary !== undefined && this.wanted !== undefined) {
        if (this.sideBarType() === SideBarContainerType.Embed) {
          SideBarContainer(SideBarContainerType.Embed) {
            this.realColumn(this.primary, this.wanted.primaryVisible)
            this.secondaryColumn()
          }
            .sideBarPosition(this.wanted.trailing ? SideBarPosition.End : SideBarPosition.Start)
            .showSideBar(this.wanted.primaryVisible)
            .showControlButton(false)
            .sideBarWidth(this.requestedBarWidth())
            .minSideBarWidth(this.requestedBarWidth())
            .maxSideBarWidth(this.requestedBarWidth())
            .minContentWidth(this.wanted.mode === 'oneBesideSecondary' ? this.wanted.secondaryWidth : 0)
            .autoHide(false)
            .divider(this.wanted.mode === 'oneBesideSecondary' ? { strokeWidth: 0.5, color: IosTheme.isDark ? '#26FFFFFF' : '#1A000000', startMargin: 0, endMargin: 0 } : null)
            .onChange((visible: boolean): void => { this.sidebarShown(visible); })
            .width('100%')
            .height('100%')
        } else {
          SideBarContainer(SideBarContainerType.Overlay) {
            this.realColumn(this.primary, this.wanted.primaryVisible)
            this.secondaryColumn()
          }
            .sideBarPosition(this.wanted.trailing ? SideBarPosition.End : SideBarPosition.Start)
            .showSideBar(this.wanted.primaryVisible)
            .showControlButton(false)
            .sideBarWidth(this.requestedBarWidth())
            .minSideBarWidth(this.requestedBarWidth())
            .maxSideBarWidth(this.requestedBarWidth())
            .minContentWidth(0)
            .autoHide(false)
            .divider(null)
            .onChange((visible: boolean): void => { this.sidebarShown(visible); })
            .width('100%')
            .height('100%')
        }
      }
    }
      .width('100%')
      .height('100%')
      .onAreaChange((_old: Area, area: Area): void => { this.readViewport(area); })
  }
}

@Component
struct OriginalSplitScreenAnchor {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  aboutToAppear(): void {
    if (this.ctx.descriptorRegistry.getDescriptor(this.tag).type !== RNSSplitScreen.NAME ||
      this.ctx.getContentForTag(this.tag) === undefined) {
      throw new Error('Original split rejected a foreign RNOH mount anchor');
    }
  }
  build() {
    // RNOH needs a FrameNode for the tag. The actual native SideBarContainer
    // column is the sole consumer of this tag's original Fabric children.
    Stack().width(0).height(0).visibility(Visibility.None).hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
  }
}

@Builder
function buildOriginalWorkspaceSplitHost(ctx: ComponentBuilderContext): void {
  OriginalWorkspaceSplitHost({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}
@Builder
function buildOriginalWorkspaceSplitScreen(ctx: ComponentBuilderContext): void {
  OriginalSplitScreenAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag })
}

export class OriginalWorkspaceSplitPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const result: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    result.set(RNSSplitHost.NAME, wrapBuilder(buildOriginalWorkspaceSplitHost));
    result.set(RNSSplitScreen.NAME, wrapBuilder(buildOriginalWorkspaceSplitScreen));
    return result;
  }
}
