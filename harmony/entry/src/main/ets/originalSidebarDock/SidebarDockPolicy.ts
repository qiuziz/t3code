export const DOCK_TARGET_VP = 44;
export const DOCK_ROW_VP = 52;

export interface DockPlan {
  tabsWidth: number;
  eachWidth: number;
  composeSlot: number;
  scrolls: boolean;
  vertical: boolean;
}
export interface DockWire {
  tabs: string[];
  selectedTab: string;
  selectedColor: number | undefined;
  appearance: string;
  showsCompose: boolean;
  compact: boolean;
}

export function knownDockTab(tab: string): boolean {
  return (
    tab === "threads" ||
    tab === "pullRequests" ||
    tab === "issues" ||
    tab === "workflows" ||
    tab === "usage" ||
    tab === "settings"
  );
}

export function normalizeDockTabs(input: string[]): string[] {
  const seen: Set<string> = new Set();
  const rows: string[] = [];
  for (const tab of input) {
    if (knownDockTab(tab) && !seen.has(tab)) {
      rows.push(tab);
      seen.add(tab);
    }
  }
  return rows;
}

export function controlledTab(tabs: string[], selected: string): string {
  return tabs.indexOf(selected) >= 0 ? selected : "";
}

export function dockLabel(tab: string): string {
  switch (tab) {
    case "threads":
      return "Chats";
    case "pullRequests":
      return "PRs";
    case "issues":
      return "Issues";
    case "workflows":
      return "Workflows";
    case "usage":
      return "Usage";
    case "settings":
      return "Settings";
    default:
      return "";
  }
}

export function liveDockShape(shape: DockWire, real: DockWire): boolean {
  return (
    shape.selectedTab === real.selectedTab &&
    shape.selectedColor === real.selectedColor &&
    shape.appearance === real.appearance &&
    shape.showsCompose === real.showsCompose &&
    shape.compact === real.compact &&
    shape.tabs.length === real.tabs.length &&
    shape.tabs.every((tab: string, index: number): boolean => tab === real.tabs[index])
  );
}

export function planNativeDock(
  width: number,
  hostHeight: number,
  bottomOverlap: number,
  dockCount: number,
  showsCompose: boolean,
  compact: boolean,
): DockPlan | null {
  if (
    !Number.isFinite(width) ||
    width < DOCK_TARGET_VP ||
    width > 32768 ||
    !Number.isFinite(hostHeight) ||
    hostHeight < DOCK_ROW_VP ||
    hostHeight > 32768 ||
    !Number.isFinite(bottomOverlap) ||
    bottomOverlap < 0 ||
    hostHeight - bottomOverlap < DOCK_ROW_VP ||
    !Number.isSafeInteger(dockCount) ||
    dockCount < 1 ||
    dockCount > 6
  )
    return null;
  const isVertical = width < 120 && hostHeight - bottomOverlap >= DOCK_ROW_VP * 2;
  if (isVertical) {
    const compose = showsCompose ? DOCK_ROW_VP : 0;
    const availH = hostHeight - bottomOverlap - compose;
    const eachH = Math.max(DOCK_TARGET_VP, availH / dockCount);
    return {
      tabsWidth: width,
      eachWidth: eachH,
      composeSlot: compose,
      scrolls: eachH * dockCount > availH + 0.01,
      vertical: true,
    };
  }
  const compose = showsCompose ? (compact ? 64 : 76) : 0;
  const widthForTabs = width - compose;
  if (widthForTabs < DOCK_TARGET_VP) return null;
  const each = Math.max(DOCK_TARGET_VP, widthForTabs / dockCount);
  return {
    tabsWidth: widthForTabs,
    eachWidth: each,
    composeSlot: compose,
    scrolls: each * dockCount > widthForTabs + 0.01,
    vertical: false,
  };
}

/** Compare only same-window VP coordinates; missing evidence never adds another system inset. */
export function dockAvoidanceOverlap(
  dockWindowY: number,
  dockHeight: number,
  windowHeight: number,
  ownedAvoidance: number,
): number | null {
  if (
    !Number.isFinite(dockHeight) ||
    dockHeight <= 0 ||
    !Number.isFinite(windowHeight) ||
    windowHeight <= 0 ||
    !Number.isFinite(ownedAvoidance) ||
    ownedAvoidance < 0 ||
    ownedAvoidance >= windowHeight
  )
    return null;
  if (ownedAvoidance === 0) return 0;
  const bottom = dockWindowY + dockHeight;
  if (!Number.isFinite(dockWindowY) || dockWindowY < -1 || bottom > windowHeight + 1) return null;
  return Math.min(ownedAvoidance, Math.max(0, bottom - (windowHeight - ownedAvoidance)));
}

export function dockThemeColor(
  selected: boolean,
  selectedColor: number | undefined,
  appearance: string,
): number {
  if (
    selected &&
    selectedColor !== undefined &&
    Number.isInteger(selectedColor) &&
    selectedColor >= -2147483648 &&
    selectedColor <= 4294967295
  )
    return selectedColor >>> 0;
  if (appearance === "dark") return selected ? 0xff007aff : 0xffe8eaed;
  return selected ? 0xff007aff : 0xff28303c;
}

/** Platform filter offsets are normalized, using only the original PNG alpha. */
export function templatePngTint(argb: number): number[] {
  const R = ((argb >>> 16) & 255) / 255;
  const G = ((argb >>> 8) & 255) / 255;
  const B = (argb & 255) / 255;
  const A = ((argb >>> 24) & 255) / 255;
  return [0, 0, 0, 0, R, 0, 0, 0, 0, G, 0, 0, 0, 0, B, 0, 0, 0, A, 0];
}
