export interface IssueEditRef {
  projectId: string;
  tracker: string;
  host: string;
  scope: string;
  key: string;
}

export interface IssueEditValue {
  title: string;
  body: string;
}

export interface IssueEditAuthority {
  authenticated?: boolean;
  permissions?: string[];
  scopes?: string[];
}

export interface IssueEditPayload {
  projectId: string;
  tracker: string;
  host?: string;
  scope: string;
  key: string;
  title?: string;
  body?: string;
}

export interface IssueEditReady {
  ref: IssueEditRef;
  value: IssueEditValue;
  allowed: boolean;
}

export function sameIssueEditRef(a: IssueEditRef, b: IssueEditRef): boolean {
  return a.projectId === b.projectId && a.tracker === b.tracker && a.host === b.host &&
    a.scope === b.scope && a.key === b.key;
}

function issueEditTextKey(value: string): boolean {
  return typeof value === 'string' && value.length > 0 && value.length <= 1024 &&
    value === value.trim() && !/[\u0000-\u001f\u007f]/.test(value);
}

export function isIssueEditableRef(ref: IssueEditRef): boolean {
  return issueEditTextKey(ref.projectId) && /^[a-z][a-z0-9-]{0,63}$/.test(ref.tracker) &&
    (ref.host === '' || issueEditTextKey(ref.host)) && issueEditTextKey(ref.scope) && issueEditTextKey(ref.key);
}

export function issueTextEditAllowed(session: IssueEditAuthority): boolean {
  if (session.authenticated !== true) return false;
  const scopes: string[] | undefined = session.permissions === undefined ? session.scopes : session.permissions;
  return Array.isArray(scopes) && scopes.indexOf('source-control:write') >= 0;
}

export function issueEditPayload(ref: IssueEditRef, field: string, original: string, text: string): IssueEditPayload | null {
  if (!isIssueEditableRef(ref)) return null;
  const payload: IssueEditPayload = { projectId: ref.projectId, tracker: ref.tracker, scope: ref.scope, key: ref.key };
  if (ref.host.length > 0) payload.host = ref.host;
  if (field === 'title') {
    const title: string = text.trim();
    if (title.length === 0 || title.length > 1024 || title === original || /[\u0000-\u001f\u007f]/.test(title)) {
      return null;
    }
    payload.title = title;
  } else if (field === 'body') {
    if (text.length > 65536 || text === original || /\u0000/.test(text)) return null;
    payload.body = text;
  } else return null;
  return payload;
}

export async function saveIssueTextEdit(
  ref: IssueEditRef, field: string, original: string, text: string,
  live: () => boolean, permissions: () => Promise<boolean>, readLatest: () => Promise<IssueEditReady>,
  update: (payload: IssueEditPayload) => Promise<void>,
): Promise<boolean> {
  const payload: IssueEditPayload | null = issueEditPayload(ref, field, original, text);
  if (payload === null || !live() || !(await permissions()) || !live()) return false;
  const latest: IssueEditReady = await readLatest();
  if (!live() || !sameIssueEditRef(latest.ref, ref) || !latest.allowed ||
    (field === 'title' ? latest.value.title : latest.value.body) !== original) return false;
  await update(payload);
  return live();
}
