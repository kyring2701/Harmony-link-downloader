#!/usr/bin/env node
// 能力检测、Provider/设置描述与 Python/Go 任务状态映射单测（DevEco TypeScript 转译后在 Node 执行）。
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
const outDir = path.join(root, '.build/test_compat');
fs.mkdirSync(outDir, { recursive: true });
const rewrite = (code) => code
  .replace(/require\("\.\.\/models\/AppModels"\)/g, 'require("./AppModels.cjs")')
  .replace(/require\("\.\.\/models\/PanModels"\)/g, 'require("./PanModels.cjs")')
  .replace(/require\("\.\.\/models\/DownloadTask"\)/g, 'require("./DownloadTask.cjs")')
  .replace(/require\("\.\.\/services\/TaskCompat"\)/g, 'require("./TaskCompat.cjs")')
  .replace(/require\("\.\.\/generated\/Capabilities"\)/g, 'require("./CapabilitiesGen.cjs")');
const files = [
  ['models/AppModels.ets', 'AppModels.cjs'], ['models/PanModels.ets', 'PanModels.cjs'],
  ['models/DownloadTask.ets', 'DownloadTask.cjs'], ['services/TaskCompat.ets', 'TaskCompat.cjs'],
  ['generated/Capabilities.ets', 'CapabilitiesGen.cjs'], ['services/Capabilities.ets', 'Capabilities.cjs'],
  ['stores/DownloadStore.ets', 'DownloadStore.cjs']
];
for (const [rel, out] of files) {
  const src = fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
  const js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  fs.writeFileSync(path.join(outDir, out), rewrite(js));
}
const { Capabilities } = require(path.join(outDir, 'Capabilities.cjs'));
const { normalizePanTask, mapGoTaskState, mapPythonTaskState, mediaFormatOfFile } = require(path.join(outDir, 'TaskCompat.cjs'));
const { DownloadStore, DOWNLOAD_STORE_SCHEMA_VERSION } = require(path.join(outDir, 'DownloadStore.cjs'));
const { DownloadTaskState } = require(path.join(outDir, 'DownloadTask.cjs'));

let passed = 0;
function assert(cond, msg) { if (!cond) throw new Error('ASSERT: ' + msg); passed++; }

// 1) 能力清单五维与保守回退
assert(Capabilities.manifest().schemaVersion === 1, 'manifest schemaVersion');
assert(Capabilities.pythonReady(true, '') === true, 'python ready');
assert(Capabilities.pythonReady(false, '') === false, 'python not ready');
assert(Capabilities.pythonReady(true, 'init failed') === false, 'python init error');
assert(Capabilities.capabilityAllowed('python', 'collections') === true, 'python collections allowed');
assert(Capabilities.capabilityAllowed('python', 'comments') === false, 'comments not integrated');
const unknownCap = Capabilities.capability('go', 'noSuchCapability');
assert(unknownCap.interface === false && unknownCap.allowed === false, 'unknown capability conservative false');
assert(Capabilities.capabilityAllowed('go', 'dynamicRateLimit') === true, 'go speed extension available in manifest');
assert(Capabilities.goCommandSupported('ping', null) === true, 'old engine baseline ping');
assert(Capabilities.goCommandSupported('setSpeedBudget', null) === false, 'old engine lacks extension degrades');
assert(Capabilities.goCommandSupported('setSpeedBudget', ['ping', 'setSpeedBudget']) === true, 'runtime methods include extension');
assert(Capabilities.goCommandSupported('ping', []) === false, 'runtime methods restrict');
assert(Capabilities.goCommandSupported('noSuchCommand', null) === false, 'unknown go command false');
assert(Capabilities.goAvailable('1.1.0', null) === true, 'go available old engine');
assert(Capabilities.goAvailable('', null) === false, 'go version missing false');
assert(Capabilities.capabilityAllowed('python', 'dynamicRateLimit') === true, 'python rate limit');

// 2) Provider 开放策略与暂缓
assert(Capabilities.providerAllowed('baidu') === true, 'baidu allowed');
assert(Capabilities.providerAllowed('quark') === true, 'quark allowed');
assert(Capabilities.providerAllowed('telegram') === false, 'telegram deferred');
assert(Capabilities.providerAllowed('uc') === false, 'uc deferred');
assert(Capabilities.providerAllowed('xunlei') === false, 'xunlei deferred');
assert(Capabilities.providerAllowed('unknownNewProvider') === false, 'unknown provider closed');
assert(Capabilities.provider('unknownNewProvider') === null, 'unknown provider descriptor null');
assert(Capabilities.providerAllowed('') === false, 'empty provider closed');
assert(Capabilities.providerLoginMethodAllowed('quark', 'qr') === true, 'quark qr login');
assert(Capabilities.providerLoginMethodAllowed('quark', 'nope') === false, 'quark unknown login method');
assert(Capabilities.providerLoginMethodAllowed('telegram', 'qr') === false, 'telegram login closed');
const p = Capabilities.provider('baidu');
assert(p !== null && p.batch === true && p.iconFallback === 'cloud' && p.minEngineVersion === '1.1.0', 'baidu descriptor');

// 3) 轻量设置描述类型/范围/能力
assert(Capabilities.settingAccepts('connections', 8) === true, 'connections 8');
assert(Capabilities.settingAccepts('connections', 16) === true, 'connections 16');
assert(Capabilities.settingAccepts('connections', 7) === false, 'connections invalid option');
assert(Capabilities.settingAccepts('connections', '8') === false, 'connections type mismatch');
assert(Capabilities.settingAccepts('codecPref', 'compat') === true, 'codecPref enum valid');
assert(Capabilities.settingAccepts('codecPref', 'weird') === false, 'codecPref enum invalid');
assert(Capabilities.settingAccepts('showHdr', false) === true, 'showHdr bool');
assert(Capabilities.settingAccepts('showHdr', 'false') === false, 'showHdr type mismatch');
assert(Capabilities.settingAccepts('speedLimitKB', 0) === true, 'speedLimit 0');
assert(Capabilities.settingAccepts('speedLimitKB', 1048576) === true, 'speedLimit max');
assert(Capabilities.settingAccepts('speedLimitKB', -1) === false, 'speedLimit below min');
assert(Capabilities.settingAccepts('speedLimitKB', 1048577) === false, 'speedLimit above max');
assert(Capabilities.settingAccepts('saveDir', '') === true, 'saveDir text');
assert(Capabilities.settingAccepts('saveDir', 5) === false, 'saveDir type mismatch');
assert(Capabilities.settingAccepts('unknown', true) === false, 'unknown setting false');
assert(Capabilities.setting('connections').default === 8, 'connections default');
assert(Capabilities.setting('showHdr').type === 'boolean', 'setting descriptor type');

// 4) Python/Go 状态与边界映射
assert(mapPythonTaskState('downloading', '') === DownloadTaskState.Downloading, 'python downloading');
assert(mapPythonTaskState(undefined, '下载中 50%') === DownloadTaskState.Downloading, 'python status text');
assert(mapPythonTaskState(undefined, '下载失败: 404') === DownloadTaskState.Failed, 'python status failure');
assert(mapPythonTaskState(undefined, '已取消') === DownloadTaskState.Cancelled, 'python status cancelled');
assert(mapPythonTaskState('completed', '') === DownloadTaskState.Completed, 'python completed');
assert(mapGoTaskState('queued') === DownloadTaskState.Queued, 'go queued');
assert(mapGoTaskState('running') === DownloadTaskState.Downloading, 'go running');
assert(mapGoTaskState('paused') === DownloadTaskState.Paused, 'go paused');
assert(mapGoTaskState('completed') === DownloadTaskState.Completed, 'go completed');
assert(mapGoTaskState('failed') === DownloadTaskState.Failed, 'go failed');
assert(mapGoTaskState('canceled') === DownloadTaskState.Cancelled, 'go canceled alias');
assert(mediaFormatOfFile('a/b/clip.MKV') === 'mkv', 'media format extension lower');

const raw = {
  id: 'g1', provider: 'baidu', name: 'clip', saveDir: '/s', filePath: '', size: 1000, downloaded: 250,
  status: 'running', phase: 'download', error: '', speed: 10, eta: 5, conns: 4, createdAt: 1,
  finishedAt: 0, retryAt: 0, verified: '', outputs: [{ relative: 'dir/a.mp4', size: 10 }],
  unknownFutureField: { keep: true }
};
const norm = normalizePanTask(raw);
assert(norm.valid && norm.task !== null && norm.boundary !== null, 'go task valid');
assert(norm.boundary.progress === 25, 'go task progress');
assert(norm.boundary.files.length === 1 && norm.boundary.files[0].name === 'a.mp4', 'go task files');
assert(norm.boundary.mediaFormat === 'mp4', 'go task media format');
assert(norm.boundary.state === DownloadTaskState.Downloading, 'go boundary state');
assert(norm.boundary.retryable === false && norm.boundary.needsLogin === false, 'running flags');
assert(norm.task.unknownFutureField !== undefined, 'unknown optional field preserved');
assert(normalizePanTask({ ...raw, id: '' }).valid === false, 'missing id invalid');
assert(normalizePanTask({ ...raw, status: undefined }).errors.join(',').indexOf('status') >= 0, 'missing status invalid');
assert(normalizePanTask({ ...raw, provider: 3 }).valid === false, 'provider type change invalid');
assert(normalizePanTask(null).valid === false, 'null task invalid');
const wrongSize = normalizePanTask({ ...raw, size: '1000', downloaded: 0 });
assert(wrongSize.valid === true && wrongSize.task.size === 0 && wrongSize.task.downloaded === 0, 'optional wrong types safe default');
const unknownStatus = normalizePanTask({ ...raw, status: 'future_state' });
assert(unknownStatus.valid === true && unknownStatus.boundary.state === DownloadTaskState.Created && unknownStatus.boundary.warnings.length === 1, 'unknown status warning conservative');
const cancelled = normalizePanTask({ ...raw, status: 'canceled' });
assert(cancelled.task.status === 'cancelled' && cancelled.boundary.state === DownloadTaskState.Cancelled, 'canceled canonical');
const failedLogin = normalizePanTask({ ...raw, status: 'failed', needLogin: true, code: 'login_expired' });
assert(failedLogin.boundary.needsLogin === true && failedLogin.boundary.retryable === false, 'login failure classification');
const failedRetry = normalizePanTask({ ...raw, status: 'failed', retryAt: 123, size: 0, downloaded: 0 });
assert(failedRetry.boundary.retryable === true && failedRetry.boundary.retryAt === 123 && failedRetry.boundary.progress === 0, 'failed retry classification');
const done = normalizePanTask({ ...raw, status: 'completed', size: 0, downloaded: 0, outputs: undefined });
assert(done.boundary.progress === 100 && done.boundary.files.length === 0, 'completed progress no size');

// 5) 旧版持久化数据迁移、幂等、未知较新版本保护
const legacyTask = {
  id: 'p1', source: 'python', state: 'downloading', title: 'old task', path: '', status: '下载中',
  time: 100, subs: [], contentType: 'video', filename: '', downloadedBytes: 5, totalBytes: 10, progress: 50,
  speedBps: 0, savePath: '', error: '', tempFiles: [], createdAt: 100, completedAt: 0, paused: false,
  resumable: true, sourceUrl: 'https://example.invalid/v', parseKey: 'k', optionIndex: 0, optionTag: '',
  choice: '', outDir: '', extraLegacyField: 'keep-me'
};
const legacyText = JSON.stringify([legacyTask]);
const store = new DownloadStore();
const loaded = store.load(legacyText);
assert(loaded.length === 1 && loaded[0].title === 'old task', 'legacy task loaded');
assert(loaded[0].state === DownloadTaskState.Downloading, 'legacy state preserved');
assert(loaded[0].sourceUrl === 'https://example.invalid/v' && loaded[0].resumable === true && loaded[0].parseKey === 'k', 'legacy known fields preserved');
assert(store.migrationSourceVersion() === 1, 'legacy source version 1');
const migrated1 = store.migrate(legacyText);
const env = JSON.parse(migrated1);
assert(env.schemaVersion === DOWNLOAD_STORE_SCHEMA_VERSION && Array.isArray(env.tasks) && env.tasks.length === 1, 'migrated envelope v2');
assert(env.tasks[0].title === 'old task' && env.tasks[0].sourceUrl === 'https://example.invalid/v', 'migration preserves task fields');
assert(store.migrate(migrated1) === migrated1, 'migration idempotent');
const store2 = new DownloadStore();
const loaded2 = store2.load(migrated1);
assert(loaded2.length === 1 && loaded2[0].id === 'p1', 'v2 envelope reload');
assert(JSON.parse(store2.serialize()).schemaVersion === 2, 'serialize v2');
const v3 = JSON.stringify({ schemaVersion: 99, tasks: [], future: 'x' });
const store3 = new DownloadStore();
assert(store3.load(v3).length === 0, 'newer version not interpreted');
assert(store3.isPreservingUnknownData() === true, 'newer version preserved flag');
assert(store3.serialize() === v3, 'newer version raw preserved');
assert(store3.migrate(v3) === v3, 'newer version migrate untouched');
const corrupt = '{not json';
const store4 = new DownloadStore();
assert(store4.load(corrupt).length === 0 && store4.serialize() === corrupt, 'corrupt text preserved recoverably');
// 旧任务经过一次写入后重新加载保持幂等
const store5 = new DownloadStore();
store5.load(legacyText);
const saved = store5.serialize();
const store6 = new DownloadStore();
store6.load(saved);
assert(store6.serialize() === saved, 'save/reload stable');

console.log('PASS test_compat: ' + passed + ' assertions');
