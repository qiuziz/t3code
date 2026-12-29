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
      getHarmonyWebViewConfig,
    );
  } else if (typeof requireNativeComponent === "function") {
    NativeHarmonyWebView = requireNativeComponent(HARMONY_WEB_VIEW_NAME);
  }
} catch {
  NativeHarmonyWebView = null;
}

function dispatchNativeCommand(nodeRef, command, args) {
  try {
    const node = findNodeHandle(nodeRef.current);
    if (node != null && UIManager && typeof UIManager.dispatchViewManagerCommand === "function") {
      UIManager.dispatchViewManagerCommand(node, command, args || []);
    }
  } catch {}
}

const WebView = React.forwardRef(function HarmonyWebView(props, ref) {
  const safeProps = props || {};
  const nativeRef = React.useRef(null);
  const [isLoading, setIsLoading] = React.useState(Boolean(safeProps.startInLoadingState));

  React.useImperativeHandle(
    ref,
    () => ({
      goBack() {
        dispatchNativeCommand(nativeRef, "goBack", []);
      },
      goForward() {
        dispatchNativeCommand(nativeRef, "goForward", []);
      },
      reload() {
        dispatchNativeCommand(nativeRef, "reload", []);
      },
      stopLoading() {
        dispatchNativeCommand(nativeRef, "stopLoading", []);
      },
      injectJavaScript(script) {
        if (typeof script === "string") {
          dispatchNativeCommand(nativeRef, "injectJavaScript", [script]);
        }
      },
      requestFocus() {},
      postMessage(data) {
        dispatchNativeCommand(nativeRef, "postMessage", [
          typeof data === "string" ? data : String(data),
        ]);
      },
      clearFormData() {},
      clearCache() {},
      clearHistory() {},
    }),
    [],
  );

  function handleLoadingStart(event) {
    setIsLoading(true);
    if (typeof safeProps.onLoadStart === "function") {
      safeProps.onLoadStart(event);
    }
    if (typeof safeProps.onLoadProgress === "function") {
      const ne = (event && event.nativeEvent) || {};
      safeProps.onLoadProgress({ nativeEvent: { ...ne, progress: 0.15 } });
    }
  }

  function handleLoadingFinish(event) {
    setIsLoading(false);
    if (typeof safeProps.onLoadProgress === "function") {
      const ne = (event && event.nativeEvent) || {};
      safeProps.onLoadProgress({ nativeEvent: { ...ne, progress: 1 } });
    }
    if (typeof safeProps.onLoadEnd === "function") {
      safeProps.onLoadEnd(event);
    }
  }

  function handleLoadingError(event) {
    setIsLoading(false);
    if (typeof safeProps.onError === "function") {
      safeProps.onError(event);
    }
  }

  if (!NativeHarmonyWebView) {
    return React.createElement(View, { style: safeProps.style });
  }

  const nativeElement = React.createElement(NativeHarmonyWebView, {
    ref: nativeRef,
    style: safeProps.style,
    source: safeProps.source,
    injectedJavaScript: safeProps.injectedJavaScript,
    injectedJavaScriptBeforeContentLoaded: safeProps.injectedJavaScriptBeforeContentLoaded,
    javaScriptEnabled: safeProps.javaScriptEnabled !== false,
    domStorageEnabled: safeProps.domStorageEnabled !== false,
    onLoadingStart: handleLoadingStart,
    onLoadingFinish: handleLoadingFinish,
    onLoadingError: handleLoadingError,
    onMessage: safeProps.onMessage,
    onNavigationStateChange: safeProps.onNavigationStateChange,
  });

  return React.createElement(
    View,
    { style: [{ flex: 1 }, safeProps.style] },
    nativeElement,
    isLoading && typeof safeProps.renderLoading === "function" ? safeProps.renderLoading() : null,
  );
});

exports.default = WebView;
exports.WebView = WebView;
