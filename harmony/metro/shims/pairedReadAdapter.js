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
  Object.defineProperty(exports, "IOS_MOBILE_SOURCE", {
    enumerable: true,
    get: function () {
      return IOS_MOBILE_SOURCE;
    }
  });
  exports.createHarmonyPairedReadAdapter = createHarmonyPairedReadAdapter;
  var _babelRuntimeHelpersAsyncToGenerator = require("@babel/runtime/helpers/asyncToGenerator");
  var _asyncToGenerator = _interopDefault(_babelRuntimeHelpersAsyncToGenerator);
  // Harmony platform boundary for the original iOS 2.5 Effect/Atom state, not a new store.

  var IOS_MOBILE_SOURCE = "276d1ee5fa90b8f0d46ef42049aca2ce6325aa91";

  /**
   * Native is the only issuer. It uses the existing paired owner, checks generation and
   * authorization before releasing a reply, and never exposes a URL, token or generic RPC.
   * Reads may only see already possessed snapshots or independently verified read-only projections.
   * No stock history/subscribe, visit, pairing or write fallback may sit behind this port.
   */

  var record = raw => typeof raw === "object" && raw !== null && !Array.isArray(raw) ? raw : null;
  var id = value => typeof value === "string" && /^[A-Za-z0-9_:.~-]{1,160}$/.test(value) && value !== "." && value !== "..";
  var cursor = value => typeof value === "string" && value.length <= 2048 && value.length > 0 && value.trim() === value;
  var no = reason => ({
    kind: "unavailable",
    reason
  });
  var matches = (a, b) => a.environmentId === b.environmentId && a.generation === b.generation;
  function bindingFrom(raw) {
    var b = record(raw);
    if (b === null || !id(b.environmentId) || typeof b.generation !== "number" || !Number.isSafeInteger(b.generation) || b.generation <= 0 || typeof b.shell !== "boolean" || typeof b.thread !== "boolean" || typeof b.history !== "boolean" || b.history && !b.thread) return null;
    return {
      environmentId: b.environmentId,
      generation: b.generation,
      shell: b.shell,
      thread: b.thread,
      history: b.history
    };
  }
  var MAX_HISTORY_THREADS = 16;
  var MAX_RECENT_CURSORS = 32;
  function createHarmonyPairedReadAdapter(port, codecs) {
    var closed = false;
    var bound = null;
    var fence = null;
    var history = new Map();
    // A newer detail load supersedes an older async detail/page receipt for the same thread.
    var detailReads = new Map();
    function observe(next) {
      if (closed) return null;
      if (next !== null && fence !== null && next.generation < fence.generation) return null;
      if (next !== null && fence !== null && next.generation === fence.generation && !matches(next, fence)) {
        next = null;
      }
      // Once native reports invalid/revoked, its same old epoch cannot be reopened.
      if (next !== null && bound === null && fence?.generation === next.generation) return null;
      if (next === null || bound === null || !matches(next, bound) || next.history !== bound.history || next.thread !== bound.thread) {
        history.clear();
        detailReads.clear();
      }
      bound = next;
      if (next !== null) fence = {
        environmentId: next.environmentId,
        generation: next.generation
      };
      return next;
    }
    function current() {
      return _current.apply(this, arguments);
    }
    function _current() {
      _current = (0, _asyncToGenerator.default)(function* () {
        if (closed) return null;
        try {
          return observe(bindingFrom(yield port.binding()));
        } catch {
          return observe(null);
        }
      });
      return _current.apply(this, arguments);
    }
    function read(_x, _x2, _x3, _x4, _x5, _x6) {
      return _read.apply(this, arguments);
    }
    function _read() {
      _read = (0, _asyncToGenerator.default)(function* (owner, feature, invoke, decode, threadId, requestedCursor) {
        if (closed) return no("closed");
        if (!owner[feature]) return no("unsupported");
        var wire;
        try {
          wire = yield invoke({
            environmentId: owner.environmentId,
            generation: owner.generation
          });
        } catch {
          return no(closed ? "closed" : "failed");
        }
        var after = yield current();
        if (closed) return no("closed");
        if (after === null || !matches(owner, after) || !after[feature]) return no("stale");
        var reply = record(wire);
        if (reply === null || reply.environmentId !== owner.environmentId || reply.generation !== owner.generation || reply.feature !== feature || reply.threadId !== threadId || reply.cursor !== requestedCursor) return no("invalid");
        if (reply.kind === "missing") return no("missing");
        if (reply.kind !== "projection" || reply.provenance !== "native-cache" && reply.provenance !== "native-projection") return no("invalid");
        try {
          var value = decode(reply.value);
          return {
            kind: "available",
            value,
            provenance: reply.provenance
          };
        } catch {
          // Preserve upstream missing/failure semantics, not fabricated empty projections.
          return no("invalid");
        }
      });
      return _read.apply(this, arguments);
    }
    function readShell(_x7) {
      return _readShell.apply(this, arguments);
    }
    function _readShell() {
      _readShell = (0, _asyncToGenerator.default)(function* (environmentId) {
        if (closed) return no("closed");
        if (!id(environmentId)) return no("wrong-owner");
        var owner = yield current();
        if (owner === null) return no("unbound");
        if (owner.environmentId !== environmentId) return no("wrong-owner");
        return read(owner, "shell", lease => port.readShell(lease), codecs.shell);
      });
      return _readShell.apply(this, arguments);
    }
    function readThread(_x8, _x9) {
      return _readThread.apply(this, arguments);
    }
    function _readThread() {
      _readThread = (0, _asyncToGenerator.default)(function* (environmentId, threadId) {
        if (closed) return no("closed");
        if (!id(environmentId) || !id(threadId)) return no("wrong-owner");
        var owner = yield current();
        if (owner === null) return no("unbound");
        if (owner.environmentId !== environmentId) return no("wrong-owner");
        if (!owner.thread) return no("unsupported");
        if (!detailReads.has(threadId) && detailReads.size >= MAX_HISTORY_THREADS) {
          var oldest = detailReads.keys().next().value;
          if (oldest !== undefined) {
            detailReads.delete(oldest);
            history.delete(oldest);
          }
        }
        var attempt = {};
        detailReads.set(threadId, attempt);
        history.delete(threadId);
        var result = yield read(owner, "thread", lease => port.readThread(lease, threadId), codecs.thread, threadId);
        if (result.kind !== "available") return result;
        if (detailReads.get(threadId) !== attempt) return no("stale");
        var view = result.value;
        if (view.projection.thread.id !== threadId) return no("invalid");
        if (owner.history && bound?.history && view.hasMoreHistory === true && cursor(view.historyCursor)) {
          history.set(threadId, {
            next: view.historyCursor,
            used: new Set(),
            snapshotSequence: view.snapshotSequence,
            busy: false
          });
        }
        return result;
      });
      return _readThread.apply(this, arguments);
    }
    function readEarlier(_x0, _x1, _x10) {
      return _readEarlier.apply(this, arguments);
    }
    function _readEarlier() {
      _readEarlier = (0, _asyncToGenerator.default)(function* (environmentId, threadId, requestedCursor) {
        if (closed) return no("closed");
        if (!id(environmentId) || !id(threadId)) return no("wrong-owner");
        var owner = yield current();
        if (owner === null) return no("unbound");
        if (owner.environmentId !== environmentId) return no("wrong-owner");
        if (!owner.history) return no("unsupported");
        var state = history.get(threadId);
        if (state === undefined || !cursor(requestedCursor) || state.next !== requestedCursor) return no("stale");
        if (state.busy) return no("busy");
        state.busy = true;
        try {
          var result = yield read(owner, "history", lease => port.readEarlier(lease, threadId, requestedCursor), codecs.history, threadId, requestedCursor);
          if (result.kind !== "available") return result;
          if (history.get(threadId) !== state) return no("stale");
          var page = result.value;
          if (page.snapshotSequence < state.snapshotSequence || (page.hasMoreHistory ? !cursor(page.nextCursor) || page.nextCursor === requestedCursor || state.used.has(page.nextCursor) : page.nextCursor !== null)) return no("invalid");
          state.used.add(requestedCursor);
          if (state.used.size > MAX_RECENT_CURSORS) {
            var oldest = state.used.values().next().value;
            if (oldest !== undefined) state.used.delete(oldest);
          }
          state.next = page.nextCursor;
          // Preserve official item IDs, fork lineage, view order, subagents, and history gap metadata.
          return result;
        } finally {
          state.busy = false;
        }
      });
      return _readEarlier.apply(this, arguments);
    }
    return Object.freeze({
      readShell,
      readThread,
      readEarlier,
      close() {
        // This releases only the JS view. It cannot close or stop the native Desktop agent.
        closed = true;
        bound = null;
        history.clear();
        detailReads.clear();
      }
    });
  }
