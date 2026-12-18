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
  Object.defineProperty(exports, "runtime", {
    enumerable: true,
    get: function () {
      return runtime;
    }
  });
  Object.defineProperty(exports, "layer", {
    enumerable: true,
    get: function () {
      return layer;
    }
  });
  var _effectLayer = require("effect/Layer");
  var Layer = _interopNamespace(_effectLayer);
  var _effectManagedRuntime = require("effect/ManagedRuntime");
  var ManagedRuntime = _interopNamespace(_effectManagedRuntime);
  var _persistenceLayer = require("../../../apps/mobile/src/persistence/layer");
  var Persistence = _interopNamespace(_persistenceLayer);
  var _t3HarmonyInternalOriginalNativeOwnerNoJsTransport = require("./noJsTransport.js");
  // Derived from the SHA-verified original iOS mobile source.

  var runtime = ManagedRuntime.make(Layer.merge(Persistence.layer, _t3HarmonyInternalOriginalNativeOwnerNoJsTransport.layerNoOriginalJsTransport));
  var layer = Layer.effectContext(runtime.contextEffect);
