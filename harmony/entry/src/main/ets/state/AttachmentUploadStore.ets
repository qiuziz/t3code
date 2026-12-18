import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { EnvironmentApi } from '../net/EnvironmentApi';
import { RpcClient } from '../rpc/RpcClient';
import { formatErrorMessage } from '../model/ViewModels';
import { ComposerContextChipItem } from '../pages/components/ComposerContextChips';

export const MAX_IMAGE_ATTACHMENT_BYTES: number = 10 * 1024 * 1024;
export const MAX_FILE_ATTACHMENT_BYTES: number = 50 * 1024 * 1024;
export const MAX_ATTACHMENTS_PER_MESSAGE: number = 100;
export const SUPPORTED_IMAGE_MIME_TYPES: string[] = [
  'image/png',
  'image/jpeg',
  'image/gif',
  'image/webp',
];

const MAX_ATTACHMENT_NAME_LENGTH: number = 255;
const MAX_ATTACHMENT_MIME_LENGTH: number = 100;
const MAX_PHOTO_PICK_COUNT: number = 9;
const MAX_FILE_PICK_COUNT: number = 9;
const METHOD_CREATE_UPLOAD_URL: string = 'attachments.createUploadUrl';
const METHOD_DELETE_ATTACHMENT: string = 'attachments.delete';

export type ChatAttachmentType = 'image' | 'file';

export interface UploadedChatAttachment {
  type: ChatAttachmentType;
  id: string;
  name: string;
  mimeType: string;
  sizeBytes: number;
}

/** Wire shape matching `ChatImageAttachment` / `ChatFileAttachment` in `packages/contracts/src/chatAttachment.ts`. */
export interface ChatAttachmentPayload {
  type: ChatAttachmentType;
  id: string;
  name: string;
  mimeType: string;
  sizeBytes: number;
}

interface AttachmentCreateUploadUrlPayload {
  type: ChatAttachmentType;
  name: string;
  mimeType: string;
  sizeBytes: number;
}

interface AttachmentCreateUploadUrlWire {
  attachmentId?: string;
  relativeUrl?: string;
  expiresAt?: number;
}

interface AttachmentDeletePayload {
  attachmentId: string;
}

interface MimeExtensionEntry {
  ext: string;
  mimeType: string;
}

const MIME_BY_EXTENSION: MimeExtensionEntry[] = [
  { ext: '.png', mimeType: 'image/png' },
  { ext: '.jpg', mimeType: 'image/jpeg' },
  { ext: '.jpeg', mimeType: 'image/jpeg' },
  { ext: '.gif', mimeType: 'image/gif' },
  { ext: '.webp', mimeType: 'image/webp' },
  { ext: '.svg', mimeType: 'image/svg+xml' },
  { ext: '.txt', mimeType: 'text/plain' },
  { ext: '.log', mimeType: 'text/plain' },
  { ext: '.md', mimeType: 'text/markdown' },
  { ext: '.markdown', mimeType: 'text/markdown' },
  { ext: '.json', mimeType: 'application/json' },
  { ext: '.csv', mimeType: 'text/csv' },
  { ext: '.tsv', mimeType: 'text/tab-separated-values' },
  { ext: '.xml', mimeType: 'application/xml' },
  { ext: '.yaml', mimeType: 'application/yaml' },
  { ext: '.yml', mimeType: 'application/yaml' },
  { ext: '.toml', mimeType: 'application/toml' },
  { ext: '.html', mimeType: 'text/html' },
  { ext: '.htm', mimeType: 'text/html' },
  { ext: '.css', mimeType: 'text/css' },
  { ext: '.js', mimeType: 'text/javascript' },
  { ext: '.mjs', mimeType: 'text/javascript' },
  { ext: '.ts', mimeType: 'text/typescript' },
  { ext: '.tsx', mimeType: 'text/typescript' },
  { ext: '.jsx', mimeType: 'text/javascript' },
  { ext: '.ets', mimeType: 'text/plain' },
  { ext: '.py', mimeType: 'text/x-python' },
  { ext: '.java', mimeType: 'text/x-java-source' },
  { ext: '.kt', mimeType: 'text/plain' },
  { ext: '.swift', mimeType: 'text/x-swift' },
  { ext: '.go', mimeType: 'text/plain' },
  { ext: '.rs', mimeType: 'text/plain' },
  { ext: '.c', mimeType: 'text/x-c' },
  { ext: '.h', mimeType: 'text/x-c' },
  { ext: '.cpp', mimeType: 'text/x-c++src' },
  { ext: '.hpp', mimeType: 'text/x-c++hdr' },
  { ext: '.sh', mimeType: 'application/x-sh' },
  { ext: '.sql', mimeType: 'application/sql' },
  { ext: '.pdf', mimeType: 'application/pdf' },
  { ext: '.doc', mimeType: 'application/msword' },
  {
    ext: '.docx',
    mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  },
  { ext: '.xls', mimeType: 'application/vnd.ms-excel' },
  {
    ext: '.xlsx',
    mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  },
  { ext: '.ppt', mimeType: 'application/vnd.ms-powerpoint' },
  {
    ext: '.pptx',
    mimeType: 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  },
  { ext: '.zip', mimeType: 'application/zip' },
  { ext: '.gz', mimeType: 'application/gzip' },
  { ext: '.tar', mimeType: 'application/x-tar' },
  { ext: '.mp3', mimeType: 'audio/mpeg' },
  { ext: '.wav', mimeType: 'audio/wav' },
  { ext: '.m4a', mimeType: 'audio/mp4' },
  { ext: '.mp4', mimeType: 'video/mp4' },
  { ext: '.mov', mimeType: 'video/quicktime' },
];

export function isSupportedImageMimeType(mimeType: string): boolean {
  const normalized: string = mimeType.trim().toLowerCase();
  for (let i: number = 0; i < SUPPORTED_IMAGE_MIME_TYPES.length; i++) {
    if (SUPPORTED_IMAGE_MIME_TYPES[i] === normalized) {
      return true;
    }
  }
  return false;
}

export function inferMimeTypeFromFileName(fileName: string): string {
  const lower: string = fileName.trim().toLowerCase();
  const dotIndex: number = lower.lastIndexOf('.');
  if (dotIndex < 0) {
    return 'application/octet-stream';
  }
  const ext: string = lower.substring(dotIndex);
  for (let i: number = 0; i < MIME_BY_EXTENSION.length; i++) {
    if (MIME_BY_EXTENSION[i].ext === ext) {
      return MIME_BY_EXTENSION[i].mimeType;
    }
  }
  return 'application/octet-stream';
}

export function toComposerContextChips(attachments: UploadedChatAttachment[]): ComposerContextChipItem[] {
  const chips: ComposerContextChipItem[] = [];
  for (let i: number = 0; i < attachments.length; i++) {
    const item: UploadedChatAttachment = attachments[i];
    const mime: string = (item.mimeType ?? '').trim().toLowerCase();
    const attachmentMedia: 'image' | 'video' | undefined =
      item.type === 'image' || mime.startsWith('image/') ? 'image' :
      mime.startsWith('video/') ? 'video' : undefined;
    chips.push({
      id: item.id,
      label: item.name,
      kind: 'attachment',
      attachmentMedia,
      removable: true,
    });
  }
  return chips;
}

export function toChatAttachmentPayloads(attachments: UploadedChatAttachment[]): ChatAttachmentPayload[] {
  const payloads: ChatAttachmentPayload[] = [];
  for (let i: number = 0; i < attachments.length; i++) {
    const item: UploadedChatAttachment = attachments[i];
    payloads.push({
      type: item.type,
      id: item.id,
      name: item.name,
      mimeType: item.mimeType,
      sizeBytes: item.sizeBytes,
    });
  }
  return payloads;
}

function decodeUriBasename(uri: string, fallbackName: string): string {
  const qIndex: number = uri.indexOf('?');
  const hashIndex: number = uri.indexOf('#');
  let cutIndex: number = uri.length;
  if (qIndex >= 0 && qIndex < cutIndex) {
    cutIndex = qIndex;
  }
  if (hashIndex >= 0 && hashIndex < cutIndex) {
    cutIndex = hashIndex;
  }
  const clean: string = uri.substring(0, cutIndex).replace(/\\/g, '/');
  const slashIndex: number = clean.lastIndexOf('/');
  const segment: string = slashIndex >= 0 ? clean.substring(slashIndex + 1) : clean;
  let decoded: string = segment;
  try {
    decoded = decodeURIComponent(segment);
  } catch (_ignored) {
    decoded = segment;
  }
  const trimmed: string = decoded.trim();
  return trimmed.length > 0 ? trimmed : fallbackName;
}

function clampAttachmentName(name: string, fallbackName: string): string {
  const trimmed: string = name.trim();
  const base: string = trimmed.length > 0 ? trimmed : fallbackName;
  if (base.length <= MAX_ATTACHMENT_NAME_LENGTH) {
    return base;
  }
  const dotIndex: number = base.lastIndexOf('.');
  if (dotIndex > 0 && base.length - dotIndex <= 16) {
    const ext: string = base.substring(dotIndex);
    const stemLimit: number = MAX_ATTACHMENT_NAME_LENGTH - ext.length;
    if (stemLimit > 0) {
      return `${base.substring(0, stemLimit)}${ext}`;
    }
  }
  return base.substring(0, MAX_ATTACHMENT_NAME_LENGTH);
}

function defaultExtensionForImageMime(mimeType: string): string {
  switch (mimeType) {
    case 'image/png':
      return '.png';
    case 'image/jpeg':
      return '.jpg';
    case 'image/gif':
      return '.gif';
    case 'image/webp':
      return '.webp';
    default:
      return '.jpg';
  }
}

function detectImageMimeTypeFromBytes(bytes: ArrayBuffer): string {
  if (bytes.byteLength < 4) {
    return '';
  }
  const data: Uint8Array = new Uint8Array(bytes);
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (
    data.length >= 8 &&
    data[0] === 0x89 &&
    data[1] === 0x50 &&
    data[2] === 0x4e &&
    data[3] === 0x47
  ) {
    return 'image/png';
  }
  // JPEG: FF D8 FF
  if (data[0] === 0xff && data[1] === 0xd8 && data[2] === 0xff) {
    return 'image/jpeg';
  }
  // GIF: "GIF8"
  if (
    data[0] === 0x47 &&
    data[1] === 0x49 &&
    data[2] === 0x46 &&
    data[3] === 0x38
  ) {
    return 'image/gif';
  }
  // WebP: "RIFF" .... "WEBP"
  if (
    data.length >= 12 &&
    data[0] === 0x52 &&
    data[1] === 0x49 &&
    data[2] === 0x46 &&
    data[3] === 0x46 &&
    data[8] === 0x57 &&
    data[9] === 0x45 &&
    data[10] === 0x42 &&
    data[11] === 0x50
  ) {
    return 'image/webp';
  }
  return '';
}

function resolveImageMimeType(fileName: string, bytes: ArrayBuffer): string {
  const sniffed: string = detectImageMimeTypeFromBytes(bytes);
  if (isSupportedImageMimeType(sniffed)) {
    return sniffed;
  }
  const byExtension: string = inferMimeTypeFromFileName(fileName);
  if (isSupportedImageMimeType(byExtension)) {
    return byExtension;
  }
  return '';
}

function ensureImageExtension(fileName: string, mimeType: string): string {
  const lower: string = fileName.toLowerCase();
  if (
    lower.endsWith('.png') ||
    lower.endsWith('.jpg') ||
    lower.endsWith('.jpeg') ||
    lower.endsWith('.gif') ||
    lower.endsWith('.webp')
  ) {
    return clampAttachmentName(fileName, `image${defaultExtensionForImageMime(mimeType)}`);
  }
  return clampAttachmentName(
    `${fileName}${defaultExtensionForImageMime(mimeType)}`,
    `image${defaultExtensionForImageMime(mimeType)}`,
  );
}

function readAllBytesFromUri(uri: string, maxBytes: number, displayName: string): ArrayBuffer {
  const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
  try {
    const stat: fileIo.Stat = fileIo.statSync(file.fd);
    const totalBytes: number = stat.size;
    if (totalBytes < 1) {
      throw new Error(`"${displayName}" is empty.`);
    }
    if (totalBytes > maxBytes) {
      const maxMiB: number = Math.round(maxBytes / (1024 * 1024));
      throw new Error(`"${displayName}" exceeds the ${maxMiB} MiB attachment limit.`);
    }

    const buffer: ArrayBuffer = new ArrayBuffer(totalBytes);
    const firstRead: number = fileIo.readSync(file.fd, buffer, { offset: 0, length: totalBytes });
    if (firstRead === totalBytes) {
      return buffer;
    }

    const target: Uint8Array = new Uint8Array(buffer);
    let offset: number = firstRead;
    while (offset < totalBytes) {
      const remaining: number = totalBytes - offset;
      const chunkBuffer: ArrayBuffer = new ArrayBuffer(remaining);
      const bytesRead: number = fileIo.readSync(file.fd, chunkBuffer, {
        offset: offset,
        length: remaining,
      });
      if (bytesRead <= 0) {
        break;
      }
      target.set(new Uint8Array(chunkBuffer, 0, bytesRead), offset);
      offset += bytesRead;
    }
    if (offset !== totalBytes) {
      throw new Error(`Failed to read complete attachment "${displayName}" (${offset}/${totalBytes} bytes).`);
    }
    return buffer;
  } finally {
    try {
      fileIo.closeSync(file);
    } catch (_ignored) {
      // Ignore close error after reading or erroring.
    }
  }
}

export class AttachmentUploadStore {
  private readonly client: RpcClient;
  private readonly api: EnvironmentApi;

  constructor(client: RpcClient, api: EnvironmentApi) {
    this.client = client;
    this.api = api;
  }

  static create(client: RpcClient, api: EnvironmentApi): AttachmentUploadStore {
    return new AttachmentUploadStore(client, api);
  }

  async createUploadUrlAndUpload(
    type: ChatAttachmentType,
    name: string,
    mimeType: string,
    bytes: ArrayBuffer,
  ): Promise<UploadedChatAttachment> {
    const safeName: string = clampAttachmentName(name, type === 'image' ? 'image.jpg' : 'attachment');
    const sizeBytes: number = bytes.byteLength;
    const maxBytes: number = type === 'image' ? MAX_IMAGE_ATTACHMENT_BYTES : MAX_FILE_ATTACHMENT_BYTES;
    if (sizeBytes < 1 || sizeBytes > maxBytes) {
      const maxMiB: number = Math.round(maxBytes / (1024 * 1024));
      throw new Error(`Attachment "${safeName}" size (${sizeBytes} B) must be between 1 B and ${maxMiB} MiB.`);
    }

    let normalizedMime: string = mimeType.trim().toLowerCase();
    if (type === 'image') {
      if (!isSupportedImageMimeType(normalizedMime)) {
        throw new Error(`Unsupported image MIME type "${mimeType}".`);
      }
    } else {
      if (normalizedMime.length === 0) {
        normalizedMime = 'application/octet-stream';
      } else if (normalizedMime.length > MAX_ATTACHMENT_MIME_LENGTH) {
        normalizedMime = normalizedMime.substring(0, MAX_ATTACHMENT_MIME_LENGTH);
      }
    }

    const payload: AttachmentCreateUploadUrlPayload = {
      type: type,
      name: safeName,
      mimeType: normalizedMime,
      sizeBytes: sizeBytes,
    };
    const raw: object = await this.client.request(METHOD_CREATE_UPLOAD_URL, payload);
    const wire: AttachmentCreateUploadUrlWire = raw as AttachmentCreateUploadUrlWire;
    const attachmentId: string = typeof wire.attachmentId === 'string' ? wire.attachmentId.trim() : '';
    const relativeUrl: string = typeof wire.relativeUrl === 'string' ? wire.relativeUrl.trim() : '';
    if (attachmentId.length === 0 || relativeUrl.length === 0) {
      throw new Error('Server returned an invalid attachment upload URL response.');
    }

    try {
      await this.api.uploadAttachmentBytes(relativeUrl, normalizedMime, bytes);
    } catch (caught) {
      // Best-effort cleanup of the minted upload slot when transfer fails.
      this.deleteAttachment(attachmentId).catch((): void => {});
      throw new Error(formatErrorMessage(caught as Object));
    }

    return {
      type: type,
      id: attachmentId,
      name: safeName,
      mimeType: normalizedMime,
      sizeBytes: sizeBytes,
    };
  }

  async pickPhotosAndUpload(context: common.Context): Promise<UploadedChatAttachment[]> {
    if (!context) {
      throw new Error('UIAbility context is unavailable.');
    }
    try {
      const options: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      options.maxSelectNumber = MAX_PHOTO_PICK_COUNT;

      const photoPicker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const selection: photoAccessHelper.PhotoSelectResult = await photoPicker.select(options);
      const uris: Array<string> =
        selection !== undefined && selection !== null && Array.isArray(selection.photoUris)
          ? selection.photoUris
          : [];
      if (uris.length === 0) {
        return [];
      }

      const uploaded: UploadedChatAttachment[] = [];
      for (let i: number = 0; i < uris.length; i++) {
        const uri: string = uris[i];
        const rawName: string = decodeUriBasename(uri, `image_${i + 1}.jpg`);
        const bytes: ArrayBuffer = readAllBytesFromUri(uri, MAX_IMAGE_ATTACHMENT_BYTES, rawName);
        const mimeType: string = resolveImageMimeType(rawName, bytes);
        if (!isSupportedImageMimeType(mimeType)) {
          throw new Error(
            `Unsupported image format for "${rawName}". Supported formats: PNG, JPEG, GIF, WebP.`,
          );
        }
        const finalName: string = ensureImageExtension(rawName, mimeType);
        const item: UploadedChatAttachment = await this.createUploadUrlAndUpload(
          'image',
          finalName,
          mimeType,
          bytes,
        );
        uploaded.push(item);
      }
      return uploaded;
    } catch (caught) {
      throw new Error(formatErrorMessage(caught as Object));
    }
  }

  async pickFilesAndUpload(context: common.Context): Promise<UploadedChatAttachment[]> {
    if (!context) {
      throw new Error('UIAbility context is unavailable.');
    }
    try {
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.maxSelectNumber = MAX_FILE_PICK_COUNT;

      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: Array<string> = await documentPicker.select(options);
      if (!Array.isArray(uris) || uris.length === 0) {
        return [];
      }

      const uploaded: UploadedChatAttachment[] = [];
      for (let i: number = 0; i < uris.length; i++) {
        const uri: string = uris[i];
        const fileName: string = clampAttachmentName(
          decodeUriBasename(uri, `file_${i + 1}`),
          `file_${i + 1}`,
        );
        const bytes: ArrayBuffer = readAllBytesFromUri(uri, MAX_FILE_ATTACHMENT_BYTES, fileName);
        const mimeType: string = inferMimeTypeFromFileName(fileName);
        const item: UploadedChatAttachment = await this.createUploadUrlAndUpload(
          'file',
          fileName,
          mimeType,
          bytes,
        );
        uploaded.push(item);
      }
      return uploaded;
    } catch (caught) {
      throw new Error(formatErrorMessage(caught as Object));
    }
  }

  async deleteAttachment(attachmentId: string): Promise<void> {
    const trimmed: string = attachmentId.trim();
    if (trimmed.length === 0) {
      return;
    }
    const payload: AttachmentDeletePayload = { attachmentId: trimmed };
    await this.client.request(METHOD_DELETE_ATTACHMENT, payload);
  }
}
