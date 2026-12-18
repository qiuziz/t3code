/** Native workspace geometry, pinned to iOS 2.5.0 lib/layout.ts:108–169. */
export type FoldWorkspacePosture = 'ordinary' | 'tablet' | 'unknown' | 'cover' | 'inner';
export type FoldWorkspaceMode = 'compact' | 'overlay' | 'columns';

export interface WorkspaceFoldCrease {
  x: number;
  width: number;
  height: number;
}

export interface WorkspaceFoldMetrics {
  width: number;
  height: number;
  safeLeft: number;
  safeRight: number;
  posture: FoldWorkspacePosture;
  crease: WorkspaceFoldCrease | null;
  expandedBreakpoint: boolean;
}

export interface WorkspaceFoldLayout {
  mode: FoldWorkspaceMode;
  sidebarWidth: number;
  sidebarGap: number;
}

export function resolveWorkspaceFoldLayout(input: WorkspaceFoldMetrics): WorkspaceFoldLayout {
  const measured: boolean = Number.isFinite(input.width) && input.width > 0 &&
    Number.isFinite(input.height) && input.height > 0;
  const width: number = measured ? input.width : 840;
  const safeLeft: number = Math.max(0, input.safeLeft);
  const safeRight: number = Math.max(0, input.safeRight);
  const nativeFold: boolean = input.posture === 'inner' && measured;
  let mode: FoldWorkspaceMode = 'compact';
  if (input.posture !== 'cover') {
    if (nativeFold || (measured && input.posture === 'tablet')) {
      if (width - safeLeft - safeRight >= 600) {
        // A confirmed inner display is the Harmony equivalent of the native Duo's hinge.
        // The portrait sidebar floats over the detail, rather than shrinking it.
        mode = nativeFold && width < input.height ? 'overlay' : 'columns';
      }
    } else if (measured ? width >= 720 && input.height >= 600 : input.expandedBreakpoint) {
      mode = 'columns';
    }
  }

  const crease: WorkspaceFoldCrease | null = nativeFold ? input.crease : null;
  if (mode !== 'compact' && crease !== null && Number.isFinite(crease.x) &&
      Number.isFinite(crease.width) && crease.width >= 0 && crease.height >= input.height / 2 &&
      crease.x - safeLeft >= 280 && width - crease.x - crease.width - safeRight >= 320) {
    return {
      mode: mode,
      sidebarWidth: mode === 'overlay' ? crease.x + crease.width / 2 : crease.x,
      sidebarGap: mode === 'columns' ? crease.width : 0,
    };
  }

  return {
    mode: mode,
    sidebarWidth: mode === 'overlay' ? 350 : Math.min(380, Math.max(280, Math.round(width * 0.32))),
    sidebarGap: 0,
  };
}

/** An overlay opens on the list and dismisses when a detail is selected; column preference is separate. */
export function overlaySidebarVisibleOnRoute(hasThread: boolean, hasDraft: boolean): boolean {
  return !hasThread && !hasDraft;
}
