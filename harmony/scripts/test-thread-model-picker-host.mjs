import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';

const threadView = readFileSync(new URL('../entry/src/main/ets/pages/ThreadView.ets', import.meta.url), 'utf-8');
const build = threadView.slice(threadView.indexOf('  build() {'));
const windowRootBinding = /^    \.bindSheet\(\$\$this\.(\w+),/gm;
const contentColumnBinding = /^      \.bindSheet\(\$\$this\.(\w+),/gm;

test('the existing-thread model sheet survives the inactive Agents sheet on rerender', () => {
  // ArkUI bindSheet looks up and closes by host target ID, not by bound boolean name.
  // Simulate that host-level contract against the concrete ThreadView bindings.
  const bindings = [
    ...Array.from(build.matchAll(windowRootBinding), match => ({ host: 'root', state: match[1], at: match.index })),
    ...Array.from(build.matchAll(contentColumnBinding), match => ({ host: 'content', state: match[1], at: match.index })),
  ].sort((a, b) => a.at - b.at);
  assert.deepEqual(bindings.filter(x => x.state === 'showModelPicker').map(x => x.host), ['root']);
  assert.equal(bindings.filter(x => x.state === 'showAgentsSheet').length, 1);
  const nativeSheets = new Map();
  const render = (visible) => {
    for (const binding of bindings) {
      if (binding.state === visible) nativeSheets.set(binding.host, binding.state);
      else nativeSheets.delete(binding.host);
    }
    return [...nativeSheets.values()];
  };
  assert.deepEqual(render('showModelPicker'), ['showModelPicker']);
  assert.deepEqual(render('showModelPicker'), ['showModelPicker']);
  assert.deepEqual(render(null), []);
  assert.deepEqual(render('showAgentsSheet'), ['showAgentsSheet']);
});

test('compact and expanded composer controls both target the existing-thread model sheet', () => {
  const modelOpeners = [...threadView.matchAll(/compactMode: (true|false),\s*onPress: \(\): void => \{\s*this\.showModelPicker = true;/g)];
  assert.deepEqual(modelOpeners.map(match => match[1]).sort(), ['false', 'true']);
  assert.match(threadView, /if \(this\.showModelPicker\) \{\s*this\.showModelPicker = false;\s*return true;/);
});
