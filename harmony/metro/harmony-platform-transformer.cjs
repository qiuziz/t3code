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

const COMPOSER_GRADIENT_MARKER =
  '"absolute inset-0 bg-linear-to-b from-screen/0 via-screen/60 to-screen/90"';

function transform(params) {
  const rel = normalizeRelPath(params && params.filename);
  let src = params && params.src;
  let changed = false;
  if (rel === "apps/mobile/src/features/threads/ThreadComposer.tsx" && typeof src === "string") {
    // RNOH 0.88 does not paint CSS linear-gradient (experimental_backgroundImage), leaving the
    // floating composer safe-area gutter transparent so chat text bleeds through underneath.
    // Replace with an opaque bottom screen backdrop covering the composer bottom gutter & safe area.
    if (src.includes(COMPOSER_GRADIENT_MARKER)) {
      src = src.replace(
        COMPOSER_GRADIENT_MARKER,
        '"absolute inset-x-0 bottom-0 top-[26px] bg-screen"',
      );
      changed = true;
    }
  }
  if (IOS_PARITY_PLATFORM_FILES.has(rel) && typeof src === "string") {
    const rewritten = src.replace(/\bPlatform\.(OS|select)\b/g, "__T3HarmonyIosPlatform.$1");
    if (rewritten !== src) {
      src =
        "const __T3HarmonyIosPlatform = require(" + JSON.stringify(shimPath) + ");\n" + rewritten;
      changed = true;
    }
  }
  if (changed) {
    return getUpstreamTransformer().transform({ ...params, src });
  }
  return getUpstreamTransformer().transform(params);
}

module.exports = {
  transform,
  getCacheKey() {
    const base = getUpstreamTransformer();
    const baseKey = typeof base.getCacheKey === "function" ? base.getCacheKey() : "";
    return baseKey + "|t3-harmony-ios-platform-v2|" + IOS_PARITY_PLATFORM_FILES.size;
  },
};
