"use strict";
Object.defineProperty(exports, "__esModule", { value: true });

let cachedVersion = null;
let cachedScheme = null;
let cachedSessionId = null;
let cachedExecutionEnvironment = null;

function readNativeModuleConstants(moduleName) {
  try {
    const RN = require("react-native");
    const tm = RN && RN.TurboModuleRegistry && typeof RN.TurboModuleRegistry.get === "function"
      ? RN.TurboModuleRegistry.get(moduleName)
      : null;
    if (!tm) return null;
    if (typeof tm.getConstants === "function") {
      const c = tm.getConstants();
      if (c && typeof c === "object") return c;
    }
    return tm;
  } catch {
    return null;
  }
}

function resolveVersion() {
  if (cachedVersion) return cachedVersion;
  const nativeConstants = readNativeModuleConstants("ExponentConstants");
  const fromConstants =
    (nativeConstants && nativeConstants.expoConfig && typeof nativeConstants.expoConfig.version === "string" && nativeConstants.expoConfig.version) ||
    (nativeConstants && nativeConstants.manifest && typeof nativeConstants.manifest.version === "string" && nativeConstants.manifest.version) ||
    null;
  if (fromConstants) {
    cachedVersion = fromConstants;
    return cachedVersion;
  }
  const nativeApp = readNativeModuleConstants("ExpoApplication");
  const fromApp =
    nativeApp && typeof nativeApp.nativeApplicationVersion === "string" && nativeApp.nativeApplicationVersion
      ? nativeApp.nativeApplicationVersion
      : null;
  if (fromApp) {
    cachedVersion = fromApp;
    return cachedVersion;
  }
  return "0.0.0";
}

function resolveScheme() {
  if (cachedScheme) return cachedScheme;
  const nativeConstants = readNativeModuleConstants("ExponentConstants");
  const fromConstants =
    (nativeConstants && nativeConstants.expoConfig && typeof nativeConstants.expoConfig.scheme === "string" && nativeConstants.expoConfig.scheme) ||
    (nativeConstants && nativeConstants.manifest && typeof nativeConstants.manifest.scheme === "string" && nativeConstants.manifest.scheme) ||
    null;
  if (fromConstants) {
    cachedScheme = fromConstants;
    return cachedScheme;
  }
  return "t3code";
}

function resolveSessionId() {
  if (cachedSessionId) return cachedSessionId;
  const nativeConstants = readNativeModuleConstants("ExponentConstants");
  if (nativeConstants && typeof nativeConstants.sessionId === "string" && nativeConstants.sessionId) {
    cachedSessionId = nativeConstants.sessionId;
    return cachedSessionId;
  }
  return "harmony-session";
}

function resolveExecutionEnvironment() {
  if (cachedExecutionEnvironment) return cachedExecutionEnvironment;
  const nativeConstants = readNativeModuleConstants("ExponentConstants");
  if (nativeConstants && typeof nativeConstants.executionEnvironment === "string" && nativeConstants.executionEnvironment) {
    cachedExecutionEnvironment = nativeConstants.executionEnvironment;
    return cachedExecutionEnvironment;
  }
  return "standalone";
}

const expoConfig = {
  name: "T3 Code",
  slug: "t3code",
  extra: {},
  get scheme() {
    return resolveScheme();
  },
  get version() {
    return resolveVersion();
  },
};

const Constants = {
  expoConfig,
  manifest: expoConfig,
  manifest2: { extra: { expoClient: expoConfig } },
  expoVersion: "58.0.26",
  appOwnership: null,
  get executionEnvironment() {
    return resolveExecutionEnvironment();
  },
  isDevice: true,
  platform: { harmony: {} },
  statusBarHeight: 44,
  systemFonts: [],
  get sessionId() {
    return resolveSessionId();
  },
  getWebViewUserAgentAsync: async function () {
    return "T3CodeHarmony/" + resolveVersion();
  },
};

exports.ExecutionEnvironment = {
  Bare: "bare",
  Standalone: "standalone",
  StoreClient: "storeClient",
};
exports.AppOwnership = {
  Expo: "expo",
};
exports.default = Constants;
