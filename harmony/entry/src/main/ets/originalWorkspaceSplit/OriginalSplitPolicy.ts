// Measured host geometry only. Until the real fold observer is connected,
// this is the no-native-metrics fallback in the pinned app's src/lib/layout.ts.
export type SplitFallbackVariant = 'compact' | 'medium' | 'expanded';
export type SplitNativeMode = 'secondaryOnly' | 'oneBesideSecondary' | 'oneOverSecondary';
export type SplitRole = 'primary' | 'secondary' | 'inspector';
export type SplitPreference = SplitNativeMode | 'automatic' | 'twoBesideSecondary' | 'twoOverSecondary' | 'twoDisplaceSecondary';
export type SplitBehavior = 'automatic' | 'overlay' | 'tile' | 'displace';

export interface SplitViewport {
  readonly width: number;
  readonly height: number;
}

export interface OriginalSplitChild {
  readonly parent: number;
  readonly tag: number;
  readonly nativeName: string;
  readonly type: string | undefined;
}

export class SplitChildSlot {
  readonly tag: number;
  readonly role: SplitRole;
  constructor(tag: number, role: SplitRole) {
    this.tag = tag;
    this.role = role;
  }
}

export function identifySplitSlots(owner: number, children: OriginalSplitChild[]): SplitChildSlot[] {
  const known: Set<number> = new Set();
  const slots: SplitChildSlot[] = [];
  let regularCount = 0;
  let inspectorCount = 0;
  for (const child of children) {
    if (child.parent !== owner || child.nativeName !== 'RNSSplitScreen' ||
      !Number.isSafeInteger(child.tag) || child.tag <= 0 || child.tag === owner || known.has(child.tag)) {
      throw new Error('Original split rejected a foreign or duplicate Fabric child');
    }
    known.add(child.tag);
    if (child.type === 'inspector') {
      inspectorCount += 1;
      if (inspectorCount > 1) throw new Error('Original split accepts at most one inspector slot');
      slots.push(new SplitChildSlot(child.tag, 'inspector'));
    } else if (child.type === 'column' || child.type === undefined) {
      regularCount += 1;
      if (regularCount > 2) throw new Error('This original split bridge supports two ordered columns');
      slots.push(new SplitChildSlot(child.tag, regularCount === 1 ? 'primary' : 'secondary'));
    } else {
      throw new Error('Original split rejected an unknown column type');
    }
  }
  return regularCount === 2 ? slots : [];
}

export function isMeasuredBox(width: number, height: number): boolean {
  return Number.isFinite(width) && Number.isFinite(height) && width > 0 && height > 0;
}

export function splitVariantWithoutNativeGeometry(viewport: SplitViewport): SplitFallbackVariant | undefined {
  if (!isMeasuredBox(viewport.width, viewport.height)) return undefined;
  if (viewport.width < 600 || viewport.height < 600) return 'compact';
  return viewport.width < 720 ? 'medium' : 'expanded';
}

export interface SplitPreferences {
  readonly preferredMode: SplitPreference;
  readonly preferredBehavior: SplitBehavior;
  readonly portraitMode: SplitPreference;
  readonly portraitBehavior: SplitBehavior;
  readonly compactTop: 'default' | 'primary' | 'secondary' | 'supplementary';
  readonly minimumPrimary?: number;
  readonly maximumPrimary?: number;
  readonly preferredPrimary?: number;
  readonly minimumSecondary?: number;
  readonly trailing: boolean;
}

export class SplitPlan {
  readonly variant: SplitFallbackVariant;
  readonly collapsed: boolean;
  readonly mode: SplitNativeMode;
  readonly primaryVisible: boolean;
  readonly secondaryVisible: boolean;
  readonly primaryWidth: number;
  readonly secondaryWidth: number;
  readonly viewportWidth: number;
  readonly viewportHeight: number;
  readonly trailing: boolean;

  constructor(variant: SplitFallbackVariant, mode: SplitNativeMode, compactPrimary: boolean,
    primaryWidth: number, viewport: SplitViewport, trailing: boolean) {
    this.variant = variant;
    this.collapsed = variant === 'compact';
    this.mode = mode;
    this.primaryVisible = this.collapsed ? compactPrimary : mode !== 'secondaryOnly';
    this.secondaryVisible = this.collapsed ? !compactPrimary : true;
    this.primaryWidth = this.primaryVisible ? primaryWidth : 0;
    this.secondaryWidth = this.secondaryVisible ?
      (mode === 'oneBesideSecondary' ? viewport.width - primaryWidth : viewport.width) : 0;
    this.viewportWidth = viewport.width;
    this.viewportHeight = viewport.height;
    this.trailing = trailing;
  }
}

function nonDefault(x: number | undefined, fallback: number): number {
  return typeof x === 'number' && Number.isFinite(x) && x >= 0 ? x : fallback;
}

function primaryWidthFor(viewport: SplitViewport, prefs: SplitPreferences,
  variant: SplitFallbackVariant, mode: SplitNativeMode): number | undefined {
  const minimum = nonDefault(prefs.minimumPrimary, 280);
  const maximum = nonDefault(prefs.maximumPrimary, 380);
  const raw = nonDefault(prefs.preferredPrimary,
    variant === 'medium' ? 350 : Math.round(viewport.width * 0.32));
  const preferred = raw < 1 ? raw * viewport.width : raw;
  const mainMinimum = nonDefault(prefs.minimumSecondary, 320);
  const physicalMax = mode === 'oneBesideSecondary' ? viewport.width - mainMinimum : viewport.width;
  const safeMax = Math.min(physicalMax, maximum);
  if (safeMax < minimum) return undefined;
  const chosen = Math.min(Math.max(preferred, minimum), safeMax);
  return chosen > 0 ? chosen : undefined;
}

function resolvedExpandedMode(viewport: SplitViewport, prefs: SplitPreferences,
  variant: SplitFallbackVariant, forcePrimary?: boolean): SplitNativeMode | undefined {
  const portrait = viewport.height > viewport.width;
  const preferredMode = portrait && prefs.portraitMode !== 'automatic' ? prefs.portraitMode : prefs.preferredMode;
  const behavior = portrait && prefs.portraitBehavior !== 'automatic' ? prefs.portraitBehavior : prefs.preferredBehavior;
  if (preferredMode === 'twoBesideSecondary' || preferredMode === 'twoOverSecondary' ||
    preferredMode === 'twoDisplaceSecondary' || behavior === 'displace') return undefined;
  if ((preferredMode === 'oneOverSecondary' && behavior === 'tile') ||
      (preferredMode === 'oneBesideSecondary' && behavior === 'overlay')) return undefined;
  if (forcePrimary === false || (forcePrimary === undefined && preferredMode === 'secondaryOnly')) return 'secondaryOnly';
  if (preferredMode === 'oneBesideSecondary' || preferredMode === 'oneOverSecondary') return preferredMode;
  if (behavior === 'tile') return 'oneBesideSecondary';
  if (behavior === 'overlay') return 'oneOverSecondary';
  if (variant === 'medium') {
    return primaryWidthFor(viewport, prefs, variant, 'oneBesideSecondary') !== undefined
      ? 'oneBesideSecondary'
      : 'oneOverSecondary';
  }
  return 'oneBesideSecondary';
}

interface SplitPhysicalRead {
  readonly width: number;
  readonly height: number;
  readonly visible: boolean;
}

export function matchesMeasuredSplit(plan: SplitPlan, primary: SplitPhysicalRead | undefined,
  secondary: SplitPhysicalRead | undefined): boolean {
  const accept = (measurement: SplitPhysicalRead | undefined, visible: boolean, targetWidth: number): boolean => {
    if (measurement === undefined || measurement.visible !== visible) return false;
    return !visible || (isMeasuredBox(measurement.width, measurement.height) &&
      Math.abs(measurement.width - targetWidth) <= 2 &&
      Math.abs(measurement.height - plan.viewportHeight) <= 2);
  };
  return accept(primary, plan.primaryVisible, plan.primaryWidth) &&
    accept(secondary, plan.secondaryVisible, plan.secondaryWidth);
}

export function splitStageEvent(before: SplitPlan | undefined, done: SplitPlan): 'collapse' | 'expand' | 'none' {
  if (before === undefined || before.collapsed === done.collapsed) return 'none';
  return done.collapsed ? 'collapse' : 'expand';
}

export class OriginalSplitPolicy {
  private expandedOverride?: boolean;
  private compactOverride?: 'primary' | 'secondary';
  private lastModeInputs: string = '';
  private lastTop: string = '';

  public acceptPreferred(prefs: SplitPreferences): void {
    const display = prefs.preferredMode + '|' + prefs.preferredBehavior + '|' + prefs.portraitMode + '|' + prefs.portraitBehavior;
    if (display !== this.lastModeInputs) {
      this.lastModeInputs = display;
      this.expandedOverride = undefined;
    }
    if (prefs.compactTop !== this.lastTop) {
      this.lastTop = prefs.compactTop;
      this.compactOverride = undefined;
    }
  }

  public plan(viewport: SplitViewport, prefs: SplitPreferences): SplitPlan | undefined {
    const variant = splitVariantWithoutNativeGeometry(viewport);
    if (variant === undefined) return undefined;
    if (variant === 'compact') {
      if (prefs.compactTop === 'supplementary') return undefined;
      const compact = this.compactOverride ?? (prefs.compactTop === 'secondary' ? 'secondary' : 'primary');
      return new SplitPlan(variant, 'secondaryOnly', compact === 'primary', viewport.width, viewport, prefs.trailing);
    }
    const mode = resolvedExpandedMode(viewport, prefs, variant, this.expandedOverride);
    if (mode === undefined) return undefined;
    const w = mode === 'secondaryOnly' ? 0 : primaryWidthFor(viewport, prefs, variant, mode);
    return w === undefined ? undefined : new SplitPlan(variant, mode, false, w, viewport, prefs.trailing);
  }

  public command(name: string, column: string, active: SplitPlan | undefined): boolean {
    if (active === undefined || (name !== 'showColumn' && name !== 'hideColumn') ||
      (column !== 'primary' && column !== 'secondary')) return false;
    if (active.collapsed) {
      if (name !== 'showColumn') return false;
      this.compactOverride = column;
      return true;
    }
    if (name === 'hideColumn' && column === 'secondary') return false;
    // In a fixed split the secondary is already visible. A primary overlay
    // has to be closed to reveal the whole secondary again.
    if (column === 'secondary' && active.mode !== 'oneOverSecondary') return false;
    this.expandedOverride = name === 'showColumn' && column === 'primary';
    return true;
  }
}
