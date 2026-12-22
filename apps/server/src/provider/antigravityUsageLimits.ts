import {
  ProviderDriverKind,
  type AntigravitySettings,
  type ServerProviderUsageLimits,
  type ServerProviderUsageWindow,
} from "@t3tools/contracts";
import * as HostProcess from "@t3tools/shared/HostProcess";
import { compareSemverVersions } from "@t3tools/shared/semver";
import { resolveSpawnCommand } from "@t3tools/shared/shell";
import { sortUsageWindows } from "@t3tools/shared/usageLimits";
import * as Clock from "effect/Clock";
import * as Digest from "effect/crypto/Digest";
import * as DateTime from "effect/DateTime";
import * as Effect from "effect/Effect";
import * as Hex from "effect/encoding/Hex";
import * as FileSystem from "effect/FileSystem";
import * as Option from "effect/Option";
import * as Path from "effect/Path";
import * as Schema from "effect/Schema";
import type * as Scope from "effect/Scope";
import * as Semaphore from "effect/Semaphore";
import * as ChildProcess from "effect/process/ChildProcess";
import * as ChildProcessSpawner from "effect/process/ChildProcessSpawner";

import { collectUint8StreamText } from "@t3tools/provider-core/server/collectStreamText";
import {
  clampPercent,
  makeUnavailableUsageLimits,
} from "@t3tools/provider-core/server/usageLimits";

import {
  antigravityUsageEnvironment,
  resolveAntigravityCaBundle,
} from "./antigravityAuthSupport.ts";
import type { AntigravityInstallationError } from "./AntigravityInstallation.ts";

/** The first release with `agy usage`. */
const ANTIGRAVITY_USAGE_MIN_VERSION = "1.5.22";

const PROBE_TIMEOUT_MS = 60_000;
// A timeout interrupts the child with SIGTERM and waits for it to exit. A CLI blocked on a
// proxy connection can ignore that, so force a kill instead of holding the read open.
const PROBE_FORCE_KILL_AFTER = "1 second";

const UPDATE_MESSAGE = `Update Antigravity to ${ANTIGRAVITY_USAGE_MIN_VERSION} or newer to see limits.`;
const SIGN_IN_MESSAGE = "Sign in with Google to see Antigravity limits.";
const FAILED_MESSAGE = "Could not read Antigravity limits. Refresh provider status to retry.";

// A fresh read is reused so a turn-end refresh and a health check share one CLI run.
const CACHE_TTL_MS = 60_000;
// Each read launches agy, which refreshes the signed-in token, so a settled turn cannot relaunch
// the CLI every minute without racing the session's own refresh.
const MIN_CLI_INTERVAL_MS = 10 * 60_000;
// Back off after a failed read instead of relaunching the CLI on every health check.
const FAIL_COOLDOWN_MS = 5 * 60_000;

const UsageBucket = Schema.Struct({
  id: Schema.String,
  name: Schema.optional(Schema.String),
  window: Schema.optional(Schema.String),
  remaining_fraction: Schema.optional(Schema.Number),
  reset_time: Schema.optional(Schema.String),
});

const UsageOutput = Schema.Struct({
  status: Schema.String,
  command: Schema.Struct({
    name: Schema.Literal("usage"),
    data: Schema.Struct({
      groups: Schema.Array(
        Schema.Struct({
          name: Schema.optional(Schema.String),
          buckets: Schema.optional(Schema.Array(UsageBucket)),
        }),
      ),
    }),
  }),
});
const decodeUsageOutput = Schema.decodeUnknownOption(Schema.fromJsonString(UsageOutput));
const decodeTokenEmail = Schema.decodeUnknownOption(
  Schema.fromJsonString(Schema.Struct({ id_token_email: Schema.optional(Schema.String) })),
);

const WINDOWS: Record<
  string,
  { kind: ServerProviderUsageWindow["kind"]; label: string; mins: number }
> = {
  "5h": { kind: "session", label: "Session", mins: 5 * 60 },
  weekly: { kind: "weekly", label: "Weekly", mins: 7 * 24 * 60 },
};

/** Maps `agy usage --json` output; groups such as Gemini and Claude/GPT are metered apart. */
function antigravityUsageOutputToLimits(
  stdout: string,
  checkedAt: string,
): ServerProviderUsageLimits {
  const decoded = decodeUsageOutput(stdout.trim());
  if (Option.isNone(decoded) || decoded.value.status !== "SUCCESS") {
    return makeUnavailableUsageLimits({
      checkedAt,
      reason: "probeFailed",
      message: FAILED_MESSAGE,
    });
  }
  const windows: ServerProviderUsageWindow[] = [];
  for (const group of decoded.value.command.data.groups) {
    const name = group.name?.trim().replace(/^(gemini|claude and gpt)\s+models$/i, "$1");
    for (const bucket of group.buckets ?? []) {
      const fraction = bucket.remaining_fraction;
      if (fraction === undefined || !Number.isFinite(fraction)) continue;
      const window = WINDOWS[bucket.window ?? ""];
      const family =
        name ||
        (bucket.id.startsWith("gemini-")
          ? "Gemini"
          : bucket.id.startsWith("3p-")
            ? "Claude and GPT"
            : "Antigravity");
      const reset = DateTime.make(bucket.reset_time ?? "");
      // An untouched bucket reports the Unix epoch: its window has not started.
      const resetsAt =
        Option.isSome(reset) && DateTime.toEpochMillis(reset.value) > 0
          ? DateTime.formatIso(reset.value)
          : undefined;
      windows.push({
        id: bucket.id,
        kind: window?.kind ?? "other",
        label:
          window && family.toLowerCase() === "gemini"
            ? window.label
            : `${family} ${window?.kind ?? (bucket.name?.trim() || "quota")}`,
        usedPercent: clampPercent((1 - fraction) * 100),
        ...(resetsAt ? { resetsAt } : {}),
        ...(window ? { windowDurationMins: window.mins } : {}),
      });
    }
  }
  return windows.length > 0
    ? { checkedAt, windows: sortUsageWindows(ProviderDriverKind.make("antigravity"), windows) }
    : makeUnavailableUsageLimits({
        checkedAt,
        reason: "probeFailed",
        message: "Antigravity did not return usable quota information.",
      });
}

export const makeAntigravityUsageProbe = Effect.fn("makeAntigravityUsageProbe")(function* (input: {
  readonly profileDirectory: string;
  readonly authMethod: AntigravitySettings["authMethod"];
  readonly environment: NodeJS.ProcessEnv;
  /** The executable sessions use, held for the duration of the read. */
  readonly executable: Effect.Effect<
    { readonly executablePath: string; readonly version: string | null },
    AntigravityInstallationError,
    Scope.Scope
  >;
}) {
  const spawner = yield* ChildProcessSpawner.ChildProcessSpawner;
  const fs = yield* FileSystem.FileSystem;
  const digest = yield* Digest.Digest;
  const path = yield* Path.Path;
  const tokenPath = path.join(input.profileDirectory, "antigravity-acp", "antigravity-oauth-token");
  const platform = yield* HostProcess.Platform;
  const caBundlePath = yield* resolveAntigravityCaBundle(platform, input.environment);
  const profile = path.join(input.profileDirectory, "antigravity-acp");
  const legacy = "antigravity-oauth-token";
  const unified = `${legacy}-unified`;
  const marker = `${unified}-session`;
  const allowUnified = ["", "1", "true", "on"].includes(
    (input.environment.AGY_UNIFIED_LOGIN ?? "").trim().toLowerCase(),
  );
  // agy 1.5.30 can keep both accounts. Only the session marker selects the unified one.
  const activeToken = Effect.gen(function* () {
    if (allowUnified && (yield* fs.exists(path.join(profile, marker)))) return unified;
    return (yield* fs.exists(path.join(profile, legacy))) ? legacy : undefined;
  });
  const tokenIdentity = Effect.fn("AntigravityUsage.tokenIdentity")(function* (file: string) {
    const text = yield* fs.readFileString(file);
    // The CLI can report an address absent from the file. Keep it only for these exact contents.
    const fingerprint = Hex.encode(
      yield* digest.digest(Digest.sha256, new TextEncoder().encode(text)),
    );
    const email =
      Option.getOrUndefined(decodeTokenEmail(text))?.id_token_email?.trim() || undefined;
    return { email, fingerprint };
  });
  let lastRead:
    | {
        token: string | undefined;
        fingerprint: string | undefined;
        email: string | undefined;
      }
    | undefined;

  // Older builds left a copy in the persistent usage home.
  const removeOldCopy = fs
    .remove(path.join(input.profileDirectory, "usage-home", ".gemini", "antigravity-cli", legacy), {
      force: true,
    })
    .pipe(Effect.ignore);

  // One read at a time: a run refreshes the signed-in token, so two overlapping runs would race.
  const gate = yield* Semaphore.make(1);
  // The last successful read, kept so a failed read still shows the last known limits.
  let cached: { readonly limits: ServerProviderUsageLimits; readonly cachedAt: number } | undefined;
  let lastAttemptAtMs = 0;
  let lastCliRunAtMs = 0;
  // Set when agy asks for a sign-in, so the probe waits for an explicit refresh.
  let signedOutHold = false;

  const read = Effect.gen(function* () {
    const checkedAt = DateTime.formatIso(yield* DateTime.now);
    const requestedAt = yield* Clock.currentTimeMillis;

    // API-key and Agent Platform sign-ins have no account quota.
    if (input.authMethod !== "oauth-personal" && input.authMethod !== "oauth-business") {
      return makeUnavailableUsageLimits({ checkedAt, reason: "unsupported" });
    }
    yield* removeOldCopy;
    const token = yield* activeToken;
    const hasToken = yield* fs.exists(tokenPath);
    if (!hasToken && input.authMethod !== "oauth-personal") {
      // Personal sign-ins can read the Keychain without a token file; Gemini Enterprise cannot.
      lastRead = undefined;
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "unsupported",
        message: SIGN_IN_MESSAGE,
      });
    }

    // A fresh read is reused, so a settled turn and a health check share one CLI run.
    if (cached !== undefined && requestedAt - cached.cachedAt < CACHE_TTL_MS) {
      return cached.limits;
    }

    // A recent failed read backs off instead of relaunching the CLI on every health check.
    if (lastAttemptAtMs > 0 && requestedAt - lastAttemptAtMs < FAIL_COOLDOWN_MS) {
      return (
        cached?.limits ??
        makeUnavailableUsageLimits({
          checkedAt,
          reason: "probeFailed",
          message: FAILED_MESSAGE,
        })
      );
    }

    // One CLI run per interval: each run refreshes the signed-in token, so polling faster would
    // race the session's own refresh.
    if (
      cached !== undefined &&
      lastCliRunAtMs > 0 &&
      requestedAt - lastCliRunAtMs < MIN_CLI_INTERVAL_MS
    ) {
      return cached.limits;
    }

    // agy asked for a sign-in: hold the probe until an explicit refresh instead of relaunching it.
    if (signedOutHold) {
      return (
        cached?.limits ??
        makeUnavailableUsageLimits({
          checkedAt,
          reason: "probeFailed",
          message: FAILED_MESSAGE,
        })
      );
    }

    const executable = yield* input.executable;
    if (
      executable.version !== null &&
      compareSemverVersions(executable.version, ANTIGRAVITY_USAGE_MIN_VERSION) < 0
    ) {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "unsupported",
        message: UPDATE_MESSAGE,
      });
    }
    // The probe always runs with the account's real HOME so the CLI reads its own keychain
    // sign-in; the fork never copies the profile token into a private home.
    const tokenFile = token === undefined ? undefined : path.join(profile, token);
    const stored =
      tokenFile !== undefined && (yield* fs.exists(tokenFile))
        ? yield* tokenIdentity(tokenFile)
        : undefined;
    const env = antigravityUsageEnvironment(
      platform,
      input.environment,
      input.environment.HOME ?? "",
      caBundlePath,
    );
    // The CLI writes its auth log to this file; use a scoped temp path so the account's real HOME
    // is never touched while the fork keeps its real-HOME, no-token-copy probe policy.
    const usageHome = yield* fs.makeTempDirectoryScoped({ prefix: "t3-agy-usage-" });
    const logFile = path.join(usageHome, "usage.log");
    const args = ["--log-file", logFile, "usage", "--json"];
    const resolved = yield* resolveSpawnCommand(executable.executablePath, args, {
      env,
    });
    const child = yield* spawner.spawn(
      ChildProcess.make(resolved.command, resolved.args, {
        cwd: usageHome,
        env,
        extendEnv: false,
        shell: resolved.shell,
        stdin: "ignore",
        forceKillAfter: PROBE_FORCE_KILL_AFTER,
      }),
    );
    const [stdout, stderr, exitCode] = yield* Effect.all(
      [
        collectUint8StreamText({ stream: child.stdout, maxBytes: 256 * 1024 }),
        collectUint8StreamText({ stream: child.stderr, maxBytes: 16 * 1024 }),
        child.exitCode,
      ],
      { concurrency: "unbounded" },
    );
    // A session may have replaced the credential while the CLI ran, even when neither
    // credential carries an email.
    if (
      token !== undefined &&
      stored !== undefined &&
      ((yield* activeToken) !== token ||
        (yield* tokenIdentity(path.join(profile, token))).fingerprint !== stored.fingerprint)
    ) {
      lastRead = undefined;
      return yield* Effect.fail("credentialChanged" as const);
    }
    if (Number(exitCode) === 0) {
      const limits = antigravityUsageOutputToLimits(stdout.text, checkedAt);
      if (limits.unavailable === undefined) {
        cached = { limits, cachedAt: requestedAt };
        lastCliRunAtMs = requestedAt;
        lastAttemptAtMs = 0;
        signedOutHold = false;
        // The JSON omits identity; prefer this invocation's auth log over a token file without an email.
        const log = yield* collectUint8StreamText({
          stream: fs.stream(logFile, { bytesToRead: 256 * 1024 }),
        }).pipe(Effect.orElseSucceed(() => undefined));
        const email =
          log?.text.match(
            /server_oauth\.go:\d+\] applyAuthResult: email=([^,\s@]+@[^\s@]+), authMethod=/u,
          )?.[1] ?? stored?.email;
        // Personal sign-ins can live in the Keychain with no token file: remember the CLI's own
        // account so the next health check does not read the missing token as an account change.
        lastRead = { token, fingerprint: stored?.fingerprint, email };
        return email === undefined ? limits : { ...limits, cliEmail: email };
      }
      // The CLI ran but returned nothing usable: back off and keep the last known limits.
      lastAttemptAtMs = requestedAt;
      return cached?.limits ?? limits;
    }
    lastAttemptAtMs = requestedAt;
    if (/please sign in/i.test(stderr.text)) {
      lastRead = undefined;
      signedOutHold = true;
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "unsupported",
        message: SIGN_IN_MESSAGE,
      });
    }
    // An unversioned custom or PATH executable has no known version until it rejects the subcommand.
    if (/unexpected argument "usage"/.test(stderr.text)) {
      return makeUnavailableUsageLimits({
        checkedAt,
        reason: "unsupported",
        message: UPDATE_MESSAGE,
      });
    }
    // A failed read keeps the last successful limits, so the panel does not flip to empty.
    yield* Effect.logWarning("Antigravity usage read failed.", {
      exitCode: Number(exitCode),
    });
    return (
      cached?.limits ??
      makeUnavailableUsageLimits({ checkedAt, reason: "probeFailed", message: FAILED_MESSAGE })
    );
  });

  const probe: Effect.Effect<ServerProviderUsageLimits> = gate
    .withPermits(1)(
      read.pipe(
        Effect.scoped,
        Effect.retry({ times: 1, while: (error) => error === "credentialChanged" }),
        Effect.timeout(PROBE_TIMEOUT_MS),
      ),
    )
    .pipe(
      Effect.catch(() =>
        Effect.gen(function* () {
          if (cached !== undefined) return cached.limits;
          return makeUnavailableUsageLimits({
            checkedAt: DateTime.formatIso(yield* DateTime.now),
            reason: "probeFailed",
            message: FAILED_MESSAGE,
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
      signedOutHold = false;
    }),
    // A health check can detect a profile switch before the next quota read.
    accountEmail: Effect.gen(function* () {
      if (input.authMethod !== "oauth-personal" && input.authMethod !== "oauth-business")
        return undefined;
      const token = yield* activeToken;
      const stored = token ? yield* tokenIdentity(path.join(profile, token)) : undefined;
      return lastRead && lastRead.token === token && lastRead.fingerprint === stored?.fingerprint
        ? lastRead.email
        : stored?.email;
    }).pipe(Effect.orElseSucceed(() => undefined)),
    // Signing out drops the retained limits and the read interval.
    clear: Effect.gen(function* () {
      lastRead = undefined;
      cached = undefined;
      lastAttemptAtMs = 0;
      lastCliRunAtMs = 0;
      signedOutHold = false;
      yield* removeOldCopy;
    }),
  };
});
