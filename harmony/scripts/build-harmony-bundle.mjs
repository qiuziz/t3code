#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import crypto from "node:crypto";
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
    "true",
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

// Metro export:embed writes every asset twice: once under its source path
// (assets/<httpServerLocation>/<name>.<type>) and once under its sha256 name
// (assets/<sha256>.<type>). For the brand marks under assets/__assets/{dev,nightly,prod}
// the Harmony shell only reads the sha256 copies: OriginalRnohAssetPaths materializes
// them into the file asset root and OriginalExpoAssetPackage serves
// ExpoAsset.downloadAsync from them. Drop the __assets source-path copy only when a
// byte-identical sha256 copy exists. Other named copies (assets/assets/**) are left
// alone because the rawfile fallback asset root resolves them by name.
function sha256(file) {
  return crypto.createHash("sha256").update(fs.readFileSync(file)).digest("hex");
}

function pruneDuplicateNamedAssets() {
  const assetsDir = path.join(outAssets, "assets");
  const brandDir = path.join(assetsDir, "__assets");
  if (!fs.existsSync(brandDir)) return;
  let removed = 0;
  let removedBytes = 0;
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
        continue;
      }
      if (!entry.isFile()) continue;
      const ext = path.extname(entry.name);
      const hashed = path.join(assetsDir, sha256(full) + ext);
      if (hashed === full || !fs.existsSync(hashed)) continue;
      const size = fs.statSync(full).size;
      fs.rmSync(full);
      removed += 1;
      removedBytes += size;
      console.log(
        "[build-harmony-bundle] Dropped duplicate asset " +
          path.relative(assetsDir, full) + " (" + size + " bytes, kept " + path.basename(hashed) + ")",
      );
    }
  };
  walk(brandDir);
  // Remove directories left empty by the prune.
  const dropEmpty = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.isDirectory()) dropEmpty(path.join(dir, entry.name));
    }
    if (fs.readdirSync(dir).length === 0) fs.rmdirSync(dir);
  };
  dropEmpty(brandDir);
  console.log(
    "[build-harmony-bundle] Duplicate named assets removed: " + removed +
      " files, " + removedBytes + " bytes",
  );
}

pruneDuplicateNamedAssets();

// Text verification must run on the plain JS, before Hermes bytecode replaces it.
const jsBytes = fs.statSync(outBundle).size;
const content = fs.readFileSync(outBundle, "utf8");
const hasWebMarkdown = content.includes("ENRM_TEXT_CLASS");
const hasHarmonyOs = /OS:\s*['"]harmony['"]/.test(content);
const hasHarmonyBridge = content.includes("T3HarmonyRendererWorkspace");
console.log(
  "[build-harmony-bundle] Metro JS " + outBundle +
  " (" + jsBytes + " bytes, " + (jsBytes / 1024 / 1024).toFixed(2) + " MB)" +
  " hasHarmonyOs=" + hasHarmonyOs +
  " hasHarmonyBridge=" + hasHarmonyBridge +
  " hasWebMarkdown=" + hasWebMarkdown,
);
if (hasWebMarkdown || !hasHarmonyOs || !hasHarmonyBridge) {
  console.error("[build-harmony-bundle] ERROR: Bundle verification failed!");
  process.exit(1);
}

// Hermes bytecode: RNOH/Hermes detects HBC by its magic header regardless of file
// name, so the bytecode keeps the name workspace.runtime.bundle.
// T3_HARMONY_SKIP_HERMESC=1 keeps the minified plain JS for debugging.
const HBC_MAGIC = Buffer.from([0xc6, 0x1f, 0xbc, 0x03]);

function findHermesc() {
  if (process.env.HERMESC_PATH) return process.env.HERMESC_PATH;
  const platformDir =
    process.platform === "darwin" ? "osx-bin" :
    process.platform === "win32" ? "win64-bin" : "linux64-bin";
  const roots = [repoRoot, mobileRoot];
  const candidates = [];
  for (const root of roots) {
    candidates.push(path.join(root, "node_modules/hermes-compiler/hermesc", platformDir, "hermesc"));
    candidates.push(path.join(root, "node_modules/react-native/sdks/hermesc", platformDir, "hermesc"));
    const pnpm = path.join(root, "node_modules/.pnpm");
    if (fs.existsSync(pnpm)) {
      for (const dir of fs.readdirSync(pnpm)) {
        if (dir.startsWith("hermes-compiler@")) {
          candidates.push(path.join(pnpm, dir, "node_modules/hermes-compiler/hermesc", platformDir, "hermesc"));
        }
      }
    }
  }
  return candidates.find((c) => fs.existsSync(c));
}

if (process.env.T3_HARMONY_SKIP_HERMESC === "1") {
  console.log("[build-harmony-bundle] T3_HARMONY_SKIP_HERMESC=1: keeping plain JS bundle");
} else {
  const hermesc = findHermesc();
  if (!hermesc) {
    console.error("[build-harmony-bundle] ERROR: hermesc not found (install deps or set HERMESC_PATH / T3_HARMONY_SKIP_HERMESC=1)");
    process.exit(1);
  }
  const hbcOut = outBundle + ".hbc";
  fs.rmSync(hbcOut, { force: true });
  fs.rmSync(hbcOut + ".map", { force: true });
  console.log("[build-harmony-bundle] Compiling Hermes bytecode with", hermesc);
  const hc = spawnSync(hermesc, ["-emit-binary", "-O", "-out", hbcOut, outBundle], { stdio: "inherit" });
  if (hc.status !== 0 || !fs.existsSync(hbcOut)) {
    fs.rmSync(hbcOut, { force: true });
    console.error("[build-harmony-bundle] ERROR: hermesc failed (status " + hc.status + ")");
    process.exit(hc.status || 1);
  }
  const head = Buffer.alloc(4);
  const fd = fs.openSync(hbcOut, "r");
  fs.readSync(fd, head, 0, 4, 0);
  fs.closeSync(fd);
  if (!head.equals(HBC_MAGIC)) {
    fs.rmSync(hbcOut, { force: true });
    console.error("[build-harmony-bundle] ERROR: hermesc output is not Hermes bytecode (magic " + head.toString("hex") + ")");
    process.exit(1);
  }
  fs.renameSync(hbcOut, outBundle);
  fs.rmSync(hbcOut + ".map", { force: true });
  const hbcBytes = fs.statSync(outBundle).size;
  console.log(
    "[build-harmony-bundle] HBC " + outBundle + " (" + hbcBytes + " bytes, " +
      (hbcBytes / 1024 / 1024).toFixed(2) + " MB), JS " + jsBytes + " bytes, ratio " +
      ((hbcBytes / jsBytes) * 100).toFixed(1) + "%",
  );
}
