// Extracted clean Harmony source module (compiled by Metro)
/**
 * Copyright (c) 2026 Huawei Technologies Co., Ltd.
 *
 * This source code is licensed under the MIT license found in the
 * LICENSE-MIT file in the root directory of this source tree.
 *
 * @format
 */

"use strict";

var AssetSourceResolver = require("./AssetSourceResolver.harmony.js");
var pickScale = AssetSourceResolver.pickScale;
var AssetRegistry = require("./AssetRegistry.harmony.js");
var customSourceTransformer;
var serverURL;
var scriptURL;
var sourceCodeScriptURL;

function getNativeSourceCode() {
  if (global.nativeExtensions && global.nativeExtensions.SourceCode) {
    return global.nativeExtensions.SourceCode;
  }
  try {
    var mod = require("react-native/Libraries/NativeModules/specs/NativeSourceCode");
    return (mod && mod.default) || mod || null;
  } catch (_e) {
    return null;
  }
}

function getSourceCodeScriptURL() {
  if (sourceCodeScriptURL !== undefined) {
    return sourceCodeScriptURL;
  }
  try {
    var sourceCode = getNativeSourceCode();
    if (sourceCode && typeof sourceCode.getConstants === "function") {
      var constants = sourceCode.getConstants();
      sourceCodeScriptURL = (constants && constants.scriptURL) || null;
    } else if (sourceCode && typeof sourceCode.scriptURL === "string") {
      sourceCodeScriptURL = sourceCode.scriptURL;
    } else {
      sourceCodeScriptURL = null;
    }
  } catch (_e) {
    sourceCodeScriptURL = null;
  }
  return sourceCodeScriptURL;
}

function getDevServerURL() {
  if (serverURL === undefined) {
    var sourceCodeURL = getSourceCodeScriptURL();
    var match = sourceCodeURL && sourceCodeURL.match(/^https?:\/\/.*?\//);
    serverURL = match ? match[0] : null;
  }
  return serverURL;
}

function coerceLocalScriptURL(sourceURL) {
  if (!sourceURL) {
    return sourceURL;
  }
  if (sourceURL.startsWith("assets://")) {
    return null;
  }
  var localURL = sourceURL.substring(0, sourceURL.lastIndexOf("/") + 1);
  if (!localURL.includes("://")) {
    return "file://" + localURL;
  }
  return localURL;
}

function getScriptURL() {
  if (scriptURL === undefined) {
    scriptURL = coerceLocalScriptURL(getSourceCodeScriptURL());
  }
  return scriptURL;
}

function setCustomSourceTransformer(transformer) {
  customSourceTransformer = transformer;
}

function resolveAssetSource(source) {
  if (typeof source === "object") {
    return source;
  }
  var asset = AssetRegistry.getAssetByID(source);
  if (!asset) {
    return null;
  }
  var resolver = new AssetSourceResolver(getDevServerURL(), getScriptURL(), asset);
  if (customSourceTransformer) {
    return customSourceTransformer(resolver);
  }
  return resolver.defaultAsset();
}

resolveAssetSource.pickScale = pickScale;
resolveAssetSource.setCustomSourceTransformer = setCustomSourceTransformer;
module.exports = resolveAssetSource;
