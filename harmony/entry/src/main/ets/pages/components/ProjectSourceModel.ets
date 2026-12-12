export interface ProjectSourceInput {
  mode: string;
  path: string;
  remoteUrl: string;
}

export interface ProjectSourceResult {
  projectId: string;
  cloneStarted: boolean;
}

export interface ProjectCloneUpdate {
  phase: string;
  percent: number;
}

export interface ProjectCloneStatusRow {
  projectId?: string;
  phase?: string;
  percent?: number | null;
}

export function projectCloneUpdateFor(
  rows: ProjectCloneStatusRow[], expectedProjectId: string,
): ProjectCloneUpdate | null {
  for (let i: number = 0; i < rows.length; i++) {
    const row: ProjectCloneStatusRow = rows[i];
    if (row === null || row === undefined || row.projectId !== expectedProjectId) continue;
    const phase: string = typeof row.phase === 'string' ? row.phase : '';
    if (phase !== 'running' && phase !== 'done' && phase !== 'failed' && phase !== 'cancelled') continue;
    const value: number = typeof row.percent === 'number' && Number.isFinite(row.percent) &&
      row.percent >= 0 && row.percent <= 100 ? Math.floor(row.percent) : -1;
    return { phase: phase, percent: value };
  }
  return null;
}

export function projectSourcePath(value: string): string {
  const raw: string = value.trim();
  if (raw.length > 4096 || /[\x00-\x1f\x7f]/.test(raw) || !raw.startsWith('/')) return '';
  const parts: string[] = raw.split('/');
  const clean: string[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    const part: string = parts[i];
    if (part === '..') return '';
    if (part.length > 0 && part !== '.') clean.push(part);
  }
  return clean.length > 0 ? '/' + clean.join('/') : '';
}

export function projectSourceRemote(value: string): string {
  const raw: string = value.trim();
  // Do not accept local-file, transport-helper, credential-bearing, shell or query input.
  if (raw.length > 2048 || !/^https:\/\/(?:[a-zA-Z0-9](?:[a-zA-Z0-9.-]*[a-zA-Z0-9])?)(?::[1-9]\d{0,4})?\/[a-zA-Z0-9._~/-]+$/.test(raw)) return '';
  const path: string = raw.substring(raw.indexOf('/', 8) + 1);
  const parts: string[] = path.split('/');
  for (let i: number = 0; i < parts.length; i++) {
    if (parts[i] === '..' || parts[i] === '.') return '';
  }
  return path.replace(/\/+$/, '').length > 0 ? raw : '';
}

export function projectSourceTitle(path: string): string {
  return path.substring(path.lastIndexOf('/') + 1);
}

export function projectSourceProblem(input: ProjectSourceInput): string {
  if (input.mode !== 'existing' && input.mode !== 'create' && input.mode !== 'clone') return 'Select a project source.';
  if (projectSourcePath(input.path).length === 0) return 'Enter an absolute folder path on the connected Desktop.';
  if (input.mode === 'clone' && projectSourceRemote(input.remoteUrl).length === 0) {
    return 'Enter an HTTPS repository URL without credentials, query or fragment.';
  }
  return '';
}
