export const WORKFLOW_READ_LIST: string = 'workflows.subscribe';
export const WORKFLOW_READ_RUN: string = 'workflows.get';
const MAX_ROWS: number = 150;

export interface WorkflowReadRun {
  runId: string;
  workflow: string;
  title: string;
  status: string;
  startedAt: string;
}
export interface WorkflowReadStep {
  name: string;
  kind: string;
  status: string;
  startedAt: string;
  detail: string;
}
interface WorkflowSnapshotWire {
  workflows?: object[];
  runs?: object[];
  questions?: object[];
}
interface WorkflowRunWire {
  runId?: string;
  workflow?: string;
  title?: string;
  status?: string;
  startedAt?: string;
}
interface WorkflowStepWire {
  name?: string;
  kind?: string;
  status?: string;
  startedAt?: string;
  detail?: string;
}
interface WorkflowDetailWire {
  run?: object;
  steps?: object[];
}
export interface WorkflowReadDetail {
  run: WorkflowReadRun;
  steps: WorkflowReadStep[];
}
function safeText(value: string | undefined, max: number): string {
  return typeof value === 'string' ? value.substring(0, max) : '';
}
function readRun(value: object | null | undefined): WorkflowReadRun | null {
  if (value === null || typeof value !== 'object') {
    return null;
  }
  const wire: WorkflowRunWire = value as WorkflowRunWire;
  if (typeof wire.runId !== 'string' || wire.runId.trim().length === 0 || wire.runId.length > 240 ||
    typeof wire.workflow !== 'string' || typeof wire.status !== 'string' || typeof wire.startedAt !== 'string') {
    return null;
  }
  return {
    runId: wire.runId, workflow: safeText(wire.workflow, 120), title: safeText(wire.title, 180),
    status: safeText(wire.status, 32), startedAt: safeText(wire.startedAt, 48),
  };
}
export function decodeWorkflowReadList(value: object): WorkflowReadRun[] | null {
  if (value === null || typeof value !== 'object') {
    return null;
  }
  const wire: WorkflowSnapshotWire = value as WorkflowSnapshotWire;
  if (!Array.isArray(wire.runs) || !Array.isArray(wire.workflows) || !Array.isArray(wire.questions)) {
    return null;
  }
  const rows: WorkflowReadRun[] = [];
  const seen: Set<string> = new Set<string>();
  for (let i: number = 0; i < Math.min(wire.runs.length, MAX_ROWS); i++) {
    const run: WorkflowReadRun | null = readRun(wire.runs[i]);
    if (run === null || seen.has(run.runId)) {
      return null;
    }
    seen.add(run.runId);
    rows.push(run);
  }
  return rows;
}
export function decodeWorkflowReadDetail(value: object, requestedId: string): WorkflowReadDetail | null {
  if (value === null || typeof value !== 'object') {
    return null;
  }
  const wire: WorkflowDetailWire = value as WorkflowDetailWire;
  const run: WorkflowReadRun | null = readRun(wire.run);
  if (run === null || run.runId !== requestedId || !Array.isArray(wire.steps)) {
    return null;
  }
  const steps: WorkflowReadStep[] = [];
  for (let i: number = 0; i < Math.min(wire.steps.length, MAX_ROWS); i++) {
    const row: object = wire.steps[i];
    if (row === null || typeof row !== 'object') {
      return null;
    }
    const step: WorkflowStepWire = row as WorkflowStepWire;
    if (typeof step.name !== 'string' || typeof step.startedAt !== 'string' ||
      typeof step.kind !== 'string' || typeof step.status !== 'string') {
      return null;
    }
    steps.push({
      name: safeText(step.name, 140), kind: safeText(step.kind, 24), status: safeText(step.status, 32),
      startedAt: safeText(step.startedAt, 48), detail: safeText(step.detail, 300),
    });
  }
  return { run: run, steps: steps };
}

