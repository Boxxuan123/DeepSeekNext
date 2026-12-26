import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';

const ts = loadArkTsTypeScript();
const source = readFileSync(new URL('../../entry/src/main/ets/services/OfflineSpeechInput.ets', import.meta.url), 'utf8');
const compiled = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }, reportDiagnostics: true
});
assert.equal(compiled.diagnostics?.filter((item) => item.category === ts.DiagnosticCategory.Error).length, 0);

function deferred() {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
}

const settle = () => new Promise((resolve) => setImmediate(resolve));

function harness(granted = true) {
  const microphone = deferred();
  const recognition = deferred();
  const recording = deferred();
  const events = [];
  const writes = [];
  const timers = new Map();
  let serial = 0;
  const capturer = {
    on(name, fn) { this.read = fn; },
    off() { events.push('off'); },
    async start() { events.push('start'); await recording.promise; },
    async stop() { events.push('stop'); },
    async release() { events.push('release'); }
  };
  const engine = {
    setListener(listener) { this.listener = listener; },
    startListening({ sessionId }) { this.id = sessionId; },
    writeAudio(id, chunk) { assert.equal(id, this.id); writes.push(Buffer.from(chunk)); },
    finish() { events.push('finish'); },
    cancel() { events.push('cancel'); },
    shutdown() { events.push('shutdown'); }
  };
  const modules = {
    '@kit.AbilityKit': { abilityAccessCtrl: { GrantStatus: { PERMISSION_GRANTED: 0 }, createAtManager: () => ({
      checkAccessTokenSync: () => granted ? 0 : -1,
      requestPermissionsFromUser: async () => { events.push('permission'); return { authResults: [-1] }; }
    }) } },
    '@kit.AudioKit': { audio: { AudioChannel: {}, AudioSampleFormat: {}, AudioEncodingType: {}, SourceType: {},
      createAudioCapturer: () => microphone.promise } },
    '@kit.CoreSpeechKit': { speechRecognizer: { createEngine: () => recognition.promise } }
  };
  const exports = {};
  vm.runInNewContext(compiled.outputText, {
    exports, require: (name) => modules[name], canIUse: () => true,
    setTimeout(fn, delay) { timers.set(++serial, { fn, delay }); return serial; },
    clearTimeout(id) { timers.delete(id); }
  });
  const input = new exports.OfflineSpeechInput();
  const started = input.start({ applicationInfo: { accessTokenId: 1 } }, {
    onRecording() { events.push('recording'); }, onPartial(text) { events.push('partial-' + text); },
    onFinal(text) { events.push('final-' + text); }, onComplete() { events.push('complete'); },
    onError() { events.push('error'); }
  });
  return {
    input, capturer, engine, events, writes, timers, recording, started,
    async openMic() { microphone.resolve(capturer); await settle(); },
    async openEngine() { recognition.resolve(engine); await settle(); },
    tick(delay) {
      const [id, timer] = [...timers].find(([, timer]) => timer.delay === delay);
      timers.delete(id);
      timer.fn();
    }
  };
}

test('a denied permission never starts the microphone or recognizer', async () => {
  const h = harness(false);
  await h.started;
  await h.openMic();
  await h.openEngine();
  assert.deepEqual(h.events, ['permission', 'error']);
  assert.equal(h.timers.size, 0);
});

test('keeps audio before mic startup resolves, before engine creation, and until onStart', async () => {
  const h = harness();
  await h.openMic();
  const first = new Uint8Array(640).fill(1);
  h.capturer.read(first.buffer);
  first.fill(0); // native read buffers may be reused
  assert.deepEqual(h.events, ['start']);
  h.recording.resolve();
  await h.started;
  assert.deepEqual(h.events, ['start', 'recording']);
  h.capturer.read(new Uint8Array(640).fill(2).buffer);
  await h.openEngine();
  h.capturer.read(new Uint8Array(1280).fill(3).buffer);
  h.capturer.read(new Uint8Array(160).fill(4).buffer);
  h.input.stop();
  assert.ok(h.events.includes('stop'));
  assert.equal(h.writes.length, 0);
  h.engine.listener.onStart('another-session', '');
  assert.equal(h.writes.length, 0);
  h.engine.listener.onStart(h.engine.id, '');
  assert.deepEqual(h.writes[0], Buffer.concat([Buffer.alloc(640, 1), Buffer.alloc(640, 2)]));
  h.tick(40);
  assert.deepEqual(h.writes[1], Buffer.alloc(1280, 3));
  assert.ok(!h.events.includes('finish'));
  h.tick(40);
  assert.deepEqual(h.writes[2], Buffer.concat([Buffer.alloc(160, 4), Buffer.alloc(1120)]));
  assert.equal(h.events.at(-1), 'finish');
  h.engine.listener.onResult(h.engine.id, { isFinal: true, result: '开头' });
  h.engine.listener.onResult(h.engine.id, { isLast: true, result: '结尾' });
  h.engine.listener.onComplete(h.engine.id, '');
  h.engine.listener.onComplete(h.engine.id, '');
  assert.deepEqual(h.events.slice(-4), ['final-开头', 'final-结尾', 'shutdown', 'complete']);
  assert.equal(h.timers.size, 0);
});

test('cancellation while starting releases late resources without ever starting the microphone', async () => {
  const h = harness();
  await settle();
  h.input.cancel();
  await h.openMic();
  await h.openEngine();
  assert.deepEqual(h.events, ['release', 'shutdown']);
  assert.equal(h.timers.size, 0);
});

test('cancelling buffered speech stops the queued audio and suppresses late callbacks', async () => {
  const h = harness();
  h.recording.resolve();
  await h.openMic();
  await h.openEngine();
  h.capturer.read(new Uint8Array(2560).fill(5).buffer);
  h.engine.listener.onStart(h.engine.id, '');
  h.input.stop();
  h.input.cancel();
  h.engine.listener.onComplete(h.engine.id, '');
  assert.equal(h.writes.length, 1);
  assert.equal(h.timers.size, 0);
  assert.ok(!h.events.includes('finish'));
  assert.ok(!h.events.includes('complete'));
});

test('a silent engine timeout closes the microphone and ignores delayed startup', async () => {
  const h = harness();
  h.recording.resolve();
  await h.openMic();
  h.tick(8000);
  await h.openEngine();
  assert.ok(h.events.includes('stop'));
  assert.equal(h.events.filter((item) => item === 'error').length, 1);
  assert.ok(h.events.includes('release'));
  assert.ok(h.events.includes('shutdown'));
  assert.equal(h.timers.size, 0);
});
