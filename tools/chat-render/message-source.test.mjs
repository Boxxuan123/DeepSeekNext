import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { loadArkTsTypeScript } from '../test-support/arkts-typescript.mjs';
import vm from 'node:vm';

const ts = loadArkTsTypeScript();
const compiled = new Map(['ChatMessageState', 'ChatMessageSource'].map((name) => {
  const source = readFileSync(new URL(`../../entry/src/main/ets/models/${name}.ets`, import.meta.url), 'utf8');
  const result = ts.transpileModule(source, {
    compilerOptions: {
      module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021, experimentalDecorators: true
    },
    reportDiagnostics: true
  });
  assert.equal(result.diagnostics?.filter((item) => item.category === ts.DiagnosticCategory.Error).length, 0,
    `${name} must compile with the installed ArkTS TypeScript compiler`);
  return [name, result.outputText];
}));

function harness() {
  const modules = new Map();
  const observedClasses = [];
  function load(name) {
    if (modules.has(name)) return modules.get(name);
    assert.ok(compiled.has(name), `Unexpected model dependency: ${name}`);
    const module = { exports: {} };
    modules.set(name, module.exports);
    // Execute the shipping models. ArkUI observation is the only platform
    // boundary replaced here; rendering is verified separately on the device.
    vm.runInNewContext(compiled.get(name), {
      module, exports: module.exports,
      require(path) { return load(path.replace(/^\.\//, '')); },
      Observed(Class) { observedClasses.push(Class); return Class; }
    }, { filename: `${name}.js` });
    return module.exports;
  }
  const { ChatMessageSource } = load('ChatMessageSource');
  const { ChatMessageState } = load('ChatMessageState');
  assert.deepEqual(observedClasses, [ChatMessageState], 'Rows must use the observed state model');
  const source = new ChatMessageSource();
  const reloads = [];
  source.registerDataChangeListener({ onDataReloaded() { reloads.push(source.totalCount()); } });
  return { source, ChatMessageState, reloads };
}

function message(id, role, overrides = {}) {
  return {
    id, role, content: role === 'user' ? '问题' : '', reasoning: '', sources: [], searchQueries: [],
    attachments: [], status: role === 'user' ? 'complete' : 'streaming', ...overrides
  };
}

function rows(source) {
  return Array.from({ length: source.totalCount() }, (_, index) => source.getData(index));
}

test('stream snapshots update the observed row without replacing its stable identity', () => {
  const { source, ChatMessageState } = harness();
  const user = message('user-1', 'user');
  const pending = message('assistant-1', 'assistant');
  source.replace([user, pending]);
  const userRow = source.getData(0);
  const assistantRow = source.getData(1);
  assert.ok(assistantRow instanceof ChatMessageState);
  assert.equal(assistantRow.message, pending);

  for (const snapshot of [
    { ...pending, reasoning: '先计算' },
    { ...pending, reasoning: '先计算', content: '结果为' },
    { ...pending, reasoning: '先计算', content: '结果为 2。', status: 'complete' }
  ]) {
    source.updateAt(1, snapshot);
    assert.equal(source.getData(1), assistantRow, 'Stable LazyForEach keys must retain the observable row');
    assert.equal(assistantRow.message, snapshot, 'The existing row must expose every new snapshot');
    assert.equal(source.getData(0), userRow, 'Updating the answer must leave the user row intact');
    assert.equal(userRow.message, user);
  }
  assert.equal(assistantRow.message.status, 'complete');
  assert.equal(assistantRow.message.content, '结果为 2。');
  assert.equal(assistantRow.showActions, true);
});

test('reloading the same message ids refreshes snapshots while preserving row state', () => {
  const { source, reloads } = harness();
  const user = message('1', 'user');
  const pending = message('2', 'assistant');
  source.replace([user, pending]);
  const [userRow, assistantRow] = rows(source);
  const refreshedUser = { ...user, content: '更新后的问题' };
  const completed = { ...pending, content: '服务器完整回答', status: 'complete' };
  source.replace([refreshedUser, completed]);

  assert.equal(source.getData(0), userRow);
  assert.equal(source.getData(1), assistantRow);
  assert.equal(userRow.message, refreshedUser);
  assert.equal(assistantRow.message, completed,
    'A history reload using the same key must reach the row already displayed');
  assert.deepEqual(reloads, [2, 2]);
});

test('actions follow the final assistant and disappear when the next user message is appended', () => {
  const { source } = harness();
  const history = [message('1', 'user'), message('2', 'assistant', { status: 'complete', content: '旧回答' }),
    message('3', 'user'), message('4', 'assistant', { status: 'complete', content: '最近回答' })];
  source.replace(history);
  const previousAssistant = source.getData(3);
  assert.deepEqual(rows(source).filter((row) => row.showActions).map((row) => row.message.id), ['4']);

  const nextUser = message('5', 'user');
  source.replace([...history, nextUser]);
  assert.equal(source.getData(3), previousAssistant);
  assert.equal(previousAssistant.showActions, false, 'The previous answer must lose its action toolbar');
  assert.deepEqual(rows(source).filter((row) => row.showActions), []);

  const nextAssistant = message('6', 'assistant');
  source.replace([...history, nextUser, nextAssistant]);
  source.updateAt(5, { ...nextAssistant, content: '新回答', status: 'complete' });
  assert.deepEqual(rows(source).filter((row) => row.showActions).map((row) => row.message.id), ['6']);
  assert.equal(previousAssistant.showActions, false);
});

test('clearing a conversation removes old rows even when the next conversation reuses message ids', () => {
  const { source, reloads } = harness();
  source.replace([message('1', 'assistant', { content: '上条会话', status: 'complete' })]);
  const oldRow = source.getData(0);
  source.replace([]);
  assert.equal(source.totalCount(), 0);
  assert.equal(source.getData(0), undefined);
  source.updateAt(0, message('1', 'assistant', { content: '迟到的更新' }));
  source.updateAt(-1, message('1', 'assistant'));
  assert.equal(source.totalCount(), 0, 'A late update must not resurrect a cleared row');

  const next = message('1', 'user', { content: '新会话' });
  source.replace([next]);
  assert.notEqual(source.getData(0), oldRow);
  assert.equal(source.getData(0).message, next);
  assert.equal(source.getData(0).showActions, false);
  assert.equal(oldRow.message.content, '上条会话');
  assert.deepEqual(reloads, [1, 0, 1]);
});
