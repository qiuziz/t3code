import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const path = new URL('../entry/src/main/ets/', import.meta.url);
const model = readFileSync(new URL('pages/components/BackgroundWorkModel.ets', path), 'utf8');
const { toBackgroundWork, presentBackgroundWorkLine } = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(model)).toString('base64'));
const store = readFileSync(new URL('state/ThreadStore.ets', path), 'utf8');
const index = readFileSync(new URL('pages/Index.ets', path), 'utf8');
const view = readFileSync(new URL('pages/ThreadView.ets', path), 'utf8');

test('pending work roster is bounded and does not disclose raw command or child IDs', () => {
  const rows = toBackgroundWork([
    { kind: 'command', taskId: 'job-one', command: 'do-not-display' },
    { kind: 'subagent', taskId: 'job-two', description: 'Checking\nfixtures', childThreadId: 'do-not-display', awaited: true },
    { kind: 'monitor', taskId: 'job-two' },
    { kind: 'monitor', taskId: 'job-three' },
    { kind: 'unknown', taskId: 'job-four' },
    { kind: 'command', taskId: '' }, null,
  ]);
  assert.deepEqual(rows, [
    { id: 'job-one', label: 'Command', kind: 'Command', rawKind: 'command', awaited: false },
    { id: 'job-two', label: 'Checking fixtures', kind: 'Subagent', rawKind: 'subagent', awaited: true },
    { id: 'job-three', label: 'Monitor', kind: 'Monitor', rawKind: 'monitor', awaited: false },
    { id: 'job-four', label: 'Background task', kind: 'Background task', rawKind: 'background_task', awaited: false },
  ]);
  assert.equal(toBackgroundWork(Array.from({length: 200}, (_, i) => ({taskId: 'item-'+i}))).length, 40);
  assert.deepEqual(toBackgroundWork(undefined), []);
});

test('both ThreadView entries use primary live data and cannot navigate or dispatch from pane', () => {
  assert.equal(index.match(/backgroundWork: this\.visibleBackgroundWork\(this\.threads, this\.archivedThreads\)/g)?.length, 2);
  const route = index.slice(index.indexOf('  private visibleBackgroundWork'), index.indexOf('  private async handleAddProjectSource'));
  assert.match(route, /this\.phase !== 'connected'/);
  assert.match(route, /store\.currentThreadId\(\) !== this\.selectedThreadId/);
  assert.match(route, /matched === null \? \[\] : store\.currentBackgroundWork\(\)/);
  assert.match(store, /shellLaunchThreadHints\.get\(ownerThreadId\)\?\.pendingBackgroundTasks/);
  assert.doesNotMatch(store.slice(store.indexOf('export interface ThreadSummary'), store.indexOf('export interface ProjectSummary')),
    /pendingBackgroundWork|pendingBackgroundTasks/);
  // iOS has no top pane; background work is a status line at the feed end whose only action is Stop.
  assert.doesNotMatch(view, /BackgroundWorkPane|Background work \(/);
  const start = view.indexOf('backgroundLine, rendered by');
  const line = view.slice(start, view.indexOf('if (this.isSettled && !isThreadActiveStatus', start));
  assert.match(line, /void this\.handleStop\(\)/);
  assert.doesNotMatch(line, /onOpen|onSend|request\(|dispatch\(/);
});

test('status line title follows iOS presentPendingBackgroundWork', () => {
  const rows = (list) => toBackgroundWork(list);
  assert.equal(presentBackgroundWorkLine([]), null);
  assert.equal(presentBackgroundWorkLine(rows([{ taskId: 'a', kind: 'command' }])).title, 'Running a command');
  assert.equal(presentBackgroundWorkLine(rows([{ taskId: 'a', kind: 'command', awaited: true }])).title, 'Waiting on a command');
  assert.equal(presentBackgroundWorkLine(rows([{ taskId: 'a', kind: 'subagent', description: 'Review' }])).title, 'Waiting · Review');
  assert.equal(presentBackgroundWorkLine(rows([{ taskId: 'a', kind: 'monitor', description: 'npm run dev' }])).title, 'Running · npm run dev');
  const many = presentBackgroundWorkLine(rows([
    { taskId: 'a', kind: 'monitor' }, { taskId: 'b', kind: 'command' }, { taskId: 'c', kind: 'command' }, { taskId: 'd', kind: 'subagent' },
  ]));
  assert.equal(many.title, 'Waiting on 1 subagent, 2 commands and 1 monitor');
  assert.equal(many.waiting, true);
  assert.equal(presentBackgroundWorkLine(rows([{ taskId: 'a', kind: 'command' }, { taskId: 'b', kind: 'monitor' }])).title,
    'Running 1 command and 1 monitor');
});
