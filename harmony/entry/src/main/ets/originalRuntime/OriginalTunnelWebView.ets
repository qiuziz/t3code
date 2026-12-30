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
  pageColor: string;
}

interface TunnelLoadErrorPayload {
  code: number;
  description: string;
  url: string;
  debug?: string;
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

function loopbackHostOf(raw: string): string {
  const trimmed = raw.trim();
  const schemeEnd = trimmed.indexOf('://');
  if (schemeEnd < 0) return '';
  const scheme = trimmed.slice(0, schemeEnd).toLowerCase();
  if (scheme !== 'http' && scheme !== 'https') return '';
  let rest = trimmed.slice(schemeEnd + 3);
  let end = rest.length;
  const slash = rest.indexOf('/');
  const query = rest.indexOf('?');
  const hash = rest.indexOf('#');
  if (slash >= 0 && slash < end) end = slash;
  if (query >= 0 && query < end) end = query;
  if (hash >= 0 && hash < end) end = hash;
  rest = rest.slice(0, end);
  const at = rest.lastIndexOf('@');
  if (at >= 0) rest = rest.slice(at + 1);
  if (rest.length === 0) return '';
  if (rest.charAt(0) === '[') {
    const close = rest.indexOf(']');
    if (close < 0) return '';
    return rest.slice(1, close).toLowerCase();
  }
  const colon = rest.indexOf(':');
  return (colon >= 0 ? rest.slice(0, colon) : rest).toLowerCase();
}

function isLoopbackHost(host: string): boolean {
  if (host === 'localhost' || host.endsWith('.localhost')) return true;
  if (host === '::1' || host === '0:0:0:0:0:0:0:1') return true;
  const octets = host.split('.');
  if (octets.length !== 4) return false;
  for (let i = 0; i < octets.length; i++) {
    const part = octets[i];
    if (part.length === 0 || part.length > 3) return false;
    for (let j = 0; j < part.length; j++) {
      const ch = part.charCodeAt(j);
      if (ch < 48 || ch > 57) return false;
    }
  }
  return octets[0] === '127';
}

function isLoopbackUrl(raw: string): boolean {
  const host = loopbackHostOf(raw);
  return host.length > 0 && isLoopbackHost(host);
}

function rewriteLoopbackWithTunnel(originalUrl: string, tunnelBaseUrl: string): string {
  if (!tunnelBaseUrl) return originalUrl;
  if (tunnelBaseUrl.startsWith('http://') || tunnelBaseUrl.startsWith('https://')) {
    const schemeEnd = originalUrl.indexOf('://');
    const pathStart = schemeEnd >= 0 ? originalUrl.indexOf('/', schemeEnd + 3) : -1;
    const suffix = pathStart >= 0 ? originalUrl.slice(pathStart) : '';
    const base = tunnelBaseUrl.endsWith('/') ? tunnelBaseUrl.slice(0, tunnelBaseUrl.length - 1) : tunnelBaseUrl;
    return suffix ? `${base}${suffix}` : base;
  }
  return originalUrl;
}

// ArkWeb WebNetErrorList codes that classify why a tunneled page did not load.
function tunnelFailureCauseForError(code: number): string {
  if (code === -102) return 'port';
  if (code === -7 || code === -100 || code === -101 || code === -104 || code === -105 ||
    code === -106 || code === -109 || code === -111 || code === -118 || code === -130) {
    return 'environment';
  }
  return '';
}

// What Safari tints its bar with: the page's theme-color, else its background color.
const PAGE_THEME_COLOR_SCRIPT: string =
  '(function(){' +
  'var meta=document.querySelector(\'meta[name="theme-color"]\');' +
  'var color=meta&&meta.getAttribute(\'content\');' +
  'if(!color){var el=document.body||document.documentElement;' +
  'color=el?getComputedStyle(el).backgroundColor:\'\';}' +
  'return color||\'\';' +
  '})();';

function parseJsColorToHex(raw: string): string {
  let cleaned = raw ? raw.trim() : '';
  if (cleaned.length >= 2 && cleaned.charAt(0) === '"' &&
    cleaned.charAt(cleaned.length - 1) === '"') {
    cleaned = cleaned.slice(1, cleaned.length - 1).trim();
  }
  if (cleaned.length === 0 || cleaned === 'null' || cleaned === 'undefined') return '';
  if (cleaned.charAt(0) === '#') {
    const body = cleaned.slice(1);
    if (!/^[0-9a-fA-F]+$/.test(body)) return '';
    if (body.length === 6) return `#${body.toLowerCase()}`;
    if (body.length === 3) {
      const r = body.charAt(0);
      const g = body.charAt(1);
      const b = body.charAt(2);
      return `#${r}${r}${g}${g}${b}${b}`.toLowerCase();
    }
    return '';
  }
  const match: RegExpExecArray | null =
    /^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)(?:\s*,\s*([\d.]+))?\s*\)$/.exec(cleaned);
  if (match === null) return '';
  const r = Number.parseInt(match[1], 10);
  const g = Number.parseInt(match[2], 10);
  const b = Number.parseInt(match[3], 10);
  if (!Number.isFinite(r) || !Number.isFinite(g) || !Number.isFinite(b)) return '';
  if (match[4] !== undefined) {
    const alpha = Number.parseFloat(match[4]);
    if (Number.isFinite(alpha) && alpha <= 0.01) return '';
  }
  const byte = (value: number): string => {
    const clamped = Math.min(255, Math.max(0, Math.round(value)));
    const hex = clamped.toString(16);
    return hex.length === 1 ? `0${hex}` : hex;
  };
  return `#${byte(r)}${byte(g)}${byte(b)}`;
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
  // A link that failed before its page committed leaves the old page current, so retry it.
  private failedUrl: string = '';
  // The URL handed to the controller for the latest load, and whether it went through the tunnel.
  private lastLoadUrl: string = '';
  private lastLoadThroughTunnel: boolean = false;
  // The next loopback main-frame load is one this component asked the controller for, so let it through.
  private allowingLoopbackLoad: boolean = false;
  private pageColor: string = '';
  private pageColorSample: number = 0;
  private tunnelAsked: number = 0;
  private tunnelGranted: number = 0;
  private tunnelDenied: number = 0;
  private lastTunnelDetail: string = '';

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
      pageColor: this.pageColor,
    };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'topNavigationChange', payload);
  }

  private emitLoadError(
    code: number,
    description: string,
    url: string,
    cause?: string,
    debug?: string,
  ): void {
    const payload: TunnelLoadErrorPayload = {
      code: code,
      description: description,
      url: url,
      debug: debug,
      cause: cause,
    };
    this.ctx.rnInstance.emitComponentEvent(this.tag, 'topLoadError', payload);
  }

  private buildDebug(code: number, description: string, url: string): string {
    const environment = this.environmentId.length > 0 ? this.environmentId : 'none';
    const target = url.length > 0 ? url : (this.lastRequestedUrl.length > 0 ? this.lastRequestedUrl : 'none');
    const tunnel = this.lastTunnelDetail.length > 0
      ? this.lastTunnelDetail
      : (this.tunnelGranted > 0 ? 'granted' : 'none');
    return `arkweb ${code} (${description}), environment ${environment}, tunnel ${tunnel}, ` +
      `access asked ${this.tunnelAsked}, granted ${this.tunnelGranted}, denied ${this.tunnelDenied}, ` +
      `url ${target}`;
  }

  private loadThroughController(requestedUrl: string, loadUrl: string, throughTunnel: boolean): void {
    this.lastLoadUrl = loadUrl;
    this.lastLoadThroughTunnel = throughTunnel;
    this.allowingLoopbackLoad = isLoopbackUrl(loadUrl);
    this.currentUrl = loadUrl;
    try {
      this.controller.loadUrl(loadUrl);
    } catch (err) {
      this.allowingLoopbackLoad = false;
      this.failedUrl = requestedUrl;
      const detail: string = err instanceof Error && typeof err.message === 'string' && err.message.length > 0
        ? err.message : 'unknown error';
      const description = throughTunnel ? 'Failed to load preview tunnel URL.' : 'Failed to load URL.';
      if (throughTunnel) {
        this.lastTunnelDetail = `loadUrl threw: ${detail}`;
      }
      this.emitLoadError(
        -1,
        description,
        requestedUrl,
        throughTunnel ? 'environment' : undefined,
        this.buildDebug(-1, description, requestedUrl),
      );
    }
  }

  private navigateToUrl(targetUrl: string, forceReload: boolean): void {
    if (!targetUrl || (!forceReload && targetUrl === this.lastRequestedUrl)) {
      return;
    }
    this.lastRequestedUrl = targetUrl;
    this.failedUrl = '';
    this.lastTunnelDetail = '';
    if (!this.controllerAttached) {
      this.pendingUrl = targetUrl;
      return;
    }
    if (isLoopbackUrl(targetUrl)) {
      this.tunnelAsked += 1;
      requestOriginalTunnelAccess(
        (requestId: string): void => {
          const req: TunnelAccessRequestPayload = { requestId: requestId };
          this.ctx.rnInstance.emitComponentEvent(this.tag, 'topAccessRequest', req);
        },
        (tunnelUrl: string | null): void => {
          if (!tunnelUrl) {
            this.tunnelDenied += 1;
            this.failedUrl = targetUrl;
            this.lastTunnelDetail = 'access returned no url';
            const description = 'Environment preview tunnel is unavailable.';
            this.emitLoadError(
              -1004,
              description,
              targetUrl,
              'environment',
              this.buildDebug(-1004, description, targetUrl),
            );
            return;
          }
          this.tunnelGranted += 1;
          const finalUrl = rewriteLoopbackWithTunnel(targetUrl, tunnelUrl);
          if (finalUrl === targetUrl) {
            this.lastTunnelDetail = 'tunnel url not usable';
          }
          this.loadThroughController(targetUrl, finalUrl, true);
        },
      );
      return;
    }
    this.loadThroughController(targetUrl, targetUrl, false);
  }

  // After a failed load the webview may show no page or the previous one, so retry what failed.
  private reloadPage(): void {
    if (this.failedUrl.length > 0) {
      const target = this.failedUrl;
      this.failedUrl = '';
      this.navigateToUrl(target, true);
      return;
    }
    if (this.currentUrl.length === 0 || this.currentUrl === 'about:blank') {
      if (this.lastRequestedUrl.length > 0) {
        this.navigateToUrl(this.lastRequestedUrl, true);
        return;
      }
    }
    try {
      this.controller.refresh();
    } catch (_e) {
    }
  }

  private logicalUrlForFailure(url: string): string {
    if (url.length === 0) return this.lastRequestedUrl;
    if (url === this.lastLoadUrl && this.lastRequestedUrl.length > 0) return this.lastRequestedUrl;
    return url;
  }

  private isTunnelFailureUrl(url: string): boolean {
    if (this.lastLoadThroughTunnel && (url.length === 0 || url === this.lastLoadUrl)) return true;
    return isLoopbackUrl(url);
  }

  private consumeAllowedLoopback(): boolean {
    if (!this.allowingLoopbackLoad) return false;
    this.allowingLoopbackLoad = false;
    return true;
  }

  private samplePageColor(): void {
    if (!this.controllerAttached) return;
    this.pageColorSample += 1;
    const sample = this.pageColorSample;
    try {
      this.controller.runJavaScript(PAGE_THEME_COLOR_SCRIPT).then((raw: string): void => {
        if (sample !== this.pageColorSample) return;
        const hex = parseJsColorToHex(typeof raw === 'string' ? raw : '');
        if (hex !== this.pageColor) {
          this.pageColor = hex;
          this.emitNavigation(false);
        }
      }).catch(() => {
      });
    } catch (_e) {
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
            this.reloadPage();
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
        .onLoadIntercept((event): boolean => {
          if (!event || !event.data) return false;
          const request = event.data;
          if (!request.isMainFrame()) return false;
          const url = request.getRequestUrl();
          if (!isLoopbackUrl(url)) return false;
          if (this.consumeAllowedLoopback()) return false;
          // Links and redirects to loopback would reach this device's own servers instead of
          // the environment's; cancel this navigation and reopen it through the tunnel.
          setTimeout((): void => {
            this.navigateToUrl(url, true);
          }, 0);
          return true;
        })
        .onNavigationEntryCommitted((details): void => {
          if (details && details.isMainFrame && !details.isSameDocument) {
            this.failedUrl = '';
          }
        })
        .onPageBegin((event): void => {
          if (event && typeof event.url === 'string') {
            this.currentUrl = event.url;
          }
          this.failedUrl = '';
          this.allowingLoopbackLoad = false;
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
          this.failedUrl = '';
          this.allowingLoopbackLoad = false;
          this.emitNavigation(false);
          this.samplePageColor();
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
          const mainFrame = req ? req.isMainFrame() : true;
          const code = err ? err.getErrorCode() : -1;
          const desc = err ? err.getErrorInfo() : 'Load error';
          if (!mainFrame || code === -3) return;
          this.allowingLoopbackLoad = false;
          this.failedUrl = this.logicalUrlForFailure(url);
          let cause = '';
          if (this.isTunnelFailureUrl(url)) {
            cause = tunnelFailureCauseForError(code);
          }
          this.emitLoadError(
            code,
            desc,
            url,
            cause.length > 0 ? cause : undefined,
            this.buildDebug(code, desc, url),
          );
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
