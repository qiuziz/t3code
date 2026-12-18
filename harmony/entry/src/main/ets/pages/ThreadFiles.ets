import { hilog } from '@kit.PerformanceAnalysisKit';
import { pasteboard } from '@kit.BasicServicesKit';
import { formatErrorMessage } from '../model/ViewModels';
import { type FileEntry, type ReadFileResult } from '../net/EnvironmentApi';
import { RpcClient } from '../rpc/RpcClient';
import { FilesConnectionRef, FilesStore, resolveAssetUrl, SEARCH_ENTRIES_LIMIT } from '../state/FilesStore';
import { FileIcon } from './components/FileIcon';
import { IosTheme } from './components/IosTheme';
import { ThreadFileAudioPreview } from './components/ThreadFileAudioPreview';
import { ThreadFileImagePreview } from './components/ThreadFileImagePreview';
import { ThreadFilePdfPreview } from './components/ThreadFilePdfPreview';
import { MarkdownMessageContent } from './components/ThreadViewComponents';
import { ThreadFileVideoPreview } from './components/ThreadFileVideoPreview';
import { ThreadZipArchivePreview, isZipPreviewName } from './components/ThreadZipArchivePreview';
const FILES_LOG_DOMAIN: number = 0x7A43;
const FILES_LOG_TAG: string = 'T3Files';
/** A root listing that has not answered by then is treated as failed (Retry offered). */
const ROOT_LISTING_DEADLINE_MS: number = 10_000;


/** Mirrors apps/mobile FilesBrowserHeader / FileTreeBrowser spacing. */
const ROW_MIN_HEIGHT: number = 46;
const ROW_INDENT_STEP: number = 18;
const ROW_MAX_INDENT_DEPTH: number = 10;
const SEARCH_DEBOUNCE_MS: number = 250;
/** contracts ProjectSearchEntriesInput.query caps at 256. */
const SEARCH_QUERY_MAX_LENGTH: number = 256;
const SEARCH_INPUT_ID: string = 't3FilesSearchInput';
const ROOT_DIRECTORY: string = '';
/** contracts/rpc.ts: untracked paths git ignores, used only for the dimmed tree rows. */
const METHOD_LIST_IGNORED_FILES: string = 'projects.listIgnoredFiles';
/** Git-ignored entries read at half strength, like the iOS FileTreeBrowser's tertiary label. */
const IGNORED_ROW_OPACITY: number = 0.5;
/**
 * A single ArkUI Text laying out a full 1 MB preview stalls the UI thread; iOS
 * virtualizes line rows instead. Show a bounded slice and say so.
 */
const PREVIEW_RENDER_CHAR_LIMIT: number = 200_000;
/**
 * Files this page previews as images: the common raster formats ArkUI's Image renders, all
 * of which the server's asset mint accepts. Formats the server serves but ArkUI documents no
 * support for (`.avif`, `.ico`) keep the existing text-preview path.
 */
const IMAGE_PREVIEW_EXTENSIONS: string[] = ['.gif', '.jpeg', '.jpg', '.png', '.svg', '.webp'];
/**
 * Files this page previews as video: exactly the extensions `packages/shared/src/video.ts`
 * classifies as video, which is also what the server serves as media. A container whose
 * codecs ArkUI cannot decode reaches the player's own error state.
 */
const VIDEO_PREVIEW_EXTENSIONS: string[] = ['.avi', '.m4v', '.mkv', '.mov', '.mp4', '.ogv', '.webm'];
/**
 * Files this page previews as audio: exactly the extensions `packages/shared/src/mediaPreview.ts`
 * maps to `audio/*` (apps/mobile `isAudioPreviewFile`). `media.AVPlayer` decodes a subset of
 * them natively; a file it cannot decode reaches the player's own error state.
 */
const AUDIO_PREVIEW_EXTENSIONS: string[] = [
  '.mp3',
  '.wav',
  '.ogg',
  '.oga',
  '.flac',
  '.aac',
  '.m4a',
  '.opus',
  '.aiff',
  '.webm-audio',
  '.weba',
];
/** PDF Kit renders the one document type the server previews as `application/pdf`. */
const PDF_PREVIEW_EXTENSION: string = '.pdf';
/** Preview overlay modes; empty means no preview is open. */
const PREVIEW_KIND_TEXT: string = 'text';
const PREVIEW_KIND_MARKDOWN: string = 'markdown';
const PREVIEW_KIND_TABLE: string = 'table';
const PREVIEW_KIND_IMAGE: string = 'image';
const PREVIEW_KIND_VIDEO: string = 'video';
const PREVIEW_KIND_AUDIO: string = 'audio';
const PREVIEW_KIND_PDF: string = 'pdf';
const PREVIEW_KIND_ZIP: string = 'zip';

export interface FilesRowView {
  path: string;
  name: string;
  /** contracts `ProjectEntryKind`: "file" or "directory". */
  kind: string;
  depth: number;
  expanded: boolean;
  /** A directory listing is in flight. */
  pending: boolean;
  /** Synthesized ancestor in search mode; no matching entry of its own. */
  ancestor: boolean;
  /** A directory listing failed; the row offers a retry by collapsing/re-expanding. */
  errorText: string;
  /** git-ignored: shown dimmed and never the default target of a reveal. */
  ignored: boolean;
}

interface ListIgnoredFilesPayload {
  cwd: string;
}

interface RawIgnoredFile {
  path?: string;
}

interface RawIgnoredFilesResult {
  files?: RawIgnoredFile[];
}

/** Mirrors an empty row so a LazyForEach item can exist before the parent passes one. */
const EMPTY_FILES_ROW: FilesRowView = {
  path: '',
  name: '',
  kind: 'file',
  depth: 0,
  expanded: false,
  pending: false,
  ancestor: false,
  errorText: '',
  ignored: false,
};

function parseIgnoredPaths(raw: object): Set<string> {
  const paths: Set<string> = new Set<string>();
  const result: RawIgnoredFilesResult = raw as RawIgnoredFilesResult;
  const files: RawIgnoredFile[] = Array.isArray(result.files) ? result.files : [];
  for (let i: number = 0; i < files.length; i++) {
    const path: string | undefined = files[i].path;
    if (typeof path === 'string' && path.trim().length > 0) {
      paths.add(path.trim());
    }
  }
  return paths;
}

function compareNames(left: string, right: string): number {
  const a: string = left.toLowerCase();
  const b: string = right.toLowerCase();
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return left < right ? -1 : left > right ? 1 : 0;
}

/** A listing returns descendants too; only children of this directory belong in its rows. */
export function isDirectChild(path: string, parent: string): boolean {
  if (parent.length === 0) {
    return path.indexOf('/') < 0;
  }
  if (!path.startsWith(parent + '/')) {
    return false;
  }
  return path.indexOf('/', parent.length + 1) < 0;
}

export function filterDirectChildren(entries: FileEntry[], parent: string): FileEntry[] {
  const out: FileEntry[] = [];
  for (let i: number = 0; i < entries.length; i++) {
    if (isDirectChild(entries[i].relativePath, parent)) {
      out.push(entries[i]);
    }
  }
  out.sort((left: FileEntry, right: FileEntry): number => {
    if (left.kind !== right.kind) {
      return left.kind === 'directory' ? -1 : 1;
    }
    return compareNames(left.name, right.name);
  });
  return out;
}

function expandedSet(expandedPaths: string[]): Set<string> {
  const set: Set<string> = new Set<string>();
  for (let i: number = 0; i < expandedPaths.length; i++) {
    set.add(expandedPaths[i]);
  }
  return set;
}

function loadingSet(loadingPaths: string[]): Set<string> {
  const set: Set<string> = new Set<string>();
  for (let i: number = 0; i < loadingPaths.length; i++) {
    set.add(loadingPaths[i]);
  }
  return set;
}

/**
 * The flattened, visible slice of the (lazily loaded) directory tree. Expanded
 * directories without a cached listing simply contribute no children.
 */
export function buildTreeRows(
  entriesByDirectory: Map<string, FileEntry[]>,
  errorsByDirectory: Map<string, string>,
  expandedPaths: string[],
  loadingPaths: string[],
  ignoredPaths: Set<string>,
): FilesRowView[] {
  const expanded: Set<string> = expandedSet(expandedPaths);
  const loading: Set<string> = loadingSet(loadingPaths);
  const out: FilesRowView[] = [];
  appendDirectoryRows(
    out,
    entriesByDirectory,
    errorsByDirectory,
    expanded,
    loading,
    ignoredPaths,
    ROOT_DIRECTORY,
    0,
  );
  return out;
}

function appendDirectoryRows(
  out: FilesRowView[],
  entriesByDirectory: Map<string, FileEntry[]>,
  errorsByDirectory: Map<string, string>,
  expanded: Set<string>,
  loading: Set<string>,
  ignoredPaths: Set<string>,
  directory: string,
  depth: number,
): void {
  if (depth > ROW_MAX_INDENT_DEPTH) {
    return;
  }
  const entries: FileEntry[] | undefined = entriesByDirectory.get(directory);
  if (entries === undefined) {
    return;
  }
  for (let i: number = 0; i < entries.length; i++) {
    const entry: FileEntry = entries[i];
    const isExpanded: boolean = entry.kind === 'directory' && expanded.has(entry.relativePath);
    let errorText: string = '';
    if (isExpanded && !entriesByDirectory.has(entry.relativePath)) {
      errorText = errorsByDirectory.get(entry.relativePath) ?? '';
    }
    out.push({
      path: entry.relativePath,
      name: entry.name,
      kind: entry.kind,
      depth: depth,
      expanded: isExpanded,
      pending: entry.kind === 'directory' && loading.has(entry.relativePath),
      ancestor: false,
      errorText: errorText,
      ignored: entry.ignored === true || ignoredPaths.has(entry.relativePath),
    });
    if (isExpanded) {
      appendDirectoryRows(
        out,
        entriesByDirectory,
        errorsByDirectory,
        expanded,
        loading,
        ignoredPaths,
        entry.relativePath,
        depth + 1,
      );
    }
  }
}

/**
 * Search returns flat paths. iOS reveals them inside the tree, so ancestors are
 * synthesized; tapping one drops search and reveals it in the real tree.
 */
export function buildSearchRows(entries: FileEntry[], ignoredPaths: Set<string>): FilesRowView[] {
  const sorted: FileEntry[] = entries.slice();
  sorted.sort((left: FileEntry, right: FileEntry): number =>
    compareNames(left.relativePath, right.relativePath),
  );
  const out: FilesRowView[] = [];
  const emitted: Set<string> = new Set<string>();
  for (let i: number = 0; i < sorted.length; i++) {
    const entry: FileEntry = sorted[i];
    const segments: string[] = entry.relativePath.split('/');
    let prefix: string = '';
    for (let part: number = 0; part < segments.length - 1; part++) {
      if (part >= ROW_MAX_INDENT_DEPTH) {
        break;
      }
      prefix = prefix.length === 0 ? segments[part] : `${prefix}/${segments[part]}`;
      if (emitted.has(prefix)) {
        continue;
      }
      emitted.add(prefix);
      out.push({
        path: prefix,
        name: segments[part],
        kind: 'directory',
        depth: part,
        expanded: false,
        pending: false,
        ancestor: true,
        errorText: '',
        ignored: ignoredPaths.has(prefix),
      });
    }
    if (emitted.has(entry.relativePath)) {
      continue;
    }
    emitted.add(entry.relativePath);
    out.push({
      path: entry.relativePath,
      name: entry.name,
      kind: entry.kind,
      depth: Math.min(segments.length - 1, ROW_MAX_INDENT_DEPTH),
      expanded: false,
      pending: false,
      ancestor: false,
      errorText: '',
      ignored: entry.ignored === true || ignoredPaths.has(entry.relativePath),
    });
  }
  return out;
}

export function filesRowKey(row: FilesRowView): string {
  return `${row.kind}|${row.path}|${row.expanded ? '1' : '0'}|${row.pending ? '1' : '0'}|${row.ancestor ? '1' : '0'}|${row.ignored ? '1' : '0'}|${row.errorText}`;
}

export function previewErrorText(message: string): string {
  if (message.indexOf('binary_file') >= 0) {
    return 'This file is not UTF-8 text, so it has no text preview.';
  }
  if (message.indexOf('path_not_file') >= 0) {
    return 'This path is not a file.';
  }
  if (message.indexOf('workspace_path_outside_root') >= 0 ||
    message.indexOf('resolved_path_outside_root') >= 0) {
    return 'This file is outside the workspace.';
  }
  if (message.indexOf('operation_failed') >= 0) {
    return 'The server could not read this file.';
  }
  return message;
}

/** apps/mobile `isWorkspaceImagePreviewPath`, narrowed to what this page can render. */
export function isImagePreviewPath(path: string): boolean {
  const lower: string = path.toLowerCase();
  for (let i: number = 0; i < IMAGE_PREVIEW_EXTENSIONS.length; i++) {
    if (lower.endsWith(IMAGE_PREVIEW_EXTENSIONS[i])) {
      return true;
    }
  }
  return false;
}

/** apps/mobile `isVideoPreviewFile`; checked before images, as iOS does. */
export function isVideoPreviewPath(path: string): boolean {
  const lower: string = path.toLowerCase();
  for (let i: number = 0; i < VIDEO_PREVIEW_EXTENSIONS.length; i++) {
    if (lower.endsWith(VIDEO_PREVIEW_EXTENSIONS[i])) {
      return true;
    }
  }
  return false;
}

/** apps/mobile `isAudioPreviewFile`, after video because `.webm` and `.webm-audio` differ. */
export function isAudioPreviewPath(path: string): boolean {
  const lower: string = path.toLowerCase();
  for (let i: number = 0; i < AUDIO_PREVIEW_EXTENSIONS.length; i++) {
    if (lower.endsWith(AUDIO_PREVIEW_EXTENSIONS[i])) {
      return true;
    }
  }
  return false;
}

/** apps/mobile `isPdfPreviewUri`, applied to a workspace path instead of a URL. */
export function isPdfPreviewPath(path: string): boolean {
  return path.toLowerCase().endsWith(PDF_PREVIEW_EXTENSION);
}

/**
 * A mint failure carries the server's tagged error in the RPC message; only the tag decides
 * the copy, so an unexpected failure never prints a cause or an asset URL.
 */
export function imagePreviewErrorText(message: string): string {
  if (message.indexOf('AssetWorkspaceAssetNotFoundError') >= 0) {
    return 'This file no longer exists.';
  }
  if (message.indexOf('AssetPreviewTypeValidationError') >= 0) {
    return 'The server does not serve this file as an image.';
  }
  if (message.indexOf('AssetWorkspacePathValidationError') >= 0 ||
    message.indexOf('AssetWorkspaceContextNotFoundError') >= 0 ||
    message.indexOf('AssetWorkspaceResolutionError') >= 0) {
    return 'This file is outside the workspace.';
  }
  if (message.indexOf('missing required scope') >= 0 ||
    message.indexOf('EnvironmentAuthorizationError') >= 0) {
    return 'This connection cannot read host files. Pair again with a new link to view it.';
  }
  return 'The server could not prepare this image.';
}

/** Same server tags as an image mint; only the tag decides the copy, never the message. */
export function videoPreviewErrorText(message: string): string {
  if (message.indexOf('AssetWorkspaceAssetNotFoundError') >= 0) {
    return 'This file no longer exists.';
  }
  if (message.indexOf('AssetPreviewTypeValidationError') >= 0) {
    return 'The server does not serve this file as video.';
  }
  if (message.indexOf('AssetWorkspacePathValidationError') >= 0 ||
    message.indexOf('AssetWorkspaceContextNotFoundError') >= 0 ||
    message.indexOf('AssetWorkspaceResolutionError') >= 0) {
    return 'This file is outside the workspace.';
  }
  if (message.indexOf('missing required scope') >= 0 ||
    message.indexOf('EnvironmentAuthorizationError') >= 0) {
    return 'This connection cannot read host files. Pair again with a new link to view it.';
  }
  return 'The server could not prepare this video.';
}

/** Audio mints through the same `media-file` tag and fails with the same server tags. */
export function audioPreviewErrorText(message: string): string {
  if (message.indexOf('AssetWorkspaceAssetNotFoundError') >= 0) {
    return 'This file no longer exists.';
  }
  if (message.indexOf('AssetPreviewTypeValidationError') >= 0) {
    return 'The server does not serve this file as audio.';
  }
  if (message.indexOf('AssetWorkspacePathValidationError') >= 0 ||
    message.indexOf('AssetWorkspaceContextNotFoundError') >= 0 ||
    message.indexOf('AssetWorkspaceResolutionError') >= 0) {
    return 'This file is outside the workspace.';
  }
  if (message.indexOf('missing required scope') >= 0 ||
    message.indexOf('EnvironmentAuthorizationError') >= 0) {
    return 'This connection cannot read host files. Pair again with a new link to view it.';
  }
  return 'The server could not prepare this audio.';
}

/** A PDF mints through the image `workspace-file` tag and fails with the same server tags. */
export function pdfPreviewErrorText(message: string): string {
  if (message.indexOf('AssetWorkspaceAssetNotFoundError') >= 0) {
    return 'This file no longer exists.';
  }
  if (message.indexOf('AssetPreviewTypeValidationError') >= 0) {
    return 'The server does not serve this file as PDF.';
  }
  if (message.indexOf('AssetWorkspacePathValidationError') >= 0 ||
    message.indexOf('AssetWorkspaceContextNotFoundError') >= 0 ||
    message.indexOf('AssetWorkspaceResolutionError') >= 0) {
    return 'This file is outside the workspace.';
  }
  if (message.indexOf('missing required scope') >= 0 ||
    message.indexOf('EnvironmentAuthorizationError') >= 0) {
    return 'This connection cannot read host files. Pair again with a new link to view it.';
  }
  return 'The server could not prepare this PDF.';
}

interface DelimitedPreviewTable {
  rows: string[][];
  truncated: boolean;
}

export function isMarkdownPreviewPath(path: string): boolean {
  const lower: string = path.toLowerCase();
  return lower.endsWith('.md') || lower.endsWith('.markdown') || lower.endsWith('.mdx');
}

export function isDelimitedPreviewPath(path: string): boolean {
  const lower: string = path.toLowerCase();
  return lower.endsWith('.csv') || lower.endsWith('.tsv');
}

export function delimitedPreviewDelimiter(path: string): string {
  return path.toLowerCase().endsWith('.tsv') ? '\t' : ',';
}

/** Lightweight CSV/TSV preview (apps/mobile DelimitedFilePreview limits). */
export function parseDelimitedPreviewText(
  text: string,
  delimiter: string,
  maxRows: number = 100,
  maxColumns: number = 30,
  maxCellLength: number = 2000,
): DelimitedPreviewTable {
  const rows: string[][] = [];
  let row: string[] = [];
  let cell: string = '';
  let quoted: boolean = false;
  let truncated: boolean = false;
  let index: number = text.length > 0 && text.charCodeAt(0) === 0xfeff ? 1 : 0;
  const endCell = (): void => {
    if (cell.length > maxCellLength) {
      cell = cell.substring(0, maxCellLength);
      truncated = true;
    }
    if (row.length < maxColumns) {
      row.push(cell);
    } else {
      truncated = true;
    }
    cell = '';
  };
  while (index < text.length) {
    const ch: string = text.charAt(index);
    if (ch === '"') {
      if (quoted && index + 1 < text.length && text.charAt(index + 1) === '"') {
        if (cell.length <= maxCellLength) {
          cell += '"';
        } else {
          truncated = true;
        }
        index += 2;
        continue;
      }
      if (quoted || cell.length === 0) {
        quoted = !quoted;
        index += 1;
        continue;
      }
    }
    if (!quoted && (ch === delimiter || ch === '\n' || ch === '\r')) {
      endCell();
      if (ch !== delimiter) {
        rows.push(row);
        row = [];
        if (ch === '\r' && index + 1 < text.length && text.charAt(index + 1) === '\n') {
          index += 1;
        }
        if (rows.length === maxRows) {
          truncated = truncated || index < text.length - 1;
          return { rows: rows, truncated: truncated };
        }
      }
      index += 1;
      continue;
    }
    if (cell.length <= maxCellLength) {
      cell += ch;
    } else {
      truncated = true;
    }
    index += 1;
  }
  if (cell.length > 0 || row.length > 0) {
    endCell();
    rows.push(row);
  }
  return { rows: rows, truncated: truncated || quoted };
}

export function isSourcePreviewPath(path: string): boolean {
  const lower: string = path.toLowerCase();
  const suffixes: string[] = [
    '.ts', '.tsx', '.js', '.jsx', '.mjs', '.cjs', '.json', '.json5', '.ets', '.swift',
    '.kt', '.java', '.go', '.rs', '.py', '.rb', '.php', '.css', '.scss', '.less',
    '.html', '.xml', '.yml', '.yaml', '.toml', '.sh', '.bash', '.zsh', '.sql',
  ];
  for (let i: number = 0; i < suffixes.length; i++) {
    if (lower.endsWith(suffixes[i])) {
      return true;
    }
  }
  return false;
}

export function buildSourcePreviewLines(text: string, maxLines: number = 4000): string[] {
  const raw: string[] = text.split('\n');
  if (raw.length <= maxLines) {
    return raw;
  }
  const out: string[] = raw.slice(0, maxLines);
  out.push(`… truncated after ${maxLines} lines on this device`);
  return out;
}


class FilesRowDataSource implements IDataSource {
  private items: FilesRowView[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): FilesRowView {
    return this.items[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  replaceData(next: FilesRowView[]): void {
    this.items = next;
    for (let i: number = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }
}

/**
 * One tree row. It owns the long-press menu so the menu can read the row it belongs to
 * without passing builder parameters, which ArkUI's CustomBuilder does not carry.
 */
@Component
struct FilesTreeRow {
  @Prop row: FilesRowView = EMPTY_FILES_ROW;
  onPress: () => void = (): void => {};
  onCopyPath: (path: string) => void = (_path: string): void => {};
  onCopyContents: (path: string) => void = (_path: string): void => {};

  @Builder
  private RowContextMenu() {
    Menu() {
      MenuItem({ content: 'Copy path' })
        .onClick(() => {
          this.onCopyPath(this.row.path);
        });
      if (this.row.kind !== 'directory') {
        MenuItem({ content: 'Copy file contents' })
          .onClick(() => {
            this.onCopyContents(this.row.path);
          });
      }
    }
  }

  build() {
    Row({ space: 6 }) {
      if (this.row.kind === 'directory') {
        SymbolGlyph(this.row.expanded ? $r('sys.symbol.chevron_down') : $r('sys.symbol.chevron_right'))
          .fontSize(12)
          .fontColor([IosTheme.FOREGROUND_MUTED])
          .accessibilityLevel('no');
      } else {
        Row().width(12).height(12);
      }
      FileIcon({
        path: this.row.path,
        kind: this.row.kind,
        iconSize: 17,
      });
      Column({ space: 1 }) {
        Text(this.row.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.row.ancestor ? IosTheme.FOREGROUND_MUTED : IosTheme.FOREGROUND)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%');
        if (this.row.errorText.length > 0) {
          Text('Could not load folder')
            .fontSize(11)
            .fontColor(IosTheme.DANGER_FG)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start);
      if (this.row.pending) {
        LoadingProgress()
          .width(14)
          .height(14)
          .color(IosTheme.FOREGROUND_MUTED);
      }
    }
    .width('100%')
    .constraintSize({ minHeight: ROW_MIN_HEIGHT })
    .padding({ left: 8 + this.row.depth * ROW_INDENT_STEP, right: 12 })
    .margin({ left: 8, right: 8 })
    .borderRadius(12)
    .opacity(this.row.ignored ? IGNORED_ROW_OPACITY : 1)
    .alignItems(VerticalAlign.Center)
    .accessibilityText(this.row.path)
    .onClick(() => {
      this.onPress();
    })
    .bindContextMenu(this.RowContextMenu, ResponseType.LongPress);
  }
}

/**
 * The thread's workspace as an iOS-style Files screen: back, project subtitle,
 * that search, inline directory tree, the existing RPC text preview, a native image preview
 * for the common raster formats, a native video preview for the server's video types,
 * a native audio player for the server's audio types, and a native PDF viewer for the
 * server's `application/pdf` files.
 *
 * The controller owns placement and supplies `cwd`, `projectName`, a live
 * `FilesStore`, `contextKey` (environment + thread + connection identity),
 * `threadId` (the bound thread, empty for a draft) and `httpBaseUrl` (the
 * environment origin the signed asset URL is joined to).
 * Bump `contextKey` when any of those change; the page then reloads from root.
 */
@Component
export struct ThreadFiles {
  @Prop @Watch('onContextChanged') cwd: string = '';
  @Prop projectName: string = '';
  @Prop @Watch('onContextChanged') contextKey: string = '';
  /**
   * The bound thread whose workspace `assets.createUrl` checks the path against. Empty
   * means a draft, which mints the relative path against `cwd` instead.
   */
  @Prop threadId: string = '';
  /** This environment's HTTP origin; the signed asset URL is only ever joined to it. */
  @Prop httpBaseUrl: string = '';
  @Prop initialPreviewPath: string = '';

  /** Not @Prop: a class instance passed at construction; contextKey drives reloads. */
  filesStore: FilesStore | null = null;
  /**
   * Live view of the current connection's FilesStore / client. Preferred over the plain
   * `filesStore` / `client` fields, which ArkUI only initialises at construction and which
   * therefore keep pointing at a dead socket after a reconnect (hardcore 0.1.21: Files
   * fell back to "Loading files" after a fast swipe / tapping a zip and never recovered).
   */
  filesConnectionRef: FilesConnectionRef | null = null;
  /**
   * Optional connected RPC client. Only used for `projects.listIgnoredFiles`; without it
   * the tree still loads and simply never dims ignored entries.
   */
  client: RpcClient | null = null;

  onBack: () => void = (): void => {};
  registerBackHandler: (handler: (() => boolean) | null) => void =
    (_handler: (() => boolean) | null): void => {};

  @State expandedPaths: string[] = [];
  @State searchActive: boolean = false;
  @State searchQuery: string = '';
  @State searchPending: boolean = false;
  @State searchError: string = '';
  @State searchTruncated: boolean = false;
  @State rootPending: boolean = false;
  @State rootError: string = '';
  @State rootTruncated: boolean = false;
  @State rowCount: number = 0;
  @State refreshing: boolean = false;
  @State previewPath: string = '';
  @State previewName: string = '';
  @State previewKind: string = '';
  @State previewText: string = '';
  @State previewTableRows: string[][] = [];
  @State previewTableTruncated: boolean = false;
  @State previewSourceLines: string[] = [];
  @State previewTruncated: boolean = false;
  @State previewDeviceTruncated: boolean = false;
  @State previewPending: boolean = false;
  @State previewError: string = '';
  @State previewImageUrl: string = '';
  @State previewImagePending: boolean = false;
  @State previewImageError: string = '';
  @State previewVideoUrl: string = '';
  @State previewVideoPending: boolean = false;
  @State previewVideoError: string = '';
  @State previewAudioUrl: string = '';
  @State previewAudioPending: boolean = false;
  @State previewAudioError: string = '';
  @State previewPdfUrl: string = '';
  @State previewPdfPending: boolean = false;
  @State previewPdfError: string = '';

  private readonly rowsDataSource: FilesRowDataSource = new FilesRowDataSource();
  /** Listing caches are plain maps: only the row array is observed by ArkUI. */
  private entriesByDirectory: Map<string, FileEntry[]> = new Map<string, FileEntry[]>();
  private errorsByDirectory: Map<string, string> = new Map<string, string>();
  private loadingDirectories: Set<string> = new Set<string>();
  private ignoredPaths: Set<string> = new Set<string>();
  private searchEntries: FileEntry[] = [];
  private searchTimer: number = -1;
  private generation: number = 0;
  private lastWorkspaceIdentity: string = '';
  private rootDeadlineTimer: number = -1;

  aboutToAppear(): void {
    this.registerBackHandler((): boolean => this.handleInnerBack());
    this.lastWorkspaceIdentity = this.workspaceIdentity();
    this.resetAndLoad();
    this.maybeOpenInitialPreview();
  }

  private maybeOpenInitialPreview(): void {
    const raw: string = this.initialPreviewPath.trim();
    if (raw.length === 0) {
      return;
    }
    let clean: string = raw.split('#')[0];
    const colonLine: number = clean.search(/:\d+(?::\d+)?$/);
    if (colonLine > 0) {
      clean = clean.substring(0, colonLine);
    }
    let rel: string = clean;
    const root: string = this.cwd.trim().replace(/\/+$/, '');
    if (root.length > 0 && rel.startsWith(`${root}/`)) {
      rel = rel.substring(root.length + 1);
    }
    rel = rel.replace(/^\.\//, '');
    const slash: number = Math.max(rel.lastIndexOf('/'), rel.lastIndexOf('\\'));
    const name: string = slash >= 0 ? rel.substring(slash + 1) : rel;
    if (rel.length === 0 || name.length === 0) {
      return;
    }
    const row: FilesRowView = {
      path: rel,
      name: name,
      kind: 'file',
      depth: 0,
      expanded: false,
      pending: false,
      ancestor: false,
      errorText: '',
      ignored: false,
    };
    void this.openPreview(row);
  }

  aboutToDisappear(): void {
    this.registerBackHandler(null);
    this.generation++;
    this.clearSearchTimer();
    this.clearRootDeadline();
  }

  private handleInnerBack(): boolean {
    if (this.previewPath.length > 0) {
      this.closePreview();
      return true;
    }
    if (this.searchActive) {
      this.exitSearch();
      return true;
    }
    return false;
  }

  private clearSearchTimer(): void {
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
  }

  /**
   * contextKey = `<connectionEpoch>|thread|<threadId>|<root>`. A socket drop / reconnect
   * bumps connectionEpoch only. Hardcore 0.1.21: every such bump ran resetAndLoad, which
   * cleared the tree (and an open preview) into "Loading files"; the reload then went to the
   * FilesStore captured at construction, i.e. the dead socket, and never settled.
   * A reconnect now keeps the tree, expansion and preview, and refreshes in the background
   * through the live store.
   */
  onContextChanged(): void {
    const identity: string = this.workspaceIdentity();
    if (identity === this.lastWorkspaceIdentity) {
      hilog.info(FILES_LOG_DOMAIN, FILES_LOG_TAG,
        'context refresh, same workspace: keep rows=%{public}d preview=%{public}s',
        this.rowCount, this.previewKind);
      this.refreshKeepingContent();
      return;
    }
    this.lastWorkspaceIdentity = identity;
    this.resetAndLoad();
  }

  /** Thread / draft identity carried by contextKey, without the leading connection epoch. */
  private workspaceIdentity(): string {
    const key: string = this.contextKey;
    const sep: number = key.indexOf('|');
    return sep >= 0 ? key.substring(sep + 1) : key;
  }

  private resetAndLoad(): void {
    this.generation++;
    this.clearSearchTimer();
    this.entriesByDirectory.clear();
    this.errorsByDirectory.clear();
    this.loadingDirectories.clear();
    this.ignoredPaths = new Set<string>();
    this.expandedPaths = [];
    this.searchEntries = [];
    this.searchError = '';
    this.searchTruncated = false;
    this.searchQuery = '';
    this.searchActive = false;
    this.rootError = '';
    this.rootTruncated = false;
    this.rootPending = false;
    this.refreshing = false;
    this.closePreview();
    this.rebuildRows();
    this.loadRoot();
    // Ignore dimming never blocks the tree: it lands when it lands.
    this.loadIgnoredPaths();
  }

  private liveFilesStore(): FilesStore | null {
    const ref: FilesConnectionRef | null = this.filesConnectionRef;
    return ref !== null ? ref.filesStore : this.filesStore;
  }

  private liveClient(): RpcClient | null {
    const ref: FilesConnectionRef | null = this.filesConnectionRef;
    return ref !== null ? ref.client : this.client;
  }

  private hasContext(): boolean {
    return this.liveFilesStore() !== null && this.cwd.trim().length > 0;
  }

  private isSearching(): boolean {
    return this.searchActive && this.searchQuery.trim().length > 0;
  }

  private rebuildRows(): void {
    let rows: FilesRowView[] = [];
    if (this.isSearching()) {
      rows = buildSearchRows(this.searchEntries, this.ignoredPaths);
    } else if (!this.searchActive) {
      rows = buildTreeRows(
        this.entriesByDirectory,
        this.errorsByDirectory,
        this.expandedPaths,
        this.loadingPaths(),
        this.ignoredPaths,
      );
    }
    this.rowsDataSource.replaceData(rows);
    this.rowCount = rows.length;
  }

  /**
   * Fetches the git-ignored paths for dimming. A failure is intentionally silent: the
   * listing is a presentation nicety, and the tree must never wait on it.
   */
  private async loadIgnoredPaths(): Promise<void> {
    const client: RpcClient | null = this.liveClient();
    if (client === null || !this.hasContext()) {
      return;
    }
    const generation: number = this.generation;
    const payload: ListIgnoredFilesPayload = { cwd: this.cwd.trim() };
    try {
      const raw: object = await client.request(METHOD_LIST_IGNORED_FILES, payload);
      if (generation !== this.generation) {
        return;
      }
      const next: Set<string> = parseIgnoredPaths(raw);
      if (next.size === 0) {
        return;
      }
      this.ignoredPaths = next;
      this.rebuildRows();
    } catch (_caught) {
      // Dimming is optional; without it the tree renders exactly as before.
    }
  }

  private loadingPaths(): string[] {
    const out: string[] = [];
    this.loadingDirectories.forEach((path: string): void => {
      out.push(path);
    });
    return out;
  }

  /**
   * Loads the root listing. Rows already on screen are never cleared by a failed or
   * unanswered reload: a failure only replaces the tree when there is nothing to show.
   * `restart` bumps the generation so replies of earlier root loads are ignored.
   */
  private async loadRoot(restart: boolean = false): Promise<void> {
    if (restart) {
      this.generation++;
    }
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null || this.cwd.trim().length === 0) {
      // Disconnected (teardown nulls the store) — keep whatever is on screen. With no rows,
      // the deadline turns the spinner into an error with Retry instead of an endless
      // "Loading files".
      if (!this.entriesByDirectory.has(ROOT_DIRECTORY)) {
        this.rootPending = true;
        this.armRootDeadline(this.generation, 'no connection');
      }
      return;
    }
    const generation: number = this.generation;
    const hadRows: boolean = this.entriesByDirectory.has(ROOT_DIRECTORY);
    this.rootPending = !hadRows;
    if (!hadRows) {
      this.rootError = '';
    }
    this.armRootDeadline(generation, 'listing');
    try {
      const listing = await store.listEntries(this.cwd, ROOT_DIRECTORY);
      if (generation !== this.generation) {
        return;
      }
      this.clearRootDeadline();
      this.entriesByDirectory.set(ROOT_DIRECTORY, filterDirectChildren(
        listing.entries,
        ROOT_DIRECTORY,
      ));
      this.rootTruncated = listing.truncated;
      this.errorsByDirectory.delete(ROOT_DIRECTORY);
      this.rootError = '';
      hilog.info(FILES_LOG_DOMAIN, FILES_LOG_TAG, 'root listing ok entries=%{public}d',
        listing.entries.length);
    } catch (caught) {
      if (generation !== this.generation) {
        return;
      }
      this.clearRootDeadline();
      const message: string = formatErrorMessage(caught as Object);
      hilog.info(FILES_LOG_DOMAIN, FILES_LOG_TAG, 'root listing failed keptRows=%{public}s',
        `${hadRows}`);
      if (!this.entriesByDirectory.has(ROOT_DIRECTORY)) {
        this.rootError = message;
      }
    } finally {
      if (generation === this.generation) {
        this.rootPending = false;
        this.rebuildRows();
      }
    }
  }

  /**
   * Reconnect / context refresh for the same workspace: keep the tree, expanded folders,
   * search and an open preview; reload listings in the background through the live store.
   */
  private refreshKeepingContent(): void {
    this.generation++;
    const expanded: string[] = this.expandedPaths.slice();
    void this.loadRoot();
    this.loadIgnoredPaths();
    for (let i: number = 0; i < expanded.length; i++) {
      if (this.entriesByDirectory.has(expanded[i])) {
        void this.reloadDirectoryKeepingContent(expanded[i]);
      } else {
        void this.loadDirectory(expanded[i]);
      }
    }
    if (this.isSearching()) {
      void this.runSearch(this.searchQuery.trim());
    }
  }

  /** Reloads one expanded directory without dropping its current children on failure. */
  private async reloadDirectoryKeepingContent(directory: string): Promise<void> {
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null || directory.length === 0 || this.cwd.trim().length === 0) {
      return;
    }
    const generation: number = this.generation;
    try {
      const listing = await store.listEntries(this.cwd, directory);
      if (generation !== this.generation) {
        return;
      }
      this.entriesByDirectory.set(directory, filterDirectChildren(listing.entries, directory));
      this.errorsByDirectory.delete(directory);
      this.rebuildRows();
    } catch (_caught) {
      // Keep the previous children of this folder.
    }
  }

  private armRootDeadline(generation: number, reason: string): void {
    this.clearRootDeadline();
    this.rootDeadlineTimer = setTimeout((): void => {
      this.rootDeadlineTimer = -1;
      if (generation !== this.generation) {
        return;
      }
      if (this.entriesByDirectory.has(ROOT_DIRECTORY)) {
        return;
      }
      hilog.info(FILES_LOG_DOMAIN, FILES_LOG_TAG, 'root listing deadline (%{public}s)', reason);
      this.generation++;
      this.rootPending = false;
      this.rootError = 'The file list did not load. Check the connection and try again.';
      this.rebuildRows();
    }, ROOT_LISTING_DEADLINE_MS);
  }

  private clearRootDeadline(): void {
    if (this.rootDeadlineTimer >= 0) {
      clearTimeout(this.rootDeadlineTimer);
      this.rootDeadlineTimer = -1;
    }
  }

  private async loadDirectory(directory: string): Promise<void> {
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null || directory.length === 0 || this.loadingDirectories.has(directory)) {
      return;
    }
    const generation: number = this.generation;
    this.loadingDirectories.add(directory);
    this.rebuildRows();
    try {
      const listing = await store.listEntries(this.cwd, directory);
      if (generation !== this.generation) {
        return;
      }
      this.entriesByDirectory.set(directory, filterDirectChildren(listing.entries, directory));
      this.errorsByDirectory.delete(directory);
    } catch (caught) {
      if (generation !== this.generation) {
        return;
      }
      this.errorsByDirectory.set(directory, formatErrorMessage(caught as Object));
    } finally {
      if (generation === this.generation) {
        this.loadingDirectories.delete(directory);
        this.rebuildRows();
      }
    }
  }

  private toggleDirectory(row: FilesRowView): void {
    const index: number = this.expandedPaths.indexOf(row.path);
    if (index >= 0) {
      const next: string[] = this.expandedPaths.slice();
      next.splice(index, 1);
      this.expandedPaths = next;
      this.rebuildRows();
      return;
    }
    if (row.depth >= ROW_MAX_INDENT_DEPTH) {
      return;
    }
    const next: string[] = this.expandedPaths.slice();
    next.push(row.path);
    this.expandedPaths = next;
    this.rebuildRows();
    if (!this.entriesByDirectory.has(row.path)) {
      this.loadDirectory(row.path);
    }
  }

  /** Search rows are flat; reveal a matched directory in the real tree instead. */
  private async revealDirectory(directory: string): Promise<void> {
    const generation: number = this.generation;
    this.clearSearchTimer();
    this.searchPending = false;
    this.searchActive = false;
    this.searchQuery = '';
    this.searchEntries = [];
    this.searchError = '';
    this.searchTruncated = false;
    const segments: string[] = directory.split('/');
    const next: string[] = this.expandedPaths.slice();
    let prefix: string = '';
    for (let i: number = 0; i < segments.length; i++) {
      prefix = prefix.length === 0 ? segments[i] : `${prefix}/${segments[i]}`;
      if (next.indexOf(prefix) < 0) {
        next.push(prefix);
      }
    }
    this.expandedPaths = next;
    this.rebuildRows();
    prefix = '';
    for (let i: number = 0; i < segments.length; i++) {
      prefix = prefix.length === 0 ? segments[i] : `${prefix}/${segments[i]}`;
      if (!this.entriesByDirectory.has(prefix)) {
        await this.loadDirectory(prefix);
        if (generation !== this.generation) {
          return;
        }
      }
    }
  }

  private handleRowPress(row: FilesRowView): void {
    if (row.kind === 'directory') {
      if (this.isSearching()) {
        this.revealDirectory(row.path);
      } else {
        this.toggleDirectory(row);
      }
      return;
    }
    this.openPreview(row);
  }

  private enterSearch(): void {
    this.searchActive = true;
    this.searchError = '';
    this.searchPending = false;
  }

  private exitSearch(): void {
    this.clearSearchTimer();
    this.searchActive = false;
    this.searchQuery = '';
    this.searchEntries = [];
    this.searchError = '';
    this.searchTruncated = false;
    this.searchPending = false;
    this.rebuildRows();
  }

  private handleSearchChange(value: string): void {
    const query: string = value.slice(0, SEARCH_QUERY_MAX_LENGTH);
    this.searchQuery = query;
    if (this.searchTimer >= 0) {
      clearTimeout(this.searchTimer);
      this.searchTimer = -1;
    }
    if (query.trim().length === 0) {
      this.searchEntries = [];
      this.searchError = '';
      this.searchTruncated = false;
      this.searchPending = false;
      this.rebuildRows();
      return;
    }
    this.searchPending = true;
    this.searchError = '';
    this.rebuildRows();
    this.searchTimer = setTimeout((): void => {
      this.searchTimer = -1;
      this.runSearch(query.trim());
    }, SEARCH_DEBOUNCE_MS);
  }

  private async runSearch(query: string): Promise<void> {
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null || query.length === 0) {
      this.searchPending = false;
      return;
    }
    const generation: number = this.generation;
    try {
      const listing = await store.searchEntries(this.cwd, query);
      if (generation !== this.generation || query !== this.searchQuery.trim()) {
        return;
      }
      this.searchEntries = listing.entries;
      this.searchTruncated = listing.truncated;
      this.searchError = '';
    } catch (caught) {
      if (generation !== this.generation || query !== this.searchQuery.trim()) {
        return;
      }
      // A failed refresh (e.g. reconnect) keeps the matches already shown.
      if (this.searchEntries.length === 0) {
        this.searchTruncated = false;
        this.searchError = formatErrorMessage(caught as Object);
      }
    } finally {
      if (generation === this.generation && query === this.searchQuery.trim()) {
        this.searchPending = false;
        this.rebuildRows();
      }
    }
  }

  private async openPreview(row: FilesRowView): Promise<void> {
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null) {
      return;
    }
    this.resetPdfState();
    if (isVideoPreviewPath(row.path)) {
      await this.openVideoPreview(store, row.path, row.name);
      return;
    }
    if (isAudioPreviewPath(row.path)) {
      await this.openAudioPreview(store, row.path, row.name);
      return;
    }
    if (isImagePreviewPath(row.path)) {
      await this.openImagePreview(store, row.path, row.name);
      return;
    }
    if (isPdfPreviewPath(row.path)) {
      await this.openPdfPreview(store, row.path, row.name);
      return;
    }
    if (isZipPreviewName(row.path, '')) {
      this.openZipPreview(row.path, row.name);
      return;
    }
    if (isMarkdownPreviewPath(row.path)) {
      await this.openMarkdownPreview(store, row.path, row.name);
      return;
    }
    if (isDelimitedPreviewPath(row.path)) {
      await this.openDelimitedPreview(store, row.path, row.name);
      return;
    }
    await this.openTextPreview(store, row.path, row.name);
  }

  private openZipPreview(path: string, name: string): void {
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_ZIP;
    this.previewText = '';
    this.previewError = '';
    this.previewPending = false;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
  }

  private async resolveZipUrl(path: string): Promise<string | null> {
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null) {
      return null;
    }
    try {
      const relativeUrl: string = await store.workspaceFileAssetUrl(this.cwd, path, this.threadId);
      return resolveAssetUrl(this.httpBaseUrl, relativeUrl);
    } catch (_caught) {
      return null;
    }
  }

  private async openTextPreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_TEXT;
    this.previewText = '';
    this.previewTableRows = [];
    this.previewTableTruncated = false;
    this.previewSourceLines = [];
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = true;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    try {
      const result: ReadFileResult = await store.readFile(this.cwd, path);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      if (!result.exists) {
        this.previewError = 'This file no longer exists.';
      } else {
        this.previewDeviceTruncated = result.contents.length > PREVIEW_RENDER_CHAR_LIMIT;
        this.previewText = result.contents.substring(0, PREVIEW_RENDER_CHAR_LIMIT);
        this.previewTruncated = result.truncated;
        if (isSourcePreviewPath(path)) {
          this.previewSourceLines = buildSourcePreviewLines(this.previewText);
        } else {
          this.previewSourceLines = [];
        }
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewError = previewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewPending = false;
      }
    }
  }

  private async openMarkdownPreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_MARKDOWN;
    this.previewText = '';
    this.previewTableRows = [];
    this.previewTableTruncated = false;
    this.previewSourceLines = [];
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = true;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    try {
      const result: ReadFileResult = await store.readFile(this.cwd, path);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      if (!result.exists) {
        this.previewError = 'This file no longer exists.';
      } else {
        this.previewDeviceTruncated = result.contents.length > PREVIEW_RENDER_CHAR_LIMIT;
        this.previewText = result.contents.substring(0, PREVIEW_RENDER_CHAR_LIMIT);
        this.previewTruncated = result.truncated;
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewError = previewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewPending = false;
      }
    }
  }

  private async openDelimitedPreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_TABLE;
    this.previewText = '';
    this.previewTableRows = [];
    this.previewTableTruncated = false;
    this.previewSourceLines = [];
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = true;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    try {
      const result: ReadFileResult = await store.readFile(this.cwd, path);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      if (!result.exists) {
        this.previewError = 'This file no longer exists.';
      } else {
        this.previewDeviceTruncated = result.contents.length > PREVIEW_RENDER_CHAR_LIMIT;
        const clipped: string = result.contents.substring(0, PREVIEW_RENDER_CHAR_LIMIT);
        this.previewText = clipped;
        this.previewTruncated = result.truncated;
        const table: DelimitedPreviewTable = parseDelimitedPreviewText(
          clipped,
          delimitedPreviewDelimiter(path),
        );
        this.previewTableRows = table.rows;
        this.previewTableTruncated = table.truncated;
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewError = previewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewPending = false;
      }
    }
  }

  /**
   * Mints the signed URL for one image and hands it to the image component. The mint goes
   * through the server's own `assets.createUrl` path check, so a thread page names the
   * thread and a draft page names its cwd; nothing here reads the file over RPC.
   */
  private async openImagePreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_IMAGE;
    this.previewText = '';
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = false;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    this.previewImagePending = true;
    try {
      const relativeUrl: string = await store.workspaceFileAssetUrl(this.cwd, path, this.threadId);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const url: string | null = resolveAssetUrl(this.httpBaseUrl, relativeUrl);
      if (url === null) {
        this.previewImageError = 'This image cannot be loaded from this connection.';
      } else {
        this.previewImageUrl = url;
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewImageError = imagePreviewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewImagePending = false;
      }
    }
  }

  private retryImagePreview(): void {
    const store: FilesStore | null = this.liveFilesStore();
    const path: string = this.previewPath;
    if (store === null || path.length === 0) {
      return;
    }
    this.openImagePreview(store, path, this.previewName);
  }

  private resetImageState(): void {
    this.previewImageUrl = '';
    this.previewImagePending = false;
    this.previewImageError = '';
  }

  /**
   * Mints the signed URL for one video. A thread can only serve video under `media-file`,
   * so the store picks that tag; the path checks still belong to the server, and nothing
   * here reads the file over RPC.
   */
  private async openVideoPreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_VIDEO;
    this.previewText = '';
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = false;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    this.previewVideoPending = true;
    try {
      const relativeUrl: string = await store.workspaceMediaAssetUrl(this.cwd, path, this.threadId);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const url: string | null = resolveAssetUrl(this.httpBaseUrl, relativeUrl);
      if (url === null) {
        this.previewVideoError = 'This video cannot be loaded from this connection.';
      } else {
        this.previewVideoUrl = url;
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewVideoError = videoPreviewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewVideoPending = false;
      }
    }
  }

  private retryVideoPreview(): void {
    const store: FilesStore | null = this.liveFilesStore();
    const path: string = this.previewPath;
    if (store === null || path.length === 0) {
      return;
    }
    this.openVideoPreview(store, path, this.previewName);
  }

  private resetVideoState(): void {
    this.previewVideoUrl = '';
    this.previewVideoPending = false;
    this.previewVideoError = '';
  }

  /**
   * Mints the signed URL for one audio file. It shares `workspaceMediaAssetUrl` with video:
   * a thread serves both under `media-file`, and a draft's own tag already covers media.
   * The path checks still belong to the server, and nothing here reads the file over RPC.
   */
  private async openAudioPreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_AUDIO;
    this.previewText = '';
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = false;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    this.previewAudioPending = true;
    try {
      const relativeUrl: string = await store.workspaceMediaAssetUrl(this.cwd, path, this.threadId);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const url: string | null = resolveAssetUrl(this.httpBaseUrl, relativeUrl);
      if (url === null) {
        this.previewAudioError = 'This audio cannot be loaded from this connection.';
      } else {
        this.previewAudioUrl = url;
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewAudioError = audioPreviewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewAudioPending = false;
      }
    }
  }

  private retryAudioPreview(): void {
    const store: FilesStore | null = this.liveFilesStore();
    const path: string = this.previewPath;
    if (store === null || path.length === 0) {
      return;
    }
    this.openAudioPreview(store, path, this.previewName);
  }

  private resetAudioState(): void {
    this.previewAudioUrl = '';
    this.previewAudioPending = false;
    this.previewAudioError = '';
  }

  /**
   * Mints the signed URL for one PDF. It uses the image `workspace-file` tag: the server
   * serves PDF as an inline preview under that tag, and the path checks stay server-side.
   * The viewer needs a local path, so it streams this same-origin URL into its own cache file.
   */
  private async openPdfPreview(store: FilesStore, path: string, name: string): Promise<void> {
    const generation: number = this.generation;
    this.previewPath = path;
    this.previewName = name;
    this.previewKind = PREVIEW_KIND_PDF;
    this.previewText = '';
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewError = '';
    this.previewPending = false;
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    this.resetPdfState();
    this.previewPdfPending = true;
    try {
      const relativeUrl: string = await store.workspaceFileAssetUrl(this.cwd, path, this.threadId);
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const url: string | null = resolveAssetUrl(this.httpBaseUrl, relativeUrl);
      if (url === null) {
        this.previewPdfError = 'This PDF cannot be loaded from this connection.';
      } else {
        this.previewPdfUrl = url;
      }
    } catch (caught) {
      if (generation !== this.generation || this.previewPath !== path) {
        return;
      }
      const message: string = formatErrorMessage(caught as Object);
      this.previewPdfError = pdfPreviewErrorText(message);
    } finally {
      if (generation === this.generation && this.previewPath === path) {
        this.previewPdfPending = false;
      }
    }
  }

  private retryPdfPreview(): void {
    const store: FilesStore | null = this.liveFilesStore();
    const path: string = this.previewPath;
    if (store === null || path.length === 0) {
      return;
    }
    this.openPdfPreview(store, path, this.previewName);
  }

  private resetPdfState(): void {
    this.previewPdfUrl = '';
    this.previewPdfPending = false;
    this.previewPdfError = '';
  }

  private closePreview(): void {
    this.previewPath = '';
    this.previewName = '';
    this.previewKind = '';
    this.previewText = '';
    this.previewTruncated = false;
    this.previewDeviceTruncated = false;
    this.previewPending = false;
    this.previewError = '';
    this.resetImageState();
    this.resetVideoState();
    this.resetAudioState();
    this.resetPdfState();
  }

  /** `a/b.ts` inside `/repo` -> `/repo/a/b.ts`; empty cwd keeps the relative path. */
  private absolutePath(path: string): string {
    const base: string = this.cwd.trim();
    if (base.length === 0 || path.length === 0) {
      return path;
    }
    return base.endsWith('/') ? `${base}${path}` : `${base}/${path}`;
  }

  private async writeClipboard(text: string, toast: string): Promise<void> {
    try {
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      await pasteboard.getSystemPasteboard().setData(data);
      this.getUIContext().getPromptAction().showToast({ message: toast });
    } catch (_caught) {
      this.getUIContext().getPromptAction().showToast({ message: 'Could not copy to the clipboard' });
    }
  }

  private copyPath(path: string): void {
    this.writeClipboard(this.absolutePath(path), 'Path copied');
  }

  /** Reads the file fresh so a truncated preview never truncates the copied text. */
  private async copyFileContents(path: string): Promise<void> {
    const store: FilesStore | null = this.liveFilesStore();
    if (store === null || path.length === 0) {
      return;
    }
    try {
      const result: ReadFileResult = await store.readFile(this.cwd, path);
      if (!result.exists) {
        this.getUIContext().getPromptAction().showToast({ message: 'This file no longer exists' });
        return;
      }
      await this.writeClipboard(result.contents, 'File contents copied');
    } catch (_caught) {
      this.getUIContext().getPromptAction().showToast({ message: 'Could not read this file' });
    }
  }

  @Builder
  private PreviewContextMenu() {
    Menu() {
      MenuItem({ content: 'Copy path' })
        .onClick(() => {
          this.copyPath(this.previewPath);
        });
      if (this.previewKind !== PREVIEW_KIND_IMAGE && this.previewKind !== PREVIEW_KIND_VIDEO &&
        this.previewKind !== PREVIEW_KIND_AUDIO && this.previewKind !== PREVIEW_KIND_PDF) {
        MenuItem({ content: 'Copy file contents' })
          .onClick(() => {
            this.copyFileContents(this.previewPath);
          });
      }
    }
  }

  private async refreshAll(): Promise<void> {
    const generation: number = this.generation;
    const expanded: string[] = this.expandedPaths.slice();
    if (this.isSearching()) {
      await this.runSearch(this.searchQuery.trim());
    }
    await this.loadRoot();
    this.loadIgnoredPaths();
    for (let i: number = 0; i < expanded.length; i++) {
      await this.loadDirectory(expanded[i]);
      if (generation !== this.generation) {
        return;
      }
    }
    if (generation === this.generation) {
      this.refreshing = false;
      this.rebuildRows();
    }
  }

  @Builder
  private BackIcon() {
    SymbolGlyph($r('sys.symbol.chevron_left'))
      .fontSize(16)
      .fontColor([IosTheme.FOREGROUND])
      .accessibilityLevel('no');
  }

  @Builder
  private SearchGlyph(color: string) {
    SymbolGlyph($r('sys.symbol.magnifyingglass'))
      .fontSize(18)
      .fontColor([color])
      .accessibilityLevel('no');
  }

  @Builder
  private HeaderBar() {
    Row({ space: 8 }) {
      Row() {
        this.BackIcon();
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor(IosTheme.ROW_HOVER_BG)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .accessibilityText('Back')
      .onClick(() => {
        if (!this.handleInnerBack()) {
          this.onBack();
        }
      });

      if (this.searchActive) {
        Row({ space: 8 }) {
          this.SearchGlyph(IosTheme.FOREGROUND_TERTIARY);
          TextInput({ placeholder: 'Search files', text: this.searchQuery })
            .id(SEARCH_INPUT_ID)
            .onAppear((): void => {
              try {
                this.getUIContext().getFocusController().requestFocus(SEARCH_INPUT_ID);
              } catch (_caught) {
                // The input remains available to tap if the focus target changed.
              }
            })
            .layoutWeight(1)
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND)
            .placeholderColor(IosTheme.FOREGROUND_MUTED)
            .backgroundColor(Color.Transparent)
            .padding({ left: 0, right: 0, top: 4, bottom: 4 })
            .onChange((value: string): void => {
              this.handleSearchChange(value);
            });
        }
        .layoutWeight(1)
        .height(40)
        .padding({ left: 12, right: 12 })
        .borderRadius(12)
        .backgroundColor(IosTheme.ROW_HOVER_BG);

        Text('Cancel')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND)
          .padding({ left: 4, right: 4 })
          .onClick(() => {
            this.exitSearch();
          });
      } else {
        Column({ space: 1 }) {
          Text('Files')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
          Text(this.projectName.length > 0 ? this.projectName : this.cwd)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        if (this.hasContext()) {
          Row() {
            this.SearchGlyph(IosTheme.FOREGROUND);
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .accessibilityText('Search files')
          .onClick(() => {
            this.enterSearch();
          });
        }
      }
    }
    .width('100%')
    .padding({ left: 12, right: 14, top: 6, bottom: 6 })
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  @Builder
  private EmptyState(title: string, detail: string) {
    Column({ space: 8 }) {
      Text(title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.FOREGROUND)
        .textAlign(TextAlign.Center);
      if (detail.length > 0) {
        Text(detail)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center)
          .copyOption(CopyOptions.LocalDevice);
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private BottomSearchBar() {
    Row({ space: 8 }) {
      this.SearchGlyph(IosTheme.FOREGROUND_TERTIARY);
      Text('Search files')
        .fontSize(15)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .layoutWeight(1);
    }
    .width('100%')
    .height(40)
    .padding({ left: 12, right: 12 })
    .borderRadius(12)
    .backgroundColor(IosTheme.CARD_BG)
    .border({ width: 1, color: IosTheme.BORDER })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.enterSearch();
    });
  }

  @Builder
  private ListBody() {
    if (!this.hasContext() && this.rowCount === 0 && this.rootError.length > 0) {
      Column({ space: 10 }) {
        Text('Files unavailable')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.DANGER_FG);
        Text(this.rootError)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center)
          .copyOption(CopyOptions.LocalDevice);
        Button('Retry')
          .height(34)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.loadRoot(true);
          });
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .padding(24);
    } else if (!this.hasContext() && this.rowCount === 0 && !this.rootPending) {
      this.EmptyState('Files unavailable', 'This thread does not have an active workspace path.');
    } else if ((this.rootPending || !this.hasContext()) && this.rowCount === 0) {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Loading files')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor(IosTheme.FOREGROUND);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else if (this.rootError.length > 0 && this.rowCount === 0) {
      Column({ space: 10 }) {
        Text('Files unavailable')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.DANGER_FG);
        Text(this.rootError)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center)
          .copyOption(CopyOptions.LocalDevice);
        Button('Retry')
          .height(34)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.loadRoot();
          });
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .padding(24);
    } else if (this.isSearching() && this.searchError.length > 0) {
      Column({ space: 10 }) {
        Text('Search failed')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(IosTheme.DANGER_FG);
        Text(this.searchError)
          .fontSize(13)
          .fontColor(IosTheme.FOREGROUND_MUTED)
          .textAlign(TextAlign.Center)
          .copyOption(CopyOptions.LocalDevice);
        Button('Retry')
          .height(34)
          .fontSize(13)
          .backgroundColor(IosTheme.ROW_HOVER_BG)
          .fontColor(IosTheme.FOREGROUND)
          .onClick(() => {
            this.runSearch(this.searchQuery.trim());
          });
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .padding(24);
    } else if (this.searchPending && this.rowCount === 0) {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Searching files')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else if (this.rowCount === 0) {
      if (this.searchActive && this.searchQuery.trim().length === 0) {
        this.EmptyState('Search files', 'Type a file or folder name.');
      } else {
        this.EmptyState(
          this.isSearching() ? 'No matching files' : 'No files',
          this.isSearching() ? `No files match "${this.searchQuery.trim()}"` : 'This folder is empty.',
        );
      }
    } else {
      Refresh({ refreshing: $$this.refreshing }) {
        List({ space: 0 }) {
          LazyForEach(
            this.rowsDataSource,
            (row: FilesRowView) => {
              ListItem() {
                FilesTreeRow({
                  row: row,
                  onPress: (): void => {
                    this.handleRowPress(row);
                  },
                  onCopyPath: (path: string): void => {
                    this.copyPath(path);
                  },
                  onCopyContents: (path: string): void => {
                    this.copyFileContents(path);
                  },
                });
              }
            },
            (row: FilesRowView): string => filesRowKey(row),
          );
          if (this.isSearching() && this.searchTruncated) {
            ListItem() {
              Text(`Showing the first ${SEARCH_ENTRIES_LIMIT} matches`)
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(14);
            }
          } else if (!this.isSearching() && this.rootTruncated) {
            ListItem() {
              Text('Some entries are hidden by the server')
                .fontSize(12)
                .fontColor(IosTheme.FOREGROUND_MUTED)
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding(14);
            }
          }
        }
        .width('100%')
        .height('100%')
        .edgeEffect(EdgeEffect.Spring);
      }
      .layoutWeight(1)
      .onRefreshing(() => {
        this.refreshing = true;
        this.refreshAll();
      });
    }
  }

  @Builder
  private ImagePreviewError(detail: string) {
    Column({ space: 10 }) {
      Text('Image unavailable')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(detail)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
      Button('Retry')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.retryImagePreview();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private ImagePreviewBody() {
    if (this.previewImagePending) {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Preparing image...')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else if (this.previewImageError.length > 0) {
      this.ImagePreviewError(this.previewImageError);
    } else if (this.previewImageUrl.length > 0) {
      Column() {
        ThreadFileImagePreview({
          uri: this.previewImageUrl,
          name: this.previewName,
          onRetry: (): void => {
            this.retryImagePreview();
          },
        });
      }
      .width('100%')
      .layoutWeight(1);
    } else {
      this.ImagePreviewError('This image cannot be loaded from this connection.');
    }
  }

  @Builder
  private VideoPreviewError(detail: string) {
    Column({ space: 10 }) {
      Text('Video unavailable')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(detail)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
      Button('Retry')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.retryVideoPreview();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private VideoPreviewBody() {
    if (this.previewVideoPending) {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Preparing video...')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else if (this.previewVideoError.length > 0) {
      this.VideoPreviewError(this.previewVideoError);
    } else if (this.previewVideoUrl.length > 0) {
      Column() {
        ThreadFileVideoPreview({
          uri: this.previewVideoUrl,
          name: this.previewName,
          onRetry: (): void => {
            this.retryVideoPreview();
          },
        });
      }
      .width('100%')
      .layoutWeight(1);
    } else {
      this.VideoPreviewError('This video cannot be loaded from this connection.');
    }
  }

  @Builder
  private AudioPreviewError(detail: string) {
    Column({ space: 10 }) {
      Text('Audio unavailable')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(detail)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
      Button('Retry')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.retryAudioPreview();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private AudioPreviewBody() {
    if (this.previewAudioPending) {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Preparing audio...')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else if (this.previewAudioError.length > 0) {
      this.AudioPreviewError(this.previewAudioError);
    } else if (this.previewAudioUrl.length > 0) {
      Column() {
        ThreadFileAudioPreview({
          uri: this.previewAudioUrl,
          onRetry: (): void => {
            this.retryAudioPreview();
          },
        });
      }
      .width('100%')
      .layoutWeight(1);
    } else {
      this.AudioPreviewError('This audio cannot be loaded from this connection.');
    }
  }

  @Builder
  private PdfPreviewError(detail: string) {
    Column({ space: 10 }) {
      Text('PDF unavailable')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(IosTheme.DANGER_FG);
      Text(detail)
        .fontSize(13)
        .fontColor(IosTheme.FOREGROUND_MUTED)
        .textAlign(TextAlign.Center)
        .copyOption(CopyOptions.LocalDevice);
      Button('Retry')
        .height(34)
        .fontSize(13)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .fontColor(IosTheme.FOREGROUND)
        .onClick(() => {
          this.retryPdfPreview();
        });
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .padding(24);
  }

  @Builder
  private PdfPreviewBody() {
    if (this.previewPdfPending) {
      Column({ space: 10 }) {
        LoadingProgress()
          .width(26)
          .height(26)
          .color(IosTheme.FOREGROUND_MUTED);
        Text('Preparing PDF...')
          .fontSize(15)
          .fontColor(IosTheme.FOREGROUND_MUTED);
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center);
    } else if (this.previewPdfError.length > 0) {
      this.PdfPreviewError(this.previewPdfError);
    } else if (this.previewPdfUrl.length > 0) {
      Column() {
        ThreadFilePdfPreview({
          uri: this.previewPdfUrl,
          onRetry: (): void => {
            this.retryPdfPreview();
          },
        });
      }
      .width('100%')
      .layoutWeight(1);
    } else {
      this.PdfPreviewError('This PDF cannot be loaded from this connection.');
    }
  }

  @Builder
  private PreviewOverlay() {
    Column() {
      Row({ space: 8 }) {
        Row() {
          this.BackIcon();
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(IosTheme.ROW_HOVER_BG)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .accessibilityText('Back to files')
        .onClick(() => {
          this.closePreview();
        });

        Column({ space: 1 }) {
          Text(this.previewName)
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(IosTheme.FOREGROUND)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%');
          Text(this.previewPath)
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
      .backgroundColor(IosTheme.SCREEN_BG)
      .bindContextMenu(this.PreviewContextMenu, ResponseType.LongPress);

      Divider()
        .strokeWidth('1px')
        .color(IosTheme.BORDER_SUBTLE);

      if (this.previewKind === PREVIEW_KIND_IMAGE) {
        this.ImagePreviewBody();
      } else if (this.previewKind === PREVIEW_KIND_VIDEO) {
        this.VideoPreviewBody();
      } else if (this.previewKind === PREVIEW_KIND_AUDIO) {
        this.AudioPreviewBody();
      } else if (this.previewKind === PREVIEW_KIND_PDF) {
        this.PdfPreviewBody();
      } else if (this.previewKind === PREVIEW_KIND_ZIP) {
        Column() {
          ThreadZipArchivePreview({
            archiveName: this.previewName,
            sizeBytes: 0,
            resolveUrl: (): Promise<string | null> => this.resolveZipUrl(this.previewPath),
            showBack: false,
            hideHeader: true,
          });
        }
        .width('100%')
        .layoutWeight(1);
      } else if (this.previewPending) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(26)
            .height(26)
            .color(IosTheme.FOREGROUND_MUTED);
          Text('Loading file...')
            .fontSize(15)
            .fontColor(IosTheme.FOREGROUND_MUTED);
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center);
      } else if (this.previewError.length > 0) {
        this.EmptyState('File unavailable', this.previewError);
      } else {
        if (this.previewTruncated) {
          Text('Preview limited to the first 1 MB of a truncated file.')
            .fontSize(12)
            .fontColor(IosTheme.WARNING_FG)
            .width('100%')
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .backgroundColor(IosTheme.WARNING_BG);
        }
        if (this.previewDeviceTruncated) {
          Text(`Showing the first ${PREVIEW_RENDER_CHAR_LIMIT} characters on this device.`)
            .fontSize(12)
            .fontColor(IosTheme.FOREGROUND_MUTED)
            .width('100%')
            .padding({ left: 16, right: 16, top: 10 })
            .backgroundColor(IosTheme.SCREEN_BG);
        }
        if (this.previewKind === PREVIEW_KIND_MARKDOWN) {
          Scroll() {
            Column() {
              MarkdownMessageContent({ text: this.previewText.length > 0 ? this.previewText : '_Empty markdown file._' });
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 24 })
            .alignItems(HorizontalAlign.Start);
          }
          .layoutWeight(1)
          .align(Alignment.TopStart)
          .width('100%');
        } else if (this.previewKind === PREVIEW_KIND_TABLE) {
          if (this.previewTableTruncated) {
            Text('Table limited to the first 100 rows and 30 columns. Source shows the rest.')
              .fontSize(12)
              .fontColor(IosTheme.FOREGROUND_MUTED)
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 4 });
          }
          Scroll() {
            Scroll() {
              Column({ space: 0 }) {
                ForEach(this.previewTableRows, (row: string[], rowIndex: number) => {
                  Row({ space: 0 }) {
                    ForEach(row, (cell: string, colIndex: number) => {
                      Text(cell.length > 0 ? cell : ' ')
                        .fontSize(12)
                        .fontFamily('monospace')
                        .fontColor(IosTheme.FOREGROUND)
                        .fontWeight(rowIndex === 0 ? FontWeight.Medium : FontWeight.Normal)
                        .width(140)
                        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
                        .border({
                          width: { right: 1, bottom: 1 },
                          color: IosTheme.BORDER,
                        })
                        .backgroundColor(rowIndex === 0 ? IosTheme.SUBTLE_BG : IosTheme.CARD_BG);
                    }, (cell: string, colIndex: number): string => `c${rowIndex}-${colIndex}-${cell.substring(0, 24)}`);
                  }
                  .width('auto');
                }, (row: string[], rowIndex: number): string => `r${rowIndex}-${row.length}`);
              }
              .alignItems(HorizontalAlign.Start)
              .padding({ left: 16, right: 16, top: 8, bottom: 24 });
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Auto)
            .width('100%');
          }
          .layoutWeight(1)
          .align(Alignment.TopStart)
          .width('100%');
        } else if (this.previewSourceLines.length > 0) {
          Scroll() {
            Column({ space: 0 }) {
              ForEach(this.previewSourceLines, (line: string, lineIndex: number) => {
                Row({ space: 0 }) {
                  Text(`${lineIndex + 1}`)
                    .fontSize(11)
                    .fontFamily('monospace')
                    .fontColor(IosTheme.FOREGROUND_TERTIARY)
                    .width(44)
                    .textAlign(TextAlign.End)
                    .padding({ right: 10 });
                  Text(line.length > 0 ? line : ' ')
                    .fontSize(12)
                    .fontFamily('monospace')
                    .fontColor(IosTheme.FOREGROUND)
                    .layoutWeight(1);
                }
                .width('100%')
                .padding({ left: 8, right: 12, top: 1, bottom: 1 })
                .alignItems(VerticalAlign.Top);
              }, (line: string, lineIndex: number): string => `L${lineIndex}:${line.substring(0, 32)}`);
            }
            .width('100%')
            .padding({ top: 8, bottom: 24 })
            .alignItems(HorizontalAlign.Start);
          }
          .layoutWeight(1)
          .align(Alignment.TopStart)
          .width('100%');
        } else {
          Scroll() {
            Text(this.previewText.length > 0 ? this.previewText : 'This file is empty.')
              .fontSize(13)
              .lineHeight(19)
              .fontColor(IosTheme.FOREGROUND)
              .width('100%')
              .padding({ left: 16, right: 16, top: 12, bottom: 24 })
              .copyOption(CopyOptions.LocalDevice);
          }
          .layoutWeight(1)
          .align(Alignment.TopStart)
          .width('100%');
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }

  build() {
    Stack() {
      Column() {
        this.HeaderBar();
        Divider()
          .strokeWidth('1px')
          .color(IosTheme.BORDER_SUBTLE);
        this.ListBody();
        if (!this.searchActive && this.hasContext()) {
          Row() {
            this.BottomSearchBar();
          }
          .width('100%')
          .padding({ left: 16, right: 16 });
          Column()
            .width('100%')
            .height(10);
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(IosTheme.SCREEN_BG);

      if (this.previewPath.length > 0) {
        this.PreviewOverlay();
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(IosTheme.SCREEN_BG);
  }
}
