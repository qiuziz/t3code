// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "default", {
    enumerable: true,
    get: function () {
      return processDecelerationRate;
    }
  });
  /**
   * Copyright (c) 2024 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */

  function processDecelerationRate(decelerationRate) {
    if (decelerationRate === 'normal') {
      return 0.997;
    } else if (decelerationRate === 'fast') {
      return 0.992;
    }
    return decelerationRate;
  }
