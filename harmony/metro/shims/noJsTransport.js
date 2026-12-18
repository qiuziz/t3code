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
  Object.defineProperty(exports, "ORIGINAL_HARMONY_LOCAL_PROJECTION_ONLY", {
    enumerable: true,
    get: function () {
      return ORIGINAL_HARMONY_LOCAL_PROJECTION_ONLY;
    }
  });
  Object.defineProperty(exports, "layerNoOriginalJsTransport", {
    enumerable: true,
    get: function () {
      return layerNoOriginalJsTransport;
    }
  });
  exports.makeOriginalHarmonyProjectionServices = makeOriginalHarmonyProjectionServices;
  exports.makeOriginalHarmonyHomeServices = makeOriginalHarmonyHomeServices;
  var _t3toolsClientRuntimePlatform = require("@t3tools/client-runtime/platform");
  var _effectEffect = require("effect/Effect");
  var Effect = _interopNamespace(_effectEffect);
  var _effectLayer = require("effect/Layer");
  var Layer = _interopNamespace(_effectLayer);
  var _effectHttp = require("effect/http");
  var _effectSocketSocket = require("effect/socket/Socket");
  var Socket = _interopNamespace(_effectSocketSocket);
  var _originalProjectionCacheAdapterTs = require("./originalProjectionCacheAdapter.js");
  var _nativeShellPortTs = require("./nativeShellPort.js");
  // An unregistered Effect boundary for the pinned original App. This module never
  // starts a driver, registers a root, fetches, opens a socket, or accesses storage.

  var ORIGINAL_HARMONY_LOCAL_PROJECTION_ONLY = "Original Harmony runtime has no JS transport.";
  function denyTransport() {
    // Do not put attempted URLs, request headers, or transport options in this error.
    throw new Error(ORIGINAL_HARMONY_LOCAL_PROJECTION_ONLY);
  }

  /**
   * Covers the Effect HTTP and Socket services used by the original runtime, not
   * arbitrary global fetch, native modules, WebViews, or another provided layer.
   * Do not merge the stock mobile Runtime/Connection layers above this boundary.
   */
  var deniedRequest = _effectHttp.HttpClientRequest.get("https://native-projection-only.invalid");
  var deniedHttp = _effectHttp.HttpClient.make(() => Effect.fail(new _effectHttp.HttpClientError.HttpClientError({
    reason: new _effectHttp.HttpClientError.TransportError({
      request: deniedRequest,
      cause: new Error(ORIGINAL_HARMONY_LOCAL_PROJECTION_ONLY)
    })
  })));
  var layerNoOriginalJsTransport = Layer.merge(Layer.succeed(_effectHttp.HttpClient.HttpClient, deniedHttp), Layer.succeed(Socket.WebSocketConstructor, () => denyTransport()));

  /**
   * Real original cache service contract. It reads only the native owner projection
   * and never opens the original iOS keychain, SQLite, HTTP or WebSocket.
   */
  function makeOriginalHarmonyProjectionServices(port) {
    var _makeOriginalIosPaire = (0, _originalProjectionCacheAdapterTs.makeOriginalIosPairedCacheReader)(port),
      cacheSeeds = _makeOriginalIosPaire.cacheSeeds,
      reader = _makeOriginalIosPaire.reader;
    var cacheWriteUnavailable = operation => Effect.fail(new _t3toolsClientRuntimePlatform.Persistence.ConnectionPersistenceError({
      operation,
      message: "Harmony original-app reads cannot modify the native projection cache."
    }));
    var environmentCache = _t3toolsClientRuntimePlatform.Persistence.EnvironmentCacheStore.of(Object.assign({}, cacheSeeds, {
      loadServerConfig: () => Effect.succeedNone,
      loadVcsRefs: () => Effect.succeedNone,
      saveShell: () => cacheWriteUnavailable("save-shell"),
      saveThread: () => cacheWriteUnavailable("save-thread"),
      removeThread: () => cacheWriteUnavailable("remove-thread"),
      saveServerConfig: () => cacheWriteUnavailable("save-server-config"),
      saveVcsRefs: () => cacheWriteUnavailable("save-vcs-refs"),
      removeVcsRefs: () => cacheWriteUnavailable("remove-vcs-refs"),
      clearVcsRefs: () => cacheWriteUnavailable("clear-vcs-refs"),
      clear: () => cacheWriteUnavailable("clear-environment")
    }));
    return Object.freeze({
      layer: Layer.merge(Layer.succeed(_t3toolsClientRuntimePlatform.Persistence.EnvironmentCacheStore, environmentCache), layerNoOriginalJsTransport),
      reader
    });
  }

  /** Combine the narrow native ABI with the original service; still not registered or mounted. */
  function makeOriginalHarmonyHomeServices(native) {
    return makeOriginalHarmonyProjectionServices((0, _nativeShellPortTs.makeOriginalNativeShellPort)(native));
  }
