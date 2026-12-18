// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "default", {
    enumerable: true,
    get: function () {
      return _default;
    }
  });
  var _reactNative = require("react-native");
  var _expoModulesCore = require("expo-modules-core");
  // Exact ExpoLinking.ts issuer only, Harmony original root only. No global shim.
  var transport = (0, _expoModulesCore.requireNativeModule)('ExpoLinking');
  var _default = {
    getLinkingURL: () => transport.getLinkingURL(),
    getInitialURL: () => transport.getInitialURL(),
    clearInitialURL: () => transport.clearInitialURL(),
    addListener(name, callback) {
      if (name !== 'onURLReceived') throw new Error('E_ORIGINAL_LINK_EVENT_UNSUPPORTED');
      return _reactNative.DeviceEventEmitter.addListener('T3OriginalExpoLinking::onURLReceived', callback);
    }
  };
