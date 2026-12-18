export interface ScheduledEditScheduleWire {
  type?: string;
  everyMs?: number;
  timeOfDay?: string;
  weekdays?: number[];
  runAt?: string;
}

interface SimpleWorkspace {
  type?: string;
}

interface SimpleModel {
  instanceId?: string;
  model?: string;
}

export interface ScheduledEditTaskWire {
  id?: string;
  title?: string;
  prompt?: string;
  enabled?: boolean;
  projectId?: string;
  schedule?: ScheduledEditScheduleWire;
  workspaceStrategy?: SimpleWorkspace;
  modelSelection?: SimpleModel;
  threadId?: string | null;
  threadMode?: string;
  runtimeMode?: string;
  interactionMode?: string;
  creationSource?: string;
  updatedAt?: string;
  blockedByPolicy?: string;
}

export interface ScheduledTaskEditSession {
  authenticated?: boolean;
  permissions?: string[];
  scopes?: string[];
}

export function scheduledTaskWriteAllowed(session: ScheduledTaskEditSession): boolean {
  if (session.authenticated !== true) return false;
  const scopes: string[] | undefined = session.permissions === undefined ? session.scopes : session.permissions;
  return Array.isArray(scopes) && scopes.indexOf('orchestration:operate') >= 0;
}

export interface ScheduledTaskEditBase {
  id: string;
  title: string;
  prompt: string;
  projectId: string;
  everyMs: number;
  instanceId: string;
  model: string;
  runtimeMode: string;
  interactionMode: string;
  creationSource: string;
  updatedAt: string;
}

interface ScheduledTaskEditInterval {
  type: string;
  everyMs: number;
}

interface ScheduledTaskEditWorkspace {
  type: string;
}

interface ScheduledTaskEditModel {
  instanceId: string;
  model: string;
}

export interface ScheduledTaskEditPayload {
  id: string;
  requireExisting: boolean;
  title: string;
  prompt: string;
  enabled: boolean;
  projectId: string;
  schedule: ScheduledTaskEditInterval;
  workspaceStrategy: ScheduledTaskEditWorkspace;
  modelSelection: ScheduledTaskEditModel;
  threadMode: string;
  runtimeMode: string;
  interactionMode: string;
  creationSource: string;
}

function exactKeys(object: Object, known: string[]): boolean {
  return Object.keys(object).every((key: string): boolean => known.indexOf(key) >= 0);
}

function nonempty(value: string | undefined): boolean {
  return typeof value === 'string' && value.length > 0 && value.trim() === value;
}

export function scheduledTaskEditBase(raw: ScheduledEditTaskWire): ScheduledTaskEditBase | null {
  const interval: ScheduledEditScheduleWire | undefined = raw.schedule;
  const workspace: SimpleWorkspace | undefined = raw.workspaceStrategy;
  const model: SimpleModel | undefined = raw.modelSelection;
  if (!exactKeys(raw, ['id', 'title', 'prompt', 'enabled', 'schedule', 'projectId', 'threadId', 'threadMode',
    'workspaceStrategy', 'modelSelection', 'runtimeMode', 'interactionMode', 'creationSource', 'createdBy',
    'createdAt', 'updatedAt', 'nextRunAt', 'lastRunAt', 'lastRunStatus', 'lastRunError', 'runCount', 'blockedByPolicy']) ||
    raw.enabled !== false || raw.threadId !== null || raw.threadMode !== 'new_thread' ||
    (raw.blockedByPolicy !== undefined && raw.blockedByPolicy !== '') ||
    interval === undefined || interval === null || workspace === undefined || workspace === null ||
    model === undefined || model === null || interval.type !== 'interval' || workspace.type !== 'root' ||
    !exactKeys(interval, ['type', 'everyMs']) || !exactKeys(workspace, ['type']) ||
    !exactKeys(model, ['instanceId', 'model'])) return null;
  const ms: number = interval.everyMs ?? 0;
  if (!Number.isSafeInteger(ms) || ms < 60000 || ms % 60000 !== 0 ||
    !nonempty(raw.id) || !nonempty(raw.title) || !nonempty(raw.prompt) || !nonempty(raw.projectId) ||
    !nonempty(model.instanceId) || !nonempty(model.model) ||
    ['approval-required', 'auto-accept-edits', 'auto', 'full-access'].indexOf(raw.runtimeMode ?? '') < 0 ||
    ['default', 'plan'].indexOf(raw.interactionMode ?? '') < 0 ||
    ['web', 'mobile', 'mcp', 'provider', 'server'].indexOf(raw.creationSource ?? '') < 0 ||
    !Number.isFinite(Date.parse(raw.updatedAt ?? ''))) return null;
  return {
    id: raw.id ?? '', title: raw.title ?? '', prompt: raw.prompt ?? '', projectId: raw.projectId ?? '',
    everyMs: ms, instanceId: model.instanceId ?? '', model: model.model ?? '', runtimeMode: raw.runtimeMode ?? '',
    interactionMode: raw.interactionMode ?? '', creationSource: raw.creationSource ?? '', updatedAt: raw.updatedAt ?? '',
  };
}

export function scheduledTaskEditCurrent(a: ScheduledTaskEditBase, b: ScheduledTaskEditBase | null): boolean {
  return b !== null && a.id === b.id && a.title === b.title && a.prompt === b.prompt && a.projectId === b.projectId &&
    a.everyMs === b.everyMs && a.instanceId === b.instanceId && a.model === b.model && a.runtimeMode === b.runtimeMode &&
    a.interactionMode === b.interactionMode && a.creationSource === b.creationSource && a.updatedAt === b.updatedAt;
}

export function scheduledTaskEditPayload(base: ScheduledTaskEditBase, titleText: string,
  minutes: string): ScheduledTaskEditPayload | null {
  const title: string = titleText.trim();
  if (title.length === 0 || title.length > 1024 || /[\u0000-\u001f\u007f]/.test(title) ||
    !/^[1-9][0-9]{0,10}$/.test(minutes)) return null;
  const everyMs: number = Number(minutes) * 60000;
  if (!Number.isSafeInteger(everyMs) || everyMs < 60000 ||
    (title === base.title && everyMs === base.everyMs)) return null;
  return {
    id: base.id, requireExisting: true, title: title, prompt: base.prompt, enabled: false,
    projectId: base.projectId, schedule: { type: 'interval', everyMs: everyMs },
    workspaceStrategy: { type: 'root' }, modelSelection: { instanceId: base.instanceId, model: base.model },
    threadMode: 'new_thread', runtimeMode: base.runtimeMode, interactionMode: base.interactionMode,
    creationSource: base.creationSource,
  };
}

export async function saveScheduledTaskEdit(base: ScheduledTaskEditBase, title: string, minutes: string,
  live: () => boolean, permission: () => Promise<boolean>, latest: () => Promise<ScheduledTaskEditBase | null>,
  upsert: (payload: ScheduledTaskEditPayload) => Promise<boolean>): Promise<boolean> {
  const payload: ScheduledTaskEditPayload | null = scheduledTaskEditPayload(base, title, minutes);
  if (payload === null || !live() || !(await permission()) || !live()) return false;
  const now: ScheduledTaskEditBase | null = await latest();
  if (!live() || !scheduledTaskEditCurrent(base, now)) return false;
  const saved: boolean = await upsert(payload);
  return live() && saved;
}
