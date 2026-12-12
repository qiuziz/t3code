import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import vm from 'node:vm';

const source = readFileSync(new URL('../entry/src/main/ets/pages/components/ThreadViewComponents.ets', import.meta.url), 'utf8');
const userBubble = source.split('export struct UserMessageBubble {')[1].split('export struct DisclosureChevron')[0];
const body = userBubble.match(/Text\(this\.messageText\(\)\)\s+\.fontSize\(16\)[\s\S]*?(?=;)/)?.[0];

function widthBudget(value) {
  const helper = userBubble.match(/  private messageBodyMaxWidth\(\): Length \{[\s\S]*?\n  \}/)?.[0];
  assert.ok(helper, 'bubble must calculate a padded inner width');
  const declarations = source.match(/^const USER_BUBBLE_(?:WIDTH_FRACTION|HORIZONTAL_PADDING): number = .+;$/gm);
  assert.equal(declarations?.length, 2);
  return vm.runInNewContext(stripTypeScriptTypes(`
    ${declarations.join('\n')}
    class Bubble { ${helper} }
    new Bubble().messageBodyMaxWidth.call({ rowWidth: input });
  `), { input: value });
}

test('narrow mixed CJK and ASCII text uses the measured padded width, not full row width', () => {
  const mixed = '这个页面连接新的工作环境时可以选 Custom 模型。\n然后检查 Token 输入成功后是否还能继续聊天。\n如果失败，请返回设置重新选择。';
  assert.equal(mixed.split('\n').length, 3);
  assert.match(body, /\.constraintSize\(\{ maxWidth: this\.messageBodyMaxWidth\(\) \}\)/);
  assert.doesNotMatch(body, /\.width\('100%'\)|\.maxLines|TextOverflow/);
  assert.match(userBubble, /\.onAreaChange\([\s\S]*?this\.rowWidth = width/);
  for (const width of [240, 296, 352, 475]) {
    const textWidth = widthBudget(width);
    assert.equal(textWidth + 28, width * 0.85);
    assert.ok(textWidth < width * 0.85);
  }
});

test('a long unbroken ASCII token is passed unchanged to native emergency wrapping', () => {
  const token = 'Token_' + 'Ab92'.repeat(120);
  assert.ok(token.length * 8 > widthBudget(296));
  assert.match(body, /^Text\(this\.messageText\(\)\)/);
  assert.match(body, /\.wordBreak\(WordBreak\.BREAK_WORD\)/);
  assert.doesNotMatch(body, /\.maxLines|TextOverflow/);
  assert.equal(widthBudget(0), '100%');
});
