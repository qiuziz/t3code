// oxlint-disable effecttsgo/node-builtin-import -- Reads the fork's release-source files straight from the repository so a silent fallback to upstream fails CI.
import * as NodeFSP from "node:fs/promises";
import * as NodePath from "node:path";
import { describe, expect, it } from "vite-plus/test";

const repoRoot = NodePath.resolve(import.meta.dirname, "..");

const FORK_RELEASE_REPOSITORY = "qiuziz/t3code";
const UPSTREAM_RELEASE_REPOSITORY = "pingdotgg/t3code";

/** Files that decide where a release is discovered or downloaded from. */
const FORK_RELEASE_SOURCE_FILES = [
  "packages/shared/src/cliRelease.ts",
  "apps/web/src/components/desktopUpdate.logic.ts",
  "apps/web/vite.config.ts",
  "apps/desktop/src/app/DesktopStartupRecovery.ts",
  "scripts/install.sh",
  "scripts/npm-launcher/t3.mjs",
  "scripts/build-desktop-artifact.ts",
] as const;

/** The server resolves release versions from the fork's GitHub releases, not the npm registry. */
const SERVER_RELEASE_SOURCE_FILE = "apps/server/src/cloud/npmRelease.ts";

/** Both custom release workflows must align the packaged versions and publish the metadata asset. */
const RELEASE_WORKFLOWS = [
  ".github/workflows/build-custom-desktop.yml",
  ".github/workflows/build-custom-linux-cli.yml",
] as const;

/**
 * install.ps1 stays on upstream on purpose: the fork publishes no Windows CLI
 * archive, so pointing it at the fork would 404 instead of downloading.
 */
const UPSTREAM_RELEASE_SOURCE_FILES = ["scripts/install.ps1"] as const;

const readRepoFiles = async (relativePaths: readonly string[]) =>
  await Promise.all(
    relativePaths.map(
      async (relativePath) =>
        [
          relativePath,
          await NodeFSP.readFile(NodePath.join(repoRoot, relativePath), "utf8"),
        ] as const,
    ),
  );

describe("fork release source", () => {
  it("points every download and discovery source at the fork", async () => {
    const files = await readRepoFiles(FORK_RELEASE_SOURCE_FILES);
    const missingFork = files.filter(([, content]) => !content.includes(FORK_RELEASE_REPOSITORY));
    expect(missingFork.map(([relativePath]) => relativePath)).toEqual([]);
    const pointingUpstream = files.filter(([, content]) =>
      content.includes(UPSTREAM_RELEASE_REPOSITORY),
    );
    expect(pointingUpstream.map(([relativePath]) => relativePath)).toEqual([]);
  });

  it("resolves server releases from the fork instead of the npm registry", async () => {
    const [serverSource] = await readRepoFiles([SERVER_RELEASE_SOURCE_FILE]);
    if (serverSource === undefined) {
      throw new Error(`missing server release source file: ${SERVER_RELEASE_SOURCE_FILE}`);
    }
    const [, content] = serverSource;
    expect(content.includes(UPSTREAM_RELEASE_REPOSITORY)).toBe(false);
    expect(content.includes("registry.npmjs.org")).toBe(false);
    expect(content.includes("cliReleaseMetadataAssetUrl")).toBe(true);
  });

  it("keeps the release workflows aligned and publishing the metadata asset", async () => {
    const files = await readRepoFiles(RELEASE_WORKFLOWS);
    const missingAlignment = files
      .filter(([, content]) => !content.includes("update-release-package-versions.ts"))
      .map(([relativePath]) => relativePath);
    expect(missingAlignment).toEqual([]);
    const missingMetadata = files
      .filter(([, content]) => !content.includes("t3-release-metadata.json"))
      .map(([relativePath]) => relativePath);
    expect(missingMetadata).toEqual([]);
  });

  it("keeps the Windows installer on upstream while the fork ships no Windows archive", async () => {
    const files = await readRepoFiles(UPSTREAM_RELEASE_SOURCE_FILES);
    const pointingUpstream = files.filter(([, content]) =>
      content.includes(UPSTREAM_RELEASE_REPOSITORY),
    );
    expect(pointingUpstream.map(([relativePath]) => relativePath)).toEqual([
      ...UPSTREAM_RELEASE_SOURCE_FILES,
    ]);
  });
});
