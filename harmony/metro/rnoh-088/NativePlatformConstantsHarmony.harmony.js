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
  Object.defineProperty(exports, "NativePlatformConstantsHarmony", {
    enumerable: true,
    get: function () {
      return NativePlatformConstantsHarmony;
    }
  });
  var _TurboModuleTurboModuleRegistry = require("react-native/Libraries/TurboModule/TurboModuleRegistry");
  var TurboModuleRegistry = _interopNamespace(_TurboModuleTurboModuleRegistry);
  /**
   * Copyright (c) 2024 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */

  var NativePlatformConstantsHarmony = TurboModuleRegistry.getEnforcing('PlatformConstants');
