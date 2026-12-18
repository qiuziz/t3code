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

  // Delegate storage to the standard registry so that both the harmony resolver
  // (resolveAssetSource.harmony) and any consumer that reads the standard
  // `@react-native/assets-registry/registry` (e.g. third-party code importing the
  // absolute `react-native/Libraries/Image/resolveAssetSource`) share a single
  // `assets` array and asset id space. We only enrich the asset with bundle owner
  // metadata; the underlying push/lookup stays in the standard registry.
  var baseRegistry = require("@react-native/assets-registry/registry");
  function getBundleUrl() {
    return global.__RNOH_EXECUTING_MODULE_BUNDLE_URL__ || global.__RNOH_CURRENT_BUNDLE_URL__;
  }
  function getBundleKey() {
    return global.__RNOH_EXECUTING_MODULE_BUNDLE_KEY__ || global.__RNOH_CURRENT_BUNDLE_KEY__ || getBundleUrl();
  }
  function getAssetRoot(bundleKey) {
    var roots = global.__RNOH_BUNDLE_ASSET_ROOT_BY_URL__;
    // Plain-object lookups must not fall through to inherited properties
    // (e.g. 'toString') when a key misses.
    return bundleKey && roots && Object.prototype.hasOwnProperty.call(roots, bundleKey) ? roots[bundleKey] : undefined;
  }
  function registerAsset(asset) {
    var bundleUrl = getBundleUrl();
    var bundleKey = getBundleKey();
    var assetRoot = getAssetRoot(bundleKey);
    var ownedAsset = bundleKey && assetRoot ? Object.assign({}, asset, {
      __rnohBundleUrl: bundleUrl,
      __rnohBundleKey: bundleKey,
      __rnohAssetRoot: assetRoot
    }) : asset;
    return baseRegistry.registerAsset(ownedAsset);
  }
  function getAssetByID(assetId) {
    return baseRegistry.getAssetByID(assetId);
  }
  module.exports = Object.assign({}, baseRegistry, {
    registerAsset,
    getAssetByID
  });
