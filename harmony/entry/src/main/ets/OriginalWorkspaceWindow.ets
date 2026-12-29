import { dispatchActiveCompactStackBack } from './originalCompactStack/OriginalCompactStackHost';
import { isDetachedLegacySheetVisible } from './originalLegacyEnvelope/OriginalLegacyEnvelope';
import { materializeOriginalRnohAssets } from './originalExpoVisualAssets/OriginalRnohAssetPaths';
import {
  RNApp, RNInstance, RNInstancesCoordinator, RNPackageContext, RNOHCoreContext,
  RNOHPackage, ResourceJSBundleProvider, AssetRoot, StandardRNOHLogger,
} from '@rnoh/react-native-openharmony';
import { common } from '@kit.AbilityKit';
import { UIUtils, window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { bindQualifiedOriginalRootWindow, createQualifiedOriginalAppPackages } from './OriginalAppNativeGraph';
import { requireOriginalRendererLaunch } from './OriginalRendererLaunchGate';
import { observeOriginalSafeAreaSurface, originalSafeAreaSurfaceId } from './originalSafeArea/fabric/OriginalSafeAreaProvider';
import { OriginalRootSafeArea, OriginalSafeAreaFrame, OriginalSafeAreaMetrics } from './originalSafeArea/OriginalRootSafeArea';

const APP_KEY: string = 'main'; // Expo registerRootComponent in the pinned original entry.
const RESOURCE: string = 't3-original/workspace.runtime.bundle';
const RNOH_CONTEXT: string = 'RNOHCoreContext';
const BOOT_LOG_DOMAIN: number = 0x3201;
const BOOT_LOG_TAG: string = 'T3OriginalRN';

function classifyOriginalBootRejection(error: Object): string {
  if (!(error instanceof Error)) { return 'opaque-native-rejection'; }
  const known: string[] = [
    'original-workspace-owner-revoked', 'original-root-window-is-unqualified',
    'original-root-keyboard-owner-is-unqualified', 'original-root-visibility-owner-is-unqualified',
    'original-workspace-framework-context-unavailable', 'original-workspace-framework-context-not-installed',
    'original-workspace-capabilities-not-admitted', 'original-measured-page-safe-area-unavailable',
  ];
  const message: string = error.message;
  for (let i = 0; i < known.length; i++) {
    if (message === known[i]) { return known[i]; }
  }
  if (message.includes('basic_string') && message.includes('null')) { return 'native-null-string'; }
  if (message.includes('fingerprint') && (message.includes('empty') || message.includes('length'))) {
    return 'native-fingerprint-exception';
  }
  if (message.includes('getWindowName') && message.includes('undefined')) { return 'framework-window-name'; }
  if (message.includes('Turbo Module') || message.includes('TurboModuleRegistry.getEnforcing') ||
    message.includes('NativeModule') && message.includes('not found')) {
    const modules: string[] = ['ExpoModulesCore', 'ExpoApplication', 'ExponentConstants', 'ExpoLinking',
      'ExpoFontLoader', 'ExpoAsset', 'ReanimatedModule', 'RNGestureHandlerModule', 'WorkletsModule',
      'T3HarmonyRendererWorkspace', 'KeyboardController', 'AppState'];
    for (let i = 0; i < modules.length; i++) {
      if (message.includes(modules[i])) { return 'missing-module:' + modules[i]; }
    }
    return 'unknown-native-module';
  }
  if (message.includes('EventEmitter') && message.includes('undefined')) { return 'expo-event-emitter-unavailable'; }
  if (message.includes('rawfile') || message.includes('getRawFileContent')) { return 'embedded-resource-read'; }
  if (message.includes('AppRegistry') || message.includes('has not been registered')) { return 'app-root-not-registered'; }
  if (error instanceof TypeError) { return 'TypeError'; }
  if (error instanceof ReferenceError) { return 'ReferenceError'; }
  if (error instanceof RangeError) { return 'RangeError'; }
  if (error instanceof SyntaxError) { return 'SyntaxError'; }
  return 'framework-error';
}

export interface OriginalWorkspaceOwnerPort {
  // Implemented by the existing selected native owner. No credential/URL enters the surface.
  isCurrent(): boolean;
  createPlatformPackages(context: RNPackageContext): RNOHPackage[];
  prepareRuntime(instance: RNInstance): Promise<boolean>;
  originalContentBecameVisible(): void;
  revokeRendererAccess(): void;
}

export class OriginalWorkspaceSurfaceHandle {
  readonly instance: RNInstance;
  readonly bundle: ResourceJSBundleProvider;
  readonly initialSafeArea: OriginalSafeAreaMetrics;
  constructor(instance: RNInstance, bundle: ResourceJSBundleProvider, initialSafeArea: OriginalSafeAreaMetrics) {
    this.instance = instance;
    this.bundle = bundle;
    this.initialSafeArea = initialSafeArea;
  }
}

let ownerWindow: OriginalWorkspaceWindow | null = null;

/** The original application gets one real .88 RN instance in the original window. */
export class OriginalWorkspaceWindow {
  private readonly ability: common.UIAbilityContext;
  private readonly stage: window.WindowStage;
  private readonly owner: OriginalWorkspaceOwnerPort;
  private stopped: boolean = false;
  private foreground: boolean = true;
  private setup: Promise<OriginalWorkspaceSurfaceHandle | null> | null = null;
  private closing: Promise<void> | null = null;
  private coordinator: RNInstancesCoordinator | null = null;
  private core: RNOHCoreContext | null = null;
  private instance: RNInstance | null = null;
  private releaseWindow: (() => void) | null = null;
  private bootStage: string = 'initial';
  private measuredPage: OriginalSafeAreaFrame | null = null;

  private enterBootStage(stage: string): void {
    this.bootStage = stage;
    hilog.info(BOOT_LOG_DOMAIN, BOOT_LOG_TAG, 'Original bootstrap stage=%{public}s', stage);
  }

  constructor(ability: common.UIAbilityContext, stage: window.WindowStage, owner: OriginalWorkspaceOwnerPort) {
    this.ability = ability;
    this.stage = stage;
    this.owner = owner;
  }

  private current(): boolean {
    return !this.stopped && this.foreground && ownerWindow === this && this.owner.isCurrent();
  }

  private ownsPublishedFrameworkContext(core: RNOHCoreContext): boolean {
    const published = AppStorage.get<RNOHCoreContext>(RNOH_CONTEXT);
    if (published === undefined || published === null) { return false; }
    // AppStorage can return ArkUI's state proxy for the same RNOH context.
    // Compare the actual identities through the public SDK, not the proxy.
    return UIUtils.getTarget<RNOHCoreContext>(published) === UIUtils.getTarget<RNOHCoreContext>(core);
  }

  start(): Promise<OriginalWorkspaceSurfaceHandle | null> {
    if (this.stopped) { return Promise.resolve(null); }
    if (this.setup !== null) { return this.setup.then((surface) => this.current() ? surface : null); }
    requireOriginalRendererLaunch();
    if (ownerWindow !== null || !this.owner.isCurrent() ||
      AppStorage.get<RNOHCoreContext>(RNOH_CONTEXT) !== undefined) {
      return Promise.resolve(null);
    }
    ownerWindow = this;
    this.setup = this.prepare().catch((error: Object): OriginalWorkspaceSurfaceHandle | null => {
      hilog.error(BOOT_LOG_DOMAIN, BOOT_LOG_TAG, 'Original bootstrap failure stage=%{public}s reason=%{public}s',
        this.bootStage, classifyOriginalBootRejection(error));
      throw new Error('original-bootstrap-rejected'); // Same fail-closed root recovery; detail logged only as safe phase/reason.
    });
    return this.setup.then((surface) => this.current() ? surface : null);
  }

  offerOwnedPageViewport(box: OriginalSafeAreaFrame | null): void {
    if (this.current()) { this.measuredPage = box; }
  }

  private async ownedInitialSafeArea(): Promise<OriginalSafeAreaMetrics | null> {
    const publisher = new OriginalRootSafeArea(this.stage, (): boolean => this.current());
    for (let attempt = 0; attempt < 50 && this.current(); attempt++) {
      const measured = this.measuredPage;
      if (measured !== null) {
        const actual = publisher.sample(measured);
        if (actual !== null && this.current()) return actual;
      }
      // Owner/window callbacks stay live, never assume viewport or screen size.
      await new Promise<void>((resolve) => { setTimeout((): void => { resolve(); }, 24); });
    }
    return null;
  }

  private async prepare(): Promise<OriginalWorkspaceSurfaceHandle | null> {
    this.enterBootStage('coordinator-create');
    const coordinator = RNInstancesCoordinator.create({
      logger: new StandardRNOHLogger(),
      uiAbilityContext: this.ability,
      defaultBackPressHandler: (): void => { /* The real original navigator owns inner navigation. */ },
    });
    this.coordinator = coordinator;
    this.enterBootStage('main-window-bind');
    const win = this.stage.getMainWindowSync();
    const props = win.getWindowProperties();
    if (props.windowRect.width <= 0 || props.windowRect.height <= 0 || !this.current()) { return null; }
    coordinator.setMainWindow(win);
    coordinator.postMessageToCpp('WINDOW_ID', props.id);
    coordinator.postMessageToCpp('BUNDLE_CODE_DIR', this.ability.bundleCodeDir);
    coordinator.onWindowSizeChange({ width: props.windowRect.width, height: props.windowRect.height });
    coordinator.onForeground();
    const core = coordinator.getRNOHCoreContext();
    this.core = core;
    this.enterBootStage('rn-instance-register');
    const instance = await core.createAndRegisterRNInstance({
      name: 'T3OriginalWorkspace',
      createRNPackages: (context: RNPackageContext): RNOHPackage[] => {
        if (!this.current()) { throw new Error('original-workspace-owner-revoked'); }
        return createQualifiedOriginalAppPackages(context).concat(this.owner.createPlatformPackages(context));
      },
      fontResourceByFontFamily: {},
      enableDebugger: false,
    });
    this.instance = instance; // Capture late ownership for teardown before checking generation.
    if (!this.current()) { return null; }
    this.enterBootStage('owner-window-input-bind');
    this.releaseWindow = bindQualifiedOriginalRootWindow(instance, this.stage, () => this.current(), (): void => {
      if (this.current()) { this.owner.originalContentBecameVisible(); }
    });
    this.enterBootStage('owner-runtime-prepare');
    if (!await this.owner.prepareRuntime(instance) || !this.current()) { return null; }
    this.enterBootStage('framework-context-publish');
    if (AppStorage.get<RNOHCoreContext>(RNOH_CONTEXT) !== undefined) {
      throw new Error('original-workspace-framework-context-unavailable');
    }
    AppStorage.setOrCreate<RNOHCoreContext>(RNOH_CONTEXT, core);
    if (!this.ownsPublishedFrameworkContext(core)) {
      throw new Error('original-workspace-framework-context-not-installed');
    }
    this.enterBootStage('embedded-resource-provider');
    const materializedAssetRoot: string | null = materializeOriginalRnohAssets(this.ability);
    const assetRoot: AssetRoot = materializedAssetRoot !== null
      ? { type: 'file', path: materializedAssetRoot }
      : { type: 'rawfile', path: 't3-original/assets' };
    const bundle = new ResourceJSBundleProvider(this.ability.resourceManager, RESOURCE, [APP_KEY], assetRoot);
    this.enterBootStage('native-page-initial-safe-area');
    const seed = await this.ownedInitialSafeArea();
    if (seed === null || !this.current()) throw new Error('original-measured-page-safe-area-unavailable');
    this.enterBootStage('native-page-initial-safe-area-admitted');
    this.enterBootStage('original-js-bundle-load');
    await instance.runJSBundle(bundle);
    this.enterBootStage('original-js-bundle-status');
    if (!this.current() || instance.getBundleExecutionStatus(bundle.getURL()) !== 'DONE') { return null; }
    // Executable bundle, not visibility. The native slot callback reports mounted content later.
    const mountSeed = await this.ownedInitialSafeArea();
    if (mountSeed === null || !this.current()) throw new Error('original-measured-page-safe-area-unavailable');
    return new OriginalWorkspaceSurfaceHandle(instance, bundle, mountSeed);
  }

  onForeground(): void {
    if (this.stopped || ownerWindow !== this || !this.owner.isCurrent()) { return; }
    this.foreground = true;
    this.coordinator?.onForeground();
  }

  onBackPress(): boolean {
    if (!this.current() || this.instance === null || this.core === null ||
      !this.ownsPublishedFrameworkContext(this.core)) { return false; }
    if (isDetachedLegacySheetVisible()) {
      this.core.dispatchBackPress();
      return true;
    }
    if (dispatchActiveCompactStackBack()) {
      return true;
    }
    // Official .88 API. This private coordinator has exactly the original root instance.
    this.core.dispatchBackPress();
    return true;
  }

  onBackground(): void {
    this.foreground = false;
    if (!this.stopped && ownerWindow === this) { this.coordinator?.onBackground(); }
  }

  onResize(size: window.Size): void {
    if (this.current()) { this.coordinator?.onWindowSizeChange(size); }
  }

  close(): Promise<void> {
    if (this.closing !== null) { return this.closing; }
    this.stopped = true;
    this.measuredPage = null;
    if (ownerWindow !== this) { return Promise.resolve(); }
    // In case the owner claims a failed revoke, still tear down this renderer.
    let revokeFailed: boolean = false;
    try { this.owner.revokeRendererAccess(); } catch { revokeFailed = true; }
    this.closing = this.finish(revokeFailed);
    return this.closing;
  }

  private async finish(revokeFailed: boolean): Promise<void> {
    try { if (this.setup !== null) { await this.setup; } } catch { /* late handles still require disposal */ }
    this.releaseWindow?.();
    this.releaseWindow = null;
    if (this.core !== null && this.instance !== null) {
      await this.core.destroyAndUnregisterRNInstance(this.instance);
    }
    this.coordinator?.onDestroy();
    if (this.core !== null && this.ownsPublishedFrameworkContext(this.core)) {
      AppStorage.delete(RNOH_CONTEXT);
      if (AppStorage.get<RNOHCoreContext>(RNOH_CONTEXT) !== undefined) {
        throw new Error('original-workspace-framework-context-retained');
      }
    }
    // No second local instance is admitted after uncertain cleanup.
    if (revokeFailed) { throw new Error('original-workspace-owner-revoke-unconfirmed'); }
    if (ownerWindow === this) { ownerWindow = null; }
  }
}

/** Root content only: all view/route layout comes from the original JS bundle. */
@Component
export struct OriginalWorkspaceSurface {
  @Require public surface!: OriginalWorkspaceSurfaceHandle;
  build() {
    Stack() {
      RNApp({
        rnInstanceConfig: { rnInstance: this.surface.instance },
        appKey: APP_KEY,
        jsBundleProvider: this.surface.bundle,
        initialProps: { t3OriginalOwnedInitialSafeArea: JSON.stringify(this.surface.initialSafeArea) },
      })
        .width('100%')
        .height('100%')
    }
      .id(originalSafeAreaSurfaceId(this.surface.instance))
      .width('100%')
      .height('100%')
      .onAreaChange((_previous: Area, laidOut: Area): void => {
        observeOriginalSafeAreaSurface(this.surface.instance, this.getUIContext(), laidOut);
      })
  }
}
