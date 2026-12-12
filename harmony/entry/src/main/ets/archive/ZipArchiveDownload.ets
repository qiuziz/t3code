import { fileIo as fs } from '@kit.CoreFileKit';
import { rcp } from '@kit.RemoteCommunicationKit';
import { isSameAssetOrigin } from '../pages/components/PdfPreviewDownload';
import { ARCHIVE_MAX_BYTES } from './ZipArchiveReader';

const CONNECT_TIMEOUT_MS: number = 15_000;
const TRANSFER_TIMEOUT_MS: number = 300_000;
const INACTIVITY_TIMEOUT_MS: number = 30_000;
const CACHE_FILE_PREFIX: string = 't3-zip-preview-';
let zipPreviewFileSequence: number = 0;

export const ZIP_DOWNLOAD_TOO_LARGE: string = 'too-large';
export const ZIP_DOWNLOAD_REDIRECTED: string = 'redirected';
export const ZIP_DOWNLOAD_HTTP: string = 'http';
export const ZIP_DOWNLOAD_LOCAL: string = 'local';
export const ZIP_DOWNLOAD_CANCELLED: string = 'cancelled';
export const ZIP_DOWNLOAD_NETWORK: string = 'network';

export type ZipDownloadProgress = (receivedBytes: number) => void;

class ZipDownloadSink implements rcp.WriteStream {
  private readonly file: fs.File;
  private readonly onProgress: ZipDownloadProgress;
  private written: number = 0;
  private overflow: boolean = false;
  private writeFailed: boolean = false;
  private cancelled: boolean = false;

  constructor(file: fs.File, onProgress: ZipDownloadProgress) {
    this.file = file;
    this.onProgress = onProgress;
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
      throw new Error(ZIP_DOWNLOAD_CANCELLED);
    }
    if (this.written + buffer.byteLength > ARCHIVE_MAX_BYTES) {
      this.overflow = true;
      throw new Error(ZIP_DOWNLOAD_TOO_LARGE);
    }
    try {
      let offset: number = 0;
      while (offset < buffer.byteLength) {
        const chunk: ArrayBuffer = offset === 0 ? buffer : buffer.slice(offset);
        const written: number = fs.writeSync(this.file.fd, chunk);
        if (written <= 0) {
          throw new Error(ZIP_DOWNLOAD_LOCAL);
        }
        offset += written;
      }
    } catch (_caught) {
      this.writeFailed = true;
      throw new Error(ZIP_DOWNLOAD_LOCAL);
    }
    this.written += buffer.byteLength;
    this.onProgress(this.written);
  }
}

/**
 * Downloads one signed asset URL into an app-private cache file, capped at the archive
 * preview limit. Redirects are refused so the signed URL never leaves its origin.
 */
export class ZipArchiveDownload {
  private readonly cacheDir: string;
  private session: rcp.Session | null = null;
  private file: fs.File | null = null;
  private sink: ZipDownloadSink | null = null;
  private path: string = '';
  private cancelled: boolean = false;

  constructor(cacheDir: string) {
    this.cacheDir = cacheDir;
  }

  async download(url: string, onProgress: ZipDownloadProgress): Promise<ArrayBuffer> {
    this.cancelled = false;
    const base: string = this.cacheDir.trim().replace(/\/+$/, '');
    if (base.length === 0) {
      throw new Error(ZIP_DOWNLOAD_LOCAL);
    }
    zipPreviewFileSequence += 1;
    this.path = `${base}/${CACHE_FILE_PREFIX}${Date.now()}-${zipPreviewFileSequence}.zip`;
    let file: fs.File;
    try {
      file = fs.openSync(this.path, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      this.file = file;
    } catch (_caught) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_LOCAL);
    }
    const sink: ZipDownloadSink = new ZipDownloadSink(file, onProgress);
    this.sink = sink;
    const transfer: rcp.TransferConfiguration = {
      autoRedirect: false,
      timeout: {
        connectMs: CONNECT_TIMEOUT_MS,
        transferMs: TRANSFER_TIMEOUT_MS,
        inactivityMs: INACTIVITY_TIMEOUT_MS,
      },
    };
    const requestConfiguration: rcp.Configuration = { transfer: transfer };
    const configuration: rcp.SessionConfiguration = { requestConfiguration: requestConfiguration };
    let session: rcp.Session;
    try {
      session = rcp.createSession(configuration);
      this.session = session;
    } catch (_caught) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_NETWORK);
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
      throw new Error(ZIP_DOWNLOAD_CANCELLED);
    }
    if (response.statusCode >= 300 && response.statusCode < 400) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_REDIRECTED);
    }
    if (response.statusCode !== 200) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_HTTP);
    }
    if (sink.overflowed) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_TOO_LARGE);
    }
    if (sink.failed) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_LOCAL);
    }
    const effective: string = response.effectiveUrl !== undefined ? response.effectiveUrl.toString() : '';
    if (effective.length > 0 && !isSameAssetOrigin(url, effective)) {
      this.dispose();
      throw new Error(ZIP_DOWNLOAD_REDIRECTED);
    }
    try {
      const stat: fs.Stat = fs.statSync(this.path);
      const size: number = stat.size;
      if (size > ARCHIVE_MAX_BYTES) {
        this.dispose();
        throw new Error(ZIP_DOWNLOAD_TOO_LARGE);
      }
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      fs.lseek(file.fd, 0);
      let readTotal: number = 0;
      while (readTotal < size) {
        const read: number = fs.readSync(file.fd, buffer, { offset: readTotal, length: size - readTotal });
        if (read <= 0) {
          break;
        }
        readTotal += read;
      }
      this.closeFile();
      this.closeSession();
      this.deleteFile();
      if (readTotal < size) {
        throw new Error(ZIP_DOWNLOAD_LOCAL);
      }
      return buffer;
    } catch (caught) {
      this.dispose();
      if (caught instanceof Error && caught.message === ZIP_DOWNLOAD_TOO_LARGE) {
        throw caught;
      }
      throw new Error(ZIP_DOWNLOAD_LOCAL);
    }
  }

  cancel(): void {
    this.cancelled = true;
    if (this.sink !== null) {
      this.sink.markCancelled();
    }
    this.closeSession();
  }

  dispose(): void {
    this.cancel();
    this.closeFile();
    this.deleteFile();
  }

  private failureReason(sink: ZipDownloadSink): string {
    if (sink.overflowed) {
      return ZIP_DOWNLOAD_TOO_LARGE;
    }
    if (this.cancelled) {
      return ZIP_DOWNLOAD_CANCELLED;
    }
    if (sink.failed) {
      return ZIP_DOWNLOAD_LOCAL;
    }
    return ZIP_DOWNLOAD_NETWORK;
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
    this.file = null;
    const sink: ZipDownloadSink | null = this.sink;
    this.sink = null;
    if (sink !== null) {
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
}
