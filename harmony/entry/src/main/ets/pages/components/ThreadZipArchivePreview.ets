import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { IosTheme } from './IosTheme';
import { FileIcon } from './FileIcon';
import { MarkdownMessageContent } from './ThreadViewComponents';
import {
  ARCHIVE_ENTRY_MAX_BYTES,
  ARCHIVE_MAX_BYTES,
  ZipEntryInfo,
  ZipReadError,
  listZipEntries,
  readZipEntry,
  zipErrorText,
} from '../../archive/ZipArchiveReader';
import {
  ZipTreeRow,
  ZipTreeNode,
  buildZipTree,
  countZipFiles,
  flattenZipTree,
  formatZipSize,
} from '../../archive/ZipTree';
import {
  ZipArchiveDownload,
  ZIP_DOWNLOAD_CANCELLED,
  ZIP_DOWNLOAD_TOO_LARGE,
} from '../../archive/ZipArchiveDownload';

const STATUS_LOADING: string = 'loading';
const STATUS_READY: string = 'ready';
const STATUS_FAILED: string = 'failed';

const ENTRY_TEXT: string = 'text';
const ENTRY_MARKDOWN: string = 'markdown';
const ENTRY_TABLE: string = 'table';
const ENTRY_IMAGE: string = 'image';
const ENTRY_BINARY: string = 'binary';
const TEXT_RENDER_CHAR_LIMIT: number = 200000;

export type ZipUrlResolver = () => Promise<string | null>;

/** Mirrors apps/mobile `isZipFile`: zip MIME, or a `.zip` name. */
export function isZipPreviewName(name: string, mimeType: string): boolean {
  const parts: string[] = mimeType.split(';');
  const mime: string = parts.length > 0 ? parts[0].trim().toLowerCase() : '';
  if (mime === 'application/zip' || mime === 'application/x-zip-compressed') {
    return true;
  }
  return name.trim().toLowerCase().endsWith('.zip');
}

function extensionOf(name: string): string {
  const dot: number = name.lastIndexOf('.');
  return dot < 0 ? '' : name.substring(dot + 1).trim().toLowerCase();
}

function entryKind(name: string): string {
  const ext: string = extensionOf(name);
  if (ext === 'md' || ext === 'markdown' || ext === 'mdx') {
    return ENTRY_MARKDOWN;
  }
  if (ext === 'csv' || ext === 'tsv') {
    return ENTRY_TABLE;
  }
  if (ext === 'png' || ext === 'jpg' || ext === 'jpeg' || ext === 'gif' || ext === 'webp' || ext === 'bmp') {
    return ENTRY_IMAGE;
  }
  const textExts: string[] = ['txt', 'json', 'jsonc', 'yaml', 'yml', 'toml', 'xml', 'html', 'htm', 'css',
    'scss', 'less', 'js', 'jsx', 'ts', 'tsx', 'mjs', 'cjs', 'ets', 'py', 'rb', 'go', 'rs', 'java', 'kt',
    'kts', 'swift', 'c', 'h', 'cc', 'cpp', 'hpp', 'cs', 'sh', 'bash', 'zsh', 'sql', 'ini', 'cfg', 'conf',
    'env', 'log', 'lock', 'gradle', 'properties', 'svg', 'plist', 'diff', 'patch'];
  if (textExts.indexOf(ext) >= 0 || ext.length === 0) {
    return ENTRY_TEXT;
  }
  return ENTRY_BINARY;
}

function looksBinary(bytes: Uint8Array): boolean {
  const limit: number = Math.min(bytes.length, 8000);
  for (let i: number = 0; i < limit; i++) {
    if (bytes[i] === 0) {
      return true;
    }
  }
  return false;
}

function decodeText(bytes: Uint8Array): string {
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
  let text: string = decoder.decodeWithStream(bytes, { stream: false });
  if (text.length > 0 && text.charCodeAt(0) === 0xfeff) {
    text = text.substring(1);
  }
  return text;
}

interface TableData {
  rows: string[][];
  truncated: boolean;
}

function parseTable(text: string, delimiter: string): TableData {
  const rows: string[][] = [];
  let row: string[] = [];
  let cell: string = '';
  let quoted: boolean = false;
  let truncated: boolean = false;
  let index: number = 0;
  while (index < text.length) {
    const ch: string = text.charAt(index);
    if (ch === '"') {
      if (quoted && index + 1 < text.length && text.charAt(index + 1) === '"') {
        cell += '"';
        index += 2;
        continue;
      }
      quoted = !quoted;
      index += 1;
      continue;
    }
    if (!quoted && (ch === delimiter || ch === '\n' || ch === '\r')) {
      row.push(cell);
      cell = '';
      if (ch !== delimiter) {
        if (ch === '\r' && index + 1 < text.length && text.charAt(index + 1) === '\n') {
          index += 1;
        }
        if (rows.length < 100) {
          rows.push(row.length > 30 ? row.slice(0, 30) : row);
        } else {
          truncated = true;
        }
        row = [];
      }
      index += 1;
      continue;
    }
    cell += ch;
    index += 1;
  }
  if (cell.length > 0 || row.length > 0) {
    row.push(cell);
    if (rows.length < 100) {
      rows.push(row.length > 30 ? row.slice(0, 30) : row);
    } else {
      truncated = true;
    }
  }
  return { rows: rows, truncated: truncated };
}

function zipDownloadFailureText(reason: string): string {
  if (reason === ZIP_DOWNLOAD_TOO_LARGE) {
    return 'Browsing works up to 50 MB. Save the ZIP to open it in another app.';
  }
  if (reason === ZIP_DOWNLOAD_CANCELLED) {
    return "The ZIP wasn't downloaded. Try again to list its files.";
  }
  return 'Check the connection to this environment and try again.';
}

/**
 * iOS `ZipArchiveView` stand-in: downloads the signed ZIP asset into an app-private cache
 * file, lists the central directory, and previews one entry (text / markdown / table / image).
 * Nothing is extracted to shared storage.
 */
@Component
export struct ThreadZipArchivePreview {
  @Prop @Watch('onArchiveChanged') archiveName: string = 'Archive.zip';
  @Prop sizeBytes: number = 0;
  /** Mints the signed asset URL for this ZIP. */
  resolveUrl: ZipUrlResolver = async (): Promise<string | null> => null;
  /** Shows a back chevron in the header (workspace Files page). Attachments use their own close. */
  showBack: boolean = false;
  /** Hide the archive header when the host layer already shows the file name and a close button. */
  hideHeader: boolean = false;
  onBack: () => void = (): void => {};

  @State private status: string = STATUS_LOADING;
  @State private receivedBytes: number = 0;
  @State private failureTitle: string = '';
  @State private failureDetail: string = '';
  @State private failureRetry: boolean = true;
  @State private rows: ZipTreeRow[] = [];
  @State private query: string = '';
  @State private fileCount: number = 0;
  @State private collapsedVersion: number = 0;
  @State private selectedIndex: number = -1;
  @State private entryStatus: string = STATUS_LOADING;
  @State private entryKindName: string = ENTRY_TEXT;
  @State private entryText: string = '';
  @State private entryTruncated: boolean = false;
  @State private entryImageUri: string = '';
  @State private entryError: string = '';
  @State private entryTableRows: string[][] = [];
  @State private markdownRendered: boolean = true;

  private archiveBytes: ArrayBuffer | null = null;
  private entries: ZipEntryInfo[] = [];
  private collapsed: Set<string> = new Set<string>();
  private tree: ZipTreeNode[] = [];
  private download: ZipArchiveDownload | null = null;
  private loadVersion: number = 0;
  private entryVersion: number = 0;
  private entryImagePath: string = '';
  private disposed: boolean = false;

  aboutToAppear(): void {
    this.disposed = false;
    void this.load();
  }

  onArchiveChanged(): void {
    if (this.disposed) {
      return;
    }
    if (this.download !== null) {
      this.download.dispose();
      this.download = null;
    }
    this.archiveBytes = null;
    this.query = '';
    void this.load();
  }

  aboutToDisappear(): void {
    this.disposed = true;
    this.loadVersion += 1;
    if (this.download !== null) {
      this.download.dispose();
      this.download = null;
    }
    this.deleteEntryImage();
  }

  private cacheDir(): string {
    try {
      const host = this.getUIContext().getHostContext();
      return host === undefined ? '' : host.cacheDir;
    } catch (_caught) {
      return '';
    }
  }

  private fail(title: string, detail: string, retry: boolean): void {
    this.status = STATUS_FAILED;
    this.failureTitle = title;
    this.failureDetail = detail;
    this.failureRetry = retry;
  }

  private async load(): Promise<void> {
    const version: number = ++this.loadVersion;
    this.status = STATUS_LOADING;
    this.receivedBytes = 0;
    this.closeEntry();
    try {
      const url: string | null = await this.resolveUrl();
      if (this.disposed || version !== this.loadVersion) {
        return;
      }
      if (url === null || url.length === 0) {
        this.fail("Couldn't download this ZIP", 'This ZIP cannot be opened from this connection.', true);
        return;
      }
      if (this.sizeBytes > ARCHIVE_MAX_BYTES) {
        this.fail('Too large to browse here', 'Browsing works up to 50 MB. Save the ZIP to open it in another app.', false);
        return;
      }
      const download: ZipArchiveDownload = new ZipArchiveDownload(this.cacheDir());
      this.download = download;
      const bytes: ArrayBuffer = await download.download(url, (received: number): void => {
        if (!this.disposed && version === this.loadVersion) {
          this.receivedBytes = received;
        }
      });
      if (this.disposed || version !== this.loadVersion) {
        return;
      }
      this.download = null;
      const entries: ZipEntryInfo[] = listZipEntries(bytes);
      this.archiveBytes = bytes;
      this.entries = entries;
      this.fileCount = countZipFiles(entries);
      this.tree = buildZipTree(entries);
      this.collapsed = new Set<string>();
      this.rebuildRows();
      this.status = STATUS_READY;
    } catch (caught) {
      if (this.disposed || version !== this.loadVersion) {
        return;
      }
      this.download = null;
      if (caught instanceof ZipReadError) {
        this.fail("Couldn't browse this ZIP",
          `${zipErrorText(caught.code)} Save the ZIP to open it in another app.`, false);
        return;
      }
      const reason: string = caught instanceof Error ? caught.message : '';
      if (reason === ZIP_DOWNLOAD_CANCELLED) {
        this.fail('Download cancelled', zipDownloadFailureText(reason), true);
        return;
      }
      if (reason === ZIP_DOWNLOAD_TOO_LARGE) {
        this.fail('Too large to browse here', zipDownloadFailureText(reason), false);
        return;
      }
      this.fail("Couldn't download this ZIP", zipDownloadFailureText(reason), true);
    }
  }

  private cancelDownload(): void {
    if (this.download !== null) {
      this.download.cancel();
    }
  }

  private rebuildRows(): void {
    this.rows = flattenZipTree(this.tree, this.collapsed, this.query);
    this.collapsedVersion += 1;
  }

  private toggleFolder(path: string): void {
    if (this.query.trim().length > 0) {
      return;
    }
    if (!this.collapsed.delete(path)) {
      this.collapsed.add(path);
    }
    this.rebuildRows();
  }

  private deleteEntryImage(): void {
    if (this.entryImagePath.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(this.entryImagePath);
    } catch (_caught) {
    }
    this.entryImagePath = '';
  }

  private closeEntry(): void {
    this.entryVersion += 1;
    this.selectedIndex = -1;
    this.entryImageUri = '';
    this.deleteEntryImage();
  }

  private async openEntry(index: number): Promise<void> {
    const buffer: ArrayBuffer | null = this.archiveBytes;
    if (buffer === null || index < 0 || index >= this.entries.length) {
      return;
    }
    const entry: ZipEntryInfo = this.entries[index];
    const version: number = ++this.entryVersion;
    this.selectedIndex = index;
    this.entryStatus = STATUS_LOADING;
    this.entryText = '';
    this.entryError = '';
    this.entryTruncated = false;
    this.entryTableRows = [];
    this.entryImageUri = '';
    this.markdownRendered = true;
    this.deleteEntryImage();
    if (entry.sizeBytes > ARCHIVE_ENTRY_MAX_BYTES) {
      this.entryStatus = STATUS_FAILED;
      this.entryError = 'Previews stop at 10 MB.';
      return;
    }
    try {
      const bytes: Uint8Array = await readZipEntry(buffer, entry);
      if (this.disposed || version !== this.entryVersion) {
        return;
      }
      let kind: string = entryKind(entry.name);
      if ((kind === ENTRY_TEXT || kind === ENTRY_BINARY) && looksBinary(bytes)) {
        kind = ENTRY_BINARY;
      }
      this.entryKindName = kind;
      if (kind === ENTRY_IMAGE) {
        const dir: string = this.cacheDir().replace(/\/+$/, '');
        const ext: string = extensionOf(entry.name);
        const path: string = `${dir}/t3-zip-entry-${Date.now()}.${ext.length > 0 ? ext : 'img'}`;
        const file: fs.File = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        try {
          fs.writeSync(file.fd, bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength));
        } finally {
          fs.closeSync(file);
        }
        this.entryImagePath = path;
        this.entryImageUri = `file://${path}`;
        this.entryStatus = STATUS_READY;
        return;
      }
      if (kind === ENTRY_BINARY) {
        this.entryStatus = STATUS_FAILED;
        this.entryError = 'This file type cannot be previewed here.';
        return;
      }
      let text: string = decodeText(bytes);
      if (text.length > TEXT_RENDER_CHAR_LIMIT) {
        text = text.substring(0, TEXT_RENDER_CHAR_LIMIT);
        this.entryTruncated = true;
      }
      this.entryText = text;
      if (kind === ENTRY_TABLE) {
        const table: TableData = parseTable(text, extensionOf(entry.name) === 'tsv' ? '\t' : ',');
        this.entryTableRows = table.rows;
      }
      this.entryStatus = STATUS_READY;
    } catch (caught) {
      if (this.disposed || version !== this.entryVersion) {
        return;
      }
      this.entryStatus = STATUS_FAILED;
      this.entryError = caught instanceof ZipReadError ? zipErrorText(caught.code) : 'Could not read this file.';
    }
  }

  private selectedEntry(): ZipEntryInfo | null {
    if (this.selectedIndex < 0 || this.selectedIndex >= this.entries.length) {
      return null;
    }
    return this.entries[this.selectedIndex];
  }

  private headerSubtitle(): string {
    if (this.status !== STATUS_READY) {
      return this.sizeBytes > 0 ? formatZipSize(this.sizeBytes) : 'ZIP archive';
    }
    const count: string = this.fileCount === 1 ? '1 file' : `${this.fileCount} files`;
    return this.sizeBytes > 0 ? `${count} · ${formatZipSize(this.sizeBytes)}` : count;
  }

  private selectedEntryName(): string {
    const entry: ZipEntryInfo | null = this.selectedEntry();
    return entry !== null ? entry.name : '';
  }

  private entrySubtitle(): string {
    const entry: ZipEntryInfo | null = this.selectedEntry();
    if (entry === null) {
      return '';
    }
    const parts: string[] = entry.path.split('/');
    const folders: string[] = [];
    for (let i: number = 0; i < parts.length - 1; i++) {
      if (parts[i].length > 0) {
        folders.push(parts[i]);
      }
    }
    const prefix: string = folders.length > 0 ? `${this.archiveName} / ${folders.join(' / ')}` : this.archiveName;
    return `${prefix} · ${formatZipSize(entry.sizeBytes)}`;
  }

  @Builder
  private Header(title: string, subtitle: string, back: () => void, showBackButton: boolean) {
    Row({ space: 8 }) {
      if (showBackButton) {
        Row() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(16)
            .fontColor([IosTheme.FOREGROUND])
            .accessibilityLevel('no');
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          back();
        });
      }
      Column({ space: 1 }) {
        Text(title)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
        Text(subtitle)
          .fontSize(12)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .padding({ left: 12, right: 14, top: 6, bottom: 6 })
    .backgroundColor(IosTheme.SCREEN_BG);
    Divider()
      .strokeWidth('1px')
      .color(IosTheme.BORDER_SUBTLE);
  }

  @Builder
  private LoadingBody() {
    Column({ space: 10 }) {
      LoadingProgress()
        .width(26)
        .height(26)
        .color(IosTheme.FOREGROUND_MUTED);
      Text(this.receivedBytes > 0 ? `Downloading ZIP · ${formatZipSize(this.receivedBytes)}` +
        (this.sizeBytes > 0 ? ` of ${formatZipSize(this.sizeBytes)}` : '') : 'Opening ZIP...')
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND_MUTED);
      if (this.receivedBytes > 0 && this.sizeBytes > 0) {
        Progress({
          value: Math.min(100, Math.floor(this.receivedBytes * 100 / this.sizeBytes)),
          total: 100,
          type: ProgressType.Linear,
        })
          .width('70%')
          .color(IosTheme.PRIMARY);
      }
      if (this.receivedBytes > 0) {
        Text('Downloading the ZIP so its files can be listed.')
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED);
        Button('Cancel')
          .height(34)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.cancelDownload();
          });
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private FailureBody() {
    Column({ space: 10 }) {
      Text(this.failureTitle)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .fontColor(IosTheme.FOREGROUND)
        .textAlign(TextAlign.Center);
      Text(this.failureDetail)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center);
      if (this.failureRetry) {
        Button('Try again')
          .height(36)
          .fontSize(14)
          .backgroundColor(IosTheme.PRIMARY)
          .fontColor(IosTheme.PRIMARY_FOREGROUND)
          .onClick(() => {
            void this.load();
          });
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private FilterBar() {
    Row({ space: 8 }) {
      SymbolGlyph($r('sys.symbol.magnifyingglass'))
        .fontSize(15)
        .fontColor([IosTheme.FOREGROUND_MUTED]);
      TextInput({
        text: this.query,
        placeholder: this.fileCount === 1 ? 'Filter 1 file' : `Filter ${this.fileCount} files`,
      })
        .layoutWeight(1)
        .height(38)
        .fontSize(15)
        .backgroundColor(Color.Transparent)
        .padding({ left: 0, right: 0 })
        .onChange((value: string) => {
          this.query = value;
          this.rebuildRows();
        });
      if (this.query.length > 0) {
        SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
          .fontSize(16)
          .fontColor([IosTheme.FOREGROUND_MUTED])
          .onClick(() => {
            this.query = '';
            this.rebuildRows();
          });
      }
    }
    .width('100%')
    .height(38)
    .padding({ left: 12, right: 12 })
    .borderRadius(10)
    .backgroundColor(IosTheme.ROW_HOVER_BG)
    .margin({ left: 16, right: 16, top: 12, bottom: 10 });
  }

  @Builder
  private TreeRow(row: ZipTreeRow) {
    Row({ space: 6 }) {
      Row() {
        if (row.isDirectory) {
          SymbolGlyph(row.collapsed ? $r('sys.symbol.chevron_right') : $r('sys.symbol.chevron_down'))
            .fontSize(12)
            .fontColor([IosTheme.FOREGROUND_MUTED]);
        }
      }
      .width(16)
      .justifyContent(FlexAlign.Center);
      FileIcon({ path: row.path, kind: row.isDirectory ? 'directory' : 'file', iconSize: 17 });
      Text() {
        if (row.labelPrefix.length > 0) {
          Span(row.labelPrefix)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        Span(row.label);
      }
      .fontSize(15)
      .fontColor(IosTheme.FOREGROUND)
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .layoutWeight(1);
      Text(row.isDirectory
        ? (row.collapsed ? (row.fileCount === 1 ? '1 file' : `${row.fileCount} files`) : '')
        : formatZipSize(row.sizeBytes))
        .fontSize(12)
        .fontColor(IosTheme.FOREGROUND_MUTED);
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 8 + row.depth * 18, right: 10 })
    .borderRadius(8)
    .onClick(() => {
      if (row.isDirectory) {
        this.toggleFolder(row.path);
      } else {
        void this.openEntry(row.entryIndex);
      }
    });
  }

  @Builder
  private ListBody() {
    Column() {
      this.FilterBar();
      if (this.rows.length === 0) {
        Column({ space: 8 }) {
          Text(this.query.trim().length > 0 ? `No files match “${this.query.trim()}”` : 'This ZIP is empty')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
          Text(this.query.trim().length > 0
            ? 'The filter checks file names and folder paths.'
            : 'It has no files.')
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED);
          if (this.query.trim().length > 0) {
            Button('Clear filter')
              .height(34)
              .fontSize(13)
              .backgroundColor(IosTheme.ROW_HOVER_BG)
              .fontColor(IosTheme.FOREGROUND)
              .onClick(() => {
                this.query = '';
                this.rebuildRows();
              });
          }
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else {
        List() {
          ForEach(this.rows, (row: ZipTreeRow) => {
            ListItem() {
              this.TreeRow(row);
            }
            .padding({ left: 8, right: 8 });
          }, (row: ZipTreeRow): string => `${row.isDirectory ? 'd' : 'f'}:${row.path}:${row.collapsed ? 1 : 0}:${this.collapsedVersion}`);
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Auto);
      }
    }
    .width('100%')
    .layoutWeight(1);
  }

  @Builder
  private EntryBody() {
    Column() {
      if (this.entryStatus === STATUS_LOADING) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(26)
            .height(26)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Opening file...')
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else if (this.entryStatus === STATUS_FAILED) {
        Column({ space: 8 }) {
          Text(this.entryError === 'Previews stop at 10 MB.' ? 'Too big to preview' : "Couldn't preview this file")
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor(IosTheme.FOREGROUND);
          Text(this.entryError)
            .fontSize(13)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .textAlign(TextAlign.Center);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding(24);
      } else if (this.entryKindName === ENTRY_IMAGE) {
        Image(this.entryImageUri)
          .width('100%')
          .layoutWeight(1)
          .objectFit(ImageFit.Contain)
          .padding(12);
      } else if (this.entryKindName === ENTRY_TABLE) {
        Scroll() {
          Scroll() {
            Column() {
              ForEach(this.entryTableRows, (row: string[], rowIndex: number) => {
                Row() {
                  ForEach(row, (cell: string, colIndex: number) => {
                    Text(cell.length > 0 ? cell : ' ')
                      .fontSize(12)
                      .fontFamily('monospace')
                      .fontColor(IosTheme.FOREGROUND)
                      .fontWeight(rowIndex === 0 ? FontWeight.Medium : FontWeight.Normal)
                      .width(140)
                      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                      .border({ width: { right: 1, bottom: 1 }, color: IosTheme.BORDER })
                      .backgroundColor(rowIndex === 0 ? IosTheme.SUBTLE_BG : IosTheme.CARD_BG);
                  }, (cell: string, colIndex: number): string => `c${rowIndex}-${colIndex}`);
                }
              }, (row: string[], rowIndex: number): string => `r${rowIndex}-${row.length}`);
            }
            .alignItems(HorizontalAlign.Start)
            .padding(16);
          }
          .scrollable(ScrollDirection.Horizontal)
        }
        .width('100%')
        .layoutWeight(1);
      } else if (this.entryKindName === ENTRY_MARKDOWN && this.markdownRendered) {
        Scroll() {
          Column() {
            MarkdownMessageContent({ text: this.entryText.length > 0 ? this.entryText : '_Empty markdown file._' });
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 24 })
          .alignItems(HorizontalAlign.Start);
        }
        .width('100%')
        .layoutWeight(1);
      } else {
        if (this.entryTruncated) {
          Text(`Showing the first ${TEXT_RENDER_CHAR_LIMIT} characters on this device.`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%')
            .padding({ left: 16, right: 16, top: 10 });
        }
        Scroll() {
          Text(this.entryText)
            .fontSize(12)
            .fontFamily('monospace')
            .fontColor(IosTheme.FOREGROUND)
            .width('100%')
            .copyOption(CopyOptions.LocalDevice);
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 8, bottom: 16 })
        .align(Alignment.TopStart);
      }
    }
    .width('100%')
    .layoutWeight(1);
  }

  build() {
    Stack() {
      Column() {
        if (!this.hideHeader) {
          this.Header(this.archiveName, this.headerSubtitle(), (): void => {
            this.onBack();
          }, this.showBack);
        }
        if (this.status === STATUS_LOADING) {
          this.LoadingBody();
        } else if (this.status === STATUS_FAILED) {
          this.FailureBody();
        } else {
          this.ListBody();
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(IosTheme.SCREEN_BG);

      if (this.selectedIndex >= 0) {
        Column() {
          Row({ space: 8 }) {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(16)
                .fontColor([IosTheme.FOREGROUND])
                .accessibilityLevel('no');
            }
            .width(40)
            .height(40)
            .borderRadius(20)
            .backgroundColor(IosTheme.ROW_HOVER_BG)
            .justifyContent(FlexAlign.Center)
            .accessibilityText('Back to ZIP contents')
            .onClick(() => {
              this.closeEntry();
            });
            Column({ space: 1 }) {
              Text(this.selectedEntryName())
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(IosTheme.FOREGROUND)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%');
              Text(this.entrySubtitle())
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width('100%');
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start);
            if (this.entryKindName === ENTRY_MARKDOWN && this.entryStatus === STATUS_READY) {
              Text(this.markdownRendered ? 'Source' : 'Preview')
                .fontSize(13)
                .fontColor(IosTheme.PRIMARY)
                .padding({ left: 8, right: 8, top: 6, bottom: 6 })
                .onClick(() => {
                  this.markdownRendered = !this.markdownRendered;
                });
            }
          }
          .width('100%')
          .padding({ left: 12, right: 14, top: 6, bottom: 6 });
          Divider()
            .strokeWidth('1px')
            .color(IosTheme.BORDER_SUBTLE);
          this.EntryBody();
        }
        .width('100%')
        .height('100%')
        .backgroundColor(IosTheme.SCREEN_BG);
      }
    }
    .width('100%')
    .height('100%');
  }
}
