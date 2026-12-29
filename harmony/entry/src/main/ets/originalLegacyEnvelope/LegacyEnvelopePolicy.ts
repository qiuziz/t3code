// Original react-native-screens legacy push-only envelope. Path identity is the
// lifetime of a Fabric screen, not the descriptor's current logical route key.

export interface LegacyRouteRow {
  owner: number;
  tag: number;
  type: string;
  activity: number | undefined;
  presentation: string | undefined;
  hasRealScene: boolean;
}

export interface LegacyRoute {
  owner: number;
  tag: number;
  pathName: string;
  isTransparent: boolean;
}

export interface LegacyHeaderInput {
  hidden: boolean;
  title: string;
  hideBackButton: boolean;
  hasSubviewOrNativeItems: boolean;
  translucent: boolean;
  largeTitle: boolean;
  direction: string;
  hasOtherChrome: boolean;
}

export function legacyRoutePlan(owner: number, rows: LegacyRouteRow[]): LegacyRoute[] | null {
  if (!Number.isSafeInteger(owner) || owner <= 0) return null;
  const used: Set<number> = new Set();
  const active: LegacyRoute[] = [];
  for (const row of rows) {
    if (
      row.owner !== owner ||
      (row.type !== "RNSScreen" && row.type !== "RNSModalScreen") ||
      !Number.isSafeInteger(row.tag) ||
      row.tag <= 0 ||
      row.tag === owner ||
      used.has(row.tag) ||
      (row.activity !== 0 && row.activity !== 2)
    )
      return null;
    used.add(row.tag);
    // iOS formSheet is an RNSModalScreen. Harmony has no UIKit sheet, so it is
    // hosted as an overlay by the envelope instead of a full-screen destination.
    if (row.type === "RNSModalScreen") continue;
    if (row.activity === 0) continue; // The exact NativeStackView supplies 0 only for preloads.
    const pres = row.presentation ?? "push";
    const validPres =
      pres === "push" ||
      pres === "modal" ||
      pres === "fullScreenModal" ||
      pres === "formSheet" ||
      pres === "pageSheet" ||
      pres === "containedModal" ||
      pres === "transparentModal" ||
      pres === "containedTransparentModal";
    if (!validPres || !row.hasRealScene) return null;
    const isTransparent = pres === "transparentModal" || pres === "containedTransparentModal";
    active.push({
      owner: owner,
      tag: row.tag,
      pathName: String(row.tag),
      isTransparent: isTransparent,
    });
  }
  return active;
}

export function sameLegacyRoute(left: LegacyRoute, right: LegacyRoute): boolean {
  return left.owner === right.owner && left.tag === right.tag && left.pathName === right.pathName;
}

export function matchedPrefix(presented: LegacyRoute[], requested: LegacyRoute[]): number {
  let i = 0;
  while (
    i < presented.length &&
    i < requested.length &&
    sameLegacyRoute(presented[i], requested[i])
  )
    i += 1;
  return i;
}

export function supportedLegacyHeader(header: LegacyHeaderInput): boolean {
  return (
    header.hidden ||
    (!header.hasSubviewOrNativeItems &&
      !header.translucent &&
      !header.largeTitle &&
      !header.hasOtherChrome &&
      header.direction === "ltr")
  );
}

export function wantsLegacyHeaderBack(
  header: LegacyHeaderInput,
  depth: number,
  current: boolean,
): boolean {
  return (
    supportedLegacyHeader(header) &&
    current &&
    depth > 1 &&
    !header.hidden &&
    !header.hideBackButton
  );
}
