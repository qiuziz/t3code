import { webview } from '@kit.ArkWeb';
import {
  Descriptor,
  RNComponentContext,
  RNViewBase,
  Tag,
  UITurboModule,
  UITurboModuleContext,
} from '@rnoh/react-native-openharmony';

export const T3_PREVIEW_TUNNEL_NAME: string = 'ViewManagerAdapter_T3PreviewTunnel';

interface TunnelAccessRequestPayload {
  requestId: string;
}

interface TunnelNavigationPayload {
  url: string;
  title: string;
  loading: boolean;
  canGoBack: boolean;
  canGoForward: boolean;
}

interface TunnelLoadErrorPayload {
  code: number;
  description: string;
  url: string;
  cause?: string;
}

interface TunnelScrollPayload {
  y: number;
}

type AccessCallback = (url: string | null) => void;

const pendingAccessRequests: Map<string, AccessCallback> = new Map<string, AccessCallback>();
let nextAccessId: number = 0;

export function requestOriginalTunnelAccess(
  ask: (requestId: string) => void,
  completion: AccessCallback,
): void {
  nextAccessId += 1;
  const requestId = `preview-tunnel-${nextAccessId}`;
  pendingAccessRequests.set(requestId, completion);
  setTimeout((): void => {
    resolveOriginalTunnelAccess(requestId, null);
  }, 15000);
  ask(requestId);
}

export function resolveOriginalTunnelAccess(requestId: string, url: string | null): void {
  const cb = pendingAccessRequests.get(requestId);
  if (cb !== undefined) {
    pendingAccessRequests.delete(requestId);
    cb(url);
  }
}

class OriginalT3PreviewTunnelModule extends UITurboModule {
  public resolveAccess(requestId: string, url: string | null): void {
    resolveOriginalTunnelAccess(
      typeof requestId === 'string' ? requestId : '',
      typeof url === 'string' && url.length > 0 ? url : null,
    );
  }
}

export function createOriginalT3PreviewTunnelModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalT3PreviewTunnelModule(ctx);
}

function isLoopbackUrl(raw: string): boolean {
  const lower = raw.trim().toLowerCase();
  return (
    lower.startsWith('http://localhost') ||
    lower.startsWith('https://localhost') ||
    lower.startsWith('http://127.0.0.1') ||
    lower.startsWith('https://127.0.0.1') ||
    lower.startsWith('http://[::1]')
  );
}

function rewriteLoopbackWithTunnel(originalUrl: string, tunnelBaseUrl: string): string {
  if (!tunnelBaseUrl) return originalUrl;
  if (tunnelBaseUrl.startsWith('http://') || tunnelBaseUrl.startsWith('https://')) {
    const schemeEnd = originalUrl.indexOf('://');
    const pathStart = schemeEnd >= 0 ? originalUrl.indexOf('/', schemeEnd + 3) : -1;
    const suffix = pathStart >= 0 ? originalUrl.slice(pathStart) : '';
    const base = tunnelBaseUrl.endsWith('/') ? tunnelBaseUrl.slice(0, -1) : tunnelBaseUrl;
    return suffix ? `${base}${suffix}` : base;
  }
  return originalUrl;
}

@Component
export struct OriginalTunnelWebView {
  public ctx!: RNComponentContext;
  public tag: Tag = 0;

  @State private topInsetVp: number = 0;
  private controller: webview.WebviewController = new webview.WebviewController();
  private controllerAttached: boolean = false;
  private environmentId: string = '';
  private lastRequestedUrl: string = '';
  private currentUrl: string = 'about:blank';
  private currentTitle: string = '';
  private pendingUrl: string = '';
  private unsubDesc?: () => void;
  private unsubCmd?: () => void;

  private emitNavigation(loading: boolean): void {
    let canBack = false;
    let canForward = false;
    if (this.controllerAttached) {
      try {
        canBack = this.controller.accessBackward();
        canForward = this.controller.accessForward();
      } catch (_e) {
      }
    }
    const payload: TunnelNavigationPayload = {
      url: this.currentUrl,
      title: this.currentTitle,
      loading: loading,
      canGoBack: canBack,
      canGoForward: canForward,
    };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'topNavigationChange', payload);
  }

  private emitLoadError(code: number, description: string, url: string, cause?: string): void {
    const payload: TunnelLoadErrorPayload = {
      code: code,
      description: description,
      url: url,
      cause: cause,
    };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'topLoadError', payload);
  }

  private navigateToUrl(targetUrl: string, forceReload: boolean): void {
    if (!targetUrl || (!forceReload && targetUrl === this.lastRequestedUrl)) {
      return;
    }
    this.lastRequestedUrl = targetUrl;
    if (!this.controllerAttached) {
      this.pendingUrl = targetUrl;
      return;
    }
    if (isLoopbackUrl(targetUrl)) {
      requestOriginalTunnelAccess(
        (requestId: string): void => {
          const req: TunnelAccessRequestPayload = { requestId: requestId };
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'topAccessRequest', req);
        },
        (tunnelUrl: string | null): void => {
          if (!tunnelUrl) {
            this.emitLoadError(
              -1004,
              'Environment preview tunnel is unavailable.',
              targetUrl,
              'environment',
            );
            return;
          }
          const finalUrl = rewriteLoopbackWithTunnel(targetUrl, tunnelUrl);
          this.currentUrl = finalUrl;
          try {
            this.controller.loadUrl(finalUrl);
          } catch (_err) {
            this.emitLoadError(-1, 'Failed to load preview tunnel URL.', targetUrl, 'environment');
          }
        },
      );
      return;
    }
    this.currentUrl = targetUrl;
    try {
      this.controller.loadUrl(targetUrl);
    } catch (_err) {
      this.emitLoadError(-1, 'Failed to load URL.', targetUrl);
    }
  }

  private applyDescriptor(desc: Descriptor | undefined): void {
    const raw = (desc?.rawProps ?? {}) as Record<string, Object>;
    if (typeof raw['environmentId'] === 'string' && this.environmentId.length === 0) {
      this.environmentId = raw['environmentId'] as string;
    }
    if (typeof raw['topInset'] === 'number' && Number.isFinite(raw['topInset'] as number)) {
      this.topInsetVp = Math.max(0, raw['topInset'] as number);
    }
    if (typeof raw['url'] === 'string' && (raw['url'] as string).length > 0) {
      this.navigateToUrl(raw['url'] as string, false);
    }
  }

  aboutToAppear(): void {
    this.applyDescriptor(this.ctx.descriptorRegistry.getDescriptor<Descriptor>(this.tag));
    this.unsubDesc = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(
      this.tag,
      (desc: Descriptor): void => {
        this.applyDescriptor(desc);
      },
    );
    this.unsubCmd = this.ctx.componentCommandReceiver.registerCommandCallback(
      this.tag,
      (command: string, args: Object[]): void => {
        if (command === 'loadUrl' && args.length > 0 && typeof args[0] === 'string') {
          this.navigateToUrl(args[0] as string, true);
          return;
        }
        if (!this.controllerAttached) return;
        try {
          if (command === 'goBack' && this.controller.accessBackward()) {
            this.controller.backward();
          } else if (command === 'goForward' && this.controller.accessForward()) {
            this.controller.forward();
          } else if (command === 'reload') {
            this.controller.refresh();
          }
        } catch (_e) {
        }
      },
    );
  }

  aboutToDisappear(): void {
    this.unsubDesc?.();
    this.unsubCmd?.();
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Web({ src: 'about:blank', controller: this.controller })
        .width('100%')
        .height('100%')
        .padding({ top: this.topInsetVp })
        .javaScriptAccess(true)
        .domStorageAccess(true)
        .onControllerAttached((): void => {
          this.controllerAttached = true;
          if (this.pendingUrl.length > 0) {
            const next = this.pendingUrl;
            this.pendingUrl = '';
            this.navigateToUrl(next, true);
          }
        })
        .onPageBegin((event): void => {
          if (event && typeof event.url === 'string') {
            this.currentUrl = event.url;
          }
          this.emitNavigation(true);
        })
        .onPageEnd((event): void => {
          if (event && typeof event.url === 'string') {
            this.currentUrl = event.url;
          }
          try {
            this.currentTitle = this.controller.getTitle() || this.currentTitle;
          } catch (_e) {
          }
          this.emitNavigation(false);
        })
        .onTitleReceive((event): void => {
          if (event && typeof event.title === 'string') {
            this.currentTitle = event.title;
            this.emitNavigation(false);
          }
        })
        .onErrorReceive((event): void => {
          if (!event) return;
          const req = event.request;
          const err = event.error;
          const url = req ? req.getRequestUrl() : this.currentUrl;
          const code = err ? err.getErrorCode() : -1;
          const desc = err ? err.getErrorInfo() : 'Load error';
          this.emitLoadError(code, desc, url);
        })
        .onScroll((event): void => {
          if (event && typeof event.yOffset === 'number') {
            const payload: TunnelScrollPayload = { y: event.yOffset };
            this.ctx.rnInstance.emitComponentEvent(this.tag, 'topPageScroll', payload);
          }
        })
    }
  }
}
