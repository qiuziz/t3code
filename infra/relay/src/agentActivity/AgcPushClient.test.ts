import { describe, expect, it } from "@effect/vitest";
import * as Effect from "effect/Effect";
import * as Exit from "effect/Exit";
import * as Layer from "effect/Layer";
import * as Redacted from "effect/Redacted";
import * as Schema from "effect/Schema";
import * as HttpClient from "effect/http/HttpClient";
import * as HttpClientRequest from "effect/http/HttpClientRequest";
import * as HttpClientResponse from "effect/http/HttpClientResponse";

import * as RelayConfiguration from "../Config.ts";
import * as WebCrypto from "../WebCrypto.ts";
import * as AgcPushJwtSigner from "./AgcPushJwtSigner.ts";
import * as AgcPushClient from "./AgcPushClient.ts";

const encodeJson = Schema.encodeSync(Schema.fromJsonString(Schema.Unknown));

async function generateServiceAccountJson(): Promise<string> {
  const { privateKey } = await crypto.subtle.generateKey(
    {
      name: "RSA-PSS",
      modulusLength: 2048,
      publicExponent: new Uint8Array([1, 0, 1]),
      hash: "SHA-256",
    },
    true,
    ["sign", "verify"],
  );
  const pkcs8 = await crypto.subtle.exportKey("pkcs8", privateKey);
  const b64 = btoa(String.fromCharCode(...new Uint8Array(pkcs8)));
  const wrapped = b64.match(/.{1,64}/g)?.join("\n") ?? b64;
  return encodeJson({
    key_id: "test-key-id",
    sub_account: "120122479",
    private_key: `-----BEGIN PRIVATE KEY-----\n${wrapped}\n-----END PRIVATE KEY-----\n`,
    token_uri: "https://oauth-login.cloud.huawei.com/oauth2/v3/token",
  });
}

const baseConfig = {
  relayIssuer: "http://localhost",
  apns: null,
  clerkSecretKey: Redacted.make("unused"),
  clerkPublishableKey: "unused",
  clerkJwtAudience: "unused",
  apnsDeliveryJobSigningSecret: Redacted.make("unused"),
  cloudMintPrivateKey: Redacted.make("unused"),
  cloudMintPublicKey: "unused",
  managedEndpointBaseDomain: undefined,
  managedEndpointNamespace: undefined,
} satisfies RelayConfiguration.RelayConfiguration["Service"];

describe("AGC Push client", () => {
  it.effect("fails closed without AGC credentials", () => {
    const http = HttpClient.make(() => Effect.die("unused"));
    return Effect.gen(function* () {
      const client = yield* AgcPushClient.AgcPushClient;
      const exit = yield* Effect.exit(
        client.send({
          token: "tok",
          title: "t",
          body: "b",
          alert: true,
          data: { t3_kind: "smoke" },
        }),
      );
      expect(Exit.isFailure(exit)).toBe(true);
    }).pipe(
      Effect.provide(
        AgcPushClient.layer.pipe(
          Layer.provide(AgcPushJwtSigner.layer),
          Layer.provide(Layer.succeed(WebCrypto.WebCrypto, { subtle: globalThis.crypto.subtle })),
          Layer.provide(Layer.succeed(RelayConfiguration.RelayConfiguration, baseConfig)),
          Layer.provide(Layer.succeed(HttpClient.HttpClient, http)),
        ),
      ),
    );
  });

  it.effect("sends v3 alert when Huawei returns 80000000", () => {
    const requests: HttpClientRequest.HttpClientRequest[] = [];
    return Effect.gen(function* () {
      const account = yield* Effect.promise(() => generateServiceAccountJson());
      const http = HttpClient.make((request) => {
        requests.push(request);
        return Effect.succeed(
          HttpClientResponse.fromWeb(
            request,
            new Response(JSON.stringify({ code: "80000000", msg: "Success" }), { status: 200 }),
          ),
        );
      });
      const result = yield* AgcPushClient.AgcPushClient.pipe(
        Effect.flatMap((client) =>
          client.send({
            token: "device-token",
            title: "Agent finished",
            body: "Thread done",
            alert: true,
            data: { t3_kind: "agent_activity" },
          }),
        ),
        Effect.provide(
          AgcPushClient.layer.pipe(
            Layer.provide(AgcPushJwtSigner.layer),
            Layer.provide(Layer.succeed(WebCrypto.WebCrypto, { subtle: globalThis.crypto.subtle })),
            Layer.provide(
              Layer.succeed(RelayConfiguration.RelayConfiguration, {
                ...baseConfig,
                agcPushServiceAccount: Redacted.make(account),
                agcPushProjectId: "101653523866005927",
              }),
            ),
            Layer.provide(Layer.succeed(HttpClient.HttpClient, http)),
          ),
        ),
      );
      expect(result.unregistered).toBe(false);
      expect(requests[0]?.url).toContain("/v3/101653523866005927/messages:send");
      expect(String(requests[0]?.headers)).toContain("0");
    });
  });

  it.effect("treats 80200001 as auth failure, not unregistered", () => {
    return Effect.gen(function* () {
      const account = yield* Effect.promise(() => generateServiceAccountJson());
      const http = HttpClient.make((request) =>
        Effect.succeed(
          HttpClientResponse.fromWeb(
            request,
            new Response(JSON.stringify({ code: "80200001", msg: "Authentication Error" }), {
              status: 200,
            }),
          ),
        ),
      );
      const result = yield* AgcPushClient.AgcPushClient.pipe(
        Effect.flatMap((client) =>
          client.send({
            token: "device-token",
            title: "x",
            body: "y",
            alert: true,
            data: { t3_kind: "agent_activity" },
          }),
        ),
        Effect.provide(
          AgcPushClient.layer.pipe(
            Layer.provide(AgcPushJwtSigner.layer),
            Layer.provide(Layer.succeed(WebCrypto.WebCrypto, { subtle: globalThis.crypto.subtle })),
            Layer.provide(
              Layer.succeed(RelayConfiguration.RelayConfiguration, {
                ...baseConfig,
                agcPushServiceAccount: Redacted.make(account),
                agcPushProjectId: "101653523866005927",
              }),
            ),
            Layer.provide(Layer.succeed(HttpClient.HttpClient, http)),
          ),
        ),
        Effect.either,
      );
      expect(result._tag).toBe("Left");
      if (result._tag === "Left") {
        expect(result.left).toBeInstanceOf(AgcPushClient.AgcPushClientError);
        expect(result.left.code).toBe("80200001");
      }
    });
  });
});
