import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { common } from '@kit.AbilityKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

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

function normalizeLocalPath(uri: string): string {
  let p: string = uri.trim();
  if (p.startsWith('file://')) {
    p = p.slice(7);
  }
  try {
    p = decodeURIComponent(p);
  } catch (_e) {
  }
  while (p.length > 1 && p.endsWith('/')) {
    p = p.slice(0, -1);
  }
  return p;
}

function isPathWithinAllowedRoots(localPath: string, ctx: common.UIAbilityContext | undefined): boolean {
  if (!ctx || localPath.length === 0 || localPath.includes('..')) {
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
  } catch (_e) {
    try {
      return fileIo.accessSync(dirPath);
    } catch (_e2) {
      return false;
    }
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
    } catch (_e) {
      return false;
    }
  }

  copySync(fromUri: string, toUri: string): boolean {
    const srcPath: string = normalizeLocalPath(fromUri);
    const dstPath: string = normalizeLocalPath(toUri);
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!isPathWithinAllowedRoots(dstPath, uiContext)) {
      return false;
    }
    const parent: string = parentDirOf(dstPath);
    if (parent.length > 0 && isPathWithinAllowedRoots(parent, uiContext)) {
      ensureDirRecursive(parent, uiContext);
    }
    const srcOpenTarget: string = isPathWithinAllowedRoots(srcPath, uiContext) ? srcPath : fromUri;
    const srcFile: fileIo.File = fileIo.openSync(srcOpenTarget, fileIo.OpenMode.READ_ONLY);
    const dstFile: fileIo.File = fileIo.openSync(dstPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.copyFileSync(srcFile.fd, dstFile.fd);
      return true;
    } catch (_e) {
      return false;
    } finally {
      try { fileIo.closeSync(srcFile); } catch (_e) {}
      try { fileIo.closeSync(dstFile); } catch (_e) {}
    }
  }

  deleteSync(uri: string): boolean {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return false;
    }
    try {
      if (fileIo.statSync(p).isDirectory()) {
        fileIo.rmdirSync(p);
      } else {
        fileIo.unlinkSync(p);
      }
      return true;
    } catch (_e) {
      return false;
    }
  }

  writeSync(uri: string, contents: string, encoding: string): boolean {
    const p: string = normalizeLocalPath(uri);
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!isPathWithinAllowedRoots(p, uiContext)) {
      return false;
    }
    const parent: string = parentDirOf(p);
    if (parent.length > 0 && isPathWithinAllowedRoots(parent, uiContext)) {
      ensureDirRecursive(parent, uiContext);
    }
    let f: fileIo.File | undefined = undefined;
    try {
      f = fileIo.openSync(p, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
      let bytes: Uint8Array;
      if (encoding === 'base64') {
        const b64: util.Base64Helper = new util.Base64Helper();
        bytes = b64.decodeSync(contents);
      } else {
        const encoder: util.TextEncoder = new util.TextEncoder();
        bytes = encoder.encodeInto(contents);
      }
      if (bytes.byteLength > 0) {
        const exactBuf: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
        fileIo.writeSync(f.fd, exactBuf);
      }
      return true;
    } catch (_e) {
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
      return false;
    }
    const parent: string = parentDirOf(dstPath);
    if (parent.length > 0 && isPathWithinAllowedRoots(parent, uiContext)) {
      ensureDirRecursive(parent, uiContext);
    }
    try {
      if (fileIo.accessSync(dstPath)) {
        if (!overwrite) {
          return false;
        }
        if (fileIo.statSync(dstPath).isDirectory()) {
          fileIo.rmdirSync(dstPath);
        } else {
          fileIo.unlinkSync(dstPath);
        }
      }
    } catch (_e) {
    }
    try {
      fileIo.renameSync(srcPath, dstPath);
      return true;
    } catch (_e) {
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
    } catch (_e) {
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
