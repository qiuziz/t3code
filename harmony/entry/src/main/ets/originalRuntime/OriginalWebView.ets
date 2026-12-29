import { webview } from "@kit.ArkWeb";
import { hilog } from "@kit.PerformanceAnalysisKit";
import { RNComponentContext, RNViewBase, Tag } from "@rnoh/react-native-openharmony";

interface WebViewDescriptorLike {
  rawProps?: Record<string, Object>;
}

interface WebViewSourceLike {
  uri?: string;
  html?: string;
  baseUrl?: string;
  headers?: Record<string, string>;
}

interface WebViewEventPayload {
  url: string;
  title: string;
  loading: boolean;
  canGoBack: boolean;
  canGoForward: boolean;
  data?: string;
  code?: number;
  description?: string;
}

class ReactNativeWebViewBridge {
  private onMessage: (data: string) => void;

  constructor(onMessage: (data: string) => void) {
    this.onMessage = onMessage;
  }

  postMessage(data: string): void {
    this.onMessage(typeof data === "string" ? data : String(data));
  }
}

@Component
export struct OriginalWebView {
  public ctx!: RNComponentContext;
  public tag: Tag = 0;

  private controller: webview.WebviewController = new webview.WebviewController();
  private unsubDesc?: () => void;
  private unsubCmd?: () => void;
  private controllerAttached: boolean = false;
  private lastSourceKey: string = "";
  private initialSrc: string = "about:blank";
  private initialSrcApplied: boolean = false;
  private javaScriptEnabled: boolean = true;
  private domStorageEnabled: boolean = true;
  private currentUrl: string = "about:blank";
  private currentTitle: string = "";
  private injectedJs: string = "";
  private pendingSource?: WebViewSourceLike;

  aboutToAppear(): void {
    this.readProps(false);
    this.unsubDesc = this.ctx.descriptorRegistry.subscribeToDescriptorChanges(this.tag, () => {
      this.readProps(true);
    });
    this.unsubCmd = this.ctx.componentCommandReceiver.registerCommandCallback(
      this.tag,
      (command: string, args: Object[]): void => {
        if (!this.controllerAttached) return;
        try {
          if (command === "goBack" && this.controller.accessBackward()) {
            this.controller.backward();
          } else if (command === "goForward" && this.controller.accessForward()) {
            this.controller.forward();
          } else if (command === "reload") {
            this.controller.refresh();
          } else if (command === "stopLoading") {
            this.controller.stop();
          } else if (command === "injectJavaScript" && args.length > 0 && typeof args[0] === "string") {
            this.controller.runJavaScript(args[0] as string).catch(() => {});
          } else if (command === "postMessage" && args.length > 0 && typeof args[0] === "string") {
            const escaped = JSON.stringify(args[0] as string);
            this.controller.runJavaScript(
              `window.dispatchEvent(new MessageEvent("message", { data: ${escaped} }));`
            ).catch(() => {});
          }
        } catch (_) {}
      }
    );
  }

  aboutToDisappear(): void {
    if (this.unsubDesc) {
      this.unsubDesc();
      this.unsubDesc = undefined;
    }
    if (this.unsubCmd) {
      this.unsubCmd();
      this.unsubCmd = undefined;
    }
  }

  private getRawProps(): Record<string, Object> {
    const desc = this.ctx.descriptorRegistry.getDescriptor(this.tag) as Object | undefined;
    if (!desc) return {};
    return (desc as WebViewDescriptorLike).rawProps ?? {};
  }

  private readProps(loadIfChanged: boolean): void {
    const raw = this.getRawProps();
    this.injectedJs = typeof raw["injectedJavaScript"] === "string" ? (raw["injectedJavaScript"] as string) : "";
    if (typeof raw["javaScriptEnabled"] === "boolean") {
      this.javaScriptEnabled = raw["javaScriptEnabled"] as boolean;
    }
    if (typeof raw["domStorageEnabled"] === "boolean") {
      this.domStorageEnabled = raw["domStorageEnabled"] as boolean;
    }
    const srcObj = raw["source"] as WebViewSourceLike | undefined;
    if (!srcObj) return;
    const uri = typeof srcObj.uri === "string" ? srcObj.uri : "";
    const html = typeof srcObj.html === "string" ? srcObj.html : "";
    const baseUrl = typeof srcObj.baseUrl === "string" ? srcObj.baseUrl : "";
    const key = `u:${uri}|h:${html.length}:${html.slice(0, 64)}|b:${baseUrl}`;
    if (key === this.lastSourceKey) return;
    this.lastSourceKey = key;
    this.pendingSource = { uri, html, baseUrl, headers: srcObj.headers };
    if (!loadIfChanged && uri.length > 0 && !srcObj.headers) {
      this.initialSrc = uri;
      this.currentUrl = uri;
    }
    if (loadIfChanged && this.controllerAttached) {
      this.applyPendingSource();
    }
  }

  private applyPendingSource(): void {
    const src = this.pendingSource;
    if (!src || !this.controllerAttached) return;
    if (!this.initialSrcApplied && src.uri && src.uri === this.initialSrc && !src.headers) {
      this.initialSrcApplied = true;
      return;
    }
    this.initialSrcApplied = true;
    try {
      if (src.uri && src.uri.length > 0) {
        this.currentUrl = src.uri;
        if (src.headers) {
          const headers: Array<webview.WebHeader> = [];
          const keys = Object.keys(src.headers);
          for (let i = 0; i < keys.length; i++) {
            const k = keys[i];
            headers.push({ headerKey: k, headerValue: src.headers[k] });
          }
          this.controller.loadUrl(src.uri, headers);
        } else {
          this.controller.loadUrl(src.uri);
        }
      } else if (src.html && src.html.length > 0) {
        this.currentUrl = src.baseUrl && src.baseUrl.length > 0 ? src.baseUrl : "about:blank";
        this.controller.loadData(
          src.html,
          "text/html",
          "UTF-8",
          src.baseUrl && src.baseUrl.length > 0 ? src.baseUrl : undefined
        );
      }
    } catch (_) {}
  }

  private emitNavEvent(name: string, loading: boolean, data?: string, code?: number, description?: string): void {
    let canGoBack = false;
    let canGoForward = false;
    try {
      if (this.controllerAttached) {
        canGoBack = this.controller.accessBackward();
        canGoForward = this.controller.accessForward();
      }
    } catch (_) {}
    const payload: WebViewEventPayload = {
      url: this.currentUrl,
      title: this.currentTitle,
      loading: loading,
      canGoBack: canGoBack,
      canGoForward: canGoForward,
    };
    if (data !== undefined) payload.data = data;
    if (code !== undefined) payload.code = code;
    if (description !== undefined) payload.description = description;
    this.ctx.rnInstance.emitComponentEvent(this.tag, name, payload);
  }

  build() {
    RNViewBase({ ctx: this.ctx, tag: this.tag }) {
      Web({ src: this.initialSrc, controller: this.controller })
        .width("100%")
        .height("100%")
        .javaScriptAccess(this.javaScriptEnabled)
        .domStorageAccess(this.domStorageEnabled)
        .fileAccess(true)
        .mixedMode(MixedMode.Compatible)
        .javaScriptProxy({
          object: new ReactNativeWebViewBridge((data: string): void => {
            this.emitNavEvent("message", false, data);
          }),
          name: "ReactNativeWebView",
          methodList: ["postMessage"],
          controller: this.controller,
        })
        .onControllerAttached((): void => {
          this.controllerAttached = true;
          this.applyPendingSource();
        })
        .onTitleReceive((event): void => {
          if (event && typeof event.title === "string") {
            this.currentTitle = event.title;
          }
        })
        .onPageBegin((event): void => {
          const url = event && typeof event.url === "string" ? event.url : "";
          if (url === "about:blank" && this.pendingSource?.uri && this.pendingSource.uri.length > 0) {
            return;
          }
          if (url.length > 0) {
            this.currentUrl = url;
          }
          this.emitNavEvent("loadingStart", true);
          this.emitNavEvent("navigationStateChange", true);
        })
        .onPageEnd((event): void => {
          const url = event && typeof event.url === "string" ? event.url : "";
          if (url === "about:blank" && this.pendingSource?.uri && this.pendingSource.uri.length > 0) {
            return;
          }
          if (url.length > 0) {
            this.currentUrl = url;
          }
          if (this.injectedJs.length > 0 && this.controllerAttached) {
            try {
              this.controller.runJavaScript(this.injectedJs).catch(() => {});
            } catch (_) {}
          }
          this.emitNavEvent("loadingFinish", false);
          this.emitNavEvent("navigationStateChange", false);
        })
        .onErrorReceive((event): void => {
          const code = event?.error?.getErrorCode() ?? -1;
          const desc = event?.error?.getErrorInfo() ?? "WebView load error";
          hilog.warn(0x0000, "T3WebView", "onErrorReceive code=%{public}d desc=%{public}s url=%{public}s", code, desc, this.currentUrl);
          this.emitNavEvent("loadingError", false, undefined, code, desc);
        })
        .onHttpErrorReceive((event): void => {
          const code = event?.response?.getResponseCode() ?? -1;
          const desc = event?.response?.getReasonMessage() ?? "HTTP error";
          hilog.warn(0x0000, "T3WebView", "onHttpErrorReceive code=%{public}d desc=%{public}s url=%{public}s", code, desc, this.currentUrl);
          if (code >= 400) {
            this.emitNavEvent("loadingError", false, undefined, code, desc);
          }
        })
    }
  }
}
