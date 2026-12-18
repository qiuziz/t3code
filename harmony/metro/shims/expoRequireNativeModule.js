"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.requireNativeModule = requireNativeModule;
exports.requireOptionalNativeModule = requireOptionalNativeModule;

function noopFn() {
  return undefined;
}
function noopAsync() {
  return Promise.resolve(undefined);
}
class NoopSharedObject {
  addListener() { return { remove: noopFn }; }
  removeAllListeners() {}
  release() {}
}

function makeNoopModule(moduleName) {
  return new Proxy(
    { __harmonyNoopModule: moduleName },
    {
      get(target, prop) {
        if (prop in target) return target[prop];
        if (moduleName === "ExpoDevice") {
          if (prop === "manufacturer" || prop === "brand") return "HUAWEI";
          if (prop === "modelName" || prop === "designName" || prop === "productName") return "HarmonyOS";
          if (prop === "osName") return "HarmonyOS";
          if (prop === "osVersion") return "5.0";
          if (prop === "isDevice") return true;
          if (prop === "deviceType") return 1;
          if (prop === "totalMemory") return 12 * 1024 * 1024 * 1024;
        }
        if (moduleName === "ExpoUpdates") {
          if (prop === "manifestString") return "";
          if (prop === "manifest") return {};
          if (prop === "isEnabled" || prop === "isEmergencyLaunch" || prop === "isUsingEmbeddedAssets") return false;
          if (prop === "isEmbeddedLaunch") return true;
          if (prop === "launchDuration" || prop === "commitTime") return 0;
          if (prop === "channel" || prop === "runtimeVersion" || prop === "updateId") return "";
        }
        if (prop === "then" || prop === Symbol.toPrimitive || prop === Symbol.iterator) return undefined;
        if (prop === "addListener") return function addListener() { return { remove: noopFn }; };
        if (prop === "removeAllListeners" || prop === "removeListeners") return noopFn;
        if (typeof prop === "string" && /^[A-Z]/.test(prop)) return NoopSharedObject;
        if (typeof prop === "string" && /Async$|Promise$/.test(prop)) return noopAsync;
        return noopFn;
      },
    }
  );
}

function requireOptionalNativeModule(moduleName) {
  if (globalThis.expo && globalThis.expo.modules && globalThis.expo.modules[moduleName]) {
    return globalThis.expo.modules[moduleName];
  }
  try {
    const RN = require('react-native');
    if (RN && RN.TurboModuleRegistry && typeof RN.TurboModuleRegistry.get === 'function') {
      const tm = RN.TurboModuleRegistry.get(moduleName);
      if (tm) return tm;
    }
  } catch {}
  return null;
}

function requireNativeModule(moduleName) {
  const nativeModule = requireOptionalNativeModule(moduleName);
  if (nativeModule) return nativeModule;
  return makeNoopModule(moduleName);
}
