// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  Object.defineProperty(exports, "PlatformColor", {
    enumerable: true,
    get: function () {
      return PlatformColor;
    }
  });
  Object.defineProperty(exports, "normalizeColorObject", {
    enumerable: true,
    get: function () {
      return normalizeColorObject;
    }
  });
  Object.defineProperty(exports, "processColorObject", {
    enumerable: true,
    get: function () {
      return processColorObject;
    }
  });
  var _NativePlatformColorHarmony = require("./NativePlatformColor.harmony.js");
  /**
   * Copyright (c) 2024 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */

  var PlatformColor = function () {
    for (var _len = arguments.length, colors = new Array(_len), _key = 0; _key < _len; _key++) {
      colors[_key] = arguments[_key];
    }
    var color = _NativePlatformColorHarmony.NativePlatformColor.getSystemColor(colors);
    return color;
  };
  var normalizeColorObject = color => {
    return color;
  };
  var processColorObject = color => {
    return color;
  };
