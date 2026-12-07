import { fileIo as fs } from '@kit.CoreFileKit';
import { rcp } from '@kit.RemoteCommunicationKit';
import { parseOrigin } from '../../net/UrlUtil';

/** A preview copy is only worth a bounded transfer; the page never renders more than this. */
export const PDF_PREVIEW_MAX_MB: number = 25;
export const PDF_PREVIEW_MAX_BYTES: number = PDF_PREVIEW_MAX_MB * 1024 * 1024;
const CONNECT_TIMEOUT_MS: number = 15_000;
const TRANSFER_TIMEOUT_MS: number = 300_000;
const INACTIVITY_TIMEOUT_MS: number = 30_000;
const PDF_HEADER_BYTES: number = 5;
const PDF_HEADER: number[] = [0x25, 0x50, 0x44, 0x46, 0x2D];
const CACHE_FILE_PREFIX: string = 't3-pdf-preview-';
const CACHE_FILE_SUFFIX: string = '.pdf';
/** A preview copy a killed download left behind is dead weight after a day. */
const CACHE_FILE_STALE_MS: number = 24 * 60 * 60 * 1000;
/** Cache directories already swept in this process; the sweep is one-shot. */
const sweptCacheDirectories: Set<string> = new Set<string>();
let pdfPreviewFileSequence: number = 0;

/** Stable failure tags; the page maps them to copy and never sees a cause or an asset URL. */
export const PDF_DOWNLOAD_TOO_LARGE: string = 'too-large';
export const PDF_DOWNLOAD_NOT_PDF: string = 'not-pdf';
export const PDF_DOWNLOAD_REDIRECTED: string = 'redirected';
export const PDF_DOWNLOAD_HTTP: string = 'http';
export const PDF_DOWNLOAD_LOCAL: string = 'local';
export const PDF_DOWNLOAD_CANCELLED: string = 'cancelled';
export const PDF_DOWNLOAD_NETWORK: string = 'network';

export function pdfDownloadErrorText(reason: string): string {
  if (reason === PDF_DOWNLOAD_TOO_LARGE) {
    return `This PDF is larger than ${PDF_PREVIEW_MAX_MB} MB, so it cannot be previewed here.`;
  }
  if (reason === PDF_DOWNLOAD_NOT_PDF) {
    return 'The server did not return a PDF. Check the connection and try again.';
  }
  if (reason === PDF_DOWNLOAD_REDIRECTED) {
    return 'The server redirected this PDF somewhere else, so it was not opened.';
  }
  if (reason === PDF_DOWNLOAD_HTTP) {
    return 'The server could not serve this PDF.';
  }
  if (reason === PDF_DOWNLOAD_LOCAL) {
    return 'This PDF could not be saved on this device.';
  }
  return 'Could not download the PDF. Check the connection and try again.';
}

function normalizeCacheDirectory(cacheDir: string): string {
  let base: string = cacheDir.trim();
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  return base;
}

/** True for a name this preview wrote: the single `t3-pdf-preview-` prefix and a `.pdf` tail. */
export function isPdfPreviewCacheName(name: string): boolean {
  return name.startsWith(CACHE_FILE_PREFIX) && name.endsWith(CACHE_FILE_SUFFIX);
}

/** `Stat.mtime` is documented in seconds on some builds and milliseconds on others. */
export function pdfPreviewModifiedAtMs(mtime: number): number {
  return mtime < 100000000000 ? mtime * 1000 : mtime;
}

/** True when a cache copy is one of ours and older than the stale window. */
export function isStalePdfPreviewCacheFile(
  name: string,
  modifiedAtMs: number,
  nowMs: number,
): boolean {
  if (!isPdfPreviewCacheName(name)) {
    return false;
  }
  return nowMs - modifiedAtMs > CACHE_FILE_STALE_MS;
}

/**
 * Removes the preview copies a killed download left in `cacheDir`. Only this preview's own
 * single-prefix files are touched, only the ones older than a day, and every error is
 * ignored: a leftover copy is never worth failing a preview over. The directory is listed
 * once, without recursion, and its parents are never touched.
 */
export function sweepStalePdfPreviewCache(cacheDir: string, nowMs: number): number {
  const base: string = normalizeCacheDirectory(cacheDir);
  if (base.length === 0) {
    return 0;
  }
  let names: string[] = [];
  try {
    names = fs.listFileSync(base);
  } catch (_caught) {
    return 0;
  }
  let removed: number = 0;
  for (let index: number = 0; index < names.length; index++) {
    const name: string = names[index];
    if (!isPdfPreviewCacheName(name)) {
      continue;
    }
    const path: string = `${base}/${name}`;
    try {
      const stat: fs.Stat = fs.statSync(path);
      if (!stat.isFile()) {
        continue;
      }
      if (!isStalePdfPreviewCacheFile(name, pdfPreviewModifiedAtMs(stat.mtime), nowMs)) {
        continue;
      }
      fs.unlinkSync(path);
      removed += 1;
    } catch (_caught) {
      // A copy that vanished or cannot be removed is left alone.
    }
  }
  return removed;
}

/** Runs the stale sweep at most once per process for a cache directory. */
export function sweepStalePdfPreviewCacheOnce(cacheDir: string, nowMs: number): number {
  const base: string = normalizeCacheDirectory(cacheDir);
  if (base.length === 0 || sweptCacheDirectories.has(base)) {
    return 0;
  }
  sweptCacheDirectories.add(base);
  return sweepStalePdfPreviewCache(base, nowMs);
}

/** A minted asset URL is served by this environment; a redirect must never carry it elsewhere. */
export function isSameAssetOrigin(expectedUrl: string, effectiveUrl: string): boolean {
  try {
    return parseOrigin(expectedUrl).toLowerCase() === parseOrigin(effectiveUrl).toLowerCase();
  } catch (_caught) {
    return false;
  }
}

export function isPdfContentType(value: string): boolean {
  return value.trim().toLowerCase().startsWith('application/pdf');
}

function contentTypeOf(headers: rcp.ResponseHeaders): string {
  const value: string | undefined = headers['content-type'];
  return typeof value === 'string' ? value : '';
}

function hasPdfHeader(path: string): boolean {
  let file: fs.File | null = null;
  try {
    file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    const buffer: ArrayBuffer = new ArrayBuffer(PDF_HEADER_BYTES);
    const read: number = fs.readSync(file.fd, buffer, { offset: 0, length: PDF_HEADER_BYTES });
    if (read < PDF_HEADER_BYTES) {
      return false;
    }
    const bytes: Uint8Array = new Uint8Array(buffer);
    for (let index: number = 0; index < PDF_HEADER.length; index++) {
      if (bytes[index] !== PDF_HEADER[index]) {
        return false;
      }
    }
    return true;
  } catch (_caught) {
    return false;
  } finally {
    if (file !== null) {
      try {
        fs.closeSync(file);
      } catch (_caught) {
      }
    }
  }
}

/** Writes the response body straight to the cache file and refuses bytes past the cap. */
class PdfDownloadSink implements rcp.WriteStream {
  private readonly file: fs.File;
  private readonly limit: number;
  private written: number = 0;
  private overflow: boolean = false;
  private writeFailed: boolean = false;
  private cancelled: boolean = false;

  constructor(file: fs.File, limit: number) {
    this.file = file;
    this.limit = limit;
  }

  get bytesWritten(): number {
    return this.written;
  }

  get overflowed(): boolean {
    return this.overflow;
  }

  get failed(): boolean {
    return this.writeFailed;
  }

  markCancelled(): void {
    this.cancelled = true;
  }

  async write(buffer: ArrayBuffer): Promise<void | number> {
    if (this.cancelled) {
      throw new Error(PDF_DOWNLOAD_CANCELLED);
    }
    const next: number = this.written + buffer.byteLength;
    if (next > this.limit) {
      this.overflow = true;
      throw new Error(PDF_DOWNLOAD_TOO_LARGE);
    }
    try {
      let offset: number = 0;
      while (offset < buffer.byteLength) {
        const chunk: ArrayBuffer = offset === 0 ? buffer : buffer.slice(offset);
        const written: number = fs.writeSync(this.file.fd, chunk);
        if (written <= 0) {
          throw new Error(PDF_DOWNLOAD_LOCAL);
        }
        offset += written;
      }
    } catch (_caught) {
      this.writeFailed = true;
      throw new Error(PDF_DOWNLOAD_LOCAL);
    }
    this.written = next;
  }
}

/**
 * One signed URL, one app-private cache file. The URL is a bearer credential for that one
 * file: it is never logged, never sent with an Authorization header, and a redirect is
 * refused instead of followed. Every failure and cancel deletes the file it created.
 */
export class PdfPreviewDownload {
  private readonly cacheDir: string;
  private session: rcp.Session | null = null;
  private file: fs.File | null = null;
  private sink: PdfDownloadSink | null = null;
  private path: string = '';
  private cancelled: boolean = false;

  constructor(cacheDir: string) {
    this.cacheDir = cacheDir;
  }

  async download(url: string): Promise<string> {
    this.cancelled = false;
    const path: string = this.buildPath();
    if (path.length === 0) {
      throw new Error(PDF_DOWNLOAD_LOCAL);
    }
    this.path = path;
    let file: fs.File;
    try {
      file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      this.file = file;
    } catch (_caught) {
      this.deleteFile();
      throw new Error(PDF_DOWNLOAD_LOCAL);
    }
    const sink: PdfDownloadSink = new PdfDownloadSink(file, PDF_PREVIEW_MAX_BYTES);
    this.sink = sink;
    // Following a redirect could hand the signed URL to another origin; refuse every one.
    const transfer: rcp.TransferConfiguration = {
      autoRedirect: false,
      timeout: {
        connectMs: CONNECT_TIMEOUT_MS,
        transferMs: TRANSFER_TIMEOUT_MS,
        inactivityMs: INACTIVITY_TIMEOUT_MS,
      },
    };
    const requestConfiguration: rcp.Configuration = { transfer: transfer };
    const configuration: rcp.SessionConfiguration = {
      requestConfiguration: requestConfiguration,
    };
    let session: rcp.Session;
    try {
      session = rcp.createSession(configuration);
      this.session = session;
    } catch (_caught) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_NETWORK);
    }
    const destination: rcp.DownloadToStream = { kind: 'stream', stream: sink };
    let response: rcp.Response;
    try {
      response = await session.downloadToStream(url, destination);
    } catch (_caught) {
      const reason: string = this.failureReason(sink);
      this.dispose();
      throw new Error(reason);
    }
    if (this.cancelled) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_CANCELLED);
    }
    if (response.statusCode >= 300 && response.statusCode < 400) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_REDIRECTED);
    }
    if (response.statusCode !== 200) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_HTTP);
    }
    if (sink.overflowed) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_TOO_LARGE);
    }
    if (sink.failed) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_LOCAL);
    }
    const effective: string =
      response.effectiveUrl !== undefined ? response.effectiveUrl.toString() : '';
    if (effective.length > 0 && !isSameAssetOrigin(url, effective)) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_REDIRECTED);
    }
    if (!isPdfContentType(contentTypeOf(response.headers))) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_NOT_PDF);
    }
    this.closeFile();
    this.closeSession();
    if (sink.bytesWritten <= 0 || !hasPdfHeader(path)) {
      this.dispose();
      throw new Error(PDF_DOWNLOAD_NOT_PDF);
    }
    return path;
  }

  /** Stops an in-flight transfer; the awaited download rejects and deletes its file. */
  cancel(): void {
    this.cancelled = true;
    if (this.sink !== null) {
      this.sink.markCancelled();
    }
    this.closeSession();
  }

  /** Cancel, close, and remove exactly the one file this instance created. */
  dispose(): void {
    this.cancel();
    this.closeFile();
    this.deleteFile();
  }

  private failureReason(sink: PdfDownloadSink): string {
    if (sink.overflowed) {
      return PDF_DOWNLOAD_TOO_LARGE;
    }
    if (sink.failed) {
      return PDF_DOWNLOAD_LOCAL;
    }
    if (this.cancelled) {
      return PDF_DOWNLOAD_CANCELLED;
    }
    return PDF_DOWNLOAD_NETWORK;
  }

  private closeSession(): void {
    const session: rcp.Session | null = this.session;
    this.session = null;
    if (session === null) {
      return;
    }
    try {
      session.cancel();
    } catch (_caught) {
    }
    try {
      session.close();
    } catch (_caught) {
    }
  }

  private closeFile(): void {
    const file: fs.File | null = this.file;
    const sink: PdfDownloadSink | null = this.sink;
    this.file = null;
    this.sink = null;
    if (sink !== null) {
      // A late transfer callback must not write into a closed descriptor.
      sink.markCancelled();
    }
    if (file === null) {
      return;
    }
    try {
      fs.closeSync(file);
    } catch (_caught) {
    }
  }

  private deleteFile(): void {
    const path: string = this.path;
    this.path = '';
    if (path.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(path);
    } catch (_caught) {
    }
  }

  private buildPath(): string {
    const base: string = normalizeCacheDirectory(this.cacheDir);
    if (base.length === 0) {
      return '';
    }
    pdfPreviewFileSequence += 1;
    const nonce: number = Math.floor(Math.random() * 1_000_000);
    return `${base}/${CACHE_FILE_PREFIX}${Date.now()}-${pdfPreviewFileSequence}-${nonce}.pdf`;
  }
}
