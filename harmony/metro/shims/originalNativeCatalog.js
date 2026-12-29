// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  function _interopDefault(e) {
    return e && e.__esModule ? e : {
      default: e
    };
  }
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
  exports.makeOriginalNativeCatalog = makeOriginalNativeCatalog;
  var _babelRuntimeHelpersAsyncToGenerator = require("@babel/runtime/helpers/asyncToGenerator");
  var _asyncToGenerator = _interopDefault(_babelRuntimeHelpersAsyncToGenerator);
  var _t3toolsContracts = require("@t3tools/contracts/baseSchemas");
  var _t3toolsClientRuntimeConnection = require("@t3tools/client-runtime/connection");
  var _t3toolsClientRuntimeStateShell = require("@t3tools/client-runtime/state/shell");
  var _effectReactivity = require("effect/reactivity");
  var _effectOption = require("effect/Option");
  var Option = _interopNamespace(_effectOption);
  var _originalProjectionPlatformTs = require("./noJsTransport.js");
  // One host-issued selected binding, not a second pairing catalog or transport.
  // The host publishes its first binding only *after* frameMounted. Its lifecycle
  // owner must call refresh on new verified shell data and revoke on invalidation.

  function lease(native) {
    try {
      var json = native.originalShellBinding();
      if (typeof json !== "string" || !json.length || json.length > 512) return null;
      var value = JSON.parse(json);
      var keyCount = value && typeof value === "object" && !Array.isArray(value) ? Object.keys(value).length : 0;
      if (keyCount < 5 || keyCount > 7) return null;
      var row = value;
      if (row.shell !== true || typeof row.thread !== "boolean" || typeof row.history !== "boolean" || typeof row.generation !== "number" || !Number.isSafeInteger(row.generation) || row.generation < 1 || typeof row.environmentId !== "string" || !/^[A-Za-z0-9_:.~-]{1,160}$/.test(row.environmentId) || row.environmentId === "." || row.environmentId === "..") return null;
      var cachedLabels = typeof globalThis !== "undefined" ? globalThis.__t3HarmonyEnvironmentLabels : null;
      var rawLabel = typeof row.label === "string" && row.label.trim().length > 0 && row.label.trim().length <= 120 ? row.label.trim() : "";
      if (!rawLabel && cachedLabels && typeof cachedLabels.get === "function") {
        var fromCache = cachedLabels.get(row.environmentId);
        if (typeof fromCache === "string" && fromCache.trim().length > 0) rawLabel = fromCache.trim();
      }
      return {
        environmentId: _t3toolsContracts.EnvironmentId.make(row.environmentId),
        generation: row.generation,
        label: rawLabel
      };
    } catch {
      return null;
    }
  }
  var same = (a, b) => b !== null && a.generation === b.generation && a.environmentId === b.environmentId;
  function project(owner, snapshot, revision) {
    // Strict native RCP only accepts an existing HTTPS Bearer owner. The lease
    // carries no display alias, endpoint, profile, PR routing permission or secret.
    // Use the real environment id as the display fallback and an opaque,
    // process-local view key. This target must never be handed to a driver.
    var target = new _t3toolsClientRuntimeConnection.BearerConnectionTarget({
      environmentId: owner.environmentId,
      label: owner.label && owner.label.length > 0 ? owner.label : owner.environmentId,
      connectionId: "native-shell:" + owner.generation
    });
    var entries = new Map([[owner.environmentId, {
      target,
      enabled: true,
      profile: Option.none()
    }]]);
    return {
      owner,
      catalog: {
        isReady: true,
        entries
      },
      // No synchronized JS session, server capabilities, command history or
      // subscription can be inferred from one verified shell.
      connection: Object.assign({}, _t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE, {
        desired: true,
        network: "online",
        phase: "connected",
        generation: owner.generation
      }),
      shell: Object.assign({}, _t3toolsClientRuntimeStateShell.EMPTY_SHELL_STATE, {
        snapshot: Option.some(snapshot),
        status: "ready",
        generation: revision
      })
    };
  }
  function makeOriginalNativeCatalog(native, registry) {
    var seed = _effectReactivity.Atom.make(null).pipe(_effectReactivity.Atom.keepAlive);
    var pending = {
      isReady: false,
      entries: new Map()
    };
    var catalogValueAtom = _effectReactivity.Atom.make(get => get(seed)?.catalog ?? pending);
    var environmentCatalog = Object.freeze({
      catalogValueAtom,
      networkStatusValueAtom: _effectReactivity.Atom.make("unknown"),
      stateAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => {
        var active = get(seed);
        return _effectReactivity.AsyncResult.success(active?.owner.environmentId === id ? active.connection : _t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE);
      }))
    });
    var stateValueAtom = _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => {
      var active = get(seed);
      return active?.owner.environmentId === id ? active.shell : _t3toolsClientRuntimeStateShell.EMPTY_SHELL_STATE;
    }));
    var stateAtom = _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => _effectReactivity.AsyncResult.success(get(stateValueAtom(id)))));
    var environmentShell = Object.freeze({
      stateValueAtom,
      stateAtom,
      statusAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => get(stateValueAtom(id)).status)),
      hasSnapshotAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => Option.isSome(get(stateValueAtom(id)).snapshot))),
      commandHistoryAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => get(stateValueAtom(id)).commandHistory))
    });
    var snapshotAtom = (0, _t3toolsClientRuntimeStateShell.createEnvironmentSnapshotAtom)(stateAtom);
    var environmentShellSummaryAtom = (0, _t3toolsClientRuntimeStateShell.createEnvironmentShellSummaryAtom)({
      catalogValueAtom,
      shellStateValueAtom: stateValueAtom
    });
    var closed = false;
    var attempt = 0;
    var revision = 0;
    var highWater = 0;
    var active = null;
    var sequence = -1;
    var _makeOriginalHarmonyH = (0, _originalProjectionPlatformTs.makeOriginalHarmonyHomeServices)({
        originalShellBinding: () => native.originalShellBinding(),
        readOriginalShell: (id, generation) => {
          // A same-id rebind between the initial witness and the async codec
          // must not even read the next window for the old request.
          if (closed || active === null || active.environmentId !== id || active.generation !== generation || !same(active, lease(native))) return "";
          return native.readOriginalShell(id, generation);
        }
      }),
      reader = _makeOriginalHarmonyH.reader;
    function clear() {
      active = null;
      sequence = -1;
      registry.set(seed, null);
    }
    function revoke() {
      if (closed) return;
      attempt++;
      clear();
    }
    function refresh() {
      return _refresh.apply(this, arguments);
    }
    function _refresh() {
      _refresh = (0, _asyncToGenerator.default)(function* () {
        if (closed) return false;
        var ticket = ++attempt;
        var start = lease(native);
        if (ticket !== attempt) return false;
        if (start === null || start.generation < highWater || start.generation === highWater && !same(start, active)) {
          clear();
          return false;
        }
        if (!same(start, active)) {
          clear(); // A new owner must not inherit even one frame of the old owner's rows.
          if (ticket !== attempt) return false;
          active = start;
          highWater = start.generation;
        }
        var result = yield reader.readShell(start.environmentId);
        if (ticket !== attempt) return false;
        var end = lease(native);
        if (ticket !== attempt) return false;
        if (!same(start, end)) {
          clear();
          return false;
        }
        if (result.kind !== "available" || result.provenance !== "native-projection" || result.value.snapshotSequence < sequence) {
          // No fabricated empty timeline. First snapshot may simply not have arrived.
          if (sequence !== -1) clear();
          return false;
        }
        var currentSeed = registry.get(seed);
        var currentLabel = currentSeed && currentSeed.owner && typeof currentSeed.owner.label === "string" ? currentSeed.owner.label : "";
        if (result.value.snapshotSequence === sequence && start.label === currentLabel) return true;
        var next = project(start, result.value, ++revision);
        sequence = result.value.snapshotSequence;
        registry.set(seed, next);
        return ticket === attempt;
      });
      return _refresh.apply(this, arguments);
    }
    function close() {
      if (closed) return;
      closed = true;
      attempt++;
      reader.close(); // JS view only. Never touches the paired desktop.
      clear();
    }
    if (typeof globalThis !== "undefined") {
      globalThis.__t3HarmonyRefreshNativeCatalog = function () {
        if (!closed) {
          refresh();
        }
      };
    }
    return Object.freeze({
      environmentCatalog,
      environmentShell,
      snapshotAtom,
      environmentShellSummaryAtom,
      refresh,
      revoke,
      close
    });
  }
