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
  exports.makeOriginalIosPairedCacheReader = makeOriginalIosPairedCacheReader;
  var _t3toolsContracts = require("@t3tools/contracts/orchestrationV2");
  var _effectEffect = require("effect/Effect");
  var Effect = _interopNamespace(_effectEffect);
  var _effectOption = require("effect/Option");
  var Option = _interopNamespace(_effectOption);
  var _effectSchema = require("effect/Schema");
  var Schema = _interopNamespace(_effectSchema);
  var _pairedReadAdapterTs = require("./pairedReadAdapter.js");
  // Optional original-state integration. Importing this file does not register anything.

  var codecs = {
    shell: Schema.decodeUnknownSync(Schema.toCodecJson(_t3toolsContracts.OrchestrationV2ShellSnapshot)),
    thread: Schema.decodeUnknownSync(Schema.toCodecJson(_t3toolsContracts.OrchestrationV2ThreadDetailSnapshot)),
    history: Schema.decodeUnknownSync(Schema.toCodecJson(_t3toolsContracts.OrchestrationV2ThreadHistoryPage))
  };

  /**
   * Cache seeds only. Deliberately not a stock Connection.layer or a replacement for a
   * verified app-local navigation/capability layer. Stock fallback must NOT be registered.
   */
  function makeOriginalIosPairedCacheReader(port) {
    var reader = (0, _pairedReadAdapterTs.createHarmonyPairedReadAdapter)(port, codecs);
    var cacheSeeds = {
      loadShell: environmentId => Effect.promise(() => reader.readShell(environmentId)).pipe(Effect.map(read => read.kind === "available" ? Option.some(read.value) : Option.none())),
      loadThread: (environmentId, threadId) => Effect.promise(() => reader.readThread(environmentId, threadId)).pipe(Effect.map(read => read.kind === "available" ? Option.some(read.value) : Option.none()))
    };
    // Earlier pages feed the existing reducer only after native validates the requested cache window.
    // The typed sentinel remains available (rather than returning a fake empty history).
    return Object.freeze({
      cacheSeeds,
      reader
    });
  }
