import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';

// Execute the shipping parser, rather than maintaining a JavaScript copy.
const ts = loadArkTsTypeScript();
const source = readFileSync(new URL('../../entry/src/main/ets/services/ChatMarkdown.ets', import.meta.url), 'utf8');
const compiled = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2021 },
  reportDiagnostics: true
});
assert.equal(compiled.diagnostics?.filter((item) => item.category === ts.DiagnosticCategory.Error).length, 0);
const { ChatMarkdown } = await import(`data:text/javascript;base64,${Buffer.from(compiled.outputText).toString('base64')}`);
const plain = (inlines) => inlines.map((span) => span.text).join('');

test('absolute-value bars inside table formulas do not become extra columns', () => {
  const table = ChatMarkdown.parse('| 公式 | 说明 |\n| --- | --- |\n| $\\left|x\\right|$ | 绝对值 |\n| \\(P(A|B)\\) | 条件概率 |')[0];
  assert.equal(table.kind, 'table');
  assert.deepEqual(table.rows.map((row) => row.cells.length), [2, 2, 2]);
  assert.equal(table.rows[1].cells[0].inlines[0].kind, 'math');
  assert.equal(table.rows[1].cells[0].inlines[0].text, String.raw`\left|x\right|`);
  assert.equal(table.rows[2].cells[0].inlines[0].text, 'P(A|B)');
});

test('paragraph, heading, setext, divider and stable append-only block IDs', () => {
  const input = '# 标题\r\n\r\n第一段\r\n换行\r\n\r\n副标题\r\n---\r\n\r\n***';
  const blocks = ChatMarkdown.parse(input);
  assert.deepEqual(blocks.map((block) => block.kind), ['heading', 'paragraph', 'heading', 'divider']);
  assert.equal(blocks[0].level, 1);
  assert.equal(blocks[1].text, '第一段\n换行');
  assert.equal(blocks[2].level, 2);
  assert.deepEqual(ChatMarkdown.parse(input + '\n\n追加').slice(0, 4).map((block) => block.id),
    blocks.map((block) => block.id));
});

test('fenced code protects formulas, citations, tables and HTML', () => {
  const code = '$x$ [citation:2]\n|a|b|\n<script>alert(1)</script>\n```';
  const blocks = ChatMarkdown.parse('````typescript\n' + code + '\n````\n\n尾段');
  assert.equal(blocks[0].kind, 'code');
  assert.equal(blocks[0].language, 'typescript');
  assert.equal(blocks[0].text, code);
  assert.deepEqual(blocks[0].inlines, []);
  assert.equal(blocks[1].text, '尾段');
});

test('unfinished streamed fenced code retains all received content', () => {
  const input = '~~~python\nprint("公式 $x$")\n# 尚未完成';
  const block = ChatMarkdown.parse(input)[0];
  assert.equal(block.kind, 'code');
  assert.equal(block.text, 'print("公式 $x$")\n# 尚未完成');
});

test('display formulas preserve TeX commands, matrices and trailing prose', () => {
  const blocks = ChatMarkdown.parse('$$\n\\int_0^1 x^2\\,dx=\\frac13\n$$ 后面的解释\n\n\\[\\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}\\]');
  assert.deepEqual(blocks.map((block) => block.kind), ['math', 'paragraph', 'math']);
  assert.equal(blocks[0].text, '\\int_0^1 x^2\\,dx=\\frac13');
  assert.equal(blocks[0].display, true);
  assert.equal(blocks[1].text, '后面的解释');
  assert.equal(blocks[2].text, '\\begin{pmatrix}1&2\\\\3&4\\end{pmatrix}');
});

test('inline math flows among prose, strong spans and links', () => {
  const spans = ChatMarkdown.inline('均值 $\\mu$，**方差 \\(\\sigma^2\\)**，看[定义](https://example.test/math)。');
  assert.deepEqual(spans.filter((span) => span.kind === 'math').map((span) => span.text), ['\\mu', '\\sigma^2']);
  assert.equal(spans.find((span) => span.text === '\\sigma^2').bold, true);
  assert.equal(spans.find((span) => span.kind === 'link').href, 'https://example.test/math');
  assert.equal(plain(spans), '均值 \\mu，方差 \\sigma^2，看定义。');
});

test('currency and escaped dollars stay ordinary text', () => {
  const input = '价格 $5 和 $10，转义 \\$20，实际数学 $5$。';
  const spans = ChatMarkdown.inline(input);
  assert.deepEqual(spans.filter((span) => span.kind === 'math').map((span) => span.text), ['5']);
  assert.equal(plain(spans), '价格 $5 和 $10，转义 $20，实际数学 5。');
});

test('incomplete formula, emphasis, citation and link remain visible during streaming', () => {
  for (const input of ['未完 $\\frac{1}', '未完 \\(x+', '未完 **bold', '未完 [citation:', '未完 [网页](https://example.test']) {
    assert.equal(plain(ChatMarkdown.inline(input)), input);
  }
  assert.equal(plain(ChatMarkdown.parse('$$\n\\frac{1}{')[0].inlines), '$$\n\\frac{1}{');
});

test('code spans use exact matching backtick runs and protect markers', () => {
  const spans = ChatMarkdown.inline('`` a ` $x$ [citation:2] `` 和 `**literal**`');
  assert.deepEqual(spans.filter((span) => span.kind === 'code').map((span) => span.text),
    ['a ` $x$ [citation:2]', '**literal**']);
  assert.equal(spans.some((span) => span.kind === 'math' || span.kind === 'citation'), false);
});

test('nested emphasis and strike-through preserve style combinations', () => {
  const spans = ChatMarkdown.inline('**粗体 *斜体* 正常**，***同时***，~~删除~~，snake_case_name');
  assert.equal(spans.find((span) => span.text === '斜体').bold, true);
  assert.equal(spans.find((span) => span.text === '斜体').italic, true);
  assert.equal(spans.find((span) => span.text === '同时').bold, true);
  assert.equal(spans.find((span) => span.text === '同时').italic, true);
  assert.equal(spans.find((span) => span.text === '删除').strikethrough, true);
  assert.ok(plain(spans).endsWith('snake_case_name'));
  const adjacent = ChatMarkdown.inline('**加粗 *到结尾***');
  assert.equal(plain(adjacent), '加粗 到结尾');
  assert.equal(adjacent.find((span) => span.text === '到结尾').bold, true);
  assert.equal(adjacent.find((span) => span.text === '到结尾').italic, true);
});

test('citation and reference namespaces stay separate and numeric brackets remain candidates', () => {
  const spans = ChatMarkdown.inline('甲[citation:12]乙[reference:0]丙[12]与[1](https://example.test)。');
  assert.deepEqual(spans.filter((span) => span.kind === 'citation').map((span) =>
    [span.citationKind, span.citationId, span.text]), [
      ['citation', '12', '[citation:12]'], ['reference', '0', '[reference:0]'], ['numeric', '12', '[12]']
    ]);
  assert.equal(spans.find((span) => span.kind === 'link').text, '1');
});

test('escaped unresolved references remain literal even before another TeX display delimiter', () => {
  const spans = ChatMarkdown.inline('未解析 \\[reference:0] 和 \\[citation:1] 与 \\[1]，后面 \\[x^2\\]');
  assert.equal(spans.some((span) => span.kind === 'citation'), false);
  assert.equal(spans.filter((span) => span.kind === 'math').length, 1);
  assert.equal(plain(spans), '未解析 [reference:0] 和 [citation:1] 与 [1]，后面 x^2');
});

test('ordered, nested and task lists preserve numbers, depth and check state', () => {
  const blocks = ChatMarkdown.parse('3. 第三项\n4. 第四项\n  - 嵌套\n    - [x] 完成\n- [ ] 待办');
  assert.deepEqual(blocks.map((block) => block.kind), Array(5).fill('listItem'));
  assert.deepEqual(blocks.map((block) => block.order), [3, 4, 0, 0, 0]);
  assert.deepEqual(blocks.map((block) => block.depth), [0, 0, 1, 2, 0]);
  assert.deepEqual(blocks.map((block) => block.checked), ['none', 'none', 'none', 'on', 'off']);
});

test('list continuation and quotes preserve their content and inline formulas', () => {
  const blocks = ChatMarkdown.parse('- 一行\n  延续 $x$\n\n> 引用 **文字**\n> 以及 \\(y\\)');
  assert.equal(blocks[0].kind, 'listItem');
  assert.equal(blocks[0].text, '一行\n延续 $x$');
  assert.equal(blocks[1].kind, 'quote');
  assert.equal(blocks[1].depth, 1);
  assert.equal(blocks[1].inlines.find((span) => span.kind === 'math').text, 'y');
});

test('tables honor alignment, escaped pipes, code pipes and formula contents', () => {
  const blocks = ChatMarkdown.parse('| 项目 | 结果 |\n| :--- | ---: |\n| A\\|B | `$x|y$` |\n| 公式 | $x^2$ |');
  assert.equal(blocks[0].kind, 'table');
  assert.deepEqual(blocks[0].alignments, ['left', 'right']);
  assert.equal(blocks[0].rows[0].header, true);
  assert.equal(plain(blocks[0].rows[1].cells[0].inlines), 'A|B');
  assert.equal(blocks[0].rows[1].cells[1].inlines[0].kind, 'code');
  assert.equal(blocks[0].rows[2].cells[1].inlines[0].kind, 'math');
});

test('tables retain extra cell content and fill missing cells', () => {
  const block = ChatMarkdown.parse('| A | B |\n| --- | --- |\n| one |\n| two | three | four |')[0];
  assert.deepEqual(block.rows.map((row) => row.cells.length), [3, 3, 3]);
  assert.equal(block.rows[2].cells[2].text, 'four');
});

test('HTTP links permit balanced parentheses and labels with emphasis', () => {
  const spans = ChatMarkdown.inline('[**定义**](https://example.test/a_(b) "一个标题") 和 <https://example.test/>');
  const links = spans.filter((span) => span.kind === 'link');
  assert.equal(links[0].href, 'https://example.test/a_(b)');
  assert.equal(links[0].bold, true);
  assert.equal(links[1].href, 'https://example.test/');
});

test('unsafe links and raw HTML remain inert native text', () => {
  const input = '[运行](javascript:alert(1)) <script>alert(2)</script> <img src=x onerror=alert(3)>';
  const spans = ChatMarkdown.inline(input);
  assert.equal(spans.some((span) => span.kind === 'link'), false);
  assert.equal(plain(spans), input);
});

test('remote Markdown images are links rather than automatic tracking downloads', () => {
  const spans = ChatMarkdown.inline('![图示](https://example.test/image.png)');
  assert.equal(spans[0].kind, 'link');
  assert.equal(spans[0].text, '图片：图示');
  assert.equal(spans[0].href, 'https://example.test/image.png');
});

test('entities and escaped punctuation render legibly without interpreting HTML', () => {
  assert.equal(plain(ChatMarkdown.inline('&lt;b&gt; &amp; \\*原文\\* \\|')), '<b> & *原文* |');
});

test('indented code preserves whitespace and treats citations as literal content', () => {
  const block = ChatMarkdown.parse('    [citation:3]\n      $x$')[0];
  assert.equal(block.kind, 'code');
  assert.equal(block.text, '[citation:3]\n  $x$');
});
