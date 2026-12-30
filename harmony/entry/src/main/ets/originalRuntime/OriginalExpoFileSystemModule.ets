import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'T3ExpoFS';

interface FileSystemConstantsOutput {
  cacheDirectory: string;
  documentDirectory: string;
}

interface FileInfoOutput {
  exists: boolean;
  isDirectory: boolean;
  size: number;
  uri: string;
}

interface DirectoryEntryRecord {
  uri: string;
  isDirectory: boolean;
}

function formatError(err: Object | undefined): string {
  if (err === undefined || err === null) {
    return 'unknown';
  }
  const be: BusinessError = err as BusinessError;
  const code: string = be.code !== undefined ? String(be.code) : 'n/a';
  const msg: string = be.message !== undefined ? String(be.message) : String(err);
  return `code=${code} msg=${msg}`;
}

function normalizeLocalPath(uri: string): string {
  let p: string = uri.trim();
  if (p.startsWith('file://localhost/')) {
    p = p.slice(16);
  } else if (p.startsWith('file://')) {
    p = p.slice(7);
  }
  try {
    p = decodeURIComponent(p);
  } catch (_e) {
  }
  while (p.startsWith('//')) {
    p = p.slice(1);
  }
  while (p.length > 1 && p.endsWith('/')) {
    p = p.slice(0, -1);
  }
  return p;
}

function isPathWithinAllowedRoots(localPath: string, ctx: common.UIAbilityContext | undefined): boolean {
  if (!ctx || localPath.length === 0) {
    return false;
  }
  const segments: string[] = localPath.split('/');
  if (segments.includes('..')) {
    return false;
  }
  const roots: string[] = [ctx.cacheDir, ctx.filesDir, ctx.tempDir].filter((r: string): boolean => r.length > 0);
  return roots.some((root: string): boolean => localPath === root || localPath.startsWith(root + '/'));
}

function parentDirOf(localPath: string): string {
  const idx: number = localPath.lastIndexOf('/');
  if (idx <= 0) {
    return '';
  }
  return localPath.slice(0, idx);
}

function ensureDirRecursive(dirPath: string, ctx: common.UIAbilityContext | undefined): boolean {
  if (!isPathWithinAllowedRoots(dirPath, ctx)) {
    hilog.error(LOG_DOMAIN, LOG_TAG, 'ensureDirRecursive rejected path=%{public}s', dirPath);
    return false;
  }
  try {
    if (fileIo.accessSync(dirPath)) {
      return true;
    }
  } catch (_e) {
  }
  const parent: string = parentDirOf(dirPath);
  if (parent.length > 0 && parent !== dirPath && isPathWithinAllowedRoots(parent, ctx)) {
    ensureDirRecursive(parent, ctx);
  }
  try {
    fileIo.mkdirSync(dirPath);
    return true;
  } catch (e) {
    try {
      if (fileIo.accessSync(dirPath)) {
        return true;
      }
    } catch (_e2) {
    }
    hilog.error(LOG_DOMAIN, LOG_TAG, 'ensureDirRecursive mkdirSync failed path=%{public}s %{public}s', dirPath, formatError(e as Object));
    return false;
  }
}

class OriginalExpoFileSystemModule extends UITurboModule {
  getConstants(): FileSystemConstantsOutput {
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    const cacheDir: string = uiContext ? ('file://' + uiContext.cacheDir + '/') : '';
    const docDir: string = uiContext ? ('file://' + uiContext.filesDir + '/') : '';
    return {
      cacheDirectory: cacheDir,
      documentDirectory: docDir,
    };
  }

  existsSync(uri: string): boolean {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return false;
    }
    try {
      return fileIo.accessSync(p);
    } catch (_e) {
      return false;
    }
  }

  isDirectorySync(uri: string): boolean {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return false;
    }
    try {
      return fileIo.statSync(p).isDirectory();
    } catch (_e) {
      return false;
    }
  }

  sizeSync(uri: string): number {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return -1;
    }
    try {
      return fileIo.statSync(p).size;
    } catch (_e) {
      return -1;
    }
  }

  mkdirSync(uri: string, intermediates: boolean): boolean {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'mkdirSync rejected uri=%{public}s path=%{public}s', uri, p);
      return false;
    }
    try {
      if (fileIo.accessSync(p)) {
        return true;
      }
    } catch (_e) {}
    if (intermediates === true) {
      return ensureDirRecursive(p, this.ctx.uiAbilityContext);
    }
    try {
      fileIo.mkdirSync(p);
      return true;
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'mkdirSync failed path=%{public}s %{public}s', p, formatError(e as Object));
      return false;
    }
  }

  copySync(fromUri: string, toUri: string): boolean {
    const srcPath: string = normalizeLocalPath(fromUri);
    const dstPath: string = normalizeLocalPath(toUri);
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!isPathWithinAllowedRoots(dstPath, uiContext)) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'copySync rejected dst uri=%{public}s path=%{public}s', toUri, dstPath);
      return false;
    }
    const parent: string = parentDirOf(dstPath);
    if (parent.length > 0 && isPathWithinAllowedRoots(parent, uiContext)) {
      ensureDirRecursive(parent, uiContext);
    }
    const srcOpenTarget: string = isPathWithinAllowedRoots(srcPath, uiContext) ? srcPath : fromUri;
    let srcFile: fileIo.File | undefined = undefined;
    let dstFile: fileIo.File | undefined = undefined;
    try {
      srcFile = fileIo.openSync(srcOpenTarget, fileIo.OpenMode.READ_ONLY);
      dstFile = fileIo.openSync(dstPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      fileIo.copyFileSync(srcFile.fd, dstFile.fd);
      return true;
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'copySync failed src=%{public}s dst=%{public}s %{public}s', srcOpenTarget, dstPath, formatError(e as Object));
      return false;
    } finally {
      if (srcFile !== undefined) {
        try { fileIo.closeSync(srcFile); } catch (_e) {}
      }
      if (dstFile !== undefined) {
        try { fileIo.closeSync(dstFile); } catch (_e) {}
      }
    }
  }

  deleteSync(uri: string): boolean {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'deleteSync rejected uri=%{public}s path=%{public}s', uri, p);
      return false;
    }
    try {
      if (fileIo.statSync(p).isDirectory()) {
        fileIo.rmdirSync(p);
      } else {
        fileIo.unlinkSync(p);
      }
      return true;
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'deleteSync failed path=%{public}s %{public}s', p, formatError(e as Object));
      return false;
    }
  }

  writeSync(uri: string, contents: string, encoding: string): boolean {
    const p: string = normalizeLocalPath(uri);
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!isPathWithinAllowedRoots(p, uiContext)) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'writeSync rejected uri=%{public}s path=%{public}s', uri, p);
      return false;
    }
    const parent: string = parentDirOf(p);
    if (parent.length > 0 && isPathWithinAllowedRoots(parent, uiContext)) {
      ensureDirRecursive(parent, uiContext);
    }
    let f: fileIo.File | undefined = undefined;
    try {
      f = fileIo.openSync(p, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      if (contents.length > 0) {
        if (encoding === 'base64') {
          const b64: util.Base64Helper = new util.Base64Helper();
          const bytes: Uint8Array = b64.decodeSync(contents);
          if (bytes && bytes.byteLength > 0) {
            const exactBuf: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
            fileIo.writeSync(f.fd, exactBuf);
          }
        } else {
          // Note: util.TextEncoder.encodeInto("") returns undefined in HarmonyOS ArkTS;
          // fileIo.writeSync(fd, string) natively writes UTF-8 strings directly.
          fileIo.writeSync(f.fd, contents);
        }
      }
      return true;
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'writeSync failed path=%{public}s encoding=%{public}s len=%{public}d %{public}s', p, encoding, contents.length, formatError(e as Object));
      return false;
    } finally {
      if (f !== undefined) {
        try { fileIo.closeSync(f); } catch (_e) {}
      }
    }
  }

  readSync(uri: string, encoding: string): string {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'readSync rejected uri=%{public}s path=%{public}s', uri, p);
      throw new Error('E_T3_FS_PATH_NOT_ALLOWED');
    }
    const f: fileIo.File = fileIo.openSync(p, fileIo.OpenMode.READ_ONLY);
    try {
      const stat: fileIo.Stat = fileIo.statSync(f.fd);
      const size: number = stat.size;
      if (size <= 0) {
        return '';
      }
      const buf: ArrayBuffer = new ArrayBuffer(size);
      const readLen: number = fileIo.readSync(f.fd, buf, { offset: 0, length: size });
      const bytes: Uint8Array = new Uint8Array(buf, 0, Math.max(0, readLen));
      if (encoding === 'base64') {
        const b64: util.Base64Helper = new util.Base64Helper();
        return b64.encodeToStringSync(bytes);
      }
      const decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { ignoreBOM: true });
      return decoder.decodeToString(bytes);
    } finally {
      try { fileIo.closeSync(f); } catch (_e) {}
    }
  }

  moveSync(fromUri: string, toUri: string, overwrite: boolean): boolean {
    const srcPath: string = normalizeLocalPath(fromUri);
    const dstPath: string = normalizeLocalPath(toUri);
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!isPathWithinAllowedRoots(srcPath, uiContext) || !isPathWithinAllowedRoots(dstPath, uiContext)) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'moveSync rejected src=%{public}s dst=%{public}s', srcPath, dstPath);
      return false;
    }
    const parent: string = parentDirOf(dstPath);
    if (parent.length > 0 && isPathWithinAllowedRoots(parent, uiContext)) {
      ensureDirRecursive(parent, uiContext);
    }
    try {
      if (fileIo.accessSync(dstPath)) {
        if (!overwrite) {
          hilog.error(LOG_DOMAIN, LOG_TAG, 'moveSync dst exists and overwrite=false dst=%{public}s', dstPath);
          return false;
        }
        if (fileIo.statSync(dstPath).isDirectory()) {
          fileIo.rmdirSync(dstPath);
        } else {
          fileIo.unlinkSync(dstPath);
        }
      }
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'moveSync prepare dst failed dst=%{public}s %{public}s', dstPath, formatError(e as Object));
    }
    try {
      fileIo.renameSync(srcPath, dstPath);
      return true;
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'moveSync renameSync failed src=%{public}s dst=%{public}s %{public}s; falling back to copy+delete', srcPath, dstPath, formatError(e as Object));
      if (this.copySync(fromUri, toUri)) {
        this.deleteSync(fromUri);
        return true;
      }
      return false;
    }
  }

  listSync(uri: string): string {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return '[]';
    }
    try {
      const names: string[] = fileIo.listFileSync(p);
      const out: DirectoryEntryRecord[] = [];
      for (let i = 0; i < names.length; i++) {
        const childPath: string = p + '/' + names[i];
        let isDir: boolean = false;
        try {
          isDir = fileIo.statSync(childPath).isDirectory();
        } catch (_e) {
        }
        out.push({ uri: 'file://' + childPath, isDirectory: isDir });
      }
      return JSON.stringify(out);
    } catch (e) {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'listSync failed path=%{public}s %{public}s', p, formatError(e as Object));
      return '[]';
    }
  }

  async readAsStringAsync(uri: string, encoding: string): Promise<string> {
    return this.readSync(uri, encoding);
  }

  async writeAsStringAsync(uri: string, contents: string, encoding: string): Promise<boolean> {
    return this.writeSync(uri, contents, encoding);
  }

  async getInfoAsync(uri: string): Promise<FileInfoOutput> {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return { exists: false, isDirectory: false, size: 0, uri: uri };
    }
    try {
      const stat: fileIo.Stat = fileIo.statSync(p);
      return {
        exists: true,
        isDirectory: stat.isDirectory(),
        size: stat.size,
        uri: 'file://' + p,
      };
    } catch (_e) {
      return { exists: false, isDirectory: false, size: 0, uri: uri };
    }
  }
}

export function createOriginalExpoFileSystemModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoFileSystemModule(ctx);
}
