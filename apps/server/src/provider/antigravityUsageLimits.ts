import type {
  AntigravitySettings,
  ServerProviderUsageLimits,
  ServerProviderUsageWindow,
} from "@t3tools/contracts";
import { collectUint8StreamText } from "@t3tools/provider-core/server/collectStreamText";
import {
  makeUnavailableUsageLimits,
  makeUsageLimits,
} from "@t3tools/provider-core/server/usageLimits";
import { compareSemverVersions, parseSemver } from "@t3tools/shared/semver";
import * as HostProcess from "@t3tools/shared/HostProcess";
import * as Clock from "effect/Clock";
import * as DateTime from "effect/DateTime";
import * as Effect from "effect/Effect";
import * as FileSystem from "effect/FileSystem";
import * as Option from "effect/Option";
import * as Path from "effect/Path";
import * as Schema from "effect/Schema";
import * as Semaphore from "effect/Semaphore";
import * as Stream from "effect/Stream";
import * as ChildProcess from "effect/process/ChildProcess";
import * as ChildProcessSpawner from "effect/process/ChildProcessSpawner";

import type {
  AntigravityExecutable,
  AntigravityInstallationError,
} from "./AntigravityInstallation.ts";
import { antigravityTokenEmail, parseAntigravityAuthEmail } from "./antigravityAccountIdentity.ts";

// Before agy 1.1.11, `/usage` in print mode ran as a billed model turn.
const MIN_USAGE_CLI_VERSION = "1.1.11";
const VERSION_TIMEOUT = "5 seconds";
// The probe waits for agy to finish (official print default 0 = until complete); agy bounds its
// own interactive sign-in at ~60s, so this outer guard only stops a wedged process.
const USAGE_PROBE_TIMEOUT = "10 minutes";
const USAGE_PRINT_TIMEOUT = "0s";
const MAX_OUTPUT_BYTES = 512 * 1024;
const CACHE_TTL_MS = 60_000;
// Each probe run refreshes the profile's OAuth token, so a settled turn cannot relaunch the CLI
// every minute without racing the session's own refresh.
const MIN_CLI_INTERVAL_MS = 10 * 60_000;
// Back off after a failed run instead of relaunching the CLI on every health check.
const FAIL_COOLDOWN_MS = 5 * 60_000;
const PROFILE_TOKEN_SEGMENTS = ["antigravity-acp", "antigravity-oauth-token"] as const;
// Epoch-zero (`1970-01-01T00:00:00Z`) and pre-2000 values are sentinel timestamps for full pools.
const MIN_VALID_RESET_MS = Date.UTC(2000, 0, 1);

const SUMMARY_WINDOW_MINS = new Map<string, number>([
  ["5h", 5 * 60],
  ["weekly", 7 * 24 * 60],
]);

const USAGE_PROBE_UNAVAILABLE_MESSAGE = "Could not read Antigravity limits.";

const INTERACTIVE_SIGN_IN_MARKERS = [
  "Authentication required. Please visit the URL",
  "Print mode: triggering interactive OAuth",
  "consumerOAuth: starting OAuth flow",
  "Starting OAuth authentication flow",
] as const;

const TRANSIENT_AUTH_LOG_MARKERS = [
  "keyringAuth: timed out after",
  "token validation failed due to network error",
  "Print mode: auth cancelled or interrupted",
] as const;

const SIGNED_OUT_PHRASES = [
  "not logged into antigravity",
  "not logged in",
  "not signed in",
  "not authenticated",
  "not-authenticated",
  "unauthenticated",
  "run agy login",
  "please sign in",
  "please log in",
  "sign in to antigravity",
  "no credentials",
  "authentication required",
] as const;

const REMOVED_ENV_KEYS = new Set([
  "GEMINI_API_KEY",
  "GOOGLE_API_KEY",
  "GOOGLE_APPLICATION_CREDENTIALS",
  "GOOGLE_CLOUD_PROJECT",
  "GOOGLE_CLOUD_LOCATION",
  "GOOGLE_CLOUD_QUOTA_PROJECT",
  "GOOGLE_GENAI_USE_VERTEXAI",
  "GCLOUD_PROJECT",
  "CLOUDSDK_CORE_PROJECT",
  "GEMINI_HOME",
  "BROWSER",
  "ELECTRON_RUN_AS_NODE",
  "CHROME_CRASHPAD_PIPE_NAME",
  "SSH_CONNECTION",
  "SSH_CLIENT",
  "SSH_TTY",
  "SSH_AUTH_SOCK",
]);

const CliBucket = Schema.Struct({
  id: Schema.optional(Schema.String),
  name: Schema.optional(Schema.String),
  description: Schema.optional(Schema.String),
  window: Schema.optional(Schema.String),
  remaining_fraction: Schema.optional(Schema.Number),
  reset_time: Schema.optional(Schema.String),
  disabled: Schema.optional(Schema.Boolean),
});

const CliGroup = Schema.Struct({
  name: Schema.optional(Schema.String),
  buckets: Schema.optional(Schema.Array(CliBucket)),
});

const CliUsageEnvelope = Schema.Struct({
  status: Schema.Literal("SUCCESS"),
  command: Schema.Struct({
    name: Schema.Literal("usage"),
    data: Schema.Struct({
      groups: Schema.Array(CliGroup),
    }),
  }),
});

const CliModelTurnEnvelope = Schema.Struct({
  num_turns: Schema.optional(Schema.Number),
  conversation_id: Schema.optional(Schema.String),
});

const StructuredAgyError = Schema.Struct({
  status: Schema.optional(Schema.String),
  error_code: Schema.optional(Schema.Number),
});

const decodeJsonObject = Schema.decodeUnknownOption(
  Schema.fromJsonString(Schema.Record(Schema.String, Schema.Unknown)),
);
const decodeCliUsageEnvelope = Schema.decodeUnknownOption(CliUsageEnvelope);
const decodeCliModelTurnEnvelope = Schema.decodeUnknownOption(CliModelTurnEnvelope);
const decodeStructuredAgyError = Schema.decodeUnknownOption(
  Schema.fromJsonString(StructuredAgyError),
);

function parsedJsonLines(stdout: string): ReadonlyArray<Record<string, unknown>> {
  const objects: Array<Record<string, unknown>> = [];
  for (const line of stdout.split(/\r?\n/u)) {
    const trimmed = line.trim();
    if (!trimmed.startsWith("{")) continue;
    const parsed = decodeJsonObject(trimmed);
    if (Option.isSome(parsed)) objects.push(parsed.value);
  }
  return objects;
}

function normalizeResetTime(
  bucket: typeof CliBucket.Type,
  windowDurationMins: number | undefined,
  requestedAt: number,
): string | undefined {
  const raw = bucket.reset_time?.trim();
  if (!raw) return undefined;
  const parsed = Date.parse(raw);
  if (!Number.isFinite(parsed) || parsed < MIN_VALID_RESET_MS) return undefined;
  // Untouched summary buckets can report a rolling full-window reset.
  const untouched =
    bucket.remaining_fraction === 1 &&
    bucket.description === undefined &&
    windowDurationMins !== undefined &&
    Math.abs(parsed - requestedAt - windowDurationMins * 60_000) <= 60_000;
  return untouched ? undefined : DateTime.formatIso(DateTime.makeUnsafe(parsed));
}

function quotaWindow(
  id: string,
  label: string,
  bucket: typeof CliBucket.Type,
  kind: ServerProviderUsageWindow["kind"],
  windowDurationMins: number | undefined,
  requestedAt: number,
): ServerProviderUsageWindow | undefined {
  if (bucket.remaining_fraction === undefined || !Number.isFinite(bucket.remaining_fraction)) {
    return undefined;
  }
  const resetsAt = normalizeResetTime(bucket, windowDurationMins, requestedAt);
  return {
    id,
    label,
    kind,
    usedPercent: (1 - Math.max(0, Math.min(1, bucket.remaining_fraction))) * 100,
    ...(resetsAt ? { resetsAt } : {}),
    ...(windowDurationMins === undefined ? {} : { windowDurationMins }),
  };
}

/**
 * Parses `agy -p /usage --output-format json` stdout into Antigravity usage windows.
 * Returns `undefined` when stdout does not contain a valid `usage` SUCCESS envelope.
 */
export function antigravityCliUsageWindows(
  stdout: string,
  requestedAt: number,
): ReadonlyArray<ServerProviderUsageWindow> | undefined {
  for (const candidate of parsedJsonLines(stdout)) {
    const decoded = decodeCliUsageEnvelope(candidate);
    if (Option.isNone(decoded)) continue;
    const windows = new Map<string, ServerProviderUsageWindow>();
    for (const group of decoded.value.command.data.groups) {
      for (const bucket of group.buckets ?? []) {
        if (bucket.disabled) continue;
        const id = bucket.id?.trim();
        if (!id) continue;
        // Argon and Carbon are metered separately from the default Gemini buckets.
        const family = id.startsWith("gemini-argon-")
          ? group.name?.trim() || "Gemini Argon"
          : id.startsWith("gemini-carbon-")
            ? group.name?.trim() || "Gemini Carbon"
            : id.startsWith("gemini-")
              ? "Gemini"
              : id.startsWith("3p-")
                ? "Claude & GPT (shared)"
                : group.name?.trim() || id;
        const weekly = bucket.window === "weekly";
        const session = bucket.window === "5h";
        const windowDurationMins = SUMMARY_WINDOW_MINS.get(bucket.window ?? "");
        const window = quotaWindow(
          id,
          `${family} · ${weekly ? "Weekly" : session ? "5-hour" : bucket.name?.trim() || "Quota"}`,
          bucket,
          weekly ? "weekly" : session ? "session" : "other",
          windowDurationMins,
          requestedAt,
        );
        if (window) windows.set(window.id, window);
      }
    }
    return [...windows.values()];
  }
  return undefined;
}

/**
 * Unknown slash commands in print mode can fall back to billed model turns.
 * Any non-zero turn count or conversation ID must latch polling off for that binary.
 */
export function antigravityOutputShowsModelTurn(stdout: string): boolean {
  for (const candidate of parsedJsonLines(stdout)) {
    const decoded = decodeCliModelTurnEnvelope(candidate);
    if (Option.isNone(decoded)) continue;
    const { num_turns, conversation_id } = decoded.value;
    if (typeof num_turns === "number" && num_turns > 0) return true;
    if (typeof conversation_id === "string" && conversation_id.trim().length > 0) return true;
  }
  return false;
}

function extractSemver(raw: string): string | undefined {
  const match = raw.match(/\bv?(\d+\.\d+\.\d+)\b/iu);
  const version = match?.[1];
  return version && parseSemver(version) !== null ? version : undefined;
}

function classifyCliVersion(raw: string): "supported" | "unsupported" | "unknown" {
  const version = extractSemver(raw);
  if (version === undefined) return "unknown";
  return compareSemverVersions(version, MIN_USAGE_CLI_VERSION) >= 0 ? "supported" : "unsupported";
}

function outputLooksSignedOut(output: string): boolean {
  if (!output) return false;
  const lowered = output.toLowerCase();
  if (SIGNED_OUT_PHRASES.some((phrase) => lowered.includes(phrase))) return true;
  for (const line of output.split(/\r?\n/u)) {
    const index = line.indexOf("AGY_ERROR:");
    if (index === -1) continue;
    const parsed = decodeStructuredAgyError(line.slice(index + "AGY_ERROR:".length).trim());
    if (Option.isNone(parsed)) continue;
    if (
      parsed.value.status?.toUpperCase() === "UNAUTHENTICATED" ||
      parsed.value.error_code === 401
    ) {
      return true;
    }
  }
  return false;
}

// agy opens the OAuth page by running `open` / `xdg-open` from PATH (verified against 1.5.18:
// a stub earlier in PATH receives the accounts.google.com URL; $BROWSER is ignored). Usage probes
// therefore get a private PATH prefix whose opener binaries are no-ops, so a failed silent sign-in
// can never surface a browser tab.
const USAGE_PROBE_OPENER_SHIM_DIR = "t3-usage-opener-shim";
// POSIX only: on Windows agy shells out to rundll32, which cannot be shadowed by a batch file.
const USAGE_PROBE_OPENER_NAMES = [
  "open",
  "xdg-open",
  "sensible-browser",
  "x-www-browser",
  "www-browser",
] as const;
const USAGE_PROBE_OPENER_SHIM_SOURCE = "#!/bin/sh\nexit 0\n";

/**
 * Creates the no-op opener shims used as the probe's PATH prefix and returns the directory.
 * Takes the already-captured services so the probe can run outside the layer it was built in.
 */
function ensureUsageProbeOpenerShims(input: {
  readonly fileSystem: FileSystem.FileSystem;
  readonly path: Path.Path;
  readonly shimDirectory: string;
}): Effect.Effect<string> {
  const { fileSystem, path, shimDirectory } = input;
  return Effect.gen(function* () {
    yield* fileSystem.makeDirectory(shimDirectory, { recursive: true }).pipe(Effect.ignore);
    for (const name of USAGE_PROBE_OPENER_NAMES) {
      const shimPath = path.join(shimDirectory, name);
      const existing = yield* fileSystem
        .readFileString(shimPath)
        .pipe(Effect.orElseSucceed(() => undefined));
      if (existing !== USAGE_PROBE_OPENER_SHIM_SOURCE) {
        yield* fileSystem.writeFileString(shimPath, USAGE_PROBE_OPENER_SHIM_SOURCE, {
          mode: 0o755,
        });
      }
      yield* fileSystem.chmod(shimPath, 0o755).pipe(Effect.ignore);
    }
    return shimDirectory;
  }).pipe(Effect.orElseSucceed(() => shimDirectory));
}

function buildUsageCliEnv(
  baseEnv: NodeJS.ProcessEnv,
  options: {
    readonly authMethod: AntigravitySettings["authMethod"];
    readonly geminiHome: string;
    readonly openerShimDirectory: string;
    readonly platform: NodeJS.Platform;
    readonly gcpProject?: string;
    readonly gcpLocation?: string;
  },
): Record<string, string> {
  const env: Record<string, string> = {};
  for (const [key, value] of Object.entries(baseEnv)) {
    if (value === undefined) continue;
    const upper = key.toUpperCase();
    if (
      REMOVED_ENV_KEYS.has(upper) ||
      upper.startsWith("ANTIGRAVITY_") ||
      upper.startsWith("AGY_")
    ) {
      continue;
    }
    env[key] = value;
  }
  env.GEMINI_HOME = options.geminiHome;
  if (options.authMethod === "oauth-business") {
    if (options.gcpProject !== undefined) env.GOOGLE_CLOUD_PROJECT = options.gcpProject;
    if (options.gcpLocation !== undefined) env.GOOGLE_CLOUD_LOCATION = options.gcpLocation;
  }
  // agy requires "true" (not "1") to suppress background self-updates during probes.
  env.AGY_CLI_DISABLE_AUTO_UPDATE = "true";
  // agy launches the OAuth page through `open`/`xdg-open` on PATH, so the shim directory goes
  // first; BROWSER covers builds that honour it instead.
  const windows = options.platform === "win32";
  env.BROWSER = windows ? "cmd.exe /c exit 0" : "/usr/bin/true";
  if (!windows) {
    env.PATH = `${options.openerShimDirectory}:${env.PATH ?? ""}`;
  }
  return env;
}

function cliLogShowsInteractiveOAuth(log: string): boolean {
  return INTERACTIVE_SIGN_IN_MARKERS.some((marker) => log.includes(marker));
}

function cliLogShowsTransientAuthFailure(log: string): boolean {
  return TRANSIENT_AUTH_LOG_MARKERS.some((marker) => log.includes(marker));
}

function stderrShowsInteractiveSignIn(stderr: string): boolean {
  return INTERACTIVE_SIGN_IN_MARKERS.some((marker) => stderr.includes(marker));
}

export const makeAntigravityUsageProbe = Effect.fn("makeAntigravityUsageProbe")(function* (input: {
  readonly authMethod: AntigravitySettings["authMethod"];
  readonly baseEnv: NodeJS.ProcessEnv;
  readonly profileDirectory?: string;
  readonly gcpProject?: string;
  readonly gcpLocation?: string;
  readonly resolveExecutable: Effect.Effect<AntigravityExecutable, AntigravityInstallationError>;
}) {
  const fileSystem = yield* FileSystem.FileSystem;
  const path = yield* Path.Path;
  const spawner = yield* ChildProcessSpawner.ChildProcessSpawner;
  let generation = 0;
  let cached: { readonly limits: ServerProviderUsageLimits; readonly cachedAt: number } | undefined;
  let lastAttemptAtMs = 0;
  let lastCliRunAtMs = 0;
  let verifiedVersion: { readonly path: string; readonly supported: boolean } | undefined;
  let latchedModelTurnPath: string | undefined;
  let signedOutHoldPath: string | undefined;
  const probeGate = yield* Semaphore.make(1);

  const checkVersion = Effect.fn("antigravityUsageLimits.checkVersion")(function* (
    executable: AntigravityExecutable,
    env: Record<string, string>,
  ): Effect.fn.Return<"supported" | "unsupported" | "failed"> {
    if (executable.version !== null) {
      const classified = classifyCliVersion(executable.version);
      return classified === "supported" ? "supported" : "unsupported";
    }
    if (verifiedVersion?.path === executable.executablePath) {
      return verifiedVersion.supported ? "supported" : "unsupported";
    }
    const versionProbe = yield* Effect.scoped(
      Effect.gen(function* () {
        const child = yield* spawner.spawn(
          ChildProcess.make(executable.executablePath, ["--version"], {
            env,
            extendEnv: false,
            shell: false,
            stdin: "ignore",
          }),
        );
        const [stdout, stderr, exitCode] = yield* Effect.all(
          [
            collectUint8StreamText({ stream: child.stdout, maxBytes: 4_096 }),
            collectUint8StreamText({ stream: child.stderr, maxBytes: 4_096 }),
            child.exitCode,
          ],
          { concurrency: "unbounded" },
        );
        return { exitCode: Number(exitCode), output: `${stdout.text}\n${stderr.text}` };
      }),
    ).pipe(Effect.timeout(VERSION_TIMEOUT), Effect.option);
    if (Option.isNone(versionProbe) || versionProbe.value.exitCode !== 0) {
      return "failed";
    }
    const classified = classifyCliVersion(versionProbe.value.output);
    if (classified === "unknown") {
      return "failed";
    }
    verifiedVersion = { path: executable.executablePath, supported: classified === "supported" };
    return classified;
  });

  const read = Effect.fn("antigravityUsageLimits.read")(function* () {
    const readGeneration = generation;
    const checkedAt = DateTime.formatIso(yield* DateTime.now);
    const requestedAt = yield* Clock.currentTimeMillis;

    if (input.authMethod !== "oauth-personal" && input.authMethod !== "oauth-business") {
      return makeUnavailableUsageLimits({ checkedAt, reason: "unsupported" });
    }

    // Fresh cache: a settled turn or a health check should not respawn the CLI.
    if (cached !== undefined && requestedAt - cached.cachedAt < CACHE_TTL_MS) {
      return cached.limits;
    }

    // A recent failed attempt backs off instead of relaunching the CLI on every health check.
    if (lastAttemptAtMs > 0 && requestedAt - lastAttemptAtMs < FAIL_COOLDOWN_MS) {
      return (
        cached?.limits ??
        makeUnavailableUsageLimits({
          checkedAt,
          reason: "probeFailed",
          message: USAGE_PROBE_UNAVAILABLE_MESSAGE,
        })
      );
    }

    // One CLI run per interval: each run refreshes the profile's OAuth token, so polling faster
    // would race the session's own refresh.
    if (
      cached !== undefined &&
      lastCliRunAtMs > 0 &&
      requestedAt - lastCliRunAtMs < MIN_CLI_INTERVAL_MS
    ) {
      return cached.limits;
    }

    const executableOption = yield* input.resolveExecutable.pipe(Effect.option);
    if (Option.isNone(executableOption)) {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "probeFailed",
        message: "Antigravity CLI is not available to read usage limits.",
      });
    }
    const executable = executableOption.value;

    if (latchedModelTurnPath === executable.executablePath) {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "unsupported",
        message: "Antigravity CLI did not handle /usage as a quota command.",
      });
    }

    if (signedOutHoldPath === executable.executablePath) {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "probeFailed",
        message: USAGE_PROBE_UNAVAILABLE_MESSAGE,
      });
    }

    if (input.profileDirectory === undefined) {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "probeFailed",
        message: "Antigravity provider profile is not available to read usage limits.",
      });
    }

    const geminiHome = path.resolve(input.profileDirectory);
    const profileTokenPath = path.join(geminiHome, ...PROFILE_TOKEN_SEGMENTS);
    const acpDirectory = path.join(geminiHome, "antigravity-acp");
    const profileTokenBeforeProbe = yield* fileSystem
      .readFileString(profileTokenPath)
      .pipe(Effect.orElseSucceed(() => undefined));
    const profileEmail = antigravityTokenEmail(profileTokenBeforeProbe);

    const cliRun = yield* Effect.scoped(
      Effect.gen(function* () {
        yield* fileSystem.makeDirectory(acpDirectory, { recursive: true }).pipe(Effect.ignore);
        const openerShimDirectory = yield* ensureUsageProbeOpenerShims({
          fileSystem,
          path,
          shimDirectory: path.join(geminiHome, "antigravity-acp", USAGE_PROBE_OPENER_SHIM_DIR),
        });
        const platform = yield* HostProcess.Platform;
        const env = buildUsageCliEnv(input.baseEnv, {
          authMethod: input.authMethod,
          geminiHome,
          openerShimDirectory,
          platform,
          ...(input.authMethod === "oauth-business" && input.gcpProject !== undefined
            ? { gcpProject: input.gcpProject }
            : {}),
          ...(input.authMethod === "oauth-business" && input.gcpLocation !== undefined
            ? { gcpLocation: input.gcpLocation }
            : {}),
        });

        const versionStatus = yield* checkVersion(executable, env);
        if (versionStatus !== "supported") {
          return { kind: "blocked" as const, versionStatus };
        }

        const cliLogPath = path.join(acpDirectory, "t3-usage-cli.log");
        // agy truncates its own log on start, but the watcher may read it in between; removing it
        // first guarantees a previous run's OAuth lines cannot trigger a false kill.
        yield* fileSystem.remove(cliLogPath).pipe(Effect.ignore);
        lastCliRunAtMs = yield* Clock.currentTimeMillis;
        const child = yield* spawner.spawn(
          ChildProcess.make(
            executable.executablePath,
            [
              "-p",
              "/usage",
              "--output-format",
              "json",
              "--print-timeout",
              USAGE_PRINT_TIMEOUT,
              "--log-file",
              cliLogPath,
              ...(input.authMethod === "oauth-business" && input.gcpProject !== undefined
                ? ["--project", input.gcpProject]
                : []),
            ],
            {
              cwd: geminiHome,
              env,
              extendEnv: false,
              shell: false,
              stdin: "ignore",
            },
          ),
        );
        let interactiveSignIn = false;
        let stderrBytes = 0;
        const stderrChunks: string[] = [];
        const decoder = new TextDecoder();
        const watchCliLogForOAuth = Effect.gen(function* () {
          for (let attempt = 0; attempt < 480; attempt++) {
            if (interactiveSignIn) return;
            const running = yield* child.isRunning;
            if (!running) return;
            const log = yield* fileSystem
              .readFileString(cliLogPath)
              .pipe(Effect.orElseSucceed(() => ""));
            if (cliLogShowsInteractiveOAuth(log)) {
              interactiveSignIn = true;
              yield* child.kill({ forceKillAfter: "1 second" }).pipe(Effect.ignore);
              return;
            }
            yield* Effect.sleep("250 millis");
          }
        });
        const collectStderr = child.stderr.pipe(
          Stream.runForEach((chunk) =>
            Effect.gen(function* () {
              if (stderrBytes < MAX_OUTPUT_BYTES) {
                const slice =
                  chunk.byteLength > MAX_OUTPUT_BYTES - stderrBytes
                    ? chunk.subarray(0, MAX_OUTPUT_BYTES - stderrBytes)
                    : chunk;
                stderrBytes += slice.byteLength;
                stderrChunks.push(decoder.decode(slice, { stream: true }));
              }
              if (!interactiveSignIn && stderrShowsInteractiveSignIn(stderrChunks.join(""))) {
                interactiveSignIn = true;
                yield* child.kill({ forceKillAfter: "1 second" }).pipe(Effect.ignore);
              }
            }),
          ),
        );
        const [stdout] = yield* Effect.all(
          [
            collectUint8StreamText({ stream: child.stdout, maxBytes: MAX_OUTPUT_BYTES }),
            collectStderr,
            watchCliLogForOAuth,
            child.exitCode.pipe(Effect.ignore),
          ],
          { concurrency: "unbounded" },
        );
        stderrChunks.push(decoder.decode());
        const cliLog = yield* fileSystem
          .readFileString(cliLogPath)
          .pipe(Effect.orElseSucceed(() => ""));
        return {
          kind: "run" as const,
          cliLog,
          outcome: {
            stdout: stdout.text,
            stderr: stderrChunks.join(""),
            interactiveSignIn,
          },
        };
      }),
    ).pipe(
      Effect.tapError(() =>
        Effect.gen(function* () {
          if (readGeneration === generation) {
            lastAttemptAtMs = yield* Clock.currentTimeMillis;
          }
        }),
      ),
    );

    if (cliRun.kind === "blocked") {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: cliRun.versionStatus === "unsupported" ? "unsupported" : "probeFailed",
        message:
          cliRun.versionStatus === "unsupported"
            ? `Antigravity CLI ${MIN_USAGE_CLI_VERSION} or newer is required to read usage limits.`
            : "Could not verify the Antigravity CLI version. Refresh provider status to retry.",
      });
    }

    const authenticatedEmail = parseAntigravityAuthEmail(cliRun.cliLog);
    if (
      profileEmail !== undefined &&
      authenticatedEmail !== undefined &&
      authenticatedEmail.trim().toLowerCase() !== profileEmail.trim().toLowerCase()
    ) {
      if (readGeneration === generation) {
        lastAttemptAtMs = yield* Clock.currentTimeMillis;
      }
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "probeFailed",
        message:
          "Antigravity signed in with a different Google account than this provider's saved sign-in. Sign in again in this provider to keep its threads and quota on one account.",
      });
    }

    const outcome = cliRun.outcome;
    const interactiveQuotaAuth =
      outcome.interactiveSignIn ||
      cliLogShowsInteractiveOAuth(cliRun.cliLog) ||
      stderrShowsInteractiveSignIn(outcome.stderr);
    const transientQuotaAuth =
      cliLogShowsTransientAuthFailure(cliRun.cliLog) ||
      cliRun.cliLog.includes("Print mode: silent auth failed");
    const signedOutReported =
      outputLooksSignedOut(outcome.stderr) || outputLooksSignedOut(outcome.stdout);

    if (antigravityOutputShowsModelTurn(outcome.stdout)) {
      if (readGeneration === generation) latchedModelTurnPath = executable.executablePath;
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "unsupported",
        message: "Antigravity CLI did not handle /usage as a quota command.",
      });
    }

    const windows = antigravityCliUsageWindows(outcome.stdout, requestedAt);
    if (!windows || windows.length === 0) {
      // No usable quota in stdout. Classify the failure so the panel stays silent and the
      // probe does not keep re-running an interactive sign-in.
      if (readGeneration === generation) {
        lastAttemptAtMs = yield* Clock.currentTimeMillis;
      }
      if (
        readGeneration === generation &&
        !transientQuotaAuth &&
        (interactiveQuotaAuth || signedOutReported)
      ) {
        // agy asked for an interactive sign-in (or reported a signed-out state): hold the
        // probe until an explicit refresh instead of spawning it again on every check.
        signedOutHoldPath = executable.executablePath;
      }
      return (
        cached?.limits ??
        makeUnavailableUsageLimits({
          checkedAt,
          reason: "probeFailed",
          message: USAGE_PROBE_UNAVAILABLE_MESSAGE,
        })
      );
    }

    const limits = makeUsageLimits({ checkedAt, windows });
    if (readGeneration === generation) {
      cached = { limits, cachedAt: requestedAt };
      lastAttemptAtMs = 0;
      signedOutHoldPath = undefined;
    }
    return limits;
  });

  const probe: Effect.Effect<ServerProviderUsageLimits> = probeGate
    .withPermits(1)(read())
    .pipe(
      Effect.timeout(USAGE_PROBE_TIMEOUT),
      Effect.catch(() =>
        Effect.gen(function* () {
          if (cached !== undefined) return cached.limits;
          return makeUnavailableUsageLimits({
            checkedAt: DateTime.formatIso(yield* DateTime.now),
            reason: "probeFailed",
            message: USAGE_PROBE_UNAVAILABLE_MESSAGE,
          });
        }),
      ),
    );

  return {
    probe,
    // A manual refresh drops the TTL and the failure cooldown. The per-interval floor still applies
    // once a successful read is cached, so the session's own token refresh is never raced.
    invalidateCache: Effect.sync(() => {
      if (cached !== undefined) cached = { ...cached, cachedAt: 0 };
      lastAttemptAtMs = 0;
    }),
    // Explicit refreshes can follow a sign-in that happened outside T3. Kept apart from
    // invalidateCache so a turn-end refresh does not relaunch a held probe.
    clearSignInHold: Effect.sync(() => {
      signedOutHoldPath = undefined;
    }),
    clear: Effect.sync(() => {
      cached = undefined;
      lastAttemptAtMs = 0;
      lastCliRunAtMs = 0;
      signedOutHoldPath = undefined;
      generation++;
    }),
  };
});
