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
    try {
      fileIo.mkdirSync(p, intermediates === true);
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

  async readAsStringAsync(uri: string, encoding: string): Promise<string> {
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

  async writeAsStringAsync(uri: string, contents: string, encoding: string): Promise<boolean> {
    const p: string = normalizeLocalPath(uri);
    if (!isPathWithinAllowedRoots(p, this.ctx.uiAbilityContext)) {
      return false;
    }
    const f: fileIo.File = fileIo.openSync(p, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    try {
      let bytes: Uint8Array;
      if (encoding === 'base64') {
        const b64: util.Base64Helper = new util.Base64Helper();
        bytes = b64.decodeSync(contents);
      } else {
        const encoder: util.TextEncoder = new util.TextEncoder();
        bytes = encoder.encodeInto(contents);
      }
      fileIo.writeSync(f.fd, bytes.buffer);
      return true;
    } finally {
      try { fileIo.closeSync(f); } catch (_e) {}
    }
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
