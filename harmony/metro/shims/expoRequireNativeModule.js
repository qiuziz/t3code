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
  addListener() {
    return { remove: noopFn };
  }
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
          if (prop === "modelName" || prop === "designName" || prop === "productName")
            return "HarmonyOS";
          if (prop === "osName") return "HarmonyOS";
          if (prop === "osVersion") return "5.0";
          if (prop === "isDevice") return true;
          if (prop === "deviceType") return 1;
          if (prop === "totalMemory") return 12 * 1024 * 1024 * 1024;
        }
        if (moduleName === "ExpoUpdates") {
          if (prop === "manifestString") return "";
          if (prop === "manifest") return {};
          if (
            prop === "isEnabled" ||
            prop === "isEmergencyLaunch" ||
            prop === "isUsingEmbeddedAssets"
          )
            return false;
          if (prop === "isEmbeddedLaunch") return true;
          if (prop === "launchDuration" || prop === "commitTime") return 0;
          if (prop === "channel" || prop === "runtimeVersion" || prop === "updateId") return "";
        }
        if (prop === "then" || prop === Symbol.toPrimitive || prop === Symbol.iterator)
          return undefined;
        if (prop === "addListener")
          return function addListener() {
            return { remove: noopFn };
          };
        if (prop === "removeAllListeners" || prop === "removeListeners") return noopFn;
        if (typeof prop === "string" && /^[A-Z]/.test(prop)) return NoopSharedObject;
        if (typeof prop === "string" && /Async$|Promise$/.test(prop)) return noopAsync;
        return noopFn;
      },
    },
  );
}

function bytesToBase64(bytes) {
  const arr =
    bytes instanceof Uint8Array
      ? bytes
      : bytes instanceof ArrayBuffer
        ? new Uint8Array(bytes)
        : new Uint8Array(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let binary = "";
  for (let i = 0; i < arr.length; i++) binary += String.fromCharCode(arr[i]);
  return typeof btoa === "function" ? btoa(binary) : binary;
}

function base64ToBytes(b64) {
  const binary = typeof atob === "function" ? atob(b64) : b64;
  const out = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
}

function createNetworkListenerAdapter(target) {
  let count = 0;
  const removeAll = new Set();
  return {
    addListener(eventName, listener) {
      if (eventName !== "onNetworkStateChanged") return { remove: noopFn };
      const RN = require("react-native");
      const emitter = RN && RN.DeviceEventEmitter;
      if (!emitter || typeof emitter.addListener !== "function") return { remove: noopFn };
      const subscription = emitter.addListener("ExpoNetwork::onNetworkStateChanged", (state) => {
        listener(state);
      });
      count++;
      try {
        if (count === 1) target.startObservingNetworkState();
      } catch (error) {
        count--;
        subscription.remove();
        throw error;
      }
      const remove = () => {
        if (!removeAll.delete(remove)) return;
        subscription.remove();
        count--;
        if (count === 0) target.stopObservingNetworkState();
      };
      removeAll.add(remove);
      return { remove };
    },
    removeAllListeners() {
      for (const remove of Array.from(removeAll)) remove();
    },
  };
}

function wrapTurboModuleConstants(tm, moduleName) {
  if (!tm || typeof tm !== "object") return tm;
  const networkAdapter = moduleName === "ExpoNetwork" ? createNetworkListenerAdapter(tm) : null;
  return new Proxy(tm, {
    get(target, prop, receiver) {
      const direct = Reflect.get(target, prop, receiver);
      if (direct !== undefined) return direct;
      if (prop === "sendBinary" && moduleName === "T3WebSocket") {
        return function sendBinary(id, bytes) {
          return target.sendBinary(id, typeof bytes === "string" ? bytes : bytesToBase64(bytes));
        };
      }
      if (prop === "addListener") {
        if (moduleName === "ExpoNetwork") {
          return networkAdapter.addListener;
        }
        if (moduleName === "T3WebSocket") {
          return function addListener(eventName, listener) {
            const RN = require("react-native");
            const emitter = RN && RN.DeviceEventEmitter;
            if (!emitter || typeof emitter.addListener !== "function") return { remove: noopFn };
            return emitter.addListener("T3WebSocket::" + eventName, function (ev) {
              if (eventName === "message" && ev && typeof ev.base64 === "string") {
                listener({ id: ev.id, data: base64ToBytes(ev.base64) });
                return;
              }
              listener(ev);
            });
          };
        }
        return function addListener() {
          return { remove: noopFn };
        };
      }
      if ((prop === "removeListeners" || prop === "removeAllListeners") && networkAdapter) {
        return networkAdapter.removeAllListeners;
      }
      if (prop === "removeListeners" || prop === "removeAllListeners") return noopFn;
      if (
        typeof prop === "string" &&
        prop !== "then" &&
        typeof target.getConstants === "function"
      ) {
        try {
          const constants = target.getConstants();
          if (constants && typeof constants === "object" && prop in constants) {
            return constants[prop];
          }
        } catch {}
      }
      return undefined;
    },
  });
}

function requireOptionalNativeModule(moduleName) {
  if (globalThis.expo && globalThis.expo.modules && globalThis.expo.modules[moduleName]) {
    return globalThis.expo.modules[moduleName];
  }
  try {
    const RN = require("react-native");
    if (RN && RN.TurboModuleRegistry && typeof RN.TurboModuleRegistry.get === "function") {
      const tm = RN.TurboModuleRegistry.get(moduleName);
      if (tm) return wrapTurboModuleConstants(tm, moduleName);
    }
  } catch {}
  return null;
}

function requireNativeModule(moduleName) {
  const nativeModule = requireOptionalNativeModule(moduleName);
  if (nativeModule) return nativeModule;
  return makeNoopModule(moduleName);
}
