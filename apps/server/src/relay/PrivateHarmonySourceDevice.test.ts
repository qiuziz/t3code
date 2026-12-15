import { afterEach, describe, expect, it, vi } from "vite-plus/test";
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
    const fetch = vi.fn<typeof globalThis.fetch>(
      async () =>
        new Response(JSON.stringify({ deviceGrant: "g".repeat(43) }), {
          status: 200,
          headers: { "Content-Type": "application/json" },
        }),
    );
    await registerPrivateHarmonySourceDevice({ ...base, fetch });
    expect(fetch).toHaveBeenCalledOnce();
    const [url, init] = fetch.mock.calls[0]!;
    expect(url).toBe("https://harmony-push.qiuz.site/v1/pilot/source-device");
    expect(init?.method).toBe("POST");
    expect(init?.headers).toMatchObject({
      "Content-Type": "application/json",
      "X-T3-Source-Time": "1797069600000",
    });
    const mac = (init?.headers as Record<string, string> | undefined)?.["X-T3-Source-Mac"];
    expect(typeof mac).toBe("string");
    expect(mac).toMatch(/^[a-f0-9]{64}$/);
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
    const fetch = vi.fn<typeof globalThis.fetch>();
    await expect(
      registerPrivateHarmonySourceDevice({
        ...base,
        origin: "http://harmony-push.qiuz.site/",
        fetch,
      }),
    ).rejects.toThrow("private_harmony_device_rejected");
    expect(fetch).not.toHaveBeenCalled();
  });
});
