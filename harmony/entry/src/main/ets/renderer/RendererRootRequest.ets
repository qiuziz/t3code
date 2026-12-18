import { common } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { RendererWindowScope } from './RendererWindowScope';

/** Keeps the ArkTS cold launcher independent of the RN native imports. */
export interface RendererRootEffects {
  resize(size: window.Size): void;
  onForeground(backgroundMs: number): void;
  onBackground(): void;
  close(): void;
}

let pendingRoot: RendererRootRequest | null = null;

/** Native one-use handoff. No LocalStorage proxy, capability, message or credential. */
export function reserveRendererRoot(request: RendererRootRequest): boolean {
  if (pendingRoot !== null || !request.scope.isCurrent()) { return false; }
  pendingRoot = request;
  return true;
}

export function claimRendererRoot(): RendererRootRequest | null {
  const request = pendingRoot;
  pendingRoot = null;
  if (request !== null && request.scope.isCurrent()) { return request; }
  request?.close();
  return null;
}

export class RendererRootRequest {
  readonly scope: RendererWindowScope;
  readonly context: common.UIAbilityContext;
  readonly mainWindow: window.Window;
  readonly stage: window.WindowStage;
  private live: boolean = true;
  private effects: RendererRootEffects | null = null;

  constructor(scope: RendererWindowScope, context: common.UIAbilityContext, mainWindow: window.Window, stage: window.WindowStage) {
    this.scope = scope;
    this.context = context;
    this.mainWindow = mainWindow;
    this.stage = stage;
  }

  attach(effects: RendererRootEffects): boolean {
    if (!this.live || !this.scope.isCurrent() || this.effects !== null) { return false; }
    this.effects = effects;
    return true;
  }
  resize(size: window.Size): void { this.effects?.resize(size); }
  onForeground(backgroundMs: number): void { this.effects?.onForeground(backgroundMs); }
  onBackground(): void { this.effects?.onBackground(); }
  close(): void {
    this.live = false;
    if (pendingRoot === this) { pendingRoot = null; }
    this.effects?.close();
    this.effects = null;
  }
}
