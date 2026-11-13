import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';
import vm from 'node:vm';

const ts = loadArkTsTypeScript();

function compile(name) {
  const source = readFileSync(new URL(`../../entry/src/main/ets/services/${name}.ets`, import.meta.url), 'utf8');
  const result = ts.transpileModule(source, {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }, reportDiagnostics: true
  });
  assert.equal(result.diagnostics?.filter(item => item.category === ts.DiagnosticCategory.Error).length, 0);
  return result.outputText;
}
const parser = compile('ChatMarkdown');
const preparation = compile('ChatMathPreparation');

function asset(latex, fontSize = 16) {
  return { uri: `file:///cache/${fontSize}-${latex}.svg`, width: 20, height: 12, error: false };
}

// The parser and preparation service are the shipping sources. Only rendering
// and time cross the harness boundary; no copy of their collection policy exists here.
function harness(behavior) {
  let now = 1000;
  let serial = 0;
  const timers = new Map();
  const calls = [];
  const cache = new Map();
  const key = (latex, display, fontSize) => JSON.stringify([latex, display, fontSize]);
  class ClockDate extends Date { static now() { return now; } }
  const service = {
    getCached(latex, display, fontSize) { return cache.get(key(latex, display, fontSize)); },
    renderBefore(latex, display, fontSize, deadline) {
      calls.push({ latex, display, fontSize, deadline });
      if (behavior) return behavior(latex, display, fontSize, deadline);
      const result = asset(latex, fontSize);
      cache.set(key(latex, display, fontSize), result);
      return Promise.resolve(result);
    }
  };
  const context = vm.createContext({
    Date: ClockDate,
    setTimeout(callback, delay) {
      const id = ++serial;
      timers.set(id, { callback, due: now + delay });
      return id;
    },
    clearTimeout(id) { timers.delete(id); }
  });
  function load(code, dependencies) {
    const module = { exports: {} };
    context.module = module;
    context.exports = module.exports;
    context.require = name => {
      assert.ok(name in dependencies, `unexpected dependency ${name}`);
      return dependencies[name];
    };
    vm.runInContext(`(function () {\n${code}\n})();`, context);
    return module.exports;
  }
  const { ChatMarkdown } = load(parser, {});
  const { ChatMathPreparation: preparationService } = load(preparation, {
    './ChatMarkdown': { ChatMarkdown }, './MathRenderService': { MathRenderService: service }
  });
  return {
    preparation: preparationService, ChatMarkdown, calls, timers,
    seed(latex, display, fontSize, result = asset(latex, fontSize)) {
      cache.set(key(latex, display, fontSize), result);
      return result;
    },
    advance(milliseconds) {
      now += milliseconds;
      for (const [id, timer] of [...timers]) {
        if (timer.due <= now) {
          timers.delete(id);
          timer.callback();
        }
      }
    }
  };
}

async function flush() {
  for (let index = 0; index < 12; index += 1) await Promise.resolve();
}

const message = (id, content, reasoning = '', role = 'assistant') => ({
  id, role, content, reasoning, sources: [], searchQueries: [], attachments: [], status: 'complete'
});

test('collection includes display, formatted inline and table math, excluding code and incomplete streamed delimiters', () => {
  const h = harness();
  const text = '$$x^2$$\n\n**均值 $x$** 和 $x$\n\n| A | B |\n| --- | --- |\n| $y$ | `z=$ignored$` |\n\n' +
    '```tex\n$alsoIgnored$\n```\n\n未闭合 \\(\\frac{1}{';
  const blocks = h.ChatMarkdown.parse(text);
  const formulas = h.preparation.collect(blocks, 16);
  assert.deepEqual(Array.from(formulas, item => [item.latex, item.display, item.fontSize]), [
    ['x^2', true, 16], ['x', false, 16], ['y', false, 16]
  ]);
  assert.ok(blocks.at(-1).inlines.map(item => item.text).join('').includes('\\(\\frac{1}{'));
  assert.equal(h.calls.length, 0);
});

test('ready cache can seed native layout synchronously and needs no render or timeout', async () => {
  const h = harness();
  const result = h.seed('x', false, 16);
  const work = h.preparation.collect(h.ChatMarkdown.parse('$x$'), 16);
  const ready = h.preparation.cached(work);
  assert.equal(ready.get(work[0].key), result);
  assert.equal((await h.preparation.prepare(work)).get(work[0].key), result);
  assert.equal(h.calls.length, 0);
  assert.equal(h.timers.size, 0);
  assert.equal(h.preparation.cached(h.preparation.collect(h.ChatMarkdown.parse('$x$'), 14)).size, 0);
});

test('batch timeout returns partial successes, starts only one unresolved formula and freezes its returned snapshot', async () => {
  let finish;
  const h = harness(latex => latex === 'first' ? Promise.resolve(asset(latex)) :
    new Promise(resolve => { finish = resolve; }));
  const work = h.preparation.collect(h.ChatMarkdown.parse('$cached$ $first$ $hung$ $neverQueued$'), 16);
  h.seed('cached', false, 16);
  const pending = h.preparation.prepare(work, 100);
  await flush();
  assert.deepEqual(h.calls.map(item => item.latex), ['first', 'hung']);
  assert.ok(h.calls.every(item => item.deadline === 1100));
  h.advance(100);
  const result = await pending;
  assert.equal(result.size, 2);
  finish(asset('hung'));
  await flush();
  assert.equal(result.size, 2, 'late results cannot trigger a second partial UI update');
  assert.deepEqual(h.calls.map(item => item.latex), ['first', 'hung']);
  assert.equal(h.timers.size, 0);
});

test('invalid and rejected formulas do not stop other formulas from preparing', async () => {
  const h = harness(latex => latex === 'broken' ? Promise.reject(new Error('unavailable')) :
    Promise.resolve(latex === 'invalid' ? { uri: '', width: 0, height: 0, error: true } : asset(latex)));
  const work = h.preparation.collect(h.ChatMarkdown.parse('$broken$ $invalid$ $good$'), 16);
  const ready = await h.preparation.prepare(work, 100);
  assert.equal(ready.size, 1);
  assert.equal(ready.get(work[2].key).uri, asset('good').uri);
  assert.equal(h.timers.size, 0);
});

test('history warms the recent conversation tail, answer bodies before collapsed reasoning at their actual sizes', async () => {
  const h = harness();
  await h.preparation.prepareHistory([
    message('old', '$old$'),
    message('q1', '$user$ should stay native plain text', '', 'user'),
    message('a1', '$previous$', '- $thought1$'),
    message('q2', '继续', '', 'user'),
    message('a2', '$head$\n\n| 公式 |\n| --- |\n| $tail$ |', '$thought2$')
  ]);
  assert.deepEqual(h.calls.map(item => [item.latex, item.fontSize]), [
    ['tail', 16], ['head', 16], ['previous', 16], ['thought2', 14], ['thought1', 14]
  ]);
  assert.equal(h.timers.size, 0);
});

test('large histories cap work at 64 formulas with the newest answer tail first', async () => {
  const h = harness();
  const tail = Array.from({ length: 100 }, (_, index) => `$v${index}$`).join(' ');
  await h.preparation.prepareHistory([
    ...Array.from({ length: 100 }, (_, index) => message(`old${index}`, `$old${index}$`)),
    message('latest', tail)
  ]);
  assert.equal(h.calls.length, 64);
  assert.equal(h.calls[0].latex, 'v99');
  assert.equal(h.calls.at(-1).latex, 'v36');
});

test('zero preparation budget returns cache immediately, and malformed budgets cannot create unbounded waiting', async () => {
  const h = harness(() => new Promise(() => {}));
  const work = h.preparation.collect(h.ChatMarkdown.parse('$x$'), 16);
  assert.equal((await h.preparation.prepare(work, 0)).size, 0);
  assert.equal(h.calls.length, 0);
  const pending = h.preparation.prepare(work, Infinity);
  await flush();
  h.advance(1800);
  assert.equal((await pending).size, 0);
  assert.equal(h.timers.size, 0);
});
