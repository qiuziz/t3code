require("../shims/intlPolyfill.js");
// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "default", {
    enumerable: true,
    get: function () {
      return _default;
    }
  });
  var _NativePlatformConstantsHarmonyHarmony = require("./NativePlatformConstantsHarmony.harmony.js");
  /**
   * Copyright (c) 2024 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */

  var Platform = {
    __constants: null,
    OS: 'harmony',
    get constants() {
      if (this.__constants == null) {
        this.__constants = _NativePlatformConstantsHarmonyHarmony.NativePlatformConstantsHarmony.getConstants();
      }
      return this.__constants;
    },
    get Version() {
      return this.constants.osFullName;
    },
    get isPad() {
      return this.constants.deviceType === 'tablet';
    },
    get isTV() {
      return this.constants.deviceType === 'tv';
    },
    get isVision() {
      return false;
    },
    get isTesting() {
      return false;
    },
    get isDisableAnimations() {
      return this.constants.isDisableAnimations ?? this.isTesting;
    },
    select(spec) {
      return 'harmony' in spec ? spec.harmony : 'native' in spec ? spec.native : spec.default;
    }
  };
  var _default = Platform;
