export interface TriageLease {
  environmentId: string;
  connectionEpoch: number;
  pickerEpoch: number;
  selectionEpoch: number;
}

interface PreparedTriageReply {
  prompt?: string;
}

interface TriageClientMetadata {
  label: string;
  surface: string;
  os: string;
}

interface PrepareTriagePayload {
  client: TriageClientMetadata;
}

export interface TriageSessionWire {
  authenticated?: boolean;
  permissions?: string[];
  scopes?: string[];
}

export function canPrepareTriage(session: TriageSessionWire, capability: boolean): boolean {
  if (!capability || session.authenticated !== true) return false;
  const grants: string[] | undefined = session.permissions === undefined ? session.scopes : session.permissions;
  return Array.isArray(grants) && grants.indexOf('orchestration:operate') >= 0;
}

export function sameTriageLease(start: TriageLease, present: TriageLease | null): boolean {
  return present !== null && start.environmentId === present.environmentId &&
    start.connectionEpoch === present.connectionEpoch && start.pickerEpoch === present.pickerEpoch &&
    start.selectionEpoch === present.selectionEpoch;
}

export function triageDraftAllowed(owner: string, active: string, exactProjectLoaded: boolean): boolean {
  return owner.length > 0 && owner === active && exactProjectLoaded;
}

// The socket is owned by Index; callers revalidate it and permission after
// each await. Neither operation sends a message. No automatic retries.
export async function prepareTriageDraft(
  scratch: () => Promise<string>,
  waitProject: (projectId: string) => Promise<boolean>,
  request: (tag: string, input: object) => Promise<object>,
  current: () => boolean,
): Promise<TriagePreparedDraft | null> {
  if (!current()) return null;
  const projectId: string = await scratch();
  if (!current()) return null;
  if (projectId.length === 0 || !(await waitProject(projectId))) return null;
  if (!current()) return null;
  const client: TriageClientMetadata = { label: 'T3 Code for HarmonyOS', surface: 'mobile', os: 'HarmonyOS' };
  const input: PrepareTriagePayload = { client: client };
  const reply: PreparedTriageReply = (await request('server.prepareTriage', input)) as PreparedTriageReply;
  if (!current()) return null;
  const prompt: string = reply.prompt ?? '';
  if (typeof prompt !== 'string' || prompt.length > 8192 ||
    !/^Read \[triage-playbook\.md\]\([^\r\n\)]+\) and follow it\. $/.test(prompt)) {
    throw new Error('The Desktop returned an unsupported triage prompt.');
  }
  return { projectId: projectId, prompt: prompt };
}

export interface TriagePreparedDraft {
  projectId: string;
  prompt: string;
}
