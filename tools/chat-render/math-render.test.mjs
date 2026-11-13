import assert from 'node:assert/strict';
import { before, after, test } from 'node:test';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { mkdir } from 'node:fs/promises';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
let browser;
let page;
const externalRequests = [];

before(async () => {
  browser = await chromium.launch({ headless: true, executablePath: process.env.CHAT_RENDER_BROWSER_PATH });
  page = await browser.newPage({ viewport: { width: 440, height: 1000 }, deviceScaleFactor: 2 });
  page.on('request', (request) => {
    if (/^https?:/.test(request.url())) externalRequests.push(request.url());
  });
  await page.route(/^https?:/, (route) => route.abort());
  await page.goto(new URL('../../entry/src/main/resources/rawfile/math/index.html', import.meta.url).href);
  await page.waitForFunction(() => typeof window.renderMath === 'function' && window.MathJax?.startup?.promise);
});
after(async () => browser?.close());

const examples = [
  ['分数与根式', String.raw`x=\frac{-b\pm\sqrt{b^2-4ac}}{2a}`],
  ['积分与概率', String.raw`\Phi(x)=\frac{1}{\sqrt{2\pi}}\int_{-\infty}^{x} e^{-t^2/2}\,dt`],
  ['矩阵', String.raw`A=\begin{pmatrix}1&2\\3&4\end{pmatrix},\quad \det A=-2`],
  ['分段函数', String.raw`f(x)=\begin{cases}x^2,&x\ge0\\-x,&x<0\end{cases}`],
  ['多行推导', String.raw`\begin{aligned}(a+b)^2&=(a+b)(a+b)\\&=a^2+2ab+b^2\end{aligned}`],
  ['行内公式', String.raw`e^{i\pi}+1=0`]
];

for (const [name, latex] of examples) {
  test(`local SVG typesetting: ${name}`, async () => {
    const result = await page.evaluate(async ({ name, latex }) => {
      return window.renderMath({ id: name, latex, display: name !== '行内公式' });
    }, { name, latex });
    assert.equal(result.error, false);
    assert.ok(result.svg.startsWith('<svg'));
    assert.ok(result.widthEm > 0 && result.heightEm > 0);
    assert.ok(!result.svg.includes('<use'));
    assert.ok(!result.svg.includes('currentColor'));
    assert.ok(!/href=|<script|<foreignObject|<image/i.test(result.svg));
  });
}

test('native formula dimensions retain the TeX font size rather than an assumed x-height', async () => {
  const letter = await page.evaluate(() => window.renderMath({ id: 'font-metric', latex: 'E', display: false }));
  assert.equal(letter.error, false);
  // The bundled TeX italic capital E is 0.764em wide and 0.680em tall.
  assert.ok(Math.abs(letter.widthEm - 0.764) < 0.01);
  assert.ok(Math.abs(letter.heightEm - 0.680) < 0.01);

  const integral = await page.evaluate(() => window.renderMath({
    id: 'normal-fourth-moment',
    latex: String.raw`E(Z^4)=\frac{1}{\sqrt{2\pi}}\int_{-\infty}^{\infty}z^4e^{-z^2/2}\,dz`,
    display: true
  }));
  assert.equal(integral.error, false);
  // At the 16vp body size this reference expression should occupy about 211vp.
  assert.ok(integral.widthEm * 16 > 205 && integral.widthEm * 16 < 215);
  assert.ok(integral.heightEm * 16 > 38 && integral.heightEm * 16 < 40);
});

test('invalid formulas remain errors and cannot fetch extensions or external resources', async () => {
  for (const latex of [String.raw`\frac{`, String.raw`\require{html}\href{https://example.test}{x}`,
    String.raw`\newcommand{\privateMacro}{secret}\privateMacro`]) {
    const result = await page.evaluate((latex) => window.renderMath({ id: 'invalid', latex, display: true }), latex);
    assert.equal(result.error, true);
  }
  assert.deepEqual(externalRequests, []);
});

test('oversized input is rejected before typesetting', async () => {
  const result = await page.evaluate(() => window.renderMath({ id: 'too-long', latex: 'a'.repeat(6001), display: true }));
  assert.equal(result.error, true);
  assert.equal(result.svg, '');
});

test('a one-pixel hidden host still typesets complete formulas', async () => {
  await page.setViewportSize({ width: 1, height: 1 });
  const result = await page.evaluate(() => window.renderMath({
    id: 'hidden-host', latex: String.raw`\int_0^1 x^2\,dx=\frac13`, display: true
  }));
  assert.equal(result.error, false);
  assert.ok(result.widthEm > 1 && result.heightEm > 1);
  await page.setViewportSize({ width: 440, height: 1000 });
});

test('formulas produce a local visual review sheet', async () => {
  const rendered = [];
  for (const [title, latex] of examples) {
    rendered.push({ title, ...await page.evaluate((latex) => window.renderMath({ id: 'review', latex, display: true }), latex) });
  }
  await page.evaluate((rendered) => {
    document.body.style.cssText = 'margin:0;padding:24px;background:#101010;color:#ededed;font:16px system-ui;';
    const heading = document.createElement('h2');
    heading.textContent = '公式排版检查';
    document.body.append(heading);
    for (const item of rendered) {
      const section = document.createElement('section');
      section.style.cssText = 'padding:18px 0;border-top:1px solid #303030;overflow-x:auto';
      const label = document.createElement('p');
      label.textContent = item.title;
      label.style.cssText = 'color:#929292;margin:0 0 18px;font-size:13px';
      section.append(label);
      const node = new DOMParser().parseFromString(item.svg, 'image/svg+xml').documentElement;
      section.append(document.importNode(node, true));
      document.body.append(section);
    }
  }, rendered);
  const output = new URL('../../entry/build/test-artifacts/math-render.png', import.meta.url);
  await mkdir(new URL('./', output), { recursive: true });
  await page.screenshot({ path: fileURLToPath(output), fullPage: true });
  assert.deepEqual(externalRequests, []);
});
