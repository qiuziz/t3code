// Extracted clean Harmony source module (compiled by Metro)
"use strict";

var rawRegistry = require("@react-native/assets-registry/registry");
var baseRegistry =
  rawRegistry && typeof rawRegistry.getAssetByID === "function"
    ? rawRegistry
    : rawRegistry && rawRegistry.AssetRegistry && typeof rawRegistry.AssetRegistry.getAssetByID === "function"
      ? rawRegistry.AssetRegistry
      : rawRegistry;

function getBundleUrl() {
  return global.__RNOH_EXECUTING_MODULE_BUNDLE_URL__ || global.__RNOH_CURRENT_BUNDLE_URL__;
}
function getBundleKey() {
  return global.__RNOH_EXECUTING_MODULE_BUNDLE_KEY__ || global.__RNOH_CURRENT_BUNDLE_KEY__ || getBundleUrl();
}
function getAssetRoot(bundleKey) {
  var roots = global.__RNOH_BUNDLE_ASSET_ROOT_BY_URL__;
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
var api = Object.assign({}, baseRegistry, {
  registerAsset: registerAsset,
  getAssetByID: getAssetByID
});
api.AssetRegistry = { registerAsset: registerAsset, getAssetByID: getAssetByID };
module.exports = api;
