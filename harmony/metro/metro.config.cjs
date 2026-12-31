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
  ["Libraries/Components/ScrollView/ScrollView", path.join(rnohDir, "ScrollView.harmony.js")],
]);

const PACKAGE_SHIMS = new Map([
  ["expo-sqlite", path.join(shimsDir, "expoSqlite.js")],
  ["expo-file-system", path.join(shimsDir, "expoFileSystem.js")],
  ["expo-secure-store", path.join(shimsDir, "expoSecureStore.js")],
]);

const MOBILE_SRC_SHIMS = new Map([
  [path.join(mobileRoot, "src/connection/catalog.ts"), path.join(shimsDir, "connectionCatalog.js")],
  [path.join(mobileRoot, "src/connection/runtime.ts"), path.join(shimsDir, "connectionRuntime.js")],
  [path.join(mobileRoot, "src/lib/runtime.ts"), path.join(shimsDir, "libRuntime.js")],
  [path.join(mobileRoot, "src/state/threads.ts"), path.join(shimsDir, "stateThreads.js")],
  [path.join(mobileRoot, "src/state/shell.ts"), path.join(shimsDir, "stateShell.js")],
  [
    path.join(mobileRoot, "src/features/voice-input/voiceGrantStorage.ts"),
    path.join(shimsDir, "voiceGrantStorage.js"),
  ],
]);

function stripExt(p) {
  return p.replace(/\.(harmony|ios|android|native|web)?\.(js|jsx|ts|tsx|mjs|cjs)$/, "");
}

module.exports = Promise.resolve(require(path.join(mobileRoot, "metro.config.js"))).then(
  (baseConfig) => {
    const prevResolveRequest = baseConfig.resolver?.resolveRequest;

    baseConfig.watchFolders = [...new Set([...(baseConfig.watchFolders ?? []), __dirname])];
    baseConfig.resolver = {
      ...baseConfig.resolver,
      platforms: ["harmony", "ios", "native"],
      resolverMainFields: ["react-native", "browser", "main"],
      resolveRequest(context, moduleName, platform) {
        const origin = context.originModulePath || "";
        const fromShims = origin.startsWith(shimsDir);
        const fromRnoh = origin.startsWith(rnohDir);

        if (!fromShims && PACKAGE_SHIMS.has(moduleName)) {
          return { type: "sourceFile", filePath: PACKAGE_SHIMS.get(moduleName) };
        }

        if (!fromShims && moduleName === "./ExpoLinking" && origin.includes("expo-linking")) {
          return { type: "sourceFile", filePath: path.join(shimsDir, "expoLinking.js") };
        }

        if (!fromShims && moduleName === "./RNLinking" && origin.includes("expo-linking")) {
          return { type: "sourceFile", filePath: path.join(shimsDir, "expoLinkingRNLinking.js") };
        }

        const resolve = (ctx, name, plat) => {
          if (prevResolveRequest) {
            return prevResolveRequest(ctx, name, plat);
          }
          return ctx.resolveRequest(ctx, name, plat);
        };

        let resolved;
        try {
          resolved = resolve(context, moduleName, platform);
        } catch (err) {
          if (platform === "harmony") {
            resolved = resolve(context, moduleName, "ios");
          } else {
            throw err;
          }
        }

        if (resolved && resolved.type === "sourceFile") {
          const fp = resolved.filePath;

          if (!fromShims && MOBILE_SRC_SHIMS.has(fp)) {
            return { type: "sourceFile", filePath: MOBILE_SRC_SHIMS.get(fp) };
          }

          if (!fromRnoh) {
            const rnMarker = "/react-native/Libraries/";
            const idx = fp.indexOf(rnMarker);
            if (idx >= 0) {
              const rel = stripExt("Libraries/" + fp.slice(idx + rnMarker.length));
              if (RNOH_FILE_OVERRIDES.has(rel)) {
                return { type: "sourceFile", filePath: RNOH_FILE_OVERRIDES.get(rel) };
              }
            }
          }
        }

        return resolved;
      },
    };

    return baseConfig;
  },
);
