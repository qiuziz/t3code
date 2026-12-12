import {
  ScheduledEditScheduleWire, ScheduledEditTaskWire, ScheduledTaskEditBase, ScheduledTaskEditPayload, scheduledTaskEditBase, saveScheduledTaskEdit,
} from '../model/ScheduledTaskEdit';
import { RpcClient, RpcSubscription } from '../rpc/RpcClient';
import { EMPTY_PAYLOAD } from '../rpc/RpcFrame';
import { formatErrorMessage } from '../model/ViewModels';

const METHOD_UPSERT: string = 'scheduledTasks.upsert';
const METHOD_SUBSCRIBE: string = 'scheduledTasks.subscribe';
const METHOD_SET_ENABLED: string = 'scheduledTasks.setEnabled';
const METHOD_RUN_NOW: string = 'scheduledTasks.runNow';
const METHOD_DELETE: string = 'scheduledTasks.delete';

export interface ScheduledTaskView {
  id: string;
  editBase: ScheduledTaskEditBase | null;
  title: string;
  prompt: string;
  enabled: boolean;
  scheduleSummary: string;
  projectId: string;
  threadId: string;
  runtimeMode: string;
  nextRunAt: string;
  lastRunAt: string;
  lastRunStatus: string;
  lastRunError: string;
  runCount: number;
  blockedByPolicy: string;
}

interface RawScheduledTask extends ScheduledEditTaskWire {
  nextRunAt?: string | null;
  lastRunAt?: string | null;
  lastRunStatus?: string;
  lastRunError?: string | null;
  runCount?: number;
}

interface RawScheduledTaskListResult {
  tasks?: RawScheduledTask[];
  timeZone?: string;
}

interface RawScheduledTaskMutationResult {
  task?: RawScheduledTask;
}

interface SetEnabledPayload {
  id: string;
  enabled: boolean;
}

interface TaskIdPayload {
  id: string;
}

function asStr(value: Object | null | undefined): string {
  return typeof value === 'string' ? value : '';
}

function asNum(value: Object | null | undefined): number {
  return typeof value === 'number' && Number.isFinite(value) ? value : 0;
}

const WEEKDAY_NAMES: string[] = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

function formatScheduleSummary(raw: ScheduledEditScheduleWire | undefined): string {
  if (raw === undefined) {
    return 'Scheduled';
  }
  const kind: string = asStr(raw.type);
  if (kind === 'interval') {
    const ms: number = asNum(raw.everyMs);
    if (ms >= 86_400_000 && ms % 86_400_000 === 0) {
      const days: number = Math.round(ms / 86_400_000);
      return days === 1 ? 'Every day' : `Every ${days} days`;
    }
    if (ms >= 3_600_000 && ms % 3_600_000 === 0) {
      const hrs: number = Math.round(ms / 3_600_000);
      return hrs === 1 ? 'Every hour' : `Every ${hrs} hours`;
    }
    const mins: number = Math.max(1, Math.round(ms / 60_000));
    return mins === 1 ? 'Every minute' : `Every ${mins} min`;
  }
  if (kind === 'fixed_time') {
    const timeOfDay: string = asStr(raw.timeOfDay);
    const days: number[] | undefined = raw.weekdays;
    if (Array.isArray(days) && days.length > 0 && days.length < 7) {
      const labels: string[] = [];
      for (let i: number = 0; i < days.length; i++) {
        const d: number = days[i];
        if (d >= 0 && d < WEEKDAY_NAMES.length) {
          labels.push(WEEKDAY_NAMES[d]);
        }
      }
      if (labels.length > 0) {
        return `${labels.join(', ')} at ${timeOfDay}`;
      }
    }
    return timeOfDay.length > 0 ? `Daily at ${timeOfDay}` : 'Daily';
  }
  if (kind === 'once') {
    const runAt: string = asStr(raw.runAt);
    return runAt.length > 0 ? `Once · ${runAt.substring(0, 16).replace('T', ' ')}` : 'Once';
  }
  if (kind === 'webhook') {
    return 'Webhook trigger';
  }
  return kind.length > 0 ? kind : 'Scheduled';
}

function parseTask(raw: RawScheduledTask): ScheduledTaskView | null {
  const id: string = asStr(raw.id);
  if (id.length === 0) {
    return null;
  }
  return {
    id: id,
    editBase: scheduledTaskEditBase(raw),
    title: asStr(raw.title),
    prompt: asStr(raw.prompt),
    enabled: raw.enabled === true,
    scheduleSummary: formatScheduleSummary(raw.schedule),
    projectId: asStr(raw.projectId),
    threadId: asStr(raw.threadId),
    runtimeMode: asStr(raw.runtimeMode),
    nextRunAt: asStr(raw.nextRunAt),
    lastRunAt: asStr(raw.lastRunAt),
    lastRunStatus: asStr(raw.lastRunStatus),
    lastRunError: asStr(raw.lastRunError),
    runCount: asNum(raw.runCount),
    blockedByPolicy: asStr(raw.blockedByPolicy),
  };
}

export class ScheduledTasksStore {
  private readonly client: RpcClient;
  private subscription: RpcSubscription<object> | null = null;
  private tasks: ScheduledTaskView[] = [];
  private timeZone: string = '';
  private loading: boolean = false;
  private disposed: boolean = false;
  private editing: boolean = false;
  private errorMessage: string = '';
  private changeHandlers: Array<() => void> = [];

  constructor(client: RpcClient) {
    this.client = client;
  }

  onChange(handler: () => void): void {
    if (this.changeHandlers.indexOf(handler) < 0) {
      this.changeHandlers.push(handler);
    }
  }

  removeChangeHandler(handler: () => void): void {
    const idx: number = this.changeHandlers.indexOf(handler);
    if (idx >= 0) {
      this.changeHandlers.splice(idx, 1);
    }
  }

  private emitChange(): void {
    for (let i: number = 0; i < this.changeHandlers.length; i++) {
      this.changeHandlers[i]();
    }
  }

  tasksView(): ScheduledTaskView[] {
    return this.tasks;
  }

  timeZoneView(): string {
    return this.timeZone;
  }

  isLoading(): boolean {
    return this.loading;
  }

  getError(): string {
    return this.errorMessage;
  }

  start(): void {
    if (this.subscription !== null) {
      return;
    }
    this.loading = true;
    this.errorMessage = '';
    this.emitChange();
    try {
      const sub: RpcSubscription<object> = this.client.subscribe<object>(METHOD_SUBSCRIBE, EMPTY_PAYLOAD);
      this.subscription = sub;
      sub.onChunk((chunk: object): void => {
        if (this.subscription !== sub) {
          return;
        }
        const wire: RawScheduledTaskListResult = chunk as RawScheduledTaskListResult;
        const parsed: ScheduledTaskView[] = [];
        if (Array.isArray(wire.tasks)) {
          for (let i: number = 0; i < wire.tasks.length; i++) {
            const item: ScheduledTaskView | null = parseTask(wire.tasks[i]);
            if (item !== null) {
              parsed.push(item);
            }
          }
        }
        this.tasks = parsed;
        this.timeZone = asStr(wire.timeZone);
        this.loading = false;
        this.errorMessage = '';
        this.emitChange();
      });
      sub.done.catch((caught: Object): void => {
        if (this.subscription !== sub) {
          return;
        }
        this.subscription = null;
        this.loading = false;
        this.errorMessage = formatErrorMessage(caught);
        this.emitChange();
      });
    } catch (caught) {
      this.loading = false;
      this.errorMessage = formatErrorMessage(caught as Object);
      this.emitChange();
    }
  }

  private async readEditTask(taskId: string): Promise<ScheduledTaskEditBase | null> {
    const sub: RpcSubscription<object> = this.client.subscribe<object>(METHOD_SUBSCRIBE, EMPTY_PAYLOAD);
    try {
      return await new Promise<ScheduledTaskEditBase | null>((resolve: (row: ScheduledTaskEditBase | null) => void): void => {
        const timer: number = setTimeout((): void => { resolve(null); }, 8000);
        sub.done.then((): void => { clearTimeout(timer); resolve(null); },
          (): void => { clearTimeout(timer); resolve(null); });
        sub.onChunk((chunk: object): void => {
          clearTimeout(timer);
          const rows: RawScheduledTask[] | undefined = (chunk as RawScheduledTaskListResult).tasks;
          if (Array.isArray(rows)) {
            for (let i: number = 0; i < rows.length; i++) {
              if (rows[i].id === taskId) { resolve(scheduledTaskEditBase(rows[i])); return; }
            }
          }
          resolve(null);
        });
      });
    } finally {
      sub.interrupt();
    }
  }

  async editTask(base: ScheduledTaskEditBase, title: string, minutes: string, owner: () => boolean,
    verifyPermission: () => Promise<boolean>): Promise<boolean> {
    if (this.disposed || this.editing || !owner()) return false;
    this.editing = true;
    try {
      return await saveScheduledTaskEdit(base, title, minutes, (): boolean => !this.disposed && owner(),
        verifyPermission, (): Promise<ScheduledTaskEditBase | null> => this.readEditTask(base.id),
        async (payload: ScheduledTaskEditPayload): Promise<boolean> => {
          const raw: object = await this.client.request(METHOD_UPSERT, payload);
          const reply: RawScheduledTaskMutationResult = raw as RawScheduledTaskMutationResult;
          const row: ScheduledTaskEditBase | null = reply.task === undefined ? null : scheduledTaskEditBase(reply.task);
          if (row === null || row.id !== base.id || row.projectId !== base.projectId ||
            row.title !== payload.title || row.everyMs !== payload.schedule.everyMs || row.prompt !== base.prompt ||
            row.instanceId !== base.instanceId || row.model !== base.model || row.runtimeMode !== base.runtimeMode ||
            row.interactionMode !== base.interactionMode || row.creationSource !== base.creationSource) {
            throw new Error('The Desktop did not confirm this update.');
          }
          return true;
        });
    } finally {
      this.editing = false;
    }
  }

  async setEnabled(id: string, enabled: boolean): Promise<void> {
    const payload: SetEnabledPayload = { id: id, enabled: enabled };
    await this.client.request(METHOD_SET_ENABLED, payload);
  }

  async runNow(id: string): Promise<void> {
    const payload: TaskIdPayload = { id: id };
    await this.client.request(METHOD_RUN_NOW, payload);
  }

  async deleteTask(id: string): Promise<void> {
    const payload: TaskIdPayload = { id: id };
    await this.client.request(METHOD_DELETE, payload);
  }

  dispose(): void {
    this.disposed = true;
    const sub: RpcSubscription<object> | null = this.subscription;
    this.subscription = null;
    if (sub !== null) {
      sub.interrupt();
    }
    this.changeHandlers = [];
  }
}
