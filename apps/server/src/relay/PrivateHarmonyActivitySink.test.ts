import { EnvironmentId, ThreadId } from "@t3tools/contracts/baseSchemas";
import { describe, expect, it, vi } from "vite-plus/test";
import type { ActivityReplicaFrame } from "./AgentAwarenessReplica.ts";
import { makePrivateHarmonyActivitySink } from "./PrivateHarmonyActivitySink.ts";

const key = new Uint8Array(32).fill(199);
const frame: ActivityReplicaFrame = {
  v: 1,
  generation: "synthetic:1",
  sequence: 2,
  environmentId: "env",
  threadId: "mcp:thread",
  phase: "completed",
  updatedAt: "2026-12-11T00:00:00.000Z",
  state: null,
};
const config = { origin: "https://owner-relay.test", environmentId: "env", sourceKey: key };

describe("private Harmony Desktop source sender", () => {
  it("authenticates exact bytes with a dedicated key and forwards every frame field", async () => {
    const fetch = vi
      .fn<typeof globalThis.fetch>()
      .mockResolvedValue(Response.json({ accepted: true }));
    const send = makePrivateHarmonyActivitySink({ ...config, fetch, now: () => 1796947200000 });
    const signal = new AbortController().signal;
    const full = {
      ...frame,
      state: {
        environmentId: EnvironmentId.make("env"),
        threadId: ThreadId.make("mcp:thread"),
        projectTitle: "Brain",
        threadTitle: "Review loop",
        phase: "completed",
        headline: "Done",
        modelTitle: "Opus",
        updatedAt: frame.updatedAt,
        deepLink: "/threads/env/mcp:thread",
      },
      projectId: "project",
    } as ActivityReplicaFrame;
    await send(full, signal);
    const [url, init] = fetch.mock.calls[0]!;
    expect(url).toBe("https://owner-relay.test/v1/pilot/activity");
    expect(init).toMatchObject({ method: "POST", signal, redirect: "error", credentials: "omit" });
    expect(JSON.parse(String(init?.body))).toEqual(full);
    const headers = new Headers(init?.headers);
    expect([...headers.keys()].sort()).toEqual([
      "content-type",
      "x-t3-source-mac",
      "x-t3-source-time",
    ]);
    const signingKey = await crypto.subtle.importKey(
      "raw",
      key,
      { name: "HMAC", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const payload = new TextEncoder().encode(
      "T3 private Harmony accepted activity v1\n1796947200000\n" + init?.body,
    );
    const mac = Buffer.from(await crypto.subtle.sign("HMAC", signingKey, payload)).toString("hex");
    expect(headers.get("x-t3-source-mac")).toBe(mac);
  });

  it("never transmits to non-HTTPS/unexpected paths, other environments or aborted calls", async () => {
    const fetch = vi.fn<typeof globalThis.fetch>();
    for (const origin of [
      "http://relay.test",
      "https://a:b@relay.test",
      "https://relay.test/other",
    ]) {
      expect(() => makePrivateHarmonyActivitySink({ ...config, fetch, origin })).toThrow();
    }
    const send = makePrivateHarmonyActivitySink({ ...config, fetch });
    await expect(
      send({ ...frame, environmentId: "other" }, new AbortController().signal),
    ).rejects.toThrow();
    const aborted = new AbortController();
    aborted.abort();
    await expect(send(frame, aborted.signal)).rejects.toThrow();
    expect(fetch).not.toHaveBeenCalled();
  });

  it("does not retry failed or oversized receipts and acknowledges a deduplicated receipt", async () => {
    const fetch = vi
      .fn<typeof globalThis.fetch>()
      .mockResolvedValueOnce(Response.json({ accepted: true }, { status: 503 }))
      .mockResolvedValueOnce(new Response("x".repeat(257)))
      .mockResolvedValueOnce(Response.json({ accepted: false }));
    const send = makePrivateHarmonyActivitySink({ ...config, fetch });
    const signal = new AbortController().signal;
    await expect(send(frame, signal)).rejects.toThrow("private_harmony_transport_failed");
    expect(fetch).toHaveBeenCalledTimes(1);
    await expect(send(frame, signal)).rejects.toThrow("private_harmony_transport_failed");
    expect(fetch).toHaveBeenCalledTimes(2);
    await expect(send(frame, signal)).resolves.toBeUndefined();
    expect(fetch).toHaveBeenCalledTimes(3);
  });
});
