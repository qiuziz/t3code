import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
const root = new URL('../entry/src/main/ets/', import.meta.url);
const s = readFileSync(new URL('model/IssueSavedViews.ets', root), 'utf8');
const { readIssueSavedViews, issueSavedViewsKey, appendIssueSavedView } = await import(
  'data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(s)).toString('base64')
);
const valid = {name:'Active frontend', query:'front', state:'open', involvement:'assigned'};
test('is scoped by exact paired environment, never by URL or default global key', () => {
  assert.notEqual(issueSavedViewsKey('env-A'), issueSavedViewsKey('env-B'));
  for (const key of ['', ' env-A ', 'https://secret', 'a'.repeat(129)]) assert.equal(issueSavedViewsKey(key), '');
});
test('round trips only supported native filters, rejecting duplicate and malformed data', () => {
  const a = appendIssueSavedView([], {...valid, query: '  front '});
  assert.deepEqual(a, [valid]);
  assert.deepEqual(readIssueSavedViews(JSON.stringify(a)), [valid]);
  assert.deepEqual(readIssueSavedViews(JSON.stringify([valid, valid])), []);
  assert.deepEqual(readIssueSavedViews(JSON.stringify([{...valid, state:'invalid'}])), []);
  assert.equal(appendIssueSavedView(a, {...valid, name:'Duplicate controls'}), null);
  assert.equal(appendIssueSavedView(a, {...valid, query:'two'}), null);
});
test('native issues route saves explicitly, and applies only via existing read controls', () => {
  const view = readFileSync(new URL('pages/IssuesView.ets', root), 'utf8');
  const index = readFileSync(new URL('pages/Index.ets', root), 'utf8');
  assert.match(index, /IssuesView\(\{[\s\S]*?environmentId: this\.activeEnv\?\.environmentId \?\? ''/);
  assert.match(view, /Button\('Save current filters'\)[\s\S]*?this\.saveCurrentIssueView\(\)/);
  assert.match(view, /this\.searchQuery = saved\.query;[\s\S]*?this\.reload\(\);/);
  assert.doesNotMatch(view, /durableWriteString/);
});

