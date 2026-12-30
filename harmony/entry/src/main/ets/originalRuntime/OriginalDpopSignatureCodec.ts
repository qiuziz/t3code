// NATIVE-31: convert Harmony DER ECDSA signatures to and from the raw r‖s pair iOS returns
// (T3DpopKeys.swift:16-19). SignatureUtils needs API 20; this app targets API 13.

function trimInteger(bytes: Uint8Array, start: number, end: number): Uint8Array {
  let i = start;
  while (i < end - 1 && bytes[i] === 0) {
    i += 1;
  }
  return bytes.slice(i, end);
}

/** DER SEQUENCE { INTEGER r, INTEGER s } -> fixed 64-byte r‖s. Throws on malformed input. */
export function derSignatureToRaw(der: Uint8Array): Uint8Array {
  let offset = 0;
  const fail = (): Error => new Error("Malformed ECDSA signature.");
  if (der.length < 8 || der[offset++] !== 0x30) throw fail();
  let seqLen = der[offset++];
  if (seqLen >= 0x80) {
    const count = seqLen & 0x7f;
    if (count === 0 || count > 2) throw fail();
    seqLen = 0;
    for (let i = 0; i < count; i++) {
      seqLen = (seqLen << 8) | der[offset++];
    }
  }
  if (offset + seqLen !== der.length) throw fail();
  const readInteger = (): Uint8Array => {
    if (offset >= der.length || der[offset++] !== 0x02) throw fail();
    const len = der[offset++];
    if (len === undefined || len === 0 || len >= 0x80 || offset + len > der.length) throw fail();
    const value = trimInteger(der, offset, offset + len);
    offset += len;
    if (value.length > 32) throw fail();
    const out = new Uint8Array(32);
    out.set(value, 32 - value.length);
    return out;
  };
  const r = readInteger();
  const s = readInteger();
  if (offset !== der.length) throw fail();
  const raw = new Uint8Array(64);
  raw.set(r, 0);
  raw.set(s, 32);
  return raw;
}

function derInteger(value: Uint8Array): Uint8Array {
  const trimmed = trimInteger(value, 0, value.length);
  const pad = (trimmed[0] & 0x80) !== 0;
  const out = new Uint8Array(2 + trimmed.length + (pad ? 1 : 0));
  out[0] = 0x02;
  out[1] = trimmed.length + (pad ? 1 : 0);
  out.set(trimmed, pad ? 3 : 2);
  return out;
}

/** Fixed 64-byte r‖s -> DER SEQUENCE { INTEGER r, INTEGER s }. */
export function rawSignatureToDer(raw: Uint8Array): Uint8Array {
  if (raw.length !== 64) throw new Error("A raw ES256 signature is 64 bytes.");
  const r = derInteger(raw.slice(0, 32));
  const s = derInteger(raw.slice(32, 64));
  const body = r.length + s.length;
  if (body >= 0x80) throw new Error("Malformed ECDSA signature.");
  const out = new Uint8Array(2 + body);
  out[0] = 0x30;
  out[1] = body;
  out.set(r, 2);
  out.set(s, 2 + r.length);
  return out;
}

/** Big-endian 32-byte scalar, left padded. */
export function bigintToFixed32(value: bigint): Uint8Array {
  const out = new Uint8Array(32);
  let v = value;
  for (let i = 31; i >= 0; i--) {
    out[i] = Number(v & 0xffn);
    v >>= 8n;
  }
  if (v !== 0n) throw new Error("DPoP key coordinate exceeds 32 bytes.");
  return out;
}

export function bytesToBigint(bytes: Uint8Array): bigint {
  let v = 0n;
  for (let i = 0; i < bytes.length; i++) {
    v = (v << 8n) | BigInt(bytes[i]);
  }
  return v;
}
