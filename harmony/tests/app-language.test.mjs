import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';

const read = (file) => readFile(new URL('../entry/src/main/ets/' + file, import.meta.url), 'utf8');
const source = stripTypeScriptTypes(await read('model/AppLanguage.ets'));
const { normalizeAppLanguage, resolveAppLanguage, appText, appLanguageChoiceLabel } =
  await import('data:text/javascript;base64,' + Buffer.from(source).toString('base64'));

test('explicit choice takes priority and an invalid preference follows system', () => {
  assert.equal(resolveAppLanguage('en', 'zh-Hans-CN'), 'en');
  assert.equal(resolveAppLanguage('zh-CN', 'en-US'), 'zh-CN');
  assert.equal(normalizeAppLanguage('garbage'), 'system');
  assert.equal(normalizeAppLanguage('zh-CN'), 'zh-CN');
});

test('System maps Simplified Chinese, and unsupported languages fall back to English', () => {
  for (const tag of ['zh', 'zh-CN', 'zh_Hans_SG', 'zh-Hans-TW']) assert.equal(resolveAppLanguage('system', tag), 'zh-CN');
  for (const tag of ['zh-Hant-CN', 'zh-TW', 'zh-HK', 'fr-CA', '', 'en-US']) {
    assert.equal(resolveAppLanguage('system', tag), 'en');
  }
});

test('only static UI labels are translated, with native choice names', () => {
  for (const [from, to] of [['Chats', '会话'], ['Settings', '设置'], ['New chat', '新建会话'],
                            ['No threads yet', '暂无会话'], ['Select a thread', '选择会话']]) {
    assert.equal(appText('zh-CN', from), to);
    assert.equal(appText('en', from), from);
  }
  assert.equal(appText('zh-CN', 'provider output'), 'provider output');
  assert.equal(appLanguageChoiceLabel('system', 'zh-CN'), '跟随系统');
  assert.equal(appLanguageChoiceLabel('zh-CN', 'en'), '简体中文');
  assert.equal(appLanguageChoiceLabel('en', 'zh-CN'), 'English');
});

test('native Settings controls and shell use local app texts; startup never writes a locale preference', async () => {
  const [store, settings, view, index, tabs, list] = await Promise.all([
    'state/AppLanguageStore.ets', 'pages/components/AppLanguageSettings.ets', 'pages/SettingsView.ets',
    'pages/Index.ets', 'pages/components/WorkspaceTabsBar.ets', 'pages/ThreadList.ets',
  ].map(read));
  const load = store.match(/static load[\s\S]+?\n  \}/)[0];
  assert.match(load, /getSync/);
  assert.doesNotMatch(load, /\.put|\.flush/);
  assert.match(store, /await store\.flush\(\);[\s\S]+?AppLanguageStore\.publish\(choice\)/);
  assert.doesNotMatch(store, /setSystemLanguage|setAppPreferredLanguage|server|RpcClient/);
  assert.match(settings, /\.onClick\(\(\): void => \{[\s\S]*?this\.selectLanguage\(choice\)/);
  for (const choice of ['system', 'zh-CN', 'en']) assert.ok(settings.includes("this.Choice('" + choice + "')"));
  assert.match(view, /AppLanguageSettings\(\)/);
  assert.match(index, /AppLanguageStore\.load\(ability\)/);
  assert.match(index, /Text\(appText\(this\.appLocale, 'Select a thread'\)\)/);
  assert.match(tabs, /accessibilityText\(appText\(this\.appLocale, label\)\)/);
  assert.match(list, /placeholder: appText\(this\.appLocale, 'Search threads'\)/);
});
