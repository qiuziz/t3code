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
  exports.makeOriginalNativeShellPort = makeOriginalNativeShellPort;
  var _babelRuntimeHelpersAsyncToGenerator = require("@babel/runtime/helpers/asyncToGenerator");
  var _asyncToGenerator = _interopDefault(_babelRuntimeHelpersAsyncToGenerator);
  /** The existing same-App TurboModule may expose two synchronous read-only calls after opt-in. */

  function parse(raw, max) {
    if (typeof raw !== "string" || raw.length === 0 || raw.length > max) return null;
    try {
      return JSON.parse(raw);
    } catch {
      return null;
    }
  }

  /** No state, requests, timers, socket, or fallback. Pass the returned port to the original iOS codec. */
  function makeOriginalNativeShellPort(native) {
    var port = {
      binding() {
        return (0, _asyncToGenerator.default)(function* () {
          return parse(native.originalShellBinding(), 512);
        })();
      },
      readShell(lease) {
        return (0, _asyncToGenerator.default)(function* () {
          return parse(native.readOriginalShell(lease.environmentId, lease.generation), 2097152);
        })();
      },
      // The native binding declares these unsupported; this prevents even accidental full-detail fallback.
      readThread() {
        return (0, _asyncToGenerator.default)(function* () {
          return null;
        })();
      },
      readEarlier() {
        return (0, _asyncToGenerator.default)(function* () {
          return null;
        })();
      }
    };
    return Object.freeze(port);
  }
