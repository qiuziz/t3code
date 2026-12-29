// Derived from apps/mobile/src/state/threads.ts for Harmony RNOH (compiled by Metro)
"use strict";

Object.defineProperty(exports, "__esModule", { value: true });

var _originalWorkspaceData = require("./originalWorkspaceData.js");
var _threadRequests = require("@t3tools/client-runtime/state/thread-requests");
var _atomReact = require("@effect/atom-react");
var _threads = require("@t3tools/client-runtime/state/threads");
var _shellRuntime = require("@t3tools/client-runtime/state/shell");
var _runtimeState = require("@t3tools/client-runtime/state/runtime");
var Atom = require("effect/reactivity/Atom");
var _connectionCatalog = require("./connectionCatalog.js");
var _connectionRuntime = require("./connectionRuntime.js");
var _scopedEntities = require("../../../apps/mobile/src/lib/scopedEntities");
var _atomRegistry = require("../../../apps/mobile/src/state/atom-registry");
var _pendingThreadCreation = require("../../../apps/mobile/src/state/pending-thread-creation");
var _server = require("../../../apps/mobile/src/state/server");
var _shell = require("./stateShell.js");
var _presentation = require("../../../apps/mobile/src/state/presentation");
var _threadOutbox = require("../../../apps/mobile/src/state/thread-outbox");

var threadFamilies = _threads.createThreadFamilyAtoms(
  _connectionRuntime.connectionAtomRuntime,
  _shell.environmentShell.stateAtom
);
var olderSettledThreads = _threads.createOlderSettledThreadAtoms(
  _connectionRuntime.connectionAtomRuntime,
  _shell.environmentShell.stateAtom
);
var _baseThreadEnvironment = _threads.createThreadEnvironmentAtoms(
  _connectionRuntime.connectionAtomRuntime,
  threadFamilies.snapshotAtom,
  _shell.environmentShell.commandHistoryAtom
);
var threadEnvironment = Object.assign({}, _baseThreadEnvironment, {
  loadEarlierHistory: {
    label: (_baseThreadEnvironment.loadEarlierHistory && _baseThreadEnvironment.loadEarlierHistory.label) || "load earlier thread history",
    runPromise: function (_registry, req) {
      return _originalWorkspaceData.originalWorkspaceData.loadEarlierHistory(
        req.environmentId,
        req.input.threadId
      );
    },
  },
});

var environmentThreads = _originalWorkspaceData.originalWorkspaceData.environmentThreads;
var environmentThreadDetails = _threads.createEnvironmentThreadDetailAtoms(
  environmentThreads.stateAtom
);

var appOpenedAtAtom = Atom.make(0).pipe(
  Atom.keepAlive,
  Atom.withLabel("mobile-app-opened-at")
);
var appReturningAtom = _shellRuntime.createAppReturningAtom(appOpenedAtAtom);
var shownConnectionPhaseAtom = _shellRuntime.createShownConnectionPhaseAtom({
  connectionPhaseAtom: _presentation.environmentPresentations.connectionPhaseAtom,
  appReturningAtom: appReturningAtom,
});

var environmentThreadShells = _threads.createEnvironmentThreadShellAtoms({
  catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
  connectionPhaseAtom: shownConnectionPhaseAtom,
  snapshotAtom: threadEnvironment.snapshotAtom,
  shellStateAtom: _shell.environmentShell.stateValueAtom,
  threadFamilyAtom: threadFamilies.familyAtom,
  hiddenThreadTagsAtom: _server.serverEnvironment.hiddenThreadTagsAtom,
  threadGroupsEnabledAtom: _server.serverEnvironment.threadGroupsEnabledAtom,
});

var foregroundReturnsAtom = Atom.make(0).pipe(
  Atom.keepAlive,
  Atom.withLabel("mobile-foreground-returns")
);

function mountedFlag(label) {
  var flag = Atom.make(false).pipe(Atom.keepAlive, Atom.withLabel(label));
  var mount = Atom.make(function (get) {
    var registry = get.registry;
    registry.set(flag, true);
    get.addFinalizer(function () {
      return registry.set(flag, false);
    });
    return null;
  }).pipe(Atom.withLabel(label + "-mount"));
  return { flag: flag, mount: mount };
}

var threadListOnScreen = mountedFlag("mobile-thread-list-on-screen");
var liveThreadRowView = mountedFlag("mobile-live-thread-row-view");
var noViewAtom = Atom.make(null).pipe(Atom.keepAlive, Atom.withLabel("mobile-no-view"));

var steadyShells = _shellRuntime.createSteadyShellAtoms({
  catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
  snapshotAtom: threadEnvironment.snapshotAtom,
  shellStateAtom: _shell.environmentShell.stateValueAtom,
  rowActionsAtom: threadEnvironment.rowActionsAtom,
  connectionStateAtom: _connectionCatalog.environmentCatalog.stateAtom,
  serverConfigValueAtom: _server.serverEnvironment.configValueAtom,
  foregroundAtom: foregroundReturnsAtom,
  appOpenedAtAtom: appOpenedAtAtom,
  onScreenAtom: Atom.make(function (get) {
    return get(threadListOnScreen.flag) && !get(liveThreadRowView.flag);
  }),
});

var steadyShellsHoldingAtom = steadyShells.holdingAtom;
var staleThreadRowEnvironmentIdsAtom = steadyShells.staleRowEnvironmentIdsAtom;
var syncingThreadsEnvironmentIdsAtom = steadyShells.syncingEnvironmentIdsAtom;
var quietThreadSyncAtom = steadyShells.quietSyncAtom;
var unconfirmedEnvironmentAtom = steadyShells.unconfirmedAtom;

function showLatestThreadRows() {
  _atomRegistry.appAtomRegistry.update(steadyShells.latestRequestsAtom, function (count) {
    return count + 1;
  });
}

function useThreadListOnScreen(visible) {
  _atomReact.useAtomMount(visible ? threadListOnScreen.mount : noViewAtom);
}

function useLiveThreadRows() {
  _atomReact.useAtomMount(liveThreadRowView.mount);
}

var steadyNavigationShells = _threads.createEnvironmentThreadShellAtoms({
  catalogValueAtom: _connectionCatalog.environmentCatalog.catalogValueAtom,
  connectionPhaseAtom: shownConnectionPhaseAtom,
  snapshotAtom: steadyShells.snapshotAtom,
  shellStateAtom: _shell.environmentShell.stateValueAtom,
  threadFamilyAtom: threadFamilies.familyAtom,
  hiddenThreadTagsAtom: _server.serverEnvironment.hiddenThreadTagsAtom,
  threadGroupsEnabledAtom: _server.serverEnvironment.threadGroupsEnabledAtom,
});
var steadyNavigationThreadShellsAtom = steadyNavigationShells.navigationThreadShellsAtom;
var searchThreadShellsAtom = environmentThreadShells.liveNavigationThreadShellsAtom;
var childThreadApprovalsAtom = _threadRequests.createChildThreadApprovalsAtom({
  childThreadInputsAtom: environmentThreadShells.childThreadInputsAtom,
  pendingRequestsAtom: environmentThreadDetails.pendingRequestsAtom,
});

var OPENING_THREAD_HOLD_MS = 3000;

function startOpeningEnvironmentThread(environmentId, threadId) {
  var selection = _pendingThreadCreation.selectThreadCreationDetail({
    threadRef: { environmentId: environmentId, threadId: threadId },
    threadKey: _scopedEntities.scopedThreadKey(environmentId, threadId),
    queuedMessagesByThreadKey: _atomRegistry.appAtomRegistry.get(
      _threadOutbox.threadOutboxManager.queuedMessagesByThreadKeyAtom
    ),
    outcomes: _atomRegistry.appAtomRegistry.get(
      _pendingThreadCreation.pendingThreadCreationOutcomesAtom
    ),
  });
  if (selection.detailRef === null) return;
  var release = _atomRegistry.appAtomRegistry.mount(
    environmentThreads.stateAtom(environmentId, threadId)
  );
  setTimeout(release, OPENING_THREAD_HOLD_MS);
}

function installIdleThreadPages() {
  return _threads.startIdleThreadPageSaver({
    registry: _atomRegistry.appAtomRegistry,
    threadsAtom: environmentThreadShells.liveNavigationThreadShellsAtom,
    save: function (ref) {
      void _runtimeState.runAtomCommand(
        _atomRegistry.appAtomRegistry,
        threadEnvironment.saveLatestPage,
        { environmentId: ref.environmentId, input: { threadId: ref.threadId } },
        { reportFailure: false }
      );
    },
  });
}

exports.threadFamilies = threadFamilies;
exports.olderSettledThreads = olderSettledThreads;
exports.threadEnvironment = threadEnvironment;
exports.environmentThreads = environmentThreads;
exports.environmentThreadDetails = environmentThreadDetails;
exports.appOpenedAtAtom = appOpenedAtAtom;
exports.appReturningAtom = appReturningAtom;
exports.shownConnectionPhaseAtom = shownConnectionPhaseAtom;
exports.environmentThreadShells = environmentThreadShells;
exports.foregroundReturnsAtom = foregroundReturnsAtom;
exports.steadyShellsHoldingAtom = steadyShellsHoldingAtom;
exports.staleThreadRowEnvironmentIdsAtom = staleThreadRowEnvironmentIdsAtom;
exports.syncingThreadsEnvironmentIdsAtom = syncingThreadsEnvironmentIdsAtom;
exports.quietThreadSyncAtom = quietThreadSyncAtom;
exports.unconfirmedEnvironmentAtom = unconfirmedEnvironmentAtom;
exports.showLatestThreadRows = showLatestThreadRows;
exports.useThreadListOnScreen = useThreadListOnScreen;
exports.useLiveThreadRows = useLiveThreadRows;
exports.steadyNavigationThreadShellsAtom = steadyNavigationThreadShellsAtom;
exports.searchThreadShellsAtom = searchThreadShellsAtom;
exports.childThreadApprovalsAtom = childThreadApprovalsAtom;
exports.startOpeningEnvironmentThread = startOpeningEnvironmentThread;
exports.installIdleThreadPages = installIdleThreadPages;
