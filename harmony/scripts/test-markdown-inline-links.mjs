import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { stripTypeScriptTypes } from 'node:module';
import { test } from 'node:test';

const dir = new URL('../entry/src/main/ets/pages/components/', import.meta.url);
const load = (name) => import('data:text/javascript;base64,' +
  Buffer.from(stripTypeScriptTypes(readFileSync(new URL(name, dir), 'utf8'))).toString('base64'));
const { parseInlineSpans, parseMarkdownBlocks } = await load('MarkdownParser.ets');
const { buildUserInlineContent } = await load('MessageQuotes.ets');

const noRawLink = (spans) => assert.ok(spans.every((span) => !span.text.includes('](')), JSON.stringify(spans));

test('a link inside bold renders as a bold link, as md4c nests it (EnrichedMarkdownText.tsx:203-209)', () => {
  const url = 'https://github.com/o/r/releases/tag/v0.1.15-5';
  const spans = parseInlineSpans('**T3 已完成发布，最新版本 [v0.1.15-5](' + url + ')，GitHub CI 全绿。**');
  noRawLink(spans);
  const link = spans.find((span) => span.linkTarget === url);
  assert.ok(link);
  assert.equal(link.text, 'v0.1.15-5');
  assert.equal(link.isExternalLink, true);
  assert.equal(link.isBold, true);
  assert.ok(spans.every((span) => span.isBold));
});

test('code and links nest in bold and strikethrough; plain links still parse', () => {
  const bold = parseInlineSpans('**提交 ' + '\u0060' + 'd59b3a85' + '\u0060' + ' 已推送**');
  assert.deepEqual(bold.map((s) => [s.text, s.isCode, s.isBold]), [['提交 ', false, true], ['d59b3a85', true, true], [' 已推送', false, true]]);
  const strike = parseInlineSpans('~~old [x](https://a.example/x)~~');
  noRawLink(strike);
  assert.ok(strike.every((s) => s.isStrike === true));
  const plain = parseInlineSpans('桌面版 [v0.1.15-5](https://github.com/o/r/releases/tag/v0.1.15-5) 已发布');
  noRawLink(plain);
  assert.equal(plain.filter((s) => s.isExternalLink).length, 1);
});

test('links in table cells and list items parse', () => {
  const blocks = parseMarkdownBlocks('| 检查 | 结果 |\n|---|---|\n| [GitHub CI](https://github.com/o/r/actions/runs/1) | ok |\n\n- 已包含在 [v0.1.15-5](https://github.com/o/r/releases/tag/v0.1.15-5)');
  const table = blocks.find((b) => b.kind === 'table');
  noRawLink(parseInlineSpans(table.rows[0][0]));
  const list = blocks.find((b) => b.kind === 'list');
  noRawLink(parseInlineSpans(list.items[0]));
});

test('an image context reference in a user message is a chip, as iOS rewrites it (ThreadFeed.tsx:3007-3014)', () => {
  const content = buildUserInlineContent('看这个 ![image.png](t3-context://v1/image/img_1)', [], false);
  assert.equal(content.hasChips, true);
  const chip = content.pieces.find((p) => p.kind === 'chip');
  assert.equal(chip.text, 'image.png');
  assert.equal(chip.chipKind, 'image');
  assert.ok(content.pieces.every((p) => !p.text.includes('t3-context://')));
});
