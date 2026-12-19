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
  exports.makeOriginalWorkspaceProjection = makeOriginalWorkspaceProjection;
  var _babelRuntimeHelpersAsyncToGenerator = require("@babel/runtime/helpers/asyncToGenerator");
  var _asyncToGenerator = _interopDefault(_babelRuntimeHelpersAsyncToGenerator);
  var _t3toolsContracts = require("@t3tools/contracts");
  var _t3toolsClientRuntimeConnection = require("@t3tools/client-runtime/connection");
  var _t3toolsClientRuntimeStateShell = require("@t3tools/client-runtime/state/shell");
  var _t3toolsClientRuntimeStateThreads = require("@t3tools/client-runtime/state/threads");
  var _t3toolsSharedOrchestrationV2BoundedSnapshot = require("../../../packages/shared/src/orchestrationV2BoundedSnapshot.ts");
  var _effectOption = require("effect/Option");
  var Option = _interopNamespace(_effectOption);
  var _effectSchema = require("effect/Schema");
  var Schema = _interopNamespace(_effectSchema);
  var _effectReactivity = require("effect/reactivity");
  var _originalNativeCatalogTs = require("./originalNativeCatalog.js");
  var EMPTY_CATALOG = {
    isReady: false,
    entries: new Map()
  };
  var READY_EMPTY_CATALOG = {
    isReady: true,
    entries: new Map()
  };
  var emptyDetail = _effectReactivity.AsyncResult.success(_t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE);
  var detailCodec = Schema.decodeUnknownSync(Schema.toCodecJson(_t3toolsContracts.OrchestrationV2ThreadDetailSnapshot));
  var boundedCodec = Schema.decodeUnknownSync(Schema.toCodecJson(_t3toolsContracts.OrchestrationV2ThreadBoundedSnapshot));
  var historyPageCodec = Schema.decodeUnknownSync(Schema.toCodecJson(_t3toolsContracts.OrchestrationV2ThreadHistoryPage));
  var same = (a, b) => a !== null && b !== null && a.environmentId === b.environmentId && a.generation === b.generation;
  function readLease(native) {
    try {
      var bytes = native.originalShellBinding();
      if (typeof bytes !== "string" || bytes.length === 0 || bytes.length > 512) return null;
      var value = JSON.parse(bytes);
      if (value === null || typeof value !== "object" || Array.isArray(value)) return null;
      var row = value;
      var keyCount = Object.keys(row).length;
      if ((keyCount < 5 || keyCount > 7) || typeof row.environmentId !== "string" || !/^[A-Za-z0-9_:.~-]{1,160}$/.test(row.environmentId) || row.environmentId === "." || row.environmentId === ".." || typeof row.generation !== "number" || !Number.isSafeInteger(row.generation) || row.generation <= 0 || row.shell !== true || typeof row.thread !== "boolean" || typeof row.history !== "boolean") return null;
      var seq = typeof row.snapshotSequence === "number" && Number.isSafeInteger(row.snapshotSequence) ? row.snapshotSequence : -1;
      return {
        environmentId: _t3toolsContracts.EnvironmentId.make(row.environmentId),
        generation: row.generation,
        snapshotSequence: seq
      };
    } catch {
      return null;
    }
  }
  function decodeNativeThreadSnapshot(rawJson) {
    if (typeof rawJson !== "string" || rawJson.length === 0) return null;
    var parsed = JSON.parse(rawJson);
    var snap = null;
    try {
      snap = boundedCodec(parsed);
    } catch {
      snap = detailCodec(parsed);
    }
    var projection = snap.projection;
    if (snap.turnItemsOmitLocalVisible === true && Array.isArray(projection.visibleTurnItems)) {
      var seen = new Set(projection.turnItems.map(item => String(item.id)));
      var leading = [];
      for (var i = 0; i < projection.visibleTurnItems.length; i++) {
        var row = projection.visibleTurnItems[i];
        if (row && row.visibility === "local" && row.item && !seen.has(String(row.item.id))) {
          seen.add(String(row.item.id));
          leading.push(row.item);
        }
      }
      if (leading.length > 0) {
        projection = Object.assign({}, projection, {
          turnItems: [...leading, ...projection.turnItems]
        });
      }
    }
    return {
      sequence: snap.snapshotSequence,
      projection: (0, _t3toolsSharedOrchestrationV2BoundedSnapshot.boundedSnapshotProjection)(snap),
      historyCursor: snap.historyCursor ?? null,
      hasMoreHistory: snap.hasMoreHistory === true,
      latestLocalTurnOrdinal: snap.latestLocalTurnOrdinal ?? null
    };
  }
  function mergeNativeHistoryPage(projection, page) {
    var existingKeys = new Set(projection.visibleTurnItems.map(row => `${row.sourceThreadId}:${row.sourceItemId}`));
    var addedVisible = [];
    var turnItemById = new Map(projection.turnItems.map(item => [String(item.id), item]));
    for (var i = 0; i < page.items.length; i++) {
      var row = page.items[i];
      var key = `${row.sourceThreadId}:${row.sourceItemId}`;
      if (!existingKeys.has(key)) {
        existingKeys.add(key);
        addedVisible.push(row);
      }
      if (row.visibility === "local" && row.item && !turnItemById.has(String(row.item.id))) {
        turnItemById.set(String(row.item.id), row.item);
      }
    }
    var mergedVisible = [...addedVisible, ...projection.visibleTurnItems].map((row, position) => row.position === position ? row : Object.assign({}, row, { position }));
    var existingSubagents = new Set(projection.subagents.map(agent => agent.id));
    var addedSubagents = (page.subagents ?? []).filter(agent => !existingSubagents.has(agent.id));
    return Object.assign({}, projection, {
      turnItems: [...turnItemById.values()],
      visibleTurnItems: mergedVisible,
      subagents: addedSubagents.length > 0 ? [...addedSubagents, ...projection.subagents] : projection.subagents
    });
  }
  function loadPreloaded(preloaded) {
    try {
      if (!preloaded) return null;
      var detail = detailCodec(preloaded.wire);
      if (detail.projection.thread.id !== preloaded.threadId || detail.projection.thread.deletedAt !== null || detail.hasMoreHistory === true || detail.historyCursor != null || detail.projection.turnItems.some(row => row.threadId !== preloaded.threadId) || detail.projection.messages.some(row => row.threadId !== preloaded.threadId) || detail.projection.visibleTurnItems.some(row => row.visibility === "local" && row.sourceThreadId !== preloaded.threadId)) return null;
      var state = Object.assign({}, _t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE, {
        sequence: detail.snapshotSequence,
        data: Option.some((0, _t3toolsSharedOrchestrationV2BoundedSnapshot.boundedSnapshotProjection)(detail)),
        status: "cached"
      });
      return {
        lease: preloaded.lease,
        threadId: preloaded.threadId,
        result: _effectReactivity.AsyncResult.success(state)
      };
    } catch {
      return null;
    }
  }

  /** One view in the original registry, no JS connection/session/credential. */
  function makeOriginalWorkspaceProjection(native, registry, preloaded) {
    var source = (0, _originalNativeCatalogTs.makeOriginalNativeCatalog)(native, registry);
    var displayed = _effectReactivity.Atom.make(null).pipe(_effectReactivity.Atom.keepAlive);
    var settled = _effectReactivity.Atom.make(false).pipe(_effectReactivity.Atom.keepAlive);
    // Production calls this without preloaded. No runtime setter, loader or sidecar fallback.
    var detail = loadPreloaded(preloaded);
    var catalogValueAtom = _effectReactivity.Atom.make(get => get(displayed) === null ? (get(settled) ? READY_EMPTY_CATALOG : EMPTY_CATALOG) : get(source.environmentCatalog.catalogValueAtom));
    var environmentCatalog = {
      catalogAtom: _effectReactivity.Atom.make(get => _effectReactivity.AsyncResult.success(get(catalogValueAtom))),
      catalogValueAtom,
      networkStatusValueAtom: _effectReactivity.Atom.make("unknown"),
      stateAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => get(displayed)?.environmentId === id ? get(source.environmentCatalog.stateAtom(id)) : _effectReactivity.AsyncResult.success(_t3toolsClientRuntimeConnection.AVAILABLE_CONNECTION_STATE)))
    };
    var stateValueAtom = _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => get(displayed)?.environmentId === id ? get(source.environmentShell.stateValueAtom(id)) : _t3toolsClientRuntimeStateShell.EMPTY_SHELL_STATE));
    var environmentShell = {
      stateValueAtom,
      stateAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => _effectReactivity.AsyncResult.success(get(stateValueAtom(id))))),
      statusAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => get(stateValueAtom(id)).status)),
      commandHistoryAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => get(stateValueAtom(id)).commandHistory)),
      hasSnapshotAtom: _effectReactivity.Atom.family(id => _effectReactivity.Atom.make(get => Option.isSome(get(stateValueAtom(id)).snapshot)))
    };
    var detailValueAtom = detail === null ? null : _effectReactivity.Atom.make(get => {
      if (!same(get(displayed), detail.lease)) return emptyDetail;
      var snapshot = Option.getOrNull(get(stateValueAtom(detail.lease.environmentId)).snapshot);
      if (snapshot === null || ![...snapshot.threads, ...snapshot.archivedThreads].some(row => row.id === detail.threadId && row.deletedAt === null)) return emptyDetail;
      return detail.result;
    });
    var threadStateAtoms = new Map();
    var threadViewAtoms = new Map();
    var threadLoadedGen = new Map();
    var threadInFlight = new Set();
    var threadHistoryInFlight = new Set();
    function threadKey(environmentId, threadId) {
      return `${environmentId}\0${threadId}`;
    }
    function getThreadBackingAtom(key) {
      var existing = threadStateAtoms.get(key);
      if (existing) return existing;
      var created = _effectReactivity.Atom.make(emptyDetail).pipe(_effectReactivity.Atom.keepAlive);
      threadStateAtoms.set(key, created);
      return created;
    }
    function clearNativeThreads() {
      threadLoadedGen.clear();
      threadInFlight.clear();
      threadHistoryInFlight.clear();
      threadStateAtoms.forEach(atom => registry.set(atom, emptyDetail));
    }
    if (typeof globalThis !== "undefined") {
      globalThis.__t3HarmonyOnDispatchSuccess = (environmentId, payload) => {
        if (disposed) return;
        var cur = registry.get(displayed);
        if (cur === null || cur.environmentId !== environmentId) return;
        var tid = payload && typeof payload === "object" ? (payload.threadId || (payload.command && payload.command.threadId)) : null;
        if (typeof tid === "string" && tid.length > 0) {
          var k = threadKey(environmentId, tid);
          threadLoadedGen.delete(k);
          ensureThreadLoaded(environmentId, tid, cur.generation);
          setTimeout(() => {
            if (disposed) return;
            var c2 = registry.get(displayed);
            if (c2 !== null && c2.environmentId === environmentId) {
              threadLoadedGen.delete(k);
              ensureThreadLoaded(environmentId, tid, c2.generation);
            }
          }, 1500);
        }
      };
    }
    var threadRetryCount = new Map();
    function scheduleThreadRetry(environmentId, threadId, key) {
      var attempt = (threadRetryCount.get(key) || 0) + 1;
      if (attempt > 3) return;
      threadRetryCount.set(key, attempt);
      var delay = attempt === 1 ? 800 : attempt === 2 ? 2000 : 4000;
      setTimeout(() => {
        if (disposed) return;
        var cur = registry.get(displayed);
        if (cur === null || cur.environmentId !== environmentId) return;
        if (threadLoadedGen.get(key) === cur.generation) return;
        ensureThreadLoaded(environmentId, threadId, cur.generation);
      }, delay);
    }
    function ensureThreadLoaded(environmentId, threadId, generation) {
      if (typeof native.readOriginalThread !== "function") return;
      var key = threadKey(environmentId, threadId);
      if (threadLoadedGen.get(key) === generation || threadInFlight.has(key)) return;
      threadInFlight.add(key);
      var backing = getThreadBackingAtom(key);
      void Promise.resolve(native.readOriginalThread(environmentId, threadId)).then(rawJson => {
        threadInFlight.delete(key);
        var currentDisplayed = registry.get(displayed);
        if (disposed || currentDisplayed === null || currentDisplayed.environmentId !== environmentId) return;
        try {
          var decoded = decodeNativeThreadSnapshot(rawJson);
          if (decoded === null || decoded.projection.thread.id !== threadId) {
            scheduleThreadRetry(environmentId, threadId, key);
            return;
          }
          threadRetryCount.delete(key);
          threadLoadedGen.set(key, currentDisplayed.generation);
          var state = Object.assign({}, _t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE, {
            sequence: decoded.sequence,
            data: Option.some(decoded.projection),
            status: "ready",
            error: Option.none(),
            history: {
              historyCursor: decoded.historyCursor,
              hasMoreHistory: decoded.hasMoreHistory,
              loading: false,
              error: null,
              expanded: false,
              latestLocalTurnOrdinal: decoded.latestLocalTurnOrdinal
            }
          });
          registry.set(backing, _effectReactivity.AsyncResult.success(state));
        } catch (err) {
          try { console.warn("[T3Original] decodeNativeThreadSnapshot failed", threadId, String(err)); } catch {}
          scheduleThreadRetry(environmentId, threadId, key);
        }
      }, () => {
        threadInFlight.delete(key);
        scheduleThreadRetry(environmentId, threadId, key);
      });
    }
    function loadEarlierHistory(environmentId, threadId) {
      if (typeof native.readOriginalThreadHistory !== "function") return Promise.resolve();
      var currentDisplayed = registry.get(displayed);
      if (disposed || currentDisplayed === null || currentDisplayed.environmentId !== environmentId) return Promise.resolve();
      var key = threadKey(environmentId, threadId);
      if (threadHistoryInFlight.has(key)) return Promise.resolve();
      var backing = threadStateAtoms.get(key);
      if (!backing) return Promise.resolve();
      var currentResult = registry.get(backing);
      var currentState = _effectReactivity.AsyncResult.getOrElse(currentResult, () => _t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE);
      if (Option.isNone(currentState.data) || !currentState.history.hasMoreHistory || currentState.history.historyCursor === null) {
        return Promise.resolve();
      }
      var cursor = currentState.history.historyCursor;
      var generation = currentDisplayed.generation;
      threadHistoryInFlight.add(key);
      registry.set(backing, _effectReactivity.AsyncResult.success(Object.assign({}, currentState, {
        history: Object.assign({}, currentState.history, {
          loading: true,
          error: null
        })
      })));
      return Promise.resolve(native.readOriginalThreadHistory(environmentId, threadId, cursor)).then(rawJson => {
        threadHistoryInFlight.delete(key);
        var nowDisplayed = registry.get(displayed);
        if (disposed || nowDisplayed === null || nowDisplayed.environmentId !== environmentId || nowDisplayed.generation !== generation) return;
        var latestState = _effectReactivity.AsyncResult.getOrElse(registry.get(backing), () => _t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE);
        if (Option.isNone(latestState.data)) return;
        try {
          if (typeof rawJson !== "string" || rawJson.length === 0) throw new Error("empty-history-page");
          var page = historyPageCodec(JSON.parse(rawJson));
          var mergedProjection = mergeNativeHistoryPage(latestState.data.value, page);
          registry.set(backing, _effectReactivity.AsyncResult.success(Object.assign({}, latestState, {
            sequence: Math.max(latestState.sequence, page.snapshotSequence),
            data: Option.some(mergedProjection),
            history: Object.assign({}, latestState.history, {
              historyCursor: page.hasMoreHistory ? page.nextCursor : null,
              hasMoreHistory: page.hasMoreHistory,
              loading: false,
              error: null,
              expanded: true
            })
          })));
        } catch {
          registry.set(backing, _effectReactivity.AsyncResult.success(Object.assign({}, latestState, {
            history: Object.assign({}, latestState.history, {
              loading: false
            })
          })));
        }
      }, () => {
        threadHistoryInFlight.delete(key);
        var latestState = _effectReactivity.AsyncResult.getOrElse(registry.get(backing), () => _t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE);
        registry.set(backing, _effectReactivity.AsyncResult.success(Object.assign({}, latestState, {
          history: Object.assign({}, latestState.history, {
            loading: false
          })
        })));
      });
    }
    var environmentThreads = {
      stateAtom(environmentId, threadId) {
        if (detail !== null && detailValueAtom !== null && environmentId === detail.lease.environmentId && threadId === detail.threadId) return detailValueAtom;
        var key = threadKey(environmentId, threadId);
        var existingView = threadViewAtoms.get(key);
        if (existingView) return existingView;
        var backing = getThreadBackingAtom(key);
        var view = _effectReactivity.Atom.make(get => {
          var currentDisplayed = get(displayed);
          if (currentDisplayed === null || currentDisplayed.environmentId !== environmentId) return emptyDetail;
          var snapshot = Option.getOrNull(get(stateValueAtom(environmentId)).snapshot);
          if (snapshot === null || ![...snapshot.threads, ...snapshot.archivedThreads].some(row => row.id === threadId && row.deletedAt === null)) return emptyDetail;
          ensureThreadLoaded(environmentId, threadId, currentDisplayed.generation);
          return get(backing);
        });
        threadViewAtoms.set(key, view);
        return view;
      }
    };
    var active = false;
    var disposed = false;
    var run = 0;
    var pending = null;
    var hide = () => {
      clearNativeThreads();
      registry.set(displayed, null);
    };
    function checkOnce() {
      return _checkOnce.apply(this, arguments);
    }
    function _checkOnce() {
      _checkOnce = (0, _asyncToGenerator.default)(function* () {
        if (!active || disposed) return false;
        var witness = readLease(native);
        var seen = registry.get(displayed);
        if (witness === null) {
          hide();
          registry.set(settled, true);
          source.revoke();
          return false;
        }
        if (same(witness, seen)) {
          if (witness.snapshotSequence <= (seen.snapshotSequence ?? -1)) return true; // one tiny native read per refresh tick, no 2 MiB repeat
          var incRevision = run;
          var incAvailable = yield source.refresh();
          if (!active || disposed || run !== incRevision) return false;
          var latestWitness = readLease(native);
          if (!same(witness, latestWitness)) {
            source.revoke();
            return false;
          }
          if (incAvailable) registry.set(displayed, latestWitness);
          return incAvailable;
        }
        hide();
        var revision = run;
        var available = yield source.refresh();
        if (!active || disposed || run !== revision) return false;
        if (!same(witness, readLease(native))) {
          source.revoke();
          return false;
        }
        if (!available) return false; // a valid lease can precede its initial verified snapshot
        registry.set(displayed, witness);
        return true;
      });
      return _checkOnce.apply(this, arguments);
    }
    function poll() {
      if (!active || disposed) return Promise.resolve(false);
      if (pending) return pending;
      var current = checkOnce();
      pending = current;
      var release = () => {
        if (pending === current) pending = null;
      };
      void current.then(release, release);
      return current;
    }
    function resume() {
      if (!disposed) active = true;
    }
    function pause() {
      run++;
      active = false;
      pending = null;
      hide();
    }
    function close() {
      if (disposed) return;
      pause();
      disposed = true;
      source.close(); // no effect on the native owner's socket, tab or task
    }
    return Object.freeze({
      environmentCatalog,
      environmentShell,
      environmentThreads,
      loadEarlierHistory,
      poll,
      resume,
      pause,
      close
    });
  }
