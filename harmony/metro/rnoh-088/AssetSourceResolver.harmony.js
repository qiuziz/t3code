// Extracted clean Harmony source module (compiled by Metro)
"use strict";

  function _interopDefault(e) {
    return e && e.__esModule ? e : {
      default: e
    };
  }
  var _babelRuntimeHelpersClassCallCheck = require("@babel/runtime/helpers/classCallCheck");
  var _classCallCheck = _interopDefault(_babelRuntimeHelpersClassCallCheck);
  var _babelRuntimeHelpersCreateClass = require("@babel/runtime/helpers/createClass");
  var _createClass = _interopDefault(_babelRuntimeHelpersCreateClass);
  var _reactNativeAssetsRegistryPathSupport = require("@react-native/assets-registry/path-support");
  var _UtilitiesDimensions = require("react-native/Libraries/Utilities/Dimensions");
  var Dimensions = _interopDefault(_UtilitiesDimensions);
  require("./Platform.harmony.js");
  /**
   * Copyright (c) 2024 Huawei Technologies Co., Ltd.
   *
   * This source code is licensed under the MIT license found in the
   * LICENSE file in the root directory of this source tree.
   */

  // @ts-ignore

  var ALLOWED_SCALES = [1, 2, 3, 4];
  function filterAssetScales(scales) {
    var result = scales.filter(scale => ALLOWED_SCALES.includes(scale));
    if (result.length === 0 && scales.length > 0) {
      // No matching scale found, but there are some available. Ideally we don't
      // want to be in this situation and should throw, but for now as a fallback
      // let's just use the closest larger image
      var maxScale = ALLOWED_SCALES[ALLOWED_SCALES.length - 1];
      for (var scale of scales) {
        if (scale > maxScale) {
          result.push(scale);
          break;
        }
      }
      // There is no larger scales available, use the largest we have
      if (result.length === 0) {
        result.push(scales[scales.length - 1]);
      }
    }
    return result;
  }
  function pickScale(scales, deviceScale) {
    var validScales = filterAssetScales(scales);
    if (deviceScale == null) {
      deviceScale = Dimensions.default.get("window").scale;
    }
    // Packager guarantees that `scales` array is sorted
    for (var i = 0; i < validScales.length; i++) {
      if (validScales[i] >= deviceScale) {
        return validScales[i];
      }
    }

    // If nothing matches, device scale is larger than any available
    // scales, so we return the biggest one. Unless the array is empty,
    // in which case we default to 1
    return validScales[validScales.length - 1] || 1;
  }
  function getScaledAssetPath(asset) {
    var scale = pickScale(asset.scales);
    var scaleSuffix = scale === 1 ? "" : "@" + scale + "x";
    var assetDir = (0, _reactNativeAssetsRegistryPathSupport.getBasePath)(asset);
    return assetDir + "/" + asset.name + scaleSuffix + "." + asset.type;
  }
  function trimTrailingSlash(path) {
    return path.replace(/\/+$/, "");
  }
  function trimSlashes(path) {
    return path.replace(/^\/+/, "").replace(/\/+$/, "");
  }
  function toFileUri(path) {
    // Strip an optional 'file:' scheme and collapse any slash run after it
    // to a single root slash so 'file:/x' and 'file:///x' both normalize to
    // 'file:///x'. The caller guarantees an absolute, host-free path, so the
    // authority form never reaches this normalization.
    var withoutScheme = path.replace(/^file:/, "");
    // An empty or scheme-only input has no path component to resolve
    // against; getOwnerAssetRootUri already treats those as unset, so
    // reaching here with one is a caller bug.
    var cleanPath = "/" + withoutScheme.replace(/^\/+/, "");
    if (cleanPath === "/") {
      throw new Error("toFileUri requires a non-empty path");
    }
    return "file://" + trimTrailingSlash(cleanPath);
  }
  function toRawfileAssetUri(path) {
    var rawfilePath = trimSlashes(path);
    if (!rawfilePath) {
      // getOwnerAssetRootUri already treats empty or slash-only paths as
      // unset, so reaching here with one is a caller bug (same contract as
      // toFileUri).
      throw new Error("toRawfileAssetUri requires a non-empty path");
    }
    return "resource://RAWFILE/" + rawfilePath;
  }
  function joinUri(root, path) {
    var cleanPath = trimSlashes(path);
    if (!cleanPath) {
      return trimTrailingSlash(root);
    }
    return trimTrailingSlash(root) + "/" + cleanPath;
  }
  var AssetSourceResolver = /*#__PURE__*/function () {
    function AssetSourceResolver(serverUrl, jsbundleUrl, asset) {
      (0, _classCallCheck.default)(this, AssetSourceResolver);
      this.serverUrl = serverUrl;
      this.jsbundleUrl = jsbundleUrl;
      this.asset = asset;
    }
    return (0, _createClass.default)(AssetSourceResolver, [{
      key: "isLoadedFromServer",
      value: function isLoadedFromServer() {
        return !!this.serverUrl;
      }
    }, {
      key: "defaultAsset",
      value: function defaultAsset() {
        if (this.isLoadedFromServer()) {
          return this.assetServerURL();
        }

        // Assets can have relative paths outside of the project root.
        // Replace `../` with `_` to make sure they don't end up outside of
        // the expected assets directory.
        var assetPath = getScaledAssetPath(this.asset).replace(/^assets\//, "").replace(/\.\.\//g, "_");
        var ownerRoot = this.getOwnerAssetRootUri();
        if (ownerRoot) {
          return this.fromSource(joinUri(ownerRoot, assetPath));
        }
        return this.fromSource("asset://" + assetPath);
      }
    }, {
      key: "getOwnerAssetRootUri",
      value: function getOwnerAssetRootUri() {
        var assetRoot = this.asset.__rnohAssetRoot;
        // Treat an empty or slash-only path (ignoring an optional file: scheme)
        // as no asset root so a degenerate registration cannot silently resolve
        // to a scheme root.
        if (!assetRoot || !trimSlashes(assetRoot.path.replace(/^file:/, ""))) {
          return undefined;
        }
        if (assetRoot.type === "file") {
          // A file root must be an absolute, host-free path once the optional
          // scheme is stripped; relative ("assets") and authority
          // ("file://host/...") registrations are mistakes that would silently
          // route to the filesystem root, so treat them as unset too.
          var withoutScheme = assetRoot.path.replace(/^file:/, "");
          if (!withoutScheme.startsWith("/") || /^\/\/[^/]/.test(withoutScheme)) {
            return undefined;
          }
          return toFileUri(assetRoot.path);
        }
        return toRawfileAssetUri(assetRoot.path);
      }

      /**
       * Returns an absolute URL which can be used to fetch the asset
       * from the devserver
       */
    }, {
      key: "assetServerURL",
      value: function assetServerURL() {
        if (!this.serverUrl) {
          throw new Error("need server to load from");
        }
        return this.fromSource(this.serverUrl + getScaledAssetPath(this.asset) + "?platform=" + "harmony" + "&hash=" + this.asset.hash);
      }
    }, {
      key: "fromSource",
      value: function fromSource(source) {
        return {
          __packager_asset: true,
          width: this.asset.width ?? undefined,
          height: this.asset.height ?? undefined,
          uri: source,
          scale: pickScale(this.asset.scales),
          bundle: this.asset.__rnohBundleKey || this.asset.__rnohBundleUrl
        };
      }
    }]);
  }();
  AssetSourceResolver.pickScale = pickScale;
  module.exports = AssetSourceResolver;
