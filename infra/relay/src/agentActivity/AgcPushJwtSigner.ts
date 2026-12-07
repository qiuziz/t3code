import * as Context from "effect/Context";
import * as Effect from "effect/Effect";
import * as Layer from "effect/Layer";
import * as Schema from "effect/Schema";

import * as WebCrypto from "../WebCrypto.ts";

const encodeJson = Schema.encodeSync(Schema.fromJsonString(Schema.Unknown));

export class AgcPushJwtSigningError extends Schema.TaggedError<AgcPushJwtSigningError>()(
  "AgcPushJwtSigningError",
  { cause: Schema.Defect() },
) {
  override get message() {
    return "Failed to sign AGC Push service-account JWT.";
  }
}

function base64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replaceAll("+", "-")
    .replaceAll("/", "_")
    .replace(/=+$/, "");
}

export class AgcPushJwtSigner extends Context.Service<
  AgcPushJwtSigner,
  {
    readonly sign: (input: {
      readonly privateKey: string;
      readonly keyId: string;
      readonly subAccount: string;
      readonly tokenUri: string;
      readonly issuedAt: number;
    }) => Effect.Effect<string, AgcPushJwtSigningError>;
  }
>()("t3code-relay/agentActivity/AgcPushJwtSigner") {}

const make = Effect.gen(function* () {
  const { subtle } = yield* WebCrypto.WebCrypto;
  return AgcPushJwtSigner.of({
    sign: Effect.fn("relay.agc_push.jwt")(function* (input) {
      return yield* Effect.tryPromise({
        try: async () => {
          const encoder = new TextEncoder();
          const header = base64Url(
            encoder.encode(encodeJson({ kid: input.keyId, typ: "JWT", alg: "PS256" })),
          );
          const claims = base64Url(
            encoder.encode(
              encodeJson({
                aud: input.tokenUri,
                iss: input.subAccount,
                iat: input.issuedAt,
                exp: input.issuedAt + 3600,
              }),
            ),
          );
          const pem = input.privateKey.replace(/-----[^-]+-----|\s/g, "");
          const key = await subtle.importKey(
            "pkcs8",
            Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
            { name: "RSA-PSS", hash: "SHA-256" },
            false,
            ["sign"],
          );
          const signature = await subtle.sign(
            { name: "RSA-PSS", saltLength: 32 },
            key,
            encoder.encode(`${header}.${claims}`),
          );
          return `${header}.${claims}.${base64Url(new Uint8Array(signature))}`;
        },
        catch: (cause) => new AgcPushJwtSigningError({ cause }),
      });
    }),
  });
});

export const layer = Layer.effect(AgcPushJwtSigner, make);
