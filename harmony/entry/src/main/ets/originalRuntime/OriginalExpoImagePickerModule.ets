import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { camera, cameraPicker } from '@kit.CameraKit';
import { fileIo } from '@kit.CoreFileKit';
import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { UITurboModule, UITurboModuleContext } from '@rnoh/react-native-openharmony';

interface ImagePickerOptionsInput {
  allowsMultipleSelection?: boolean;
  selectionLimit?: number;
  mediaTypes?: string | string[];
  cameraType?: string;
  videoMaxDuration?: number;
}

interface ImagePickerAssetOutput {
  uri: string;
  fileName: string;
  mimeType: string;
  fileSize: number;
  width: number;
  height: number;
  type: string;
}

interface ImagePickerResultOutput {
  canceled: boolean;
  assets: ImagePickerAssetOutput[] | null;
}

interface PickerPermissionOutput {
  status: string;
  granted: boolean;
  canAskAgain: boolean;
  expires: string;
  accessPrivileges?: string;
}

interface ImageDimensions {
  width: number;
  height: number;
}

const PICKER_CACHE_SUBDIR: string = 't3-picker-cache';
const MAX_DEFAULT_SELECTION: number = 10;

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

function inferMimeFromName(name: string): string {
  const lower: string = name.toLowerCase();
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.gif')) return 'image/gif';
  if (lower.endsWith('.webp')) return 'image/webp';
  if (lower.endsWith('.heic') || lower.endsWith('.heif')) return 'image/heic';
  if (lower.endsWith('.mp4')) return 'video/mp4';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  return 'image/jpeg';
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

async function probeImageDimensions(filePath: string): Promise<ImageDimensions> {
  let source: image.ImageSource | undefined = undefined;
  try {
    source = image.createImageSource(filePath);
    const info: image.ImageInfo = await source.getImageInfo();
    return { width: info.size.width, height: info.size.height };
  } catch (_e) {
    return { width: 0, height: 0 };
  } finally {
    if (source !== undefined) {
      try { await source.release(); } catch (_e) {}
    }
  }
}

class OriginalExpoImagePickerModule extends UITurboModule {
  async getMediaLibraryPermissionsAsync(_writeOnly?: boolean): Promise<PickerPermissionOutput> {
    return {
      status: 'granted',
      granted: true,
      canAskAgain: true,
      expires: 'never',
      accessPrivileges: 'limited',
    };
  }

  async requestMediaLibraryPermissionsAsync(_writeOnly?: boolean): Promise<PickerPermissionOutput> {
    return this.getMediaLibraryPermissionsAsync(false);
  }

  async getCameraPermissionsAsync(): Promise<PickerPermissionOutput> {
    // HarmonyOS system cameraPicker handles camera access on behalf of the app without requesting CAMERA permission.
    return {
      status: 'granted',
      granted: true,
      canAskAgain: true,
      expires: 'never',
    };
  }

  async requestCameraPermissionsAsync(): Promise<PickerPermissionOutput> {
    return this.getCameraPermissionsAsync();
  }

  async launchCameraAsync(options?: ImagePickerOptionsInput | null): Promise<ImagePickerResultOutput> {
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!uiContext) {
      return { canceled: true, assets: null };
    }
    try {
      let wantsVideo: boolean = false;
      const mediaTypes: string | string[] | undefined = options ? options.mediaTypes : undefined;
      if (Array.isArray(mediaTypes)) {
        wantsVideo = mediaTypes.some((t: string): boolean => t.toLowerCase().includes('video'));
      } else if (typeof mediaTypes === 'string') {
        wantsVideo = mediaTypes.toLowerCase().includes('video') || mediaTypes.toLowerCase() === 'all';
      }
      const pickerMediaTypes: Array<cameraPicker.PickerMediaType> = wantsVideo
        ? [cameraPicker.PickerMediaType.PHOTO, cameraPicker.PickerMediaType.VIDEO]
        : [cameraPicker.PickerMediaType.PHOTO];
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: options?.cameraType === 'front'
          ? camera.CameraPosition.CAMERA_POSITION_FRONT
          : camera.CameraPosition.CAMERA_POSITION_BACK,
      };
      if (typeof options?.videoMaxDuration === 'number' && options.videoMaxDuration > 0) {
        profile.videoDuration = Math.floor(options.videoMaxDuration);
      }
      const result: cameraPicker.PickerResult = await cameraPicker.pick(uiContext, pickerMediaTypes, profile);
      if (!result || result.resultCode !== 0 || typeof result.resultUri !== 'string' || result.resultUri.length === 0) {
        return { canceled: true, assets: null };
      }
      const isCapturedVideo: boolean = result.mediaType === cameraPicker.PickerMediaType.VIDEO;
      const fallbackName: string = isCapturedVideo ? 'camera_video.mp4' : 'camera_photo.jpg';
      const rawName: string = decodeBasename(result.resultUri, fallbackName);
      const safeName: string = sanitizeFilename(rawName, fallbackName);
      const destPath: string = copyUriToCache(result.resultUri, uiContext.cacheDir, safeName);
      const stat: fileIo.Stat = fileIo.statSync(destPath);
      const mimeType: string = inferMimeFromName(safeName);
      const isVideo: boolean = isCapturedVideo || mimeType.startsWith('video/');
      const dims: ImageDimensions = isVideo ? { width: 0, height: 0 } : await probeImageDimensions(destPath);
      return {
        canceled: false,
        assets: [{
          uri: 'file://' + destPath,
          fileName: safeName,
          mimeType: isVideo && !mimeType.startsWith('video/') ? 'video/mp4' : mimeType,
          fileSize: stat.size,
          width: dims.width,
          height: dims.height,
          type: isVideo ? 'video' : 'image',
        }],
      };
    } catch (_error) {
      return { canceled: true, assets: null };
    }
  }

  async launchImageLibraryAsync(options?: ImagePickerOptionsInput | null): Promise<ImagePickerResultOutput> {
    const uiContext: common.UIAbilityContext | undefined = this.ctx.uiAbilityContext;
    if (!uiContext) {
      return { canceled: true, assets: null };
    }
    try {
      const selectOptions: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      let wantsVideo: boolean = false;
      const mediaTypes: string | string[] | undefined = options ? options.mediaTypes : undefined;
      if (Array.isArray(mediaTypes)) {
        wantsVideo = mediaTypes.some((t: string): boolean => t.toLowerCase().includes('video'));
      } else if (typeof mediaTypes === 'string') {
        wantsVideo = mediaTypes.toLowerCase().includes('video') || mediaTypes.toLowerCase() === 'all';
      }
      selectOptions.MIMEType = wantsVideo
        ? photoAccessHelper.PhotoViewMIMETypes.IMAGE_VIDEO_TYPE
        : photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      const allowMulti: boolean = options?.allowsMultipleSelection === true;
      const limit: number = typeof options?.selectionLimit === 'number' && options.selectionLimit > 0
        ? Math.min(options.selectionLimit, MAX_DEFAULT_SELECTION)
        : (allowMulti ? MAX_DEFAULT_SELECTION : 1);
      selectOptions.maxSelectNumber = allowMulti ? limit : 1;

      const photoPicker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const selection: photoAccessHelper.PhotoSelectResult = await photoPicker.select(selectOptions);
      const uris: Array<string> = selection && Array.isArray(selection.photoUris) ? selection.photoUris : [];
      if (uris.length === 0) {
        return { canceled: true, assets: null };
      }

      const assets: ImagePickerAssetOutput[] = [];
      for (let i: number = 0; i < uris.length; i++) {
        const srcUri: string = uris[i];
        const rawName: string = decodeBasename(srcUri, 'image_' + (i + 1) + '.jpg');
        const safeName: string = sanitizeFilename(rawName, 'image_' + (i + 1) + '.jpg');
        const destPath: string = copyUriToCache(srcUri, uiContext.cacheDir, safeName);
        const stat: fileIo.Stat = fileIo.statSync(destPath);
        const mimeType: string = inferMimeFromName(safeName);
        const isVideo: boolean = mimeType.startsWith('video/');
        const dims: ImageDimensions = isVideo ? { width: 0, height: 0 } : await probeImageDimensions(destPath);
        assets.push({
          uri: 'file://' + destPath,
          fileName: safeName,
          mimeType: mimeType,
          fileSize: stat.size,
          width: dims.width,
          height: dims.height,
          type: isVideo ? 'video' : 'image',
        });
      }
      return { canceled: false, assets: assets };
    } catch (_error) {
      return { canceled: true, assets: null };
    }
  }
}

export function createOriginalExpoImagePickerModule(ctx: UITurboModuleContext): UITurboModule {
  return new OriginalExpoImagePickerModule(ctx);
}
