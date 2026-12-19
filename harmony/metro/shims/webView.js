"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const { View, requireNativeComponent, findNodeHandle, UIManager } = require("react-native");

let NativeHarmonyWebView = null;
try {
  NativeHarmonyWebView = requireNativeComponent("HarmonyWebView");
} catch (_) {
  NativeHarmonyWebView = null;
}

const WebView = React.forwardRef(function HarmonyWebView(props, ref) {
  const nativeRef = React.useRef(null);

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

  if (!NativeHarmonyWebView) {
    return React.createElement(View, { style: props && props.style });
  }

  return React.createElement(NativeHarmonyWebView, {
    ref: nativeRef,
    style: props && props.style,
    source: props && props.source,
    injectedJavaScript: props && props.injectedJavaScript,
    injectedJavaScriptBeforeContentLoaded: props && props.injectedJavaScriptBeforeContentLoaded,
    javaScriptEnabled: props && props.javaScriptEnabled !== false,
    domStorageEnabled: props && props.domStorageEnabled !== false,
    onLoadingStart: props && props.onLoadStart,
    onLoadingFinish: props && props.onLoadEnd,
    onLoadingError: props && props.onError,
    onMessage: props && props.onMessage,
    onNavigationStateChange: props && props.onNavigationStateChange,
  });
});

exports.default = WebView;
exports.WebView = WebView;
