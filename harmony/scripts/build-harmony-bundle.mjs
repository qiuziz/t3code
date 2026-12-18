#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const repoRoot = path.resolve(__dirname, "../..");
const mobileRoot = path.join(repoRoot, "apps/mobile");
const outBundle = path.join(
  repoRoot,
  "harmony/entry/src/main/resources/rawfile/t3-original/workspace.runtime.bundle",
);
const outAssets = path.join(
  repoRoot,
  "harmony/entry/src/main/resources/rawfile/t3-original",
);

fs.mkdirSync(path.dirname(outBundle), { recursive: true });
fs.mkdirSync(outAssets, { recursive: true });

const extraArgs = process.argv.includes("--reset-cache") ? ["--reset-cache"] : [];
console.log("[build-harmony-bundle] Running Metro from", mobileRoot);
const res = spawnSync(
  process.execPath,
  [
    path.join(mobileRoot, "node_modules/expo/bin/cli"),
    "export:embed",
    "--platform",
    "ios",
    "--dev",
    "false",
    "--minify",
    "false",
    ...extraArgs,
    "--entry-file",
    "index.ts",
    "--bundle-output",
    outBundle,
    "--assets-dest",
    outAssets,
  ],
  {
    cwd: mobileRoot,
    stdio: "inherit",
    env: {
      ...process.env,
      NODE_ENV: "production",
      APP_VARIANT: "production",
      T3_HARMONY_METRO: "1",
    },
  },
);

if (res.status !== 0) {
  process.exit(res.status ?? 1);
}

const stat = fs.statSync(outBundle);
const content = fs.readFileSync(outBundle, "utf8");
const hasWebMarkdown = content.includes("ENRM_TEXT_CLASS");
const hasHarmonyOs = /OS:\s*['"]harmony['"]/.test(content);
const hasHarmonyBridge = content.includes("T3HarmonyRendererWorkspace");
console.log(
  "[build-harmony-bundle] Built " + outBundle +
  " (" + (stat.size / 1024 / 1024).toFixed(2) + " MB)" +
  " hasHarmonyOs=" + hasHarmonyOs +
  " hasHarmonyBridge=" + hasHarmonyBridge +
  " hasWebMarkdown=" + hasWebMarkdown,
);
if (hasWebMarkdown || !hasHarmonyOs || !hasHarmonyBridge) {
  console.error("[build-harmony-bundle] ERROR: Bundle verification failed!");
  process.exit(1);
}
