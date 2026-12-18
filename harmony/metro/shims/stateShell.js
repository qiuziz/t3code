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
  Object.defineProperty(exports, "shellEnvironment", {
    enumerable: true,
    get: function () {
      return shellEnvironment;
    }
  });
  Object.defineProperty(exports, "environmentShell", {
    enumerable: true,
    get: function () {
      return environmentShell;
    }
  });
  Object.defineProperty(exports, "environmentSnapshotAtom", {
    enumerable: true,
    get: function () {
      return environmentSnapshotAtom;
    }
  });
  Object.defineProperty(exports, "environmentShellSummaryAtom", {
    enumerable: true,
    get: function () {
      return environmentShellSummaryAtom;
    }
  });
  Object.defineProperty(exports, "shellCachesReadAtom", {
    enumerable: true,
    get: function () {
      return shellCachesReadAtom;
    }
  });
  exports.useEnvironmentShellReadiness = useEnvironmentShellReadiness;
  var _t3HarmonyInternalOriginalNativeOwnerReadOnlyData = require("./originalWorkspaceData.js");
  var _t3toolsClientRuntimeStateConnections = require("@t3tools/client-runtime/state/connections");
  var _t3toolsClientRuntimeStateShell = require("@t3tools/client-runtime/state/shell");
  var _effectAtomReact = require("@effect/atom-react");
  var _effectOption = require("effect/Option");
  var Option = _interopNamespace(_effectOption);
  var _effectReactivity = require("effect/reactivity");
  var _connectionCatalog = require("./connectionCatalog.js");
  var _connectionRuntime = require("./connectionRuntime.js");
  // Derived from the SHA-verified original iOS mobile source.

  var shellEnvironment = (0, _t3toolsClientRuntimeStateShell.createShellEnvironmentAtoms)(_connectionRuntime.connectionAtomRuntime);
  var environmentShell = _t3HarmonyInternalOriginalNativeOwnerReadOnlyData.originalWorkspaceData.environmentShell;
  var environmentSnapshotAtom = (0, _t3toolsClientRuntimeStateShell.createEnvironmentSnapshotAtom)(environmentShell.stateAtom);
  var environmentShellSummaryAtom = (0, _t3toolsClientRuntimeStateShell.createEnvironmentShellSummaryAtom)({
    catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
    shellStateValueAtom: environmentShell.stateValueAtom
  });
  var EMPTY_ENVIRONMENT_SHELL_STATE_ATOM = _effectReactivity.Atom.make(_t3toolsClientRuntimeStateShell.EMPTY_SHELL_STATE);
  var shellStatus = state => state.status;
  var shellHasError = state => Option.isSome(state.error);
  // The empty placeholder stands until the environment has read its cached shell.
  var shellCacheRead = state => state !== _t3toolsClientRuntimeStateShell.EMPTY_SHELL_STATE;
  var shellCacheReadAtom = _effectReactivity.Atom.family(environmentId => _effectReactivity.Atom.make(get => shellCacheRead(get(environmentShell.stateValueAtom(environmentId)))));

  /**
   * True once every enabled environment has read its cached shell. A list that paints before
   * then gets the cached rows of one environment at a time.
   */
  var shellCachesReadAtom = _effectReactivity.Atom.make(get => {
    var catalog = get(_connectionCatalog.environmentCatalog.catalogValueAtom);
    if (!catalog.isReady) return false;
    // Reads every environment, so each one loads its cache now and not after the one before it.
    var allRead = true;
    for (var environmentId of (0, _t3toolsClientRuntimeStateConnections.enabledEnvironmentIds)(catalog)) {
      if (!get(shellCacheReadAtom(environmentId))) allRead = false;
    }
    return allRead;
  }).pipe(_effectReactivity.Atom.withLabel("mobile-shell-caches-read"));
  function useEnvironmentShellReadiness(environmentId) {
    var atom = environmentId === null ? EMPTY_ENVIRONMENT_SHELL_STATE_ATOM : environmentShell.stateValueAtom(environmentId);
    return {
      status: (0, _effectAtomReact.useAtomValue)(atom, shellStatus),
      hasError: (0, _effectAtomReact.useAtomValue)(atom, shellHasError),
      cacheRead: (0, _effectAtomReact.useAtomValue)(atom, shellCacheRead)
    };
  }
