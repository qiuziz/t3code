import { fileIo, picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface DocumentPickerOptionsInput {
  type?: string | string[];
  copyToCacheDirectory?: boolean;
  multiple?: boolean;
  base64?: boolean;
}

interface DocumentPickerAssetOutput {
  uri: string;
  name: string;
  mimeType: string;
  size: number;
}

interface DocumentPickerResultOutput {
  canceled: boolean;
  assets: DocumentPickerAssetOutput[] | null;
}

const PICKER_CACHE_SUBDIR: string = 't3-picker-cache';
const MAX_DEFAULT_FILES: number = 10;

function decodeBasename(uri: string, fallback: string): string {
  const trimmed: string = uri.trim();
  const slash: number = trimmed.lastIndexOf('/');
  const raw: string = slash >= 0 ? trimmed.slice(slash + 1) : trimmed;
  if (raw.length === 0) {
    return fallback;
  }
  try {
    const decoded: string = decodeURIComponent(raw);
    return decoded.length > 0 ? decoded : fallback;
  } catch (_e) {
    return raw;
  }
}

function sanitizeFilename(name: string, fallback: string): string {
  const clean: string = name.replace(/[^A-Za-z0-9._-]/g, '_');
  return clean.length > 0 ? clean.slice(-120) : fallback;
}

function inferMimeType(name: string): string {
  const lower: string = name.toLowerCase();
  if (lower.endsWith('.pdf')) return 'application/pdf';
  if (lower.endsWith('.txt') || lower.endsWith('.log')) return 'text/plain';
  if (lower.endsWith('.md')) return 'text/markdown';
  if (lower.endsWith('.json')) return 'application/json';
  if (lower.endsWith('.csv')) return 'text/csv';
  if (lower.endsWith('.zip')) return 'application/zip';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.gif')) return 'image/gif';
  return 'application/octet-stream';
}

function copyUriToCache(srcUri: string, cacheDir: string, targetName: string): string {
  const dirPath: string = cacheDir + '/' + PICKER_CACHE_SUBDIR;
  try {
    if (!fileIo.accessSync(dirPath)) {
      fileIo.mkdirSync(dirPath, true);
    }
  } catch (_e) {
    try { fileIo.mkdirSync(dirPath, true); } catch (_e2) {}
  }
  const destPath: string = dirPath + '/' + Date.now() + '-' + Math.floor(Math.random() * 100000) + '-' + targetName;
  const srcFile: fileIo.File = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
  const dstFile: fileIo.File = fileIo.openSync(destPath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.copyFileSync(srcFile.fd, dstFile.fd);
  } finally {
    try { fileIo.closeSync(srcFile); } catch (_e) {}
    try { fileIo.closeSync(dstFile); } catch (_e) {}
  }
  return destPath;
}

class OriginalExpoDocumentPickerModule extends UITurboModule {
  async getDocumentAsync(options?: DocumentPickerOptionsInput | null): Promise<DocumentPickerResultOutput> {
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!uiContext) {
      return { canceled: true, assets: null };
    }
    try {
      const selectOptions: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      selectOptions.maxSelectNumber = options?.multiple === true ? MAX_DEFAULT_FILES : 1;
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(uiContext);
      const uris: Array<string> = await documentPicker.select(selectOptions);
      if (!Array.isArray(uris) || uris.length === 0) {
        return { canceled: true, assets: null };
      }
      const assets: DocumentPickerAssetOutput[] = [];
      for (let i: number = 0; i < uris.length; i++) {
        const srcUri: string = uris[i];
        const displayName: string = decodeBasename(srcUri, 'file_' + (i + 1));
        const safeName: string = sanitizeFilename(displayName, 'file_' + (i + 1));
        const destPath: string = copyUriToCache(srcUri, uiContext.cacheDir, safeName);
        const stat: fileIo.Stat = fileIo.statSync(destPath);
        assets.push({
          uri: 'file://' + destPath,
          name: displayName,
          mimeType: inferMimeType(displayName),
          size: stat.size,
        });
      }
      return { canceled: false, assets: assets };
    } catch (_error) {
      return { canceled: true, assets: null };
    }
  }
}

export function createOriginalExpoDocumentPickerModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoDocumentPickerModule(ctx);
}
