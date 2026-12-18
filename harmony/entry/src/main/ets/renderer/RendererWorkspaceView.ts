/** Closed projection of already-loaded native state. No auth, URL, SDK or I/O. */
export interface RendererThreadRowInput { id: string; title: string; projectTitle: string; status: string; }
export interface RendererMessageInput { id: string; role: string; text: string; pending: boolean; }
interface RendererThreadRow {
  threadId: string; title: string; projectTitle: string; status: string; locallyAvailable: boolean;
}
interface RendererMessageRow { id: string; role: string; text: string; truncated: boolean; }
interface RendererWorkspaceProjection { phase: string; environmentId: string; rows: RendererThreadRow[]; }
interface RendererWorkspacePage {
  provenance: string; environmentId: string; threadId: string; cursor: string; messages: RendererMessageRow[];
}

export function rendererSafeId(value: string): boolean {
  return typeof value === 'string' && /^[A-Za-z0-9_:.~-]{1,160}$/.test(value) && value !== '.' && value !== '..';
}

export function buildRendererWorkspace(phase: string, environmentId: string, input: RendererThreadRowInput[],
  cachedThreadId: string): string {
  const owner = rendererSafeId(environmentId) ? environmentId : '';
  const rows: RendererThreadRow[] = [];
  const seen: Set<string> = new Set<string>();
  if (owner.length > 0) {
    for (let i = 0; i < input.length && rows.length < 120; i += 1) {
      const row = input[i];
      if (row === null || row === undefined || !rendererSafeId(row.id) || seen.has(row.id)) { continue; }
      seen.add(row.id);
      rows.push({
        threadId: row.id, title: typeof row.title === 'string' ? row.title.slice(0, 180) : '',
        projectTitle: typeof row.projectTitle === 'string' ? row.projectTitle.slice(0, 100) : '',
        status: typeof row.status === 'string' && /^[a-z-]{1,24}$/.test(row.status) ? row.status : 'unknown',
        locallyAvailable: cachedThreadId === row.id,
      });
    }
  }
  const view: RendererWorkspaceProjection = { phase: phase, environmentId: owner, rows: rows };
  return JSON.stringify(view);
}

export function encodeLoadedPage(environmentId: string, threadId: string, cursor: string,
  input: RendererMessageInput[]): string {
  if (!rendererSafeId(environmentId) || !rendererSafeId(threadId) ||
    (cursor !== '' && !/^[1-9][0-9]{0,2}$/.test(cursor))) { return ''; }
  const ordered: RendererMessageRow[] = [];
  const seen: Set<string> = new Set<string>();
  // Existing native cache has up to 200 items; excess and unrecognized entries are never published.
  for (let i = Math.max(input.length - 200, 0); i < input.length; i += 1) {
    const row = input[i];
    if (row === null || row === undefined || row.pending !== false || !rendererSafeId(row.id) ||
      seen.has(row.id) || (row.role !== 'user' && row.role !== 'assistant') || typeof row.text !== 'string') { continue; }
    seen.add(row.id);
    ordered.push({ id: row.id, role: row.role, text: row.text.slice(0, 3500), truncated: row.text.length > 3500 });
  }
  const end = cursor === '' ? ordered.length : Number(cursor);
  if (!Number.isSafeInteger(end) || end > ordered.length || (end === ordered.length && cursor !== '')) { return ''; }
  const from = Math.max(0, end - 10);
  const page: RendererWorkspacePage = {
    provenance: 'already-loaded-local', environmentId: environmentId, threadId: threadId,
    cursor: from > 0 ? String(from) : '', messages: ordered.slice(from, end),
  };
  return JSON.stringify(page);
}
