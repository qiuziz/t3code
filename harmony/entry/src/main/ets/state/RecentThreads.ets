import { fileIo as fs } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { ThreadMessage, ThreadSummary } from './ThreadStore';
import { writeExactRendererCheckpoint } from './RendererLocalCheckpoint';

/**
 * Cold-start cache for the last rendered environment state. iOS hydrates the thread
 * route from its SQLite cache before the connection answers; this is the same idea
 * with a single bounded JSON file in the app-private cache directory (no permission,
 * excluded from backup, cleared whenever the paired environment changes).
 */
const CACHE_FILE_NAME: string = 'recent-threads.v1.json';
export const RECENT_THREADS_SCHEMA_VERSION: number = 1;
/** Matches the official compact thread cache ceiling; larger snapshots are not cached. */
const MAX_SERIALIZED_LENGTH: number = 4 * 1024 * 1024;
const MAX_THREAD_ROWS: number = 80;
const MAX_THREAD_MESSAGES: number = 200;

export interface RendererLoadedThreadCache {
  threadId: string;
  messages: ThreadMessage[];
}

export interface RecentThreadSnapshot {
  schemaVersion: number;
  environmentId: string;
  httpBaseUrl: string;
  savedAtMs: number;
  threads: ThreadSummary[];
  selectedThreadId: string;
  selectedTitle: string;
  selectedProjectTitle: string;
  selectedStatus: string;
  messages: ThreadMessage[];
  // Local-only handoff after backing out of detail on a phone; never an ArkTS route to restore.
  rendererLoadedThread?: RendererLoadedThreadCache;
}

export class RecentThreads {
  private readonly filePath: string;

  private constructor(filePath: string) {
    this.filePath = filePath;
  }

  static create(context: common.Context): RecentThreads {
    return new RecentThreads(`${context.cacheDir}/${CACHE_FILE_NAME}`);
  }

  /** Returns null on any mismatch; a cache read must never break the real session. */
  load(environmentId: string, httpBaseUrl: string): RecentThreadSnapshot | null {
    try {
      if (!fs.accessSync(this.filePath)) {
        return null;
      }
      const raw: string = fs.readTextSync(this.filePath);
      if (raw.length === 0 || raw.length > MAX_SERIALIZED_LENGTH) {
        return null;
      }
      const parsed: RecentThreadSnapshot = JSON.parse(raw) as RecentThreadSnapshot;
      if (parsed.schemaVersion !== RECENT_THREADS_SCHEMA_VERSION) {
        return null;
      }
      if (parsed.environmentId !== environmentId || parsed.httpBaseUrl !== httpBaseUrl) {
        return null;
      }
      if (!Array.isArray(parsed.threads) || !Array.isArray(parsed.messages)) {
        return null;
      }
      if (parsed.selectedStatus === 'queued') {
        // A queued seat is not a working status; a cached run must not keep Thinking up.
        parsed.selectedStatus = 'idle';
      }
      return parsed;
    } catch (_caught) {
      return null;
    }
  }

  save(snapshot: RecentThreadSnapshot, verifyForRendererRestart: boolean = false): boolean {
    try {
      const rows: ThreadSummary[] = snapshot.threads.length > MAX_THREAD_ROWS
        ? snapshot.threads.slice(0, MAX_THREAD_ROWS)
        : snapshot.threads;
      const messages: ThreadMessage[] = snapshot.messages.length > MAX_THREAD_MESSAGES
        ? snapshot.messages.slice(snapshot.messages.length - MAX_THREAD_MESSAGES)
        : snapshot.messages;
      const bounded: RecentThreadSnapshot = {
        schemaVersion: snapshot.schemaVersion,
        environmentId: snapshot.environmentId,
        httpBaseUrl: snapshot.httpBaseUrl,
        savedAtMs: snapshot.savedAtMs,
        threads: rows,
        selectedThreadId: snapshot.selectedThreadId,
        selectedTitle: snapshot.selectedTitle,
        selectedProjectTitle: snapshot.selectedProjectTitle,
        selectedStatus: snapshot.selectedStatus,
        messages: messages,
        rendererLoadedThread: snapshot.rendererLoadedThread,
      };
      const json: string = JSON.stringify(bounded);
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
      // A cache write that fails (quota, sandbox) must not disturb the live thread.
      return false;
    }
  }

  clear(): void {
    try {
      if (fs.accessSync(this.filePath)) {
        fs.unlinkSync(this.filePath);
      }
    } catch (_caught) {
      // Ignore: a leftover cache file is replaced by the next save.
    }
  }
}
