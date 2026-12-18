"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const fallbackStore = new Map();
function getNative() {
  try {
    if (globalThis.expo && globalThis.expo.modules && globalThis.expo.modules.ExpoSecureStore) {
      return globalThis.expo.modules.ExpoSecureStore;
    }
    const RN = require("react-native");
    if (RN && RN.TurboModuleRegistry && typeof RN.TurboModuleRegistry.get === "function") {
      return RN.TurboModuleRegistry.get("ExpoSecureStore") || null;
    }
  } catch {}
  return null;
}
exports.WHEN_UNLOCKED = 0;
exports.AFTER_FIRST_UNLOCK = 1;
exports.ALWAYS = 2;
exports.WHEN_PASSCODE_SET_THIS_DEVICE_ONLY = 3;
exports.WHEN_UNLOCKED_THIS_DEVICE_ONLY = 4;
exports.AFTER_FIRST_UNLOCK_THIS_DEVICE_ONLY = 5;
exports.ALWAYS_THIS_DEVICE_ONLY = 6;
exports.isAvailableAsync = async function () { return true; };
exports.canUseBiometricAuthentication = function () {
  const n = getNative();
  if (n && typeof n.canUseBiometricAuthentication === "function") {
    try { return Boolean(n.canUseBiometricAuthentication()); } catch {}
  }
  return false;
};
exports.getItem = function (key, options) {
  const n = getNative();
  if (n && typeof n.getValueWithKeySync === "function") {
    try {
      const v = n.getValueWithKeySync(String(key), options || {});
      return v === undefined ? null : v;
    } catch {}
  }
  return fallbackStore.has(key) ? fallbackStore.get(key) : null;
};
exports.setItem = function (key, value, options) {
  const n = getNative();
  if (n && typeof n.setValueWithKeySync === "function") {
    try { n.setValueWithKeySync(String(value), String(key), options || {}); return; } catch {}
  }
  fallbackStore.set(String(key), String(value));
};
exports.getItemAsync = async function (key, options) {
  const n = getNative();
  if (n && typeof n.getValueWithKeyAsync === "function") {
    try {
      const v = await n.getValueWithKeyAsync(String(key), options || {});
      return v === undefined ? null : v;
    } catch {}
  }
  return fallbackStore.has(key) ? fallbackStore.get(key) : null;
};
exports.setItemAsync = async function (key, value, options) {
  const n = getNative();
  if (n && typeof n.setValueWithKeyAsync === "function") {
    try { await n.setValueWithKeyAsync(String(value), String(key), options || {}); return; } catch {}
  }
  fallbackStore.set(String(key), String(value));
};
exports.deleteItemAsync = async function (key, options) {
  const n = getNative();
  if (n && typeof n.deleteValueWithKeyAsync === "function") {
    try { await n.deleteValueWithKeyAsync(String(key), options || {}); return; } catch {}
  }
  fallbackStore.delete(String(key));
};
exports.default = exports;
