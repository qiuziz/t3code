// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "environmentCatalog", {
    enumerable: true,
    get: function () {
      return environmentCatalog;
    }
  });
  var _t3HarmonyInternalOriginalNativeOwnerReadOnlyData = require("./originalWorkspaceData.js");
  var _t3toolsClientRuntimeStateConnections = require("@t3tools/client-runtime/state/connections");
  var _runtime = require("./connectionRuntime.js");
  // Derived from the SHA-verified original iOS mobile source.

  var environmentCatalog = Object.freeze(Object.assign({}, (0, _t3toolsClientRuntimeStateConnections.createEnvironmentCatalogAtoms)(_runtime.connectionAtomRuntime), _t3HarmonyInternalOriginalNativeOwnerReadOnlyData.originalWorkspaceData.environmentCatalog));
