import { afterEach, describe, expect, it, vi } from "vitest";
import { registerPrivateHarmonySourceDevice } from "./PrivateHarmonySourceDevice.ts";

const origin = "https://harmony-push.qiuz.site/";
const sourceKey = new Uint8Array(32).fill(7);
const base = {
  origin,
  ownerId: "qiuz-owner",
  environmentId: "ce729c34-8b9a-4187-8ead-7c5f4245d042",
  issuer: "https://harmony-push.qiuz.site",
  installationId: "abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG",
  binder: "abcdefghijklmnopqrstuvwxyz0123456789ABCDEFG",
  pushToken: "x".repeat(32),
  sourceKey,
  now: () => 1797069600000,
};

afterEach(() => {
  vi.restoreAllMocks();
});

describe("registerPrivateHarmonySourceDevice", () => {
  it("posts a source-device MAC over the JSON body", async () => {
    const fetch = vi.fn(async () =>
      new Response(JSON.stringify({ deviceGrant: "g".repeat(43) }), {
        status: 200,
        headers: { "Content-Type": "application/json" },
      }),
    );
    await registerPrivateHarmonySourceDevice({ ...base, fetch: fetch as unknown as typeof globalThis.fetch });
    expect(fetch).toHaveBeenCalledOnce();
    const [url, init] = fetch.mock.calls[0]!;
    expect(url).toBe("https://harmony-push.qiuz.site/v1/pilot/source-device");
    expect(init?.method).toBe("POST");
    expect(init?.headers).toMatchObject({
      "Content-Type": "application/json",
      "X-T3-Source-Time": "1797069600000",
    });
    expect(typeof (init?.headers as Record<string, string>)["X-T3-Source-Mac"]).toBe("string");
    expect((init?.headers as Record<string, string>)["X-T3-Source-Mac"]).toMatch(/^[a-f0-9]{64}$/);
    expect(JSON.parse(String(init?.body))).toEqual({
      ownerId: base.ownerId,
      environmentId: base.environmentId,
      installationId: base.installationId,
      issuer: base.issuer,
      binder: base.binder,
      pushToken: base.pushToken,
    });
  });

  it("rejects a non-https origin before fetch", async () => {
    const fetch = vi.fn();
    await expect(
      registerPrivateHarmonySourceDevice({
        ...base,
        origin: "http://harmony-push.qiuz.site/",
        fetch: fetch as unknown as typeof globalThis.fetch,
      }),
    ).rejects.toThrow("private_harmony_device_rejected");
    expect(fetch).not.toHaveBeenCalled();
  });
});
