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
  exports.deny = deny;
  exports.reject = reject;
  var _babelRuntimeHelpersAsyncToGenerator = require("@babel/runtime/helpers/asyncToGenerator");
  var _asyncToGenerator = _interopDefault(_babelRuntimeHelpersAsyncToGenerator);
  // A rejection, not an empty keychain. DPoP would generate a new key if it read null.
  // No native module registration or access to the host's app-private credentials.
  function deny() {
    throw new Error("Not available in the Harmony local read-only projection.");
  }
  function reject() {
    return _reject.apply(this, arguments);
  }
  function _reject() {
    _reject = (0, _asyncToGenerator.default)(function* () {
      return deny();
    });
    return _reject.apply(this, arguments);
  }
