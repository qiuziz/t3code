"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const expoConfig = {
  name: "T3 Code",
  slug: "t3code",
  scheme: "t3",
  version: "0.2.11",
  extra: {},
};
const Constants = {
  expoConfig,
  manifest: expoConfig,
  manifest2: { extra: { expoClient: expoConfig } },
  expoVersion: "58.0.26",
  appOwnership: null,
  executionEnvironment: "bare",
  isDevice: true,
  platform: { harmony: {} },
  statusBarHeight: 44,
  systemFonts: [],
  sessionId: "harmony-session",
  getWebViewUserAgentAsync: async function () { return "T3CodeHarmony/0.2.11"; },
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
