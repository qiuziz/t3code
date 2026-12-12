import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const file = readFileSync(new URL('../entry/src/main/ets/pages/components/ThreadViewComponents.ets', import.meta.url), 'utf-8');
const source = stripTypeScriptTypes(file.split('\n@Component')[0].replace(/^[\s\S]*?(?=interface MessageExtraFields)/, ''));
const { buildThreadTimeline } = await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));
const msg = (id, role, itemType, text, extras = {}) => ({
  id, role, itemType, text, runId: 'run-1', createdAt: '2026-12-09T00:00:00Z',
  pending: false, status: 'completed', ...extras,
});
const options = (overrides = {}) => ({
  threadActive: true, expandedRunKeys: [], collapsedRunKeys: [],
  expandedGroupKeys: [], expandedRowIds: [],
  expandedThoughtIds: [], collapsedThoughtIds: [], detailLoadingIds: [],
  detailErrors: new Map(), detailMissingIds: [], detailAppliedIds: [], ...overrides,
});
const group = rows => rows.find(row => row.kind === 'work-group');
const command = (id, extras = {}) => msg(id, 'work', 'command_execution', 'test -f harmless', extras);

test('live groups default collapsed, prefer an earlier active item over a newer settled event, and explicitly expand', () => {
  const messages = [msg('thought', 'reasoning', 'reasoning', '**Checking fixtures** Internal details.'),
    command('live', { pending: true, status: 'running', detail: 'fixture output' }), command('later')];
  const rows = buildThreadTimeline(messages, options());
  const header = group(rows);
  assert.equal(header.expanded, false);
  assert.equal(header.label, 'Running test');
  assert.equal(header.thought, 'Checking fixtures');
  assert.equal(rows.some(row => row.kind === 'work-row' || row.kind === 'thought-group'), false);
  const expanded = buildThreadTimeline(messages, options({ expandedGroupKeys: [header.runKey], expandedRowIds: ['live'] }));
  assert.equal(group(expanded).expanded, true);
  assert.equal(group(expanded).thought, '');
  assert.equal(expanded.find(row => row.id === 'live').detail, 'fixture output');
  assert.equal(expanded.find(row => row.id === 'live').label, 'test -f harmless');
});

test('a pending thought uses its own semantic live label and an update of the same length invalidates the preview', () => {
  const rows = text => buildThreadTimeline([command('one'), msg('thinking', 'reasoning', 'reasoning', text,
    { pending: true, status: 'running' }), command('later')], options());
  assert.equal(group(rows('**First path**')).label, 'Thinking');
  assert.equal(group(rows('**First path**')).thought, 'First path');
  assert.notEqual(group(rows('**First path**')).revision, group(rows('**Other path**')).revision);
});

test('settled groups use command counts after explicit run expansion; ordinary assistant rows stay visible', () => {
  const messages = [command('one'), msg('assistant', 'assistant', 'agent_message', 'Checking now.'), command('two')];
  const state = options({ threadActive: false, expandedRunKeys: ['run-1#one'] });
  const rows = buildThreadTimeline(messages, state);
  assert.equal(group(rows).label, 'Ran 2 commands');
  assert.equal(group(rows).expanded, false);
  assert.equal(rows.find(row => row.id === 'message:assistant').message.text, 'Checking now.');
});
