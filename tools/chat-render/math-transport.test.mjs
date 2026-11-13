import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';
import vm from 'node:vm';

const ts = loadArkTsTypeScript();
const source = readFileSync(new URL('../../entry/src/main/ets/services/MathRenderService.ets', import.meta.url), 'utf8');
const compiled = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
  reportDiagnostics: true
});
assert.equal(compiled.diagnostics?.filter((item) => item.category === ts.DiagnosticCategory.Error).length, 0);

// Only platform boundaries are replaced: the class, its queue, lifecycle,
// validation, cache and Promise handling are executed from the shipping source.
function harness(seed = []) {
  let now = 1700000000000;
  let serial = 0;
  let nextFd = 0;
  const timers = new Map();
  const files = new Map(seed);
  const handles = new Map();
  const state = { writes: 0, failWrite: false, closed: 0, removed: [] };
  const fs = {
    OpenMode: { CREATE: 1, READ_WRITE: 2, TRUNC: 4 },
    mkdirSync() {},
    listFileSync(directory) {
      const prefix = directory + '/';
      return [...files.keys()].filter((path) => path.startsWith(prefix)).map((path) => path.slice(prefix.length));
    },
    unlinkSync(path) {
      state.removed.push(path);
      if (!files.delete(path)) throw new Error('ENOENT');
    },
    openSync(path) {
      files.set(path, '');
      const fd = ++nextFd;
      handles.set(fd, path);
      return { fd };
    },
    writeSync(fd, value) {
      if (state.failWrite) throw new Error('ENOSPC');
      const path = handles.get(fd);
      assert.ok(path, 'the actual service writes through an open file handle');
      files.set(path, value);
      state.writes += 1;
      return Buffer.byteLength(value);
    },
    closeSync(file) {
      assert.ok(handles.delete(file.fd));
      state.closed += 1;
    }
  };
  class ClockDate extends Date {
    static now() { return now; }
  }
  const module = { exports: {} };
  vm.runInNewContext(compiled.outputText, {
    module, exports: module.exports,
    require(name) {
      if (name === '@kit.CoreFileKit') return { fileIo: fs };
      if (name === '@kit.ArkWeb') return { webview: {} };
      throw new Error(`Unexpected platform dependency: ${name}`);
    },
    Date: ClockDate,
    setTimeout(callback, delay) {
      const id = ++serial;
      timers.set(id, { callback, due: now + delay });
      return id;
    },
    clearTimeout(id) { timers.delete(id); }
  });
  const { MathRenderService: service, MathRenderBridge: Bridge } = module.exports;
  function host() {
    const owner = service.createOwner();
    const calls = [];
    const controller = {
      runJavaScript(script) {
        const match = /^window\.renderMath\((.*)\); true;$/.exec(script);
        assert.ok(match, 'only the local math command may be dispatched');
        calls.push(JSON.parse(match[1]));
        return Promise.resolve('true');
      }
    };
    return { owner, calls, controller, bridge: new Bridge(owner) };
  }
  function attach(host) { service.attach(host.controller, '/app/cache', host.owner); }
  function reply(host, call, overrides = {}) {
    const packet = {
      id: call.id, svg: '<svg xmlns="http://www.w3.org/2000/svg"><path d="M0 0L1 1"/></svg>',
      widthEm: 2.5, heightEm: 1.25, error: false, ...overrides
    };
    host.bridge.receive(JSON.stringify(packet));
  }
  function advance(milliseconds) {
    now += milliseconds;
    for (const [id, timer] of [...timers]) {
      if (timer.due <= now) {
        timers.delete(id);
        timer.callback();
      }
    }
  }
  return { service, host, attach, reply, timers, files, handles, state, advance };
}

async function flush() {
  // Drain async waitReady(), queue continuations and cleanup handlers.
  for (let index = 0; index < 12; index += 1) await Promise.resolve();
}

test('A → B → detach B restores A and a detached bridge cannot complete A requests', { timeout: 2000 }, async () => {
  const h = harness();
  const a = h.host();
  const b = h.host();
  h.attach(a);
  const first = h.service.render('a', false, 16);
  await flush();
  assert.equal(a.calls.length, 1);
  h.reply(a, a.calls[0]);
  assert.equal((await first).error, false);

  h.attach(b);
  const covered = h.service.render('b', true, 16);
  await flush();
  assert.equal(b.calls.length, 1);
  h.service.detach(b.owner);
  assert.equal((await covered).error, true);
  const writes = h.state.writes;
  h.reply(b, b.calls[0]);
  assert.equal(h.state.writes, writes);

  const restored = h.service.render('c', false, 20);
  await flush();
  assert.equal(a.calls.length, 2);
  assert.equal(b.calls.length, 1);
  h.reply(b, a.calls[1]);
  await flush();
  assert.equal(h.state.writes, writes, 'even a current request ID cannot be completed by the stale owner');
  assert.equal(h.timers.size, 1);
  h.reply(a, a.calls[1]);
  const result = await restored;
  assert.equal(result.error, false);
  assert.equal(result.width, 50);
  assert.equal(result.height, 25);
  h.service.detach(a.owner);
});

test('identical math shares its Promise and queued work gets its timeout only after dispatch', { timeout: 2000 }, async () => {
  const h = harness();
  const a = h.host();
  h.attach(a);
  const x = h.service.render('x', false, 16);
  const duplicate = h.service.render('x', false, 16);
  const y = h.service.render('y', true, 16);
  assert.equal(x, duplicate);
  await flush();
  assert.equal(a.calls.length, 1);
  assert.equal(a.calls[0].latex, 'x');
  assert.equal(h.timers.size, 1, 'only dispatched work has a request timer');
  h.advance(14999);
  await flush();
  assert.equal(a.calls.length, 1);
  h.reply(a, a.calls[0]);
  const xResult = await x;
  await flush();
  assert.equal(a.calls.length, 2);
  assert.equal(a.calls[1].latex, 'y');
  assert.equal(h.timers.size, 1);
  h.advance(1);
  await flush();
  assert.equal(h.timers.size, 1, 'time spent in the queue does not expire the new request');
  h.reply(a, a.calls[1]);
  assert.equal((await y).error, false);
  const cached = await h.service.render('x', false, 16);
  assert.equal(cached.uri, xResult.uri);
  assert.equal(a.calls.length, 2);
  assert.equal(h.timers.size, 0);
  h.service.detach(a.owner);
});

test('file write failure resolves failure, closes its handle and leaves the queue usable', { timeout: 2000 }, async () => {
  const h = harness();
  const a = h.host();
  h.attach(a);
  h.state.failWrite = true;
  const broken = h.service.render('broken', true, 16);
  await flush();
  h.reply(a, a.calls[0]);
  assert.equal((await broken).error, true);
  assert.equal(h.timers.size, 0);
  assert.equal(h.handles.size, 0);
  assert.equal(h.state.closed, 1);
  h.state.failWrite = false;
  const next = h.service.render('next', true, 16);
  await flush();
  h.reply(a, a.calls[1]);
  assert.equal((await next).error, false);
  h.service.detach(a.owner);
  assert.equal(h.files.size, 0, 'the partial file is also tracked for final cleanup');
});

test('only the last owner clears formula files and cached URIs, preserving unrelated files', { timeout: 2000 }, async () => {
  const old = '/app/cache/math-render/0-1-1.svg';
  const unrelated = '/app/cache/math-render/keep.txt';
  const h = harness([[old, 'old formula'], [unrelated, 'unrelated']]);
  const a = h.host();
  const b = h.host();
  h.attach(a);
  assert.equal(h.files.has(old), false, 'startup removes only files matching the formula filename format');
  assert.equal(h.files.has(unrelated), true);
  const first = h.service.render('x^2', false, 16);
  await flush();
  h.reply(a, a.calls[0]);
  const original = await first;
  const generated = original.uri.slice('file://'.length);
  assert.equal(h.files.has(generated), true);
  h.attach(b);
  h.service.detach(a.owner);
  assert.equal(h.files.has(generated), true, 'formula files are shared by surviving pages');
  assert.equal((await h.service.render('x^2', false, 16)).uri, original.uri);
  h.service.detach(b.owner);
  assert.equal(h.files.has(generated), false);
  assert.equal(h.files.has(unrelated), true);
  const c = h.host();
  h.attach(c);
  const fresh = h.service.render('x^2', false, 16);
  await flush();
  assert.equal(c.calls.length, 1, 'a removed file URI must not survive in the cache');
  h.reply(c, c.calls[0]);
  assert.notEqual((await fresh).uri, original.uri);
  h.service.detach(c.owner);
});

test('closing the final host cancels old jobs without deleting a new session in-flight entry', { timeout: 2000 }, async () => {
  const h = harness();
  const a = h.host();
  h.attach(a);
  const old = h.service.render('same', true, 16);
  const oldQueued = h.service.render('old-queued', false, 16);
  await flush();
  assert.equal(a.calls.length, 1);
  h.service.detach(a.owner);
  const b = h.host();
  h.attach(b);
  const fresh = h.service.render('same', true, 16);
  assert.notEqual(fresh, old);
  await flush();
  assert.equal((await old).error, true);
  assert.equal((await oldQueued).error, true);
  assert.equal(b.calls.length, 1);
  assert.equal(b.calls[0].latex, 'same', 'old queued formulas never migrate to the new host');
  assert.equal(h.service.render('same', true, 16), fresh,
    'an old Promise cleanup cannot delete the new identical-key in-flight entry');
  h.reply(a, b.calls[0]);
  assert.equal(h.state.writes, 0);
  h.reply(b, b.calls[0]);
  assert.equal((await fresh).error, false);
  h.service.detach(b.owner);
  assert.equal(h.files.size, 0);
});

test('readiness and dispatched render timeouts resolve and the next queued formula still runs', { timeout: 2000 }, async () => {
  const h = harness();
  const unavailable = h.service.render('before-host', false, 16);
  await flush();
  assert.equal(h.timers.size, 1);
  h.advance(15000);
  assert.equal((await unavailable).error, true);
  const a = h.host();
  h.attach(a);
  const hung = h.service.render('hung', true, 16);
  const next = h.service.render('after-timeout', false, 16);
  await flush();
  assert.equal(a.calls.length, 1);
  h.advance(15000);
  assert.equal((await hung).error, true);
  await flush();
  assert.equal(a.calls.length, 2);
  assert.equal(a.calls[1].latex, 'after-timeout');
  h.reply(a, a.calls[0]);
  assert.equal(h.state.writes, 0, 'a result arriving after its timeout cannot create an orphan SVG');
  h.reply(a, a.calls[1]);
  assert.equal((await next).error, false);
  h.service.detach(a.owner);
  assert.equal(h.timers.size, 0);
});

test('ready SVGs can be read synchronously, distinguish font sizes and are invalidated with the last host', async () => {
  const h = harness();
  const a = h.host();
  h.attach(a);
  assert.equal(h.service.getCached('x', false, 16), undefined);
  const pending = h.service.render('x', false, 16);
  await flush();
  assert.equal(h.service.getCached('x', false, 16), undefined);
  h.reply(a, a.calls[0]);
  const ready = await pending;
  assert.ok(ready.byteSize > 0, 'small local SVGs expose their written byte size for safe synchronous Image loading');
  assert.equal(h.service.getCached('x', false, 16), ready);
  assert.equal(h.service.getCached('x', false, 14), undefined);
  assert.equal(h.service.getCached('x', true, 16), undefined);
  h.service.detach(a.owner);
  assert.equal(h.service.getCached('x', false, 16), undefined);
});

test('preparation expires behind the existing queue and never dispatches its stale work', async () => {
  const h = harness();
  const a = h.host();
  h.attach(a);
  const busy = h.service.render('existing', false, 16);
  const bounded = h.service.renderBefore('no-longer-visible', true, 16, 1700000000100);
  await flush();
  assert.equal(a.calls.length, 1);
  h.advance(100);
  assert.equal((await bounded).error, true);
  h.reply(a, a.calls[0]);
  await busy;
  await flush();
  assert.equal(a.calls.length, 1, 'an expired queued preparation cannot run after the user has moved on');
  h.service.detach(a.owner);
  assert.equal(h.timers.size, 0);
});

test('one preparation deadline covers both host readiness and SVG rendering', async () => {
  const h = harness();
  const bounded = h.service.renderBefore('waiting', true, 16, 1700000000100);
  await flush();
  h.advance(90);
  const a = h.host();
  h.attach(a);
  await flush();
  assert.equal(a.calls.length, 1);
  h.advance(10);
  assert.equal((await bounded).error, true);
  await flush();
  h.reply(a, a.calls[0]);
  assert.equal(h.state.writes, 0, 'the shared deadline also rejects late SVG packets');
  h.service.detach(a.owner);
  assert.equal(h.timers.size, 0);
});

test('a bounded preparation sharing a normal render does not cancel the visible render', async () => {
  const h = harness();
  const a = h.host();
  h.attach(a);
  const normal = h.service.render('shared', false, 16);
  const bounded = h.service.renderBefore('shared', false, 16, 1700000000100);
  await flush();
  assert.equal(a.calls.length, 1);
  h.advance(100);
  assert.equal((await bounded).error, true);
  assert.equal(h.timers.size, 1, 'normal rendering keeps its original request timer');
  h.reply(a, a.calls[0]);
  const result = await normal;
  assert.equal(result.error, false);
  assert.equal(h.service.getCached('shared', false, 16), result);
  h.service.detach(a.owner);
});
