const fs = require("node:fs");
const path = require("node:path");

const repoRoot = path.resolve(__dirname, "../..");
const mobileRoot = path.join(repoRoot, "apps/mobile");
const rnohDir = path.join(__dirname, "rnoh-088");
const shimsDir = path.join(__dirname, "shims");

const RNOH_FILE_OVERRIDES = new Map([
  ["Libraries/Utilities/Platform", path.join(rnohDir, "Platform.harmony.js")],
  [
    "Libraries/StyleSheet/PlatformColorValueTypes",
    path.join(rnohDir, "PlatformColorValueTypes.harmony.js"),
  ],
  ["Libraries/Image/resolveAssetSource", path.join(rnohDir, "resolveAssetSource.harmony.js")],
  ["Libraries/Image/AssetSourceResolver", path.join(rnohDir, "AssetSourceResolver.harmony.js")],
  ["Libraries/Image/AssetRegistry", path.join(rnohDir, "AssetRegistry.harmony.js")],
  ["Libraries/NativeComponent/BaseViewConfig", path.join(rnohDir, "BaseViewConfig.harmony.js")],
  ["Libraries/Utilities/BackHandler", path.join(rnohDir, "BackHandler.harmony.js")],
  [
    "Libraries/Animated/shouldUseTurboAnimatedModule",
    path.join(rnohDir, "shouldUseTurboAnimatedModule.harmony.js"),
  ],
  ["Libraries/Image/Image", path.join(rnohDir, "Image.harmony.js")],
  [
    "Libraries/Components/ScrollView/processDecelerationRate",
    path.join(rnohDir, "processDecelerationRate.harmony.js"),
  ],
  ["Libraries/Components/SafeAreaView/SafeAreaView", path.join(rnohDir, "SafeAreaView.harmony.js")],
  ["Libraries/Settings/Settings", path.join(rnohDir, "Settings.harmony.js")],
  ["Libraries/Components/Switch/Switch", path.join(rnohDir, "Switch.harmony.js")],
  ["Libraries/Alert/Alert", path.join(rnohDir, "Alert.harmony.js")],
  ["Libraries/Components/ScrollView/ScrollView", path.join(rnohDir, "ScrollView.harmony.js")],
  [
    "Libraries/Components/RefreshControl/RefreshControl",
    path.join(rnohDir, "RefreshControl.harmony.js"),
  ],
]);

const PACKAGE_SHIMS = new Map([
  ["expo-sqlite", path.join(shimsDir, "expoSqlite.js")],
  ["expo-secure-store", path.join(shimsDir, "expoSecureStore.js")],
  ["react-native-nitro-modules", path.join(shimsDir, "nitroModules.js")],
  ["react-native-pdf-jsi", path.join(shimsDir, "nitroModules.js")],
  ["react-native-webview", path.join(shimsDir, "webView.js")],
  ["expo-widgets", path.join(shimsDir, "expoWidgets.js")],
  ["expo-image", path.join(shimsDir, "expoImage.js")],
  ["expo-constants", path.join(shimsDir, "expoConstants.js")],
  ["effect/Cause", path.join(shimsDir, "effectCause.js")],
  ["@legendapp/list", path.join(shimsDir, "legendList.js")],
  ["@legendapp/list/react-native", path.join(shimsDir, "legendList.js")],
  ["@legendapp/list/reanimated", path.join(shimsDir, "legendList.js")],
  ["@legendapp/list/keyboard", path.join(shimsDir, "legendList.js")],
]);

// Official shared apps/mobile connection/runtime, catalog, lib/runtime, and state/{shell,threads,query}
// run directly on Harmony RNOH 0.88 (backed by native fetch, WebSocket, ExpoCrypto, ExpoSecureStore,
// ExpoNetwork, and relationalStore expo-sqlite). Only platform UI/storage shims remain below.
const MOBILE_SRC_SHIMS = new Map([
  [
    path.join(mobileRoot, "src/features/voice-input/voiceGrantStorage.ts"),
    path.join(shimsDir, "voiceGrantStorage.js"),
  ],
  [
    path.join(mobileRoot, "src/features/settings/components/SettingsSection.tsx"),
    path.join(shimsDir, "settingsSection.js"),
  ],
  [
    path.join(mobileRoot, "src/components/ProviderIcon.tsx"),
    path.join(shimsDir, "providerIcon.js"),
  ],
]);

function stripExt(p) {
  return p.replace(/\.(harmony|ios|android|native|web)?\.(js|jsx|ts|tsx|mjs|cjs)$/, "");
}

module.exports = function applyHarmonyMetro(baseConfig) {
  console.log("[harmony-metro] Attaching Harmony RNOH 0.88.1 + native bridge resolver");
  const prevResolveRequest = baseConfig.resolver?.resolveRequest;

  baseConfig.watchFolders = [...new Set([...(baseConfig.watchFolders ?? []), __dirname])];
  baseConfig.resolver = {
    ...baseConfig.resolver,
    resolverMainFields: ["react-native", "browser", "main"],
    resolveRequest(context, moduleName, platform) {
      const origin = context.originModulePath || "";
      const fromShims = origin.startsWith(shimsDir);
      const fromRnoh = origin.startsWith(rnohDir);

      if (moduleName === "@react-native/assets-registry/path-support") {
        return {
          type: "sourceFile",
          filePath: fs.realpathSync(
            path.join(mobileRoot, "node_modules/react-native/Libraries/Image/AssetUtils.js"),
          ),
        };
      }
      if (moduleName === "@react-native/assets-registry/registry") {
        if (origin === path.join(rnohDir, "AssetRegistry.harmony.js")) {
          return {
            type: "sourceFile",
            filePath: fs.realpathSync(
              path.join(
                mobileRoot,
                "node_modules/react-native/src/private/assets/AssetRegistry.js",
              ),
            ),
          };
        }
        return { type: "sourceFile", filePath: path.join(rnohDir, "AssetRegistry.harmony.js") };
      }
      if (!fromShims && PACKAGE_SHIMS.has(moduleName)) {
        return { type: "sourceFile", filePath: PACKAGE_SHIMS.get(moduleName) };
      }

      if (!fromShims && moduleName === "./ExpoLinking" && origin.includes("expo-linking")) {
        return { type: "sourceFile", filePath: path.join(shimsDir, "expoLinking.js") };
      }

      if (!fromShims && moduleName === "./RNLinking" && origin.includes("expo-linking")) {
        return { type: "sourceFile", filePath: path.join(shimsDir, "expoLinkingRNLinking.js") };
      }

      const effectiveCtx =
        (fromRnoh && moduleName.startsWith("@react-native/")) ||
        (fromShims && moduleName === "whatwg-fetch")
          ? {
              ...context,
              originModulePath: fs.realpathSync(
                path.join(mobileRoot, "node_modules/react-native/index.js"),
              ),
            }
          : context;
      const resolved = prevResolveRequest
        ? prevResolveRequest(effectiveCtx, moduleName, platform)
        : effectiveCtx.resolveRequest(effectiveCtx, moduleName, platform);

      if (resolved && resolved.type === "sourceFile") {
        const fp = resolved.filePath;

        if (
          !fromShims &&
          /\/expo-modules-core\/(build|src)\/requireNativeModule\.(js|ts)$/.test(fp)
        ) {
          return {
            type: "sourceFile",
            filePath: path.join(shimsDir, "expoRequireNativeModule.js"),
          };
        }
        if (!fromShims && MOBILE_SRC_SHIMS.has(fp)) {
          return { type: "sourceFile", filePath: MOBILE_SRC_SHIMS.get(fp) };
        }

        if (!fromRnoh) {
          const rnMarker = "/react-native/Libraries/";
          const idx = fp.indexOf(rnMarker);
          if (idx >= 0) {
            const rawRel = "Libraries/" + fp.slice(idx + rnMarker.length);
            if (rawRel === "Libraries/Components/ScrollView/ScrollView.js") {
              return {
                type: "sourceFile",
                filePath: RNOH_FILE_OVERRIDES.get("Libraries/Components/ScrollView/ScrollView"),
              };
            }
            if (rawRel === "Libraries/Components/RefreshControl/RefreshControl.js") {
              return {
                type: "sourceFile",
                filePath: RNOH_FILE_OVERRIDES.get(
                  "Libraries/Components/RefreshControl/RefreshControl",
                ),
              };
            }
            if (rawRel === "Libraries/Alert/Alert.js") {
              return {
                type: "sourceFile",
                filePath: RNOH_FILE_OVERRIDES.get("Libraries/Alert/Alert"),
              };
            }
            if (rawRel === "Libraries/Components/Switch/Switch.js") {
              return {
                type: "sourceFile",
                filePath: RNOH_FILE_OVERRIDES.get("Libraries/Components/Switch/Switch"),
              };
            }
            const rel = stripExt(rawRel);
            if (RNOH_FILE_OVERRIDES.has(rel)) {
              return { type: "sourceFile", filePath: RNOH_FILE_OVERRIDES.get(rel) };
            }
          }
        }
      }

      if (
        resolved &&
        resolved.type === "sourceFile" &&
        typeof resolved.filePath === "string" &&
        /\/expo-modules-core\/build\/NativeViewManagerAdapter(\.native)?\.js$/.test(
          resolved.filePath,
        )
      ) {
        return { filePath: path.join(shimsDir, "nativeViewManagerAdapter.js"), type: "sourceFile" };
      }
      if (
        resolved &&
        resolved.type === "sourceFile" &&
        typeof resolved.filePath === "string" &&
        resolved.filePath.endsWith("/expo/build/winter/fetch/fetch.js")
      ) {
        return { filePath: path.join(shimsDir, "expoFetch.js"), type: "sourceFile" };
      }
      if (
        resolved &&
        resolved.type === "sourceFile" &&
        typeof resolved.filePath === "string" &&
        /\/react-native-screens\/(src|lib\/commonjs|lib\/module)\/components\/modals\/sheet\/SheetBase\.(tsx|ts|js)$/.test(
          resolved.filePath,
        )
      ) {
        return { filePath: path.join(shimsDir, "formSheet.js"), type: "sourceFile" };
      }
      if (
        typeof resolved.filePath === "string" &&
        resolved.filePath.endsWith("/expo-file-system/build/ExpoFileSystem.js")
      ) {
        return { filePath: path.join(shimsDir, "expoFileSystem.js"), type: "sourceFile" };
      }
      return resolved;
    },
  };

  baseConfig.transformer = {
    ...baseConfig.transformer,
    babelTransformerPath: path.join(__dirname, "harmony-platform-transformer.cjs"),
  };

  return baseConfig;
};
