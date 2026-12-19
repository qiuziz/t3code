// The original iOS wrapper's measured content is retained. These are only
// bounds for the native Harmony title row, not fold or UIKit material logic.
export const CONTROL_VP = 44;
export const HORIZONTAL_MARGIN_VP = 16;
export const TOP_ROW_VP = 52;

export interface HeaderRowInput {
  tag: number;
  owner: number;
  component: string;
  placement: string;
  title: string;
  hasReactChild: boolean;
  actualWidth: number;
  actualHeight: number;
  reactsToPress: boolean;
  disabled: boolean;
  hasIcon: boolean;
  hasMenu: boolean;
  searches: boolean;
  spacerSizing: string;
  spacerWidth: number;
}

export interface HeaderPlan {
  left: number;
  middle: number;
  right: number;
  margin: number;
  back: number;
}

export function classifiesHeaderRow(config: number, input: HeaderRowInput): string {
  if (config <= 0 || !Number.isSafeInteger(config) || input.tag <= 0 || !Number.isSafeInteger(input.tag) ||
    input.tag === config || input.owner !== config) return 'foreign';
  const side = input.placement === 'leading' || input.placement === 'trailing';
  const center = input.placement === 'title' || input.placement === 'subtitle';
  if (!side && !center) return 'not-supported';
  if (input.component === 'RNSStackHeaderItemSpacerIOS') {
    if (!side) return 'not-supported';
    if (input.spacerSizing === 'flexible') return 'flexible';
    if (input.spacerSizing === 'fixed' && Number.isFinite(input.spacerWidth) && input.spacerWidth >= 0) return 'fixed';
    return 'not-supported';
  }
  if (input.component !== 'RNSStackHeaderItemIOS') return 'not-supported';
  if (input.hasReactChild) {
    return input.actualWidth > 0 && input.actualHeight > 0 &&
      Number.isFinite(input.actualWidth) && Number.isFinite(input.actualHeight) ? 'react' : 'pending';
  }
  if (!side) return 'not-supported';
  if (input.title.trim().length === 0 && !input.hasIcon && !input.searches) return 'not-supported';
  if (input.hasMenu) return 'menu';
  if (input.reactsToPress || input.disabled || input.searches) return 'button';
  return 'not-supported';
}

export function headerPressAllowed(input: HeaderRowInput, config: number, routeIsCurrent: boolean): boolean {
  return routeIsCurrent && classifiesHeaderRow(config, input) === 'button' && input.reactsToPress && !input.disabled;
}

export function layoutHeaderRow(width: number, leftDesired: number, rightDesired: number,
  backShown: boolean, hasCenter: boolean): HeaderPlan | null {
  if (!Number.isFinite(width) || width <= 0 || width > 32768 || !Number.isFinite(leftDesired) ||
    !Number.isFinite(rightDesired) || leftDesired < 0 || rightDesired < 0) return null;
  const back = backShown ? Math.min(CONTROL_VP, width) : 0;
  const margin = Math.min(HORIZONTAL_MARGIN_VP, Math.max(0, (width - back) / 2));
  const inner = Math.max(0, width - margin * 2 - back);
  const centerMinimum = hasCenter ? Math.min(CONTROL_VP, inner) : 0;
  const sideBudget = Math.max(0, inner - centerMinimum);
  const total = leftDesired + rightDesired;
  let left = leftDesired;
  let right = rightDesired;
  if (total > sideBudget) {
    // Preserve trailing action icons (search / compose) first so compact headers never clip off the right edge.
    right = Math.min(rightDesired, sideBudget);
    left = Math.min(leftDesired, Math.max(0, sideBudget - right));
  }
  return {left: left, right: right, middle: Math.max(0, inner - (left + right)), margin: margin, back: back};
}

export function headerBackAvailable(hidden: boolean, backHidden: boolean, depth: number, ownerIsCurrent: boolean): boolean {
  // A Split detail's first local route does not itself prove a pop target.
  return !hidden && !backHidden && depth > 1 && ownerIsCurrent;
}
