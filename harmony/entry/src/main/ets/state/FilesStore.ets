import { RpcClient } from '../rpc/RpcClient';
import {
  type FileEntry,
  type ReadFileResult,
  parseListEntriesResult,
  parseReadFileResult,
} from '../net/EnvironmentApi';

const METHOD_LIST_ENTRIES: string = 'projects.listEntries';
const METHOD_SEARCH_ENTRIES: string = 'projects.searchEntries';
const METHOD_READ_FILE: string = 'projects.readFile';
/** contracts rpc.ts:525 projectsWriteFile; input/result project.ts:557-567. */
const METHOD_WRITE_FILE: string = 'projects.writeFile';
const METHOD_ASSETS_CREATE_URL: string = 'assets.createUrl';
/** Contracts cap `projects.searchEntries.limit` at 200; the page shows this same bound. */
export const SEARCH_ENTRIES_LIMIT: number = 200;
/** contracts AssetCreateUrlResult.relativeUrl: the only shape a mint may return. */
const ASSET_ROUTE_PREFIX: string = '/api/assets/';
/** contracts AssetResource tags a workspace path can be minted under. */
const ASSET_TAG_WORKSPACE_FILE: string = 'workspace-file';
const ASSET_TAG_DRAFT_WORKSPACE_FILE: string = 'draft-workspace-file';
/**
 * `workspace-file` refuses video and audio, so a thread mints them as `media-file` for the
 * same thread. A draft keeps its own tag, which the server already serves media under.
 * Mirrors apps/mobile `workspaceFileAssetUrl.ts`.
 */
const ASSET_TAG_MEDIA_FILE: string = 'media-file';
const ASSET_TAG_ATTACHMENT: string = 'attachment';

export interface DirListing {
  directoryPath: string;
  entries: FileEntry[];
  /** The server capped this listing; the caller must not treat it as complete. */
  truncated: boolean;
}

/** Both listing results carry `truncated`; the shared entry parser drops it. */
interface RawListingTruncation {
  truncated?: boolean;
}

interface ListEntriesPayload {
  cwd: string;
  directoryPath?: string;
}

interface SearchEntriesPayload {
  cwd: string;
  query: string;
  limit: number;
}

interface ReadFilePayload {
  cwd: string;
  relativePath: string;
}

interface WriteFilePayload {
  cwd: string;
  relativePath: string;
  contents: string;
}

interface RawWriteFileResult {
  relativePath?: string;
}

/** contracts AssetResource: `_tag` picks the tag this file is minted under. */
export interface WorkspaceFileAssetResource {
  _tag: string;
  threadId?: string;
  cwd?: string;
  path: string;
  /** media-file only: the path was written relative to the thread's workspace (contracts assets.ts:40). */
  hostOnly?: boolean;
}

/** contracts AssetResource: `_tag: "attachment"` mints one chat attachment URL. */
export interface AttachmentAssetResource {
  _tag: string;
  attachmentId: string;
  fileName?: string;
  mimeType?: string;
  disposition: string;
}

interface AssetCreateUrlPayload {
  resource: WorkspaceFileAssetResource | AttachmentAssetResource;
}

interface RawAssetCreateUrlResult {
  relativeUrl?: string;
}

function isWindowsAbsolutePath(path: string): boolean {
  return /^[A-Za-z]:[\\/]/.test(path) || path.startsWith('\\\\');
}

/** apps/mobile filePath.ts `isAbsolutePath`. */
export function isAbsolutePath(path: string): boolean {
  return path.startsWith('/') || isWindowsAbsolutePath(path);
}

/** apps/mobile filePath.ts `resolveWorkspaceFilePath`. */
export function resolveWorkspaceFilePath(cwd: string, relativePath: string): string {
  const base: string = cwd.trim();
  if (relativePath.length === 0 || isAbsolutePath(relativePath) || base.length === 0) {
    return relativePath;
  }
  const separator: string = isWindowsAbsolutePath(base) ? '\\' : '/';
  return base.endsWith(separator) ? `${base}${relativePath}` : `${base}${separator}${relativePath}`;
}

/**
 * apps/mobile `workspaceFileAssetUrl.ts`: a bound thread mints the resolved absolute path
 * against that thread, and a draft mints the relative path against its own cwd. Anything
 * else has no workspace the server could check the path against.
 *
 * `media` selects the tag a video or audio file needs in a thread; the draft tag serves
 * media as-is, so drafts ignore it.
 */
export function workspaceFileAssetResource(
  cwd: string,
  relativePath: string,
  threadId: string,
  media: boolean = false,
): WorkspaceFileAssetResource | null {
  const path: string = relativePath.trim();
  if (path.length === 0) {
    return null;
  }
  const thread: string = threadId.trim();
  if (thread.length > 0) {
    return {
      _tag: media ? ASSET_TAG_MEDIA_FILE : ASSET_TAG_WORKSPACE_FILE,
      threadId: thread,
      path: resolveWorkspaceFilePath(cwd, path),
    };
  }
  const draftCwd: string = cwd.trim();
  if (draftCwd.length === 0) {
    return null;
  }
  return { _tag: ASSET_TAG_DRAFT_WORKSPACE_FILE, cwd: draftCwd, path: path };
}

/**
 * Joins the minted relative URL to the environment this page is connected to. The URL is a
 * bearer credential for one file, so it is only ever accepted same-origin and never shown.
 */
export function resolveAssetUrl(httpBaseUrl: string, relativeUrl: string): string | null {
  let base: string = httpBaseUrl.trim();
  if (base.length === 0 || !relativeUrl.startsWith(ASSET_ROUTE_PREFIX)) {
    return null;
  }
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  const schemeEnd: number = base.indexOf('://');
  if (schemeEnd < 0 || base.length <= schemeEnd + 3) {
    return null;
  }
  return `${base}${relativeUrl}`;
}

export class FilesStore {
  private readonly client: RpcClient;

  constructor(client: RpcClient) {
    this.client = client;
  }

  async listEntries(cwd: string, directoryPath: string): Promise<DirListing> {
    const dir: string = directoryPath.trim();
    // Always send directoryPath, '' included. Without it the server answers
    // projects.listEntries from the whole-workspace search index (fff), whose picker
    // lock the watcher can hold for a long time; with '' it is a plain readdir of the
    // root, which is what apps/mobile sends for the root (directoryPath: "").
    const payload: ListEntriesPayload = { cwd: cwd.trim(), directoryPath: dir };
    const raw: object = await this.client.request(METHOD_LIST_ENTRIES, payload);
    return {
      directoryPath: dir,
      entries: parseListEntriesResult(raw, dir),
      truncated: (raw as RawListingTruncation).truncated === true,
    };
  }

  async searchEntries(cwd: string, query: string): Promise<DirListing> {
    const trimmedQuery: string = query.trim();
    const payload: SearchEntriesPayload = {
      cwd: cwd.trim(),
      query: trimmedQuery,
      limit: SEARCH_ENTRIES_LIMIT,
    };
    const raw: object = await this.client.request(METHOD_SEARCH_ENTRIES, payload);
    return {
      directoryPath: '',
      entries: parseListEntriesResult(raw, ''),
      truncated: (raw as RawListingTruncation).truncated === true,
    };
  }

  async readFile(cwd: string, relativePath: string): Promise<ReadFileResult> {
    const payload: ReadFilePayload = {
      cwd: cwd.trim(),
      relativePath: relativePath,
    };
    const raw: object = await this.client.request(METHOD_READ_FILE, payload);
    return parseReadFileResult(raw);
  }

  /** iOS projectCommands writeFile (client-runtime state/projectCommands.ts:247-262); replaces an existing file. */
  async writeFile(cwd: string, relativePath: string, contents: string): Promise<string> {
    const payload: WriteFilePayload = {
      cwd: cwd.trim(),
      relativePath: relativePath,
      contents: contents,
    };
    const raw: object = await this.client.request(METHOD_WRITE_FILE, payload);
    const result: RawWriteFileResult = raw as RawWriteFileResult;
    return typeof result.relativePath === 'string' ? result.relativePath : relativePath;
  }

  /**
   * Mints the same-origin, signed URL for one workspace file, through the official
   * `assets.createUrl` RPC and its server-side path/scope checks. The caller joins it with
   * `resolveAssetUrl`; it is never logged or rendered.
   */
  async workspaceFileAssetUrl(
    cwd: string,
    relativePath: string,
    threadId: string,
  ): Promise<string> {
    return this.mintAssetUrl(workspaceFileAssetResource(cwd, relativePath, threadId, false));
  }

  /** Same mint for a video or audio file, which a thread can only serve under `media-file`. */
  async workspaceMediaAssetUrl(
    cwd: string,
    relativePath: string,
    threadId: string,
  ): Promise<string> {
    return this.mintAssetUrl(workspaceFileAssetResource(cwd, relativePath, threadId, true));
  }

  /**
   * Thread markdown image/video, minted the iOS way (client-runtime mediaSource.ts:102-110,
   * shared markdownLinks.ts:394-402): always `media-file`; a relative path is joined to the
   * thread's workspace root and marked `hostOnly`, since it names that host's file.
   */
  async threadMarkdownMediaAssetUrl(
    workspaceRoot: string,
    target: string,
    threadId: string,
  ): Promise<string> {
    let path: string = target.trim();
    if (/^file:/i.test(path)) {
      path = path.substring(5);
      if (path.startsWith('//')) {
        const slash: number = path.indexOf('/', 2);
        path = slash >= 0 ? path.substring(slash) : '/';
      }
    }
    try {
      path = decodeURIComponent(path);
    } catch (_caught) {
      // Keep the literal path when it is not valid percent-encoding.
    }
    const relative: boolean = !isAbsolutePath(path);
    const resource: WorkspaceFileAssetResource = {
      _tag: ASSET_TAG_MEDIA_FILE,
      threadId: threadId.trim(),
      path: relative ? resolveWorkspaceFilePath(workspaceRoot, path) : path,
    };
    if (relative) {
      resource.hostOnly = true;
    }
    return this.mintAssetUrl(resource);
  }

  /** Mints an inline signed URL for one chat attachment through `assets.createUrl`. */
  async attachmentAssetUrl(attachmentId: string, fileName: string, mimeType: string): Promise<string> {
    const id: string = attachmentId.trim();
    if (id.length === 0) {
      throw new Error('This attachment has no id to read from.');
    }
    const resource: AttachmentAssetResource = {
      _tag: ASSET_TAG_ATTACHMENT,
      attachmentId: id,
      disposition: 'inline',
    };
    const normalizedName: string = fileName.trim();
    if (normalizedName.length > 0) {
      resource.fileName = normalizedName;
    }
    const normalizedMime: string = mimeType.trim();
    if (normalizedMime.length > 0) {
      resource.mimeType = normalizedMime;
    }
    return this.mintAssetUrl(resource);
  }

  private async mintAssetUrl(
    resource: WorkspaceFileAssetResource | AttachmentAssetResource | null,
  ): Promise<string> {
    if (resource === null) {
      throw new Error('This file has no workspace to read from.');
    }
    const payload: AssetCreateUrlPayload = { resource: resource };
    const raw: object = await this.client.request(METHOD_ASSETS_CREATE_URL, payload);
    const result: RawAssetCreateUrlResult = raw as RawAssetCreateUrlResult;
    const relativeUrl: string =
      typeof result.relativeUrl === 'string' ? result.relativeUrl.trim() : '';
    if (relativeUrl.length === 0) {
      throw new Error('The server returned no URL for this file.');
    }
    return relativeUrl;
  }
}

/**
 * Stable indirection to the current connection's FilesStore / RPC client.
 *
 * Custom-component fields that are not @Prop are only initialised from the parent at
 * construction, so a page kept mounted across a socket drop kept the FilesStore of the
 * dead socket. Requests on that client are sent into a null socket and never settle
 * (the transport silently drops the send). Index owns one ref and swaps its contents on
 * connect / teardown; pages read through the ref at call time.
 */
export class FilesConnectionRef {
  filesStore: FilesStore | null = null;
  client: RpcClient | null = null;
}
