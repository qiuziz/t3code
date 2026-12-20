// Packaging signs the built app for the macOS build host.
const { spawnSync } = require("node:child_process");
const fs = require("node:fs");
const path = require("node:path");

// electron-builder's appId (scripts/build-desktop-artifact.ts).
const APP_ID = "com.qiuz.t3code";
// Sign with T3CODE_MAC_SIGN_IDENTITY when CI provides an Apple-issued certificate so macOS
// Keychain derives a stable teamid: partition across updates. Local or unconfigured builds fall
// back to ad-hoc with an identifier-only designated requirement (which preserves TCC and
// Squirrel updates, though Keychain partition_id still keys on CDHash for ad-hoc builds).
const DESIGNATED_REQUIREMENT = `designated => identifier "${APP_ID}"`;

const MACHO_MAGICS = new Set([
  0xfeedface, 0xcefaedfe, 0xfeedfacf, 0xcffaedfe, 0xcafebabe, 0xbebafeca,
]);

// A fixed mtime keeps an unchanged loose asset's ZIP entry byte-identical across builds, so the
// Mac updater can reuse it instead of downloading it again (mirrors scripts/macos-after-pack.ts).
const ASSET_MODIFIED_TIME = Date.UTC(2000, 0, 1, 12) / 1000;

const pinUnpackedAssetTimes = (context) => {
  const assets = path.join(
    context.appOutDir,
    `${context.packager.appInfo.productFilename}.app`,
    "Contents/Resources/app.asar.unpacked/apps/server/dist/client/assets",
  );
  let actual;
  try {
    actual = fs.realpathSync(assets);
  } catch {
    return;
  }
  const expected = path.join(
    fs.realpathSync(context.appOutDir),
    path.relative(context.appOutDir, assets),
  );
  // Never follow a staged link out of the build tree.
  if (actual !== expected) {
    throw new Error(`Unexpected symlink in unpacked client assets: ${assets}`);
  }
  for (const entry of fs.readdirSync(actual, { withFileTypes: true })) {
    if (entry.isFile()) {
      fs.utimesSync(path.join(actual, entry.name), ASSET_MODIFIED_TIME, ASSET_MODIFIED_TIME);
    }
  }
};

const isMachO = (filePath) => {
  try {
    const fd = fs.openSync(filePath, "r");
    const buf = Buffer.alloc(4);
    const bytesRead = fs.readSync(fd, buf, 0, 4, 0);
    fs.closeSync(fd);
    return bytesRead === 4 && MACHO_MAGICS.has(buf.readUInt32BE(0));
  } catch {
    return false;
  }
};

// Sign inner Mach-O binaries and nested bundles bottom-up instead of `codesign --deep`,
// which leaves nested frameworks/helpers failing Squirrel's strict nested validation.
const collectNestedTargets = (appPath) => {
  const bundles = [];
  const machos = [];

  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      if (entry.isSymbolicLink()) continue;
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) {
        walk(full);
        if (
          entry.name.endsWith(".framework") ||
          entry.name.endsWith(".app") ||
          entry.name.endsWith(".xpc")
        ) {
          if (full !== appPath) bundles.push(full);
        }
      } else if (entry.isFile() && isMachO(full)) {
        machos.push(full);
      }
    }
  };

  walk(path.join(appPath, "Contents"));

  const bundleMainExes = new Set();
  for (const bundlePath of [appPath, ...bundles]) {
    const macosDir = path.join(bundlePath, "Contents", "MacOS");
    if (!fs.existsSync(macosDir)) continue;
    for (const file of fs.readdirSync(macosDir)) {
      bundleMainExes.add(path.join(macosDir, file));
    }
  }

  const innerMachos = machos.filter((filePath) => !bundleMainExes.has(filePath));
  bundles.sort((a, b) => b.split(path.sep).length - a.split(path.sep).length);
  return { innerMachos, bundles };
};

const run = (args, failure) => {
  const result = spawnSync(args[0], args.slice(1), { stdio: "inherit" });
  if (result.status !== 0) throw new Error(failure);
};

module.exports = async (context) => {
  await pinUnpackedAssetTimes(context);
  await require("./prepare-server-compile-cache.cjs")(context);
  if (context.electronPlatformName !== "darwin") return;

  // Flip Electron fuses before signing and clear config.electronFuses so electron-builder's
  // post-afterPack fuse pass does not run `codesign --sign - --deep` over our signature.
  const packager = context.packager;
  if (packager?.config?.electronFuses != null) {
    const fuseConfig = await packager.generateFuseConfig({
      ...packager.config.electronFuses,
      resetAdHocDarwinSignature: false,
    });
    await packager.addElectronFuses(context, fuseConfig);
    packager.config.electronFuses = null;
  }

  const appPath = path.join(context.appOutDir, `${context.packager.appInfo.productFilename}.app`);
  const { innerMachos, bundles } = collectNestedTargets(appPath);

  const signIdentity = (process.env.T3CODE_MAC_SIGN_IDENTITY || "").trim();
  const signKeychain = (process.env.T3CODE_MAC_SIGN_KEYCHAIN || "").trim();
  const useAppleIdentity = signIdentity !== "";
  const identity = useAppleIdentity ? signIdentity : "-";
  const signArgs = [
    "--force",
    "--sign",
    identity,
    ...(useAppleIdentity && signKeychain ? ["--keychain", signKeychain] : []),
    ...(useAppleIdentity ? ["--timestamp=none"] : []),
  ];

  for (const machoPath of innerMachos) {
    run(["codesign", ...signArgs, machoPath], `Signing nested binary failed: ${machoPath}`);
  }
  for (const bundlePath of bundles) {
    run(["codesign", ...signArgs, bundlePath], `Signing nested bundle failed: ${bundlePath}`);
  }
  if (useAppleIdentity) {
    // Let codesign emit the standard Apple-anchored designated requirement (subject.OU) so
    // securityd keeps a stable teamid: partition in macOS Keychain across updates.
    run(
      ["codesign", ...signArgs, "--identifier", APP_ID, appPath],
      "Signing with Apple identity failed",
    );
    run(
      [
        "codesign",
        "--verify",
        "--deep",
        "--strict",
        "--verbose=2",
        "-R",
        `=anchor apple generic and identifier "${APP_ID}"`,
        appPath,
      ],
      "Signature verification failed",
    );
    run(["codesign", "-dv", "--verbose=2", appPath], "Reading signature metadata failed");
    run(["codesign", "-d", "-r-", appPath], "Reading designated requirement failed");
    console.log(
      `[sign] Signed ${appPath} with Apple identity ${identity} (${innerMachos.length} binaries, ${bundles.length} nested bundles)`,
    );
  } else {
    run(
      [
        "codesign",
        ...signArgs,
        "--identifier",
        APP_ID,
        "-r",
        `=${DESIGNATED_REQUIREMENT}`,
        appPath,
      ],
      "Signing with a stable designated requirement failed",
    );
    run(
      [
        "codesign",
        "--verify",
        "--deep",
        "--strict",
        "--verbose=2",
        // -R is the test requirement; --requirements only applies while signing.
        "-R",
        `=identifier "${APP_ID}"`,
        appPath,
      ],
      "Signature verification failed",
    );
    console.log(
      `[sign] Signed ${appPath} with ${DESIGNATED_REQUIREMENT} (${innerMachos.length} binaries, ${bundles.length} nested bundles)`,
    );
  }
};
