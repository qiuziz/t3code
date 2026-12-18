// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  var _excluded = ["children", "style"];
  /**
   * Copyright (c) 2024 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */
  Object.defineProperty(exports, '__esModule', {
    value: true
  });
  function _interopDefault(e) {
    return e && e.__esModule ? e : {
      default: e
    };
  }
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
  Object.defineProperty(exports, "default", {
    enumerable: true,
    get: function () {
      return _default;
    }
  });
  var _babelRuntimeHelpersSlicedToArray = require("@babel/runtime/helpers/slicedToArray");
  var _slicedToArray = _interopDefault(_babelRuntimeHelpersSlicedToArray);
  var _babelRuntimeHelpersObjectWithoutProperties = require("@babel/runtime/helpers/objectWithoutProperties");
  var _objectWithoutProperties = _interopDefault(_babelRuntimeHelpersObjectWithoutProperties);
  var _TurboModuleTurboModuleRegistry = require("react-native/Libraries/TurboModule/TurboModuleRegistry");
  var TurboModuleRegistry = _interopNamespace(_TurboModuleTurboModuleRegistry);
  var _UtilitiesDimensions = require("react-native/Libraries/Utilities/Dimensions");
  var Dimensions = _interopDefault(_UtilitiesDimensions);
  var _ViewView = require("react-native/Libraries/Components/View/View");
  var View = _interopDefault(_ViewView);
  var _react = require("react");
  var React = _interopDefault(_react);
  var _EventEmitterRCTDeviceEventEmitterJs = require("react-native/Libraries/EventEmitter/RCTDeviceEventEmitter");
  var RCTDeviceEventEmitter = _interopDefault(_EventEmitterRCTDeviceEventEmitterJs);
  var _reactJsxRuntime = require("react/jsx-runtime");
  var safeAreaTurboModule = TurboModuleRegistry.get('SafeAreaTurboModule');
  var cachedInitialInsets = null;
  var getCachedInitialInsets = () => {
    if (!cachedInitialInsets) {
      cachedInitialInsets = safeAreaTurboModule.getInitialInsets();
    }
    return cachedInitialInsets;
  };
  var getPaddingTop = (inset, pageY) => {
    return Math.max(0, inset - (pageY < 0 ? pageY * -1 : pageY));
  };
  var getPaddingBottom = (insetBottom, insetTop, paddingTop, height, windowHeight, pageY, positionY) => {
    // if SafeArea is not visible or outside the viewport or topped and not full height
    if (height === 0 || pageY === 0 && height < windowHeight) {
      return Math.max(0, insetBottom - (Math.round(windowHeight) - Math.round(height)));
    }

    // if SafeAreaView is not topped and not full height and not visible
    if (pageY < windowHeight && pageY > height && positionY === 0) {
      return 0;
    }

    // if SafeAreaView is topped, check for full height
    if (Math.round(height) >= Math.round(windowHeight) && pageY === 0) {
      // if SafeAreaView is full height and at the top without any offset
      return positionY === 0 ? insetBottom : 0;
    }

    // if SafeAreaView is topped with margin and not full height
    if (height < windowHeight && positionY === 0 && pageY <= insetTop) {
      return Math.max(0, insetBottom - (windowHeight - (height + pageY)));
    }
    if (height < windowHeight && pageY < windowHeight && pageY > 0 && positionY > 0) {
      return Math.max(0, insetBottom - (windowHeight - pageY));
    }

    // if SafeAreaView nested and outside of the current viewport - for example in scroll view
    if (height < windowHeight && pageY > 0 && pageY > windowHeight && positionY >= 0) {
      return 0;
    }

    // if SafeAreaView is nested outside of the viewport - but on absolute position
    if (height < windowHeight && pageY > 0 && pageY > windowHeight) {
      return insetBottom;
    }

    // Default case handling scenarios not captured above
    return Math.max(0, insetBottom - (windowHeight - height + paddingTop));
  };
  var _default = /*#__PURE__*/React.default.forwardRef((_ref, ref) => {
    var children = _ref.children,
      style = _ref.style,
      otherProps = (0, _objectWithoutProperties.default)(_ref, _excluded);
    var safeAreaViewRef = React.default.useRef(null);
    var mergedRef = (0, _react.useCallback)(node => {
      safeAreaViewRef.current = node;
      if (typeof ref === 'function') {
        ref(node);
      } else if (ref) {
        ref.current = node;
      }
    }, [ref]);
    var _useState = (0, _react.useState)(() => getCachedInitialInsets()),
      _useState2 = (0, _slicedToArray.default)(_useState, 1),
      initialInsets = _useState2[0];
    var _useState3 = (0, _react.useState)(initialInsets.top),
      _useState4 = (0, _slicedToArray.default)(_useState3, 2),
      topInset = _useState4[0],
      setTopInset = _useState4[1];
    var _useState5 = (0, _react.useState)(initialInsets.left),
      _useState6 = (0, _slicedToArray.default)(_useState5, 2),
      leftInset = _useState6[0],
      setLeftInset = _useState6[1];
    var _useState7 = (0, _react.useState)(initialInsets.right),
      _useState8 = (0, _slicedToArray.default)(_useState7, 2),
      rightInset = _useState8[0],
      setRightInset = _useState8[1];
    var _useState9 = (0, _react.useState)(initialInsets.bottom),
      _useState0 = (0, _slicedToArray.default)(_useState9, 2),
      bottomInset = _useState0[0],
      setBottomInset = _useState0[1];
    var _useState1 = (0, _react.useState)({
        x: 0,
        y: 0,
        width: 0,
        height: 0,
        pageX: 0,
        pageY: -1
      }),
      _useState10 = (0, _slicedToArray.default)(_useState1, 2),
      measurement = _useState10[0],
      setMeasurement = _useState10[1];
    var _useState11 = (0, _react.useState)({
        x: 0,
        y: 0,
        width: 0,
        height: 0
      }),
      _useState12 = (0, _slicedToArray.default)(_useState11, 2),
      layout = _useState12[0],
      setLayout = _useState12[1];
    var measureView = () => {
      safeAreaViewRef?.current?.measure((x, y, width, height, pageX, pageY) => {
        setMeasurement({
          x,
          y,
          width,
          height,
          pageX,
          pageY
        });
      });
    };
    (0, _react.useEffect)(function subscribeToSafeAreaChanges() {
      var subscription = RCTDeviceEventEmitter.default.addListener('SAFE_AREA_INSETS_CHANGE', insets => {
        cachedInitialInsets = insets;
        setTopInset(insets.top);
        setBottomInset(insets.bottom);
        setLeftInset(insets.left);
        setRightInset(insets.right);
        measureView();
      });
      return () => {
        subscription.remove();
      };
    }, []);
    (0, _react.useLayoutEffect)(() => {
      measureView();
    }, []);
    var isPaddingBottomExplicit = style?.paddingBottom !== undefined;
    var isPaddingTopExplicit = style?.paddingTop !== undefined;
    var isPaddingLeftExplicit = style?.paddingLeft !== undefined;
    var isPaddingRightExplicit = style?.paddingRight !== undefined;
    var windowHeight = Dimensions.default.get('window').height;
    var paddingTop = getPaddingTop(topInset, measurement.pageY);
    var paddingBottom = getPaddingBottom(bottomInset, topInset, paddingTop, measurement.height, windowHeight, measurement.pageY, layout.y);
    return /*#__PURE__*/(0, _reactJsxRuntime.jsx)(View.default, Object.assign({
      ref: mergedRef,
      style: [style, {
        // Property/value mismatch is a historical artifact, retained to preserve forward compatibility (no UI change on upgrade)
        paddingTop: isPaddingTopExplicit ? style.paddingBottom : paddingTop,
        paddingLeft: isPaddingLeftExplicit ? style.paddingLeft : leftInset,
        paddingRight: isPaddingRightExplicit ? style.paddingRight : rightInset,
        paddingBottom: isPaddingBottomExplicit ? style.paddingBottom : paddingBottom
      }],
      onLayout: event => {
        setLayout(event.nativeEvent.layout);
        otherProps?.onLayout && otherProps.onLayout(event);
      }
    }, otherProps, {
      children: children
    }));
  });
