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
  .replace(/require\("\.\.\/generated\/Capabilities"\)/g, 'require("./CapabilitiesGen.cjs")')
  .replace(/require\("\.\/Capabilities"\)/g, 'require("./Capabilities.cjs")')
  .replace(/require\("\.\/TaskCompat"\)/g, 'require("./TaskCompat.cjs")');
const files = [
  ['models/AppModels.ets', 'AppModels.cjs'], ['models/PanModels.ets', 'PanModels.cjs'],
  ['models/DownloadTask.ets', 'DownloadTask.cjs'], ['services/TaskCompat.ets', 'TaskCompat.cjs'],
  ['generated/Capabilities.ets', 'CapabilitiesGen.cjs'], ['services/Capabilities.ets', 'Capabilities.cjs'],
  ['services/RuntimeCompat.ets', 'RuntimeCompat.cjs'], ['services/VideoFormatPolicy.ets', 'VideoFormatPolicy.cjs'],
  ['stores/DownloadStore.ets', 'DownloadStore.cjs'],
  ['services/SiteLoginService.ets', 'SiteLoginService.cjs'],
  ['services/ContentService.ets', 'ContentService.cjs']
];
for (const [rel, out] of files) {
  const src = fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
  const js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  fs.writeFileSync(path.join(outDir, out), rewrite(js));
}
const { Capabilities } = require(path.join(outDir, 'Capabilities.cjs'));
const { normalizePanTask, mapGoTaskState, mapPythonTaskState, mediaFormatOfFile, shouldAcceptGoProgress } = require(path.join(outDir, 'TaskCompat.cjs'));
const {
  normalizePythonParse, normalizePythonEvent, normalizePanAccounts, normalizePanDetect,
  normalizePanTasksData, normalizePanSettings
} = require(path.join(outDir, 'RuntimeCompat.cjs'));
const { pickDefaultFormat, formatOptionLabel } = require(path.join(outDir, 'VideoFormatPolicy.cjs'));
const { DownloadStore, DOWNLOAD_STORE_SCHEMA_VERSION } = require(path.join(outDir, 'DownloadStore.cjs'));
const { DownloadTaskState, isTerminalState, shouldAcceptDownloadProgress } = require(path.join(outDir, 'DownloadTask.cjs'));
const { SiteLoginService, SITE_LOGIN_SPECS } = require(path.join(outDir, 'SiteLoginService.cjs'));
const { ContentService } = require(path.join(outDir, 'ContentService.cjs'));

let passed = 0;
function assert(cond, msg) { if (!cond) throw new Error('ASSERT: ' + msg); passed++; }

// 1) 能力清单五维与保守回退
assert(Capabilities.manifest().schemaVersion === 1, 'manifest schemaVersion');
assert(Capabilities.pythonReady(true, '') === true, 'python ready');
assert(Capabilities.pythonReady(false, '') === false, 'python not ready');
assert(Capabilities.pythonReady(true, 'init failed') === false, 'python init error');
assert(Capabilities.capabilityAllowed('python', 'collections') === true, 'python collections allowed');
assert(Capabilities.capabilityAllowed('python', 'comments') === true, 'comments integrated');
assert(Capabilities.capabilityAllowed('python', 'login') === true, 'site login integrated');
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

// 1b) 站点登录与评论业务纯逻辑
assert(SITE_LOGIN_SPECS.length === 3, 'three site login specs');
assert(SiteLoginService.hostAllowed('https://yuanbao.tencent.com/chat', 'tencent.com') === true, 'yuanbao host allowed');
assert(SiteLoginService.hostAllowed('https://evil.example.com/?tencent.com', 'tencent.com') === false, 'lookalike host rejected');
assert(SiteLoginService.hostAllowed('https://eviltencent.com/', 'tencent.com') === false, 'suffix confusion rejected');
assert(SiteLoginService.hostAllowed('http://www.pixiv.net/', 'pixiv.net') === false, 'non-https rejected');
assert(SiteLoginService.hostAllowedForKind('https://accounts.pixiv.net/auth', 'site:pixiv.net') === true, 'site kind allowed');
const cookies = JSON.parse(SiteLoginService.buildCookiesJson(SITE_LOGIN_SPECS[0], ['a=1; b=2', 'b=3; c=x=y']));
assert(cookies['tencent.com'].a === '1' && cookies['tencent.com'].b === '3' && cookies['tencent.com'].c === 'x=y', 'cookie headers merged');
assert(ContentService.commentsSupported('https://www.bilibili.com/video/BV1xx') === true, 'bilibili comments supported');
assert(ContentService.commentsSupported('https://www.youtube.com/watch?v=x') === true, 'youtube comments supported');
assert(ContentService.commentsSupported('https://example.com/v') === false, 'unknown site comments unsupported');
const cfiles = ContentService.resultFiles({ out_dir: '/o/x', files: { html: 'a.html', xlsx: 'b.xlsx' } });
assert(cfiles.length === 2 && cfiles[0].path === '/o/x/a.html' && cfiles[1].format === 'xlsx', 'comment result files mapped');
assert(ContentService.progressText({ phase: '主评论', main: 3, main_total: 10, sub: 2, media: 1, media_total: 4 }).includes('主评论 3/10'), 'comment progress text');
assert(ContentService.defaultOptions().formats[0] === 'html', 'default comment export format');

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


// 6) A–L 运行时协议兼容与能力驱动业务
// A. 旧协议缺少可选字段
const oldParse = normalizePythonParse({ options: [{ label: '720P', res: 720 }] });
assert(oldParse.valid && oldParse.error === '' && oldParse.data !== null, 'A old parse valid');
assert(oldParse.data.title === '未命名' && oldParse.data.subs.length === 0 && oldParse.data.options.length === 1, 'A missing optional fields defaulted');
assert(oldParse.data.options[0].label === '720P' && formatOptionLabel(oldParse.data.options[0], 0) === '720P', 'A old option shown');
assert(pickDefaultFormat(oldParse.data, 720, false, 'best').index === 0, 'A old option selectable');
const oldEvent = normalizePythonEvent({ event: 'progress', data: { task_id: 'p1', done: 5, total: 10 } });
assert(oldEvent.valid && oldEvent.event.event === 'progress', 'A old event valid');

// B. 新协议增加未知字段
const newParse = normalizePythonParse({
  key: 'k1', title: 'new', options: [
    { kind: 'video', label: '1080P', res: 1080, futureQuality: 'hdr10' },
    { kind: 'hologram', label: '未来格式', future: true }
  ], unknownTopLevel: { a: 1 }
});
assert(newParse.valid && newParse.data !== null && newParse.data.options.length === 2, 'B unknown fields tolerated');
assert(newParse.data.options[1].kind === 'hologram' && formatOptionLabel(newParse.data.options[1], 1) === '未来格式', 'B unknown option kind shown');
const subEvent = normalizePythonEvent({ event: 'download_done', data: { title: 't', subs: [{ path: '/s/a.srt', title: '中文字幕' }] } });
assert(subEvent.valid && subEvent.event.data.subFiles.length === 1 && subEvent.event.data.subFiles[0].name === '中文字幕', 'A download subtitles mapped safely');
const newEvent = normalizePythonEvent({ event: 'future_event', extra: 'x', data: { keep: true } });
assert(newEvent.valid && newEvent.event.event === 'future_event', 'B unknown event tolerated');

// C. 新增清晰度正确展示
const highParse = normalizePythonParse({ key: 'k2', title: '4k', options: [
  { kind: 'video', label: '2160P', res: 2160 }, { kind: 'video', label: '1080P', res: 1080 }
]});
assert(highParse.valid && formatOptionLabel(highParse.data.options[0], 0) === '2160P', 'C new resolution shown');
assert(pickDefaultFormat(highParse.data, 2160, false, 'best').index === 0, 'C new resolution picked on demand');
assert(pickDefaultFormat(highParse.data, 1080, false, 'best').index === 1, 'C policy picks available lower option');
const audioParse = normalizePythonParse({ key: 'k3', title: 'audio', options: [
  { kind: 'audio', label: 'FLAC 无损', res: 0 }, { kind: 'audio', label: '128K', res: 0 }
]});
assert(audioParse.valid && pickDefaultFormat(audioParse.data, 1080, true, 'best').index === 0, 'C audio best quality');
assert(pickDefaultFormat(audioParse.data, 1080, true, 'compact').index === 1, 'C audio compact quality');

// D. 新增普通格式正确展示与选择
const fmtParse = normalizePythonParse({ key: 'k4', title: 'fmt', options: [
  { kind: 'video', label: 'AV1 1080P', res: 1080 }, { kind: 'image', label: '封面', res: 0 }
]});
assert(fmtParse.valid && formatOptionLabel(fmtParse.data.options[0], 0) === 'AV1 1080P', 'D new format shown');
assert(pickDefaultFormat(fmtParse.data, 1080, false, 'best').index === 0, 'D new format picked');
const noLabelParse = normalizePythonParse({ key: 'k5', title: 'tag', options: [{ tag: 'H265', res: 720 }] });
assert(noLabelParse.valid && formatOptionLabel(noLabelParse.data.options[0], 0) === 'H265', 'D missing label falls back to tag');

// E. 已支持类型 Provider 正确映射
const accRes = normalizePanAccounts([
  { provider: 'baidu', loggedIn: true, canLogin: true, nickname: 'n' },
  { provider: 'quark', canLogin: true }, { provider: 'uc', canLogin: true }
]);
assert(accRes.valid && accRes.accounts.length === 2 && accRes.warnings.length === 1, 'E allowed providers mapped, deferred hidden');
assert(accRes.accounts[0].providerName === '百度网盘' && accRes.accounts[0].canLogin === true, 'E provider name/login from manifest');
assert(accRes.accounts[1].providerName === '夸克网盘', 'E quark mapped');
const det = normalizePanDetect({ shares: [
  { provider: 'quark', url: 'https://pan.quark.cn/s/x' },
  { provider: 'uc', url: 'https://drive.uc.cn/s/y' },
  { provider: 'unknownNew', url: 'https://example.invalid/z' }
]});
assert(det.shares.length === 1 && det.shares[0].provider === 'quark', 'F unsupported provider degraded in detect');
assert(normalizePanAccounts([{ provider: 'unknownNew' }, { provider: 'telegram' }]).accounts.length === 0, 'F unknown/deferred accounts hidden');

// G/H. 能力开关驱动 UI 策略（运行时克隆，不改生成清单）
const originalManifest = Capabilities.cached;
try {
  const m = JSON.parse(JSON.stringify(originalManifest));
  m.engines.python.capabilities.hdr.allowed = false;
  m.engines.python.capabilities.mediaAudio.interface = false;
  m.engines.python.capabilities.parse.allowed = false;
  m.providers.find((p) => p.id === 'baidu').allowed = false;
  m.providers.push({ id: 'newdrive', name: '新网盘', iconFallback: 'drive', loginMethods: ['cookie'], directory: true, batch: true, resume: true, share: true, minEngineVersion: '1.1.0', deferred: false, deferReason: '', allowed: true, autoOpen: false });
  m.providers.find((p) => p.id === 'telegram').allowed = true; // 暂缓标记仍优先
  Capabilities.cached = m;
  assert(Capabilities.settingAvailable('showHdr') === false, 'G disabled setting hidden');
  assert(Capabilities.settingOptions('showHdr').length === 0, 'G disabled setting has no options');
  assert(Capabilities.mediaAudioAllowed() === false, 'G disabled media audio no entry');
  assert(Capabilities.taskActionAllowed('python', 'pause') === false, 'G disabled python action no entry');
  assert(Capabilities.taskActionAllowed('python', 'cancel') === false, 'G disabled python cancel no entry');
  assert(Capabilities.providerAllowed('newdrive') === true, 'E allowed new provider opened explicitly');
  assert(Capabilities.providerAllowed('baidu') === false, 'G disabled provider hidden');
  assert(Capabilities.providerAllowed('telegram') === false, 'G deferred provider stays closed even if allowed flag set');
  assert(Capabilities.shareProviderNames().includes('新网盘') && !Capabilities.shareProviderNames().includes('百度网盘'), 'E dynamic provider names');
  assert(Capabilities.providerLoginSummary().includes('新网盘（凭证粘贴）'), 'E dynamic login summary');
  assert(Capabilities.providerLoginButtonLabel('pan123', false, false) === '登录', 'E cookie-only login button');
  assert(Capabilities.providerFallbackLabel('pan123') === '粘贴登录凭证', 'E cookie-only fallback label');
  assert(normalizePanAccounts([{ provider: 'newdrive', canLogin: true }]).accounts.length === 1, 'E new provider account mapped');
  m.engines.go.available = false;
  Capabilities.cached = m;
  assert(Capabilities.goAvailable('1.1.0', null) === false, 'H go unavailable');
  assert(Capabilities.taskActionAllowed('go', 'pause') === false, 'H go action hidden');
  assert(Capabilities.goCommandSupported('ping', null) === false, 'H go command disabled');
  assert(normalizePythonParse({ key: 'kh', title: '普通视频', options: [{ kind: 'video', label: '720P', res: 720 }] }).valid, 'H python video works without go');
  assert(pickDefaultFormat(highParse.data, 720, false, 'best').index >= 0, 'H video selection works without go');
} finally {
  Capabilities.cached = originalManifest;
}
assert(Capabilities.settingAvailable('showHdr') === true && Capabilities.goAvailable('1.1.0', null) === true, 'G/H manifest restored');

// I. 未知任务状态不丢数据、未知字段保留
const unknownTasks = normalizePanTasksData({ updated: [
  { ...raw, id: 'u1', status: 'future_state', futureField: 'keep' }
], removed: ['gone', 7] });
assert(unknownTasks.valid && unknownTasks.updated.length === 1 && unknownTasks.updated[0].id === 'u1', 'I unknown status task kept');
assert(unknownTasks.updated[0].futureField === 'keep', 'I unknown field kept');
assert(unknownTasks.warnings.length >= 1 && unknownTasks.removed.length === 1, 'I unknown status warned and removed filtered');

// J. 旧任务迁移与重复启动幂等
const storeJ = new DownloadStore();
const firstJ = storeJ.migrate(legacyText);
const secondJ = storeJ.migrate(firstJ);
assert(secondJ === firstJ, 'J repeated migrate stable');
const storeJ2 = new DownloadStore();
const reloadedJ = storeJ2.load(secondJ);
assert(reloadedJ.length === 1 && reloadedJ[0].id === 'p1' && storeJ2.serialize() === secondJ, 'J restart keeps data');

// K. 不兼容协议明确报错
const badParseNull = normalizePythonParse(null);
assert(badParseNull.valid === false && badParseNull.error.includes('返回值必须是对象'), 'K null parse explicit error');
const badParseOpts = normalizePythonParse({ options: '1080p' });
assert(badParseOpts.valid === false && badParseOpts.error.includes('options 必须是数组'), 'K options type error explicit');
const badParseOption = normalizePythonParse({ options: ['not-object'] });
assert(badParseOption.valid === false && badParseOption.error.includes('必须是对象'), 'K option item error explicit');
const badEvent = normalizePythonEvent({ event: 'progress', done: '5' });
assert(badEvent.valid === false && badEvent.error.includes('done'), 'K event numeric type error explicit');
const badEventNoName = normalizePythonEvent({ data: {} });
assert(badEventNoName.valid === false && badEventNoName.error.includes('缺少 event'), 'K event missing name explicit');
let settingsThrew = false;
try {
  normalizePanSettings({ maxConcurrent: 'two' });
} catch (e) {
  settingsThrew = String(e.message).includes('网盘设置协议不兼容');
}
assert(settingsThrew, 'K pan settings incompatible type explicit');

// L. 终态/暂停任务不被迟到进度覆盖
for (const terminal of [DownloadTaskState.Completed, DownloadTaskState.Failed, DownloadTaskState.Cancelled]) {
  assert(isTerminalState(terminal) === true, 'L terminal detected');
  assert(shouldAcceptDownloadProgress(terminal) === false, 'L terminal rejects late progress');
}
assert(shouldAcceptDownloadProgress(DownloadTaskState.Paused) === false, 'L paused rejects late progress');
assert(shouldAcceptDownloadProgress(DownloadTaskState.Downloading) === true, 'L downloading accepts progress');
assert(shouldAcceptGoProgress('completed') === false && shouldAcceptGoProgress('failed') === false &&
  shouldAcceptGoProgress('cancelled') === false && shouldAcceptGoProgress('canceled') === false, 'L go terminal rejects late progress');
assert(shouldAcceptGoProgress('running') === true && shouldAcceptGoProgress('queued') === true, 'L go active accepts progress');

console.log('PASS test_compat: ' + passed + ' assertions');
