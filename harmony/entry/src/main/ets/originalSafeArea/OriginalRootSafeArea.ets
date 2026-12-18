import { window } from '@kit.ArkUI';

/**
 * Source-only platform adapter for the pinned RNCSafeAreaContext /
 * RNCSafeAreaProvider ABI. Do not use for nested providers, ordinary pages or
 * before the owned native RN root has a settled, window-owned layout.
 */
export interface OriginalSafeAreaInsets {
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
  readonly left: number;
}
export interface OriginalSafeAreaFrame {
  readonly x: number;
  readonly y: number;
  readonly width: number;
  readonly height: number;
}
export interface OriginalSafeAreaMetrics {
  readonly insets: OriginalSafeAreaInsets;
  readonly frame: OriginalSafeAreaFrame;
  readonly verticalCornerAdaptedInsets: OriginalSafeAreaInsets;
  readonly horizontalCornerAdaptedInsets: OriginalSafeAreaInsets;
}
export interface OriginalSafeAreaConstants {
  readonly initialWindowMetrics?: OriginalSafeAreaMetrics;
}
export type OriginalSafeAreaEventSink = (payload: OriginalSafeAreaMetrics) => void;

interface SafeAreaWindowSample {
  readonly id: number;
  readonly displayId?: number;
  readonly left: number;
  readonly top: number;
  readonly viewportWidth: number;
  readonly viewportHeight: number;
}
interface CapturedRootSafeArea {
  readonly metrics: OriginalSafeAreaMetrics;
  readonly windowX: number;
  readonly windowY: number;
}
interface ClippedAvoidRect {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
}

const MAX_LAYOUT_UNIT: number = 65536;
function boundedPx(value: number): boolean {
  return Number.isSafeInteger(value) && Math.abs(value) <= MAX_LAYOUT_UNIT;
}
function signedVp(value: number): boolean {
  return Number.isFinite(value) && Math.abs(value) <= MAX_LAYOUT_UNIT;
}
function boundedVp(value: number): boolean {
  return Number.isFinite(value) && value >= 0 && value <= MAX_LAYOUT_UNIT;
}

function windowSample(win: window.Window, rootPx: OriginalSafeAreaFrame): SafeAreaWindowSample | null {
  const p: window.WindowProperties = win.getWindowProperties();
  const frame: window.Rect = p.windowRect;
  if (p.isLayoutFullScreen !== true || !Number.isSafeInteger(p.id) || p.id < 0 ||
      !boundedPx(frame.left) || !boundedPx(frame.top) ||
      !boundedPx(frame.width) || !boundedPx(frame.height) ||
      frame.width <= 0 || frame.height <= 0 ||
      !boundedPx(rootPx.x) || !boundedPx(rootPx.y) || !boundedPx(rootPx.width) || !boundedPx(rootPx.height) ||
      rootPx.x < 0 || rootPx.y < 0 || rootPx.width <= 0 || rootPx.height <= 0 ||
      rootPx.x + rootPx.width > frame.width || rootPx.y + rootPx.height > frame.height) {
    return null;
  }
  return { id: p.id, displayId: p.displayId, left: frame.left, top: frame.top,
    viewportWidth: frame.width, viewportHeight: frame.height };
}

function sameWindow(a: SafeAreaWindowSample, b: SafeAreaWindowSample): boolean {
  return a.id === b.id && a.displayId === b.displayId && a.left === b.left && a.top === b.top &&
    a.viewportWidth === b.viewportWidth && a.viewportHeight === b.viewportHeight;
}

function clipped(rect: window.Rect, width: number, height: number): ClippedAvoidRect | null {
  if (!boundedPx(rect.left) || !boundedPx(rect.top) ||
      !boundedPx(rect.width) || !boundedPx(rect.height) || rect.width < 0 || rect.height < 0) {
    throw new Error('Original root avoid area unavailable');
  }
  const left = Math.max(0, rect.left);
  const top = Math.max(0, rect.top);
  const right = Math.min(width, rect.left + rect.width);
  const bottom = Math.min(height, rect.top + rect.height);
  return right > left && bottom > top ? { left, top, right, bottom } : null;
}

function readInsetsPx(win: window.Window, w: number, h: number): OriginalSafeAreaInsets {
  let top = 0;
  let right = 0;
  let bottom = 0;
  let left = 0;
  // Exclude the keyboard/gesture boxes. The shipped original provider's normal
  // status/cutout/navigation insets must not move as the keyboard animates.
  const types: window.AvoidAreaType[] = [window.AvoidAreaType.TYPE_SYSTEM,
    window.AvoidAreaType.TYPE_CUTOUT, window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR];
  for (const type of types) {
    const area: window.AvoidArea = win.getWindowAvoidArea(type);
    // The SDK defines these as window-relative rects; visible is not a UI visibility flag.
    const t = clipped(area.topRect, w, h);
    const r = clipped(area.rightRect, w, h);
    const b = clipped(area.bottomRect, w, h);
    const l = clipped(area.leftRect, w, h);
    if (t !== null) top = Math.max(top, t.bottom);
    if (r !== null) right = Math.max(right, w - r.left);
    if (b !== null) bottom = Math.max(bottom, h - b.top);
    if (l !== null) left = Math.max(left, l.right);
  }
  return { top, right, bottom, left };
}

/** Only accept a non-full native root when every omitted edge is covered
 * by a real system, cutout, or navigation avoid strip in this same window.
 * In that case subtract what ArkUI already consumed; never count it twice. */
function localInsetsPx(
  raw: OriginalSafeAreaInsets, sample: SafeAreaWindowSample, root: OriginalSafeAreaFrame,
): OriginalSafeAreaInsets | null {
  const left = root.x;
  const top = root.y;
  const right = sample.viewportWidth - root.x - root.width;
  const bottom = sample.viewportHeight - root.y - root.height;
  if (left < 0 || top < 0 || right < 0 || bottom < 0 ||
    left > raw.left || top > raw.top || right > raw.right || bottom > raw.bottom) return null;
  return { left: raw.left - left, top: raw.top - top, right: raw.right - right, bottom: raw.bottom - bottom };
}

function equalInsets(a: OriginalSafeAreaInsets, b: OriginalSafeAreaInsets): boolean {
  return a.top === b.top && a.right === b.right && a.bottom === b.bottom && a.left === b.left;
}

/**
 * The future native component supplies its measured window-local viewport in
 * physical pixels and calls publish only after a settled measurement; never
 * sample from the windowSizeChange callback itself. Each instance is tied to
 * one native window generation. No default offsets, permissions or settings.
 */
export class OriginalRootSafeArea {
  private readonly stage: window.WindowStage;
  private readonly ownerIsCurrent: () => boolean;
  private active: boolean = true;
  private emitting: boolean = false;
  private last: OriginalSafeAreaMetrics | null = null;

  constructor(stage: window.WindowStage, ownerIsCurrent: () => boolean) {
    this.stage = stage;
    this.ownerIsCurrent = ownerIsCurrent;
  }

  invalidate(): void {
    this.active = false;
    this.last = null;
  }

  private current(): boolean { return this.active && this.ownerIsCurrent(); }

  private capture(rootPx: OriginalSafeAreaFrame): CapturedRootSafeArea | null {
    try {
      if (!this.current()) return null;
      const win = this.stage.getMainWindowSync();
      const before = windowSample(win, rootPx);
      if (before === null) return null;
      const raw = readInsetsPx(win, before.viewportWidth, before.viewportHeight);
      const local = localInsetsPx(raw, before, rootPx);
      if (!this.current() || local === null) return null;
      const ui = win.getUIContext();
      const width = ui.px2vp(rootPx.width);
      const height = ui.px2vp(rootPx.height);
      const windowX = ui.px2vp(before.left + rootPx.x);
      const windowY = ui.px2vp(before.top + rootPx.y);
      const insets: OriginalSafeAreaInsets = {
        top: ui.px2vp(local.top), right: ui.px2vp(local.right),
        bottom: ui.px2vp(local.bottom), left: ui.px2vp(local.left),
      };
      const latestWin = this.stage.getMainWindowSync();
      const latest = windowSample(latestWin, rootPx);
      if (!this.current() || latest === null || !sameWindow(before, latest) ||
          !equalInsets(raw, readInsetsPx(latestWin, latest.viewportWidth, latest.viewportHeight)) ||
          latestWin.getUIContext().px2vp(rootPx.width) !== width ||
          latestWin.getUIContext().px2vp(rootPx.height) !== height ||
          !this.current() || !signedVp(windowX) || !signedVp(windowY) ||
          !boundedVp(width) || !boundedVp(height) || width <= 0 || height <= 0 ||
          !boundedVp(insets.top) || !boundedVp(insets.right) ||
          !boundedVp(insets.bottom) || !boundedVp(insets.left) ||
          insets.top + insets.bottom >= height || insets.left + insets.right >= width) return null;
      return {
        windowX, windowY,
        metrics: {
          frame: { x: 0, y: 0, width, height },
          insets,
          // 5.11.1 explicitly falls back to the standard insets where an exact
          // rounded-corner extension is unavailable. Do not invent corner data.
          verticalCornerAdaptedInsets: insets, horizontalCornerAdaptedInsets: insets,
        },
      };
    } catch (_error) { return null; }
  }

  sample(rootPx: OriginalSafeAreaFrame): OriginalSafeAreaMetrics | null {
    return this.capture(rootPx)?.metrics ?? null;
  }

  getConstants(rootPx: OriginalSafeAreaFrame): OriginalSafeAreaConstants {
    const result = this.capture(rootPx);
    if (result === null) return {};
    const m = result.metrics;
    // Expo/iOS exports the screen-relative measured provider frame for initial constants. Provider
    // events are in root-local coordinates instead of display coordinates.
    return { initialWindowMetrics: {
      frame: { x: result.windowX, y: result.windowY, width: m.frame.width, height: m.frame.height },
      insets: m.insets, verticalCornerAdaptedInsets: m.verticalCornerAdaptedInsets,
      horizontalCornerAdaptedInsets: m.horizontalCornerAdaptedInsets,
    } };
  }

  publish(rootPx: OriginalSafeAreaFrame, onInsetsChange: OriginalSafeAreaEventSink): boolean {
    if (this.emitting) return false;
    this.emitting = true;
    try {
      const sample = this.sample(rootPx);
      if (sample === null || !this.current()) return false;
      const last = this.last;
      if (last !== null && last.frame.width === sample.frame.width &&
          last.frame.height === sample.frame.height && equalInsets(last.insets, sample.insets)) return false;
      onInsetsChange(sample);
      if (this.current()) this.last = sample;
      return true;
    } catch (_error) { return false; }
    finally { this.emitting = false; }
  }
}
