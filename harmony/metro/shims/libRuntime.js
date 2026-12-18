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

  var _effectSecureRandom = require("effect/crypto/SecureRandom");
  var _secureRandomLayer = Layer.succeed(
    _effectSecureRandom.SecureRandom,
    _effectSecureRandom.make(function (size) {
      var bytes = new Uint8Array(size);
      if (typeof globalThis !== "undefined" && globalThis.crypto && typeof globalThis.crypto.getRandomValues === "function") {
        globalThis.crypto.getRandomValues(bytes);
      } else {
        for (var i = 0; i < size; i++) bytes[i] = (Math.random() * 256) | 0;
      }
      return bytes;
    })
  );
  var runtime = ManagedRuntime.make(Layer.mergeAll(Persistence.layer, _t3HarmonyInternalOriginalNativeOwnerNoJsTransport.layerNoOriginalJsTransport, _secureRandomLayer));
  var layer = Layer.effectContext(runtime.contextEffect);
