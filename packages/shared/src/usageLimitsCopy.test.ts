import { EnvironmentId } from "@t3tools/contracts/baseSchemas";
import { ProviderDriverKind, ProviderInstanceId } from "@t3tools/contracts/providerInstance";
import type { UsageLimitSourceSnapshot } from "@t3tools/contracts/providerUsageLimits";
import type { ServerProvider } from "@t3tools/contracts/server";
import { UsageLimitSourceId } from "@t3tools/contracts/usageLimitSourceId";
import { describe, expect, it } from "vite-plus/test";

import { accountNotice, collectLimitNotices } from "./usageLimitsCopy.ts";

const checkedAt = "2026-09-03T11:00:00.000Z";

function provider(overrides: Partial<ServerProvider>): ServerProvider {
  return {
    instanceId: ProviderInstanceId.make("codex"),
    driver: ProviderDriverKind.make("codex"),
    enabled: true,
    installed: true,
    version: null,
    status: "ready",
    auth: { status: "authenticated" },
    checkedAt,
    models: [],
    slashCommands: [],
    skills: [],
    ...overrides,
  };
}

function environment(input: {
  readonly label?: string;
  readonly providers?: readonly ServerProvider[];
  readonly usageLimitSources?: readonly UsageLimitSourceSnapshot[];
}) {
  return {
    entry: { target: { label: input.label ?? "Laptop" } },
    serverConfig: {
      providers: input.providers ?? [],
      usageLimitSources: input.usageLimitSources ?? [],
    },
  };
}

const failedRead = {
  checkedAt,
  windows: [],
  unavailable: {
    reason: "probeFailed" as const,
    message: "Codex exited before it could report usage.",
  },
};

describe("limit notices", () => {
  it("keeps a failed read out of the panel notices", () => {
    const failed = provider({ displayName: "Codex", usageLimits: failedRead });
    const notices = collectLimitNotices(
      new Map([
        [EnvironmentId.make("env-a"), environment({ label: "txy", providers: [failed] })],
        [EnvironmentId.make("env-b"), environment({ label: "qiuz1" })],
      ]),
    );
    expect(notices).toEqual([]);
  });

  it("keeps a failed hub account quiet", () => {
    const source: UsageLimitSourceSnapshot = {
      id: UsageLimitSourceId.make("hub"),
      kind: "cliproxy",
      label: "TXY Magpie Quotas",
      checkedAt,
      accounts: [
        {
          id: "acct",
          driver: ProviderDriverKind.make("claudeAgent"),
          email: "failed@example.com",
          usageLimits: failedRead,
        },
      ],
    };
    const notices = collectLimitNotices(
      new Map([
        [EnvironmentId.make("env-a"), environment({ label: "txy", usageLimitSources: [source] })],
        [EnvironmentId.make("env-b"), environment({ label: "qiuz1" })],
      ]),
    );
    expect(notices).toEqual([]);
  });

  it("still asks for usage access and reports a source error", () => {
    const needsAccess = provider({
      displayName: "Codex",
      usageLimits: { checkedAt, windows: [], needsUsageAccess: true },
    });
    const brokenSource: UsageLimitSourceSnapshot = {
      id: UsageLimitSourceId.make("hub"),
      kind: "cliproxy",
      label: "TXY Magpie Quotas",
      checkedAt,
      accounts: [],
      error: "connection refused",
    };
    const notices = collectLimitNotices(
      new Map([
        [
          EnvironmentId.make("env-a"),
          environment({
            label: "txy",
            providers: [needsAccess],
            usageLimitSources: [brokenSource],
          }),
        ],
        [EnvironmentId.make("env-b"), environment({ label: "qiuz1" })],
      ]),
    );
    expect(notices).toEqual([
      "txy · Codex: Allow usage access to show this agent's limits.",
      "txy · TXY Magpie Quotas: connection refused",
    ]);
  });
});

describe("account notice", () => {
  it("has nothing to say about a failed read", () => {
    expect(accountNotice(failedRead)).toBeNull();
  });

  it("keeps the provider's own reason for an account without limits", () => {
    expect(
      accountNotice({
        checkedAt,
        windows: [],
        unavailable: { reason: "unsupported", message: "This account has no subscription limits." },
      }),
    ).toBe("This account has no subscription limits.");
  });
});
