import { ThreadAttachment } from '../../state/ThreadStore';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';
import { type AttachmentUrlResolver, attachmentTypeLabel } from './ThreadViewComponents';
import { ThreadFileAudioPreview } from './ThreadFileAudioPreview';
import { ThreadFileImagePreview } from './ThreadFileImagePreview';
import { ThreadFilePdfPreview } from './ThreadFilePdfPreview';
import { ThreadFileVideoPreview } from './ThreadFileVideoPreview';
import { ThreadZipArchivePreview, isZipPreviewName } from './ThreadZipArchivePreview';
import { formatZipSize } from '../../archive/ZipTree';

const PHASE_LOADING: string = 'loading';
const PHASE_READY: string = 'ready';
const PHASE_ERROR: string = 'error';

export type AttachmentPreviewKind = 'image' | 'pdf' | 'audio' | 'video' | 'zip' | 'unknown';

const IMAGE_PREVIEW_MIME_TYPES: string[] = ['image/gif', 'image/jpeg', 'image/png', 'image/webp'];
const IMAGE_PREVIEW_EXTENSIONS: string[] = ['gif', 'jpeg', 'jpg', 'png', 'webp'];
const AUDIO_PREVIEW_EXTENSIONS: string[] = [
  'mp3', 'wav', 'ogg', 'oga', 'flac', 'aac', 'm4a', 'opus', 'aiff', 'weba',
];
const VIDEO_PREVIEW_EXTENSIONS: string[] = ['avi', 'm4v', 'mkv', 'mov', 'mp4', 'ogv', 'webm'];

function attachmentMimeType(attachment: ThreadAttachment): string {
  const parts: string[] = attachment.mimeType.split(';');
  return parts.length > 0 ? parts[0].trim().toLowerCase() : '';
}

function attachmentExtension(attachment: ThreadAttachment): string {
  const dot: number = attachment.name.lastIndexOf('.');
  return dot < 0 ? '' : attachment.name.substring(dot + 1).trim().toLowerCase();
}

/** Mirrors apps/mobile `isPdfFile`: a definite MIME type wins; a generic one falls back to the name. */
function isPdfAttachment(attachment: ThreadAttachment): boolean {
  const mimeType: string = attachmentMimeType(attachment);
  if (mimeType.length > 0 && mimeType !== 'application/octet-stream') {
    return mimeType === 'application/pdf';
  }
  return attachmentExtension(attachment) === 'pdf';
}

/** The native preview an attachment can open in; anything else has none. */
export function attachmentPreviewKind(attachment: ThreadAttachment): AttachmentPreviewKind {
  const mimeType: string = attachmentMimeType(attachment);
  if (IMAGE_PREVIEW_MIME_TYPES.indexOf(mimeType) >= 0) {
    return 'image';
  }
  if (isPdfAttachment(attachment)) {
    return 'pdf';
  }
  if (isZipPreviewName(attachment.name, attachment.mimeType)) {
    return 'zip';
  }
  if (mimeType.startsWith('audio/')) {
    return 'audio';
  }
  if (mimeType.startsWith('video/')) {
    return 'video';
  }
  const generic: boolean = mimeType.length === 0 ||
    mimeType === 'application/octet-stream' ||
    mimeType === 'binary/octet-stream' ||
    mimeType === 'application/unknown';
  if (!generic) {
    return 'unknown';
  }
  const extension: string = attachmentExtension(attachment);
  if (IMAGE_PREVIEW_EXTENSIONS.indexOf(extension) >= 0) {
    return 'image';
  }
  if (AUDIO_PREVIEW_EXTENSIONS.indexOf(extension) >= 0) {
    return 'audio';
  }
  if (VIDEO_PREVIEW_EXTENSIONS.indexOf(extension) >= 0) {
    return 'video';
  }
  return 'unknown';
}

/**
 * The full-screen preview for one chat attachment. The signed URL comes from the
 * injected resolver — the host mints it through `assets.createUrl` with the
 * `attachment` resource — and stays inside this layer: it is never logged, toasted,
 * or drawn as text. Each native viewer owns its own failure state; this layer only
 * decides which viewer the attachment's own type allows.
 */
@Component
export struct ThreadAttachmentPreviewModal {
  @Prop @Watch('onAttachmentChanged') attachment: ThreadAttachment | null = null;
  /** Mints the signed URL for one attachment; null when the host has none. */
  resolveAttachmentUrl: AttachmentUrlResolver | null = null;
  /** Closes the preview layer. */
  onClose: () => void = (): void => {};

  @State url: string = '';
  @State phase: string = PHASE_LOADING;
  @State errorText: string = '';
  private disposed: boolean = false;
  private loadVersion: number = 0;

  aboutToAppear(): void {
    this.disposed = false;
    this.load();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.loadVersion += 1;
  }

  onAttachmentChanged(): void {
    if (!this.disposed) {
      this.load();
    }
  }

  private async load(): Promise<void> {
    const item: ThreadAttachment | null = this.attachment;
    const resolver: AttachmentUrlResolver | null = this.resolveAttachmentUrl;
    const version: number = ++this.loadVersion;
    this.url = '';
    this.errorText = '';
    if (item === null) {
      this.phase = PHASE_ERROR;
      this.errorText = 'This attachment is not available.';
      return;
    }
    if (attachmentPreviewKind(item) === 'unknown') {
      this.phase = PHASE_READY;
      return;
    }
    if (resolver === null) {
      this.phase = PHASE_ERROR;
      this.errorText = 'This attachment cannot be opened from this connection.';
      return;
    }
    this.phase = PHASE_LOADING;
    try {
      const resolved: string | null = await resolver(item);
      if (this.disposed || version !== this.loadVersion) {
        return;
      }
      if (resolved === null || resolved.length === 0) {
        this.phase = PHASE_ERROR;
        this.errorText = 'This attachment is unavailable.';
        return;
      }
      this.url = resolved;
      this.phase = PHASE_READY;
    } catch (_caught) {
      if (!this.disposed && version === this.loadVersion) {
        this.phase = PHASE_ERROR;
        this.errorText = 'This attachment is unavailable.';
      }
    }
  }

  private attachmentName(): string {
    return this.attachment !== null ? this.attachment.name : 'Attachment';
  }

  private previewKind(): AttachmentPreviewKind {
    return this.attachment !== null ? attachmentPreviewKind(this.attachment) : 'unknown';
  }

  private kindLabel(): string {
    if (this.attachment === null) {
      return '';
    }
    const kind: AttachmentPreviewKind = attachmentPreviewKind(this.attachment);
    if (kind === 'pdf') {
      return 'PDF';
    }
    if (kind === 'audio') {
      return 'Audio';
    }
    if (kind === 'video') {
      return 'Video';
    }
    if (kind === 'image') {
      return 'Image';
    }
    if (kind === 'zip') {
      return this.attachment.sizeBytes > 0
        ? `ZIP archive · ${formatZipSize(this.attachment.sizeBytes)}`
        : 'ZIP archive';
    }
    return attachmentTypeLabel(this.attachment);
  }

  private retry(): void {
    this.load();
  }

  @Builder
  private UnsupportedBody() {
    Column({ space: 12 }) {
      NativeIcon({ name: NativeIcons.FILES, glyphSize: 36, color: IosTheme.FOREGROUND_MUTED });
      Text('This file type cannot be previewed here.')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .textAlign(TextAlign.Center);
      Text(this.attachmentName())
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
      Button('Close')
        .height(36)
        .fontSize(14)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.onClose();
        });
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private ErrorBody() {
    Column({ space: 10 }) {
      Text('Attachment unavailable')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(this.errorText)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
      Button('Try again')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.retry();
        });
      Button('Close')
        .height(34)
        .fontSize(13)
        .backgroundColor(Color.Transparent)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .onClick(() => {
          this.onClose();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private LoadingBody() {
    Column({ space: 10 }) {
      LoadingProgress()
        .width(26)
        .height(26)
        .color(IosTheme.FOREGROUND_MUTED);
      Text('Preparing preview...')
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center);
  }

  @Builder
  private PreviewBody() {
    Column() {
      if (this.previewKind() === 'image') {
        ThreadFileImagePreview({
          uri: this.url,
          name: this.attachmentName(),
          onRetry: (): void => {
            this.retry();
          },
        });
      } else if (this.previewKind() === 'pdf') {
        ThreadFilePdfPreview({
          uri: this.url,
          onRetry: (): void => {
            this.retry();
          },
        });
      } else if (this.previewKind() === 'audio') {
        ThreadFileAudioPreview({
          uri: this.url,
          onRetry: (): void => {
            this.retry();
          },
        });
      } else if (this.previewKind() === 'video') {
        ThreadFileVideoPreview({
          uri: this.url,
          name: this.attachmentName(),
          onRetry: (): void => {
            this.retry();
          },
        });
      } else if (this.previewKind() === 'zip') {
        ThreadZipArchivePreview({
          archiveName: this.attachmentName(),
          sizeBytes: this.attachment !== null ? this.attachment.sizeBytes : 0,
          resolveUrl: async (): Promise<string | null> => this.url.length > 0 ? this.url : null,
          showBack: false,
          hideHeader: true,
        });
      } else {
        this.UnsupportedBody();
      }
    }
    .width('100%')
    .layoutWeight(1);
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        Row() {
          NativeIcon({ name: NativeIcons.CLOSE, glyphSize: 16, color: IosTheme.FOREGROUND });
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Close attachment preview')
        .onClick(() => {
          this.onClose();
        });

        Column({ space: 1 }) {
          Text(this.attachmentName())
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
          Text(this.kindLabel())
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .width('100%');
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);
      }
      .width('100%')
      .padding({ left: 12, right: 14, top: 8, bottom: 8 })
      .backgroundColor(IosTheme.SCREEN_BG);

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      if (this.phase === PHASE_LOADING) {
        this.LoadingBody();
      } else if (this.phase === PHASE_ERROR) {
        this.ErrorBody();
      } else {
        this.PreviewBody();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
