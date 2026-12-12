import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import vm from 'node:vm';
import { test } from 'node:test';
const root = new URL('../entry/src/main/', import.meta.url);
const load = path => readFileSync(new URL(path, root), 'utf8');
const parser = load('ets/model/LauncherShortcut.ets');
const contract = await import('data:text/javascript;base64,' + Buffer.from(stripTypeScriptTypes(parser)).toString('base64'));
const manifest = JSON.parse(load('module.json5'));
const config = JSON.parse(load('resources/base/profile/shortcuts_config.json'));
const strings = JSON.parse(load('resources/base/element/string.json'));
test('Huawei static shortcut config targets only installed UIAbility and one draft-only parameter', () => {
  const entry = manifest.module.abilities.find(a => a.name === 'EntryAbility');
  assert.ok(entry.metadata.some(m => m.name === 'ohos.ability.shortcuts' && m.resource === '$profile:shortcuts_config'));
  const [shortcut] = config.shortcuts;
  assert.equal(config.shortcuts.length, 1);
  assert.equal(shortcut.wants.length, 1);
  assert.ok(strings.string.some(r => '$string:' + r.name === shortcut.label));
  const want = shortcut.wants[0];
  assert.equal(want.bundleName, 'com.qiuz.t3code.mobile');
  assert.deepEqual([want.moduleName, want.abilityName], ['entry', 'EntryAbility']);
  assert.deepEqual(want.parameters, { [contract.NEW_TASK_SHORTCUT_PARAM]: contract.NEW_TASK_SHORTCUT_VALUE });
  assert.equal(contract.isNewTaskShortcut('', want.parameters), true);
});
test('literal Want cannot override environment, branch, model or send, and pending is bounded', () => {
  const fields = config.shortcuts[0].wants[0].parameters;
  for (const key of ['environmentId', 'threadId', 'branch', 'model', 'send', 'prompt']) {
    assert.equal(contract.isNewTaskShortcut('', {...fields, [key]: 'unexpected'}), false);
  }
  assert.equal(contract.isNewTaskShortcut('t3code://pair?x=y', fields), false);
  assert.equal(contract.isNewTaskShortcut('', {...fields, 'ohos.aafwk.param.callerBundleName': 'launcher'}), true);
  assert.equal(contract.isNewTaskShortcut('', {'t3.launcherAction': 'unknown'}), false);
  assert.equal(contract.isNewTaskShortcut('', undefined), false);
  assert.equal(contract.isNewTaskShortcut('', null), false);
  for (const value of [0, 100, Infinity, 30101]) assert.equal(contract.newTaskShortcutPending(value, 100), false);
  assert.equal(contract.newTaskShortcutPending(30100, 100), true);
});
test('cold/warm hooks use the same bounded queue and the live entry opens only the existing chooser once', () => {
  const ability = load('ets/entryability/EntryAbility.ets');
  assert.match(ability, /onCreate\(want: Want[\s\S]+routePairingWant\(want\)/);
  assert.match(ability, /onNewWant\(want: Want[\s\S]+routePairingWant\(want\)/);
  const index = load('ets/pages/Index.ets');
  const method = index.match(/  private consumeNewTaskLauncherShortcut\(\): void \{[\s\S]*?\n  \}/)[0];
  assert.match(index, /this\.phase = 'connected';[\s\S]*?this\.consumeNewTaskLauncherShortcut\(\)/);
  assert.doesNotMatch(method, /await |submit|launchThread|createThread|onSend|openDraftForProject|setActiveEnvironment|request\(/);
  const ctor = vm.runInNewContext(stripTypeScriptTypes('class Index {\n' + method + '\n}\nIndex;'), {
    QA_SCOPED_THREAD_PREVIEW_PAGE: 'qa-scoped-thread-preview', newTaskShortcutPending: contract.newTaskShortcutPending,
    Date: { now: () => 1000 },
  });
  const pending = state => Object.assign(new ctor(), {
    pendingNewTaskShortcutDeadline: 2000, appForeground: true, phase: 'connected',
    threadStore: {}, activeEnv: {}, workspacePage: 'issues', ...state,
  });
  const live = pending();
  live.consumeNewTaskLauncherShortcut();
  assert.equal(live.projectPickerVisible, true);
  assert.equal(live.workspacePage, '');
  live.projectPickerVisible = false;
  live.consumeNewTaskLauncherShortcut();
  assert.equal(live.projectPickerVisible, false);
  const cold = pending({ phase: 'connecting' });
  cold.consumeNewTaskLauncherShortcut();
  assert.equal(cold.pendingNewTaskShortcutDeadline, 2000);
  cold.phase = 'connected';
  cold.consumeNewTaskLauncherShortcut();
  assert.equal(cold.projectPickerVisible, true);
  for (const conflict of [{ draftVisible: true }, { activeEnv: null }, { showConnectView: true }, { pendingNotificationRoute: 'x' }]) {
    const unsafe = pending(conflict);
    unsafe.consumeNewTaskLauncherShortcut();
    assert.notEqual(unsafe.projectPickerVisible, true);
  }
});

