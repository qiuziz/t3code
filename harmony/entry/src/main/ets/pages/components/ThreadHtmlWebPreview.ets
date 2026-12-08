import { webview } from '@kit.ArkWeb';
import { IosTheme } from './IosTheme';
import { NativeIcon, NativeIcons } from './NativeIcons';

const DEFAULT_HTML_HEIGHT: number = 240;
const MIN_HTML_HEIGHT: number = 80;
const MAX_HTML_HEIGHT: number = 640;

/** Pull a JSON string field from a loosely stringified tool detail body. */
export function extractJsonStringField(detail: string, key: string): string {
  const needle: string = `"${key}"`;
  const idx: number = detail.indexOf(needle);
  if (idx < 0) {
    return '';
  }
  const after: string = detail.substring(idx + needle.length);
  const colon: number = after.indexOf(':');
  if (colon < 0) {
    return '';
  }
  let cursor: number = colon + 1;
  while (cursor < after.length && (after.charAt(cursor) === ' ' || after.charAt(cursor) === '\n' ||
    after.charAt(cursor) === '\r' || after.charAt(cursor) === '\t')) {
    cursor += 1;
  }
  if (cursor >= after.length || after.charAt(cursor) !== '"') {
    return '';
  }
  cursor += 1;
  let out: string = '';
  while (cursor < after.length) {
    const ch: string = after.charAt(cursor);
    if (ch === '\\' && cursor + 1 < after.length) {
      const next: string = after.charAt(cursor + 1);
      if (next === '"' || next === '\\' || next === '/') {
        out += next;
        cursor += 2;
        continue;
      }
      if (next === 'n') {
        out += '\n';
        cursor += 2;
        continue;
      }
      if (next === 't') {
        out += '\t';
        cursor += 2;
        continue;
      }
      out += next;
      cursor += 2;
      continue;
    }
    if (ch === '"') {
      break;
    }
    out += ch;
    cursor += 1;
  }
  return out.trim();
}

export function extractJsonNumberField(detail: string, key: string, fallback: number): number {
  const needle: string = `"${key}"`;
  const idx: number = detail.indexOf(needle);
  if (idx < 0) {
    return fallback;
  }
  const after: string = detail.substring(idx + needle.length);
  const colon: number = after.indexOf(':');
  if (colon < 0) {
    return fallback;
  }
  let cursor: number = colon + 1;
  while (cursor < after.length && (after.charAt(cursor) === ' ' || after.charAt(cursor) === '\n' ||
    after.charAt(cursor) === '\r' || after.charAt(cursor) === '\t')) {
    cursor += 1;
  }
  let numText: string = '';
  while (cursor < after.length) {
    const ch: string = after.charAt(cursor);
    if ((ch >= '0' && ch <= '9') || ch === '.' || ch === '-') {
      numText += ch;
      cursor += 1;
      continue;
    }
    break;
  }
  const parsed: number = Number(numText);
  if (!Number.isFinite(parsed)) {
    return fallback;
  }
  return parsed;
}

export function clampHtmlPreviewHeight(height: number): number {
  if (height < MIN_HTML_HEIGHT) {
    return MIN_HTML_HEIGHT;
  }
  if (height > MAX_HTML_HEIGHT) {
    return MAX_HTML_HEIGHT;
  }
  return Math.floor(height);
}

export function htmlRenderAttachmentIdFromDetail(detail: string): string {
  return extractJsonStringField(detail, 'attachmentId');
}

export function htmlRenderHeightFromDetail(detail: string): number {
  return clampHtmlPreviewHeight(extractJsonNumberField(detail, 'height', DEFAULT_HTML_HEIGHT));
}

export function mcpResourceUriFromDetail(detail: string): string {
  const uri: string = extractJsonStringField(detail, 'resourceUri');
  if (uri.length > 0) {
    return uri;
  }
  // Some tool dumps put the uri bare.
  const uiIdx: number = detail.indexOf('ui://');
  if (uiIdx >= 0) {
    let end: number = uiIdx;
    while (end < detail.length) {
      const ch: string = detail.charAt(end);
      if (ch === '"' || ch === "'" || ch === ' ' || ch === '\n' || ch === '\r' || ch === ',') {
        break;
      }
      end += 1;
    }
    return detail.substring(uiIdx, end);
  }
  return '';
}

export function isHttpOrHttpsUrl(url: string): boolean {
  const lower: string = url.trim().toLowerCase();
  return lower.indexOf('http://') === 0 || lower.indexOf('https://') === 0;
}

/**
 * iOS HtmlRenderWebView / McpAppWebView stand-in: mint attachment URL then host a Web.
 * MCP ui:// hosts still need the desktop relay — those stay on the summary card.
 */
@Component
export struct ThreadHtmlWebPreview {
  @Prop title: string = 'HTML preview';
  @Prop pending: boolean = false;
  @Prop @Watch('onDetailChanged') detail: string = '';
  /** `html-render` | `mcp-app` */
  @Prop mode: string = 'html-render';
  @Prop httpBaseUrl: string = '';
  /** Parent resolves attachmentId → absolute URL (FilesStore + resolveAssetUrl). */
  resolveAttachmentUrl: (attachmentId: string, fileName: string) => Promise<string | null> =
    async (_attachmentId: string, _fileName: string): Promise<string | null> => null;

  @State private previewUrl: string = '';
  @State private loadError: string = '';
  @State private loading: boolean = false;
  @State private previewHeight: number = DEFAULT_HTML_HEIGHT;
  private controller: webview.WebviewController = new webview.WebviewController();
  private requestEpoch: number = 0;

  aboutToAppear(): void {
    this.previewHeight = htmlRenderHeightFromDetail(this.detail);
    void this.refreshPreview();
  }

  onDetailChanged(): void {
    this.previewHeight = htmlRenderHeightFromDetail(this.detail);
    void this.refreshPreview();
  }

  private cardKindLabel(): string {
    return this.mode === 'mcp-app' ? 'MCP app' : 'HTML preview';
  }

  private fallbackHint(): string {
    if (this.pending) {
      return this.mode === 'mcp-app' ? 'Loading MCP app…' : 'Rendering HTML…';
    }
    if (this.loadError.length > 0) {
      return this.loadError;
    }
    if (this.mode === 'mcp-app') {
      const uri: string = mcpResourceUriFromDetail(this.detail);
      if (uri.indexOf('ui://') === 0) {
        return 'MCP ui:// host needs the desktop relay. Summary card only on Harmony for now.';
      }
      return 'MCP app preview unavailable (no http(s) resource).';
    }
    return 'HTML preview unavailable (no attachment URL yet).';
  }

  private async refreshPreview(): Promise<void> {
    this.requestEpoch += 1;
    const epoch: number = this.requestEpoch;
    this.loadError = '';
    this.previewUrl = '';

    if (this.pending) {
      this.loading = false;
      return;
    }

    if (this.mode === 'mcp-app') {
      const uri: string = mcpResourceUriFromDetail(this.detail);
      if (isHttpOrHttpsUrl(uri)) {
        this.previewUrl = uri.trim();
        this.loading = false;
        return;
      }
      this.loading = false;
      return;
    }

    const attachmentId: string = htmlRenderAttachmentIdFromDetail(this.detail);
    if (attachmentId.length === 0) {
      this.loading = false;
      return;
    }
    this.loading = true;
    try {
      const fileName: string = this.title.length > 0 ? `${this.title}.html` : 'preview.html';
      const url: string | null = await this.resolveAttachmentUrl(attachmentId, fileName);
      if (epoch !== this.requestEpoch) {
        return;
      }
      if (url === null || url.length === 0) {
        this.loadError = 'Could not mint a preview URL for this HTML attachment.';
        this.loading = false;
        return;
      }
      this.previewUrl = url;
      this.loading = false;
    } catch (caught) {
      if (epoch !== this.requestEpoch) {
        return;
      }
      this.loadError = 'HTML preview failed to load.';
      this.loading = false;
    }
  }

  @Builder
  FallbackCard() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        NativeIcon({
          name: this.mode === 'mcp-app' ? NativeIcons.WORK_TOOL : NativeIcons.WORK_WEB,
          glyphSize: 16,
          color: this.pending ? IosTheme.PRIMARY : IosTheme.FOREGROUND_MUTED,
        });
        Text(this.title.length > 0 ? this.title : this.cardKindLabel())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(2)
          .layoutWeight(1);
      }
      .width('100%')
      .alignItems(VerticalAlign.Center);

      Text(this.fallbackHint())
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .width('100%');

      if (!this.pending && this.loadError.length > 0) {
        Text('Retry')
          .fontSize(13)
          .fontColor(IosTheme.PRIMARY)
          .onClick((): void => {
            void this.refreshPreview();
          });
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .borderRadius(12)
    .backgroundColor(IosTheme.SUBTLE_BG)
    .borderWidth(1)
    .borderColor(IosTheme.BORDER)
    .margin({ top: 4, bottom: 8 })
    .accessibilityText(`${this.cardKindLabel()}: ${this.title}`);
  }

  build() {
    if (this.previewUrl.length === 0 || this.pending) {
      this.FallbackCard();
    } else {
      Column({ space: 6 }) {
        Row({ space: 8 }) {
          NativeIcon({
            name: this.mode === 'mcp-app' ? NativeIcons.WORK_TOOL : NativeIcons.WORK_WEB,
            glyphSize: 14,
            color: IosTheme.FOREGROUND_MUTED,
          });
          Text(this.title.length > 0 ? this.title : this.cardKindLabel())
            .fontSize(12)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .layoutWeight(1);
          if (this.loading) {
            LoadingProgress()
              .width(14)
              .height(14)
              .color(IosTheme.FOREGROUND_MUTED);
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 4, right: 4 });

        Web({ src: this.previewUrl, controller: this.controller })
          .width('100%')
          .height(this.previewHeight)
          .javaScriptAccess(true)
          .domStorageAccess(true)
          .backgroundColor(IosTheme.SUBTLE_BG)
          .borderRadius(12)
          .clip(true)
          .onErrorReceive((_event: Object) => {
            this.loadError = 'Preview failed to load.';
            this.previewUrl = '';
          });
      }
      .width('100%')
      .padding({ left: 2, right: 2, top: 4, bottom: 8 })
      .accessibilityText(`${this.cardKindLabel()} web: ${this.title}`);
    }
  }
}
