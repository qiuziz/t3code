import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { test } from 'node:test';

const source = (path) => readFileSync(new URL('../entry/src/main/ets/' + path, import.meta.url), 'utf8');

test('compact Index owns the one-shot anchor beyond the lifetime of ThreadList', () => {
  const index = source('pages/Index.ets');
  assert.match(index, /private readonly compactShelfReturn = new CompactShelfReturnState/);
  assert.equal([...index.matchAll(/compactShelfReturn: this\.compactShelfReturn/g)].length, 1);
  assert.match(index, /pane: 'screen',[\s\S]{0,260}compactShelfReturn: this\.compactShelfReturn/);
  const shelf = source('pages/ThreadList.ets');
  assert.match(shelf, /onScrollVisibleContentChange\(\(start: VisibleListContentInfo/);
  assert.match(shelf, /getItemRect\(index\)/);
  assert.match(shelf, /scrollToIndex\(target\.index, false, ScrollAlign\.START/);
  assert.equal([...shelf.matchAll(/this\.openFromShelf\(entry\.thread\.id\)/g)].length, 2);
});

const logic = await import('data:text/javascript;base64,' + Buffer.from(
  (await import('node:module')).stripTypeScriptTypes(source('pages/components/CompactShelfReturnState.ets')),
).toString('base64'));

const filters = { environmentFilter: 'env', projectFilter: 'project', query: ' Query ',
  searching: true, settledLimit: 20 };
const shelves = [true, false, false, true];
const key = logic.compactShelfScope('workspace-A', filters, shelves);
const anchor = { scope: key, row: 't:b', nextRow: 't:c', previousRow: 't:a', offsetVp: 18.5 };

test('remount resolves the first visible stable row after regroup or insertion, preserving offset', () => {
  assert.deepEqual(logic.resolveCompactShelfTarget(anchor, key, ['new', 't:a', 't:b', 't:c']),
    { index: 2, offsetVp: 18.5 });
  assert.deepEqual(logic.resolveCompactShelfTarget(anchor, key, ['t:a', 't:c']),
    { index: 1, offsetVp: 0 });
  assert.deepEqual(logic.resolveCompactShelfTarget(anchor, key, ['new', 't:a']),
    { index: 1, offsetVp: 0 });
  assert.equal(logic.resolveCompactShelfTarget(anchor, key, ['unrelated']), null);
});

test('no stale anchor crosses a workspace, filter or shelf group, and handoff is consumed once', () => {
  const visit = { workspace: 'workspace-A', filters, anchor };
  const store = new logic.CompactShelfReturnState();
  store.save(visit);
  assert.equal(store.take('workspace-B'), null);
  assert.equal(store.take('workspace-A'), null);
  store.save(visit);
  assert.deepEqual(store.take('workspace-A'), visit);
  assert.equal(store.take('workspace-A'), null);
  for (const scope of [
    logic.compactShelfScope('workspace-B', filters, shelves),
    logic.compactShelfScope('workspace-A', { ...filters, projectFilter: 'different' }, shelves),
    logic.compactShelfScope('workspace-A', filters, [false, false, false, true]),
  ]) {
    assert.equal(logic.resolveCompactShelfTarget(anchor, scope, ['t:b']), null);
  }
});
