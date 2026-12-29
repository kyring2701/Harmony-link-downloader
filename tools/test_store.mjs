#!/usr/bin/env node
// DownloadStore/DownloadTask 纯逻辑单测：用 DevEco 自带 TypeScript 转译 ArkTS 模型后在 Node 中执行。
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const require = createRequire(import.meta.url);
const tsPath = process.env.DEVECO_TS ||
  '/Applications/DevEco-Studio.app/Contents/tools/hvigor/hvigor/node_modules/typescript/lib/typescript.js';
if (!fs.existsSync(tsPath)) {
  console.error('SKIP: TypeScript compiler not found at ' + tsPath);
  process.exit(2);
}
const ts = require(tsPath);
const outDir = path.join(root, '.build/test_store');
fs.mkdirSync(outDir, { recursive: true });
const rewrite = (code) => code
  .replace(/require\("\.\.\/models\/AppModels"\)/g, 'require("./AppModels.cjs")')
  .replace(/require\("\.\.\/models\/DownloadTask"\)/g, 'require("./DownloadTask.cjs")')
  .replace(/require\("\.\/AppModels"\)/g, 'require("./AppModels.cjs")')
  .replace(/require\("\.\.\/services\/TaskCompat"\)/g, 'require("./TaskCompat.cjs")');
for (const rel of ['models/AppModels.ets', 'models/PanModels.ets', 'models/DownloadTask.ets', 'services/TaskCompat.ets', 'stores/DownloadStore.ets']) {
  const src = fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
  const js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  const name = path.basename(rel).replace('.ets', '.cjs');
  fs.writeFileSync(path.join(outDir, name), rewrite(js));
}
const { DownloadStore } = require(path.join(outDir, 'DownloadStore.cjs'));
const { DownloadTaskState, DownloadTaskSource } = require(path.join(outDir, 'DownloadTask.cjs'));

let passed = 0;
function assert(cond, msg) { if (!cond) throw new Error('ASSERT: ' + msg); passed++; }
function make(id, state, extra = {}) {
  const now = Date.now();
  return {
    id, source: DownloadTaskSource.Python, state, title: id, path: '', status: state, time: now,
    subs: [], contentType: 'video', filename: '', downloadedBytes: 0, totalBytes: 0, progress: 0,
    speedBps: 0, savePath: '', error: '', tempFiles: [], createdAt: now, completedAt: 0,
    paused: state === DownloadTaskState.Paused, resumable: false, sourceUrl: '', parseKey: '',
    optionIndex: 0, optionTag: '', choice: '', outDir: '', ...extra
  };
}

// 1) 普通超 100 条：只保留最新 100 条终态记录。
{
  const s = new DownloadStore();
  for (let i = 0; i < 120; i++) s.add(make('done-' + i, DownloadTaskState.Completed));
  const ids = s.list().map((t) => t.id);
  assert(ids.length === 100, 'completed-only capped at 100');
  assert(ids[0] === 'done-119' && ids[99] === 'done-20', 'newest 100 completed retained');
}

// 2) 混合 100+：活跃/排队/暂停/可恢复任务一个都不能被淘汰。
{
  const s = new DownloadStore();
  for (let i = 0; i < 95; i++) s.add(make('hist-' + i, i % 3 === 0 ? DownloadTaskState.Failed : (i % 3 === 1 ? DownloadTaskState.Cancelled : DownloadTaskState.Completed)));
  const protectedStates = [
    DownloadTaskState.Queued, DownloadTaskState.Downloading, DownloadTaskState.Paused,
    DownloadTaskState.Resolving, DownloadTaskState.Merging, DownloadTaskState.Exporting,
    DownloadTaskState.Created
  ];
  const protectedIds = [];
  for (let i = 0; i < 30; i++) {
    const id = 'keep-' + i;
    protectedIds.push(id);
    const st = protectedStates[i % protectedStates.length];
    s.add(make(id, st, { resumable: st === DownloadTaskState.Paused || st === DownloadTaskState.Failed, sourceUrl: 'https://example.invalid/v' }));
  }
  s.add(make('resumable-failed', DownloadTaskState.Failed, { resumable: true, sourceUrl: 'https://example.invalid/v' }));
  s.add(make('resumable-cancelled', DownloadTaskState.Cancelled, { resumable: true, sourceUrl: 'https://example.invalid/v' }));
  protectedIds.push('resumable-failed', 'resumable-cancelled');
  for (let i = 0; i < 15; i++) s.add(make('new-done-' + i, DownloadTaskState.Completed));
  const ids = new Set(s.list().map((t) => t.id));
  for (const id of protectedIds) assert(ids.has(id), 'protected retained: ' + id);
  assert(s.list().length === 100, 'evictable history trimmed back to 100');
  assert(ids.has('new-done-14') && !ids.has('hist-0'), 'oldest history evicted first');
}

// 3) 全部都是受保护任务时可超过 100 条且不丢任何记录。
{
  const s = new DownloadStore();
  for (let i = 0; i < 108; i++) s.add(make('q-' + i, DownloadTaskState.Queued, { resumable: true, sourceUrl: 'u' }));
  assert(s.list().length === 108, 'active queue may exceed 100 without loss');
}

// 4) markInterrupted：仅中断真正在执行的进行中任务；排队/暂停/终态保持。
{
  const s = new DownloadStore();
  s.add(make('c1', DownloadTaskState.Completed, { completedAt: 1 }));
  s.add(make('f-resume', DownloadTaskState.Failed, { resumable: true, sourceUrl: 'https://e/x', error: 'old' }));
  s.add(make('cancel', DownloadTaskState.Cancelled));
  s.add(make('q2', DownloadTaskState.Queued, { resumable: true, sourceUrl: 'https://e/q2', status: '排队中' }));
  s.add(make('q1', DownloadTaskState.Queued, { resumable: true, sourceUrl: 'https://e/q1', status: '排队中' }));
  s.add(make('paused', DownloadTaskState.Paused, { resumable: true, sourceUrl: 'https://e/p' }));
  s.add(make('dl', DownloadTaskState.Downloading, { resumable: true, sourceUrl: 'https://e/d', parseKey: 'parse:7' }));
  s.add(make('resolving', DownloadTaskState.Resolving, { resumable: true, sourceUrl: 'https://e/r' }));
  s.add(make('merging', DownloadTaskState.Merging, { resumable: true, sourceUrl: 'https://e/m' }));
  s.add(make('created-nourl', DownloadTaskState.Created, { resumable: true }));
  const changed = s.markInterrupted('应用上次退出时任务被中断');
  assert(changed === true, 'markInterrupted reports changes');
  const byId = new Map(s.list().map((t) => [t.id, t]));
  assert(byId.get('q1').state === DownloadTaskState.Queued && byId.get('q1').status === '排队中', 'queued q1 preserved');
  assert(byId.get('q2').state === DownloadTaskState.Queued && byId.get('q2').status === '排队中', 'queued q2 preserved');
  const restartOrder = s.list().slice().reverse().filter((t) => t.state === DownloadTaskState.Queued).map((t) => t.id);
  assert(JSON.stringify(restartOrder) === JSON.stringify(['q2', 'q1']), 'queued restart order oldest-created first');
  assert(byId.get('paused').state === DownloadTaskState.Paused && byId.get('paused').paused === true, 'paused preserved');
  assert(byId.get('c1').state === DownloadTaskState.Completed && byId.get('f-resume').error === 'old' && byId.get('f-resume').state === DownloadTaskState.Failed, 'terminal unchanged');
  assert(byId.get('cancel').state === DownloadTaskState.Cancelled, 'cancelled unchanged');
  for (const id of ['dl', 'resolving', 'merging']) {
    const t = byId.get(id);
    assert(t.state === DownloadTaskState.Failed && t.error === '应用上次退出时任务被中断', id + ' marked interrupted');
    assert(t.resumable === true && t.paused === false && t.speedBps === 0 && t.completedAt > 0, id + ' resumable interrupted');
  }
  const noUrl = byId.get('created-nourl');
  assert(noUrl.state === DownloadTaskState.Failed && noUrl.resumable === false, 'no source url not resumable');
  assert(s.markInterrupted('again') === false, 'second markInterrupted is a no-op');
  assert(JSON.stringify(s.list().slice().reverse().filter((t) => t.state === DownloadTaskState.Queued).map((t) => t.id)) === JSON.stringify(['q2', 'q1']), 'order stable after repeat');
}

// 5) 105 条终态 + 新的可恢复失败任务：上限淘汰不会碰它。
{
  const s = new DownloadStore();
  for (let i = 0; i < 105; i++) s.add(make('h-' + i, DownloadTaskState.Completed));
  s.add(make('rf', DownloadTaskState.Failed, { resumable: true, sourceUrl: 'https://e/f' }));
  const ids = s.list().map((t) => t.id);
  assert(ids.length === 100 && ids[0] === 'rf' && ids.includes('rf'), 'resumable failed retained at cap');
}

console.log('PASS test_store: ' + passed + ' assertions');
