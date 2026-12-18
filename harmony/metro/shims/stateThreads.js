// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "threadFamilies", {
    enumerable: true,
    get: function () {
      return threadFamilies;
    }
  });
  Object.defineProperty(exports, "olderSettledThreads", {
    enumerable: true,
    get: function () {
      return olderSettledThreads;
    }
  });
  Object.defineProperty(exports, "threadEnvironment", {
    enumerable: true,
    get: function () {
      return threadEnvironment;
    }
  });
  Object.defineProperty(exports, "environmentThreads", {
    enumerable: true,
    get: function () {
      return environmentThreads;
    }
  });
  Object.defineProperty(exports, "environmentThreadDetails", {
    enumerable: true,
    get: function () {
      return environmentThreadDetails;
    }
  });
  Object.defineProperty(exports, "environmentThreadShells", {
    enumerable: true,
    get: function () {
      return environmentThreadShells;
    }
  });
  Object.defineProperty(exports, "steadyShellsHoldingAtom", {
    enumerable: true,
    get: function () {
      return steadyShellsHoldingAtom;
    }
  });
  Object.defineProperty(exports, "steadyNavigationThreadShellsAtom", {
    enumerable: true,
    get: function () {
      return steadyNavigationThreadShellsAtom;
    }
  });
  Object.defineProperty(exports, "childThreadApprovalsAtom", {
    enumerable: true,
    get: function () {
      return childThreadApprovalsAtom;
    }
  });
  exports.startOpeningEnvironmentThread = startOpeningEnvironmentThread;
  exports.useEnvironmentThread = useEnvironmentThread;
  var _t3HarmonyInternalOriginalNativeOwnerReadOnlyData = require("./originalWorkspaceData.js");
  var _t3toolsClientRuntimeStateThreadRequests = require("@t3tools/client-runtime/state/thread-requests");
  var _effectAtomReact = require("@effect/atom-react");
  var _t3toolsClientRuntimeStateThreads = require("@t3tools/client-runtime/state/threads");
  var _t3toolsClientRuntimeStateShell = require("@t3tools/client-runtime/state/shell");
  var _effectReactivity = require("effect/reactivity");
  var _connectionCatalog = require("./connectionCatalog.js");
  var _connectionRuntime = require("./connectionRuntime.js");
  var _libScopedEntities = require("../../../apps/mobile/src/lib/scopedEntities");
  var _atomRegistry = require("../../../apps/mobile/src/state/atom-registry");
  var _pendingThreadCreation = require("../../../apps/mobile/src/state/pending-thread-creation");
  var _server = require("../../../apps/mobile/src/state/server");
  var _shell = require("./stateShell.js");
  var _presentation = require("../../../apps/mobile/src/state/presentation");
  var _threadOutbox = require("../../../apps/mobile/src/state/thread-outbox");
  // Derived from the SHA-verified original iOS mobile source.

  var threadFamilies = (0, _t3toolsClientRuntimeStateThreads.createThreadFamilyAtoms)(_connectionRuntime.connectionAtomRuntime, _shell.environmentShell.stateAtom);
  var olderSettledThreads = (0, _t3toolsClientRuntimeStateThreads.createOlderSettledThreadAtoms)(_connectionRuntime.connectionAtomRuntime, _shell.environmentShell.stateAtom);
  var _baseThreadEnvironment = (0, _t3toolsClientRuntimeStateThreads.createThreadEnvironmentAtoms)(_connectionRuntime.connectionAtomRuntime, threadFamilies.snapshotAtom, _shell.environmentShell.statusAtom, _shell.environmentShell.commandHistoryAtom);
  var threadEnvironment = Object.assign({}, _baseThreadEnvironment, {
    loadEarlierHistory: {
      label: _baseThreadEnvironment.loadEarlierHistory?.label ?? "load earlier thread history",
      runPromise: (_registry, req) => _t3HarmonyInternalOriginalNativeOwnerReadOnlyData.originalWorkspaceData.loadEarlierHistory(req.environmentId, req.input.threadId)
    }
  });
  var environmentThreads = _t3HarmonyInternalOriginalNativeOwnerReadOnlyData.originalWorkspaceData.environmentThreads;
  var environmentThreadDetails = (0, _t3toolsClientRuntimeStateThreads.createEnvironmentThreadDetailAtoms)(environmentThreads.stateAtom);
  var environmentThreadShells = (0, _t3toolsClientRuntimeStateThreads.createEnvironmentThreadShellAtoms)({
    catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
    connectionPhaseAtom: _presentation.environmentPresentations.connectionPhaseAtom,
    snapshotAtom: threadEnvironment.snapshotAtom,
    hiddenThreadTagsAtom: _server.serverEnvironment.hiddenThreadTagsAtom
  });
  var steadyShells = (0, _t3toolsClientRuntimeStateShell.createSteadyShellAtoms)({
    catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
    snapshotAtom: threadEnvironment.snapshotAtom,
    shellStateAtom: _shell.environmentShell.stateValueAtom,
    rowActionsAtom: threadEnvironment.rowActionsAtom,
    connectionStateAtom: _connectionCatalog.environmentCatalog.stateAtom
  });
  /**
   * The threads that lists arrange. Rows wait while their environment synchronizes, so a list
   * changes once when environments connect, not once per environment.
   */
  var steadyShellsHoldingAtom = steadyShells.holdingAtom;
  var steadyNavigationThreadShellsAtom = (0, _t3toolsClientRuntimeStateThreads.createEnvironmentThreadShellAtoms)({
    catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
    connectionPhaseAtom: _presentation.environmentPresentations.connectionPhaseAtom,
    snapshotAtom: steadyShells.snapshotAtom,
    hiddenThreadTagsAtom: _server.serverEnvironment.hiddenThreadTagsAtom
  }).navigationThreadShellsAtom;
  var childThreadApprovalsAtom = (0, _t3toolsClientRuntimeStateThreadRequests.createChildThreadApprovalsAtom)({
    childThreadInputsAtom: environmentThreadShells.childThreadInputsAtom,
    pendingRequestsAtom: environmentThreadDetails.pendingRequestsAtom
  });

  // Long enough for the opened screen to subscribe; its subscription keeps the thread after this.
  var OPENING_THREAD_HOLD_MS = 3_000;

  /**
   * Starts loading a thread being opened before its screen renders and subscribes, which
   * otherwise waits for navigation to commit.
   */
  function startOpeningEnvironmentThread(environmentId, threadId) {
    // A thread whose creation is still queued would load as not found and stay deleted;
    // the opened screen loads it once creation is delivered.
    var _selectThreadCreation = (0, _pendingThreadCreation.selectThreadCreationDetail)({
        threadRef: {
          environmentId,
          threadId
        },
        threadKey: (0, _libScopedEntities.scopedThreadKey)(environmentId, threadId),
        queuedMessagesByThreadKey: _atomRegistry.appAtomRegistry.get(_threadOutbox.threadOutboxManager.queuedMessagesByThreadKeyAtom),
        outcomes: _atomRegistry.appAtomRegistry.get(_pendingThreadCreation.pendingThreadCreationOutcomesAtom)
      }),
      detailRef = _selectThreadCreation.detailRef;
    if (detailRef === null) return;
    var release = _atomRegistry.appAtomRegistry.mount(environmentThreads.stateAtom(environmentId, threadId));
    setTimeout(release, OPENING_THREAD_HOLD_MS);
  }
  var EMPTY_THREAD_STATE_ATOM = _effectReactivity.Atom.make(_effectReactivity.AsyncResult.success(_t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE)).pipe(_effectReactivity.Atom.withLabel("mobile-environment-thread:empty"));
  function useEnvironmentThread(environmentId, threadId) {
    var result = (0, _effectAtomReact.useAtomValue)(environmentId !== null && threadId !== null ? environmentThreads.stateAtom(environmentId, threadId) : EMPTY_THREAD_STATE_ATOM);
    var state = _effectReactivity.AsyncResult.getOrElse(result, () => _t3toolsClientRuntimeStateThreads.EMPTY_ENVIRONMENT_THREAD_STATE);
    return state;
  }
