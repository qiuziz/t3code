"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const RN = require("react-native");
const { View, findNodeHandle, UIManager, NativeComponentRegistry, requireNativeComponent } = RN;

const HARMONY_WEB_VIEW_NAME = "HarmonyWebView";

function getHarmonyWebViewConfig() {
  return {
    uiViewClassName: HARMONY_WEB_VIEW_NAME,
    bubblingEventTypes: {},
    directEventTypes: {
      topLoadingStart: { registrationName: "onLoadingStart" },
      topLoadingFinish: { registrationName: "onLoadingFinish" },
      topLoadingError: { registrationName: "onLoadingError" },
      topMessage: { registrationName: "onMessage" },
      topNavigationStateChange: { registrationName: "onNavigationStateChange" },
    },
    validAttributes: {
      source: true,
      injectedJavaScript: true,
      injectedJavaScriptBeforeContentLoaded: true,
      javaScriptEnabled: true,
      domStorageEnabled: true,
      onLoadingStart: true,
      onLoadingFinish: true,
      onLoadingError: true,
      onMessage: true,
      onNavigationStateChange: true,
    },
  };
}

let NativeHarmonyWebView = null;
try {
  if (NativeComponentRegistry && typeof NativeComponentRegistry.get === "function") {
    NativeHarmonyWebView = NativeComponentRegistry.get(
      HARMONY_WEB_VIEW_NAME,
      getHarmonyWebViewConfig
    );
  } else if (typeof requireNativeComponent === "function") {
    NativeHarmonyWebView = requireNativeComponent(HARMONY_WEB_VIEW_NAME);
  }
} catch (_) {
  NativeHarmonyWebView = null;
}

const WebView = React.forwardRef(function HarmonyWebView(props, ref) {
  const nativeRef = React.useRef(null);
  const [isLoading, setIsLoading] = React.useState(Boolean(props && props.startInLoadingState));

  const dispatch = React.useCallback((command, args) => {
    try {
      const node = findNodeHandle(nativeRef.current);
      if (node != null && UIManager && typeof UIManager.dispatchViewManagerCommand === "function") {
        UIManager.dispatchViewManagerCommand(node, command, args || []);
      }
    } catch (_) {}
  }, []);

  React.useImperativeHandle(ref, () => ({
    goBack() { dispatch("goBack", []); },
    goForward() { dispatch("goForward", []); },
    reload() { dispatch("reload", []); },
    stopLoading() { dispatch("stopLoading", []); },
    injectJavaScript(script) { if (typeof script === "string") dispatch("injectJavaScript", [script]); },
    requestFocus() {},
    postMessage(data) { dispatch("postMessage", [typeof data === "string" ? data : String(data)]); },
    clearFormData() {},
    clearCache() {},
    clearHistory() {},
  }), [dispatch]);

  const handleLoadingStart = React.useCallback((event) => {
    setIsLoading(true);
    if (props && typeof props.onLoadStart === "function") {
      props.onLoadStart(event);
    }
    if (props && typeof props.onLoadProgress === "function") {
      const ne = (event && event.nativeEvent) || {};
      props.onLoadProgress({ nativeEvent: { ...ne, progress: 0.15 } });
    }
  }, [props]);

  const handleLoadingFinish = React.useCallback((event) => {
    setIsLoading(false);
    if (props && typeof props.onLoadProgress === "function") {
      const ne = (event && event.nativeEvent) || {};
      props.onLoadProgress({ nativeEvent: { ...ne, progress: 1 } });
    }
    if (props && typeof props.onLoadEnd === "function") {
      props.onLoadEnd(event);
    }
  }, [props]);

  const handleLoadingError = React.useCallback((event) => {
    setIsLoading(false);
    if (props && typeof props.onError === "function") {
      props.onError(event);
    }
  }, [props]);

  if (!NativeHarmonyWebView) {
    return React.createElement(View, { style: props && props.style });
  }

  const nativeElement = React.createElement(NativeHarmonyWebView, {
    ref: nativeRef,
    style: props && props.style,
    source: props && props.source,
    injectedJavaScript: props && props.injectedJavaScript,
    injectedJavaScriptBeforeContentLoaded: props && props.injectedJavaScriptBeforeContentLoaded,
    javaScriptEnabled: props && props.javaScriptEnabled !== false,
    domStorageEnabled: props && props.domStorageEnabled !== false,
    onLoadingStart: handleLoadingStart,
    onLoadingFinish: handleLoadingFinish,
    onLoadingError: handleLoadingError,
    onMessage: props && props.onMessage,
    onNavigationStateChange: props && props.onNavigationStateChange,
  });

  if (isLoading && props && typeof props.renderLoading === "function") {
    return React.createElement(
      View,
      { style: [{ flex: 1 }, props && props.style] },
      nativeElement,
      props.renderLoading()
    );
  }

  return nativeElement;
});

exports.default = WebView;
exports.WebView = WebView;
