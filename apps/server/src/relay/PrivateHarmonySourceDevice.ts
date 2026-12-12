import { createHmac } from "node:crypto";

const signatureDomain = "T3 private Harmony source device v1\n";
const sourceDevicePath = "/v1/pilot/source-device";

export async function registerPrivateHarmonySourceDevice(input: {
  readonly origin: string;
  readonly ownerId: string;
  readonly environmentId: string;
  readonly issuer: string;
  readonly installationId: string;
  readonly binder: string;
  readonly pushToken: string;
  readonly sourceKey: Uint8Array;
  readonly fetch?: typeof fetch;
  readonly now?: () => number;
}): Promise<void> {
  const origin = new URL(input.origin);
  if (
    origin.protocol !== "https:" ||
    origin.username ||
    origin.password ||
    origin.href !== origin.origin + "/" ||
    input.sourceKey.length !== 32 ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(input.ownerId) ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(input.environmentId) ||
    !/^[A-Za-z0-9_-]{1,128}$/.test(input.installationId) ||
    !/^[A-Za-z0-9_-]{43}$/.test(input.binder) ||
    input.pushToken.length < 16 ||
    input.pushToken.length > 2048
  ) {
    throw new Error("private_harmony_device_rejected");
  }
  const body = JSON.stringify({
    ownerId: input.ownerId,
    environmentId: input.environmentId,
    installationId: input.installationId,
    issuer: input.issuer,
    binder: input.binder,
    pushToken: input.pushToken,
  });
  const time = String((input.now ?? Date.now)());
  if (!/^[0-9]{13}$/.test(time) || Buffer.byteLength(body) > 4096) {
    throw new Error("private_harmony_device_rejected");
  }
  const mac = createHmac("sha256", Buffer.from(input.sourceKey))
    .update(signatureDomain)
    .update(time)
    .update("\n")
    .update(body)
    .digest("hex");
  const url = new URL(sourceDevicePath, origin).href;
  const deliver = input.fetch ?? globalThis.fetch;
  const response = await deliver(url, {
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
  if (response.status !== 200) {
    void response.body?.cancel().catch(() => {});
    throw new Error("private_harmony_device_transport_failed");
  }
  const text = await response.text();
  const value: unknown = JSON.parse(text);
  if (
    !value ||
    typeof value !== "object" ||
    Array.isArray(value) ||
    !("deviceGrant" in value) ||
    typeof (value as { deviceGrant: unknown }).deviceGrant !== "string"
  ) {
    throw new Error("private_harmony_device_transport_failed");
  }
}
