import * as NodeCrypto from "@effect/platform-node/NodeCrypto";
import * as NodeServices from "@effect/platform-node/NodeServices";
import { describe, expect, it } from "@effect/vitest";
import * as Effect from "effect/Effect";
import * as FileSystem from "effect/FileSystem";
import * as Layer from "effect/Layer";
import * as Path from "effect/Path";
import * as Sink from "effect/Sink";
import * as Stream from "effect/Stream";
import * as TestClock from "effect/testing/TestClock";
import * as ChildProcess from "effect/process/ChildProcess";
import * as ChildProcessSpawner from "effect/process/ChildProcessSpawner";
import * as HostProcess from "@t3tools/shared/HostProcess";

import { makeAntigravityUsageProbe } from "./antigravityUsageLimits.ts";

// Recorded from `agy usage --json` 1.5.22 (descriptions trimmed).
const USAGE_OUTPUT = {
  conversation_id: "",
  status: "SUCCESS",
  response: "",
  command: {
    name: "usage",
    data: {
      groups: [
        {
          name: "Gemini Models",
          buckets: [
            {
              id: "gemini-weekly",
              name: "Weekly Limit Remaining",
              window: "weekly",
              remaining_fraction: 0.4327886402606964,
              reset_time: "2026-12-08T06:54:52Z",
            },
            {
              id: "gemini-5h",
              name: "Five Hour Limit Remaining",
              window: "5h",
              remaining_fraction: 0,
              reset_time: "2026-12-02T20:37:12Z",
            },
          ],
        },
        {
          name: "Claude and GPT models",
          buckets: [
            {
              id: "3p-5h",
              name: "Five Hour Limit Remaining",
              window: "5h",
              remaining_fraction: 1,
              reset_time: "1970-01-01T00:00:00Z",
            },
          ],
        },
      ],
    },
  },
};

const USER_HOME = "/t3-test-user-home";

const shellQuote = (value: string) => `'${value.replaceAll("'", `'\\''`)}'`;

const probeWith = Effect.fn("probeWith")(function* (input: {
  readonly script: string;
  readonly version?: string | null;
  readonly signedIn?: boolean;
  readonly unified?: boolean;
}) {
  const fs = yield* FileSystem.FileSystem;
  const path = yield* Path.Path;
  const root = yield* fs.makeTempDirectoryScoped({ prefix: "t3-agy-usage-" });
  const profileDirectory = path.join(root, "profile");
  yield* fs.makeDirectory(profileDirectory, { recursive: true });
  if (input.signedIn !== false) {
    yield* fs.makeDirectory(path.join(profileDirectory, "antigravity-acp"), { recursive: true });
    yield* fs.writeFileString(
      path.join(profileDirectory, "antigravity-acp", "antigravity-oauth-token"),
      "instance-token",
    );
  }
  if (input.unified) {
    const token = path.join(profileDirectory, "antigravity-acp", "antigravity-oauth-token-unified");
    yield* fs.writeFileString(token, JSON.stringify({ id_token_email: "active@example.com" }));
    yield* fs.writeFileString(`${token}-session`, "");
  }
  const executablePath = path.join(root, "agy");
  yield* fs.writeFileString(executablePath, `#!/bin/sh\n${input.script}\n`);
  yield* fs.chmod(executablePath, 0o755);
  const usage = yield* makeAntigravityUsageProbe({
    profileDirectory,
    authMethod: "oauth-personal",
    environment: { PATH: "/usr/bin:/bin", HOME: USER_HOME },
    executable: Effect.succeed({
      executablePath,
      version: input.version === undefined ? "1.5.22" : input.version,
    }),
  });
  return { ...usage, profileDirectory };
});

function makeMockHandle(input: {
  readonly stdout?: string;
  readonly stderr?: string;
  readonly exitCode?: number;
}): ChildProcessSpawner.ChildProcessHandle {
  const encoder = new TextEncoder();
  return ChildProcessSpawner.makeHandle({
    pid: ChildProcessSpawner.ProcessId(42),
    exitCode: Effect.succeed(ChildProcessSpawner.ExitCode(input.exitCode ?? 0)),
    exitStatus: Effect.succeed({
      _tag: "Exited",
      code: ChildProcessSpawner.ExitCode(input.exitCode ?? 0),
    }),
    isRunning: Effect.succeed(false),
    kill: () => Effect.sync(() => {}),
    unref: Effect.succeed(Effect.void),
    stdin: Sink.drain,
    stdout: input.stdout ? Stream.make(encoder.encode(input.stdout)) : Stream.empty,
    stderr: input.stderr ? Stream.make(encoder.encode(input.stderr)) : Stream.empty,
    all: Stream.empty,
    getInputFd: () => Sink.drain,
    getOutputFd: () => Stream.empty,
  });
}

/** A probe whose CLI runs are counted, so the read interval stays observable. */
const probeWithMock = Effect.fn("probeWithMock")(function* (input: {
  readonly handle: (spawnCount: number) => ChildProcessSpawner.ChildProcessHandle;
  readonly onSpawn?: (command: ChildProcess.Command) => void;
}) {
  const fs = yield* FileSystem.FileSystem;
  const path = yield* Path.Path;
  const root = yield* fs.makeTempDirectoryScoped({ prefix: "t3-agy-usage-" });
  const profileDirectory = path.join(root, "profile");
  yield* fs.makeDirectory(path.join(profileDirectory, "antigravity-acp"), { recursive: true });
  yield* fs.writeFileString(
    path.join(profileDirectory, "antigravity-acp", "antigravity-oauth-token"),
    "instance-token",
  );
  let spawns = 0;
  const spawner = ChildProcessSpawner.make((command) => {
    if (command._tag !== "StandardCommand") return Effect.die("Expected StandardCommand");
    spawns += 1;
    input.onSpawn?.(command);
    return Effect.succeed(input.handle(spawns));
  });
  const usage = yield* makeAntigravityUsageProbe({
    profileDirectory,
    authMethod: "oauth-personal",
    environment: { PATH: "/usr/bin:/bin", HOME: USER_HOME },
    executable: Effect.succeed({ executablePath: "/opt/agy", version: "1.5.22" }),
  }).pipe(Effect.provideService(ChildProcessSpawner.ChildProcessSpawner, spawner));
  return { usage, spawnCount: () => spawns };
});

// The fake agy is a POSIX shell script.
describe("Antigravity usage limits", () => {
  it.layer(Layer.mergeAll(NodeServices.layer, NodeCrypto.layer))((it) => {
    it.effect("reads `agy usage --json` with the CLI's own sign-in", () =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const usage = yield* probeWith({
          script: [
            `[ "$3 $4" = "usage --json" ] || exit 9`,
            `[ "$AGY_CLI_FORCE_FILE_TOKEN_STORAGE" != "" ] && exit 7`,
            `[ "$AGY_ACP_FORCE_FILE_STORAGE" != "" ] && exit 7`,
            `[ "$SSH_CONNECTION" != "" ] && exit 7`,
            `[ "$HOME" = ${USER_HOME} ] || exit 8`,
            `printf '%s' ${shellQuote(JSON.stringify(USAGE_OUTPUT))}`,
          ].join("\n"),
        });
        const limits = yield* usage.probe;
        expect(limits.unavailable).toBeUndefined();
        expect(limits.windows).toEqual([
          {
            id: "gemini-5h",
            kind: "session",
            label: "Session",
            usedPercent: 100,
            resetsAt: "2026-12-02T20:37:12.000Z",
            windowDurationMins: 300,
          },
          {
            id: "gemini-weekly",
            kind: "weekly",
            label: "Weekly",
            usedPercent: expect.closeTo(56.72, 2),
            resetsAt: "2026-12-08T06:54:52.000Z",
            windowDurationMins: 10080,
          },
          {
            id: "3p-5h",
            kind: "session",
            label: "Claude and GPT session",
            usedPercent: 0,
            windowDurationMins: 300,
          },
        ]);
      }).pipe(Effect.scoped),
    );

    it.effect("reads the CLI's own sign-in from the user's home without a profile token", () =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const usage = yield* probeWith({
          signedIn: false,
          script: [
            `[ "$3 $4" = "usage --json" ] || exit 9`,
            `[ "$HOME" = ${USER_HOME} ] || { echo 'Error: Please sign in to view account usage.' >&2; exit 1; }`,
            `printf '%s' ${shellQuote(JSON.stringify(USAGE_OUTPUT))}`,
          ].join("\n"),
        });
        const limits = yield* usage.probe;
        expect(limits.unavailable).toBeUndefined();
        expect(limits.windows?.map((window) => window.id)).toEqual([
          "gemini-5h",
          "gemini-weekly",
          "3p-5h",
        ]);
      }).pipe(Effect.scoped),
    );

    it.effect("retries once when the credential changes while the CLI runs", () =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const usage = yield* probeWith({
          script: [
            'if grep -q instance-token "$(dirname "$0")/profile/antigravity-acp/antigravity-oauth-token"; then',
            '  echo replacement > "$(dirname "$0")/profile/antigravity-acp/antigravity-oauth-token"',
            `  printf '%s' ${shellQuote(JSON.stringify(USAGE_OUTPUT))}`,
            "else",
            `  printf '%s' ${shellQuote(JSON.stringify(USAGE_OUTPUT))}`,
            "fi",
          ].join("\n"),
        });
        const limits = yield* usage.probe;
        expect(limits.unavailable).toBeUndefined();
        expect(limits.windows).toHaveLength(3);
        // The replacement token carries no address, so the stale one is dropped.
        expect(yield* usage.accountEmail).toBeUndefined();
      }).pipe(Effect.scoped),
    );

    it.effect("uses the active unified sign-in even when the old account is still on disk", () =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const usage = yield* probeWith({
          unified: true,
          version: "1.5.30",
          script: `printf '%s' ${shellQuote(JSON.stringify(USAGE_OUTPUT))}`,
        });
        expect((yield* usage.probe).windows).toHaveLength(3);
        expect(yield* usage.accountEmail).toBe("active@example.com");
      }).pipe(Effect.scoped),
    );

    it.effect("remembers the CLI's own account from its log when no token file exists", () =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const usage = yield* probeWith({
          signedIn: false,
          script: [
            `[ "$1" = "--log-file" ] && [ "$3 $4" = "usage --json" ] || exit 9`,
            `printf '%s\\n' 'server_oauth.go:42] applyAuthResult: email=person@x.com, authMethod=consumer' > "$2"`,
            `printf '%s' ${shellQuote(JSON.stringify(USAGE_OUTPUT))}`,
          ].join("\n"),
        });
        expect(yield* usage.accountEmail).toBeUndefined();
        const limits = yield* usage.probe;
        expect(limits).toMatchObject({ cliEmail: "person@x.com" });
        // A health check after the read must not read the missing token file as an account change.
        expect(yield* usage.accountEmail).toBe("person@x.com");
        const cached = yield* usage.probe;
        expect(cached.unavailable).toBeUndefined();
        expect(yield* usage.accountEmail).toBe("person@x.com");
        yield* usage.clear;
        expect(yield* usage.accountEmail).toBeUndefined();
      }).pipe(Effect.scoped),
    );

    it.effect("groups Gemini 5-hour and weekly ahead of Claude and GPT windows", () =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const payload = {
          ...USAGE_OUTPUT,
          command: {
            ...USAGE_OUTPUT.command,
            data: {
              groups: [
                {
                  name: "Claude and GPT models",
                  buckets: [
                    {
                      id: "3p-weekly",
                      name: "Weekly Limit Remaining",
                      window: "weekly",
                      remaining_fraction: 0.6,
                      reset_time: "2026-12-08T06:54:52Z",
                    },
                    {
                      id: "3p-5h",
                      name: "Five Hour Limit Remaining",
                      window: "5h",
                      remaining_fraction: 0.9,
                      reset_time: "2026-12-02T20:37:12Z",
                    },
                  ],
                },
                USAGE_OUTPUT.command.data.groups[0],
              ],
            },
          },
        };
        const usage = yield* probeWith({
          script: `printf '%s' ${shellQuote(JSON.stringify(payload))}`,
        });
        const limits = yield* usage.probe;
        expect(limits.windows.map((window) => [window.id, window.label])).toEqual([
          ["gemini-5h", "Session"],
          ["gemini-weekly", "Weekly"],
          ["3p-5h", "Claude and GPT session"],
          ["3p-weekly", "Claude and GPT weekly"],
        ]);
      }).pipe(Effect.scoped),
    );

    it.effect.each([
      {
        name: "a runtime older than 1.5.22",
        version: "1.5.21",
        script: "exit 9",
        expected: { reason: "unsupported", message: expect.stringContaining("1.5.22") },
      },
      {
        name: "an unversioned runtime without the subcommand",
        version: null,
        script: `echo 'Error: unexpected argument "usage".' >&2; exit 1`,
        expected: { reason: "unsupported", message: expect.stringContaining("1.5.22") },
      },
      {
        name: "a signed-out CLI",
        script: "echo 'Error: Please sign in to view account usage.' >&2; exit 1",
        expected: { reason: "unsupported", message: expect.stringContaining("Sign in") },
      },
      {
        name: "a failed read",
        script: "echo 'Error: network unreachable' >&2; exit 1",
        expected: { reason: "probeFailed" },
      },
      {
        name: "an unexpected payload",
        script: `echo '{"status":"SUCCESS","command":{"name":"usage","data":{}}}'`,
        expected: { reason: "probeFailed" },
      },
    ])("reports $name as unavailable", ({ script, version, expected }) =>
      Effect.gen(function* () {
        if (yield* HostProcess.isWindows) return;
        const usage = yield* probeWith({ script, ...(version === undefined ? {} : { version }) });
        const limits = yield* usage.probe;
        expect(limits.windows).toEqual([]);
        expect(limits.unavailable).toMatchObject(expected);
      }).pipe(Effect.scoped),
    );

    it.effect.each([
      {
        name: "the token file's account",
        token: JSON.stringify({ token: { access_token: "a" }, id_token_email: " person@x.com " }),
        expected: "person@x.com",
      },
      {
        name: "nothing for an API key",
        authMethod: "gemini-api-key" as const,
        token: JSON.stringify({ id_token_email: "person@x.com" }),
        expected: undefined,
      },
      { name: "nothing without a token file", token: undefined, expected: undefined },
      { name: "nothing for malformed JSON", token: "{", expected: undefined },
      {
        name: "nothing for an empty email",
        token: JSON.stringify({ id_token_email: "" }),
        expected: undefined,
      },
    ])("reports $name as the account email", ({ token, authMethod, expected }) =>
      Effect.gen(function* () {
        const fs = yield* FileSystem.FileSystem;
        const path = yield* Path.Path;
        const profileDirectory = yield* fs.makeTempDirectoryScoped({ prefix: "t3-agy-email-" });
        if (token !== undefined) {
          yield* fs.makeDirectory(path.join(profileDirectory, "antigravity-acp"));
          yield* fs.writeFileString(
            path.join(profileDirectory, "antigravity-acp", "antigravity-oauth-token"),
            token,
          );
        }
        const usage = yield* makeAntigravityUsageProbe({
          profileDirectory,
          authMethod: authMethod ?? "oauth-personal",
          environment: { PATH: "/usr/bin:/bin", HOME: USER_HOME },
          executable: Effect.die("not spawned"),
        });
        expect(yield* usage.accountEmail).toBe(expected);
      }).pipe(Effect.scoped),
    );
  });
});

describe("Antigravity usage read guards", () => {
  it.layer(Layer.mergeAll(NodeServices.layer, NodeCrypto.layer))((it) => {
    it.effect(
      "reuses a fresh read, keeps the per-interval floor, and retains the last limits after a failed read",
      () =>
        Effect.gen(function* () {
          const { usage, spawnCount } = yield* probeWithMock({
            handle: (count) =>
              count === 1
                ? makeMockHandle({ stdout: JSON.stringify(USAGE_OUTPUT) })
                : makeMockHandle({ stderr: "Error: network unreachable\n", exitCode: 1 }),
          });
          yield* TestClock.adjust("1 minute");

          const first = yield* usage.probe;
          expect(first.unavailable).toBeUndefined();
          expect(spawnCount()).toBe(1);

          // A read inside the TTL reuses the cached limits.
          yield* usage.probe;
          expect(spawnCount()).toBe(1);

          // A manual refresh drops the TTL, but the per-interval floor still prevents a relaunch.
          yield* usage.invalidateCache;
          yield* usage.probe;
          expect(spawnCount()).toBe(1);

          // Past the interval the CLI runs again, and the failed read keeps the last limits.
          yield* TestClock.adjust("11 minutes");
          const third = yield* usage.probe;
          expect(spawnCount()).toBe(2);
          expect(third.unavailable).toBeUndefined();
          expect(third.windows).toEqual(first.windows);

          // The failed read backs off instead of relaunching agy on every check.
          yield* usage.probe;
          expect(spawnCount()).toBe(2);
        }).pipe(Effect.scoped),
    );

    it.effect("holds the probe when agy asks for a sign-in until an explicit refresh", () =>
      Effect.gen(function* () {
        const { usage, spawnCount } = yield* probeWithMock({
          handle: () =>
            makeMockHandle({
              stderr: "Error: Please sign in to view account usage.\n",
              exitCode: 1,
            }),
        });
        yield* TestClock.adjust("1 minute");

        const first = yield* usage.probe;
        expect(first.unavailable).toMatchObject({ reason: "unsupported" });
        expect(spawnCount()).toBe(1);

        // The hold keeps the probe from relaunching agy.
        yield* usage.probe;
        expect(spawnCount()).toBe(1);

        // A turn-end cache invalidation keeps the hold.
        yield* usage.invalidateCache;
        yield* usage.probe;
        expect(spawnCount()).toBe(1);

        // An explicit refresh clears the hold and retries.
        yield* usage.clearSignInHold;
        yield* usage.probe;
        expect(spawnCount()).toBe(2);
      }).pipe(Effect.scoped),
    );

    it.effect("backs off after a failed read instead of relaunching agy on every check", () =>
      Effect.gen(function* () {
        const { usage, spawnCount } = yield* probeWithMock({
          handle: () => makeMockHandle({ stderr: "Error: network unreachable\n", exitCode: 1 }),
        });
        yield* TestClock.adjust("1 minute");

        const first = yield* usage.probe;
        expect(first.unavailable).toMatchObject({ reason: "probeFailed" });
        expect(spawnCount()).toBe(1);

        yield* usage.probe;
        expect(spawnCount()).toBe(1);

        // After the cooldown the probe runs again.
        yield* TestClock.adjust("6 minutes");
        yield* usage.probe;
        expect(spawnCount()).toBe(2);
      }).pipe(Effect.scoped),
    );

    it.effect("spawns agy with a force kill so a stalled read cannot hold the probe open", () =>
      Effect.gen(function* () {
        // A CLI blocked on a dead proxy connection can ignore SIGTERM. Without forceKillAfter the
        // timeout would wait for it forever and leave the process running, as happened on this
        // host: one agy `usage --json` stayed up for over an hour after its probe timed out.
        let spawnCommand: ChildProcess.Command | undefined;
        const { usage } = yield* probeWithMock({
          handle: () => makeMockHandle({ stdout: JSON.stringify(USAGE_OUTPUT) }),
          onSpawn: (command) => {
            spawnCommand = command;
          },
        });

        yield* usage.probe;
        const command = spawnCommand;
        expect(command && ChildProcess.isStandardCommand(command)).toBe(true);
        const options =
          command && ChildProcess.isStandardCommand(command) ? command.options : undefined;
        expect(options?.forceKillAfter).toBe("1 second");
        expect(options?.stdin).toBe("ignore");
      }).pipe(Effect.scoped),
    );
  });
});
