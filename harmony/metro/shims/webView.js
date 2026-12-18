"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const React = require("react");
const { View } = require("react-native");
const WebView = React.forwardRef(function HarmonyWebView(props, ref) {
  React.useImperativeHandle(ref, () => ({
    goBack() {},
    goForward() {},
    reload() {},
    stopLoading() {},
    injectJavaScript() {},
    requestFocus() {},
    postMessage() {},
    clearFormData() {},
    clearCache() {},
    clearHistory() {},
  }));
  return React.createElement(View, { style: props && props.style });
});
exports.default = WebView;
exports.WebView = WebView;
