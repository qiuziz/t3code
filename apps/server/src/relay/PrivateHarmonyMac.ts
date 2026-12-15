import * as NodeCrypto from "@effect/platform-node/NodeCrypto";
import * as Mac from "effect/crypto/Mac";
import * as Effect from "effect/Effect";
import * as Hex from "effect/encoding/Hex";

export function privateHarmonyMac(
  sourceKey: Uint8Array,
  domain: string,
  time: string,
  body: string,
): string {
  const payload = new TextEncoder().encode(`${domain}${time}\n${body}`);
  return Effect.gen(function* () {
    const mac = yield* Mac.Mac;
    const key = yield* Mac.key(Mac.hmacSha256, sourceKey);
    return Hex.encode(yield* mac.sign(key, payload));
  }).pipe(Effect.provide(NodeCrypto.layerMac), Effect.runSync);
}
