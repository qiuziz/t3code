import { UIContext, window } from '@kit.ArkUI';
import { Content } from '@ohos.arkui.node';
import {
  ComponentBuilderContext, RNComponentContext, RNInstance, RNOHPackage, RNViewBase
} from '@rnoh/react-native-openharmony';
import {
  OriginalRootSafeArea, OriginalSafeAreaFrame, OriginalSafeAreaMetrics
} from '../OriginalRootSafeArea';
import { RNCSafeAreaProvider } from './generated/components/RNCSafeAreaProvider';
import type { Descriptor } from '@rnoh/react-native-openharmony';

class SafeAreaProviderClaim {}

class SafeAreaWindowLease {
  readonly stage: window.WindowStage;
  private readonly ownerIsCurrent: () => boolean;
  private active: boolean = true;
  private rootTag: number = 0;
  private rootClaim: SafeAreaProviderClaim | null = null;
  private surfaceViewport: OriginalSafeAreaFrame | null = null;
  private pulse: (() => void) | undefined = undefined;

  constructor(stage: window.WindowStage, ownerIsCurrent: () => boolean) {
    this.stage = stage;
    this.ownerIsCurrent = ownerIsCurrent;
  }

  isCurrent(): boolean {
    try { return this.active && this.ownerIsCurrent(); }
    catch (_error) { return false; }
  }

  claim(tag: number, claimant: SafeAreaProviderClaim): boolean {
    if (!Number.isSafeInteger(tag) || tag <= 0 || !this.isCurrent()) return false;
    if (this.rootClaim === null && (this.rootTag === 0 || this.rootTag === tag)) {
      this.rootTag = tag;
      this.rootClaim = claimant;
    }
    return this.owns(tag, claimant);
  }

  owns(tag: number, claimant: SafeAreaProviderClaim): boolean {
    return this.isCurrent() && this.rootTag === tag && this.rootClaim === claimant;
  }

  observe(tag: number, claimant: SafeAreaProviderClaim, listener: () => void): void {
    if (this.owns(tag, claimant)) this.pulse = listener;
  }

  offerSurfaceViewport(box: OriginalSafeAreaFrame | null): void {
    if (!this.isCurrent()) return;
    this.surfaceViewport = box;
    this.pulse?.();
  }

  readSurfaceViewport(tag: number, claimant: SafeAreaProviderClaim): OriginalSafeAreaFrame | null {
    return this.owns(tag, claimant) ? this.surfaceViewport : null;
  }

  release(tag: number, claimant: SafeAreaProviderClaim): void {
    if (this.rootTag !== tag || this.rootClaim !== claimant) return;
    this.rootClaim = null;
    this.pulse = undefined;
  }

  invalidate(): void {
    this.active = false;
    this.surfaceViewport = null;
    this.pulse = undefined;
  }
}

const windowLeases: Map<RNInstance, SafeAreaWindowLease> = new Map<RNInstance, SafeAreaWindowLease>();
const boundInstances: WeakSet<RNInstance> = new WeakSet<RNInstance>();

/** Explicit registration after the owned instance is created, before it runs the original JS. */
export function bindOriginalSafeAreaWindow(instance: RNInstance, stage: window.WindowStage,
  current: () => boolean): (() => void) | null {
  // Fabric can still have one old native event queued after teardown. A different
  // window must use a new RN instance; never remap that old tag's generation.
  if (boundInstances.has(instance)) return null;
  boundInstances.add(instance);
  const lease = new SafeAreaWindowLease(stage, current);
  windowLeases.set(instance, lease);
  return (): void => {
    lease.invalidate();
    if (windowLeases.get(instance) === lease) windowLeases.delete(instance);
  };
}

// FrameNode size is physical px, its window offset is returned in vp.
function measuredRootPx(ui: UIContext, id: string): OriginalSafeAreaFrame | null {
  const node = ui.getFrameNodeById(id);
  if (node === null) return null;
  const where = node.getPositionToWindow();
  const size = node.getMeasuredSize();
  const x = where.x;
  const y = where.y;
  const w = size.width;
  const h = size.height;
  if (typeof x !== 'number' || typeof y !== 'number' || typeof w !== 'number' || typeof h !== 'number' ||
    !Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(w) || !Number.isFinite(h)) return null;
  const px = Math.round(ui.vp2px(x));
  const py = Math.round(ui.vp2px(y));
  if (!Number.isFinite(px) || !Number.isFinite(py) || px < 0 || py < 0 || Math.round(w) < 1 || Math.round(h) < 1) return null;
  return { x: px || 0, y: py || 0, width: Math.round(w), height: Math.round(h) };
}

interface OwnedWindowPositionPx { readonly x: number; readonly y: number; }
function measuredWindowPositionPx(ui: UIContext, id: string): OwnedWindowPositionPx | null {
  const node = ui.getFrameNodeById(id);
  if (node === null) return null;
  const where = node.getPositionToWindow();
  const x = where.x;
  const y = where.y;
  if (typeof x !== 'number' || typeof y !== 'number' || !Number.isFinite(x) || !Number.isFinite(y)) return null;
  const px = Math.round(ui.vp2px(x));
  const py = Math.round(ui.vp2px(y));
  if (!Number.isFinite(px) || !Number.isFinite(py) || px < 0 || py < 0) return null;
  return { x: px || 0, y: py || 0 };
}

function sameMeasuredSize(ui: UIContext, box: OriginalSafeAreaFrame, width: number, height: number): boolean {
  return Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0 &&
    Math.round(ui.vp2px(width)) === box.width && Math.round(ui.vp2px(height)) === box.height;
}

/** Reads a known attached ArkUI viewport and independently reconciles the
 * positive area event from that same node. No general window-size fallback. */
export function measureOriginalOwnedPageViewport(ui: UIContext, id: string, area: Area): OriginalSafeAreaFrame | null {
  try {
    const width = area.width;
    const height = area.height;
    if (typeof width !== 'number' || typeof height !== 'number') return null;
    const box = measuredRootPx(ui, id);
    return box !== null && sameMeasuredSize(ui, box, width, height) ? box : null;
  } catch (_error) {
    return null;
  }
}

export function originalSafeAreaSurfaceId(instance: RNInstance): string {
  return 't3-original-rnoh-surface-viewport-' + instance.getId().toString();
}

/** The actual attached outer RNApp slot, never a stock window-size guess. */
export function observeOriginalSafeAreaSurface(instance: RNInstance, ui: UIContext, area: Area): void {
  const lease = windowLeases.get(instance);
  if (lease === undefined || !lease.isCurrent()) return;
  let box: OriginalSafeAreaFrame | null = null;
  try {
    const width = area.width;
    const height = area.height;
    if (typeof width === 'number' && typeof height === 'number') {
      const measured = measuredRootPx(ui, originalSafeAreaSurfaceId(instance));
      if (measured !== null && sameMeasuredSize(ui, measured, width, height)) box = measured;
    }
  } catch (_error) {}
  if (lease.isCurrent() && windowLeases.get(instance) === lease) lease.offerSurfaceViewport(box);
}

const INITIAL_LAYOUT_RETRIES: number = 8;
const LAYOUT_PULSE_MS: number = 32;

@Component
struct OriginalSafeAreaFabricProvider {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  private fabricChildren: Content | undefined = undefined;
  private lease: SafeAreaWindowLease | undefined = undefined;
  private publisher: OriginalRootSafeArea | undefined = undefined;
  private win: window.Window | undefined = undefined;
  private initialLayoutRetries: number = 0;
  private emittedMeasuredInsets: boolean = false;
  private timer: number = -1;
  private stopDescriptor: (() => void) | undefined = undefined;
  private mounted: boolean = false;
  private readonly claim: SafeAreaProviderClaim = new SafeAreaProviderClaim();
  private readonly viewportPulse = (): void => { this.schedule(); };

  private nestedOrUnknown(): boolean {
    try {
      const registry = this.ctx.descriptorRegistry;
      const descriptor = registry.getDescriptor(this.tag);
      if (descriptor.type !== RNCSafeAreaProvider.NAME) return true;
      let parent = descriptor.parentTag;
      for (let depth = 0; depth < 64; depth++) {
        if (parent === undefined || parent === null || parent === 0) return false;
        const node = registry.getDescriptor(parent);
        if (node.type === RNCSafeAreaProvider.NAME || node.parentTag === parent) return true;
        parent = node.parentTag;
      }
    } catch (_error) { return true; }
    return true;
  }

  aboutToAppear(): void {
    this.mounted = true;
    this.fabricChildren = this.ctx.getContentForTag(this.tag);
    const lease = windowLeases.get(this.ctx.rnInstance);
    if (lease === undefined || this.fabricChildren === undefined || this.nestedOrUnknown() ||
      !lease.claim(this.tag, this.claim)) return;
    this.lease = lease;
    this.initialLayoutRetries = INITIAL_LAYOUT_RETRIES;
    this.emittedMeasuredInsets = false;
    try {
      const win = lease.stage.getMainWindowSync();
      this.win = win;
      this.publisher = new OriginalRootSafeArea(lease.stage, (): boolean => this.current());
      lease.observe(this.tag, this.claim, this.viewportPulse);
      this.stopDescriptor = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, (_next: Descriptor): void => {
        this.schedule();
      });
      win.on('avoidAreaChange', this.viewportPulse);
      win.on('windowSizeChange', this.viewportPulse);
      // Arm an initial settled read even if the first Area callback already ran.
      this.schedule();
    } catch (_error) { this.removeObservers(); }
  }

  private current(): boolean {
    const lease = this.lease;
    const win = this.win;
    if (!this.mounted || lease === undefined || win === undefined ||
      windowLeases.get(this.ctx.rnInstance) !== lease || !lease.owns(this.tag, this.claim)) return false;
    try {
      return !this.nestedOrUnknown() &&
        win.getWindowProperties().id === lease.stage.getMainWindowSync().getWindowProperties().id;
    } catch (_error) { return false; }
  }

  private viewport(ui: UIContext): OriginalSafeAreaFrame | null {
    const d = this.ctx.descriptorRegistry.getDescriptor(this.tag);
    if (d.type !== RNCSafeAreaProvider.NAME) return null;
    const frame = d.layoutMetrics.frame;
    // The actual RNViewBase Stack is keyed by the original Fabric component tag.
    const ownBox = measuredRootPx(ui, this.tag.toString());
    if (ownBox !== null && sameMeasuredSize(ui, ownBox, frame.size.width, frame.size.height)) return ownBox;
    // The ArkTS builder's wrapper sometimes has no ARK node geometry. Only
    // use the same owner's positively measured RNApp viewport when the
    // original root Fabric provider actually covers the same whole layout.
    const containingRoot = this.lease?.readSurfaceViewport(this.tag, this.claim);
    if (containingRoot === undefined || containingRoot === null ||
      !sameMeasuredSize(ui, containingRoot, frame.size.width, frame.size.height)) return null;
    // The ArkTS copy of Fabric layout normalizes origin. Use only the
    // provider's own native window position to confirm the enclosing slot.
    const actualOrigin = measuredWindowPositionPx(ui, this.tag.toString());
    if (actualOrigin === null || actualOrigin.x !== containingRoot.x || actualOrigin.y !== containingRoot.y) return null;
    return containingRoot;
  }

  private schedule(delay: number = 0): void {
    if (!this.current() || this.timer >= 0) return;
    // Area/window callbacks only trigger a pulse. Read geometry after layout
    // from the actual node in this owner's window, never an assumed viewport.
    this.timer = setTimeout((): void => {
      this.timer = -1;
      const win = this.win;
      const publisher = this.publisher;
      if (win === undefined || publisher === undefined || !this.current()) return;
      let box: OriginalSafeAreaFrame | null = null;
      try { box = this.viewport(this.getUIContext()); } catch (_error) {}
      if (box !== null && this.current()) {
        // The existing publisher still compares the measured box to BOTH
        // full live window snapshots and their genuine system/cutout insets.
        publisher.publish(box, (metrics: OriginalSafeAreaMetrics): void => {
          if (!this.current()) throw new Error('Original safe-area window retired');
          new RNCSafeAreaProvider.EventEmitter(this.ctx.rnInstance, this.tag).emit('insetsChange', metrics);
          this.emittedMeasuredInsets = true;
        });
      }
      if (!this.emittedMeasuredInsets && this.initialLayoutRetries > 0 && this.current()) {
        this.initialLayoutRetries--;
        this.schedule(LAYOUT_PULSE_MS);
      }
    }, delay);
  }

  private removeObservers(): void {
    if (this.timer >= 0) clearTimeout(this.timer);
    this.timer = -1;
    const win = this.win;
    this.stopDescriptor?.();
    this.stopDescriptor = undefined;
    this.publisher?.invalidate();
    this.publisher = undefined;
    this.initialLayoutRetries = 0;
    this.win = undefined;
    this.lease?.release(this.tag, this.claim);
    this.lease = undefined;
    if (win !== undefined) {
      try { win.off('avoidAreaChange', this.viewportPulse); } catch (_error) {}
      try { win.off('windowSizeChange', this.viewportPulse); } catch (_error) {}
    }
  }

  aboutToDisappear(): void {
    this.mounted = false;
    this.removeObservers();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      RNViewBase({ ctx: this.ctx, tag: this.tag }) {
        if (this.fabricChildren !== undefined) {
          ContentSlot(this.fabricChildren)
        }
      }
    }
      .width('100%')
      .height('100%')
      .onAreaChange((_old: Area, _current: Area): void => { this.schedule(); })
  }
}

@Builder
function buildOriginalSafeAreaProvider(builder: ComponentBuilderContext): void {
  OriginalSafeAreaFabricProvider({ ctx: builder.rnComponentContext, tag: builder.tag })
}

export class OriginalSafeAreaFabricPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const entries: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    entries.set(RNCSafeAreaProvider.NAME, wrapBuilder(buildOriginalSafeAreaProvider));
    return entries;
  }
}
