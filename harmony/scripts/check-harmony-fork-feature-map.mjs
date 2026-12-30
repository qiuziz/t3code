#!/usr/bin/env node
import * as NodeChildProcess from "node:child_process";
import * as NodeFS from "node:fs";
import * as NodeModule from "node:module";
import * as NodePath from "node:path";
import * as NodeURL from "node:url";

const __dirname = NodePath.dirname(NodeURL.fileURLToPath(import.meta.url));
const repoRoot = NodePath.resolve(__dirname, "../..");
const mapPath = NodePath.join(repoRoot, "harmony/docs/harmony-fork-feature-map.md");
const whitelistPath = NodePath.join(repoRoot, "harmony/metro/ios-parity-platform-files.cjs");

const require = NodeModule.createRequire(import.meta.url);
const errors = [];
const warnings = [];

// 1. Check feature map file and required sections
if (!NodeFS.existsSync(mapPath)) {
  errors.push(`Missing feature map: harmony/docs/harmony-fork-feature-map.md`);
  reportAndExit();
}

const content = NodeFS.readFileSync(mapPath, "utf8");
const requiredSections = [
  "## 1. 上游同步基线与合入策略",
  "## 2. 鸿蒙适配层全景清单",
  "## 3. 鸿蒙专属定制与发布规则",
  "## 4. 逐项功能认证矩阵",
];

for (const heading of requiredSections) {
  if (!content.includes(heading)) {
    errors.push(`Missing required section heading: ${heading}`);
  }
}

// Validate 3-state matrix statuses (通过 / 失败 / 未验证)
const matrixSection = content.split("## 4. 逐项功能认证矩阵")[1] ?? "";
const allowedStatuses = new Set(["通过", "失败", "未验证"]);
let matrixRows = 0;
for (const line of matrixSection.split(/\r?\n/)) {
  const trimmed = line.trim();
  if (!trimmed.startsWith("|") || trimmed.startsWith("| ---")) continue;
  const cells = trimmed
    .split("|")
    .slice(1, -1)
    .map((c) => c.trim());
  if (cells.length < 4 || cells[0] === "功能模块") continue;
  matrixRows += 1;
  for (const colIdx of [2, 3]) {
    if (!allowedStatuses.has(cells[colIdx])) {
      errors.push(
        `Invalid matrix status "${cells[colIdx]}" in row "${cells[0]}" (col ${colIdx + 1}); must be one of 通过 / 失败 / 未验证`,
      );
    }
  }
}
if (matrixRows === 0) {
  errors.push("No feature certification rows found in section 4.");
}

// 2. Check referenced harmony/ paths exist
const pathPattern = /`(harmony\/[A-Za-z0-9_./-]+)`/g;
const checkedPaths = new Set();
const skippedMissing = new Set();
for (const match of content.matchAll(pathPattern)) {
  const relPath = match[1].replace(/[.,;:]+$/, "");
  if (checkedPaths.has(relPath) || relPath.includes("*")) continue;
  checkedPaths.add(relPath);
  const absPath = NodePath.join(repoRoot, relPath);
  if (!NodeFS.existsSync(absPath)) {
    skippedMissing.add(relPath);
    errors.push(`Referenced path does not exist: ${relPath}`);
  }
}

// 3. Check Metro whitelist file count consistency
if (!NodeFS.existsSync(whitelistPath)) {
  errors.push(`Missing whitelist file: harmony/metro/ios-parity-platform-files.cjs`);
} else {
  const { IOS_PARITY_PLATFORM_FILES } = require(whitelistPath);
  const actualCount =
    IOS_PARITY_PLATFORM_FILES instanceof Set
      ? IOS_PARITY_PLATFORM_FILES.size
      : Array.isArray(IOS_PARITY_PLATFORM_FILES)
        ? IOS_PARITY_PLATFORM_FILES.length
        : -1;

  const headingMatch = content.match(/### 2\.1 Metro 方案 B 白名单（(\d+) 个文件）/);
  const registeredCount = headingMatch ? Number.parseInt(headingMatch[1], 10) : NaN;

  if (actualCount < 0) {
    errors.push("Unable to read IOS_PARITY_PLATFORM_FILES size from ios-parity-platform-files.cjs");
  } else if (!Number.isFinite(registeredCount)) {
    errors.push(
      "Missing registered whitelist count in heading: ### 2.1 Metro 方案 B 白名单（<N> 个文件）",
    );
  } else if (actualCount !== registeredCount) {
    errors.push(
      `Metro whitelist count mismatch: doc declares ${registeredCount}, ios-parity-platform-files.cjs has ${actualCount}`,
    );
  }
}

// 4. Check apps/mobile/ and packages/ have no unregistered modifications (read-only)
try {
  const statusOut = NodeChildProcess.execFileSync(
    "git",
    ["status", "--porcelain", "--", "apps/mobile", "packages"],
    { cwd: repoRoot, encoding: "utf8" },
  ).trim();
  if (statusOut.length > 0) {
    warnings.push(
      `Detected modifications under apps/mobile/ or packages/ (read-only check):\n${statusOut}`,
    );
  }
} catch (err) {
  warnings.push(`Skipped git status check: ${err.message}`);
}

reportAndExit();

function reportAndExit() {
  for (const w of warnings) {
    console.warn(`[WARN] ${w}`);
  }
  if (errors.length > 0) {
    console.error(`[FAIL] harmony-fork-feature-map check failed (${errors.length} error(s)):`);
    for (const e of errors) {
      console.error(`  - ${e}`);
    }
    process.exit(1);
  }
  console.log(
    `[OK] harmony-fork-feature-map verified: sections=${requiredSections.length}, matrixRows=${matrixRows}, pathsChecked=${checkedPaths.size}, upstreamClean=${warnings.length === 0 ? "yes" : "check-warn"}`,
  );
  process.exit(0);
}
