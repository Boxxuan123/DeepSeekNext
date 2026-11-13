import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';
import vm from 'node:vm';

// Test the shipping policy without a List, device, timers, or a second implementation.
const ts = loadArkTsTypeScript();
const source = readFileSync(new URL('../../entry/src/main/ets/models/ChatScrollPolicy.ets', import.meta.url), 'utf8');
const compiled = ts.transpileModule(source, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }, reportDiagnostics: true
});
assert.equal(compiled.diagnostics?.filter((item) => item.category === ts.DiagnosticCategory.Error).length, 0);
const exports = {};
vm.runInNewContext(compiled.outputText, { exports }, { filename: 'ChatScrollPolicy.js' });
const { ChatScrollPolicy: Policy } = exports;

function enterBottom(policy, distance = 0) {
  policy.willScroll(12, 'user');
  policy.didScroll(false, distance);
}

test('sending aligns the new question once and generation starts with follow disabled', () => {
  const policy = new Policy();
  policy.beginSend('question-1');
  assert.equal(policy.isFollowing(), false);
  assert.equal(policy.needsLayoutAction(), true);
  const action = policy.nextLayoutAction();
  assert.equal(action.kind, 'align-question');
  assert.equal(action.messageId, 'question-1');
  assert.equal(policy.nextLayoutAction().kind, 'none');
  assert.equal(policy.needsLayoutAction(), false);
  for (let layout = 0; layout < 100; layout += 1) {
    policy.didScroll(false, 100 + layout);
    assert.equal(policy.nextLayoutAction().kind, 'none', 'answer growth cannot opt into follow');
  }
});

test('initial short content, question alignment and spring rebound cannot arm sticky follow', () => {
  const policy = new Policy();
  policy.reachedEnd();
  policy.beginSend('question');
  policy.nextLayoutAction();
  policy.willScroll(50, 'programmatic');
  policy.didScroll(true);
  policy.reachedEnd();
  policy.willScroll(8, 'edge');
  policy.reachedEnd();
  policy.scrollStopped();
  assert.equal(policy.isFollowing(), false);
  assert.equal(policy.nextLayoutAction().kind, 'none');
});

test('an explicit user move into the inclusive bottom tolerance starts sticky follow', () => {
  for (const distance of [-12, 0, 1.99, 2]) {
    const policy = new Policy();
    enterBottom(policy, distance);
    assert.equal(policy.isFollowing(), true, `distance ${distance} is within the bottom tolerance`);
  }
  const outside = new Policy();
  enterBottom(outside, 2.001);
  assert.equal(outside.isFollowing(), false);
  outside.willScroll(10, 'user');
  outside.didScroll(true, 100);
  assert.equal(outside.isFollowing(), true, 'native end detection is authoritative');
});

test('sticky follow survives text, math, actions and viewport layout growth away from the old bottom', () => {
  const policy = new Policy();
  enterBottom(policy);
  for (const distance of [1, 24, 240, 600]) {
    policy.didScroll(false, distance);
    assert.equal(policy.isFollowing(), true, 'layout growth must preserve an existing follow choice');
    const action = policy.nextLayoutAction();
    assert.equal(action.kind, 'follow-bottom');
    policy.willScroll(distance, 'programmatic');
    policy.didScroll(true);
    policy.scrollStopped();
    assert.equal(policy.isCurrent(action), true);
  }
});

test('upward user movement stops follow before did-scroll and invalidates deferred commands', () => {
  const policy = new Policy();
  enterBottom(policy);
  const deferred = policy.nextLayoutAction();
  policy.willScroll(-1, 'user');
  assert.equal(policy.isFollowing(), false, 'do not fight the next user scrolling frame');
  assert.equal(policy.isCurrent(deferred), false);
  policy.didScroll(false, 1);
  policy.willScroll(10, 'edge');
  policy.reachedEnd();
  assert.equal(policy.isFollowing(), false, 'bottom tolerance or rebound must not undo upward intent');
  assert.equal(policy.nextLayoutAction().kind, 'none');
  enterBottom(policy);
  assert.equal(policy.isFollowing(), true, 'the user can opt back in by returning to the bottom');
});

test('programmatic scrolls in either direction neither arm nor disarm the user follow choice', () => {
  const policy = new Policy();
  for (const delta of [-50, 50]) {
    policy.willScroll(delta, 'programmatic');
    policy.didScroll(true);
    assert.equal(policy.isFollowing(), false);
  }
  enterBottom(policy);
  policy.willScroll(-50, 'programmatic');
  policy.didScroll(false, 100);
  assert.equal(policy.isFollowing(), true);
});

test('a bottom notification cannot reuse old user motion after another frame or scroll stop', () => {
  const policy = new Policy();
  policy.willScroll(10, 'user');
  policy.didScroll(false, 20);
  policy.reachedEnd();
  assert.equal(policy.isFollowing(), false, 'layout-only entry cannot reuse consumed user intent');
  policy.willScroll(10, 'user');
  policy.scrollStopped();
  policy.reachedEnd();
  assert.equal(policy.isFollowing(), false);
  policy.willScroll(10, 'user');
  policy.reachedEnd();
  policy.didScroll(true);
  assert.equal(policy.isFollowing(), true, 'reach-end can precede did-scroll in the same user frame');
});

test('a new send and a conversation reset reject old follow and old question actions', () => {
  const policy = new Policy();
  enterBottom(policy);
  const follow = policy.nextLayoutAction();
  policy.willScroll(5, 'user');
  policy.beginSend('next-question');
  policy.didScroll(true);
  assert.equal(policy.isFollowing(), false, 'in-flight motion from before send must not re-arm follow');
  assert.equal(policy.isCurrent(follow), false);
  const question = policy.nextLayoutAction();
  assert.equal(question.messageId, 'next-question');
  policy.reset();
  assert.equal(policy.isCurrent(question), false);
  assert.equal(policy.needsLayoutAction(), false);
  assert.equal(policy.nextLayoutAction().kind, 'none');
});

test('user interruption cancels pending question alignment and explicit latest opts into follow', () => {
  const policy = new Policy();
  policy.beginSend('question');
  policy.willScroll(-10, 'user');
  policy.didScroll(false, 100);
  assert.equal(policy.nextLayoutAction().kind, 'none');
  policy.jumpToLatest();
  assert.equal(policy.isFollowing(), true);
  assert.equal(policy.nextLayoutAction().kind, 'follow-bottom');
  policy.willScroll(100, 'programmatic');
  policy.didScroll(true);
  assert.equal(policy.isFollowing(), true);
});

test('a consumed anchor permits one measured correction until any nonzero user input intervenes', () => {
  const policy = new Policy();
  policy.beginSend('question');
  const measuredCorrection = policy.nextLayoutAction();
  policy.willScroll(100, 'programmatic');
  policy.didScroll(true);
  assert.equal(policy.isCurrent(measuredCorrection), true, 'the first native alignment must not invalidate its correction');
  policy.willScroll(0.01, 'user');
  assert.equal(policy.isCurrent(measuredCorrection), false, 'even sub-pixel user input must cancel a delayed anchor');
  assert.equal(policy.nextLayoutAction().kind, 'none');
  policy.beginSend('another-question');
  policy.willScroll(-0.01, 'user');
  assert.equal(policy.needsLayoutAction(), false, 'tiny user motion also clears an unconsumed anchor');
});

test('tiny positive jitter and invalid geometry cannot arm follow; any upward user movement stops it', () => {
  const policy = new Policy();
  for (const offset of [0, 0.1, -0.1, 0.25, -0.25, NaN, Infinity]) {
    policy.willScroll(offset, 'user');
    policy.didScroll(true);
    assert.equal(policy.isFollowing(), false);
  }
  for (const distance of [NaN, Infinity, -Infinity]) {
    policy.willScroll(10, 'user');
    policy.didScroll(false, distance);
    assert.equal(policy.isFollowing(), false);
  }
  enterBottom(policy);
  policy.willScroll(-0.1, 'user');
  assert.equal(policy.isFollowing(), false, 'slow fractional upward movement must not fight sticky follow');
  policy.didScroll(true);
  assert.equal(policy.isFollowing(), false);
});

test('the reply floor allows a short last question to align at the viewport start', () => {
  assert.equal(Policy.replyMinimumHeight(600, 64, 16), 520);
  assert.equal(64 + 16 + Policy.replyMinimumHeight(600, 64, 16), 600);
  assert.equal(Policy.replyMinimumHeight(600, 650, 16), 0);
  assert.equal(Policy.replyMinimumHeight(0, 64), 0);
  for (const args of [[NaN, 64], [600, Infinity], [600, -1], [600, 64, -8]]) {
    assert.equal(Policy.replyMinimumHeight(...args), 0);
  }
});

test('tolerance can be configured without accepting invalid options or empty send anchors', () => {
  const exact = new Policy(0, 0);
  enterBottom(exact, 0.001);
  assert.equal(exact.isFollowing(), false);
  exact.willScroll(0.01, 'user');
  exact.didScroll(false, 0);
  assert.equal(exact.isFollowing(), true);
  const fallback = new Policy(-1, NaN);
  enterBottom(fallback, 2);
  assert.equal(fallback.isFollowing(), true);
  fallback.beginSend(' ');
  assert.equal(fallback.isFollowing(), false);
  assert.equal(fallback.nextLayoutAction().kind, 'none');
});
