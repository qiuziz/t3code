import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';
import vm from 'node:vm';

const pages = new URL('../entry/src/main/ets/pages/', import.meta.url);
const model = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(
  readFileSync(new URL('SettingsModel.ets', pages), 'utf-8')
)).toString('base64'));
const view = readFileSync(new URL('SettingsView.ets', pages), 'utf-8');
const asMethod = (name) => view.match(new RegExp('  private ' + name + '\\([^\\n]*\\)[^\\n]* \\{[\\s\\S]*?\\n  \\}'))?.[0];
const a = { environmentId: 'a', httpBaseUrl: 'https://example.invalid/t3?pair=do-not-render#secret', label: 'Same label', expiresAtMs: 1 };
const b = { ...a, environmentId: 'b' };

test('details resolve unique saved owner by exact ID, never by shared host or label', () => {
  assert.equal(model.findSavedEnvironmentDetail('b', [a, b]), b);
  for (const id of ['missing', ' b', '', 'A']) {
    assert.equal(model.findSavedEnvironmentDetail(id, [a, b]), null);
  }
  assert.equal(model.findSavedEnvironmentDetail('b', [a, b, b]), null);
});

test('display code never returns path, query, fragment or credentials', () => {
  assert.equal(model.savedEnvironmentDisplayHost(a.httpBaseUrl), 'example.invalid');
  assert.equal(model.savedEnvironmentDisplayHost('http://[::1]:3773?pair=secret'), '[::1]:3773');
  for (const url of [
    'https://user:secret@example.invalid/pair', 'file:///secret',
    't3://pair?secret=bad', 'https://example.invalid%40secret',
    'https://user@example.invalid', 'https://example.invalid\\@local',
  ]) {
    assert.equal(model.savedEnvironmentDisplayHost(url), '');
  }
  assert.equal(model.savedEnvironmentDisplayName({ ...a, label: 't3://pair?token=secret' }), 'example.invalid');
});

test('the native detail button opens the exact owner and never dispatches a management action', () => {
  const button = view.split('private SavedEnvironmentDetailsButton(')[1].split('private EnvironmentDetailBody(')[0];
  assert.match(button, /Button\(\{ type: ButtonType\.Normal \}\)/);
  assert.match(button, /accessibilityText\('Details for '/);
  assert.match(button, /this\.openSavedEnvironmentDetail\(env\.environmentId\)/);
  assert.doesNotMatch(button, /onSelectSavedEnvironment|onConnectSavedEnvironment|onDisconnectSavedEnvironment|onRemoveSavedEnvironment/);
  assert.ok((view.match(/this\.SavedEnvironmentDetailsButton\(env\)/g)?.length ?? 0) >= 1);
  const methods = ['openSavedEnvironmentDetail', 'handleInnerBack', 'savedEnvironmentDetailRows'].map(asMethod);
  assert.ok(methods.every(Boolean));
  const state = vm.runInNewContext(stripTypeScriptTypes('class View {\n' + methods.join('\n') + '\n} new View()'), {
    findSavedEnvironmentDetail: model.findSavedEnvironmentDetail,
    savedEnvironmentDisplayName: model.savedEnvironmentDisplayName,
    savedEnvironmentDisplayHost: model.savedEnvironmentDisplayHost,
    formatConnectionPhaseLabel: model.formatConnectionPhaseLabel,
    formatCredentialExpiryLabel: model.formatCredentialExpiryLabel,
    detailRow: (label, value) => ({ label, value }),
  });
  let traceClears = 0;
  Object.assign(state, { clearTraceSummary: () => { traceClears += 1; },
    page: 'environment', environmentId: 'a', phase: 'connected',
    selectedSavedEnvironmentId: '', savedEnvironments: [a, b], coexistenceEnabled: false });
  state.openSavedEnvironmentDetail('missing');
  assert.equal(state.page, 'environment');
  state.openSavedEnvironmentDetail('b');
  assert.equal(state.page, 'environment-detail');
  assert.equal(state.selectedSavedEnvironmentId, 'b');
  assert.equal(state.savedEnvironmentDetailRows().find((x) => x.label === 'Status').value, 'Not active');
  assert.doesNotMatch(JSON.stringify(state.savedEnvironmentDetailRows()), /do-not-render|secret/);
  state.savedEnvironments = [a];
  assert.equal(state.savedEnvironmentDetailRows().length, 0);
  assert.equal(state.handleInnerBack(), true);
  assert.equal(state.page, 'environment');
  assert.equal(state.selectedSavedEnvironmentId, '');
  assert.equal(traceClears, 0);
  assert.equal(state.handleInnerBack(), true);
  assert.equal(state.page, 'list');
  assert.equal(traceClears, 0);
  assert.match(view, /this\.page === 'environment-detail'\) \{\s+this\.EnvironmentDetailBody\(\)/);
  assert.match(view, /Managing a separate live connection is unavailable in this build/);
});
