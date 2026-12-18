// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  var _denyTs = require("./deny.js");
  function getNativeSqlite() {
    var native = globalThis.__t3HarmonyOriginalWorkspaceNative;
    if (typeof native === "function") { try { native = native(); } catch (_e) { native = null; } }
    if (!native) {
      try {
        var rn = require("react-native");
        if (rn && rn.TurboModuleRegistry) native = rn.TurboModuleRegistry.get("T3HarmonyRendererWorkspace");
      } catch (_e) {}
    }
    if (!native && globalThis.__turboModuleProxy) {
      try {
        native = globalThis.__turboModuleProxy("T3HarmonyRendererWorkspace");
      } catch (_e) {}
    }
    return native && typeof native.sqliteOpen === "function" ? native : null;
  }
  function unwrapNativeResult(raw, op) {
    if (typeof raw !== "string" || raw.length === 0) {
      throw new Error("Harmony SQLite " + op + " returned empty response");
    }
    var parsed = JSON.parse(raw);
    if (!parsed || !parsed.ok) {
      throw new Error(parsed && parsed.error ? String(parsed.error) : "Harmony SQLite " + op + " failed");
    }
    return parsed;
  }
  function normalizeParams(args) {
    if (!args || args.length === 0) return "[]";
    if (args.length === 1 && Array.isArray(args[0])) return JSON.stringify(args[0]);
    return JSON.stringify(args);
  }
  async function openDatabaseAsync(databaseName) {
    var native = getNativeSqlite();
    if (!native) {
      return _denyTs.reject(databaseName);
    }
    var name = String(databaseName || "t3code-client.db");
    unwrapNativeResult(await native.sqliteOpen(name), "open");
    var txChain = Promise.resolve();
    var db = {
      execAsync: async function (sql) {
        unwrapNativeResult(await native.sqliteExec(name, String(sql || "")), "exec");
      },
      runAsync: async function (sql) {
        var params = Array.prototype.slice.call(arguments, 1);
        var res = unwrapNativeResult(await native.sqliteRun(name, String(sql || ""), normalizeParams(params)), "run");
        return { changes: res.changes || 0, lastInsertRowId: res.lastInsertRowId || 0 };
      },
      getAllAsync: async function (sql) {
        var params = Array.prototype.slice.call(arguments, 1);
        var res = unwrapNativeResult(await native.sqliteQuery(name, String(sql || ""), normalizeParams(params)), "query");
        return Array.isArray(res.rows) ? res.rows : [];
      },
      getFirstAsync: async function (sql) {
        var params = Array.prototype.slice.call(arguments, 1);
        var res = unwrapNativeResult(await native.sqliteQuery(name, String(sql || ""), normalizeParams(params)), "query");
        return Array.isArray(res.rows) && res.rows.length > 0 ? res.rows[0] : null;
      },
      withExclusiveTransactionAsync: function (task) {
        var run = txChain.then(async function () {
          unwrapNativeResult(await native.sqliteTransaction(name, "begin"), "begin");
          try {
            var result = await task(db);
            unwrapNativeResult(await native.sqliteTransaction(name, "commit"), "commit");
            return result;
          } catch (err) {
            try {
              await native.sqliteTransaction(name, "rollback");
            } catch (_rbErr) {}
            throw err;
          }
        });
        txChain = run.then(function () {}, function () {});
        return run;
      },
      withTransactionAsync: function (task) {
        return db.withExclusiveTransactionAsync(task);
      },
      closeAsync: async function () {
        unwrapNativeResult(await native.sqliteClose(name), "close");
      }
    };
    return db;
  }
  Object.defineProperty(exports, "openDatabaseAsync", {
    enumerable: true,
    get: function () {
      return openDatabaseAsync;
    }
  });
