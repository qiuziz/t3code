import util from '@ohos.util';

const textEncoder: util.TextEncoder = new util.TextEncoder();
const base64Helper: util.Base64Helper = new util.Base64Helper();

/** Standard Base64 alphabet; URL-safe form drops padding and maps +/ to -_. */
export function base64UrlEncode(bytes: Uint8Array): string {
  const standard: string = base64Helper.encodeToStringSync(bytes);
  return standard.replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/g, '');
}

export function base64UrlEncodeUtf8(text: string): string {
  return base64UrlEncode(textEncoder.encodeInto(text));
}

function paddingLength(text: string): number {
  if (text.endsWith('==')) {
    return 2;
  }
  if (text.endsWith('=')) {
    return 1;
  }
  return 0;
}

export function base64UrlDecode(text: string): Uint8Array {
  const trimmed: string = text.trim();
  if (trimmed.length === 0) {
    return new Uint8Array(0);
  }
  const padCount: number = paddingLength(trimmed);
  const standard: string =
    trimmed.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat(padCount);
  return base64Helper.decodeSync(standard);
}

