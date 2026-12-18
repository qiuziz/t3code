import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { writeExactRendererCheckpoint } from './RendererLocalCheckpoint';

const DRAFTS_FILE_NAME: string = 't3_unsent_drafts_v1.json';
export const UNSENT_DRAFTS_SCHEMA_VERSION: number = 1;
const MAX_SERIALIZED_LENGTH: number = 2 * 1024 * 1024;
const MAX_TASK_DRAFTS: number = 50;
const THREAD_DRAFT_PERSIST_DEBOUNCE_MS: number = 350;

export interface UnsentTaskDraft {
  id: string;
  projectId: string;
  projectTitle: string;
  projectRoot: string;
  text: string;
  updatedAtMs: number;
  triageEnvironmentId?: string;
  /** iOS PendingNewTask.environmentId: the environment the draft's project lives in. */
  environmentId?: string;
  workspaceMode?: string;
  workspaceBranch?: string;
  workspaceWorktreePath?: string;
  workspaceStartFromOrigin?: boolean;
}

interface UnsentDraftsPayload {
  schemaVersion: number;
  taskDrafts: UnsentTaskDraft[];
  threadDrafts: Record<string, string>;
}

function normalizeWorkspaceMode(raw: string | undefined): string {
  return raw === 'worktree' ? 'worktree' : 'local';
}

function copyTaskDraft(draft: UnsentTaskDraft): UnsentTaskDraft {
  return {
    id: draft.id,
    projectId: draft.projectId,
    projectTitle: draft.projectTitle,
    projectRoot: draft.projectRoot,
    text: draft.text,
    updatedAtMs: draft.updatedAtMs,
    triageEnvironmentId: draft.triageEnvironmentId,
    environmentId: draft.environmentId,
    workspaceMode: normalizeWorkspaceMode(draft.workspaceMode),
    workspaceBranch: typeof draft.workspaceBranch === 'string' ? draft.workspaceBranch : '',
    workspaceWorktreePath:
      typeof draft.workspaceWorktreePath === 'string' ? draft.workspaceWorktreePath : '',
    workspaceStartFromOrigin: draft.workspaceStartFromOrigin === true,
  };
}

function sanitizeTaskDraft(raw: UnsentTaskDraft | null | undefined): UnsentTaskDraft | null {
  if (raw === null || raw === undefined) {
    return null;
  }
  if (typeof raw.id !== 'string' || raw.id.length === 0) {
    return null;
  }
  return {
    id: raw.id,
    projectId: typeof raw.projectId === 'string' ? raw.projectId : '',
    projectTitle: typeof raw.projectTitle === 'string' ? raw.projectTitle : '',
    projectRoot: typeof raw.projectRoot === 'string' ? raw.projectRoot : '',
    text: typeof raw.text === 'string' ? raw.text : '',
    triageEnvironmentId: typeof raw.triageEnvironmentId === 'string' ? raw.triageEnvironmentId : undefined,
    environmentId: typeof raw.environmentId === 'string' && raw.environmentId.length > 0 ? raw.environmentId : undefined,
    updatedAtMs: typeof raw.updatedAtMs === 'number' && !Number.isNaN(raw.updatedAtMs) ? raw.updatedAtMs : 0,
    workspaceMode: normalizeWorkspaceMode(raw.workspaceMode),
    workspaceBranch: typeof raw.workspaceBranch === 'string' ? raw.workspaceBranch : '',
    workspaceWorktreePath:
      typeof raw.workspaceWorktreePath === 'string' ? raw.workspaceWorktreePath : '',
    workspaceStartFromOrigin: raw.workspaceStartFromOrigin === true,
  };
}

function sanitizeThreadDrafts(raw: Record<string, string> | null | undefined): Record<string, string> {
  const clean: Record<string, string> = {};
  if (raw === null || raw === undefined) {
    return clean;
  }
  const keys: string[] = Object.keys(raw);
  for (let i: number = 0; i < keys.length; i++) {
    const key: string = keys[i];
    const value: string = raw[key];
    if (key.length > 0 && typeof value === 'string' && value.length > 0) {
      clean[key] = value;
    }
  }
  return clean;
}

/** A copy of the draft owned by the given environment (legacy drafts saved before environmentId). */
export function withDraftEnvironment(draft: UnsentTaskDraft, environmentId: string): UnsentTaskDraft {
  const copy: UnsentTaskDraft = copyTaskDraft(draft);
  copy.environmentId = environmentId.length > 0 ? environmentId : undefined;
  return copy;
}

export class UnsentDraftsStore {
  private readonly filePath: string;
  private taskDrafts: UnsentTaskDraft[] = [];
  private threadDrafts: Record<string, string> = {};
  private loaded: boolean = false;
  private loadedSafely: boolean = false;
  private persistTimer: number = -1;
  private dirty: boolean = false;
  private mutationVersion: number = 0;

  private constructor(filePath: string) {
    this.filePath = filePath;
  }

  static create(context: common.Context): UnsentDraftsStore {
    return new UnsentDraftsStore(`${context.cacheDir}/${DRAFTS_FILE_NAME}`);
  }

  private ensureLoaded(): void {
    if (!this.loaded) {
      this.load();
    }
  }

  load(): void {
    try {
      if (!fs.accessSync(this.filePath)) {
        this.taskDrafts = [];
        this.threadDrafts = {};
        this.loadedSafely = true;
        return;
      }
      const raw: string = fs.readTextSync(this.filePath);
      if (raw.length === 0 || raw.length > MAX_SERIALIZED_LENGTH) {
        return;
      }
      const parsed: UnsentDraftsPayload = JSON.parse(raw) as UnsentDraftsPayload;
      if (parsed.schemaVersion !== UNSENT_DRAFTS_SCHEMA_VERSION) {
        return;
      }
      const nextTasks: UnsentTaskDraft[] = [];
      if (Array.isArray(parsed.taskDrafts)) {
        for (let i: number = 0; i < parsed.taskDrafts.length; i++) {
          const clean: UnsentTaskDraft | null = sanitizeTaskDraft(parsed.taskDrafts[i]);
          if (clean !== null) {
            nextTasks.push(clean);
          }
        }
      }
      nextTasks.sort((a: UnsentTaskDraft, b: UnsentTaskDraft): number => b.updatedAtMs - a.updatedAtMs);
      this.taskDrafts = nextTasks.length > MAX_TASK_DRAFTS ? nextTasks.slice(0, MAX_TASK_DRAFTS) : nextTasks;
      this.threadDrafts = sanitizeThreadDrafts(parsed.threadDrafts);
      this.loadedSafely = Array.isArray(parsed.taskDrafts) && parsed.threadDrafts !== null &&
        typeof parsed.threadDrafts === 'object' && !Array.isArray(parsed.threadDrafts);
    } catch (_caught) {
      // A draft read failure must never interrupt the live session.
    } finally {
      this.loaded = true;
    }
  }

  listTaskDrafts(): UnsentTaskDraft[] {
    this.ensureLoaded();
    const out: UnsentTaskDraft[] = [];
    for (let i: number = 0; i < this.taskDrafts.length; i++) {
      out.push(copyTaskDraft(this.taskDrafts[i]));
    }
    return out;
  }

  saveTaskDraft(draft: UnsentTaskDraft): void {
    this.ensureLoaded();
    if (draft.id.trim().length === 0) {
      return;
    }
    const next: UnsentTaskDraft[] = [copyTaskDraft(draft)];
    for (let i: number = 0; i < this.taskDrafts.length; i++) {
      if (this.taskDrafts[i].id !== draft.id) {
        next.push(this.taskDrafts[i]);
      }
    }
    next.sort((a: UnsentTaskDraft, b: UnsentTaskDraft): number => b.updatedAtMs - a.updatedAtMs);
    this.taskDrafts = next.length > MAX_TASK_DRAFTS ? next.slice(0, MAX_TASK_DRAFTS) : next;
    this.mutationVersion += 1;
    this.cancelPendingPersist();
    this.dirty = !this.persist();
  }

  removeTaskDraft(id: string): void {
    this.ensureLoaded();
    if (id.length === 0) {
      return;
    }
    const next: UnsentTaskDraft[] = [];
    let removed: boolean = false;
    for (let i: number = 0; i < this.taskDrafts.length; i++) {
      if (this.taskDrafts[i].id === id) {
        removed = true;
      } else {
        next.push(this.taskDrafts[i]);
      }
    }
    if (!removed) {
      return;
    }
    this.taskDrafts = next;
    this.mutationVersion += 1;
    this.cancelPendingPersist();
    this.dirty = !this.persist();
  }

  getThreadDraft(threadId: string): string {
    this.ensureLoaded();
    if (threadId.length === 0) {
      return '';
    }
    const value: string = this.threadDrafts[threadId];
    return typeof value === 'string' ? value : '';
  }

  setThreadDraft(threadId: string, text: string): void {
    this.ensureLoaded();
    if (threadId.length === 0) {
      return;
    }
    const current: string = this.getThreadDraft(threadId);
    if (current === text) {
      return;
    }
    const next: Record<string, string> = {};
    const keys: string[] = Object.keys(this.threadDrafts);
    for (let i: number = 0; i < keys.length; i++) {
      const key: string = keys[i];
      if (key !== threadId) {
        next[key] = this.threadDrafts[key];
      }
    }
    if (text.length > 0) {
      next[threadId] = text;
    }
    this.threadDrafts = next;
    this.mutationVersion += 1;
    this.schedulePersist();
  }

  flush(): void {
    this.cancelPendingPersist();
    if (!this.dirty) {
      return;
    }
    this.dirty = !this.persist();
  }

  rendererDraftRevision(): number { return this.mutationVersion; }

  checkpointForRendererRestart(): boolean {
    this.ensureLoaded();
    if (!this.loadedSafely) { return false; }
    this.cancelPendingPersist();
    const persisted = this.persist(true);
    this.dirty = !persisted;
    return persisted;
  }

  clear(): void {
    this.mutationVersion += 1;
    this.cancelPendingPersist();
    this.dirty = false;
    this.loaded = true;
    this.loadedSafely = true;
    this.taskDrafts = [];
    this.threadDrafts = {};
    try {
      if (fs.accessSync(this.filePath)) {
        fs.unlinkSync(this.filePath);
      }
    } catch (_caught) {
      // Ignore cleanup errors on sandboxed cache paths.
    }
  }

  private cancelPendingPersist(): void {
    if (this.persistTimer >= 0) {
      clearTimeout(this.persistTimer);
      this.persistTimer = -1;
    }
  }

  private schedulePersist(): void {
    this.dirty = true;
    if (this.persistTimer >= 0) {
      return;
    }
    this.persistTimer = setTimeout((): void => {
      this.persistTimer = -1;
      this.flush();
    }, THREAD_DRAFT_PERSIST_DEBOUNCE_MS);
  }

  private persist(verifyForRendererRestart: boolean = false): boolean {
    try {
      const payload: UnsentDraftsPayload = {
        schemaVersion: UNSENT_DRAFTS_SCHEMA_VERSION,
        taskDrafts: this.taskDrafts,
        threadDrafts: this.threadDrafts,
      };
      const json: string = JSON.stringify(payload);
      if (json.length > MAX_SERIALIZED_LENGTH) {
        return false;
      }
      if (verifyForRendererRestart) { return writeExactRendererCheckpoint(this.filePath, json); }
      const file: fs.File = fs.openSync(
        this.filePath,
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC,
      );
      try {
        fs.writeSync(file.fd, json);
      } finally {
        fs.closeSync(file);
      }
      return true;
    } catch (_caught) {
      // Editing remains available, but an explicit restart must not treat this as saved.
      return false;
    }
  }
}
