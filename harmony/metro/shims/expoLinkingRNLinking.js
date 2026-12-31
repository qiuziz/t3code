// Harmony replacement for expo-linking/build/RNLinking.js (compiled by Metro).
// Upstream expo-linking reads the launch URL and subscribes to `url` events through react-native's
// core Linking. On Harmony the cold-start launch URL lives in OriginalExpoLinking (ExpoLinking
// native module), so read/consume it there first and fall back to core Linking. Warm `url` events
// already arrive on the RN device event emitter (`deliverOriginalDeepLink` emits `url`), which
// core Linking listens to, so addEventListener stays on core Linking.
"use strict";

Object.defineProperty(exports, "__esModule", {
  value: true,
});
Object.defineProperty(exports, "default", {
  enumerable: true,
  get: function () {
    return _default;
  },
});

var _reactNative = require("react-native");
var _expoLinking = require("./expoLinking");

var base = _reactNative.Linking;
var transport = _expoLinking.default;

function takeNativeInitialURL() {
  try {
    var url = transport.getInitialURL();
    if (typeof url === "string" && url.length > 0) {
      // One-shot like a native launch intent: drop the cached cold URL once handed to JS so a
      // remount or reload cannot reopen the same deep link.
      try {
        transport.clearInitialURL();
      } catch (_clearError) {}
      return url;
    }
  } catch (_readError) {}
  return null;
}

var _default = {
  getInitialURL: function () {
    var initial = takeNativeInitialURL();
    if (initial !== null) return Promise.resolve(initial);
    try {
      if (base && typeof base.getInitialURL === "function") {
        return Promise.resolve(base.getInitialURL()).catch(function () {
          return null;
        });
      }
    } catch (_error) {}
    return Promise.resolve(null);
  },
  clearInitialURL: function () {
    try {
      transport.clearInitialURL();
    } catch (_clearError) {}
    try {
      if (base && typeof base.clearInitialURL === "function") base.clearInitialURL();
    } catch (_baseError) {}
  },
  addEventListener: function (type, handler) {
    return base.addEventListener(type, handler);
  },
  removeEventListener: function (type, handler) {
    if (base && typeof base.removeEventListener === "function") {
      return base.removeEventListener(type, handler);
    }
  },
  openURL: function (url) {
    return base.openURL(url);
  },
  canOpenURL: function (url) {
    return base.canOpenURL(url);
  },
  openSettings: function () {
    if (base && typeof base.openSettings === "function") return base.openSettings();
    return Promise.reject(new Error("Linking.openSettings is unavailable on Harmony"));
  },
  sendIntent: function (action, extras) {
    if (base && typeof base.sendIntent === "function") return base.sendIntent(action, extras);
    return Promise.reject(new Error("Linking.sendIntent is unavailable on Harmony"));
  },
};
