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

/** Upstream sync merges with GITHUB_TOKEN, which starts no push workflows, so it dispatches both builds. */
const SYNC_UPSTREAM_WORKFLOW = ".github/workflows/sync-upstream.yml";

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

/** The `paths` list under `on.push`, so trigger drift between the release workflows fails CI. */
const pushPathsOf = (workflow: string): readonly string[] => {
  const onBlock = /^on:\n([\s\S]*?)(?=^\S)/m.exec(workflow)?.[1] ?? "";
  const pathsBlock = /^    paths:\n((?:      - ".*"\n)+)/m.exec(onBlock)?.[1] ?? "";
  return [...pathsBlock.matchAll(/^      - "(.*)"$/gm)].map((match) => match[1] ?? "");
};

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

  it("publishes both platform archives for every custom release commit", async () => {
    const [desktop, linux, sync] = await readRepoFiles([
      ...RELEASE_WORKFLOWS,
      SYNC_UPSTREAM_WORKFLOW,
    ]);
    if (desktop === undefined || linux === undefined || sync === undefined) {
      throw new Error("missing custom release workflow files");
    }
    const desktopPaths = pushPathsOf(desktop[1]);
    expect(desktopPaths.length).toBeGreaterThan(0);
    expect([...pushPathsOf(linux[1])].sort()).toEqual([...desktopPaths].sort());
    // A release missing one platform's archive breaks that platform's update (the pinned
    // runtime rejects the checksum lookup), so each workflow asks for the other platform's
    // build when its archive is absent.
    expect(desktop[1]).toContain("gh workflow run build-custom-linux-cli.yml");
    expect(linux[1]).toContain("gh workflow run build-custom-desktop.yml");
    expect(desktop[1]).toMatch(/^\s+actions: write$/m);
    expect(linux[1]).toMatch(/^\s+actions: write$/m);
    // Upstream sync merges with GITHUB_TOKEN, which starts no push workflows; it dispatches both.
    expect(sync[1]).toContain("gh workflow run build-custom-desktop.yml");
    expect(sync[1]).toContain("gh workflow run build-custom-linux-cli.yml");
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
