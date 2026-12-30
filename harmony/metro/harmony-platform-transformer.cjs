"use strict";

const path = require("path");
const { IOS_PARITY_PLATFORM_FILES } = require("./ios-parity-platform-files.cjs");

const repoRoot = path.resolve(__dirname, "../..");
const mobileRoot = path.join(repoRoot, "apps/mobile");
const shimPath = path.join(__dirname, "shims/platformIosCompat.js");

let upstreamTransformer = null;
function getUpstreamTransformer() {
  if (!upstreamTransformer) {
    const expoMetro = require(require.resolve("expo/metro-config", { paths: [mobileRoot] }));
    const upstreamPath = expoMetro.getDefaultConfig(mobileRoot).transformer.babelTransformerPath;
    upstreamTransformer = require(upstreamPath);
  }
  return upstreamTransformer;
}

function normalizeRelPath(filename) {
  if (!filename || typeof filename !== "string") return "";
  const abs = path.isAbsolute(filename) ? filename : path.resolve(mobileRoot, filename);
  return path.relative(repoRoot, abs).split(path.sep).join("/");
}

function transform(params) {
  const rel = normalizeRelPath(params && params.filename);
  if (IOS_PARITY_PLATFORM_FILES.has(rel) && typeof params.src === "string") {
    const rewritten = params.src.replace(/\bPlatform\.(OS|select)\b/g, "__T3HarmonyIosPlatform.$1");
    if (rewritten !== params.src) {
      const injected =
        "const __T3HarmonyIosPlatform = require(" + JSON.stringify(shimPath) + ");\n" + rewritten;
      return getUpstreamTransformer().transform({ ...params, src: injected });
    }
  }
  return getUpstreamTransformer().transform(params);
}

module.exports = {
  transform,
  getCacheKey() {
    const base = getUpstreamTransformer();
    const baseKey = typeof base.getCacheKey === "function" ? base.getCacheKey() : "";
    return baseKey + "|t3-harmony-ios-platform-v1|" + IOS_PARITY_PLATFORM_FILES.size;
  },
};
