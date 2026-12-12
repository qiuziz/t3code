import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const src = (p) => readFileSync(new URL('../entry/src/main/ets/' + p, import.meta.url), 'utf8');
const ability = src('entryability/EntryAbility.ets');
const prefs = src('pages/components/AppearancePrefs.ets');
const tabs = src('pages/components/WorkspaceTabsBar.ets');
const index = src('pages/Index.ets');

function contrast(a, b) {
  const luma = (hex) => {
    const rgb = hex.match(/[a-f0-9]{2}/gi).map((x) => Number.parseInt(x, 16) / 255)
      .map((x) => x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4);
    return rgb[0] * 0.2126 + rgb[1] * 0.7152 + rgb[2] * 0.0722;
  };
  const pair = [luma(a), luma(b)].sort((a, b) => b - a);
  return (pair[0] + 0.05) / (pair[1] + 0.05);
}

test('window uses a single themed surface and legible content on both system bars', () => {
  assert.match(ability, /const background: string = IosTheme\.SCREEN_BG;/);
  assert.match(ability, /const foreground: string = IosTheme\.FOREGROUND;/);
  assert.match(ability, /setWindowBackgroundColor\(background\)/);
  assert.match(ability, /statusBarColor: background,[\s\S]+statusBarContentColor: foreground/);
  assert.match(ability, /navigationBarColor: background,[\s\S]+navigationBarContentColor: foreground/);
  assert.doesNotMatch(ability, /setWindowLayoutFullScreen\(|setWindowSystemBarEnable\(/);
});

test('the resolved scheme drives window chrome on startup, theme changes, and resume', () => {
  assert.match(prefs, /AppStorage\.setOrCreate<boolean>\(APPEARANCE_DARK_KEY, dark\);\s*refreshWindowAppearance\?\.\(\)/);
  assert.match(prefs, /function persistColorScheme[\s\S]*?applyAppearanceTokens\(scheme\)/);
  assert.match(ability, /onConfigurationUpdate[\s\S]*?refreshAppearanceAfterSystemChange\(\)/);
  assert.match(ability, /getMainWindowSync\(\);\s*setWindowAppearanceRefresh\(/);
  assert.match(ability, /onForeground\(\): void \{\s*this\.refreshMainWindowAppearance\(\)/);
  assert.match(ability, /onWindowStageDestroy[\s\S]*?this\.appearanceWindow = undefined;\s*setWindowAppearanceRefresh\(\)/);
  assert.match(ability, /this\.chromeUpdate = this\.chromeUpdate\.then[\s\S]*?target !== this\.appearanceWindow/);
});

test('selected tabs keep light tint and get a high-contrast dark tint without adding a control', () => {
  assert.match(index, /WorkspaceTabsBar\(\{\s*selectedPage: this\.workspacePage,\s*dark: this\.appearanceDark,/);
  assert.match(tabs, /LIGHT_SELECTED_COLOR: string = '#A32C91'/);
  assert.match(tabs, /LIGHT_SELECTED_BACKGROUND: string = '#F3E9F3'/);
  assert.equal((tabs.match(/this\.dark \? DARK_SELECTED_COLOR : LIGHT_SELECTED_COLOR/g) ?? []).length, 2);
  assert.match(tabs, /this\.dark \? DARK_SELECTED_BACKGROUND : LIGHT_SELECTED_BACKGROUND/);
  const value = (name) => tabs.match(new RegExp(name + ": string = '(#[0-9A-F]{6})'"))[1];
  assert.ok(contrast(value('DARK_SELECTED_COLOR'), value('DARK_SELECTED_BACKGROUND')) > 4.5);
  assert.doesNotMatch(tabs, /Command Palette|WorkspaceCommandPalette/);
});
