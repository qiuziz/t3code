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
  Object.defineProperty(exports, "default", {
    enumerable: true,
    get: function () {
      return _default;
    }
  });
  var _BaseViewConfigIos = require("react-native/Libraries/NativeComponent/BaseViewConfig.ios");
  var baseViewConfigIOS = _interopDefault(_BaseViewConfigIos);
  var _BaseViewConfigAndroid = require("react-native/Libraries/NativeComponent/BaseViewConfig.android");
  var baseViewConfigAndroid = _interopDefault(_BaseViewConfigAndroid);
  /**
   * Copyright (c) 2025 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */

  var _default = {
    bubblingEventTypes: Object.assign({}, baseViewConfigAndroid.default.bubblingEventTypes, baseViewConfigIOS.default.bubblingEventTypes),
    directEventTypes: Object.assign({}, baseViewConfigAndroid.default.directEventTypes, baseViewConfigIOS.default.directEventTypes),
    validAttributes: Object.assign({}, baseViewConfigAndroid.default.validAttributes, baseViewConfigIOS.default.validAttributes)
  };
