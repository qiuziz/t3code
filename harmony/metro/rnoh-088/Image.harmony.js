// Extracted clean Harmony source module (compiled by Metro)
/**
   * Copyright (c) 2024-2026 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   *
   * @format
   */

  "use strict";

  var _reactJsxRuntime = require("react/jsx-runtime");
  var _objectWithoutProperties = require("@babel/runtime/helpers/objectWithoutProperties").default;
  var _excluded = ["aria-busy", "aria-checked", "aria-disabled", "aria-expanded", "aria-selected", "aria-hidden", "defaultSource", "loadingIndicatorSource", "src", "width", "height"];
  var React = require("react");
  var _flatRaw = require("react-native/Libraries/StyleSheet/flattenStyle");
  var flattenStyle = (_flatRaw && _flatRaw.default) ? _flatRaw.default : _flatRaw;
  var _ssRaw = require("react-native/Libraries/StyleSheet/StyleSheet");
  var StyleSheet = (_ssRaw && _ssRaw.default) ? _ssRaw.default : _ssRaw;
  var _iacRaw = require("react-native/Libraries/Image/ImageAnalyticsTagContext");
  var ImageAnalyticsTagContext = (_iacRaw && _iacRaw.default) ? _iacRaw.default : _iacRaw;
  var _require = require("react-native/Libraries/Image/ImageInjection"),
    unstable_getImageComponentDecorator = _require.unstable_getImageComponentDecorator,
    useWrapRefWithImageAttachedCallbacks = _require.useWrapRefWithImageAttachedCallbacks;
  var _require2 = require("react-native/Libraries/Image/ImageSourceUtils"),
    getImageSourcesFromImageProps = _require2.getImageSourcesFromImageProps;
  var _require3 = require("react-native/Libraries/Image/ImageUtils"),
    convertObjectFitToResizeMode = _require3.convertObjectFitToResizeMode;
  var _imgViewRaw = require("react-native/Libraries/Image/ImageViewNativeComponent");
  var ImageViewNativeComponent = (_imgViewRaw && _imgViewRaw.default) ? _imgViewRaw.default : _imgViewRaw;
  var _imgAndRaw = require("react-native/Libraries/Image/Image.android");
  var ImageAndroid = (_imgAndRaw && _imgAndRaw.default) ? _imgAndRaw.default : _imgAndRaw;
  var _rasRaw = require("./resolveAssetSource.harmony.js");
  var resolveAssetSource = (_rasRaw && _rasRaw.__esModule) ? _rasRaw.default : _rasRaw;

  /**
   * Image.ios does not forward defaultSource / loadingIndicatorSource.
   * Image.android forwards loadingIndicatorSrc, which RNOH's JSIBinder does not
   * declare (only loadingIndicatorSource). This Harmony Image mirrors iOS layout
   * props but forwards resolved placeholder sources under the names C++ reads.
   */
  var BaseImage = (props, forwardedRef) => {
    var source = getImageSourcesFromImageProps(props) || {
      uri: undefined,
      width: undefined,
      height: undefined
    };
    var defaultSource = resolveAssetSource(props.defaultSource);
    var loadingIndicatorSource = resolveAssetSource(props.loadingIndicatorSource);
    if (props.children != null) {
      throw new Error("The <Image> component cannot contain children. If you want to render content on top of the image, consider using the <ImageBackground> component or absolute positioning.");
    }
    if (props.defaultSource != null && props.loadingIndicatorSource != null) {
      throw new Error("The <Image> component cannot have defaultSource and loadingIndicatorSource at the same time. Please use either defaultSource or loadingIndicatorSource.");
    }
    var style;
    var sources;
    if (Array.isArray(source)) {
      style = [styles.base, props.style];
      sources = source;
    } else {
      var uri = source.uri;
      if (uri === "") {
        console.warn("source.uri should not be an empty string");
      }
      var _width = source.width ?? props.width;
      var _height = source.height ?? props.height;
      style = [{
        width: _width,
        height: _height
      }, styles.base, props.style];
      sources = [source];
    }
    var flattenedStyle = flattenStyle(style);
    var objectFit = convertObjectFitToResizeMode(flattenedStyle?.objectFit);
    var resizeMode = objectFit || props.resizeMode || flattenedStyle?.resizeMode || "cover";
    var tintColor = props.tintColor ?? flattenedStyle?.tintColor;
    var ariaBusy = props["aria-busy"],
      ariaChecked = props["aria-checked"],
      ariaDisabled = props["aria-disabled"],
      ariaExpanded = props["aria-expanded"],
      ariaSelected = props["aria-selected"],
      ariaHidden = props["aria-hidden"],
      _defaultSource = props.defaultSource,
      _loadingIndicatorSource = props.loadingIndicatorSource,
      src = props.src,
      width = props.width,
      height = props.height,
      restProps = _objectWithoutProperties(props, _excluded);
    var accessibilityState = {
      busy: ariaBusy ?? props.accessibilityState?.busy,
      checked: ariaChecked ?? props.accessibilityState?.checked,
      disabled: ariaDisabled ?? props.accessibilityState?.disabled,
      expanded: ariaExpanded ?? props.accessibilityState?.expanded,
      selected: ariaSelected ?? props.accessibilityState?.selected
    };
    var accessible = ariaHidden !== true && (props.alt !== undefined ? true : props.accessible);
    var accessibilityLabel = props["aria-label"] ?? props.accessibilityLabel;
    var actualRef = useWrapRefWithImageAttachedCallbacks(forwardedRef);
    return /*#__PURE__*/_reactJsxRuntime.jsx(ImageAnalyticsTagContext.Consumer, {
      children: analyticTag => /*#__PURE__*/_reactJsxRuntime.jsx(ImageViewNativeComponent, Object.assign({
        accessibilityState: accessibilityState
      }, restProps, {
        accessible: accessible,
        accessibilityLabel: accessibilityLabel ?? props.alt,
        ref: actualRef,
        style: style,
        resizeMode: resizeMode,
        tintColor: tintColor,
        source: sources,
        defaultSource: defaultSource,
        loadingIndicatorSource: loadingIndicatorSource
        // Also set Android-style alias for older native readers.
        ,
        loadingIndicatorSrc: loadingIndicatorSource != null ? loadingIndicatorSource.uri : null,
        internal_analyticTag: analyticTag
      }))
    });
  };
  BaseImage = React.forwardRef(BaseImage);
  var imageComponentDecorator = unstable_getImageComponentDecorator();
  if (imageComponentDecorator != null) {
    BaseImage = imageComponentDecorator(BaseImage);
  }
  var Image = BaseImage;
  Image.displayName = "Image";
  Image.getSize = ImageAndroid.getSize;
  Image.getSizeWithHeaders = ImageAndroid.getSizeWithHeaders;
  Image.prefetch = ImageAndroid.prefetch;
  Image.prefetchWithMetadata = ImageAndroid.prefetchWithMetadata;
  Image.queryCache = ImageAndroid.queryCache;
  Image.abortPrefetch = ImageAndroid.abortPrefetch;
  Image.resolveAssetSource = resolveAssetSource;
  var styles = StyleSheet.create({
    base: {
      overflow: "hidden"
    }
  });

  // Support both `require(...).default` (index.js) and bare `require(...)`.
  module.exports = Image;
  module.exports.default = Image;
  module.exports.__esModule = true;
