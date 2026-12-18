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
  Object.defineProperty(exports, "originalBlockedConnectionLayer", {
    enumerable: true,
    get: function () {
      return originalBlockedConnectionLayer;
    }
  });
  var _t3toolsClientRuntimeConnection = require("@t3tools/client-runtime/connection");
  var _effectEffect = require("effect/Effect");
  var Effect = _interopNamespace(_effectEffect);
  var _effectLayer = require("effect/Layer");
  var Layer = _interopNamespace(_effectLayer);
  var _effectStream = require("effect/Stream");
  var Stream = _interopNamespace(_effectStream);
  var _effectSubscriptionRef = require("effect/SubscriptionRef");
  var SubscriptionRef = _interopNamespace(_effectSubscriptionRef);
  var tag = _t3toolsClientRuntimeConnection.EnvironmentRegistry.EnvironmentRegistry;
  var diagnostic = "The original Harmony projection has no JavaScript connection or write capability.";
  var writeDenied = Effect.fail(new _t3toolsClientRuntimeConnection.ConnectionBlockedError({
    reason: "unsupported",
    detail: diagnostic
  }));
  // These two legacy commands have no error channel. Never report a write as successful.
  var noCommand = Effect.die(new Error(diagnostic));
  var absent = environmentId => new _t3toolsClientRuntimeConnection.EnvironmentRegistry.EnvironmentNotRegisteredError({
    environmentId
  });

  /**
   * Original shared atoms retain their exact command API, but this runtime never
   * starts a driver or provides a supervisor, prepared session, bearer or RPC.
   * Catalog display comes from the native projection, not from this layer.
   */
  var originalBlockedConnectionLayer = Layer.effect(tag, Effect.gen(function* () {
    var entries = yield* SubscriptionRef.make(new Map());
    var networkStatus = yield* SubscriptionRef.make("unknown");
    return tag.of({
      entries,
      networkStatus,
      start: Effect.void,
      register: () => writeDenied,
      assertKnownAddress: () => writeDenied,
      reconcilePlatform: () => noCommand,
      remove: () => writeDenied,
      removeRoute: () => writeDenied,
      reorderRoutes: () => writeDenied,
      setLabel: () => writeDenied,
      removeRelayEnvironments: () => writeDenied,
      retryNow: () => noCommand,
      setEnabled: () => writeDenied,
      setCompatibility: () => noCommand,
      state: () => Effect.succeed(_t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE),
      stateChanges: () => Stream.succeed(_t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE),
      run: id => Effect.fail(absent(id)),
      runStream: id => Stream.fail(absent(id)),
      followStream: () => Stream.empty
    });
  }));
