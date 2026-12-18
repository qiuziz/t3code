import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { T3HttpClient } from './HttpClient';
import { buildQuery } from './UrlUtil';
import { type PairedEnvironment } from '../auth/PairingAuth';

const ORCHESTRATION_PROTOCOL_HEADER: string = 'x-t3-orchestration-protocol';
const ORCHESTRATION_PROTOCOL_VERSION_TEXT: string = '2';
const UPLOAD_CONNECT_TIMEOUT_MS: number = 15_000;
const UPLOAD_READ_TIMEOUT_MS: number = 120_000;
const UPLOAD_ERROR_BODY_PREVIEW: number = 300;

export interface HttpEntry {
  cwd: string;
  directoryPath: string;
}

export interface FileEntry {
  name: string;
  relativePath: string;
  kind: string;
  size?: number;
  /** contracts ProjectEntry.ignored: git-ignored, so the tree dims the row. */
  ignored?: boolean;
}

export interface ReadFileResult {
  contents: string;
  truncated: boolean;
  exists: boolean;
}

export interface ThreadHistoryItem {
  id: string;
  kind: string;
  /** A V2 history page already carries the projected item, including its message body. */
  projectedItem?: object;
}

export interface ThreadHistoryPage {
  items: ThreadHistoryItem[];
  nextCursor: string | null;
  hasMoreHistory: boolean;
  snapshotSequence?: number;
}

interface RawShellProject {
  id?: string;
  title?: string;
  workspaceRoot?: string;
}

interface RawShellHttpBody {
  resumable?: boolean;
  projects?: RawShellProject[];
}

interface RawProjectEntry {
  path?: string;
  kind?: string;
  ignored?: boolean;
}

interface RawListEntriesResult {
  entries?: RawProjectEntry[];
}

interface RawReadFileResult {
  contents?: string;
  truncated?: boolean;
  exists?: boolean;
}

interface RawHistoryTurnItem {
  id?: string;
  type?: string;
}

interface RawHistoryItem {
  id?: string;
  kind?: string;
  item?: RawHistoryTurnItem;
}

interface RawHistoryNestedItem {
  type?: string;
}

interface RawHistoryPage {
  items?: object[];
  nextCursor?: string | null;
  hasMoreHistory?: boolean;
  snapshotSequence?: number;
}

function endpointUrl(httpBaseUrl: string, path: string, query?: Record<string, string>): string {
  let base: string = httpBaseUrl;
  while (base.endsWith('/')) {
    base = base.substring(0, base.length - 1);
  }
  const suffix: string = query !== undefined ? buildQuery(query) : '';
  return `${base}${path}${suffix}`;
}

function basenameFromPath(path: string): string {
  const normalized: string = path.replace(/\\/g, '/');
  const slash: number = normalized.lastIndexOf('/');
  if (slash < 0 || slash >= normalized.length - 1) {
    return normalized;
  }
  return normalized.substring(slash + 1);
}

function parseProjectEntry(raw: RawProjectEntry): FileEntry | null {
  const relativePath: string = typeof raw.path === 'string' ? raw.path.trim() : '';
  const kind: string = typeof raw.kind === 'string' ? raw.kind : '';
  if (relativePath.length === 0 || kind.length === 0) {
    return null;
  }
  const entry: FileEntry = {
    name: basenameFromPath(relativePath),
    relativePath: relativePath,
    kind: kind,
  };
  if (raw.ignored === true) {
    entry.ignored = true;
  }
  return entry;
}

export function parseListEntriesResult(raw: object, directoryPath: string): FileEntry[] {
  const body: RawListEntriesResult = raw as RawListEntriesResult;
  const wire: RawProjectEntry[] = body.entries !== undefined ? body.entries : [];
  const parsed: FileEntry[] = [];
  for (let index: number = 0; index < wire.length; index++) {
    const entry: FileEntry | null = parseProjectEntry(wire[index]);
    if (entry !== null) {
      parsed.push(entry);
    }
  }
  return parsed;
}

export function parseReadFileResult(raw: object): ReadFileResult {
  const body: RawReadFileResult = raw as RawReadFileResult;
  const contents: string = typeof body.contents === 'string' ? body.contents : '';
  const truncated: boolean = body.truncated === true;
  // packages/contracts project.ts:493 — older servers omit exists; treat as present.
  const exists: boolean = body.exists !== false;
  return { contents: contents, truncated: truncated, exists: exists };
}

function parseHistoryItem(raw: object): ThreadHistoryItem | null {
  if (raw === null || typeof raw !== 'object') {
    return null;
  }
  const wire: RawHistoryItem = raw as RawHistoryItem;
  const item: RawHistoryTurnItem | undefined = wire.item;
  // The outer OrchestrationV2ProjectedTurnItem has no id. Its embedded item
  // is already authorized by this thread-history response, including for
  // inherited items; do not reopen the source thread to get its body.
  if (item !== undefined && item !== null && typeof item.id === 'string' &&
    item.id.length > 0 && typeof item.type === 'string' && item.type.length > 0) {
    return { id: item.id, kind: item.type, projectedItem: item };
  }
  const id: string = typeof wire.id === 'string' ? wire.id : '';
  if (id.length === 0) {
    return null;
  }
  const kind: string = typeof wire.kind === 'string' && wire.kind.length > 0
    ? wire.kind
    : (item !== undefined && item !== null && typeof item.type === 'string' ? item.type : 'unknown');
  return { id: id, kind: kind };
}

export function parseThreadHistoryPage(raw: object): ThreadHistoryPage {
  const body: RawHistoryPage = raw as RawHistoryPage;
  const wireItems: object[] = Array.isArray(body.items) ? body.items : [];
  const items: ThreadHistoryItem[] = [];
  for (let index: number = 0; index < wireItems.length; index++) {
    const parsed: ThreadHistoryItem | null = parseHistoryItem(wireItems[index]);
    if (parsed !== null) {
      items.push(parsed);
    }
  }
  let nextCursor: string | null = null;
  if (body.nextCursor === null) {
    nextCursor = null;
  } else if (typeof body.nextCursor === 'string') {
    nextCursor = body.nextCursor;
  }
  const hasMoreHistory: boolean = body.hasMoreHistory === true;
  const page: ThreadHistoryPage = {
    items: items,
    nextCursor: nextCursor,
    hasMoreHistory: hasMoreHistory,
  };
  if (typeof body.snapshotSequence === 'number') {
    page.snapshotSequence = body.snapshotSequence;
  }
  return page;
}

export class EnvironmentApi {
  private readonly http: T3HttpClient;
  private readonly env: PairedEnvironment;

  constructor(http: T3HttpClient, env: PairedEnvironment) {
    this.http = http;
    this.env = env;
  }

  private authHeaders(): Record<string, string> {
    // ArkTS rejects computed keys and non-identifier property names in literals.
    const headers: Record<string, string> = {};
    headers['authorization'] = `Bearer ${this.env.accessToken}`;
    headers['x-t3-orchestration-protocol'] = '2';
    headers['content-type'] = 'application/json';
    return headers;
  }

  private authGetHeaders(): Record<string, string> {
    const headers: Record<string, string> = {};
    headers['authorization'] = `Bearer ${this.env.accessToken}`;
    headers['x-t3-orchestration-protocol'] = '2';
    return headers;
  }

  async pairedSessionState(): Promise<object> {
    const url: string = endpointUrl(this.env.httpBaseUrl, '/api/auth/session');
    const headers: Record<string, string> = this.authGetHeaders();
    if (this.env.tokenType.toLowerCase() === 'dpop') {
      const signer = this.env.dpop;
      if (signer === undefined) throw new Error('This connection cannot verify session permissions.');
      headers['authorization'] = `DPoP ${this.env.accessToken}`;
      headers['dpop'] = await signer.createProof({ method: 'GET', url: url, accessToken: this.env.accessToken });
    }
    return await this.http.getJson(url, headers);
  }

  async guestShareSessionState(): Promise<object> {
    return await this.http.getJson(endpointUrl(this.env.httpBaseUrl, '/api/auth/session'), this.authGetHeaders());
  }

  async triageSessionState(): Promise<object> {
    const url: string = endpointUrl(this.env.httpBaseUrl, '/api/auth/session');
    const headers: Record<string, string> = this.authGetHeaders();
    if (this.env.tokenType.toLowerCase() === 'dpop') {
      const signer = this.env.dpop;
      if (signer === undefined) throw new Error('This connection cannot check triage permissions.');
      headers['authorization'] = `DPoP ${this.env.accessToken}`;
      headers['dpop'] = await signer.createProof({ method: 'GET', url: url, accessToken: this.env.accessToken });
    }
    return await this.http.getJson(url, headers);
  }

  async guestShareLinkState(): Promise<object> {
    return await this.http.getJson(endpointUrl(this.env.httpBaseUrl, '/api/connect/link-state'), this.authGetHeaders());
  }

  /**
   * The shell seed. Both trims are sent because the untrimmed snapshot for a busy account is
   * several MB and the device cannot hold it; trimmed it is ~185 KB and lists the newest
   * threads, with the rest counted in `olderSettled`.
   */
  shellSnapshotTarget(): string {
    const query: Record<string, string> = {};
    query['omitIdleSubagents'] = '1';
    query['omitOlderSettled'] = '1';
    return endpointUrl(this.env.httpBaseUrl, '/api/orchestration/shell', query);
  }

  async shellSnapshot(): Promise<object> {
    return await this.http.getJson(this.shellSnapshotTarget(), this.authGetHeaders());
  }

  /** Bound for a later milestone; no caller reaches it yet. */
  async threadBoundedSnapshot(threadId: string): Promise<object> {
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0) {
      throw new Error('threadId is empty');
    }
    const url: string = endpointUrl(
      this.env.httpBaseUrl,
      `/api/orchestration/threads/${encodeURIComponent(trimmed)}/bounded`,
    );
    return await this.http.getJson(url, this.authGetHeaders());
  }

  /** The cursor is opaque and scoped to this environment and thread. */
  async threadHistoryRaw(threadId: string, cursor: string, view?: string): Promise<object> {
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0) {
      throw new Error('threadId is empty');
    }
    const query: Record<string, string> = {};
    if (cursor.length > 0) {
      query['cursor'] = cursor;
    }
    if (view !== undefined && view.length > 0) {
      query['view'] = view;
    }
    const url: string = endpointUrl(
      this.env.httpBaseUrl,
      `/api/orchestration/threads/${encodeURIComponent(trimmed)}/history`,
      query,
    );
    return await this.http.getJson(url, this.authGetHeaders());
  }

  async threadHistory(threadId: string, cursor: string, view?: string): Promise<ThreadHistoryPage> {
    const raw: object = await this.threadHistoryRaw(threadId, cursor, view);
    return parseThreadHistoryPage(raw);
  }

  /** Bound for a later milestone; no caller reaches it yet. */
  async threadTranscript(threadId: string): Promise<object> {
    const trimmed: string = threadId.trim();
    if (trimmed.length === 0) {
      throw new Error('threadId is empty');
    }
    const url: string = endpointUrl(
      this.env.httpBaseUrl,
      `/api/orchestration/threads/${encodeURIComponent(trimmed)}/transcript`,
    );
    return await this.http.getJson(url, this.authGetHeaders());
  }

  /**
   * First-page (and caller-paged) unified diff for a change request.
   * Harmony PR Files tab uses this when `pullRequests.detail` omits file entries.
   */
  async pullRequestDiff(body: object): Promise<object> {
    const url: string = endpointUrl(this.env.httpBaseUrl, '/api/pull-requests/diff');
    return await this.http.postJson(url, this.authHeaders(), body);
  }

  /** Bound for a later milestone; no caller reaches it yet. */
  async voiceStatus(): Promise<object> {
    const url: string = endpointUrl(this.env.httpBaseUrl, '/api/voice/status');
    return await this.http.getJson(url, this.authGetHeaders());
  }

  /**
   * Uploads raw attachment bytes to the signed upload route (`POST /api/attachments/upload/:token`),
   * matching `layerAttachmentUploadRoute` in `apps/server/src/http.ts`.
   */
  async uploadAttachmentBytes(relativeUrl: string, mimeType: string, bytes: ArrayBuffer): Promise<void> {
    const trimmedPath: string = relativeUrl.trim();
    if (trimmedPath.length === 0) {
      throw new Error('Upload relativeUrl is empty');
    }
    if (bytes.byteLength <= 0) {
      throw new Error('Attachment bytes must not be empty');
    }
    const normalizedPath: string = trimmedPath.startsWith('/') ? trimmedPath : `/${trimmedPath}`;
    const url: string = endpointUrl(this.env.httpBaseUrl, normalizedPath);
    const contentType: string = mimeType.trim().length > 0 ? mimeType.trim() : 'application/octet-stream';

    const headers: Record<string, string> = {};
    headers['authorization'] = `Bearer ${this.env.accessToken}`;
    headers['content-type'] = contentType;

    const request = http.createHttp();
    const options: http.HttpRequestOptions = {
      method: http.RequestMethod.POST,
      header: headers,
      extraData: bytes,
      expectDataType: http.HttpDataType.STRING,
      connectTimeout: UPLOAD_CONNECT_TIMEOUT_MS,
      readTimeout: UPLOAD_READ_TIMEOUT_MS,
      usingCache: false,
    };
    try {
      const response: http.HttpResponse = await request.request(url, options);
      const status: number = response.responseCode;
      if (status < 200 || status >= 300) {
        const detail: string = decodeUploadErrorPreview(response.result);
        throw new Error(detail.length > 0 ? `HTTP ${status} POST ${url}: ${detail}` : `HTTP ${status} POST ${url}`);
      }
    } finally {
      request.destroy();
    }
  }
}

function decodeUploadErrorPreview(result: string | Object | ArrayBuffer): string {
  let text: string = '';
  if (typeof result === 'string') {
    text = result;
  } else if (result instanceof ArrayBuffer) {
    const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
    text = decoder.decodeWithStream(new Uint8Array(result), { stream: false });
  }
  const trimmed: string = text.trim();
  return trimmed.length > UPLOAD_ERROR_BODY_PREVIEW
    ? `${trimmed.substring(0, UPLOAD_ERROR_BODY_PREVIEW)}…`
    : trimmed;
}

export function parseShellProjects(raw: object): RawShellProject[] {
  const body: RawShellHttpBody = raw as RawShellHttpBody;
  if (body.resumable === true) {
    return [];
  }
  return body.projects !== undefined ? body.projects : [];
}
