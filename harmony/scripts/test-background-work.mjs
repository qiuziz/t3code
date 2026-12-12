import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const path = new URL('../entry/src/main/ets/', import.meta.url);
const model = readFileSync(new URL('pages/components/BackgroundWorkModel.ets', path), 'utf8');
const { toBackgroundWork } = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(model)).toString('base64'));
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
    { id: 'job-one', label: 'Command', kind: 'Command', awaited: false },
    { id: 'job-two', label: 'Checking fixtures', kind: 'Subagent', awaited: true },
    { id: 'job-three', label: 'Monitor', kind: 'Monitor', awaited: false },
    { id: 'job-four', label: 'Background task', kind: 'Background task', awaited: false },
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
  assert.match(view, /this\.environmentId \+ '\|' \+ this\.threadId/);
  const pane = view.slice(view.indexOf('  private BackgroundWorkPane'), view.indexOf("  @Prop @Watch('onThreadChanged')"));
  assert.doesNotMatch(pane, /onOpen|onSend|request\(|dispatch\(/);
});
