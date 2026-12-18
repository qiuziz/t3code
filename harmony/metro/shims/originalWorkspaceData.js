// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "originalWorkspaceData", {
    enumerable: true,
    get: function () {
      return originalWorkspaceData;
    }
  });
  var _reactNative = require("react-native");
  var _appsMobileSrcStateAtomRegistry = require("../../../apps/mobile/src/state/atom-registry");
  var _appsMobileSrcLibFoundationFastRefresh = require("../../../apps/mobile/src/lib/foundation-fast-refresh");
  var _originalWorkspaceProjectionTs = require("./originalWorkspaceProjection.js");
  var _originalWorkspacePollingTs = require("./originalWorkspacePolling.js");
  var native = () => _reactNative.TurboModuleRegistry.get("T3HarmonyRendererWorkspace");
  if (typeof globalThis !== "undefined") globalThis.__t3HarmonyOriginalWorkspaceNative = native;

  // Access only the genuine window-local owner of the existing paired session.
  // A first frame or foreground transition cannot open, visit, or select a thread.
  var originalWorkspaceData = (0, _originalWorkspaceProjectionTs.makeOriginalWorkspaceProjection)({
    originalShellBinding: () => native()?.originalShellBinding() ?? "",
    readOriginalShell: (environmentId, generation) => native()?.readOriginalShell(environmentId, generation) ?? "",
    readOriginalThread: (environmentId, threadId) => native()?.readOriginalThread?.(environmentId, threadId) ?? Promise.resolve(""),
    readOriginalThreadHistory: (environmentId, threadId, cursor) => native()?.readOriginalThreadHistory?.(environmentId, threadId, cursor) ?? Promise.resolve("")
  }, _appsMobileSrcStateAtomRegistry.appAtomRegistry);
  var release = (0, _originalWorkspacePollingTs.installOriginalWorkspacePolling)(originalWorkspaceData, _reactNative.AppState);
  (0, _appsMobileSrcLibFoundationFastRefresh.disposeOnFoundationReplace)(typeof module === "undefined" ? undefined : module.hot, release);
