// Derived from apps/mobile/src/state/shell.ts for Harmony RNOH (compiled by Metro)
"use strict";

Object.defineProperty(exports, "__esModule", { value: true });

var _originalWorkspaceData = require("./originalWorkspaceData.js");
var _connections = require("@t3tools/client-runtime/state/connections");
var _shell = require("@t3tools/client-runtime/state/shell");
var _atomReact = require("@effect/atom-react");
var Option = require("effect/Option");
var Atom = require("effect/reactivity/Atom");
var _connectionCatalog = require("./connectionCatalog.js");
var _connectionRuntime = require("./connectionRuntime.js");

var shellEnvironment = _shell.createShellEnvironmentAtoms(_connectionRuntime.connectionAtomRuntime);
var environmentShell = _originalWorkspaceData.originalWorkspaceData.environmentShell;
var environmentSnapshotAtom = _shell.createEnvironmentSnapshotAtom(environmentShell.stateAtom);

var EMPTY_ENVIRONMENT_SHELL_STATE_ATOM = Atom.make(_shell.EMPTY_SHELL_STATE);

var shellStatus = function (state) { return state.status; };
var shellHasError = function (state) { return Option.isSome(state.error); };
var shellCacheRead = function (state) { return state !== _shell.EMPTY_SHELL_STATE; };
var shellSynced = function (state) { return state.status === "live"; };

var shellCacheReadAtom = Atom.family(function (environmentId) {
  return Atom.make(function (get) {
    return shellCacheRead(get(environmentShell.stateValueAtom(environmentId)));
  });
});

var shellCachesReadAtom = Atom.make(function (get) {
  var catalog = get(_connectionCatalog.environmentCatalog.catalogValueAtom);
  if (!catalog.isReady) return false;
  var allRead = true;
  for (var environmentId of _connections.enabledEnvironmentIds(catalog)) {
    if (!get(shellCacheReadAtom(environmentId))) allRead = false;
  }
  return allRead;
}).pipe(Atom.withLabel("mobile-shell-caches-read"));

function useShellRemovedThread(environmentId, threadId) {
  return _atomReact.useAtomValue(
    environmentId === null
      ? EMPTY_ENVIRONMENT_SHELL_STATE_ATOM
      : environmentShell.stateValueAtom(environmentId),
    function (state) {
      return threadId !== null && state.removedAt.has(threadId);
    }
  );
}

function useEnvironmentShellReadiness(environmentId) {
  var atom =
    environmentId === null
      ? EMPTY_ENVIRONMENT_SHELL_STATE_ATOM
      : environmentShell.stateValueAtom(environmentId);
  return {
    status: _atomReact.useAtomValue(atom, shellStatus),
    hasError: _atomReact.useAtomValue(atom, shellHasError),
    cacheRead: _atomReact.useAtomValue(atom, shellCacheRead),
    synced: _atomReact.useAtomValue(atom, shellSynced),
  };
}

exports.shellEnvironment = shellEnvironment;
exports.environmentShell = environmentShell;
exports.environmentSnapshotAtom = environmentSnapshotAtom;
exports.shellCachesReadAtom = shellCachesReadAtom;
exports.useShellRemovedThread = useShellRemovedThread;
exports.useEnvironmentShellReadiness = useEnvironmentShellReadiness;
