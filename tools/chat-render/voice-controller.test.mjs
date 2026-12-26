import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';
import vm from 'node:vm';

const ts = loadArkTsTypeScript();
const source = readFileSync(new URL('../../entry/src/main/ets/controllers/ChatVoiceController.ets', import.meta.url), 'utf8');
const compiled = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }, reportDiagnostics: true
});
assert.equal(compiled.diagnostics?.filter((item) => item.category === ts.DiagnosticCategory.Error).length, 0);

const TouchType = Object.freeze({ Down: 0, Move: 1, Up: 2, Cancel: 3 });
const settle = () => new Promise((resolve) => setImmediate(resolve));

function touch(type, displayY = 600) {
  const points = [{ displayY }];
  return {
    type,
    touches: type === TouchType.Up || type === TouchType.Cancel ? [] : points,
    changedTouches: points
  };
}

function deferred() {
  let resolve;
  const promise = new Promise((done) => { resolve = done; });
  return { promise, resolve };
}

// Run the shipping gesture controller. Only native speech, UI and the timer
// clock are replaced; recognition results still pass through its real callbacks.
function harness({ startGate, state: overrides = {} } = {}) {
  let now = 0;
  let serial = 0;
  let focusClears = 0;
  const timers = new Map();
  const notices = [];
  const sent = [];
  const animations = [];
  const context = { name: 'ability-context' };
  let speech = { starts: [] };
  class OfflineSpeechInput {
    constructor() {
      speech = this;
      this.starts = [];
      this.stops = 0;
      this.cancels = 0;
    }
    async start(hostContext, callbacks) {
      this.starts.push(hostContext);
      this.callbacks = callbacks;
      if (startGate) await startGate.promise;
      if (!this.stops && !this.cancels) callbacks.onRecording();
    }
    stop() { this.stops += 1; }
    cancel() { this.cancels += 1; }
  }
  const exports = {};
  vm.runInNewContext(compiled.outputText, {
    exports,
    require(name) {
      assert.equal(name, '../services/OfflineSpeechInput', `Unexpected runtime dependency: ${name}`);
      return { OfflineSpeechInput };
    },
    TouchType,
    Curve: { EaseInOut: 'ease-in-out' },
    setTimeout(callback, delay) {
      const id = ++serial;
      timers.set(id, { callback, due: now + delay });
      return id;
    },
    clearTimeout(id) { timers.delete(id); }
  }, { filename: 'ChatVoiceController.js' });
  const state = {
    voiceMode: false, voiceListening: false, voiceCancelArmed: false, voiceLevel: 0,
    draft: '', pendingAttachments: [], chatLoading: false, sidebarMutationBusy: false,
    pageVisible: true, ...overrides
  };
  const uiContext = {
    getFocusController() { return { clearFocus() { focusClears += 1; } }; },
    getHostContext() { return context; },
    animateTo(options, update) { animations.push(options); update(); }
  };
  const controller = new exports.ChatVoiceController(state, uiContext, {
    notify(message) { notices.push(message); },
    sendMessage(text) { sent.push(text); },
    attachmentsBusy() { return false; }
  });
  return {
    controller, state, get speech() { return speech; }, timers, notices, sent, animations, context,
    get focusClears() { return focusClears; },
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

test('a short tap in the default input never starts speech and clears its hold timer', () => {
  const h = harness();
  h.controller.handleDraftTouch(touch(TouchType.Down));
  assert.equal(h.speech.starts.length, 0);
  h.advance(100);
  h.controller.handleDraftTouch(touch(TouchType.Up));
  assert.equal(h.timers.size, 0);
  h.advance(1000);
  assert.equal(h.speech.starts.length, 0);
  assert.equal(h.focusClears, 0, 'A normal tap remains available to the native text input');
  assert.deepEqual(h.sent, []);
});

test('holding the default input starts at 500ms and sends the recognized text after release', async () => {
  const h = harness();
  h.controller.handleDraftTouch(touch(TouchType.Down));
  h.advance(499);
  assert.equal(h.speech.starts.length, 0);
  h.advance(1);
  await settle();
  assert.deepEqual(h.speech.starts, [h.context]);
  assert.equal(h.state.voiceListening, true);
  assert.equal(h.timers.size, 0);
  h.speech.callbacks.onLevel(0.6);
  assert.equal(h.state.voiceLevel, 0.6);
  h.speech.callbacks.onPartial('识别中的内容');
  assert.deepEqual(h.sent, []);
  assert.equal(h.state.draft, '');
  h.controller.handleDraftTouch(touch(TouchType.Up));
  assert.equal(h.speech.stops, 1);
  assert.equal(h.state.voiceListening, false);
  h.speech.callbacks.onFinal('  最终问题  ');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, ['最终问题']);
  assert.equal(h.state.draft, '', 'Recognition must send directly without populating the input');
});

test('voice mode starts on touch down and finishes on touch up without a hold delay', async () => {
  const h = harness({ state: { voiceMode: true } });
  h.controller.handleVoiceTouch(touch(TouchType.Down));
  assert.equal(h.speech.starts.length, 1);
  assert.equal(h.timers.size, 0);
  await settle();
  h.controller.handleVoiceTouch(touch(TouchType.Up));
  assert.equal(h.speech.stops, 1);
  assert.equal(h.speech.cancels, 0);
  h.speech.callbacks.onFinal('语音模式的问题');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, ['语音模式的问题']);
  assert.equal(h.state.draft, '');
});

test('an upward move of exactly 80vp arms cancellation and release never sends queued results', async () => {
  const h = harness({ state: { voiceMode: true } });
  h.controller.handleVoiceTouch(touch(TouchType.Down, 600));
  await settle();
  h.controller.handleVoiceTouch(touch(TouchType.Move, 521));
  assert.equal(h.state.voiceCancelArmed, false);
  h.controller.handleVoiceTouch(touch(TouchType.Move, 520));
  assert.equal(h.state.voiceCancelArmed, true);
  assert.equal(h.animations.length, 1);
  assert.equal(h.animations[0].duration, 120);
  h.controller.handleVoiceTouch(touch(TouchType.Up, 520));
  assert.equal(h.speech.cancels, 1);
  assert.equal(h.speech.stops, 0);
  assert.equal(h.state.voiceListening, false);
  assert.equal(h.state.voiceCancelArmed, false);
  h.speech.callbacks.onFinal('已取消会话的迟到结果');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, []);
  assert.deepEqual(h.notices, ['已取消语音输入']);
});

test('sliding back from the cancel area restores normal release and direct sending', async () => {
  const h = harness({ state: { voiceMode: true } });
  h.controller.handleVoiceTouch(touch(TouchType.Down, 600));
  await settle();
  h.controller.handleVoiceTouch(touch(TouchType.Move, 500));
  assert.equal(h.state.voiceCancelArmed, true);
  h.controller.handleVoiceTouch(touch(TouchType.Move, 590));
  assert.equal(h.state.voiceCancelArmed, false);
  h.controller.handleVoiceTouch(touch(TouchType.Up, 590));
  assert.equal(h.speech.cancels, 0);
  assert.equal(h.speech.stops, 1);
  h.speech.callbacks.onFinal('仍然发送');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, ['仍然发送']);
  assert.deepEqual(h.notices, []);
});

for (const input of ['draft', 'voice']) {
  test(`a system touch cancellation in ${input} input cancels instead of sending`, async () => {
    const h = harness({ state: { voiceMode: input === 'voice' } });
    const handle = (event) => input === 'draft' ?
      h.controller.handleDraftTouch(event) : h.controller.handleVoiceTouch(event);
    handle(touch(TouchType.Down));
    if (input === 'draft') h.advance(500);
    await settle();
    h.speech.callbacks.onPartial('尚未松手');
    handle(touch(TouchType.Cancel));
    assert.equal(h.speech.cancels, 1);
    assert.equal(h.speech.stops, 0);
    assert.equal(h.timers.size, 0);
    assert.equal(h.state.voiceListening, false);
    h.speech.callbacks.onFinal('取消后的迟到结果');
    h.speech.callbacks.onComplete();
    assert.deepEqual(h.sent, []);
  });
}

test('release during startup stops capture immediately without dropping queued recognition', async () => {
  const startGate = deferred();
  const h = harness({ startGate, state: { voiceMode: true } });
  h.controller.handleVoiceTouch(touch(TouchType.Down));
  assert.equal(h.state.voiceListening, true);
  assert.equal(h.state.voicePreparing, true);
  h.controller.handleVoiceTouch(touch(TouchType.Up));
  assert.equal(h.state.voiceListening, false);
  assert.equal(h.speech.stops, 1);
  assert.equal(h.state.voicePreparing, false);
  startGate.resolve();
  await settle();
  assert.equal(h.speech.stops, 1);
  assert.equal(h.state.voiceListening, false);
  h.speech.callbacks.onFinal('启动完成后收尾的内容');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, ['启动完成后收尾的内容']);
});

test('page cleanup cancels speech and discards recognition callbacks from the old session', async () => {
  const h = harness({ state: { voiceMode: true } });
  h.controller.handleVoiceTouch(touch(TouchType.Down));
  await settle();
  h.speech.callbacks.onFinal('离开页面前的内容');
  h.state.pageVisible = false;
  h.controller.stopVoiceInput();
  assert.equal(h.speech.cancels, 1);
  assert.equal(h.state.voiceListening, false);
  h.speech.callbacks.onFinal('离开页面后的迟到结果');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, []);
  assert.deepEqual(h.notices, []);
});

test('finalized clauses survive revisions to the next clause and cumulative results', () => {
  for (const [last, expected] of [
    ['明天的天气', '请帮我查明天的天气'],
    ['请帮我查明天的天气', '请帮我查明天的天气'],
    ['', '请帮我查明天']
  ]) {
    const h = harness({ state: { voiceMode: true } });
    h.controller.handleVoiceTouch(touch(TouchType.Down));
    const speech = h.speech.callbacks;
    speech.onPartial('请吧');
    speech.onFinal('请帮我查');
    speech.onPartial('今');
    speech.onPartial('明天');
    h.controller.handleVoiceTouch(touch(TouchType.Up));
    speech.onFinal(last);
    speech.onComplete();
    speech.onComplete();
    assert.deepEqual(h.sent, [expected]);
  }
});

test('late callbacks from a cancelled press cannot send or reset a new recording', () => {
  const h = harness({ state: { voiceMode: true } });
  h.controller.handleVoiceTouch(touch(TouchType.Down));
  const old = h.speech.callbacks;
  h.controller.handleVoiceTouch(touch(TouchType.Cancel));
  h.controller.handleVoiceTouch(touch(TouchType.Down));
  h.speech.callbacks.onFinal('新的');
  old.onFinal('上一次的');
  old.onComplete();
  old.onError('迟到错误');
  assert.equal(h.state.voiceListening, true);
  h.controller.handleVoiceTouch(touch(TouchType.Up));
  h.speech.callbacks.onFinal('内容');
  h.speech.callbacks.onComplete();
  assert.deepEqual(h.sent, ['新的内容']);
  assert.deepEqual(h.notices, ['已取消语音输入']);
});

test('page cleanup cancels a pending default-input hold before recording starts', () => {
  const h = harness();
  h.controller.handleDraftTouch(touch(TouchType.Down));
  h.controller.stopVoiceInput();
  assert.equal(h.timers.size, 0);
  h.advance(500);
  assert.equal(h.speech.starts.length, 0);
  assert.deepEqual(h.sent, []);
});

test('the voice toggle switches input mode without recording and ignores toggles during a hold', async () => {
  const h = harness();
  h.controller.toggleVoiceMode();
  assert.equal(h.state.voiceMode, true);
  assert.equal(h.speech.starts.length, 0);
  h.controller.toggleVoiceMode();
  assert.equal(h.state.voiceMode, false);
  h.controller.handleVoiceTouch(touch(TouchType.Down));
  h.controller.toggleVoiceMode();
  assert.equal(h.state.voiceMode, false);
  await settle();
  h.controller.toggleVoiceMode();
  assert.equal(h.state.voiceMode, false);
  h.controller.stopVoiceInput();
});
