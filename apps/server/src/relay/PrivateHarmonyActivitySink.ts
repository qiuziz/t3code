import type { ActivityReplicaSink } from "./AgentAwarenessReplica.ts";
import { privateHarmonyMac } from "./PrivateHarmonyMac.ts";

const signatureDomain = "T3 private Harmony accepted activity v1\n";
const activityPath = "/v1/pilot/activity";
const responseLimit = 256;
// Matches the private Harmony relay activity body limit.
const activityBodyLimit = 16384;

async function assertReceipt(response: Response): Promise<void> {
  if (response.status !== 200 || !response.body) {
    void response.body?.cancel().catch(() => {});
    throw new Error("private_harmony_receipt_rejected");
  }
  const reader = response.body.getReader();
  try {
    let length = 0;
    const text = new TextDecoder("utf-8", { fatal: true });
    let raw = "";
    for (;;) {
      const item = await reader.read();
      if (item.done) break;
      length += item.value.byteLength;
      if (length > responseLimit) {
        void reader.cancel().catch(() => {});
        throw new Error("private_harmony_receipt_rejected");
      }
      raw += text.decode(item.value, { stream: true });
    }
    raw += text.decode();
    const value: unknown = JSON.parse(raw);
    if (
      !value ||
      typeof value !== "object" ||
      Array.isArray(value) ||
      Object.keys(value).length !== 1 ||
      !("accepted" in value) ||
      typeof value.accepted !== "boolean"
    )
      throw new Error("private_harmony_receipt_rejected");
  } finally {
    reader.releaseLock();
  }
}

/** Explicit deployment adapter. No credentials, activation, or origin by default. */
export function makePrivateHarmonyActivitySink(input: {
  readonly origin: string;
  readonly environmentId: string;
  readonly sourceKey: Uint8Array;
  readonly fetch?: typeof fetch;
  readonly now?: () => number;
}): ActivityReplicaSink {
  const origin = new URL(input.origin);
  if (
    origin.protocol !== "https:" ||
    origin.username ||
    origin.password ||
    origin.href !== origin.origin + "/" ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(input.environmentId) ||
    input.sourceKey.length !== 32
  )
    throw new Error("private_harmony_configuration_rejected");

  const url = new URL(activityPath, origin).href;
  const key = Buffer.from(input.sourceKey);
  const env = input.environmentId;
  const deliver = input.fetch ?? globalThis.fetch;
  const now = input.now ?? Date.now;
  return async (frame, signal) => {
    if (frame.environmentId !== env || signal.aborted) {
      throw new Error("private_harmony_scope_rejected");
    }
    // Pass every frame field through; the relay admits and stores unknown fields.
    let body = JSON.stringify(frame);
    if (Buffer.byteLength(body) > activityBodyLimit) {
      // Oversized content must not cost the alert: fall back to the legacy envelope.
      body = JSON.stringify({
        v: frame.v,
        generation: frame.generation,
        sequence: frame.sequence,
        environmentId: frame.environmentId,
        threadId: frame.threadId,
        phase: frame.phase,
        updatedAt: frame.updatedAt,
      });
    }
    const time = String(now());
    if (!/^[0-9]{13}$/.test(time) || Buffer.byteLength(body) > activityBodyLimit) {
      throw new Error("private_harmony_event_rejected");
    }
    const mac = privateHarmonyMac(key, signatureDomain, time, body);
    try {
      const response = await deliver(url, {
        signal,
        method: "POST",
        redirect: "error",
        credentials: "omit",
        headers: {
          "Content-Type": "application/json",
          "X-T3-Source-Time": time,
          "X-T3-Source-Mac": mac,
        },
        body,
      });
      await assertReceipt(response);
    } catch {
      // Do not retain upstream headers, bodies, per-install binding, or URLs in errors.
      // The caller fences the generation on any failure; no automatic retries.
      throw new Error("private_harmony_transport_failed");
    }
  };
}
