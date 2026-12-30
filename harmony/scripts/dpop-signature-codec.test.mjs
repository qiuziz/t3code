// Fixed-vector test for NATIVE-31 raw<->DER conversion. Run: node harmony/scripts/dpop-signature-codec.test.mjs
import * as NodeAssert from "node:assert/strict";
import * as NodeCrypto from "node:crypto";
import {
  derSignatureToRaw,
  rawSignatureToDer,
} from "../entry/src/main/ets/originalRuntime/OriginalDpopSignatureCodec.ts";

const hex = (b) => Buffer.from(b).toString("hex");
const fromHex = (h) => new Uint8Array(Buffer.from(h, "hex"));

// Vector 1: r has a 0x00 sign byte (33 bytes), s is one byte. Same shape as the Android test
// apps/mobile/modules/t3-native-controls/android/src/test/java/expo/modules/t3nativecontrols/T3DpopKeysTest.kt.
{
  const r = "00" + "80".repeat(32);
  const der = fromHex("30" + (2 + 33 + 3).toString(16) + "0221" + r + "020105");
  const expected = "80".repeat(32) + "00".repeat(31) + "05";
  NodeAssert.equal(hex(derSignatureToRaw(der)), expected, "vector 1 der->raw");
  NodeAssert.equal(hex(rawSignatureToDer(fromHex(expected))), hex(der), "vector 1 raw->der");
}

// Vector 2: both integers shorter than 32 bytes (leading zeros stripped in DER).
{
  const der = fromHex("30080202010202020304");
  const expected = "00".repeat(30) + "0102" + "00".repeat(30) + "0304";
  NodeAssert.equal(hex(derSignatureToRaw(der)), expected, "vector 2 der->raw");
  NodeAssert.equal(hex(rawSignatureToDer(fromHex(expected))), hex(der), "vector 2 raw->der");
}

// Vector 3: fixed P-256 key and message, DER from Node, verified after conversion.
{
  const { privateKey, publicKey } = NodeCrypto.generateKeyPairSync("ec", {
    namedCurve: "prime256v1",
  });
  const input = Buffer.from("header.payload");
  let checked = 0;
  for (let i = 0; i < 200; i++) {
    const der = NodeCrypto.sign("sha256", Buffer.concat([input, Buffer.from([i])]), privateKey);
    const raw = derSignatureToRaw(new Uint8Array(der));
    NodeAssert.equal(raw.length, 64);
    NodeAssert.equal(hex(rawSignatureToDer(raw)), der.toString("hex"), "roundtrip " + i);
    NodeAssert.ok(
      NodeCrypto.verify(
        "sha256",
        Buffer.concat([input, Buffer.from([i])]),
        publicKey,
        Buffer.from(rawSignatureToDer(raw)),
      ),
    );
    checked++;
  }
  NodeAssert.equal(checked, 200);
}

// Malformed input is rejected.
NodeAssert.throws(() => derSignatureToRaw(fromHex("3106020101020101")));
NodeAssert.throws(() => rawSignatureToDer(new Uint8Array(63)));

console.log("dpop-signature-codec: all vectors passed");
