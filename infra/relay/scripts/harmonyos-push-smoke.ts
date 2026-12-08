// @effect-diagnostics nodeBuiltinImport:off - This developer command reads local credential files.
import * as NodeFSP from "node:fs/promises";
import * as NodeRuntime from "@effect/platform-node/NodeRuntime";
import * as Effect from "effect/Effect";
import * as Layer from "effect/Layer";
import * as Redacted from "effect/Redacted";
import * as Schema from "effect/Schema";
import * as FetchHttpClient from "effect/http/FetchHttpClient";

import * as RelayConfiguration from "../src/Config.ts";
import * as WebCrypto from "../src/WebCrypto.ts";
import * as AgcPushJwtSigner from "../src/agentActivity/AgcPushJwtSigner.ts";
import * as AgcPushClient from "../src/agentActivity/AgcPushClient.ts";

const Device = Schema.Struct({
  token: Schema.NonEmptyString,
  deviceId: Schema.optional(Schema.NonEmptyString),
});
const decodeDevice = Schema.decodeUnknownEffect(Schema.fromJsonString(Device));

class SmokeUsageError extends Schema.TaggedError<SmokeUsageError>()("SmokeUsageError", {}) {
  override get message() {
    return "Usage: bun scripts/harmonyos-push-smoke.ts <agc-service-account.json> <device.json> <projectId> [title] [body]";
  }
}

class SmokeCredentialReadError extends Schema.TaggedError<SmokeCredentialReadError>()(
  "SmokeCredentialReadError",
  { cause: Schema.Defect() },
) {
  override get message() {
    return "Could not read AGC service-account file.";
  }
}

class SmokeDeviceReadError extends Schema.TaggedError<SmokeDeviceReadError>()("SmokeDeviceReadError", {
  cause: Schema.Defect(),
}) {
  override get message() {
    return "Could not read device file.";
  }
}

const main = Effect.gen(function* () {
  const [credentialPath, devicePath, projectId, titleArg, bodyArg] = process.argv.slice(2);
  if (!credentialPath || !devicePath || !projectId) return yield* new SmokeUsageError({});
  const credentials = yield* Effect.tryPromise({
    try: () => NodeFSP.readFile(credentialPath, "utf8"),
    catch: (cause) => new SmokeCredentialReadError({ cause }),
  });
  const device = yield* Effect.tryPromise({
    try: () => NodeFSP.readFile(devicePath, "utf8"),
    catch: (cause) => new SmokeDeviceReadError({ cause }),
  }).pipe(Effect.flatMap(decodeDevice));

  const config: RelayConfiguration.RelayConfiguration["Service"] = {
    relayIssuer: "http://localhost",
    agcPushServiceAccount: Redacted.make(credentials),
    agcPushProjectId: projectId,
    apns: null,
    clerkSecretKey: Redacted.make(""),
    clerkPublishableKey: "",
    clerkJwtAudience: "",
    apnsDeliveryJobSigningSecret: Redacted.make(""),
    cloudMintPrivateKey: Redacted.make(""),
    cloudMintPublicKey: "",
    managedEndpointBaseDomain: undefined,
    managedEndpointNamespace: undefined,
  };

  const title = titleArg ?? "T3 Code";
  const body = bodyArg ?? "HarmonyOS Push smoke test";
  const layer = AgcPushClient.layer.pipe(
    Layer.provide(AgcPushJwtSigner.layer),
    Layer.provide(Layer.succeed(WebCrypto.WebCrypto, { subtle: globalThis.crypto.subtle })),
    Layer.provide(RelayConfiguration.layer(config)),
    Layer.provide(FetchHttpClient.layer),
  );

  const result = yield* AgcPushClient.AgcPushClient.pipe(
    Effect.flatMap((client) =>
      client.send({
        token: device.token,
        title,
        body,
        alert: true,
        // 待 AGC 生效：category 由 AgcPushClient 固定为 IM（获批后可用 WORK/IM，勿 MARKETING）
        testMessage: true,
        data: {
          t3_kind: "smoke",
          device_id: device.deviceId ?? "smoke-device",
        },
      }),
    ),
    Effect.provide(layer),
  );
  yield* Effect.logInfo(
    result.unregistered
      ? "AGC Push accepted request but token is unregistered"
      : "AGC Push send succeeded",
  );
});

NodeRuntime.runMain(main);
