// Harmony boundary for the pinned 1.23.0 client. No JS, session, or global
// event substitutions. Attach exactly once, only to the original renderer.
import { window, KeyboardAvoidMode } from '@kit.ArkUI';
import { ConfigurationConstant } from '@kit.AbilityKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import inputMethod from '@ohos.inputMethod';
import { RNInstance, RNOHPackage, UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

import { subscribeKeyboardSignals, Focus, Group } from './KeyboardSignals';

const eventPrefix = 'KeyboardController::';
const channel = 'T3Keyboard::';
class RootLease {
  readonly win: window.Window;
  readonly current: () => boolean;
  stop: (() => void) | undefined = undefined;
  constructor(win: window.Window, current: () => boolean) {
    this.win = win;
    this.current = current;
  }
}
const windows: Map<RNInstance, RootLease> = new Map<RNInstance, RootLease>();
const bound: WeakSet<RNInstance> = new WeakSet<RNInstance>();

export function bindOriginalKeyboardWindow(instance: RNInstance, stage: window.WindowStage,
  current: () => boolean): (() => void) | null {
  if (bound.has(instance)) return null;
  try {
    if (!current()) return null;
    const win = stage.getMainWindowSync();
    const lease = new RootLease(win, current);
    windows.set(instance, lease);
    bound.add(instance);
    return (): void => {
      if (windows.get(instance) !== lease) return;
      windows.delete(instance);
      lease.stop?.();
      lease.stop = undefined;
    };
  } catch (_e) { return null; }
}

interface KeyboardConstants {
  keyboardBorderRadius: number;
}
interface Motion {
  tag: number;
  height: number;
  duration: number;
  start: boolean;
}
interface Dimensions {
  width: number;
  height: number;
}
interface KeyboardEvent {
  height: number;
  duration: number;
  timestamp: number;
  target: number;
  type: string;
  appearance: string;
}

function detach(stops: Array<() => void>): void {
  while (stops.length) {
    try { stops.pop()?.(); } catch (_e) { /* other registrations still own their individual disposers */ }
  }
}

class OriginalKeyboardController extends UITurboModule {
  private readonly lease: RootLease;
  private readonly win: window.Window;
  private readonly stops: Array<() => void> = [];
  private readonly cppStops: Array<() => void> = [];
  private live: boolean = true;
  private tag: number = -1;
  private count: number = 0;
  private generation: number = 0;
  private focus: number = -1;
  private inputType: string = 'default';
  private observed: number = -1;
  private recheck: boolean = false;
  private will: number = -1;
  private duration: number = 0;
  private width: number = -1;
  private height: number = -1;
  private timer: number = -1;
  private settleTimer: number = -1;
  private prior: KeyboardAvoidMode | undefined = undefined;
  private claimed: KeyboardAvoidMode | undefined = undefined;
  private resizeCount: number = 0;
  private mode: number = 0;
  private controller: inputMethod.InputMethodController | undefined = undefined;

  constructor(ctx: UITurboModuleContext) {
    super(ctx);
    const lease = windows.get(ctx.rnInstance);
    if (!lease || !lease.current() || lease.stop) throw new Error('Missing original keyboard window owner');
    this.lease = lease;
    this.win = lease.win;
    lease.stop = (): void => this.dispose();
    this.cppStops.push(subscribeKeyboardSignals(ctx.rnInstance,
      (info: Focus): void => {
        if (!this.active()) return;
        this.focus = info.target;
        this.inputType = info.type;
      },
      (): void => {
        if (this.active()) this.ctx.rnInstance.emitDeviceEvent(eventPrefix + 'layoutDidSynchronize', {});
      },
      (payload: Group): void => {
        if (this.active()) this.ctx.rnInstance.emitDeviceEvent(eventPrefix + 'focusDidSet', payload);
      }));
  }

  private owns(): boolean {
    try { return this.live && windows.get(this.ctx.rnInstance) === this.lease && this.lease.current(); }
    catch (_e) { return false; }
  }
  private active(): boolean { return this.tag > 0 && this.owns(); }

  getConstants(): KeyboardConstants {
    // Same no-radius contract as the native Harmony IME. This is not an iOS shape estimate.
    return { keyboardBorderRadius: 0 };
  }
  addListener(name: string): void {
    if (this.owns() && name.startsWith(eventPrefix)) this.count += 1;
  }
  removeListeners(count: number): void {
    if (Number.isSafeInteger(count) && count > 0) this.count = Math.max(0, this.count - count);
  }

  // Called by the original provider effect. Warm the real IME controller,
  // not a hidden focused input, and reconcile a keyboard that was already up.
  preload(): void {
    if (!this.owns()) return;
    try { this.controller = inputMethod.getController(); }
    catch (_e) { this.ctx.logger.warn('IME controller is unavailable for preload'); }
    this.schedule();
  }
  dismiss(keepFocus: boolean, _animated: boolean): void {
    if (!this.active()) return;
    this.dismissCurrent(keepFocus, this.generation);
  }
  private async dismissCurrent(keepFocus: boolean, generation: number): Promise<void> {
    try {
      if (!this.active() || !this.win.isWindowShowing() || !this.win.isFocused()) return;
      const controller = this.controller ?? inputMethod.getController();
      if (keepFocus) await controller.hideTextInput();
      else await controller.stopInputSession();
    } catch (_e) { this.ctx.logger.warn('Requested keyboard dismissal was not confirmed'); }
    // A request is not proof that the keyboard hid. module.ts resolves on didHide only.
    if (this.active() && generation === this.generation) this.schedule();
  }
  setInputMode(mode: number): void {
    if (!this.owns()) return;
    const adjust = mode & 48;
    if (adjust === 16) this.resizeCount++;
    this.mode = adjust;
    this.applyAvoidance();
  }
  setDefaultMode(): void {
    if (!this.owns()) return;
    this.resizeCount = Math.max(0, this.resizeCount - 1);
    this.mode = this.resizeCount > 0 ? 16 : 0;
    this.applyAvoidance();
  }
  private applyAvoidance(): void {
    if (!this.active() || deviceInfo.sdkApiVersion < 14) return;
    // The original animated view owns the height; do not shrink the entire
    // root a second time when its hooks request Android ADJUST_RESIZE.
    const next = this.mode === 32 ? KeyboardAvoidMode.OFFSET : KeyboardAvoidMode.NONE;
    try {
      const ui = this.win.getUIContext();
      const before = ui.getKeyboardAvoidMode();
      if (this.claimed !== undefined && before !== this.claimed) return;
      if (this.prior === undefined) this.prior = before;
      if (before !== next) ui.setKeyboardAvoidMode(next);
      this.claimed = next;
    } catch (_e) { this.ctx.logger.warn('Cannot take ownership of this window keyboard avoidance'); }
  }
  setFocusTo(direction: string): void {
    if (this.active() && (direction === 'next' || direction === 'prev')) {
      this.ctx.rnInstance.postMessageToCpp(channel + 'setFocusTo', direction);
    }
  }
  setTranslucent(translucent: boolean): void {
    if (this.active()) this.ctx.rnInstance.postMessageToCpp(channel + 'setKeyboardAppearanceImmersive', translucent);
  }

  // C++ calls this directly. Status/navigation translucency and edge-to-edge
  // stay under the single host's safe-area/system-bar owner, never a last window.
  setObserver(enabled: boolean, tag: number, _status: boolean, _navigation: boolean, _edge: boolean): void {
    if (!Number.isSafeInteger(tag) || tag <= 0 || !this.owns()) return;
    if (!enabled) {
      if (this.tag === tag) this.stop();
      return;
    }
    if (this.tag === tag) { this.schedule(); return; }
    if (this.tag > 0) throw new Error('Nested original KeyboardProvider is not supported');
    this.tag = tag;
    const generation = ++this.generation;
    const win = this.win;
    const pulse = (): void => { if (generation === this.generation) this.schedule(); };
    const show = (info: window.KeyboardInfo): void => {
      if (generation === this.generation) this.predict(info, true);
    };
    const hide = (info: window.KeyboardInfo): void => {
      if (generation === this.generation) this.predict(info, false);
    };
    try {
      win.on('keyboardHeightChange', pulse);
      this.stops.push(() => win.off('keyboardHeightChange', pulse));
      win.on('avoidAreaChange', pulse);
      this.stops.push(() => win.off('avoidAreaChange', pulse));
      win.on('windowSizeChange', pulse);
      this.stops.push(() => win.off('windowSizeChange', pulse));
    } catch (_e) {
      this.stop();
      throw new Error('Cannot observe keyboard on the original renderer window');
    }
    if (deviceInfo.sdkApiVersion >= 20 && canIUse('SystemCapability.Window.SessionManager')) {
      try {
        win.on('keyboardWillShow', show);
        this.stops.push(() => win.off('keyboardWillShow', show));
        win.on('keyboardWillHide', hide);
        this.stops.push(() => win.off('keyboardWillHide', hide));
      } catch (_e) { this.ctx.logger.warn('Using confirmed keyboard measurements for missing will events'); }
    }
    this.applyAvoidance();
    this.schedule();
  }

  private schedule(): void {
    if (!this.active() || this.timer >= 0) return;
    const generation = this.generation;
    this.timer = setTimeout(() => {
      if (generation !== this.generation) return;
      this.timer = -1;
      this.measure(false);
    }, 0);
  }
  private predict(info: window.KeyboardInfo, showing: boolean): void {
    if (!this.active()) return;
    let predicted = 0;
    try {
      if (showing) predicted = this.win.getUIContext().px2vp(info.endRect.height);
    } catch (_e) { return; }
    if (!Number.isFinite(predicted) || predicted < 0 || showing && predicted === 0) return;
    const duration = info.config?.duration;
    this.duration = info.animated !== false && duration !== undefined && Number.isFinite(duration) &&
      duration >= 0 && duration <= 10000 ? Math.round(duration) : 0;
    this.will = predicted;
    this.emit(showing ? 'keyboardWillShow' : 'keyboardWillHide', predicted, this.duration);
    this.motion(predicted, this.duration, true);
    // If the animation was canceled, restore the measured state instead of
    // leaving useKeyboardState stuck open on the prediction.
    if (this.settleTimer >= 0) clearTimeout(this.settleTimer);
    const generation = this.generation;
    this.settleTimer = setTimeout(() => {
      if (generation !== this.generation) return;
      this.settleTimer = -1;
      this.measure(true);
    }, this.duration + 100);
  }
  private measure(settle: boolean): void {
    if (!this.active()) return;
    try {
      const ui = this.win.getUIContext();
      const frame = this.win.getWindowProperties().windowRect;
      const width = Math.fround(ui.px2vp(frame.width));
      const height = Math.fround(ui.px2vp(frame.height));
      if (!Number.isFinite(width) || !Number.isFinite(height) || width <= 0 || height <= 0) return;
      if (width !== this.width || height !== this.height) {
        this.width = width;
        this.height = height;
        const resize: Dimensions = { width, height };
        this.ctx.rnInstance.emitDeviceEvent(eventPrefix + 'windowDidResize', resize);
      }
      const area = this.win.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect;
      if (!Number.isFinite(area.height) || area.height < 0 || area.height > frame.height) return;
      const vp = Math.fround(ui.px2vp(area.height));
      if (!Number.isFinite(vp) || vp < 0) return;
      if (!settle && this.will >= 0 && (vp > 0) !== (this.will > 0)) return;
      if (vp === this.observed && this.will < 0 && !this.recheck) return;
      this.recheck = false;
      const was = this.observed;
      this.observed = vp;
      const matchingWill = this.will >= 0 && (vp > 0) === (this.will > 0);
      const canceled = this.will >= 0 && !matchingWill;
      const duration = matchingWill ? this.duration : 0;
      this.will = -1;
      this.duration = 0;
      if (this.settleTimer >= 0) clearTimeout(this.settleTimer);
      this.settleTimer = -1;
      if (!matchingWill && (canceled || (was > 0) !== (vp > 0))) {
        this.emit(vp > 0 ? 'keyboardWillShow' : 'keyboardWillHide', vp, 0);
      }
      if (was < 0 && vp === 0 && !matchingWill && !canceled) return;
      this.emit(vp > 0 ? 'keyboardDidShow' : 'keyboardDidHide', vp, duration);
      this.motion(vp, duration, false);
      if (!vp) { this.focus = -1; this.inputType = 'default'; }
    } catch (_e) { this.ctx.logger.warn('Dropped invalid keyboard measurement'); }
  }
  private motion(height: number, duration: number, start: boolean): void {
    const motion: Motion = { tag:this.tag, height, duration, start };
    this.ctx.rnInstance.postMessageToCpp(channel + 'motion', motion);
  }
  private emit(event: string, height: number, duration: number): void {
    if (!this.active() || !this.count) return;
    const mode = this.ctx.uiAbilityContext.config.colorMode;
    const appearance = mode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK ? 'dark' :
      mode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT ? 'light' : 'default';
    const value: KeyboardEvent = { height, duration, target:this.focus, type:this.inputType,
      timestamp:Date.now(), appearance };
    this.ctx.rnInstance.emitDeviceEvent(eventPrefix + event, value);
  }
  private stop(): void {
    ++this.generation;
    this.tag = -1;
    if (this.timer >= 0) clearTimeout(this.timer);
    if (this.settleTimer >= 0) clearTimeout(this.settleTimer);
    this.timer = this.settleTimer = -1;
    detach(this.stops);
    if (this.claimed !== undefined && this.prior !== undefined) {
      try {
        const ui = this.win.getUIContext();
        if (ui.getKeyboardAvoidMode() === this.claimed) ui.setKeyboardAvoidMode(this.prior);
      } catch (_e) { this.ctx.logger.warn('Original keyboard window has been destroyed'); }
    }
    this.claimed = this.prior = undefined;
    this.will = this.focus = this.width = this.height = -1;
    this.duration = 0;
    this.inputType = 'default';
    // Keep the previous measured height to repair a missed hide on reenable.
    this.recheck = this.observed > 0;
  }
  private dispose(): void {
    if (!this.live) return;
    this.live = false;
    this.stop();
    detach(this.cppStops);
    this.controller = undefined;
  }
  __onDestroy__(): void {
    this.dispose();
    this.lease.stop = undefined;
    super.__onDestroy__();
  }
}

export class OriginalKeyboardPackage extends RNOHPackage {
  override getUITurboModuleFactoryByNameMap(): Map<string, (ctx: UITurboModuleContext) => UITurboModule | null> {
    const factories = new Map<string, (ctx: UITurboModuleContext) => UITurboModule | null>();
    factories.set('KeyboardController', (ctx: UITurboModuleContext) => new OriginalKeyboardController(ctx));
    return factories;
  }
}
