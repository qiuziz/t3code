import { ComponentBuilderContext, Descriptor, RNOHPackage, RNComponentContext, RNViewBase } from '@rnoh/react-native-openharmony';
import { Content } from '@ohos.arkui.node';
import { RNSStackScreen } from '../originalCompactStack/generated/components/RNSStackScreen';
import { RNSStackHeaderConfigIOS } from './generated/components/RNSStackHeaderConfigIOS';
import { RNSStackHeaderItemIOS } from './generated/components/RNSStackHeaderItemIOS';
import { RNSStackHeaderItemSpacerIOS } from './generated/components/RNSStackHeaderItemSpacerIOS';
import { CONTROL_VP, TOP_ROW_VP, HeaderPlan, HeaderRowInput, classifiesHeaderRow,
  headerBackAvailable, headerPressAllowed, layoutHeaderRow } from './WorkspaceHeaderPolicy';
import { resolveSfSymbolResource } from '../originalRuntime/OriginalSymbolMap';

type EventDrop = () => void;
type CurrentCheck = () => boolean;
type DepthLookup = () => number;
type ReserveHeight = (height: number) => void;

class StandardChrome {
  public backgroundColor?: number;
  public titleFontColor?: number;
  public titleFontSize?: number;
  public titleFontFamily?: string;
  public titleFontWeight?: string;
  public subtitleFontColor?: number;
  public subtitleFontSize?: number;
}
interface HeaderIconProp {
  name?: string;
}

function extractIconName(icon: Object | undefined): string {
  if (icon === undefined || icon === null) return '';
  const prop = icon as HeaderIconProp;
  return typeof prop.name === 'string' ? prop.name : '';
}

function headerButtonSvg(iconName: string, title: string): Resource | undefined {
  const key = iconName.trim().toLowerCase();
  if (key.length > 0) {
    if (key.includes('arrow.triangle') || key.includes('arrow.branch') || key.includes('point.3') || key.includes('point.topleft') || key.includes('git') || key.includes('branch') || key.includes('merge')) return $r('app.media.t3_nav_git');
    if (key.includes('terminal')) return $r('app.media.t3_nav_terminal');
    if (key.includes('folder')) return $r('app.media.t3_nav_folder');
    if (key.includes('line.3.horizontal.decrease')) return $r('app.media.t3_nav_filter');
    if (key.includes('ellipsis')) return $r('app.media.t3_nav_ellipsis');
    if (key.includes('sidebar.left') || key.includes('sidebar.leading')) return $r('app.media.t3_sidebar_left');
    // An explicit SF Symbol name that has no SVG mapping must return undefined so callers fall
    // back to the symbol map instead of matching the accessibilityLabel heuristics
    // (e.g. "Review changes").
    return undefined;
  }
  const lowerTitle = title.trim().toLowerCase();
  if (lowerTitle === 'terminal' || lowerTitle === 'open terminal') return $r('app.media.t3_nav_terminal');
  if (lowerTitle === 'files' || lowerTitle === 'open files' || lowerTitle === 'close files') return $r('app.media.t3_nav_folder');
  if (lowerTitle.includes('filter')) return $r('app.media.t3_nav_filter');
  if (lowerTitle === 'more' || lowerTitle === 'more actions') return $r('app.media.t3_nav_ellipsis');
  if (lowerTitle.includes('git') || lowerTitle.includes('branch') || lowerTitle.includes('review') || lowerTitle.includes('diff') || lowerTitle.includes('change')) return $r('app.media.t3_nav_git');
  return undefined;
}

function headerButtonSymbol(iconName: string, title: string): Resource | undefined {
  const trimmed = iconName.trim();
  const key = trimmed.toLowerCase();
  // Always honor explicit SF Symbol iconName before any accessibilityLabel heuristics,
  // so labels like "Filter settings" or "New task" never override explicit filter/plus icons.
  if (key.length > 0) {
    if (key.includes('gear')) return $r('sys.symbol.gearshape');
    if (key.includes('square.and.pencil')) return $r('sys.symbol.square_and_pencil');
    if (key === 'plus' || key.includes('plus')) return $r('sys.symbol.plus');
    if (key.includes('magnifyingglass')) return $r('sys.symbol.magnifyingglass');
    if (key.includes('arrow.up.left.and.arrow.down.right')) return $r('sys.symbol.arrow_up_left_and_arrow_down_right');
    if (key.includes('arrow.down.right.and.arrow.up.left')) return $r('sys.symbol.arrow_down_right_and_arrow_up_left');
    if (key.includes('sidebar.right')) return $r('sys.symbol.close_sidebar');
    if (key.includes('sidebar.left') || key.includes('sidebar.leading')) return $r('sys.symbol.open_sidebar');
    if (key.includes('ellipsis')) return $r('sys.symbol.dot_grid_2x1');
    if (key.includes('xmark')) return $r('sys.symbol.xmark');
    if (key.includes('arrow.clockwise')) return $r('sys.symbol.arrow_clockwise');
    if (key.includes('checkmark')) return $r('sys.symbol.checkmark');
    if (key.includes('arrow.triangle.branch') || key.includes('arrow.branch') || key.includes('point.3')) return $r('sys.symbol.arrow_triangle_merge');
    if (key.includes('terminal')) return $r('sys.symbol.chevron_right');
    if (key.includes('line.3.horizontal.decrease')) return $r('sys.symbol.line_3_horizontal');
    if (key.includes('slider.horizontal')) return $r('sys.symbol.slider_horizontal_2');
    if (key.includes('line.3.horizontal')) return $r('sys.symbol.line_3_horizontal');
    if (key.includes('keyboard') || key.includes('chevron.down')) return $r('sys.symbol.chevron_down');
    if (key.includes('chevron.left')) return $r('sys.symbol.chevron_left');
    if (key.includes('chevron.right')) return $r('sys.symbol.chevron_right');
    if (key.includes('square.and.arrow.up')) return $r('sys.symbol.share');
    if (key.includes('pin')) return $r('sys.symbol.pin');
    if (key.includes('archive')) return $r('sys.symbol.archivebox');
    if (key.includes('bell')) return $r('sys.symbol.bell');
    if (key.includes('link')) return $r('sys.symbol.link');
    if (key.includes('doc.on.doc')) return $r('sys.symbol.doc_filled_on_doc');
    if (key.includes('folder')) return $r('sys.symbol.folder');
    if (key.includes('clock')) return $r('sys.symbol.clock');
    if (key.includes('info')) return $r('sys.symbol.info_circle');
    if (key.includes('trash')) return $r('sys.symbol.trash');
    if (key.includes('star')) return $r('sys.symbol.star');
    if (key.includes('eye')) return $r('sys.symbol.eye');
    // SF Symbol safari/compass = compass; sys.symbol.discover is a planet glyph (Legal header).
    if (key.includes('safari') || key.includes('compass')) return $r('sys.symbol.compass_circle');
    if (key.includes('doc')) return $r('sys.symbol.doc_text');
    return resolveSfSymbolResource(trimmed);
  }
  const label = title.toLowerCase();
  if (label.includes('filter')) return $r('sys.symbol.line_3_horizontal');
  if (label.includes('setting') || label.includes('设置')) return $r('sys.symbol.gearshape');
  if (label.includes('new task') || label.includes('new thread') || label.includes('new chat') || label.includes('compose')) return $r('sys.symbol.square_and_pencil');
  if (label.includes('add')) return $r('sys.symbol.plus');
  if (label.includes('search') || label.includes('搜索')) return $r('sys.symbol.magnifyingglass');
  if (label.includes('maximize')) return $r('sys.symbol.arrow_up_left_and_arrow_down_right');
  if (label.includes('minimize')) return $r('sys.symbol.arrow_down_right_and_arrow_up_left');
  if (label.includes('close sidebar') || label.includes('hide sidebar')) return $r('sys.symbol.close_sidebar');
  if (label.includes('sidebar') || label.includes('侧边') || label.includes('inspector')) return $r('sys.symbol.open_sidebar');
  if (label.includes('more')) return $r('sys.symbol.dot_grid_2x1');
  if (label.includes('close') || label.includes('关闭')) return $r('sys.symbol.xmark');
  if (label.includes('refresh')) return $r('sys.symbol.arrow_clockwise');
  if (label.includes('done')) return $r('sys.symbol.checkmark');
  if (label.includes('git') || label.includes('branch')) return $r('sys.symbol.arrow_triangle_merge');
  if (label.includes('terminal')) return $r('sys.symbol.chevron_right');
  if (label.includes('back')) return $r('sys.symbol.chevron_left');
  if (label.includes('share')) return $r('sys.symbol.share');
  if (label.includes('copy')) return $r('sys.symbol.doc_filled_on_doc');
  if (label.includes('delete')) return $r('sys.symbol.trash');
  if (label.includes('file')) return $r('sys.symbol.doc_text');
  return undefined;
}

function estimateTextButtonWidth(title: string): number {
  let units = 0;
  for (let i = 0; i < title.length; i++) {
    units += title.charCodeAt(i) > 0x7f ? 1.85 : 1.0;
  }
  return Math.min(180, Math.max(CONTROL_VP, Math.ceil(units * 9 + 32)));
}

interface RawHeaderMenuNode {
  id?: string;
  type?: string;
  title?: string;
  subtitle?: string;
  icon?: Object;
  disabled?: boolean;
  destructive?: boolean;
  state?: string;
  children?: RawHeaderMenuNode[];
}

const HEADER_MENU_WIDTH_VP: number = 268;
const STACKED_SEARCH_ROW_VP: number = 44;

class HeaderMenuEntry {
  public readonly id: string;
  public readonly title: string;
  public readonly subtitle: string;
  public readonly iconName: string;
  public readonly disabled: boolean;
  public readonly destructive: boolean;
  public readonly checked: boolean;
  constructor(
    id: string,
    title: string,
    subtitle: string,
    iconName: string,
    disabled: boolean,
    destructive: boolean,
    checked: boolean,
  ) {
    this.id = id;
    this.title = title;
    this.subtitle = subtitle;
    this.iconName = iconName;
    this.disabled = disabled;
    this.destructive = destructive;
    this.checked = checked;
  }
}

function collectHeaderMenuEntries(node: RawHeaderMenuNode | undefined, out: HeaderMenuEntry[], depth: number): void {
  if (node === undefined || node === null || depth > 4) return;
  const children = node.children;
  if (!Array.isArray(children)) return;
  for (let i = 0; i < children.length; i++) {
    const child = children[i];
    if (child === undefined || child === null) continue;
    if (child.type === 'menu' && Array.isArray(child.children)) {
      collectHeaderMenuEntries(child, out, depth + 1);
      continue;
    }
    const id = typeof child.id === 'string' ? child.id : '';
    const title = typeof child.title === 'string' ? child.title.trim() : '';
    if (id.length === 0 || title.length === 0) continue;
    const subtitle = typeof child.subtitle === 'string' ? child.subtitle.trim() : '';
    const iconName = extractIconName(child.icon);
    out.push(new HeaderMenuEntry(
      id,
      title,
      subtitle,
      iconName,
      child.disabled === true,
      child.destructive === true,
      child.state === 'on'
    ));
  }
}

function extractHeaderMenuEntries(rawMenu: Object | undefined): HeaderMenuEntry[] {
  if (rawMenu === undefined || rawMenu === null) return [];
  const entries: HeaderMenuEntry[] = [];
  collectHeaderMenuEntries(rawMenu as RawHeaderMenuNode, entries, 0);
  return entries;
}

class HeaderSlot {
  public tag: number;
  public mode: string;
  public title: string;
  public width: number;
  public disabled: boolean;
  public height: number;
  public iconName: string;
  public originX: number;
  public searches: boolean;
  public menuEntries: HeaderMenuEntry[];
  public content?: Content;
  constructor(row: HeaderRowInput, mode: string, width: number, content?: Content, iconName: string = '', originX: number = 0, menuEntries: HeaderMenuEntry[] = []) {
    this.tag = row.tag;
    this.mode = mode;
    this.title = row.title;
    this.width = width;
    this.disabled = row.disabled;
    this.height = row.actualHeight;
    this.iconName = iconName;
    this.originX = originX;
    this.searches = row.searches;
    this.menuEntries = menuEntries;
    this.content = content;
  }
}
class HeaderShape {
  public configTag: number = 0;
  public visible: boolean = false;
  public transparent: boolean = false;
  public showBack: boolean = false;

  public hasDeclaredCustomTitle: boolean = false;
  public hasDeclaredCustomSubtitle: boolean = false;
  public backLabel: string = 'Back';
  public tint: string = '#FF171717';
  public title: string = '';
  public subtitle: string = '';
  public titleSize: number = 17;
  public titleFamily: string = '';
  public fontWeight: FontWeight = FontWeight.Bold;
  public subtitleSize: number = 12;
  public titleColor: string = '#FF171717';
  public subtitleColor: string = '#FF6E6E73';
  public background: string = '#00000000';
  public leading: HeaderSlot[] = [];
  public trailing: HeaderSlot[] = [];
  public customTitle?: HeaderSlot;
  public customSubtitle?: HeaderSlot;
  public searchBarTag: number = 0;
  public searchPlaceholder: string = 'Search';
  public searchCancelText: string = 'Cancel';
  public searchAutoFocus: boolean = false;
  public searchPersistent: boolean = false;
  public searchPlacement: string = '';
}
class EmptyHeaderEvent {}
interface SearchTextEventPayload {
  text: string;
}
interface SearchBarRawProps {
  placeholder?: string;
  cancelButtonText?: string;
  autoFocus?: boolean;
  placement?: string;
  allowToolbarIntegration?: boolean;
}

function bounded(value: number | undefined): number {
  return value !== undefined && Number.isFinite(value) && value > 0 && value <= 32768 ? value : 0;
}
function fontSize(value: number | undefined, fallback: number): number {
  return value !== undefined && Number.isFinite(value) && value > 0 && value <= 72 ? value : fallback;
}
function rgba(color: number | undefined, fallback: string): string {
  return color === undefined || !Number.isFinite(color) ? fallback : '#' + (color >>> 0).toString(16).padStart(8, '0');
}

function itemInput(item: RNSStackHeaderItemIOS.Descriptor): HeaderRowInput {
  const p = item.rawProps;
  return {
    tag: item.tag, owner: item.parentTag ?? 0, component: item.type, placement: p.placement ?? 'trailing',
    title: p.title ?? '', hasReactChild: item.childrenTags.length !== 0,
    actualWidth: bounded(item.layoutMetrics.frame.size.width), actualHeight: bounded(item.layoutMetrics.frame.size.height),
    reactsToPress: p.respondsToOnPress === true, disabled: p.disabled === true,
    hasIcon: extractIconName(p.icon as Object | undefined).length > 0,
    hasMenu: p.menu != null || p.menuRepresentation != null, searches: p.searchBarPlacement === true,
    spacerSizing: '', spacerWidth: 0,
  };
}
function spacerInput(item: RNSStackHeaderItemSpacerIOS.Descriptor): HeaderRowInput {
  const p = item.rawProps;
  return {
    tag: item.tag, owner: item.parentTag ?? 0, component: item.type, placement: p.placement ?? 'trailing',
    title: '', hasReactChild: false, actualWidth: 0, actualHeight: 0,
    reactsToPress: false, disabled: false, hasIcon: false, hasMenu: false, searches: false,
    spacerSizing: p.sizing ?? 'flexible', spacerWidth: typeof p.width === 'number' ? p.width : -1,
  };
}

@Component
export struct OriginalV5NativeHeader {
  public ctx!: RNComponentContext;
  public owner: number = 0;
  public screenTag: number = 0;
  public screenKey: string = '';
  public isCurrent!: CurrentCheck;
  public nativeDepth!: DepthLookup;
  public requestBack!: () => void;
  public reserveBodyTop!: ReserveHeight;
  public registerBackDismiss?: (handler: () => boolean) => void = undefined;
  @StorageProp('t3SafeAreaTopVp') private topSafeAreaVp: number = 0;
  @StorageProp('t3OriginalWideSplitActive') @Watch('onWideSplitChange') private wideSplitActive: boolean = false;
  @State private header: HeaderShape = new HeaderShape();
  @State private layout: HeaderPlan = { left: 0, middle: 0, right: 0, margin: 0, back: 0 };
  @State private searchActive: boolean = false;
  @State private searchQuery: string = '';
  @State private headerGlobalX: number = 0;
  private searchCmdTag: number = 0;
  private unregisterSearchCmd?: () => void;
  private localWidth: number = 0;
  private nativeHeight: number = 0;
  private lastReportedHeight: number = 0;
  private subscriptions: Map<number, EventDrop> = new Map();
  private timer: number = -1;
  private mounted: boolean = false;
  private retry: boolean = false;

  aboutToAppear(): void {
    this.mounted = true;
    if (this.registerBackDismiss !== undefined) {
      this.registerBackDismiss((): boolean => {
        if (!this.mounted || !this.searchActive) return false;
        this.closeSearch(true);
        return true;
      });
    }
    this.watch(this.screenTag);
    this.schedule(true);
  }

  aboutToDisappear(): void {
    this.mounted = false;
    if (this.timer !== -1) clearTimeout(this.timer);
    this.timer = -1;
    for (const off of this.subscriptions.values()) off();
    this.subscriptions.clear();
    if (this.unregisterSearchCmd !== undefined) {
      this.unregisterSearchCmd();
      this.unregisterSearchCmd = undefined;
    }
    this.searchCmdTag = 0;
  }

  private onWideSplitChange(): void {
    this.schedule(true);
  }

  private schedule(keepRetry: boolean): void {
    if (keepRetry) this.retry = true;
    if (!this.mounted || this.timer !== -1) return;
    this.timer = setTimeout((): void => {
      this.timer = -1;
      if (this.mounted) this.readHeader();
    }, 0);
  }

  private watch(tag: number): void {
    if (!this.subscriptions.has(tag)) this.subscriptions.set(tag,
      this.ctx.descriptorRegistry.subscribeToDescriptorChanges(tag, (_: Descriptor): void => { this.schedule(true); }));
  }

  private screen(): RNSStackScreen.Descriptor | undefined {
    const reg = this.ctx.descriptorRegistry;
    if ((reg.getDescriptor(this.screenTag) === undefined)) return undefined;
    const screen = reg.getDescriptor<RNSStackScreen.Descriptor>(this.screenTag);
    return screen.type === RNSStackScreen.NAME && screen.parentTag === this.owner &&
      screen.rawProps.screenKey === this.screenKey ? screen : undefined;
  }

  private config(screen: RNSStackScreen.Descriptor): RNSStackHeaderConfigIOS.Descriptor | undefined {
    const reg = this.ctx.descriptorRegistry;
    const tags = screen.childrenTags.filter((tag: number): boolean => (reg.getDescriptor(tag) !== undefined) &&
      reg.getDescriptor(tag)?.type === RNSStackHeaderConfigIOS.NAME);
    if (tags.length !== 1) return undefined;
    const header = reg.getDescriptor<RNSStackHeaderConfigIOS.Descriptor>(tags[0]);
    return header.parentTag === this.screenTag && header.type === RNSStackHeaderConfigIOS.NAME ? header : undefined;
  }

  private projectConfig(config: RNSStackHeaderConfigIOS.Descriptor): HeaderShape {
    const p = config.rawProps;
    const chrome = p.standardAppearance as StandardChrome | undefined;
    const shape = new HeaderShape();
    shape.configTag = config.tag;
    shape.visible = p.hidden !== true;
    shape.transparent = p.transparent === true;
    // The foreground/depth requirement is checked again for every Back press.
    // The layout needs depth even when a destination has just been covered.
    shape.showBack = headerBackAvailable(!shape.visible, p.backButtonHidden === true, this.nativeDepth(), true);
    shape.title = p.title ?? '';
    shape.subtitle = p.subtitle ?? '';
    shape.backLabel = p.backButtonTitle ?? 'Back';
    shape.tint = rgba(p.tintColor, shape.tint);
    shape.background = shape.transparent ? '#00000000' : rgba(chrome?.backgroundColor, shape.background);
    shape.titleColor = rgba(chrome?.titleFontColor, shape.titleColor);
    shape.subtitleColor = rgba(chrome?.subtitleFontColor, shape.subtitleColor);
    shape.titleSize = fontSize(chrome?.titleFontSize, shape.titleSize);
    shape.subtitleSize = fontSize(chrome?.subtitleFontSize, shape.subtitleSize);
    shape.titleFamily = chrome?.titleFontFamily ?? '';
    switch (chrome?.titleFontWeight) {
      case 'normal': case '400': shape.fontWeight = FontWeight.Normal; break;
      case 'bold': case '600': case '700': case '800': case '900': shape.fontWeight = FontWeight.Bold; break;
      default: shape.fontWeight = FontWeight.Bold;
    }
    return shape;
  }

  private keepsOnlyOwnedPreviousSlots(config: RNSStackHeaderConfigIOS.Descriptor): boolean {
    if (this.header.configTag !== config.tag || this.header.visible !== (config.rawProps.hidden !== true)) return false;
    const reg = this.ctx.descriptorRegistry;
    const prior = this.header.leading.concat(this.header.trailing);
    if (this.header.customTitle !== undefined) prior.push(this.header.customTitle);
    if (this.header.customSubtitle !== undefined) prior.push(this.header.customSubtitle);
    return prior.every((slot: HeaderSlot): boolean => config.childrenTags.indexOf(slot.tag) >= 0 &&
      (reg.getDescriptor(slot.tag) !== undefined) && reg.getDescriptor(slot.tag)?.parentTag === config.tag &&
      (slot.mode !== 'react' || this.ctx.getContentForTag(slot.tag) === slot.content));
  }

  private readHeader(): void {
    const reg = this.ctx.descriptorRegistry;
    const screen = this.screen();
    const config = screen === undefined ? undefined : this.config(screen);
    const used: Set<number> = new Set([this.screenTag]);
    const seen: Set<number> = new Set();
    let pending: boolean = false;
    const shape = config === undefined ? new HeaderShape() : this.projectConfig(config);
    if (config !== undefined) {
      this.watch(config.tag);
      used.add(config.tag);
      for (const tag of config.childrenTags) {
        if (seen.has(tag) || tag === this.owner || tag === this.screenTag || tag === config.tag) continue;
        seen.add(tag);
        this.watch(tag);
        used.add(tag);
        if ((reg.getDescriptor(tag) === undefined)) { pending = true; continue; }
        const child = reg.getDescriptor(tag);
        let input: HeaderRowInput;
        if (child.type === RNSStackHeaderItemIOS.NAME) {
          input = itemInput(reg.getDescriptor<RNSStackHeaderItemIOS.Descriptor>(tag));
        } else if (child.type === RNSStackHeaderItemSpacerIOS.NAME) {
          input = spacerInput(reg.getDescriptor<RNSStackHeaderItemSpacerIOS.Descriptor>(tag));
        } else if (child.type === 'RNSSearchBar') {
          shape.searchBarTag = tag;
          const sp = child.rawProps as SearchBarRawProps;
          if (typeof sp.placeholder === 'string' && sp.placeholder.length > 0) {
            shape.searchPlaceholder = sp.placeholder;
          }
          if (typeof sp.cancelButtonText === 'string' && sp.cancelButtonText.length > 0) {
            shape.searchCancelText = sp.cancelButtonText;
          }
          shape.searchAutoFocus = sp.autoFocus === true;
          shape.searchPlacement = typeof sp.placement === 'string' ? sp.placement : '';
          shape.searchPersistent = sp.placement === 'stacked' ||
            (sp.placement === 'integrated' && sp.allowToolbarIntegration === true);
          continue;
        } else {
          continue; // Unknown native child does not become a fake control.
        }
        if (input.owner === config.tag && input.hasReactChild) {
          if (input.placement === 'title') shape.hasDeclaredCustomTitle = true;
          if (input.placement === 'subtitle') shape.hasDeclaredCustomSubtitle = true;
        }
        const mode = classifiesHeaderRow(config.tag, input);
        if (mode === 'pending') { pending = true; continue; }
        if (mode === 'foreign' || mode === 'not-supported') continue;
        let content: Content | undefined;
        if (mode === 'react') {
          content = this.ctx.getContentForTag(tag);
          if (content === undefined) { pending = true; continue; }
        }
        let iconName = '';
        let originX = 0;
        let menuEntries: HeaderMenuEntry[] = [];
        if (child.type === RNSStackHeaderItemIOS.NAME) {
          const itemDesc = reg.getDescriptor<RNSStackHeaderItemIOS.Descriptor>(tag);
          iconName = extractIconName(itemDesc.rawProps.icon as Object | undefined);
          if (iconName.length === 0 && input.searches) iconName = 'magnifyingglass';
          const ox = itemDesc.layoutMetrics.frame.origin.x;
          if (Number.isFinite(ox)) originX = ox;
          if (mode === 'menu') {
            menuEntries = extractHeaderMenuEntries(itemDesc.rawProps.menu as Object | undefined);
          }
        }
        const isTextOnlyButton = (mode === 'button' || mode === 'menu') && headerButtonSymbol(iconName, input.title) === undefined;
        const width = mode === 'react' ? input.actualWidth :
          (mode === 'fixed' ? Math.min(128, input.spacerWidth) :
            (mode === 'flexible' ? 0 :
              (isTextOnlyButton ? estimateTextButtonWidth(input.title) : CONTROL_VP)));
        const slot = new HeaderSlot(input, mode, width, content, iconName, originX, menuEntries);
        switch (input.placement) {
          case 'leading': shape.leading.push(slot); break;
          case 'trailing': shape.trailing.push(slot); break;
          case 'title': if (shape.customTitle === undefined) shape.customTitle = slot; break;
          case 'subtitle': if (shape.customSubtitle === undefined) shape.customSubtitle = slot; break;
        }
      }
      // UIKit rightBarButtonItems places index 0 at the trailing (rightmost) edge and subsequent
      // items to its left (e.g. [Folder, Git, Terminal] renders left-to-right as [Terminal | Git | Folder]).
      if (shape.trailing.length > 1) {
        shape.trailing.reverse();
      }
      // Deduplicate compose buttons when both leading/trailing or multiple trailing items declare square.and.pencil.
      const isComposeSlot = (s: HeaderSlot): boolean => {
        if (s.mode !== 'button') return false;
        const k = s.iconName.toLowerCase();
        const t = s.title.toLowerCase();
        return k.includes('square.and.pencil') || t.includes('new task') || t.includes('new thread') || t.includes('new chat') || t.includes('compose');
      };
      // Compact home (no Liquid Glass) declares compose as a leading item while Search stays
      // trailing, so compose lands top-left and the magnifier top-right. iOS keeps both on the
      // trailing edge, compose before Search. Only when not in wide split, where the detail
      // column owns its own leading compose.
      if (!this.wideSplitActive && !shape.trailing.some((s: HeaderSlot): boolean => isComposeSlot(s)) &&
        shape.leading.some((s: HeaderSlot): boolean => isComposeSlot(s)) &&
        shape.trailing.some((s: HeaderSlot): boolean => s.iconName.toLowerCase().includes('magnifyingglass') || s.searches)) {
        const moved = shape.leading.filter((s: HeaderSlot): boolean => isComposeSlot(s));
        shape.leading = shape.leading.filter((s: HeaderSlot): boolean => !isComposeSlot(s));
        shape.trailing = moved.concat(shape.trailing);
      }
      const trailingHasCompose = shape.trailing.some((s: HeaderSlot): boolean => isComposeSlot(s));
      if (trailingHasCompose) {
        shape.leading = shape.leading.filter((s: HeaderSlot): boolean => !isComposeSlot(s));
        let seenTrailingCompose = false;
        const dedupedTrailing: HeaderSlot[] = [];
        for (let i = shape.trailing.length - 1; i >= 0; i--) {
          const item = shape.trailing[i];
          if (isComposeSlot(item)) {
            if (seenTrailingCompose) continue;
            seenTrailingCompose = true;
          }
          dedupedTrailing.unshift(item);
        }
        shape.trailing = dedupedTrailing;
      }
      // In widefold split mode, Settings lives in the floating vertical tab rail on the right;
      // drop the redundant gearshape button from the left sidebar header.
      const isWideSplit = this.wideSplitActive;
      if (isWideSplit) {
        const isGearSlot = (s: HeaderSlot): boolean => {
          const icon = s.iconName.toLowerCase();
          const title = s.title.toLowerCase();
          return icon.includes('gear') || title.includes('setting') || s.title.includes('设置');
        };
        shape.leading = shape.leading.filter((s: HeaderSlot): boolean => !isGearSlot(s));
        shape.trailing = shape.trailing.filter((s: HeaderSlot): boolean => !isGearSlot(s));
      }
    }
    for (const tag of this.subscriptions.keys()) {
      if (!used.has(tag)) {
        this.subscriptions.get(tag)?.();
        this.subscriptions.delete(tag);
      }
    }
    // Missing original custom children aren't replaced with the plain title
    // on the same commit. Retain the last owned real slots until mutation completes.
    if (pending && this.retry) {
      this.retry = false;
      this.schedule(false);
      if (config !== undefined && this.keepsOnlyOwnedPreviousSlots(config)) return;
    }
    const prevSearchBarTag = this.header.searchBarTag;
    this.header = shape;
    this.bindSearchBarCommands(shape.searchBarTag);
    if (shape.searchBarTag > 0 && shape.searchAutoFocus && !this.searchActive &&
      (prevSearchBarTag !== shape.searchBarTag || shape.searchAutoFocus)) {
      this.openSearch();
    }
    if (shape.searchBarTag === 0 && this.searchActive) {
      this.searchActive = false;
      this.searchQuery = '';
    }
    this.replan();
    this.reportReservation();
  }

  private bindSearchBarCommands(tag: number): void {
    if (tag === this.searchCmdTag) return;
    if (this.unregisterSearchCmd !== undefined) {
      this.unregisterSearchCmd();
      this.unregisterSearchCmd = undefined;
    }
    this.searchCmdTag = tag;
    if (tag <= 0) return;
    this.unregisterSearchCmd = this.ctx.componentCommandReceiver.registerCommandCallback(
      tag,
      (commandName: string, args: Object[]): void => {
        if (commandName === 'focus') {
          this.openSearch();
        } else if (commandName === 'blur' || commandName === 'cancelSearch') {
          this.closeSearch(commandName === 'cancelSearch');
        } else if (commandName === 'clearText') {
          if (this.searchQuery.length > 0) {
            this.searchQuery = '';
          }
        } else if (commandName === 'setText') {
          const next = args.length > 0 && typeof args[0] === 'string' ? args[0] as string : '';
          if (next !== this.searchQuery) {
            this.searchQuery = next;
          }
        } else if (commandName === 'setActive') {
          const active = args.length > 0 && args[0] === true;
          if (active) this.openSearch();
          else this.closeSearch(true);
        }
      },
    );
  }

  private emitSearchEmpty(eventName: string): void {
    if (this.header.searchBarTag <= 0) return;
    this.ctx.rnInstance.emitComponentEvent(this.header.searchBarTag, eventName, new EmptyHeaderEvent());
  }

  private emitSearchText(eventName: string, text: string): void {
    if (this.header.searchBarTag <= 0) return;
    const payload: SearchTextEventPayload = { text: text };
    this.ctx.rnInstance.emitComponentEvent(this.header.searchBarTag, eventName, payload);
  }

  private openSearch(): void {
    if (this.header.searchBarTag <= 0) return;
    const wasActive = this.searchActive;
    this.searchActive = true;
    if (!wasActive) {
      this.emitSearchEmpty('open');
      this.emitSearchEmpty('searchFocus');
    }
  }

  private closeSearch(isCancel: boolean): void {
    if (!this.searchActive) return;
    if (isCancel) {
      if (this.searchQuery.length > 0) {
        this.searchQuery = '';
        this.emitSearchText('changeText', '');
      }
      this.emitSearchEmpty('cancelButtonPress');
    }
    this.emitSearchEmpty('searchBlur');
    this.emitSearchEmpty('close');
    this.searchActive = false;
  }

  private isIconSlot(slot: HeaderSlot): boolean {
    return (slot.mode === 'button' || slot.mode === 'menu') &&
      (headerButtonSvg(slot.iconName, slot.title) !== undefined || headerButtonSymbol(slot.iconName, slot.title) !== undefined);
  }

  private canMergeTrailingCapsule(): boolean {
    if (this.header.trailing.length === 0) return false;
    if (!this.header.trailing.every((s: HeaderSlot): boolean => this.isIconSlot(s))) return false;
    const count = this.header.trailing.length + (this.showCompactSearchButton() ? 1 : 0);
    return count >= 2;
  }

  private mergedTrailingWidth(): number {
    const count = this.header.trailing.length + (this.showCompactSearchButton() ? 1 : 0);
    return count * 34 + 10;
  }

  private replan(): void {
    const leftGap = this.header.leading.length > 1 ? (this.header.leading.length - 1) * 6 : 0;
    const left = this.header.leading.reduce((n: number, s: HeaderSlot): number => n + s.width, 0) + leftGap;
    let right: number;
    if (this.canMergeTrailingCapsule()) {
      right = this.mergedTrailingWidth();
    } else {
      const rightGap = this.header.trailing.length > 1 ? (this.header.trailing.length - 1) * 6 : 0;
      right = this.header.trailing.reduce((n: number, s: HeaderSlot): number => n + s.width, 0) + rightGap;
      if (this.showCompactSearchButton()) right += CONTROL_VP + (this.header.trailing.length > 0 ? 6 : 0);
    }
    const hasCenter = this.header.title !== '' || this.header.subtitle !== '' ||
      this.header.customTitle !== undefined || this.header.customSubtitle !== undefined;
    const plan = layoutHeaderRow(this.localWidth, left, right, this.header.showBack, hasCenter);
    if (plan !== null) this.layout = plan;
  }

  private reportReservation(): void {
    // The native V5 header is always an overlay above the RN body (Stack TopStart), transparent or
    // not, so the body must always be inset by the measured header height. Returning 0 for
    // transparent bars let list content start at y=0 under the status bar / Code BETA row.
    const height = this.header.visible ? this.nativeHeight : 0;
    if (height === this.lastReportedHeight) return;
    this.lastReportedHeight = height;
    this.reserveBodyTop(height);
  }

  private press(tag: number): void {
    if (!this.isCurrent()) return;
    const screen = this.screen();
    const config = screen === undefined ? undefined : this.config(screen);
    const reg = this.ctx.descriptorRegistry;
    if (config === undefined || config.rawProps.hidden === true || config.childrenTags.indexOf(tag) < 0 ||
      (reg.getDescriptor(tag) === undefined)) return;
    const d = reg.getDescriptor<RNSStackHeaderItemIOS.Descriptor>(tag);
    const input = itemInput(d);
    if (input.searches && this.header.searchBarTag > 0) {
      this.openSearch();
      return;
    }
    if (!headerPressAllowed(input, config.tag, this.isCurrent())) {
      if (input.disabled || input.owner !== config.tag || !this.isCurrent()) {
        return;
      }
    }
    new RNSStackHeaderItemIOS.EventEmitter(this.ctx.rnInstance, tag).emit('headerItemPress', new EmptyHeaderEvent());
  }

  private triggerMenuAction(menuItemId: string): void {
    if (!this.isCurrent() || this.header.configTag <= 0 || menuItemId.length === 0) return;
    new RNSStackHeaderConfigIOS.EventEmitter(this.ctx.rnInstance, this.header.configTag)
      .emit('menuItemPress', { menuItemId: menuItemId });
  }

  private menuItemTitleColor(entry: HeaderMenuEntry): string {
    if (entry.destructive) {
      return entry.disabled ? '#66FF3B30' : '#FFFF3B30';
    }
    if (entry.disabled) {
      return this.isDarkHeader() ? '#66FFFFFF' : '#66171717';
    }
    return this.isDarkHeader() ? '#FFFFFFFF' : '#FF171717';
  }

  private menuItemSubtitleColor(entry: HeaderMenuEntry): string {
    if (entry.disabled) {
      return this.isDarkHeader() ? '#4DFFFFFF' : '#4D171717';
    }
    return this.isDarkHeader() ? '#99FFFFFF' : '#99171717';
  }

  @Builder
  private headerMenuItemContent(entry: HeaderMenuEntry): void {
    Row({ space: 10 }) {
      if (entry.checked) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(15)
          .fontColor([this.menuItemTitleColor(entry)])
      }
      Column({ space: 2 }) {
        Text(entry.title)
          .width('100%')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.menuItemTitleColor(entry))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (entry.subtitle.length > 0) {
          Text(entry.subtitle)
            .width('100%')
            .fontSize(12)
            .lineHeight(16)
            .fontColor(this.menuItemSubtitleColor(entry))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (headerButtonSvg(entry.iconName, entry.title) !== undefined) {
        Image(headerButtonSvg(entry.iconName, entry.title) as Resource)
          .width(17)
          .height(17)
          .objectFit(ImageFit.Contain)
          .fillColor(this.menuItemTitleColor(entry))
      } else if (entry.iconName.length > 0 && resolveSfSymbolResource(entry.iconName) !== undefined) {
        SymbolGlyph(resolveSfSymbolResource(entry.iconName) as Resource)
          .fontSize(17)
          .fontColor([this.menuItemTitleColor(entry)])
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 14, right: 14, top: 9, bottom: 9 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  private headerMenuBuilder(slot: HeaderSlot): void {
    Menu() {
      ForEach(slot.menuEntries, (entry: HeaderMenuEntry): void => {
        MenuItem(this.headerMenuItemContent(entry))
          .width('100%')
          .enabled(!entry.disabled)
          .onClick((): void => {
            if (!entry.disabled) {
              this.triggerMenuAction(entry.id);
            }
          })
      }, (entry: HeaderMenuEntry): string => `${entry.id}:${entry.disabled ? 1 : 0}:${entry.title}`)
    }
    // Render iOS UIMenu-style stacked title + subtitle rows via CustomBuilder
    // instead of MenuItem.labelInfo (which lays out horizontally and crushes
    // long titles into vertical characters), and lock popup width >= 268vp.
    .width(HEADER_MENU_WIDTH_VP)
  }

  private back(): void {
    if (!this.isCurrent()) return;
    const screen = this.screen();
    const config = screen === undefined ? undefined : this.config(screen);
    if (config !== undefined && headerBackAvailable(config.rawProps.hidden === true,
      config.rawProps.backButtonHidden === true, this.nativeDepth(), this.isCurrent())) {
      this.requestBack();
      return;
    }
    if (this.header.showBack && this.nativeDepth() > 1) {
      this.requestBack();
    }
  }

  @Builder
  private reactContent(slot: HeaderSlot, cap: number, heightCap: number): void {
    if (slot.content !== undefined && cap > 0) {
      Stack({ alignContent: Alignment.Start }) {
        RNViewBase({ ctx: this.ctx, tag: slot.tag }) {
          ContentSlot(slot.content)
        }
      }
      .width(cap).height(Math.min(slot.height, heightCap))
      .offset({ x: slot.originX < 0 ? -slot.originX : 0, y: 0 })
    }
  }

  private isDarkHeader(): boolean {
    const hex = this.header.tint;
    if (hex.length !== 9 || !hex.startsWith('#')) return false;
    const r = Number.parseInt(hex.slice(3, 5), 16);
    const g = Number.parseInt(hex.slice(5, 7), 16);
    const b = Number.parseInt(hex.slice(7, 9), 16);
    if (!Number.isFinite(r) || !Number.isFinite(g) || !Number.isFinite(b)) return false;
    return (r * 299 + g * 587 + b * 114) / 1000 > 140;
  }

  private headerPillBg(): string {
    return this.isDarkHeader() ? '#88222428' : '#A6FFFFFF';
  }

  private headerPillBorder(): string {
    return this.isDarkHeader() ? '#40FFFFFF' : '#E6FFFFFF';
  }

  private headerPillShadow(): string {
    return this.isDarkHeader() ? '#52000000' : '#22000000';
  }

  private isRootLeftTitle(): boolean {
    return this.header.customTitle === undefined && !this.header.showBack &&
      this.header.leading.length === 0 && this.header.subtitle.length === 0;
  }

  private isLeftAlignedTitle(): boolean {
    return this.header.customTitle === undefined && (this.header.showBack || this.isRootLeftTitle());
  }

  private slotRenderKey(slot: HeaderSlot): string {
    // Include mutable slot state so ArkUI ForEach re-renders when disabled/mode/icon/menu
    // transitions on the same RN tag (e.g. Folder canOpenFiles false -> true after mount).
    return `${slot.tag}:${slot.mode}:${slot.disabled ? 1 : 0}:${slot.iconName}:${slot.title}:${slot.menuEntries.length}`;
  }

  private cleanHeaderText(raw: string): string {
    // Upstream iosThreadMenuTitle() injects "…\n" for UIKit menu sizing; unwrap it so ArkTS
    // maxLines(1) + TextOverflow.Ellipsis can utilize the full middle column width.
    const unwrapped = raw.replace(/…\n/g, '');
    // Prevent double-ellipsis when JS pre-truncated with trailing "…" or "..." and ArkTS also ellipsizes.
    return unwrapped.replace(/[…\.]{4,}$/, '…');
  }

  @Builder
  private mergedTrailingCapsule(width: number): void {
    if (width > 0) {
      Row({ space: 0 }) {
        ForEach(this.header.trailing, (slot: HeaderSlot): void => {
          if (slot.mode === 'button') {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              if (headerButtonSvg(slot.iconName, slot.title) !== undefined) {
                Image(headerButtonSvg(slot.iconName, slot.title) as Resource)
                  .width(19).height(19).objectFit(ImageFit.Contain)
                  .fillColor(this.header.tint)
              } else {
                SymbolGlyph(headerButtonSymbol(slot.iconName, slot.title) as Resource)
                  .fontSize(19).fontColor([this.header.tint])
              }
            }
            .width(34).height(34)
            .backgroundColor(Color.Transparent)
            .enabled(!slot.disabled).accessibilityText(slot.title)
            .onClick((): void => { this.press(slot.tag); })
          } else if (slot.mode === 'menu') {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              if (headerButtonSvg(slot.iconName, slot.title) !== undefined) {
                Image(headerButtonSvg(slot.iconName, slot.title) as Resource)
                  .width(19).height(19).objectFit(ImageFit.Contain)
                  .fillColor(this.header.tint)
              } else {
                SymbolGlyph(headerButtonSymbol(slot.iconName, slot.title) as Resource)
                  .fontSize(19).fontColor([this.header.tint])
              }
            }
            .width(34).height(34)
            .backgroundColor(Color.Transparent)
            .enabled(!slot.disabled && slot.menuEntries.length > 0).accessibilityText(slot.title)
            .bindMenu(this.headerMenuBuilder(slot))
          }
        }, (slot: HeaderSlot): string => this.slotRenderKey(slot))
        if (this.showCompactSearchButton()) {
          Button({ type: ButtonType.Circle, stateEffect: true }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(19).fontColor([this.header.tint])
          }
          .width(34).height(34)
          .backgroundColor(Color.Transparent)
          .accessibilityText(this.header.searchPlaceholder)
          .onClick((): void => { this.openSearch(); })
        }
      }
      .height(38)
      .padding({ left: 4, right: 4 })
      .borderRadius(19)
      .backgroundColor(this.headerPillBg())
      .backgroundBlurStyle(BlurStyle.Thin)
      .border({ width: 1, color: this.headerPillBorder() })
      .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
      .alignItems(VerticalAlign.Center)
    }
  }

  @Builder
  private side(slots: HeaderSlot[], width: number, align: Alignment): void {
    if (width > 0) {
      Scroll() {
        Row({ space: 6 }) {
          ForEach(slots, (slot: HeaderSlot): void => {
            if (slot.mode === 'react') {
              this.reactContent(slot, slot.width, TOP_ROW_VP)
            } else if (slot.mode === 'fixed') {
              Blank().width(slot.width).height(1)
            } else if (slot.mode === 'button') {
              if (headerButtonSvg(slot.iconName, slot.title) !== undefined || headerButtonSymbol(slot.iconName, slot.title) !== undefined) {
                Stack({ alignContent: Alignment.Center }) {
                  Button({ type: ButtonType.Circle, stateEffect: true }) {
                    if (headerButtonSvg(slot.iconName, slot.title) !== undefined) {
                      Image(headerButtonSvg(slot.iconName, slot.title) as Resource)
                        .width(20).height(20).objectFit(ImageFit.Contain)
                        .fillColor(this.header.tint)
                    } else {
                      SymbolGlyph(headerButtonSymbol(slot.iconName, slot.title) as Resource)
                        .fontSize(20).fontColor([this.header.tint])
                    }
                  }
                  .width(38).height(38)
                  .backgroundColor(this.headerPillBg())
                  .backgroundBlurStyle(BlurStyle.Thin)
                  .border({ width: 1, color: this.headerPillBorder() })
                  .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
                  .enabled(!slot.disabled).accessibilityText(slot.title)
                  .onClick((): void => { this.press(slot.tag); })
                }.width(slot.width).height(CONTROL_VP)
              } else {
                Button({ type: ButtonType.Capsule, stateEffect: true }) {
                  Text(slot.title)
                    .fontSize(15).fontWeight(FontWeight.Medium)
                    .fontColor(this.header.tint)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                  .height(36)
                  .constraintSize({ minWidth: slot.width })
                  .padding({ left: 14, right: 14 })
                  .backgroundColor(this.headerPillBg())
                  .backgroundBlurStyle(BlurStyle.Thin)
                  .border({ width: 1, color: this.headerPillBorder() })
                  .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
                  .enabled(!slot.disabled).accessibilityText(slot.title)
                  .onClick((): void => { this.press(slot.tag); })
              }
            } else if (slot.mode === 'menu') {
              if (headerButtonSvg(slot.iconName, slot.title) !== undefined || headerButtonSymbol(slot.iconName, slot.title) !== undefined) {
                Stack({ alignContent: Alignment.Center }) {
                  Button({ type: ButtonType.Circle, stateEffect: true }) {
                    if (headerButtonSvg(slot.iconName, slot.title) !== undefined) {
                      Image(headerButtonSvg(slot.iconName, slot.title) as Resource)
                        .width(20).height(20).objectFit(ImageFit.Contain)
                        .fillColor(this.header.tint)
                    } else {
                      SymbolGlyph(headerButtonSymbol(slot.iconName, slot.title) as Resource)
                        .fontSize(20).fontColor([this.header.tint])
                    }
                  }
                  .width(38).height(38)
                  .backgroundColor(this.headerPillBg())
                  .backgroundBlurStyle(BlurStyle.Thin)
                  .border({ width: 1, color: this.headerPillBorder() })
                  .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
                  .enabled(!slot.disabled && slot.menuEntries.length > 0).accessibilityText(slot.title)
                  .bindMenu(this.headerMenuBuilder(slot))
                }.width(slot.width).height(CONTROL_VP)
              } else {
                Button({ type: ButtonType.Capsule, stateEffect: true }) {
                  Text(slot.title)
                    .fontSize(15).fontWeight(FontWeight.Medium)
                    .fontColor(this.header.tint)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                  .height(36)
                  .constraintSize({ minWidth: slot.width })
                  .padding({ left: 14, right: 14 })
                  .backgroundColor(this.headerPillBg())
                  .backgroundBlurStyle(BlurStyle.Thin)
                  .border({ width: 1, color: this.headerPillBorder() })
                  .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
                  .enabled(!slot.disabled && slot.menuEntries.length > 0).accessibilityText(slot.title)
                  .bindMenu(this.headerMenuBuilder(slot))
              }
            }
            // A flexible spacer is zero in a tight strip; it cannot hide a React item to create a fake slot.
          }, (slot: HeaderSlot): string => this.slotRenderKey(slot))
        }.height('100%').alignItems(VerticalAlign.Center)
      }
      .scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off)
      .width(width).height('100%').align(align).clip(true)
    }
  }

  private showPersistentSearchRow(): boolean {
    // Persistent stacked Search capsule belongs to the wide split sidebar / detail only.
    // Compact single-screen home keeps the trailing Search button and must not grow a second row.
    return this.wideSplitActive && this.header.visible && this.localWidth > 0 &&
      this.header.searchBarTag > 0 && this.header.searchPersistent && !this.searchActive &&
      !this.suppressDuplicateEmptyDetailBrand();
  }

  private showCompactSearchButton(): boolean {
    // Compact home (Liquid Glass) declares its search as an integratedButton search bar and no
    // trailing magnifier item, so iOS draws a round Search button at the top-right of the header.
    // Render that button here; tapping it opens the header search field.
    const hasSearchItem = this.header.trailing.concat(this.header.leading)
      .some((s: HeaderSlot): boolean => s.searches || s.iconName.toLowerCase().includes('magnifyingglass'));
    return !this.wideSplitActive && this.header.visible && this.localWidth > 0 &&
      this.header.searchBarTag > 0 && this.header.searchPlacement === 'integratedButton' &&
      !this.searchActive && !hasSearchItem;
  }

  private suppressDuplicateEmptyDetailBrand(): boolean {
    // Wide split detail column (x > 150vp) that still carries the persistent stacked search bar
    // while showing the empty "Select a thread" state. Device logs: empty detail reports
    // title="Chats", leading=0 (compose is drawn by the RN slot), so the old shape test never
    // matched. An opened thread reports searchBarTag 0 and keeps its own header.
    return this.wideSplitActive && this.headerGlobalX >= 150 &&
      this.header.searchBarTag > 0 && this.header.searchPersistent &&
      this.header.trailing.length === 0;
  }

  build() {
    Column() {
      Row() {
      if (this.header.visible && this.localWidth > 0 && this.searchActive && this.header.searchBarTag > 0) {
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(16)
              .fontColor([this.header.subtitleColor])
            TextInput({ text: this.searchQuery, placeholder: this.header.searchPlaceholder })
              .layoutWeight(1)
              .height(34)
              .fontSize(15)
              .fontColor(this.header.titleColor)
              .placeholderColor(this.header.subtitleColor)
              .backgroundColor(Color.Transparent)
              .padding({ left: 0, right: 0 })
              .enterKeyType(EnterKeyType.Search)
              .defaultFocus(true)
              .onChange((val: string): void => {
                if (val === this.searchQuery) return;
                this.searchQuery = val;
                this.emitSearchText('changeText', val);
              })
              .onSubmit((): void => {
                this.emitSearchText('searchButtonPress', this.searchQuery);
              })
            if (this.searchQuery.length > 0) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                SymbolGlyph($r('sys.symbol.xmark'))
                  .fontSize(12)
                  .fontColor([this.header.subtitleColor])
              }
              .width(22)
              .height(22)
              .backgroundColor('#1A8E8E93')
              .onClick((): void => {
                this.searchQuery = '';
                this.emitSearchText('changeText', '');
              })
            }
          }
          .layoutWeight(1)
          .height(38)
          .padding({ left: 12, right: 10 })
          .borderRadius(19)
          .backgroundColor(this.headerPillBg())
          .backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: 0.8, color: this.headerPillBorder() })

          Button({ type: ButtonType.Capsule, stateEffect: true }) {
            Text(this.header.searchCancelText)
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor(this.header.tint)
          }
          .height(36)
          .padding({ left: 12, right: 12 })
          .backgroundColor(this.headerPillBg())
          .backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: 0.8, color: this.headerPillBorder() })
          .onClick((): void => {
            this.closeSearch(true);
          })
        }
        .width('100%')
        .height(TOP_ROW_VP)
        .alignItems(VerticalAlign.Center)
      } else if (this.header.visible && this.localWidth > 0) {
        if (this.header.showBack) {
          Stack({ alignContent: Alignment.Center }) {
            Button({ type: ButtonType.Circle, stateEffect: true }) {
              SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(20).fontColor([this.header.tint])
            }
            .width(38).height(38)
            .backgroundColor(this.headerPillBg())
            .backgroundBlurStyle(BlurStyle.Thin)
            .border({ width: 1, color: this.headerPillBorder() })
            .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
            .accessibilityText(this.header.backLabel).onClick((): void => { this.back(); })
          }.width(this.layout.back).height(CONTROL_VP)
        }
        this.side(this.header.leading, this.layout.left, Alignment.Start)
        Column() {
          if (this.suppressDuplicateEmptyDetailBrand()) {
            // iOS clears the empty detail column bar; draw nothing in the middle.
          } else if (this.header.customTitle !== undefined) {
            this.reactContent(this.header.customTitle, this.layout.middle,
              this.header.hasDeclaredCustomSubtitle || this.header.subtitle.length > 0 ? 34 : TOP_ROW_VP)
          } else if (!this.header.hasDeclaredCustomTitle && this.header.title.length > 0) {
            Text(this.cleanHeaderText(this.header.title))
              .width('100%')
              .textAlign(this.isLeftAlignedTitle() ? TextAlign.Start : TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(this.isRootLeftTitle() ? Math.max(this.header.titleSize, 20) : this.header.titleSize)
              .fontFamily(this.header.titleFamily)
              .fontWeight(this.isRootLeftTitle() ? FontWeight.Bold : this.header.fontWeight)
              .fontColor(this.header.titleColor)
          }
          if (this.header.customSubtitle !== undefined) {
            this.reactContent(this.header.customSubtitle, this.layout.middle, 18)
          } else if (!this.header.hasDeclaredCustomSubtitle && this.header.subtitle.length > 0) {
            Text(this.cleanHeaderText(this.header.subtitle))
              .width('100%')
              .textAlign(this.isLeftAlignedTitle() ? TextAlign.Start : TextAlign.Center)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontSize(this.header.subtitleSize)
              .fontColor(this.header.subtitleColor)
          }
        }
        .width(this.layout.middle)
        .height('100%')
        .padding(this.isLeftAlignedTitle() ? { left: this.header.showBack ? 6 : 2, right: 6 } : { left: 0, right: 0 })
        .justifyContent(FlexAlign.Center)
        .alignItems(this.header.customTitle !== undefined || this.isLeftAlignedTitle() ? HorizontalAlign.Start : HorizontalAlign.Center)
        .clip(true)
        if (this.canMergeTrailingCapsule()) {
          Stack({ alignContent: Alignment.End }) {
            this.mergedTrailingCapsule(this.layout.right)
          }.width(this.layout.right).height(CONTROL_VP)
        } else {
          // layout.right already reserves the compact Search button; the trailing strip must not
          // consume that reservation too, or the button is pushed past the right edge.
          this.side(this.header.trailing, this.showCompactSearchButton() ?
            Math.max(0, this.layout.right - CONTROL_VP - (this.header.trailing.length > 0 ? 6 : 0)) : this.layout.right,
            Alignment.End)
          if (this.showCompactSearchButton()) {
            Stack({ alignContent: Alignment.Center }) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(20).fontColor([this.header.tint])
              }
              .width(38).height(38)
              .backgroundColor(this.headerPillBg())
              .backgroundBlurStyle(BlurStyle.Thin)
              .border({ width: 1, color: this.headerPillBorder() })
              .shadow({ radius: 14, color: this.headerPillShadow(), offsetX: 0, offsetY: 3 })
              .accessibilityText(this.header.searchPlaceholder)
              .onClick((): void => { this.openSearch(); })
            }.width(CONTROL_VP).height(CONTROL_VP).position({ right: 0 })
          }
        }
      }
      }
      .width('100%')
      .height(this.header.visible ? TOP_ROW_VP : 0)
      .alignItems(VerticalAlign.Center)

      if (this.showPersistentSearchRow()) {
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(15)
              .fontColor([this.header.subtitleColor])
            TextInput({ text: this.searchQuery, placeholder: this.header.searchPlaceholder })
              .layoutWeight(1)
              .height(34)
              .fontSize(14)
              .fontColor(this.header.titleColor)
              .placeholderColor(this.header.subtitleColor)
              .backgroundColor(Color.Transparent)
              .padding({ left: 0, right: 0 })
              .enterKeyType(EnterKeyType.Search)
              .onFocus((): void => {
                this.emitSearchEmpty('searchFocus');
              })
              .onChange((val: string): void => {
                if (val === this.searchQuery) return;
                this.searchQuery = val;
                this.emitSearchText('changeText', val);
              })
              .onSubmit((): void => {
                this.emitSearchText('searchButtonPress', this.searchQuery);
              })
            if (this.searchQuery.length > 0) {
              Button({ type: ButtonType.Circle, stateEffect: true }) {
                SymbolGlyph($r('sys.symbol.xmark'))
                  .fontSize(12)
                  .fontColor([this.header.subtitleColor])
              }
              .width(20)
              .height(20)
              .backgroundColor('#1A8E8E93')
              .onClick((): void => {
                this.searchQuery = '';
                this.emitSearchText('changeText', '');
              })
            }
          }
          .layoutWeight(1)
          .height(36)
          .padding({ left: 12, right: 10 })
          .borderRadius(18)
          .backgroundColor(this.headerPillBg())
          .backgroundBlurStyle(BlurStyle.Thin)
          .border({ width: 0.8, color: this.headerPillBorder() })

          if (this.searchQuery.length > 0) {
            Button({ type: ButtonType.Capsule, stateEffect: true }) {
              Text(this.header.searchCancelText)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(this.header.tint)
            }
            .height(34)
            .padding({ left: 10, right: 10 })
            .backgroundColor(this.headerPillBg())
            .backgroundBlurStyle(BlurStyle.Thin)
            .border({ width: 0.8, color: this.headerPillBorder() })
            .onClick((): void => {
              this.searchQuery = '';
              this.emitSearchText('changeText', '');
              this.emitSearchEmpty('cancelButtonPress');
            })
          }
        }
        .width('100%')
        .height(STACKED_SEARCH_ROW_VP)
        .padding({ bottom: 6 })
        .alignItems(VerticalAlign.Center)
      }
    }
    .height(this.header.visible ? TOP_ROW_VP + (this.showPersistentSearchRow() ? STACKED_SEARCH_ROW_VP : 0) + this.topSafeAreaVp : 0).width('100%')
    .padding({ top: this.header.visible ? this.topSafeAreaVp : 0, left: this.layout.margin, right: this.layout.margin })
    .backgroundColor(this.header.background)
    .hitTestBehavior(this.header.visible ? HitTestMode.Default : HitTestMode.None)
    .accessibilityLevel(this.header.visible ? 'auto' : 'no-hide-descendants')
    .onAreaChange((_old: Area, area: Area): void => {
      this.localWidth = bounded(Number(area.width));
      this.nativeHeight = bounded(Number(area.height));
      const gx = Number(area.globalPosition.x ?? 0);
      this.headerGlobalX = Number.isFinite(gx) ? Math.round(gx) : 0;
      this.replan();
      this.reportReservation();
    })
  }
}

@Component
struct HeaderMetadataAnchor {
  public ctx!: RNComponentContext;
  public tag: number = 0;
  public nativeName: string = '';
  aboutToAppear(): void {
    if (this.ctx.descriptorRegistry.getDescriptor(this.tag).type !== this.nativeName ||
      this.ctx.getContentForTag(this.tag) === undefined) throw new Error('Invalid original v5 header owner');
  }
  build() {
    Stack().width(0).height(0).visibility(Visibility.None).hitTestBehavior(HitTestMode.None)
      .accessibilityLevel('no-hide-descendants')
  }
}

@Builder function configAnchor(ctx: ComponentBuilderContext): void {
  HeaderMetadataAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, nativeName: RNSStackHeaderConfigIOS.NAME })
}
@Builder function itemAnchor(ctx: ComponentBuilderContext): void {
  HeaderMetadataAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, nativeName: RNSStackHeaderItemIOS.NAME })
}
@Builder function spacerAnchor(ctx: ComponentBuilderContext): void {
  HeaderMetadataAnchor({ ctx: ctx.rnComponentContext, tag: ctx.tag, nativeName: RNSStackHeaderItemSpacerIOS.NAME })
}

export class OriginalWorkspaceHeaderPackage extends RNOHPackage {
  override createWrappedCustomRNComponentBuilderByComponentNameMap(): Map<string, WrappedBuilder<[ComponentBuilderContext]>> {
    const builders: Map<string, WrappedBuilder<[ComponentBuilderContext]>> = new Map();
    builders.set(RNSStackHeaderConfigIOS.NAME, wrapBuilder(configAnchor));
    builders.set(RNSStackHeaderItemIOS.NAME, wrapBuilder(itemAnchor));
    builders.set(RNSStackHeaderItemSpacerIOS.NAME, wrapBuilder(spacerAnchor));
    return builders;
  }
}
