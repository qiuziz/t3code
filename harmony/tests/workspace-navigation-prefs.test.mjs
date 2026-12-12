import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const site = new URL('../entry/src/main/ets/pages/', import.meta.url);
const load = (name) => readFileSync(new URL(name + '.ets', site), 'utf-8');
const prefs = await import('data:text/javascript;base64,' + Buffer.from(
  stripTypeScriptTypes(load('components/WorkspaceNavigationPrefs'))
).toString('base64'));
const tabs = load('components/WorkspaceTabsBar');
const settings = load('SettingsView');
const index = load('Index');

test('current/default tab ordering is unchanged and old malformed prefs fail safely', () => {
  const d = ['threads', 'pulls', 'issues', 'usage', 'workflows'];
  for (const value of ['', 'malformed', '|', 'x'.repeat(130)]) {
    assert.deepEqual(prefs.visibleWorkspaceNavigationTabs(value), d);
  }
  assert.deepEqual(prefs.visibleWorkspaceNavigationTabs('issues,issues,unknown|threads,threads,pulls,settings'),
    ['issues', 'threads', 'usage', 'workflows']);
});

test('moving and hiding preserve order, Settings/Chats access and legacy start tab', () => {
  let saved = prefs.WORKSPACE_NAVIGATION_DEFAULTS;
  saved = prefs.moveWorkspaceNavigationTab(saved, 'usage', -1);
  saved = prefs.moveWorkspaceNavigationTab(saved, 'usage', -1);
  saved = prefs.setWorkspaceNavigationTabVisible(saved, 'usage', false);
  saved = prefs.setWorkspaceNavigationTabVisible(saved, 'threads', false);
  assert.deepEqual(prefs.visibleWorkspaceNavigationTabs(saved), ['threads', 'pulls', 'issues', 'workflows']);
  assert.equal(prefs.resolveWorkspaceStartTab(saved, 'usage'), 'threads');
  assert.equal(prefs.resolveWorkspaceStartTab(saved, 'pulls'), 'pulls');
  saved = prefs.setWorkspaceNavigationTabVisible(saved, 'usage', true);
  assert.deepEqual(prefs.visibleWorkspaceNavigationTabs(saved), ['threads', 'usage', 'pulls', 'issues', 'workflows']);
  assert.equal(prefs.moveWorkspaceNavigationTab(saved, 'threads', -1), saved);
  assert.equal(prefs.moveWorkspaceNavigationTab(saved, 'workflows', 1), saved);
});

test('Settings controls and workspace share one persistent key; Settings stays last', () => {
  assert.match(index, /PersistentStorage\.persistProp\(WORKSPACE_NAVIGATION_PREFS_KEY/);
  assert.match(index, /const defaultTab: string = resolveWorkspaceStartTab/);
  assert.match(settings, /@StorageLink\(WORKSPACE_NAVIGATION_PREFS_KEY\)/);
  assert.match(settings, /moveWorkspaceNavigationTab\(this\.navigationPrefs, tab, -1\)/);
  assert.match(settings, /setWorkspaceNavigationTabVisible\(this\.navigationPrefs, tab, hidden\)/);
  assert.match(tabs, /@StorageProp\(WORKSPACE_NAVIGATION_PREFS_KEY\)/);
  assert.match(tabs, /ForEach\(visibleWorkspaceNavigationTabs\(this\.navigationPrefs\)[\s\S]*this\.Tab\('settings'/);
});


test('legacy preferences preserve order/hidden, and Workflows can be reordered, hidden and chosen as default', () => {
  const legacy = 'issues,threads,pulls,usage|pulls';
  assert.deepEqual(prefs.visibleWorkspaceNavigationTabs(legacy), ['issues', 'threads', 'usage', 'workflows']);
  const moved = prefs.moveWorkspaceNavigationTab(legacy, 'workflows', -1);
  assert.deepEqual(prefs.visibleWorkspaceNavigationTabs(moved), ['issues', 'threads', 'workflows', 'usage']);
  assert.equal(prefs.resolveWorkspaceStartTab(moved, 'workflows'), 'workflows');
  const hidden = prefs.setWorkspaceNavigationTabVisible(moved, 'workflows', false);
  assert.equal(prefs.resolveWorkspaceStartTab(hidden, 'workflows'), 'threads');
  assert.ok(!prefs.visibleWorkspaceNavigationTabs(hidden).includes('workflows'));
  assert.match(index, /defaultTab === 'workflows'/);
  assert.match(settings, /id: 'workflows', label: 'Workflows'/);
  assert.match(settings, /order\.length - 1/);
});
