import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import util from '@ohos.util';
import { base64UrlEncode } from './Base64Url';

const textEncoder: util.TextEncoder = new util.TextEncoder();

export interface DpopPublicJwk {
  kty: string;
  crv: string;
  x: string;
  y: string;
}

export interface DpopPrivateJwk extends DpopPublicJwk {
  d: string;
}

export interface DpopKeyPair {
  publicJwk: DpopPublicJwk;
  privateJwk: DpopPrivateJwk;
  sign(signingInput: Uint8Array): Promise<Uint8Array>;
}

interface DpopThumbprintFields {
  crv: string;
  kty: string;
  x: string;
  y: string;
}

interface StoredDpopKey {
  priKey: cryptoFramework.PriKey;
  publicJwk: DpopPublicJwk;
  privateJwk: DpopPrivateJwk;
}

function hexToBytes(hex: string): Uint8Array {
  const normalized: string = hex.length % 2 === 1 ? `0${hex}` : hex;
  const length: number = normalized.length / 2;
  const bytes: Uint8Array = new Uint8Array(length);
  for (let index: number = 0; index < length; index++) {
    const byte: number = parseInt(normalized.substring(index * 2, index * 2 + 2), 16);
    bytes[index] = byte;
  }
  return bytes;
}

function bigintToFixedUnsignedBytes(value: bigint, size: number): Uint8Array {
  if (value < 0n) {
    throw new Error('EC coordinate must be non-negative');
  }
  let hex: string = value.toString(16);
  if (hex.length % 2 === 1) {
    hex = `0${hex}`;
  }
  const raw: Uint8Array = hexToBytes(hex);
  if (raw.length > size) {
    throw new Error('EC coordinate exceeds field size');
  }
  const out: Uint8Array = new Uint8Array(size);
  out.set(raw, size - raw.length);
  return out;
}

function readAsyKeyBigInt(
  key: cryptoFramework.PubKey | cryptoFramework.PriKey,
  item: cryptoFramework.AsyKeySpecItem,
): bigint {
  const value: bigint | string | number = key.getAsyKeySpec(item);
  if (typeof value === 'bigint') {
    return value;
  }
  if (typeof value === 'number') {
    return BigInt(value);
  }
  throw new Error('Unexpected asymmetric key scalar type');
}

function coordinateBase64Url(
  key: cryptoFramework.PubKey,
  item: cryptoFramework.AsyKeySpecItem,
): string {
  const scalar: bigint = readAsyKeyBigInt(key, item);
  return base64UrlEncode(bigintToFixedUnsignedBytes(scalar, 32));
}

/** RFC 7638: JSON member order crv,kty,x,y must stay fixed for thumbprint. */
function dpopThumbprintJson(publicJwk: DpopPublicJwk): string {
  const fields: DpopThumbprintFields = {
    crv: publicJwk.crv,
    kty: publicJwk.kty,
    x: publicJwk.x,
    y: publicJwk.y,
  };
  return JSON.stringify(fields);
}

async function digestSha256(bytes: Uint8Array): Promise<Uint8Array> {
  const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
  md.updateSync({ data: bytes });
  const digest: cryptoFramework.DataBlob = md.digestSync();
  return digest.data;
}

export async function sha256(bytes: Uint8Array): Promise<Uint8Array> {
  return digestSha256(bytes);
}

export async function sha256Base64Url(bytes: Uint8Array): Promise<string> {
  const digest: Uint8Array = await digestSha256(bytes);
  return base64UrlEncode(digest);
}

export function randomUuidV4(): string {
  const random: cryptoFramework.Random = cryptoFramework.createRandom();
  const blob: cryptoFramework.DataBlob = random.generateRandomSync(16);
  const bytes: Uint8Array = blob.data;
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  const hexDigits: string = '0123456789abcdef';
  let hex: string = '';
  for (let index: number = 0; index < bytes.length; index++) {
    const byte: number = bytes[index];
    hex += hexDigits.charAt((byte >> 4) & 0x0f);
    hex += hexDigits.charAt(byte & 0x0f);
  }
  return `${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-` +
    `${hex.substring(16, 20)}-${hex.substring(20, 32)}`;
}

/** ASN.1 ECDSA signature: strip outer SEQUENCE and two INTEGERs into 64-byte r||s. */
export function derToRawRs(der: Uint8Array): Uint8Array {
  if (der.length < 8 || der[0] !== 0x30) {
    throw new Error('Invalid ECDSA DER signature');
  }
  let seqContentStart: number = 2;
  let seqContentLength: number = der[1];
  if (der[1] & 0x80) {
    const lenBytes: number = der[1] & 0x7f;
    if (lenBytes < 1 || lenBytes > 4) {
      throw new Error('Invalid ECDSA DER signature');
    }
    seqContentLength = 0;
    for (let index: number = 0; index < lenBytes; index++) {
      seqContentLength = (seqContentLength << 8) | der[2 + index];
    }
    seqContentStart = 2 + lenBytes;
  }
  let offset: number = seqContentStart;
  const seqEnd: number = seqContentStart + seqContentLength;
  if (seqEnd > der.length) {
    throw new Error('Invalid ECDSA DER signature');
  }
  if (der[offset] !== 0x02) {
    throw new Error('Invalid ECDSA DER signature');
  }
  const rLength: number = der[offset + 1];
  let rStart: number = offset + 2;
  let rBytes: Uint8Array = der.subarray(rStart, rStart + rLength);
  offset = rStart + rLength;
  if (offset >= seqEnd || der[offset] !== 0x02) {
    throw new Error('Invalid ECDSA DER signature');
  }
  const sLength: number = der[offset + 1];
  let sStart: number = offset + 2;
  let sBytes: Uint8Array = der.subarray(sStart, sStart + sLength);
  while (rBytes.length > 32 && rBytes[0] === 0) {
    rBytes = rBytes.subarray(1);
  }
  while (sBytes.length > 32 && sBytes[0] === 0) {
    sBytes = sBytes.subarray(1);
  }
  if (rBytes.length > 32 || sBytes.length > 32) {
    throw new Error('Invalid ECDSA coordinate size in DER signature');
  }
  const raw: Uint8Array = new Uint8Array(64);
  raw.set(rBytes, 32 - rBytes.length);
  raw.set(sBytes, 64 - sBytes.length);
  return raw;
}

async function signRawEs256(
  priKey: cryptoFramework.PriKey,
  signingInput: Uint8Array,
): Promise<Uint8Array> {
  const signer: cryptoFramework.Sign = cryptoFramework.createSign('ES256');
  await signer.init(priKey);
  signer.updateSync({ data: signingInput });
  const derBlob: cryptoFramework.DataBlob = await signer.sign(null);
  return derToRawRs(derBlob.data);
}

function publicJwkFromPubKey(pubKey: cryptoFramework.PubKey): DpopPublicJwk {
  return {
    kty: 'EC',
    crv: 'P-256',
    x: coordinateBase64Url(pubKey, cryptoFramework.AsyKeySpecItem.ECC_PK_X_BN),
    y: coordinateBase64Url(pubKey, cryptoFramework.AsyKeySpecItem.ECC_PK_Y_BN),
  };
}

function privateJwkFromKeys(
  pubKey: cryptoFramework.PubKey,
  priKey: cryptoFramework.PriKey,
  publicJwk: DpopPublicJwk,
): DpopPrivateJwk {
  const dScalar: bigint = readAsyKeyBigInt(priKey, cryptoFramework.AsyKeySpecItem.ECC_SK_BN);
  return {
    kty: publicJwk.kty,
    crv: publicJwk.crv,
    x: publicJwk.x,
    y: publicJwk.y,
    d: base64UrlEncode(bigintToFixedUnsignedBytes(dScalar, 32)),
  };
}

async function generateStoredDpopKey(): Promise<StoredDpopKey> {
  const generator: cryptoFramework.AsyKeyGenerator = cryptoFramework.createAsyKeyGenerator('ECC256');
  const keyPair: cryptoFramework.KeyPair = await generator.generateKeyPair();
  const publicJwk: DpopPublicJwk = publicJwkFromPubKey(keyPair.pubKey);
  const privateJwk: DpopPrivateJwk =
    privateJwkFromKeys(keyPair.pubKey, keyPair.priKey, publicJwk);
  return {
    priKey: keyPair.priKey,
    publicJwk: publicJwk,
    privateJwk: privateJwk,
  };
}

/** ArkTS rejects a function-valued object literal, so the pair is a class. */
class GeneratedDpopKeyPair implements DpopKeyPair {
  publicJwk: DpopPublicJwk;
  privateJwk: DpopPrivateJwk;
  private readonly priKey: cryptoFramework.PriKey;

  constructor(publicJwk: DpopPublicJwk, privateJwk: DpopPrivateJwk, priKey: cryptoFramework.PriKey) {
    this.publicJwk = publicJwk;
    this.privateJwk = privateJwk;
    this.priKey = priKey;
  }

  sign(signingInput: Uint8Array): Promise<Uint8Array> {
    return signRawEs256(this.priKey, signingInput);
  }
}

export async function generateDpopKeyPair(): Promise<DpopKeyPair> {
  const stored: StoredDpopKey = await generateStoredDpopKey();
  return new GeneratedDpopKeyPair(stored.publicJwk, stored.privateJwk, stored.priKey);
}

export async function dpopThumbprint(publicJwk: DpopPublicJwk): Promise<string> {
  const encoded: Uint8Array = textEncoder.encodeInto(dpopThumbprintJson(publicJwk));
  return sha256Base64Url(encoded);
}

