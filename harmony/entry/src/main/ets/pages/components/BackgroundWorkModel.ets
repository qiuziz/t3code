export interface BackgroundWorkWire {
  taskId?: string;
  kind?: string;
  description?: string;
  awaited?: boolean;
  childThreadId?: string;
  sourceThreadId?: string;
}

export interface BackgroundWorkItem {
  id: string;
  label: string;
  kind: string;
  rawKind: string;
  awaited: boolean;
  localChildThreadId?: string;
}

export function toBackgroundWork(raw: BackgroundWorkWire[] | undefined): BackgroundWorkItem[] {
  const out: BackgroundWorkItem[] = [];
  if (!Array.isArray(raw)) return out;
  const seen: Set<string> = new Set<string>();
  const count: number = Math.min(raw.length, 128);
  for (let i: number = 0; i < count && out.length < 40; i++) {
    const row: BackgroundWorkWire = raw[i];
    if (row === null || row === undefined || typeof row.taskId !== 'string') continue;
    const id: string = row.taskId.trim();
    if (id.length === 0 || id.length > 256 || seen.has(id)) continue;
    seen.add(id);
    const kind: string = row.kind === 'subagent' ? 'Subagent' : row.kind === 'monitor' ? 'Monitor'
      : row.kind === 'command' ? 'Command' : 'Background task';
    // Intentionally omit raw command lines, child ids, and command output from the summary panel.
    const summary: string = typeof row.description === 'string'
      ? row.description.replace(/[\x00-\x1f\x7f]+/g, ' ').trim().substring(0, 160) : '';
    const rawKind: string = row.kind === 'subagent' || row.kind === 'monitor' || row.kind === 'command'
      ? row.kind : 'background_task';
    out.push({ id: id, label: summary.length > 0 ? summary : kind, kind: kind, rawKind: rawKind,
      awaited: row.awaited === true });
  }
  return out;
}

// iOS threadExecution.ts:701-772 BACKGROUND_WORK_KINDS (order, singular, count).
function kindOrder(rawKind: string): number {
  return rawKind === 'subagent' ? 0 : rawKind === 'command' ? 1 : rawKind === 'monitor' ? 2 : 3;
}

function kindNoun(rawKind: string): string {
  return rawKind === 'background_task' ? 'background task' : rawKind;
}

function kindCount(rawKind: string, count: number): string {
  return count + ' ' + kindNoun(rawKind) + (count === 1 ? '' : 's');
}

// iOS threadExecution.ts:821-824.
function joinWithAnd(parts: string[]): string {
  if (parts.length <= 1) {
    return parts.join('');
  }
  return parts.slice(0, -1).join(', ') + ' and ' + parts[parts.length - 1];
}

// iOS orchestrationV2PendingBackgroundWork.ts:102-127: awaited work, subagents and background tasks hold completion.
function holdsCompletion(items: BackgroundWorkItem[]): boolean {
  return items.some((item: BackgroundWorkItem): boolean =>
    item.awaited || item.rawKind === 'subagent' || item.rawKind === 'background_task');
}

export interface BackgroundWorkLine {
  title: string;
  waiting: boolean;
  accessibilityLabel: string;
}

/** iOS presentPendingBackgroundWork (threadExecution.ts:878-946), the title of the feed's background status line. */
export function presentBackgroundWorkLine(source: BackgroundWorkItem[]): BackgroundWorkLine | null {
  if (source.length === 0) {
    return null;
  }
  const waiting: boolean = holdsCompletion(source);
  const items: BackgroundWorkItem[] = source.slice().sort((left: BackgroundWorkItem, right: BackgroundWorkItem): number =>
    kindOrder(left.rawKind) - kindOrder(right.rawKind));
  let title: string;
  if (items.length === 1) {
    const only: BackgroundWorkItem = items[0];
    if (only.label !== only.kind) {
      title = (waiting ? 'Waiting · ' : 'Running · ') + only.label;
    } else {
      title = (waiting ? 'Waiting on a ' : 'Running a ') + kindNoun(only.rawKind);
    }
  } else {
    const kinds: string[] = [];
    const counts: number[] = [];
    for (const item of items) {
      const at: number = kinds.indexOf(item.rawKind);
      if (at < 0) {
        kinds.push(item.rawKind);
        counts.push(1);
      } else {
        counts[at] += 1;
      }
    }
    const groups: string = joinWithAnd(kinds.map((kind: string, index: number): string => kindCount(kind, counts[index])));
    title = (waiting ? 'Waiting on ' : 'Running ') + groups;
  }
  const labels: string = items.map((item: BackgroundWorkItem): string => item.label).join(', ');
  return { title: title, waiting: waiting, accessibilityLabel: title + ': ' + labels };
}
