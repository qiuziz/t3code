import * as Context from "effect/Context";
import * as DateTime from "effect/DateTime";
import * as Effect from "effect/Effect";
import * as Layer from "effect/Layer";
import * as Option from "effect/Option";
import * as Redacted from "effect/Redacted";
import * as Schema from "effect/Schema";
import * as HttpClient from "effect/http/HttpClient";
import * as HttpClientRequest from "effect/http/HttpClientRequest";

import * as RelayConfiguration from "../Config.ts";
import * as AgcPushJwtSigner from "./AgcPushJwtSigner.ts";

const AGC_HTTP_STAGE_TIMEOUT = "10 seconds";
const DEFAULT_TOKEN_URI = "https://oauth-login.cloud.huawei.com/oauth2/v3/token";

const ServiceAccount = Schema.Struct({
  key_id: Schema.NonEmptyString,
  private_key: Schema.NonEmptyString,
  sub_account: Schema.NonEmptyString,
  token_uri: Schema.optional(Schema.NonEmptyString),
  project_id: Schema.optional(Schema.NonEmptyString),
});
const decodeServiceAccount = Schema.decodeUnknownOption(Schema.fromJsonString(ServiceAccount));
const encodeJson = Schema.encodeSync(Schema.fromJsonString(Schema.Unknown));
const decodeSendResponse = Schema.decodeUnknownOption(
  Schema.Struct({
    code: Schema.optional(Schema.Union([Schema.String, Schema.Number])),
    msg: Schema.optional(Schema.String),
  }),
);

export class AgcPushClientError extends Schema.TaggedError<AgcPushClientError>()("AgcPushClientError", {
  operation: Schema.Literals(["configuration", "authorize", "send"]),
  status: Schema.NullOr(Schema.Number),
  code: Schema.optional(Schema.NullOr(Schema.String)),
  cause: Schema.optional(Schema.Defect()),
}) {
  override get message() {
    const code = this.code ? ` code=${this.code}` : "";
    return `AGC Push ${this.operation} failed${this.status === null ? "" : ` (${this.status})`}${code}.`;
  }
}

export class AgcPushClient extends Context.Service<
  AgcPushClient,
  {
    readonly send: (input: {
      readonly token: string;
      readonly title: string | null;
      readonly body: string | null;
      readonly data: Readonly<Record<string, string>>;
      readonly alert: boolean;
      /** When true, marks the request as an AGC test message (separate daily quota). */
      readonly testMessage?: boolean;
      /** Alert-only: false routes foreground delivery to receiveMessage instead of system UI. */
      readonly foregroundShow?: boolean;
    }) => Effect.Effect<{ readonly unregistered: boolean }, AgcPushClientError>;
  }
>()("t3code-relay/agentActivity/AgcPushClient") {}

const make = Effect.gen(function* () {
  const config = yield* RelayConfiguration.RelayConfiguration;
  const signer = yield* AgcPushJwtSigner.AgcPushJwtSigner;
  const client = yield* HttpClient.HttpClient;
  const account = config.agcPushServiceAccount
    ? decodeServiceAccount(Redacted.value(config.agcPushServiceAccount))
    : Option.none();
  const projectId =
    (Option.isSome(account) ? account.value.project_id : undefined) ?? config.agcPushProjectId ?? null;

  const authorize = Effect.gen(function* () {
    if (Option.isNone(account) || !projectId)
      return yield* new AgcPushClientError({ operation: "configuration", status: null });
    const now = yield* DateTime.now;
    return yield* signer
      .sign({
        privateKey: account.value.private_key,
        keyId: account.value.key_id,
        subAccount: account.value.sub_account,
        tokenUri: account.value.token_uri ?? DEFAULT_TOKEN_URI,
        issuedAt: Math.floor(now.epochMilliseconds / 1000),
      })
      .pipe(
        Effect.mapError(
          (cause) => new AgcPushClientError({ operation: "authorize", status: null, cause }),
        ),
      );
  });
  const [jwt, invalidateJwt] = yield* Effect.cachedInvalidateWithTTL(authorize, "50 minutes");

  return AgcPushClient.of({
    send: Effect.fn("relay.agc_push.send")(function* (input) {
      if (Option.isNone(account) || !projectId)
        return yield* new AgcPushClientError({ operation: "configuration", status: null });
      const bearer = yield* jwt.pipe(Effect.tapError(() => invalidateJwt));
      const dataJson = encodeJson(input.data);
      const pushType = input.alert ? "0" : "6";
      const notification =
        input.alert
          ? {
              // 待 AGC 生效：控制台已申请 IM+WORK 自分类（约 3 个工作日）。获批前仍发 IM，
              // 系统可能降为 MARKETING（无锁屏明文）；获批后保持 IM/WORK，勿用 MARKETING。
              category: "IM",
              title: input.title ?? "T3 Code",
              body: input.body ?? "",
              clickAction: { actionType: 0 },
              data: dataJson,
              ...(input.foregroundShow === undefined
                ? {}
                : { foregroundShow: input.foregroundShow }),
            }
          : null;
      const payload = notification ? { notification } : { data: dataJson };
      const pushOptions =
        input.testMessage === true ? { testMessage: true as const } : undefined;
      const response = yield* HttpClientRequest.post(
        `https://push-api.cloud.huawei.com/v3/${encodeURIComponent(projectId)}/messages:send`,
      ).pipe(
        HttpClientRequest.setHeader("Authorization", `Bearer ${bearer}`),
        HttpClientRequest.setHeader("push-type", pushType),
        HttpClientRequest.setHeader("Content-Type", "application/json"),
        HttpClientRequest.bodyJson({
          payload,
          target: { token: [input.token] },
          ...(pushOptions ? { pushOptions } : {}),
        }),
        Effect.flatMap(client.execute),
        Effect.timeout(AGC_HTTP_STAGE_TIMEOUT),
        Effect.mapError((cause) => new AgcPushClientError({ operation: "send", status: null, cause })),
      );
      if (response.status === 401) {
        yield* invalidateJwt;
        return yield* new AgcPushClientError({ operation: "authorize", status: 401 });
      }
      const body = yield* response.json.pipe(
        Effect.timeout(AGC_HTTP_STAGE_TIMEOUT),
        Effect.mapError(
          (cause) => new AgcPushClientError({ operation: "send", status: response.status, cause }),
        ),
      );
      const decoded = decodeSendResponse(body);
      const code = Option.isSome(decoded)
        ? decoded.value.code === undefined
          ? null
          : String(decoded.value.code)
        : null;
      // Huawei success codes commonly include 80000000.
      if (response.status >= 200 && response.status < 300 && (code === null || code === "80000000")) {
        return { unregistered: false };
      }
      // Token invalid / unregistered style codes (documented family 8030xxxx).
      // 80200001 is Authentication Error (developer/SA auth), not an unregistered token.
      const unregistered =
        code === "80300007" ||
        code === "80300002" ||
        /unregistered|invalid.?token|token.*(not|invalid)/i.test(
          Option.isSome(decoded) ? (decoded.value.msg ?? "") : "",
        );
      if (unregistered) return { unregistered: true };
      return yield* new AgcPushClientError({
        operation: "send",
        status: response.status,
        code,
      });
    }),
  });
});

export const layer = Layer.effect(AgcPushClient, make);
