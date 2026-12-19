// Harmony native-RPC-backed EnvironmentRegistry layer (no JS sockets/credentials).
"use strict";

Object.defineProperty(exports, "__esModule", {
  value: true
});
function _interopNamespace(e) {
  if (e && e.__esModule) return e;
  var n = {};
  if (e) Object.keys(e).forEach(function (k) {
    if (k === "default") return;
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
var _effectOption = require("effect/Option");
var Option = _interopNamespace(_effectOption);
var _effectStream = require("effect/Stream");
var Stream = _interopNamespace(_effectStream);
var _effectSubscriptionRef = require("effect/SubscriptionRef");
var SubscriptionRef = _interopNamespace(_effectSubscriptionRef);

var tag = _t3toolsClientRuntimeConnection.EnvironmentRegistry.EnvironmentRegistry;
var supervisorTag = _t3toolsClientRuntimeConnection.EnvironmentSupervisor.EnvironmentSupervisor;
var diagnostic = "The original Harmony projection has no JavaScript connection or write capability.";
var writeDenied = Effect.fail(new _t3toolsClientRuntimeConnection.ConnectionBlockedError({
  reason: "unsupported",
  detail: diagnostic
}));
var noCommand = Effect.die(new Error(diagnostic));
var absent = function (environmentId) {
  return new _t3toolsClientRuntimeConnection.EnvironmentRegistry.EnvironmentNotRegisteredError({
    environmentId: environmentId
  });
};

function readHarmonyNativeLease(environmentId) {
  try {
    var getter = typeof globalThis !== "undefined" ? globalThis.__t3HarmonyOriginalWorkspaceNative : null;
    var host = typeof getter === "function" ? getter() : null;
    if (!host || typeof host.originalShellBinding !== "function" || typeof host.invokeOriginalRpc !== "function") {
      return null;
    }
    var raw = host.originalShellBinding();
    if (typeof raw !== "string" || raw.length === 0) return null;
    var parsed = JSON.parse(raw);
    if (!parsed || parsed.environmentId !== environmentId || parsed.shell !== true) return null;
    var label = typeof parsed.label === "string" && parsed.label.trim().length > 0 ? parsed.label.trim() : "";
    if (!label && typeof globalThis !== "undefined" && globalThis.__t3HarmonyEnvironmentLabels && typeof globalThis.__t3HarmonyEnvironmentLabels.get === "function") {
      var cachedLabel = globalThis.__t3HarmonyEnvironmentLabels.get(environmentId);
      if (typeof cachedLabel === "string" && cachedLabel.trim().length > 0) label = cachedLabel.trim();
    }
    return { host: host, generation: parsed.generation || 1, label: label };
  } catch (_err) {
    return null;
  }
}

var originalBlockedConnectionLayer = Layer.effect(tag, Effect.gen(function* () {
  var entries = yield* SubscriptionRef.make(new Map());
  var networkStatus = yield* SubscriptionRef.make("unknown");
  var nativeSupervisors = new Map();

  function acquireNativeSupervisor(environmentId) {
    return Effect.gen(function* () {
      var bound = readHarmonyNativeLease(environmentId);
      if (bound === null) return null;
      var cached = nativeSupervisors.get(environmentId);
      if (cached !== undefined && cached.generation === bound.generation) {
        return cached.supervisor;
      }
      var callNativeRpc = function (rpcTag, input) {
        return Effect.tryPromise({
          try: function () {
            var payload = JSON.stringify(input === undefined ? {} : input);
            return Promise.resolve(bound.host.invokeOriginalRpc(environmentId, String(rpcTag), payload)).then(function (raw) {
              if (typeof raw !== "string" || raw.length === 0) {
                throw new Error("native-rpc-empty");
              }
              var parsed = JSON.parse(raw);
              if (!parsed || parsed.ok !== true) {
                throw new Error(parsed && typeof parsed.error === "string" ? parsed.error : "native-rpc-failed");
              }
              if (String(rpcTag) === "orchestration.dispatchCommand" &&
                typeof globalThis !== "undefined" &&
                typeof globalThis.__t3HarmonyOnDispatchSuccess === "function") {
                try { globalThis.__t3HarmonyOnDispatchSuccess(environmentId, input); } catch (_ignored) {}
              }
              return parsed.value;
            });
          },
          catch: function (err) {
            return err instanceof Error ? err : new Error(String(err));
          }
        });
      };
      var clientProxy = new Proxy({}, {
        get: function (_target, prop) {
          if (typeof prop !== "string") return undefined;
          if (prop.indexOf("subscribe") !== -1 || prop.indexOf("Stream") !== -1) {
            return function () { return Stream.empty; };
          }
          return function (input) { return callNativeRpc(prop, input); };
        }
      });
      var cachedConfig = null;
      var initialConfig = Effect.suspend(function () {
        if (cachedConfig !== null) return Effect.succeed(cachedConfig);
        return callNativeRpc("server.getConfig", {}).pipe(
          Effect.tap(function (cfg) {
            return Effect.sync(function () {
              cachedConfig = cfg;
              var envLabel = cfg && cfg.environment && typeof cfg.environment.label === "string" ? cfg.environment.label.trim() : "";
              if (envLabel.length > 0 && envLabel.length <= 120) {
                if (typeof globalThis !== "undefined") {
                  if (!globalThis.__t3HarmonyEnvironmentLabels) globalThis.__t3HarmonyEnvironmentLabels = new Map();
                  globalThis.__t3HarmonyEnvironmentLabels.set(environmentId, envLabel);
                  if (typeof globalThis.__t3HarmonyRefreshNativeCatalog === "function") {
                    globalThis.__t3HarmonyRefreshNativeCatalog();
                  }
                }
                if (supervisor && supervisor.target) supervisor.target.label = envLabel;
              }
            });
          })
        );
      });
      var nativeSession = {
        client: clientProxy,
        initialConfig: initialConfig,
        subscribeServerConfig: function () { return Stream.empty; }
      };
      var sessionRef = yield* SubscriptionRef.make(Option.some(nativeSession));
      var openingSessionRef = yield* SubscriptionRef.make(Option.some(nativeSession));
      var preparedRef = yield* SubscriptionRef.make(Option.none());
      var stateRef = yield* SubscriptionRef.make({
        phase: "connected",
        generation: bound.generation,
        lastFailure: null
      });
      var supervisor = {
        target: {
          environmentId: environmentId,
          label: bound.label && bound.label.length > 0 ? bound.label : environmentId,
          connectionId: "native-rpc:" + bound.generation
        },
        session: sessionRef,
        openingSession: openingSessionRef,
        prepared: preparedRef,
        state: stateRef
      };
      nativeSupervisors.set(environmentId, { generation: bound.generation, supervisor: supervisor });
      return supervisor;
    });
  }

  function waitForNativeSupervisor(environmentId) {
    return Effect.gen(function* () {
      for (var attempt = 0; attempt < 40; attempt++) {
        var sup = yield* acquireNativeSupervisor(environmentId);
        if (sup !== null) return sup;
        yield* Effect.tryPromise({
          try: function () { return new Promise(function (resolve) { setTimeout(resolve, 250); }); },
          catch: function () { return null; }
        }).pipe(Effect.ignore);
      }
      return null;
    });
  }

  return tag.of({
    entries: entries,
    networkStatus: networkStatus,
    start: Effect.void,
    register: function () { return writeDenied; },
    assertKnownAddress: function () { return writeDenied; },
    reconcilePlatform: function () { return noCommand; },
    remove: function () { return writeDenied; },
    removeRoute: function () { return writeDenied; },
    reorderRoutes: function () { return writeDenied; },
    setLabel: function () { return writeDenied; },
    removeRelayEnvironments: function () { return writeDenied; },
    retryNow: function () { return noCommand; },
    setEnabled: function () { return writeDenied; },
    setCompatibility: function () { return noCommand; },
    state: function (id) {
      var bound = readHarmonyNativeLease(id);
      if (bound !== null) {
        return Effect.succeed({ phase: "connected", generation: bound.generation, lastFailure: null });
      }
      return Effect.succeed(_t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE);
    },
    stateChanges: function (id) {
      var bound = readHarmonyNativeLease(id);
      if (bound !== null) {
        return Stream.succeed({ phase: "connected", generation: bound.generation, lastFailure: null });
      }
      return Stream.succeed(_t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE);
    },
    run: function (id, effect) {
      return Effect.gen(function* () {
        var sup = yield* acquireNativeSupervisor(id);
        if (sup === null) return yield* Effect.fail(absent(id));
        return yield* Effect.provideService(effect, supervisorTag, sup);
      });
    },
    runStream: function (id, stream) {
      return Stream.unwrap(
        acquireNativeSupervisor(id).pipe(
          Effect.map(function (sup) {
            return sup === null
              ? Stream.fail(absent(id))
              : Stream.provideService(stream, supervisorTag, sup);
          })
        )
      );
    },
    followStream: function (id, stream) {
      return Stream.unwrap(
        waitForNativeSupervisor(id).pipe(
          Effect.map(function (sup) {
            return sup === null
              ? Stream.empty
              : Stream.provideService(stream, supervisorTag, sup);
          })
        )
      );
    }
  });
}));
