/**
 * One initial-list snapshot, never a fetcher. Only a verified native HTTP receipt can seed the list.
 */
import type { RendererVerifiedShellReceipt } from './HarmonyRendererShellRcp';

export interface RendererExportedShellReply {
  readonly raw: string;
  readonly snapshotSequence: number;
}

export interface RendererRawShellLease {
  readonly environmentId: string;
  readonly generation: number;
}
interface RendererShellRow {
  id?: string;
  environmentId?: string;
}
interface RendererNativeShellSnapshot {
  schemaVersion?: number;
  snapshotSequence?: number;
  environmentId?: string;
  threads?: RendererShellRow[];
  archivedThreads?: RendererShellRow[];
  projects?: RendererShellRow[];
  olderSettled?: Object;
}
interface RendererShellBinding {
  environmentId: string;
  generation: number;
  shell: boolean;
  thread: boolean;
  history: boolean;
  snapshotSequence: number;
  label?: string;
}
interface RendererShellReply {
  environmentId: string;
  generation: number;
  feature: string;
  kind: string;
  provenance?: string;
  value?: RendererNativeShellSnapshot;
}

const MAX_SHELL_JSON_CHARS: number = 2 * 1024 * 1024;
const MAX_SHELL_ROWS: number = 12_000;
let lastShellGeneration: number = 0;

function safeBindingId(value: string): boolean {
  return typeof value === 'string' && /^[A-Za-z0-9_:.~-]{1,160}$/.test(value) && value !== '.' && value !== '..';
}

function rowOwnerMatches(rows: RendererShellRow[], environmentId: string, seen: Set<string>): boolean {
  for (let i: number = 0; i < rows.length; i++) {
    const row = rows[i];
    if (typeof row !== 'object' || row === null || typeof row.id !== 'string' || row.id.length === 0 ||
      (row.environmentId !== undefined && row.environmentId !== environmentId) || seen.has(row.id)) {
      return false;
    }
    seen.add(row.id);
  }
  return true;
}

export class RendererRawShellTap {
  private lease: RendererRawShellLease | null = null;
  private snapshotSequence: number = -1;
  private lastReply: string = '';
  private seededFromCache: boolean = false;

  begin(environmentId: string): RendererRawShellLease | null {
    if (!safeBindingId(environmentId) || !Number.isSafeInteger(lastShellGeneration + 1)) { return null; }
    lastShellGeneration += 1;
    const lease: RendererRawShellLease = { environmentId: environmentId, generation: lastShellGeneration };
    this.lease = lease;
    this.snapshotSequence = -1;
    this.lastReply = '';
    this.seededFromCache = false;
    return lease;
  }

  revoke(lease: RendererRawShellLease): void {
    if (lease !== this.lease) { return; }
    this.lease = null;
    this.snapshotSequence = -1;
    this.lastReply = '';
    this.seededFromCache = false;
  }

  seedCachedShell(lease: RendererRawShellLease, cachedReplyJson: string, snapshotSequence: number): boolean {
    if (lease !== this.lease || typeof cachedReplyJson !== 'string' || cachedReplyJson.length === 0 ||
      cachedReplyJson.length > MAX_SHELL_JSON_CHARS || typeof snapshotSequence !== 'number' ||
      !Number.isSafeInteger(snapshotSequence) || snapshotSequence < 0) {
      return false;
    }
    try {
      const parsed = JSON.parse(cachedReplyJson) as RendererShellReply;
      if (typeof parsed !== 'object' || parsed === null || parsed.environmentId !== lease.environmentId ||
        parsed.kind !== 'projection' || typeof parsed.value !== 'object' || parsed.value === null) {
        return false;
      }
      parsed.generation = lease.generation;
      const rewritten: string = JSON.stringify(parsed);
      if (rewritten.length > MAX_SHELL_JSON_CHARS) { return false; }
      this.lastReply = rewritten;
      this.snapshotSequence = snapshotSequence;
      this.seededFromCache = true;
      this.cachedBindingKey = '';
      this.cachedBindingJson = '';
      return true;
    } catch (_e) {
      return false;
    }
  }

  exportLastReply(): RendererExportedShellReply | null {
    if (this.lease === null || this.lastReply.length === 0 || this.snapshotSequence < 0) { return null; }
    const out: RendererExportedShellReply = { raw: this.lastReply, snapshotSequence: this.snapshotSequence };
    return out;
  }

  /** No call from a socket fallback, enrichment, simplified summary, or a JS route. */
  offerVerifiedShell(lease: RendererRawShellLease, receipt: RendererVerifiedShellReceipt): boolean {
    if (receipt.kind !== 'verified-original-shell' || receipt.environmentId !== lease.environmentId) { return false; }
    const snapshot = receipt.snapshot;
    if (lease !== this.lease || typeof snapshot !== 'object' || snapshot === null || Array.isArray(snapshot)) {
      return false;
    }
    const raw = snapshot as RendererNativeShellSnapshot;
    const sequence = raw.snapshotSequence;
    const schema = raw.schemaVersion;
    if (typeof sequence !== 'number' || !Number.isSafeInteger(sequence) || sequence < 0 ||
      (this.seededFromCache ? sequence < this.snapshotSequence : sequence <= this.snapshotSequence) || typeof schema !== 'number' || !Number.isSafeInteger(schema) ||
      schema <= 0 || (raw.environmentId !== undefined && raw.environmentId !== lease.environmentId) ||
      !Array.isArray(raw.threads) || !Array.isArray(raw.archivedThreads) || !Array.isArray(raw.projects) ||
      raw.threads.length + raw.archivedThreads.length + raw.projects.length > MAX_SHELL_ROWS) {
      return false;
    }
    // V2 keeps archived/active disjoint. Do not assign unlabeled rows a different owner.
    const threadIds = new Set<string>();
    if (!rowOwnerMatches(raw.threads, lease.environmentId, threadIds) ||
      !rowOwnerMatches(raw.archivedThreads, lease.environmentId, threadIds) ||
      !rowOwnerMatches(raw.projects, lease.environmentId, new Set<string>())) { return false; }
    // Keep canonical wire data, not the ArkTS reducer's flattened titles/statuses.
    // Ignore all top-level properties outside the pinned V2 shell snapshot contract.
    const value: RendererNativeShellSnapshot = {
      schemaVersion: schema, snapshotSequence: sequence, threads: raw.threads,
      archivedThreads: raw.archivedThreads, projects: raw.projects, olderSettled: raw.olderSettled,
    };
    const reply: RendererShellReply = {
      environmentId: lease.environmentId, generation: lease.generation,
      feature: 'shell', kind: 'projection', provenance: 'native-projection', value: value,
    };
    try {
      const serialized: string = JSON.stringify(reply);
      if (serialized.length > MAX_SHELL_JSON_CHARS ||
        /"(?:authorization|accessToken|refreshToken|wsTicket|pairingUrl|dpopProof|privateKey)"\s*:/i.test(serialized)) {
        return false;
      }
      this.lastReply = serialized;
      this.snapshotSequence = sequence;
      this.seededFromCache = false;
      return true;
    } catch (_caught) {
      return false;
    }
  }

  private cachedBindingKey: string = '';
  private cachedBindingJson: string = '';

  binding(lease: RendererRawShellLease, environmentLabel: string = ''): string {
    if (lease !== this.lease) { return ''; }
    const cleanLabel: string = environmentLabel.trim();
    const cacheKey: string = `${lease.environmentId}|${lease.generation}|${this.snapshotSequence}|${cleanLabel}`;
    if (cacheKey === this.cachedBindingKey && this.cachedBindingJson.length > 0) {
      return this.cachedBindingJson;
    }
    const binding: RendererShellBinding = { environmentId: lease.environmentId, generation: lease.generation,
      shell: true, thread: true, history: true, snapshotSequence: this.snapshotSequence };
    if (cleanLabel.length > 0 && cleanLabel.length <= 120 && cleanLabel.indexOf('://') < 0) {
      binding.label = cleanLabel;
    }
    this.cachedBindingKey = cacheKey;
    this.cachedBindingJson = JSON.stringify(binding);
    return this.cachedBindingJson;
  }

  read(lease: RendererRawShellLease, requestedEnvironmentId: string, requestedGeneration: number): string {
    if (lease !== this.lease || lease.environmentId !== requestedEnvironmentId ||
      lease.generation !== requestedGeneration) { return ''; }
    if (this.lastReply.length > 0) { return this.lastReply; }
    const missing: RendererShellReply = { environmentId: lease.environmentId, generation: lease.generation,
      feature: 'shell', kind: 'missing' };
    return JSON.stringify(missing);
  }
}
