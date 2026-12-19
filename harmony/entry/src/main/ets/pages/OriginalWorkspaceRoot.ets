import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { OriginalWorkspaceSurface, OriginalWorkspaceSurfaceHandle, OriginalWorkspaceWindow } from '../OriginalWorkspaceWindow';
import { IosTheme } from './components/IosTheme';
import { OriginalWorkspaceOwner } from '../renderer/OriginalWorkspaceOwner';
import { claimRendererRoot, RendererRootEffects, RendererRootRequest } from '../renderer/RendererRootRequest';
import { currentRendererWindowScope } from '../renderer/RendererWindowScope';
import { measureOriginalOwnedPageViewport } from '../originalSafeArea/fabric/OriginalSafeAreaProvider';

const LOG_DOMAIN: number = 0x3201;
const LOG_TAG: string = 'T3OriginalRN';
const STARTUP_TIMEOUT_MS: number = 35000;
const PAGE_VIEWPORT_ID: string = 't3-original-owned-page-viewport';

class OriginalRootWindowEffects implements RendererRootEffects {
  private readonly root: OriginalWorkspaceWindow;
  private readonly owner: OriginalWorkspaceOwner;

  constructor(root: OriginalWorkspaceWindow, owner: OriginalWorkspaceOwner) {
    this.root = root;
    this.owner = owner;
  }

  resize(size: window.Size): void { this.root.onResize(size); }
  onForeground(backgroundMs: number): void { this.root.onForeground(); this.owner.onForeground(backgroundMs); }
  onBackground(): void { this.root.onBackground(); }
  close(): void { void this.root.close().catch((): void => {}); }
}

@Entry
@Component
struct OriginalWorkspaceRoot {
  private request: RendererRootRequest | null = null;
  private owner: OriginalWorkspaceOwner | null = null;
  private root: OriginalWorkspaceWindow | null = null;
  // Don't pass an authority instance through @StorageProp or a deep copy.
  private surface: OriginalWorkspaceSurfaceHandle | null = null;
  private live: boolean = false;
  private timeout: number = -1;
  private pending: number = -1;
  @State private mounted: boolean = false;
  @State private failed: boolean = false;
  @State private recoveryReady: boolean = false;
  @State private recoveryMessage: string = '';

  aboutToAppear(): void {
    this.live = true;
    const request = claimRendererRoot();
    this.request = request;
    if (request === null || !request.scope.isCurrent()) { void this.recoverableFailure('request-unavailable'); return; }
    try {
      const owner = new OriginalWorkspaceOwner(request.scope, request.context);
      const root = new OriginalWorkspaceWindow(request.context, request.stage, owner);
      this.owner = owner;
      this.root = root;
      if (!request.attach(new OriginalRootWindowEffects(root, owner))) { void this.recoverableFailure('attach-rejected'); return; }
      this.timeout = setTimeout((): void => {
        if (this.live && !owner.frameReady()) { void this.recoverableFailure('native-first-frame-timeout'); }
      }, STARTUP_TIMEOUT_MS);
      this.pending = setInterval((): void => {
        if (this.live && owner.frameReady()) {
          this.cancelChecks();
          hilog.info(LOG_DOMAIN, LOG_TAG, 'Original native content slot became visible');
        }
      }, 100);
      void root.start().then((surface: OriginalWorkspaceSurfaceHandle | null): void => {
        if (!this.live || this.failed || !request.scope.isCurrent()) { return; }
        if (surface === null) { void this.recoverableFailure('embedded-bundle-or-window-unavailable'); return; }
        this.surface = surface;
        this.mounted = true;
      }).catch((): void => { void this.recoverableFailure('native-or-javascript-initialization-failed'); });
    } catch {
      void this.recoverableFailure('owner-construction-rejected');
    }
  }

  private cancelChecks(): void {
    if (this.timeout >= 0) { clearTimeout(this.timeout); this.timeout = -1; }
    if (this.pending >= 0) { clearInterval(this.pending); this.pending = -1; }
  }

  aboutToDisappear(): void {
    this.live = false;
    this.cancelChecks();
    this.mounted = false;
    this.surface = null;
    this.request?.close();
    if (this.request === null) { void this.root?.close().catch((): void => {}); }
  }

  onBackPress(): boolean {
    return this.root?.onBackPress() ?? false;
  }

  private async recoverableFailure(stage: string): Promise<void> {
    if (!this.live || this.failed) { return; }
    this.failed = true;
    this.cancelChecks();
    this.mounted = false;
    this.surface = null;
    hilog.warn(LOG_DOMAIN, LOG_TAG, 'Original root rejected at %{public}s', stage);
    const scope = this.request?.scope ?? currentRendererWindowScope();
    // Persist the fail-closed boot state before waiting for an unresolved native setup.
    const saved = await scope?.sealRnFailure() ?? false;
    if (!this.live) { return; }
    this.owner?.revokeRendererAccess();
    void this.root?.close().catch((): void => {});
    this.recoveryReady = saved;
  }

  private async restartInArkts(): Promise<void> {
    const scope = this.request?.scope ?? currentRendererWindowScope();
    if (!this.recoveryReady || scope === null || !scope.isCurrent()) {
      this.recoveryMessage = '请关闭后重新打开应用。';
      return;
    }
    const result = await scope.restart('arkts', () => Promise.resolve(true),
      () => this.live && AppStorage.get<boolean>('t3AppForeground') === true);
    if (this.live && result.status !== 'restart-requested') {
      this.recoveryMessage = '系统未接受重启，请关闭后重新打开应用。';
    }
  }

  build() {
    Column() {
      if (this.failed) {
        Column({ space: 16 }) {
          Text('原版 RN 未能启动。').fontSize(18).fontColor(IosTheme.FOREGROUND);
          Text('从通知、链接或分享进入的，请切回后重新打开。').fontSize(14).fontColor(IosTheme.FOREGROUND_MUTED);
          Button('重启到 ArkTS').id('t3-original-recover').onClick((): void => { void this.restartInArkts(); });
          if (this.recoveryMessage.length > 0) { Text(this.recoveryMessage).fontSize(15); }
        }.width('100%').layoutWeight(1).justifyContent(FlexAlign.Center);
      } else if (this.mounted && this.surface !== null) {
        OriginalWorkspaceSurface({ surface: this.surface });
      } else {
        Text('正在启动原版 T3…').id('t3-original-starting')
          .fontSize(16).fontColor(IosTheme.FOREGROUND);
      }
    }.id(PAGE_VIEWPORT_ID)
      .width('100%').height('100%').justifyContent(FlexAlign.Center).backgroundColor(IosTheme.SCREEN_BG)
      .onAreaChange((_previous: Area, laidOut: Area): void => {
        if (!this.live || this.failed || !this.request?.scope.isCurrent()) return;
        const root = this.root;
        if (root === null) return;
        const viewport = measureOriginalOwnedPageViewport(this.getUIContext(), PAGE_VIEWPORT_ID, laidOut);
        root.offerOwnedPageViewport(viewport);
        // Page viewport is the real laid-out window (vp). LayoutMetrics reads this so a
        // floating-window / fold resize republishes metrics even when the RN subtree
        // does not relayout until the next interaction.
        const pageW = Number(laidOut.width);
        const pageH = Number(laidOut.height);
        if (Number.isFinite(pageW) && Number.isFinite(pageH) && pageW > 0 && pageH > 0) {
          const w = Math.round(pageW);
          const h = Math.round(pageH);
          if (AppStorage.get<number>("t3OriginalOwnedPageWidthVp") !== w) {
            AppStorage.setOrCreate("t3OriginalOwnedPageWidthVp", w);
          }
          if (AppStorage.get<number>("t3OriginalOwnedPageHeightVp") !== h) {
            AppStorage.setOrCreate("t3OriginalOwnedPageHeightVp", h);
          }
        }
        // A real onAreaChange is required; defer one re-read if ArkUI has not
        // yet attached this node when the callback is first delivered.
        if (viewport === null) setTimeout((): void => {
          if (this.live && !this.failed && this.root === root && this.request?.scope.isCurrent()) {
            root.offerOwnedPageViewport(measureOriginalOwnedPageViewport(this.getUIContext(), PAGE_VIEWPORT_ID, laidOut));
          }
        }, 0);
      });
  }
}
