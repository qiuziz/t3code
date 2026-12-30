"use strict";
// Harmony shim for expo-image: RNOH 0.88 does not register ExpoImage native view,
// so route expo-image <Image> / <ImageBackground> to React Native Image/ImageBackground.
Object.defineProperty(exports, "__esModule", { value: true });
var React = require("react");
var RN = require("react-native");

function mapResizeMode(contentFit) {
  switch (contentFit) {
    case "contain":
      return "contain";
    case "fill":
      return "stretch";
    case "none":
      return "center";
    case "scale-down":
      return "contain";
    case "cover":
    default:
      return "cover";
  }
}

function normalizeSource(source) {
  if (typeof source === "string") {
    return { uri: source };
  }
  if (Array.isArray(source)) {
    return source.length > 0 ? normalizeSource(source[0]) : undefined;
  }
  return source;
}

var Image = React.forwardRef(function ExpoImageShim(props, ref) {
  var contentFit = props.contentFit;
  var source = normalizeSource(props.source);
  var tintColor = props.tintColor;
  var style = props.style;
  var onLoad = props.onLoad;
  var onError = props.onError;
  var onLoadStart = props.onLoadStart;
  var onLoadEnd = props.onLoadEnd;
  var accessibilityLabel = props.accessibilityLabel || props.alt;

  var flatStyle = RN.StyleSheet.flatten(style) || {};
  var mergedStyle =
    tintColor && !flatStyle.tintColor
      ? Object.assign({}, flatStyle, { tintColor: tintColor })
      : flatStyle;

  var rest = {};
  for (var k in props) {
    if (
      k === "contentFit" ||
      k === "source" ||
      k === "tintColor" ||
      k === "style" ||
      k === "onLoad" ||
      k === "onError" ||
      k === "onLoadStart" ||
      k === "onLoadEnd" ||
      k === "cachePolicy" ||
      k === "recyclingKey" ||
      k === "transition" ||
      k === "placeholder" ||
      k === "placeholderContentFit" ||
      k === "priority" ||
      k === "allowDownscaling" ||
      k === "autoplay" ||
      k === "alt"
    ) {
      continue;
    }
    rest[k] = props[k];
  }

  return React.createElement(
    RN.Image,
    Object.assign({}, rest, {
      ref: ref,
      source: source,
      style: mergedStyle,
      resizeMode: props.resizeMode || mapResizeMode(contentFit),
      accessibilityLabel: accessibilityLabel,
      onLoadStart: onLoadStart,
      onLoadEnd: onLoadEnd,
      onLoad: onLoad
        ? function (e) {
            onLoad(e && e.nativeEvent ? e.nativeEvent : e);
          }
        : undefined,
      onError: onError
        ? function (e) {
            onError(e && e.nativeEvent ? e.nativeEvent : e);
          }
        : undefined,
    }),
  );
});

Image.prefetch = function (urls) {
  if (typeof urls === "string") {
    return RN.Image.prefetch ? RN.Image.prefetch(urls) : Promise.resolve(true);
  }
  if (Array.isArray(urls) && RN.Image.prefetch) {
    return Promise.all(
      urls.map(function (u) {
        return RN.Image.prefetch(u);
      }),
    ).then(function () {
      return true;
    });
  }
  return Promise.resolve(true);
};
Image.clearMemoryCache = function () {
  return Promise.resolve(true);
};
Image.clearDiskCache = function () {
  return Promise.resolve(true);
};
Image.getCachePathAsync = function () {
  return Promise.resolve(null);
};

var ImageBackground = React.forwardRef(function ExpoImageBackgroundShim(props, ref) {
  var source = normalizeSource(props.source);
  return React.createElement(
    RN.ImageBackground,
    Object.assign({}, props, {
      ref: ref,
      source: source,
      resizeMode: props.resizeMode || mapResizeMode(props.contentFit),
    }),
  );
});

exports.Image = Image;
exports.ImageBackground = ImageBackground;
exports.useImage = function () {
  return null;
};
exports.default = Image;
