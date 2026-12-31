#!/usr/bin/env node
// R5.1: 用真实 DownloadService/DownloadStore/ResumePolicy + 假桥接验证启动调用次数、回退顺序、偏好与证据落盘。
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
const outDir = path.join(root, '.build/test_resume_service');
fs.mkdirSync(outDir, { recursive: true });
const stub = (name, body) => fs.writeFileSync(path.join(outDir, name), body);
stub('kit_ability.cjs', 'exports.common = {}; exports.wantAgent = { OperationType: { START_ABILITY: 1 }, getWantAgent: async () => ({}) };\n');
stub('kit_bg.cjs', 'exports.backgroundTaskManager = { BackgroundMode: { DATA_TRANSFER: 1 }, startBackgroundRunning: async () => {}, stopBackgroundRunning: async () => {} };\n');
stub('kit_notify.cjs', 'exports.notificationManager = { ContentType: { NOTIFICATION_CONTENT_BASIC_TEXT: 1 }, publish: async () => {}, requestEnableNotification: async () => {} };\n');
stub('kit_err.cjs', 'exports.BusinessError = class BusinessError extends Error {};\n');
stub('kit_fs.cjs', 'exports.fileIo = { accessSync: () => { throw new Error("no file"); }, unlinkSync: () => {}, statSync: () => ({ size: 0 }) };\n');
stub('PythonBridgeStub.cjs', 'exports.PythonBridge = class PythonBridge {};\n');
stub('ExportServiceStub.cjs', 'exports.ExportService = { exportFiles: async () => ({ paths: [], error: "" }) };\n');
stub('MediaServiceStub.cjs', 'exports.MediaService = { process: async () => ({}), cancel: () => {} };\n');
stub('CapabilitiesStub.cjs', 'exports.Capabilities = { mediaAudioAllowed: () => false, runtime: () => ({}), runtimeLoginSites: () => ({ sites: [] }) };\n');
stub('TaskCompatStub.cjs', 'exports.normalizePythonTaskView = () => ({ boundary: null });\n');
stub('ClipServiceStub.cjs', 'exports.ClipService = class ClipService { constructor() {} onEvent() {} closeAll() {} };\n');
stub('RuntimeCompatStub.cjs', [
  'exports.normalizePythonPollReply = (x) => x;',
  'exports.normalizePythonEvent = (x) => ({ valid: true, event: x, error: "" });',
  'exports.normalizePythonDownload = (x) => ({ valid: true, data: x, error: "" });',
  ''
].join('\n'));
const files = [
  ['services/ArtifactPolicy.ets', 'ArtifactPolicy.cjs'],
  ['services/ResumePolicy.ets', 'ResumePolicy.cjs'],
  ['services/TaskLifecycle.ets', 'TaskLifecycle.cjs'],
  ['models/DownloadTask.ets', 'DownloadTask.cjs'],
  ['stores/DownloadStore.ets', 'DownloadStore.cjs'],
  ['services/DownloadService.ets', 'DownloadService.cjs']
];
const rewrites = [
  [/require\(["']@kit\.AbilityKit["']\)/g, 'require("./kit_ability.cjs")'],
  [/require\(["']@kit\.BackgroundTasksKit["']\)/g, 'require("./kit_bg.cjs")'],
  [/require\(["']@kit\.NotificationKit["']\)/g, 'require("./kit_notify.cjs")'],
  [/require\(["']@kit\.BasicServicesKit["']\)/g, 'require("./kit_err.cjs")'],
  [/require\(["']@kit\.CoreFileKit["']\)/g, 'require("./kit_fs.cjs")'],
  [/require\(["']\.\/PythonBridge["']\)/g, 'require("./PythonBridgeStub.cjs")'],
  [/require\(["']\.\/ExportService["']\)/g, 'require("./ExportServiceStub.cjs")'],
  [/require\(["']\.\/MediaService["']\)/g, 'require("./MediaServiceStub.cjs")'],
  [/require\(["']\.\/Capabilities["']\)/g, 'require("./CapabilitiesStub.cjs")'],
  [/require\(["']\.\/TaskCompat["']\)/g, 'require("./TaskCompatStub.cjs")'],
  [/require\(["']\.\/ClipService["']\)/g, 'require("./ClipServiceStub.cjs")'],
  [/require\(["']\.\/RuntimeCompat["']\)/g, 'require("./RuntimeCompatStub.cjs")'],
  [/require\(["']\.\/ResumePolicy["']\)/g, 'require("./ResumePolicy.cjs")'],
  [/require\(["']\.\/ArtifactPolicy["']\)/g, 'require("./ArtifactPolicy.cjs")'],
  [/require\(["']\.\/TaskLifecycle["']\)/g, 'require("./TaskLifecycle.cjs")'],
  [/require\(["']\.\.\/services\/TaskCompat["']\)/g, 'require("./TaskCompatStub.cjs")'],
  [/require\(["']\.\.\/models\/DownloadTask["']\)/g, 'require("./DownloadTask.cjs")'],
  [/require\(["']\.\.\/stores\/DownloadStore["']\)/g, 'require("./DownloadStore.cjs")'],
  [/require\(["']\.\.\/models\/AppModels["']\)/g, 'require("./AppModelsStub.cjs")']
];
stub('AppModelsStub.cjs', 'module.exports = {};\n');
for (const [rel, out] of files) {
  const src = fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
  let js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  for (const [re, to] of rewrites) {
    js = js.replace(re, to);
  }
  fs.writeFileSync(path.join(outDir, out), js);
}
const { DownloadService } = require(path.join(outDir, 'DownloadService.cjs'));
const { DownloadStore } = require(path.join(outDir, 'DownloadStore.cjs'));
const { DownloadTaskState } = require(path.join(outDir, 'DownloadTask.cjs'));
let passed = 0;
const assert = (cond, msg, extra) => {
  if (!cond) {
    throw new Error('FAIL: ' + msg + (extra !== undefined ? ' :: ' + JSON.stringify(extra) : ''));
  }
  passed++;
};

class FakeBridge {
  constructor(cfg = {}) {
    this.cfg = cfg;
    this.calls = [];
    this.events = [];
  }
  resumeToken(key, choice) {
    this.calls.push({ m: 'resumeToken', key, choice });
    return { ok: true, token: 'tok-' + choice };
  }
  download(...args) {
    this.calls.push({ m: 'download', args });
    return this.cfg.downloadAck ? this.cfg.downloadAck() : { ok: true };
  }
  resumeDownload(...args) {
    this.calls.push({ m: 'resume', args });
    return this.cfg.resumeAck ? this.cfg.resumeAck() : { ok: true };
  }
  restartDownload(...args) {
    this.calls.push({ m: 'restart', args });
    return this.cfg.restartAck ? this.cfg.restartAck() : { ok: true };
  }
  poll() {
    const events = this.events;
    this.events = [];
    return { ok: true, events };
  }
  callText() { return ''; }
  cancel() { return { ok: true }; }
  pause() { this.calls.push({ m: 'pause', args: [] }); return { ok: true }; }
}

function makeTask(id, extra = {}) {
  const now = Date.now();
  return {
    id, source: 'python', state: DownloadTaskState.Queued, title: 'Target', path: '', status: '排队中',
    time: now, subs: [], contentType: 'video', filename: '', downloadedBytes: 0, totalBytes: 0,
    progress: 0, speedBps: 0, savePath: '', error: '', tempFiles: [], createdAt: now, completedAt: 0,
    paused: false, resumable: true, sourceUrl: 'https://example.test/watch?v=1', parseKey: 'parse:stale',
    optionIndex: 0, optionTag: 'same', choice: 'c-high', wantSubs: false, videoKey: 'vk-target',
    platform: 'Test', uploader: 'u', duration: 60, outDir: '/data/task-' + id, resumeToken: 'tok',
    resumeMode: 'resuming', ...extra
  };
}
function makeService(cfg, tasks) {
  const bridge = new FakeBridge(cfg);
  const store = new DownloadStore();
  for (const t of tasks) {
    store.add(makeTask(t.id, t.extra || {}));
  }
  const svc = new DownloadService(bridge, store);
  return { bridge, store, svc };
}
const callsOf = (bridge, m) => bridge.calls.filter((c) => c.m === m);

// 1) 重启排队任务：有 token 只下发恢复一次，不直接 download/restart。
{
  const { bridge, store, svc } = makeService({}, [{ id: 'a' }]);
  svc.restore();
  assert(callsOf(bridge, 'resume').length === 1, 'restore dispatches resume exactly once');
  assert(callsOf(bridge, 'restart').length === 0 && callsOf(bridge, 'download').length === 0, 'no other dispatch');
  const a = callsOf(bridge, 'resume')[0].args;
  assert(a[0] === 'tok' && a[1] === '/data/task-a' && a[2] === 'a' && a[3] === false && a[4] === 'c-high' && a[5] === 0, 'resume args keep prefs/choice/index', a);
  assert(store.get('a').state === DownloadTaskState.Resolving && store.get('a').resumeMode === 'resuming', 'resume active state');
  assert(store.get('a').wantSubs === false && store.get('a').videoKey === 'vk-target', 'saved prefs/identity persist');
}
// 2) 恢复 ack 被拒：唯一计划回落 restart 一次，带原视频标识/偏好/choice；不继续 fresh。
{
  const { bridge, store, svc } = makeService({ resumeAck: () => ({ ok: false, error: '凭据无效' }) }, [{ id: 'b' }]);
  svc.restore();
  assert(JSON.stringify(bridge.calls.filter((c) => c.m !== 'resumeToken').map((c) => c.m)) === JSON.stringify(['resume', 'restart']), 'resume rejected → exactly one restart', bridge.calls);
  const a = callsOf(bridge, 'restart')[0].args;
  assert(a[0] === 'https://example.test/watch?v=1' && a[1] === 0 && a[2] === 'same' && a[3] === false, 'restart prefs preserved', a);
  assert(a[5] === 'b' && a[6] === 'c-high', 'restart identity task/choice', a);
  assert(a[7] === 'vk-target' && a[8] === 'Target' && a[9] === 'Test' && a[10] === 'u' && a[11] === 60, 'restart identity fields', a);
  assert(store.get('b').resumeMode === 'reparse' && store.get('b').state === DownloadTaskState.Resolving, 'restart marked reparse');
  assert(callsOf(bridge, 'download').length === 0, 'no fresh download after restart');
}
// 3) restart ack 被拒：终态失败一次，不再回落 fresh；重复 poll 不产生新调用。
{
  const { bridge, store, svc } = makeService({
    resumeAck: () => ({ ok: false, error: '凭据无效' }),
    restartAck: () => ({ ok: false, error: '重新解析失败' })
  }, [{ id: 'c' }]);
  svc.restore();
  assert(JSON.stringify(bridge.calls.map((c) => c.m)) === JSON.stringify(['resume', 'restart']), 'all rejected stops after one restart');
  assert(store.get('c').state === DownloadTaskState.Failed, 'task failed once');
  svc.pollEvents();
  svc.pump();
  assert(bridge.calls.length === 2, 'no retry loop after failure', bridge.calls);
}
// 4) busy 是临时态：只调用 resume 一次，任务回到队列前部，不判失败不降级。
{
  const { bridge, store, svc } = makeService({ resumeAck: () => ({ ok: false, error: '已有任务进行中' }) }, [{ id: 'd' }]);
  svc.restore();
  assert(JSON.stringify(bridge.calls.map((c) => c.m)) === JSON.stringify(['resume']), 'busy → no fallback');
  assert(store.get('d').state === DownloadTaskState.Queued && svc.busy === false, 'busy task stays queued');
  assert(svc.queue.length === 1 && svc.queue[0] === 'd', 'busy task requeued once');
}
// 5) 恢复中异步 error(phase=resume)：handleError 只回落一次 restart；重复/迟到 resume error 被忽略。
{
  const { bridge, store, svc } = makeService({}, [{ id: 'e' }]);
  svc.restore();
  assert(callsOf(bridge, 'resume').length === 1, 'resume started');
  bridge.events.push({ event: 'error', phase: 'resume', task_id: 'e', message: '恢复凭据过期' });
  svc.pollEvents();
  assert(callsOf(bridge, 'restart').length === 1 && callsOf(bridge, 'download').length === 0, 'resume error → one restart');
  const a = callsOf(bridge, 'restart')[0].args;
  assert(a[3] === false && a[6] === 'c-high' && a[7] === 'vk-target', 'fallback keeps prefs/choice/identity', a);
  assert(store.get('e').state === DownloadTaskState.Resolving && store.get('e').resumeToken === '' && store.get('e').resumeMode === 'reparse', 'fallback state');
  bridge.events.push({ event: 'error', phase: 'resume', task_id: 'e', message: '迟到的恢复错误' });
  bridge.events.push({ event: 'error', phase: 'resume', task_id: 'e', message: '重复的恢复错误' });
  svc.pollEvents();
  assert(callsOf(bridge, 'restart').length === 1 && callsOf(bridge, 'download').length === 0, 'duplicate resume errors ignored');
  assert(store.get('e').state === DownloadTaskState.Resolving, 'task remains restarting');
}
// 6) 重新解析无法确认原视频/原档位：明确失败并提示重选，不自动重启或直下。
{
  const { bridge, store, svc } = makeService({}, [{ id: 'f' }]);
  svc.restore();
  bridge.events.push({ event: 'error', phase: 'download', task_id: 'f', message: '档位变化，请重新选择', reselect: true, reason: 'option_changed' });
  svc.pollEvents();
  const t = store.get('f');
  assert(t.state === DownloadTaskState.Failed && t.resumable === false, 'reselect fails task, not resumable', t);
  assert(t.status.indexOf('需要重新选择') >= 0 && t.status.indexOf('档位变化') >= 0, 'reselect status', t.status);
  assert(callsOf(bridge, 'restart').length === 0 && callsOf(bridge, 'download').length === 0 && callsOf(bridge, 'resume').length === 1, 'no automatic media/tier switch');
}
// 7) 迟到/重复事件：未知任务、已终态任务的 download_done/error/progress 均不改变状态。
{
  const { bridge, store, svc } = makeService({}, [
    { id: 'done', extra: { state: DownloadTaskState.Completed, progress: 100, path: '/a.mp4', parseKey: 'parse:done' } }
  ]);
  svc.restore();
  bridge.events.push({ event: 'progress', task_id: 'ghost', done: 5, total: 10, speed: 1, stage: 'x' });
  bridge.events.push({ event: 'error', phase: 'download', task_id: 'ghost', message: '迟到失败' });
  bridge.events.push({ event: 'download_done', task_id: 'ghost', data: { files: ['/x'], cancelled: true } });
  bridge.events.push({ event: 'progress', task_id: 'done', done: 5, total: 10, speed: 1, stage: '迟到进度' });
  bridge.events.push({ event: 'download_done', task_id: 'done', data: { files: ['/b.mp4'] } });
  bridge.events.push({ event: 'error', phase: 'download', task_id: 'done', message: '迟到失败' });
  svc.pollEvents();
  assert(store.count() === 1 && store.get('done').state === DownloadTaskState.Completed && store.get('done').path === '/a.mp4', 'stale events ignored');
  assert(store.get('done').progress === 100, 'late progress ignored');
}
// 8) 成功下载：resumeMode 采用桥接证据而非任务旧 'resuming'；取消/失败明确落盘。
{
  const { bridge, store, svc } = makeService({}, [{ id: 'g' }]);
  svc.restore();
  bridge.events.push({ event: 'download_done', task_id: 'g', data: {
    key: 'parse:g', index: 0, choice: 'c-high', files: ['/g.mp4'], task_dir: '/data/task-g',
    cancelled: false, resumed: true, resumeMode: 'resumed_bytes'
  } });
  svc.pollEvents();
  await new Promise((r) => setTimeout(r, 0));
  assert(store.get('g').resumeMode === 'resumed_bytes', 'real resume evidence persisted', store.get('g').resumeMode);
  assert(store.get('g').path === '/g.mp4', 'download done');
  // 取消事件
  const c = makeService({}, [{ id: 'h' }]);
  c.svc.restore();
  c.bridge.events.push({ event: 'download_done', task_id: 'h', data: { cancelled: true, error: '已取消', resumeMode: 'cancelled', resumed: false } });
  c.svc.pollEvents();
  await new Promise((r) => setTimeout(r, 0));
  assert(c.store.get('h').state === DownloadTaskState.Cancelled && c.store.get('h').resumeMode === 'cancelled', 'cancel distinguished');
  // 失败事件
  const f = makeService({}, [{ id: 'i' }]);
  f.svc.restore();
  f.bridge.events.push({ event: 'error', phase: 'resume', task_id: 'i', message: '凭据过期' });
  f.bridge.events.push({ event: 'error', phase: 'download', task_id: 'i', message: '下载失败' });
  f.svc.pollEvents();
  assert(f.store.get('i').state === DownloadTaskState.Failed && f.store.get('i').resumeMode === 'failed', 'failure distinguished');
}
// 9) 新任务入队：保存 wantSubs/视频标识，并立即用保存后的偏好下发一次。
{
  const { bridge, store, svc } = makeService({}, []);
  svc.wantSubs = false;
  const id = svc.enqueue({
    key: 'parse:new', video_key: 'vk-new', title: 'New', platform: 'Test', uploader: 'u', duration: 12,
    url: 'https://example.test/new', options: [{ choice: 'c-new', tag: 'hd', kind: 'video' }]
  }, 0, '');
  assert(id.length > 0, 'enqueued');
  const t = store.get(id);
  assert(t.wantSubs === false && t.videoKey === 'vk-new' && t.platform === 'Test' && t.uploader === 'u' && t.duration === 12, 'enqueue saved prefs/identity', t);
  assert(callsOf(bridge, 'download').length === 1 && callsOf(bridge, 'download')[0].args[2] === false, 'download uses saved wantSubs');
  assert(t.state === DownloadTaskState.Queued && t.resumeMode === 'fresh', 'fresh task active');
}
// 10) 已完成任务的进度/完成事件不重复触发下载结果；服务终态边界保持。
{
  const { bridge, store, svc } = makeService({}, [{ id: 'j' }]);
  svc.restore();
  bridge.events.push({ event: 'download_done', task_id: 'j', data: { key: 'parse:j', index: 0, choice: 'c-high', files: [], error: '模拟失败' } });
  svc.pollEvents();
  assert(store.get('j').state === DownloadTaskState.Failed && store.get('j').resumeMode === 'failed', 'error result marked failed');
}
// 11) R6：图文选图随任务保存并传给 bridge；仅 Wi-Fi 阻断期间不启动，恢复后自动调度。
{
  const { bridge, store, svc } = makeService({}, []);
  svc.setNetworkBlocked(true, '等待 Wi-Fi');
  const id = svc.enqueue({
    key: 'parse:g', title: 'Gallery', platform: 'Test', url: 'https://example.test/g',
    options: [{ choice: 'c-gal', tag: '图文', kind: 'gallery' }],
    vd_gallery: [{ url: 'https://img.test/1.jpg', thumb: '', ext: 'jpg', live: false, width: 100, height: 100 }]
  }, 0, '', '1,3');
  const t = store.get(id);
  assert(t.pick === '1,3' && t.contentType === 'gallery', 'gallery pick/contentType saved', t);
  assert(callsOf(bridge, 'download').length === 0 && t.state === DownloadTaskState.Queued, 'network block queues without start');
  svc.setNetworkBlocked(false, '');
  const d = callsOf(bridge, 'download');
  assert(d.length === 1 && d[0].args[7] === '1,3', 'pick passed to bridge download', d);
  assert(svc.busy === true && store.get(id).state === DownloadTaskState.Queued, 'queued task starts after Wi-Fi returns');
}
{
  const { bridge, store, svc } = makeService({}, [{ id: 'r', extra: { pick: '2,4', resumeMode: 'reparse', resumeToken: '' } }]);
  svc.restore();
  const r = callsOf(bridge, 'restart');
  assert(r.length === 1 && r[0].args[12] === '2,4', 'pick passed to restartDownload', r);
  assert(store.get('r').state === DownloadTaskState.Resolving, 'restart task started');
}
// 12) H03/H04：A 手动暂停、B 运行；断网只自动暂停 B，恢复只继续 B，并保留任务级原因。
{
  const { bridge, store, svc } = makeService({}, [
    { id: 'A', extra: { state: DownloadTaskState.Paused, paused: true, autoPaused: false, pauseReason: 'user' } },
    { id: 'B', extra: { createdAt: Date.now() + 1, resumeMode: 'fresh', resumeToken: 'tok' } }
  ]);
  svc.restore();
  assert(svc.busy && svc.activeTaskId === 'B', 'B active before network loss', svc.activeTaskId);
  svc.setNetworkBlocked(true, '等待 Wi-Fi / 有线');
  assert(callsOf(bridge, 'pause').length === 1, 'active B paused through bridge');
  bridge.events.push({ event: 'paused', task_id: 'B', data: { task_dir: '/data/task-B', key: 'parse:stale', index: 0, choice: 'c-high' } });
  svc.pollEvents();
  const bPaused = store.get('B');
  assert(bPaused.state === DownloadTaskState.Paused && bPaused.autoPaused === true && bPaused.pauseReason === 'network', 'B network reason persisted', bPaused);
  assert(store.get('A').pauseReason === 'user' && store.get('A').state === DownloadTaskState.Paused, 'A manual pause untouched');
  svc.setNetworkBlocked(false, '');
  assert(callsOf(bridge, 'resume').length === 1 && callsOf(bridge, 'resume')[0].args[2] === 'B', 'only B auto resumed', callsOf(bridge, 'resume'));
  assert(store.get('A').state === DownloadTaskState.Paused && store.get('A').pauseReason === 'user', 'A remains manually paused');
  assert(store.get('B').autoPaused === false && store.get('B').pauseReason === '', 'B reason cleared on resume');
}
// 13) H04：受限期间手动继续/全部继续不产生请求；清除限制后可继续。
{
  const { bridge, store, svc } = makeService({}, [
    { id: 'C', extra: { state: DownloadTaskState.Paused, paused: true, pauseReason: 'user' } }
  ]);
  svc.setNetworkBlocked(true, '等待 Wi-Fi / 有线');
  svc.resumeTask('C');
  svc.resumeAll();
  assert(callsOf(bridge, 'resume').length === 0 && store.get('C').state === DownloadTaskState.Paused, 'blocked resume rejected');
  svc.setNetworkBlocked(false, '');
  svc.resumeTask('C');
  assert(callsOf(bridge, 'download').length === 1 && callsOf(bridge, 'download')[0].args[4] === 'C', 'resume works after unblock', bridge.calls);
}
console.log('PASS test_resume_service: ' + passed + ' assertions');
