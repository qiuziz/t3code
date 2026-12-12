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
    out.push({ id: id, label: summary.length > 0 ? summary : kind, kind: kind, awaited: row.awaited === true });
  }
  return out;
}
