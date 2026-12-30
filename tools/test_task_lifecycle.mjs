#!/usr/bin/env node
// R8.2 回归：任务生命周期不变量，防“下载中切任务页被误标失败”和“失败任务被 activeTaskId 锁死”。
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
const outDir = path.join(root, '.build/test_task_lifecycle');
fs.mkdirSync(outDir, { recursive: true });
const rewrite = (code) => code
  .replace(/require\("\.\/AppModels"\)/g, 'require("./AppModels.cjs")')
  .replace(/require\("\.\.\/models\/AppModels"\)/g, 'require("./AppModels.cjs")')
  .replace(/require\("\.\.\/models\/DownloadTask"\)/g, 'require("./DownloadTask.cjs")')
  .replace(/require\("\.\.\/services\/TaskCompat"\)/g, 'require("./TaskCompat.cjs")');
for (const rel of ['models/AppModels.ets', 'models/PanModels.ets', 'models/DownloadTask.ets', 'services/TaskCompat.ets', 'services/TaskLifecycle.ets']) {
  const src = fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
  const js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  fs.writeFileSync(path.join(outDir, path.basename(rel).replace('.ets', '.cjs')), rewrite(js));
}
const { DownloadTaskState, DownloadTaskSource } = require(path.join(outDir, 'DownloadTask.cjs'));
const { canRemoveTaskRecord, isTaskActivelyRunning } = require(path.join(outDir, 'TaskLifecycle.cjs'));

let passed = 0;
function assert(cond, msg) { if (!cond) throw new Error('ASSERT: ' + msg); passed++; }
function make(id, state) {
  return {
    id, source: DownloadTaskSource.Python, state, title: id, path: '', status: state, time: 1,
    subs: [], contentType: 'video', filename: '', downloadedBytes: 0, totalBytes: 0, progress: 0,
    speedBps: 0, savePath: '', error: '', tempFiles: [], createdAt: 1, completedAt: 0,
    paused: state === DownloadTaskState.Paused, resumable: false, sourceUrl: '', parseKey: '',
    optionIndex: 0, optionTag: '', choice: '', outDir: '', resumeToken: ''
  };
}

const running = [DownloadTaskState.Created, DownloadTaskState.Resolving, DownloadTaskState.Queued,
  DownloadTaskState.Downloading, DownloadTaskState.Merging, DownloadTaskState.Exporting];
const removable = [DownloadTaskState.Paused, DownloadTaskState.Completed, DownloadTaskState.Failed, DownloadTaskState.Cancelled];

for (const state of running) {
  const t = make('a', state);
  assert(isTaskActivelyRunning(t, 'a', true) === true, 'running state active: ' + state);
  assert(canRemoveTaskRecord(t, 'a', true) === false, 'running task blocked: ' + state);
  assert(canRemoveTaskRecord(t, 'b', true) === true, 'other active id must not block: ' + state);
  assert(canRemoveTaskRecord(t, 'a', false) === true, 'idle service must not block stale marker: ' + state);
}
for (const state of removable) {
  const t = make('a', state);
  assert(isTaskActivelyRunning(t, 'a', true) === false, 'terminal/paused never active: ' + state);
  assert(canRemoveTaskRecord(t, 'a', true) === true, 'failed/cancelled/paused/completed removable despite stale active id: ' + state);
}

// 精确复现 R8.2 报告：磁盘被误标 failed，但服务仍 busy+activeTaskId 指向该任务。
{
  const staleFailed = make('stuck', DownloadTaskState.Failed);
  assert(isTaskActivelyRunning(staleFailed, 'stuck', true) === false, 'stale failed task card must show failure, not downloading');
  assert(canRemoveTaskRecord(staleFailed, 'stuck', true) === true, 'stale failed task must be removable');
}

// 源码契约：防止修复只存在于模型/helper 而未接入真实调用链。
const index = fs.readFileSync(path.join(root, 'entry/src/main/ets/pages/Index.ets'), 'utf8');
const card = fs.readFileSync(path.join(root, 'entry/src/main/ets/components/ui/TaskCard.ets'), 'utf8');
const service = fs.readFileSync(path.join(root, 'entry/src/main/ets/services/DownloadService.ets'), 'utf8');
const detail = fs.readFileSync(path.join(root, 'entry/src/main/ets/pages/r8/TaskDetailPage.ets'), 'utf8');
const pageBranch = index.slice(index.indexOf("} else if (this.page === 'tasks') {"), index.indexOf("} else if (this.page === 'history') {"));
assert(!pageBranch.includes('this.loadTasks('), 'onPageChanged(tasks) must not reload tasks.json / markInterrupted');
assert(pageBranch.includes('this.store.list()'), 'onPageChanged(tasks) refreshes from in-memory store');
assert(index.includes('canRemoveTaskRecord(task, this.activeTaskId, this.busy)'), 'confirmRemoveTask uses lifecycle policy');
assert(card.includes('isTaskActivelyRunning(this.row.task, this.activeTaskId, this.busy)'), 'TaskCard uses lifecycle policy');
assert(!card.includes('isTaskActive(this.task.state) ||'), 'TaskCard has no stale activeTaskId fallback');
assert(detail.includes('isTaskActivelyRunning(t, this.activeTaskId, this.busy)'), 'TaskDetailPage uses lifecycle policy');
assert(service.includes('this.clearActiveFor(id);') && service.includes('private clearActiveFor(id: string): boolean'), 'DownloadService releases active slot by task id');
assert(service.includes('canRemoveTaskRecord(t, this.activeTaskId, this.busy)'), 'removeTask uses lifecycle policy');
assert(service.includes('canRemoveTaskRecord(target, this.activeTaskId, this.busy)'), 'removeTasks uses lifecycle policy');
assert(!service.includes('if (t.id === this.activeTaskId) {\n      this.onStatus('), 'removeTask no longer blocks by bare activeTaskId');

console.log('PASS test_task_lifecycle.mjs: ' + passed + ' assertions');
