// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  function _interopNamespace(e) {
    if (e && e.__esModule) return e;
    var n = {};
    if (e) Object.keys(e).forEach(function (k) {
      if (k === 'default') return;
      var d = Object.getOwnPropertyDescriptor(e, k);
      Object.defineProperty(n, k, d.get ? d : {
        enumerable: true,
        get: function () {
          return e[k];
        }
      });
    });
    n.default = e;
    return n;
  }
  Object.defineProperty(exports, "connectionAtomRuntime", {
    enumerable: true,
    get: function () {
      return connectionAtomRuntime;
    }
  });
  var _effectLayer = require("effect/Layer");
  var Layer = _interopNamespace(_effectLayer);
  var _effectReactivity = require("effect/reactivity");
  var _libRuntime = require("./libRuntime.js");
  var Runtime = _interopNamespace(_libRuntime);
  var _t3HarmonyInternalOriginalNativeOwnerBlockedConnection = require("./blockedConnection.js");
  // Derived from the SHA-verified original iOS mobile source.

  var connectionAtomRuntime = _effectReactivity.Atom.runtime(Layer.merge(Runtime.layer, _t3HarmonyInternalOriginalNativeOwnerBlockedConnection.originalBlockedConnectionLayer));
