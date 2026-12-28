#!/usr/bin/env node
/**
 * Verify that every file changed between upstreamTag and HEAD (plus working tree
 * changes when run locally) is mapped to a feature in docs/fork-feature-map.md,
 * and that no declared pattern is stale.
 */
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const repoRoot = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const mapPath = path.join(repoRoot, "docs", "fork-feature-map.md");

function globToRegex(pattern) {
  let out = "^";
  for (let i = 0; i < pattern.length; i += 1) {
    const ch = pattern[i];
    if (ch === "*") {
      if (pattern[i + 1] === "*") {
        if (pattern[i + 2] === "/") {
          out += "(?:.*/)?";
          i += 2;
        } else {
          out += ".*";
          i += 1;
        }
      } else {
        out += "[^/]*";
      }
    } else if (ch === "?") {
      out += "[^/]";
    } else if ("\\^$.|+()[]{}".includes(ch)) {
      out += `\\${ch}`;
    } else {
      out += ch;
    }
  }
  out += "$";
  return new RegExp(out);
}

function parseFeatureMap() {
  if (!fs.existsSync(mapPath)) {
    throw new Error(`Missing feature map: ${mapPath}`);
  }
  const text = fs.readFileSync(mapPath, "utf8");
  const match = /```json\s+fork-feature-map\s*\n([\s\S]*?)\n```/.exec(text);
  if (!match) {
    throw new Error("docs/fork-feature-map.md must contain a ```json fork-feature-map fenced block");
  }
  return JSON.parse(match[1]);
}

function git(args) {
  return execFileSync("git", args, { cwd: repoRoot, encoding: "utf8" }).trim();
}

function collectChangedFiles(upstreamTag) {
  const files = new Set();
  const committed = git(["diff", "--name-only", `${upstreamTag}..HEAD`]);
  for (const line of committed.split("\n")) {
    if (line.trim()) files.add(line.trim());
  }
  // Also include staged/unstaged/untracked files during local dev checks
  if (!process.env.CI) {
    const dirty = git(["status", "--porcelain"]);
    for (const line of dirty.split("\n")) {
      if (!line.trim()) continue;
      const entry = line.slice(3).trim();
      const target = entry.includes(" -> ") ? entry.split(" -> ").pop() : entry;
      if (target) files.add(target);
    }
  }
  return [...files].sort();
}

function main() {
  const manifest = parseFeatureMap();
  const upstreamTag = manifest.upstreamTag;
  if (!upstreamTag || typeof upstreamTag !== "string") {
    throw new Error("upstreamTag is required in fork-feature-map manifest");
  }

  // Verify upstreamTag exists in git
  try {
    git(["rev-parse", "--verify", `${upstreamTag}^{commit}`]);
  } catch {
    throw new Error(
      `Upstream tag '${upstreamTag}' not found in local git history. Fetch tags (e.g. git fetch --tags) or update upstreamTag in docs/fork-feature-map.md.`,
    );
  }

  const features = manifest.features;
  if (!Array.isArray(features) || features.length === 0) {
    throw new Error("features array must be non-empty");
  }

  const errors = [];
  const seenIds = new Set();
  const compiled = [];

  for (const feat of features) {
    for (const field of ["id", "title", "purpose", "conflictPolicy", "verify"]) {
      if (!String(feat[field] ?? "").trim()) {
        errors.push(`Feature '${feat.id || "<unnamed>"}' is missing required field '${field}'`);
      }
    }
    if (seenIds.has(feat.id)) {
      errors.push(`Duplicate feature id: '${feat.id}'`);
    }
    seenIds.add(feat.id);

    if (!Array.isArray(feat.patterns) || feat.patterns.length === 0) {
      errors.push(`Feature '${feat.id}' must declare at least one file pattern`);
      continue;
    }

    for (const pat of feat.patterns) {
      compiled.push({
        featureId: feat.id,
        pattern: pat,
        regex: globToRegex(pat),
        matchedCount: 0,
      });
    }
  }

  const changedFiles = collectChangedFiles(upstreamTag);
  const unmapped = [];

  for (const file of changedFiles) {
    let matched = false;
    for (const entry of compiled) {
      if (entry.regex.test(file)) {
        entry.matchedCount += 1;
        matched = true;
      }
    }
    if (!matched) {
      unmapped.push(file);
    }
  }

  const stalePatterns = compiled.filter((entry) => entry.matchedCount === 0);

  if (unmapped.length > 0) {
    errors.push(
      `Unmapped fork-changed file(s) relative to ${upstreamTag} (${unmapped.length}):\n` +
        unmapped.map((f) => `    - ${f}`).join("\n"),
    );
  }

  if (stalePatterns.length > 0) {
    errors.push(
      `Stale pattern(s) in docs/fork-feature-map.md matching 0 files in ${upstreamTag}..HEAD (${stalePatterns.length}):\n` +
        stalePatterns.map((e) => `    - [${e.featureId}] ${e.pattern}`).join("\n"),
    );
  }

  if (errors.length > 0) {
    console.error("FORK FEATURE MAP CHECK FAILED:\n");
    for (const err of errors) {
      console.error(`  * ${err}\n`);
    }
    console.error("Update docs/fork-feature-map.md so every fork delta stays documented and in sync.");
    process.exit(1);
  }

  console.log(
    `OK: ${changedFiles.length} fork-changed file(s) relative to ${upstreamTag} are covered by ${features.length} feature(s) in docs/fork-feature-map.md.`,
  );
}

main();
