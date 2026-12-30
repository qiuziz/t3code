import { ComponentBuilderContext, Descriptor, RNComponentContext, RNOHPackage, RNViewBase } from '@rnoh/react-native-openharmony';
import { Content } from '@ohos.arkui.node';
import { RNSTabsHostIOS } from './generated/components/RNSTabsHostIOS';
import { RNSTabsScreenIOS } from './generated/components/RNSTabsScreenIOS';
import {
  OriginalTabRow, OriginalTabsProtocol, TabDecision, TabIdentity, TabVisualFence,
  originalBarHeight, presentationIndex, sameTab, validateOriginalTabs
} from './OriginalTabsPolicy';
import { publishOriginalWorkspaceVisibility } from './OriginalWorkspaceVisibilityFence';
import { IosTheme } from '../pages/components/IosTheme';
import { templatePngTint } from '../originalSidebarDock/SidebarDockPolicy';

function argbToHex(argb: number): string {
  return '#' + (argb >>> 0).toString(16).padStart(8, '0');
}

function argbWithAlpha(argb: number, alpha: number): string {
  const rgb = (argb >>> 0) & 0x00FFFFFF;
  const a = (alpha & 0xFF) << 24;
  return argbToHex((a | rgb) >>> 0);
}

function parseColorValueArgb(value: Object | undefined): number | undefined {
  if (typeof value === 'number' && Number.isFinite(value)) {
    return value >>> 0;
  }
  if (typeof value === 'string') {
    const trimmed = value.trim();
    if (/^#[0-9a-fA-F]{6}$/.test(trimmed)) {
      return (0xFF000000 | parseInt(trimmed.slice(1), 16)) >>> 0;
    }
    if (/^#[0-9a-fA-F]{8}$/.test(trimmed)) {
      return parseInt(trimmed.slice(1), 16) >>> 0;
    }
  }
  return undefined;
}

function tabVectorResource(iconType: string, iconName: string, selectedIconName: string, screenKey: string,
  label: string, selected: boolean): Resource | undefined {
  const kind = tabImageKind(iconType, iconName, screenKey, label);
  if (kind === 'pullRequests') {
    return $r('app.media.t3_tab_pull_request');
  }
  const raw = (selected && selectedIconName.length > 0 ? selectedIconName : iconName).toLowerCase();
  const key = screenKey.toLowerCase();
  const text = label.toLowerCase();
  if (raw.includes('bubble') || raw.includes('message') || key.includes('thread') || text === 'chats') {
    return selected ? $r('app.media.t3_tab_threads_fill') : $r('app.media.t3_tab_threads');
  }
  if (raw.includes('chart') || raw.includes('bar') || key.includes('usage') || text.includes('usage')) {
    return $r('app.media.t3_tab_usage');
  }
  if (raw.includes('gear') || key.includes('setting') || text.includes('setting') || text.includes('设置')) {
    return selected ? $r('app.media.t3_tab_settings_fill') : $r('app.media.t3_tab_settings');
  }
  return undefined;
}

function tabImageKind(iconType: string, iconName: string, screenKey: string, label: string): string {
  const name = iconName.toLowerCase();
  const key = screenKey.toLowerCase();
  const text = label.toLowerCase();
  if (name.includes('pull') || key.includes('pull') || text === 'prs' || text.includes('pull request')) {
    return 'pullRequests';
  }
  if (name.includes('issue') || key.includes('issue') || text === 'issues' || text.includes('issue')) {
    return 'issues';
  }
  if (iconType === 'image' && text.length > 0) {
    return text.includes('pr') ? 'pullRequests' : 'issues';
  }
  return '';
}

function resolveWorkspaceTabSymbol(iconName: string, selectedIconName: string, screenKey: string,
  label: string, selected: boolean): Resource {
  const raw = (selected && selectedIconName.length > 0 ? selectedIconName : iconName).toLowerCase();
  const key = screenKey.toLowerCase();
  const text = label.toLowerCase();
  if (raw.includes('bubble') || raw.includes('message') || key.includes('thread') || text === 'chats') {
    return selected ? $r('sys.symbol.message_fill') : $r('sys.symbol.message');
  }
  if (raw.includes('point.3') || raw.includes('workflow') || raw.includes('triangle') || key.includes('workflow') || text.includes('workflow')) {
    return $r('sys.symbol.arrow_triangle_merge');
  }
  if (raw.includes('chart') || raw.includes('bar') || key.includes('usage') || text.includes('usage')) {
    return $r('sys.symbol.histogram');
  }
  if (raw.includes('magnifyingglass') || key.includes('search') || text.includes('search')) {
    return $r('sys.symbol.magnifyingglass');
  }
  if (raw.includes('gear') || key.includes('setting') || text.includes('setting') || text.includes('设置')) {
    return $r('sys.symbol.gearshape');
  }
  return selected ? $r('sys.symbol.message_fill') : $r('sys.symbol.message');
}

class TabContentBinding {
  readonly id: TabIdentity;
  readonly content: Content;
  public label: string;
  public iconType: string;
  public iconName: string;
  public selectedIconName: string;
  public badge: string;
  constructor(id: TabIdentity, content: Content, label: string, iconType: string,
    iconName: string, selectedIconName: string, badge: string) {
    this.id = id;
    this.content = content;
    this.label = label;
    this.iconType = iconType;
    this.iconName = iconName;
    this.selectedIconName = selectedIconName;
    this.badge = badge;
  }
}

const WIDE_RAIL_PADDING_VP: number = 68;

class MeasuredTabViewport {
  readonly measuredWidth: number;
  readonly measuredHeight: number;
  readonly measureSequence: number;
  constructor(width: number, height: number, sequence: number) {
    this.measuredWidth = width;
    this.measuredHeight = height;
    this.measureSequence = sequence;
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
  private observedTabBoxes: Map<number, MeasuredTabViewport> = new Map();
  private tabMeasureSeq: number = 0;
  private rows: OriginalTabRow[] = [];
  @State private slots: TabContentBinding[] = [];
  @State private barHidden: boolean = false;
  @State private selectedKey: string = '';
  @State private activeVisualIndex: number = 0;
  @State private isDarkScheme: boolean = IosTheme.isDark;
  @State private tintArgb: number = 0;
  @State private hasTintArgb: boolean = false;
  @State private metaVersion: number = 0;
  @State private hostWidth: number = 0;
  @State private hostHeight: number = 0;
  @State private hostGlobalX: number = 0;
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
    this.observedTabBoxes.clear();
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
      const iconType = typeof d.rawProps.iconType === 'string' ? d.rawProps.iconType : 'sfSymbol';
      const iconName = typeof d.rawProps.iconResourceName === 'string' ? d.rawProps.iconResourceName : '';
      const selectedIconName = typeof d.rawProps.selectedIconResourceName === 'string' ? d.rawProps.selectedIconResourceName : '';
      const badge = typeof d.rawProps.badgeValue === 'string' ? d.rawProps.badgeValue : '';
      next.push(new TabContentBinding(new TabIdentity(row.tag, row.screenKey), content, label,
        iconType, iconName, selectedIconName, badge));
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
    this.isDarkScheme = raw.colorScheme === 'dark' ? true :
      raw.colorScheme === 'light' ? false : IosTheme.isDark;
    const parsedTint = parseColorValueArgb(raw.tabBarTintColor as Object | undefined);
    this.hasTintArgb = parsedTint !== undefined;
    this.tintArgb = parsedTint ?? 0;
    this.selectedKey = this.protocol.selectedScreenKey;
    if (this.slots.length === 0) {
      const chosen = presentationIndex(latestRows, this.protocol.selectedScreenKey, undefined);
      if (chosen < 0) return;
      this.initialIndex = chosen;
      this.activeVisualIndex = chosen;
      this.mountEpoch += 1;
      this.slots = next;
    } else {
      let metaChanged = false;
      for (let i = 0; i < this.slots.length; i++) {
        const cur = this.slots[i];
        const upd = next[i];
        if (cur.label !== upd.label || cur.iconType !== upd.iconType || cur.iconName !== upd.iconName ||
          cur.selectedIconName !== upd.selectedIconName || cur.badge !== upd.badge) {
          cur.label = upd.label;
          cur.iconType = upd.iconType;
          cur.iconName = upd.iconName;
          cur.selectedIconName = upd.selectedIconName;
          cur.badge = upd.badge;
          metaChanged = true;
        }
      }
      if (metaChanged) this.metaVersion += 1;
    }
    this.inputLocked = this.nativeFault;
    AppStorage.setOrCreate<boolean>('t3OriginalWideSplitActive', this.isExpandedWide());
    this.syncAllTabViewports();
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

  private isExpandedWide(): boolean {
    return (this.hostGlobalX + this.hostWidth) >= 720 && this.hostHeight >= 500;
  }

  private pushTabViewport(slot: TabContentBinding, rawW: number, rawH: number): void {
    if (!this.mounted || !this.screenIsLive(slot)) return;
    if (!Number.isFinite(rawW) || !Number.isFinite(rawH) || rawW <= 0 || rawH <= 0 || rawW > 32768 || rawH > 32768) {
      return;
    }
    const w = Math.round(rawW * 100) / 100;
    const h = Math.round(rawH * 100) / 100;
    const prev = this.observedTabBoxes.get(slot.id.tag);
    if (prev !== undefined && Math.abs(prev.measuredWidth - w) < 0.5 && Math.abs(prev.measuredHeight - h) < 0.5) {
      return;
    }
    this.tabMeasureSeq += 1;
    const next = new MeasuredTabViewport(w, h, this.tabMeasureSeq);
    this.observedTabBoxes.set(slot.id.tag, next);
    this.ctx.rnInstance.updateState(RNSTabsScreenIOS.NAME, slot.id.tag, next);
  }

  private observeTabBox(slot: TabContentBinding, area: Area): void {
    this.pushTabViewport(slot, Number(area.width), Number(area.height));
  }

  private syncAllTabViewports(): void {
    if (!this.mounted || this.hostWidth <= 0 || this.hostHeight <= 0 || this.slots.length === 0) return;
    const expanded = this.isExpandedWide();
    const contentW = Math.max(0, this.hostWidth - (expanded ? WIDE_RAIL_PADDING_VP : 0));
    const contentH = Math.max(0, this.hostHeight - (expanded ? 0 : originalBarHeight(this.barHidden)));
    if (contentW <= 0 || contentH <= 0) return;
    for (const slot of this.slots) {
      this.pushTabViewport(slot, contentW, contentH);
    }
  }

  private tabBarTap(index: number): void {
    if (this.inputLocked || !this.tabsReady || this.syncTimer !== -1 || index < 0 || index >= this.slots.length ||
      !this.screenIsLive(this.slots[index])) return;
    this.emitSelection(this.protocol.nativeTap(this.slots[index].id.screenKey, this.barHidden, this.rows));
    this.selectedKey = this.protocol.selectedScreenKey;
    // Apply measured selection separately from the native click callback,
    // after ArkUI's own click-driven index proposal has been intercepted.
    this.queueAlignment();
  }

  private floatingRailTap(index: number): void {
    if (this.inputLocked || !this.tabsReady || index < 0 || index >= this.slots.length ||
      !this.screenIsLive(this.slots[index])) return;
    // Widefold floating vertical rail is visible even when compact system barHidden is true.
    const decision = this.protocol.nativeTap(this.slots[index].id.screenKey, false, this.rows);
    this.emitSelection(decision);
    this.selectedKey = this.protocol.selectedScreenKey;
    if (this.authority.hasPending()) {
      this.authority.invalidate();
      if (this.ackTimer !== -1) {
        clearTimeout(this.ackTimer);
        this.ackTimer = -1;
      }
    }
    this.queueAlignment();
  }

  private admitArkUIIndex(index: number): boolean {
    if (this.inputLocked || index < 0 || index >= this.slots.length || !this.screenIsLive(this.slots[index])) return false;
    return this.authority.permits(this.mountEpoch, index, this.slots[index].id);
  }

  private tabsDidAppear(): void {
    this.tabsReady = true;
    this.visualIndex = this.initialIndex;
    this.activeVisualIndex = this.initialIndex;
    this.queueAlignment();
  }

  private tabsDidChange(index: number): void {
    if (!this.tabsReady || index < 0 || index >= this.slots.length) return;
    if (index === this.visualIndex && !this.authority.hasPending()) return;
    if (!this.authority.observe(this.mountEpoch, index, this.slots[index].id)) {
      this.authority.invalidate();
      if (this.ackTimer !== -1) {
        clearTimeout(this.ackTimer);
        this.ackTimer = -1;
      }
      this.visualIndex = index;
      this.activeVisualIndex = index;
      this.queueAlignment();
      return;
    }
    if (this.ackTimer !== -1) clearTimeout(this.ackTimer);
    this.ackTimer = -1;
    this.visualIndex = index;
    this.activeVisualIndex = index;
    if (index >= 0 && index < this.slots.length) {
      this.selectedKey = this.slots[index].id.screenKey;
    }
    // Physical onChange acknowledges the controlled shift only. It must
    // never produce a second user event or feed navigation state back to JS.
    this.queueAlignment();
  }

  private queueAlignment(): void {
    if (!this.tabsReady || this.inputLocked || this.alignTimer !== -1) return;
    this.alignTimer = setTimeout((): void => {
      this.alignTimer = -1;
      if (!this.mounted || !this.tabsReady || this.inputLocked || this.authority.hasPending()) return;
      const directWanted = this.rows.findIndex((row: OriginalTabRow): boolean =>
        row.screenKey === this.protocol.selectedScreenKey);
      const shown = this.committedVisible ?? (this.visualIndex >= 0 ? this.slots[this.visualIndex]?.id : undefined);
      const desired = directWanted >= 0 ? directWanted :
        presentationIndex(this.rows, this.protocol.selectedScreenKey, shown);
      if (desired < 0 || desired === this.visualIndex) return;
      if (!this.authority.begin(this.mountEpoch, desired, this.slots[desired].id)) return;
      this.ackTimer = setTimeout((): void => {
        this.ackTimer = -1;
        if (this.authority.hasPending()) {
          this.authority.invalidate();
          if (this.mounted && this.tabsReady && !this.nativeFault) this.queueAlignment();
        }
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

  private activeTabArgb(): number {
    return this.hasTintArgb ? this.tintArgb : 0xFF007AFF;
  }

  private itemArgb(selected: boolean): number {
    if (selected) {
      return this.activeTabArgb();
    }
    return this.isDarkScheme ? 0xFFA1A1AA : 0xFF6E6E73;
  }

  @Builder
  private tabBarItem(slot: TabContentBinding): void {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (tabVectorResource(slot.iconType, slot.iconName, slot.selectedIconName, slot.id.screenKey,
          slot.label, this.selectedKey === slot.id.screenKey) !== undefined) {
          Image(tabVectorResource(slot.iconType, slot.iconName, slot.selectedIconName, slot.id.screenKey,
            slot.label, this.selectedKey === slot.id.screenKey) as Resource)
            .width(22).height(22).objectFit(ImageFit.Contain)
            .fillColor(argbToHex(this.itemArgb(this.selectedKey === slot.id.screenKey)))
        } else if (tabImageKind(slot.iconType, slot.iconName, slot.id.screenKey, slot.label) === 'issues') {
          Image($r('app.media.t3_sidebar_dock_issue'))
            .width(22).height(22).objectFit(ImageFit.Contain)
            .colorFilter(new ColorFilter(templatePngTint(this.itemArgb(this.selectedKey === slot.id.screenKey))))
        } else {
          SymbolGlyph(resolveWorkspaceTabSymbol(slot.iconName, slot.selectedIconName, slot.id.screenKey,
            slot.label, this.selectedKey === slot.id.screenKey))
            .fontSize(22)
            .fontColor([argbToHex(this.itemArgb(this.selectedKey === slot.id.screenKey))])
        }
        if (this.metaVersion >= 0 && slot.badge.length > 0) {
          Text(slot.badge)
            .fontSize(9).fontWeight(FontWeight.Bold).fontColor('#FFFFFFFF')
            .backgroundColor('#FFFF3B30')
            .borderRadius(7)
            .padding({ left: 4, right: 4, top: 1, bottom: 1 })
            .offset({ x: 8, y: -3 })
        }
      }
      if (slot.label.length > 0) {
        Text(slot.label)
          .fontSize(10)
          .fontWeight(this.selectedKey === slot.id.screenKey ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(argbToHex(this.itemArgb(this.selectedKey === slot.id.screenKey)))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
    }
    .width('90%')
    .height('84%')
    .borderRadius(16)
    .backgroundColor(this.selectedKey === slot.id.screenKey ? (this.isDarkScheme ? '#20FFFFFF' : '#12000000') : Color.Transparent)
    .animation({ duration: 200, curve: Curve.EaseOut })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 4, bottom: 4 })
  }

  private isSlotVisuallyActive(slot: TabContentBinding): boolean {
    if (this.activeVisualIndex >= 0 && this.activeVisualIndex < this.slots.length) {
      return this.slots[this.activeVisualIndex].id.screenKey === slot.id.screenKey;
    }
    return this.selectedKey === slot.id.screenKey;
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
        .alignItems(HorizontalAlign.Start)
        .clip(true)
        .enabled(this.isSlotVisuallyActive(slot))
        .hitTestBehavior(this.isSlotVisuallyActive(slot) ? HitTestMode.Default : HitTestMode.None)
        .accessibilityLevel(this.isSlotVisuallyActive(slot) ? 'auto' : 'no-hide-descendants')
        .zIndex(this.isSlotVisuallyActive(slot) ? 1 : 0)
        .onAreaChange((_old: Area, area: Area): void => {
          this.observeTabBox(slot, area);
        })
        .onVisibleAreaChange([0.0, 1.0], (visible: boolean, ratio: number): void => {
          this.onTabVisibleArea(slot, visible, ratio);
        })
    }
      .tabBar(this.tabBarItem(slot))
      .onWillShow((): void => { this.onWillShowTab(slot); })
      .onWillHide((): void => { this.onWillHideTab(slot); })
  }

  private railBg(): string {
    return this.isDarkScheme ? '#80222428' : '#8CFFFFFF';
  }

  private railBorder(): string {
    return this.isDarkScheme ? '#30FFFFFF' : '#B8FFFFFF';
  }

  private railShadow(): string {
    return this.isDarkScheme ? '#48000000' : '#1C000000';
  }

  private railItemArgb(selected: boolean): number {
    if (selected) {
      return this.activeTabArgb();
    }
    return this.isDarkScheme ? 0xFFA1A1AA : 0xFF6E6E73;
  }

  @Builder
  private floatingVerticalRail(): void {
    Column({ space: 6 }) {
      ForEach(this.slots, (slot: TabContentBinding, idx: number): void => {
        Button({ type: ButtonType.Circle, stateEffect: true }) {
          Stack({ alignContent: Alignment.TopEnd }) {
            if (tabVectorResource(slot.iconType, slot.iconName, slot.selectedIconName, slot.id.screenKey,
              slot.label, this.selectedKey === slot.id.screenKey) !== undefined) {
              Image(tabVectorResource(slot.iconType, slot.iconName, slot.selectedIconName, slot.id.screenKey,
                slot.label, this.selectedKey === slot.id.screenKey) as Resource)
                .width(21).height(21).objectFit(ImageFit.Contain)
                .fillColor(argbToHex(this.railItemArgb(this.selectedKey === slot.id.screenKey)))
            } else if (tabImageKind(slot.iconType, slot.iconName, slot.id.screenKey, slot.label) === 'issues') {
              Image($r('app.media.t3_sidebar_dock_issue'))
                .width(21).height(21).objectFit(ImageFit.Contain)
                .colorFilter(new ColorFilter(templatePngTint(this.railItemArgb(this.selectedKey === slot.id.screenKey))))
            } else {
              SymbolGlyph(resolveWorkspaceTabSymbol(slot.iconName, slot.selectedIconName, slot.id.screenKey,
                slot.label, this.selectedKey === slot.id.screenKey))
                .fontSize(21)
                .fontColor([argbToHex(this.railItemArgb(this.selectedKey === slot.id.screenKey))])
            }
            if (this.metaVersion >= 0 && slot.badge.length > 0) {
              Text(slot.badge)
                .fontSize(9).fontWeight(FontWeight.Bold).fontColor('#FFFFFFFF')
                .backgroundColor('#FFFF3B30')
                .borderRadius(7)
                .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                .offset({ x: 6, y: -4 })
            }
          }
        }
        .width(44).height(44)
        .backgroundColor(this.selectedKey === slot.id.screenKey
          ? argbWithAlpha(this.activeTabArgb(), this.isDarkScheme ? 0x33 : 0x22)
          : Color.Transparent)
        .animation({ duration: 180, curve: Curve.EaseOut })
        .accessibilityText(slot.label.length > 0 ? slot.label : slot.id.screenKey)
        .onClick((): void => { this.floatingRailTap(idx); })
      }, (slot: TabContentBinding): string => 'rail:' + slot.id.tag.toString() + ':' + slot.id.screenKey)
    }
    .padding({ top: 7, bottom: 7, left: 5, right: 5 })
    .borderRadius(28)
    .backgroundColor(this.railBg())
    .backgroundBlurStyle(BlurStyle.Thin)
    .border({ width: 1, color: this.railBorder() })
    .shadow({ radius: 18, color: this.railShadow(), offsetX: 0, offsetY: 6 })
    .margin({ right: 12 })
    .zIndex(20)
    .hitTestBehavior(HitTestMode.Default)
  }

  build() {
    Stack({ alignContent: Alignment.End }) {
      if (this.slots.length > 0) {
        Tabs({ barPosition: BarPosition.End, index: this.initialIndex, controller: this.controller }) {
          ForEach(this.slots, (slot: TabContentBinding): void => { this.realTab(slot); },
            (slot: TabContentBinding): string => slot.id.tag.toString() + ':' + slot.id.screenKey)
        }
          // The property applies to the genuine ArkUI TabBar, not TabContent.
          .barHeight(this.isExpandedWide() ? 0 : originalBarHeight(this.barHidden))
          .barBackgroundColor(this.isDarkScheme ? '#CC1C1C1E' : '#CCF8F8FA')
          .barBackgroundBlurStyle(BlurStyle.Thin)
          .divider({ strokeWidth: 0.5, color: this.isDarkScheme ? '#26FFFFFF' : '#1A000000' })
          .scrollable(false)
          .animationDuration(200)
          .onAppear((): void => { this.tabsDidAppear(); })
          .onTabBarClick((index: number): void => { this.tabBarTap(index); })
          .onContentWillChange((_current: number, next: number): boolean => { return this.admitArkUIIndex(next); })
          .onChange((index: number): void => { this.tabsDidChange(index); })
          .width('100%')
          .height('100%')
          .padding({ right: this.isExpandedWide() ? WIDE_RAIL_PADDING_VP : 0 })
        if (this.isExpandedWide()) {
          this.floatingVerticalRail()
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.isDarkScheme ? '#FF0B0B0D' : '#FFF8F7F9')
    .onAreaChange((_old: Area, area: Area): void => {
      const rawW = Number(area.width);
      const rawH = Number(area.height);
      const rawGx = Number(area.globalPosition.x ?? 0);
      const w = Number.isFinite(rawW) ? Math.round(rawW) : 0;
      const h = Number.isFinite(rawH) ? Math.round(rawH) : 0;
      const safeGx = Number.isFinite(rawGx) ? Math.round(rawGx) : 0;
      if (Number.isFinite(w) && Number.isFinite(h) &&
        (w !== this.hostWidth || h !== this.hostHeight || safeGx !== this.hostGlobalX)) {
        this.hostWidth = w;
        this.hostHeight = h;
        this.hostGlobalX = safeGx;
        AppStorage.setOrCreate<boolean>('t3OriginalWideSplitActive', this.isExpandedWide());
        this.syncAllTabViewports();
      }
    })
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
