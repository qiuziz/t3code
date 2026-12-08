import { zlib } from '@kit.BasicServicesKit';
import { util } from '@kit.ArkTS';

/** Mirrors packages/client-runtime `boundedZip` limits. */
export const ARCHIVE_MAX_BYTES: number = 50 * 1024 * 1024;
export const ARCHIVE_ENTRY_MAX_BYTES: number = 10 * 1024 * 1024;
export const ARCHIVE_MAX_ENTRIES: number = 2048;
const ARCHIVE_MAX_RATIO: number = 200;
const MAX_PATH_LENGTH: number = 1024;

const SIG_EOCD: number = 0x06054b50;
const SIG_CENTRAL: number = 0x02014b50;
const SIG_LOCAL: number = 0x04034b50;
const SIG_ZIP64_EOCD: number = 0x06064b50;
const SIG_ZIP64_LOCATOR: number = 0x07064b50;

const ZLIB_BUF_ERROR: number = -5;
const METHOD_STORED: number = 0;
const METHOD_DEFLATE: number = 8;
const FLAG_ENCRYPTED: number = 0x0001;
const FLAG_UTF8_NAME: number = 0x0800;

const CP437_HIGH_BYTES: string =
  'ÇüéâäàåçêëèïîìÄÅÉæÆôöòûùÿÖÜ¢£¥₧ƒ' +
  'áíóúñÑªº¿⌐¬½¼¡«»░▒▓│┤╡╢╖╕╣║╗╝╜╛┐' +
  '└┴┬├─┼╞╟╚╔╩╦╠═╬╧╨╤╥╙╘╒╓╫╪┘┌█▄▌▐▀' +
  'αßΓπΣσµτΦΘΩδ∞φε∩≡±≥≤⌠⌡÷≈°∙·√ⁿ²■\u00a0';

/** Stable failure codes; UI maps them to iOS copy via `zipErrorText`. */
export type ZipErrorCode = 'file-too-large' | 'archive-too-many-entries' | 'archive-path-too-long' |
  'archive-expanded-too-large' | 'zip-unreadable' | 'zip64-unsupported' | 'zip-directory-damaged' |
  'entry-encrypted' | 'entry-unsupported-compression' | 'entry-damaged';

export class ZipReadError extends Error {
  code: ZipErrorCode;

  constructor(code: ZipErrorCode) {
    super(code);
    this.code = code;
  }
}

export function zipErrorText(code: string): string {
  if (code === 'file-too-large') {
    return 'Preview limited to files under 50 MB.';
  }
  if (code === 'archive-too-many-entries') {
    return 'This archive contains more than 2,048 entries.';
  }
  if (code === 'archive-path-too-long') {
    return 'An archive path is too long to preview.';
  }
  if (code === 'archive-expanded-too-large') {
    return 'The expanded archive exceeds the preview size or compression ratio limit.';
  }
  if (code === 'zip64-unsupported') {
    return 'Unsupported ZIP64 directory.';
  }
  if (code === 'zip-directory-damaged') {
    return 'This ZIP directory is damaged.';
  }
  if (code === 'entry-encrypted') {
    return 'This file is encrypted inside the ZIP.';
  }
  if (code === 'entry-unsupported-compression') {
    return 'This file uses a compression method that cannot be previewed here.';
  }
  if (code === 'entry-damaged') {
    return 'This file is damaged inside the ZIP.';
  }
  return 'This is not a readable ZIP archive.';
}

export interface ZipEntryInfo {
  path: string;
  name: string;
  isDirectory: boolean;
  /** Uncompressed size from the central directory. */
  sizeBytes: number;
  compressedSize: number;
  method: number;
  flags: number;
  localHeaderOffset: number;
}

interface DirectoryLocation {
  count: number;
  size: number;
  offset: number;
  end: number;
}

function findEndOfCentralDirectory(view: DataView, length: number): DirectoryLocation {
  const lowest: number = Math.max(0, length - 65557);
  for (let offset: number = length - 22; offset >= lowest; offset--) {
    if (view.getUint32(offset, true) !== SIG_EOCD) {
      continue;
    }
    const commentLength: number = view.getUint16(offset + 20, true);
    if (offset + 22 + commentLength !== length) {
      continue;
    }
    const count: number = view.getUint16(offset + 10, true);
    const size: number = view.getUint32(offset + 12, true);
    const directoryOffset: number = view.getUint32(offset + 16, true);
    const zip64Marker: boolean = count === 0xffff || size === 0xffffffff || directoryOffset === 0xffffffff ||
      view.getUint16(offset + 4, true) === 0xffff || view.getUint16(offset + 6, true) === 0xffff;
    if (zip64Marker) {
      const locator: number = offset - 20;
      if (locator >= 0 && view.getUint32(locator, true) === SIG_ZIP64_LOCATOR) {
        throw new ZipReadError('zip64-unsupported');
      }
      throw new ZipReadError('zip64-unsupported');
    }
    if (directoryOffset + size > offset) {
      throw new ZipReadError('zip-directory-damaged');
    }
    return { count: count, size: size, offset: directoryOffset, end: offset };
  }
  // A zip64 end record without a readable classic EOCD (bounded scan of the tail).
  for (let offset: number = length - 4; offset >= Math.max(0, length - 65557 - 76); offset--) {
    const signature: number = view.getUint32(offset, true);
    if (signature === SIG_ZIP64_EOCD) {
      throw new ZipReadError('zip64-unsupported');
    }
  }
  throw new ZipReadError('zip-unreadable');
}

function decodeName(bytes: Uint8Array, utf8Flag: boolean): string {
  try {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: true, ignoreBOM: true });
    return decoder.decodeWithStream(bytes, { stream: false });
  } catch (_caught) {
    if (utf8Flag) {
      const loose: util.TextDecoder = util.TextDecoder.create('utf-8');
      return loose.decodeWithStream(bytes, { stream: false });
    }
  }
  let out: string = '';
  for (let i: number = 0; i < bytes.length; i++) {
    const byte: number = bytes[i];
    out += byte < 128 ? String.fromCharCode(byte) : CP437_HIGH_BYTES.charAt(byte - 128);
  }
  return out;
}

function baseName(path: string): string {
  const trimmed: string = path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  const slash: number = trimmed.lastIndexOf('/');
  return slash < 0 ? trimmed : trimmed.substring(slash + 1);
}

/** Lists central-directory entries without inflating anything. */
export function listZipEntries(buffer: ArrayBuffer): ZipEntryInfo[] {
  if (buffer.byteLength > ARCHIVE_MAX_BYTES) {
    throw new ZipReadError('file-too-large');
  }
  const view: DataView = new DataView(buffer);
  const bytes: Uint8Array = new Uint8Array(buffer);
  const directory: DirectoryLocation = findEndOfCentralDirectory(view, buffer.byteLength);
  if (directory.count > ARCHIVE_MAX_ENTRIES) {
    throw new ZipReadError('archive-too-many-entries');
  }
  const entries: ZipEntryInfo[] = [];
  let offset: number = directory.offset;
  let records: number = 0;
  const directoryEnd: number = directory.offset + directory.size;
  while (offset < directoryEnd) {
    if (offset + 46 > directoryEnd || view.getUint32(offset, true) !== SIG_CENTRAL) {
      throw new ZipReadError('zip-directory-damaged');
    }
    records += 1;
    if (records > ARCHIVE_MAX_ENTRIES) {
      throw new ZipReadError('archive-too-many-entries');
    }
    const flags: number = view.getUint16(offset + 8, true);
    const method: number = view.getUint16(offset + 10, true);
    const compressedSize: number = view.getUint32(offset + 20, true);
    const uncompressedSize: number = view.getUint32(offset + 24, true);
    const nameLength: number = view.getUint16(offset + 28, true);
    const extraLength: number = view.getUint16(offset + 30, true);
    const commentLength: number = view.getUint16(offset + 32, true);
    const externalAttrs: number = view.getUint32(offset + 38, true);
    const localHeaderOffset: number = view.getUint32(offset + 42, true);
    if (nameLength > MAX_PATH_LENGTH) {
      throw new ZipReadError('archive-path-too-long');
    }
    if (compressedSize === 0xffffffff || uncompressedSize === 0xffffffff || localHeaderOffset === 0xffffffff) {
      throw new ZipReadError('zip64-unsupported');
    }
    const nameStart: number = offset + 46;
    if (nameStart + nameLength > directoryEnd) {
      throw new ZipReadError('zip-directory-damaged');
    }
    let path: string = decodeName(bytes.subarray(nameStart, nameStart + nameLength), (flags & FLAG_UTF8_NAME) !== 0);
    path = path.replace(/\\/g, '/');
    const isDirectory: boolean = path.endsWith('/') || (externalAttrs & 0x10) !== 0;
    if (path.length > 0 && !path.startsWith('__MACOSX/')) {
      const entry: ZipEntryInfo = {
        path: path,
        name: baseName(path),
        isDirectory: isDirectory,
        sizeBytes: uncompressedSize,
        compressedSize: compressedSize,
        method: method,
        flags: flags,
        localHeaderOffset: localHeaderOffset,
      };
      entries.push(entry);
    }
    offset = nameStart + nameLength + extraLength + commentLength;
  }
  return entries;
}

async function inflateRaw(compressed: ArrayBuffer, expectedSize: number): Promise<Uint8Array> {
  const outputSize: number = Math.max(expectedSize, 1);
  const output: ArrayBuffer = new ArrayBuffer(outputSize);
  const zip: zlib.Zip = zlib.createZipSync();
  const stream: zlib.ZStream = await zip.getZStream();
  stream.nextIn = compressed;
  stream.availableIn = compressed.byteLength;
  stream.nextOut = output;
  stream.availableOut = outputSize;
  const initStatus: zlib.ReturnStatus = await zip.inflateInit2(stream, -15);
  if (initStatus !== zlib.ReturnStatus.OK) {
    throw new ZipReadError('entry-damaged');
  }
  let status: zlib.ReturnStatus = zlib.ReturnStatus.OK;
  try {
    status = await zip.inflate(stream, zlib.CompressFlushMode.FINISH);
  } finally {
    try {
      await zip.inflateEnd(stream);
    } catch (_caught) {
      // Stream already released.
    }
  }
  if (status !== zlib.ReturnStatus.STREAM_END) {
    if (status === ZLIB_BUF_ERROR && expectedSize < ARCHIVE_ENTRY_MAX_BYTES) {
      throw new ZipReadError('archive-expanded-too-large');
    }
    throw new ZipReadError('entry-damaged');
  }
  const produced: number = typeof stream.totalOut === 'number' && stream.totalOut >= 0
    ? stream.totalOut
    : expectedSize;
  return new Uint8Array(output.slice(0, Math.min(produced, outputSize)));
}

/** Inflates one entry on demand (stored or deflate). */
export async function readZipEntry(buffer: ArrayBuffer, entry: ZipEntryInfo): Promise<Uint8Array> {
  if ((entry.flags & FLAG_ENCRYPTED) !== 0) {
    throw new ZipReadError('entry-encrypted');
  }
  if (entry.sizeBytes > ARCHIVE_ENTRY_MAX_BYTES) {
    throw new ZipReadError('archive-expanded-too-large');
  }
  if (entry.sizeBytes > Math.max(1, buffer.byteLength) * ARCHIVE_MAX_RATIO) {
    throw new ZipReadError('archive-expanded-too-large');
  }
  const view: DataView = new DataView(buffer);
  const local: number = entry.localHeaderOffset;
  if (local < 0 || local + 30 > buffer.byteLength || view.getUint32(local, true) !== SIG_LOCAL) {
    throw new ZipReadError('entry-damaged');
  }
  const nameLength: number = view.getUint16(local + 26, true);
  const extraLength: number = view.getUint16(local + 28, true);
  const dataStart: number = local + 30 + nameLength + extraLength;
  const dataEnd: number = dataStart + entry.compressedSize;
  if (dataEnd > buffer.byteLength) {
    throw new ZipReadError('entry-damaged');
  }
  if (entry.method === METHOD_STORED) {
    return new Uint8Array(buffer.slice(dataStart, dataEnd));
  }
  if (entry.method === METHOD_DEFLATE) {
    if (entry.compressedSize === 0) {
      return new Uint8Array(0);
    }
    return inflateRaw(buffer.slice(dataStart, dataEnd), entry.sizeBytes);
  }
  throw new ZipReadError('entry-unsupported-compression');
}
