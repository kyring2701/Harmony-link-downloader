#!/usr/bin/env node
// H02: 图集/字幕/双流产物角色与下载归一化回归（DevEco TypeScript 转译后在 Node 执行）。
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
const outDir = path.join(root, '.build/test_artifacts');
fs.mkdirSync(outDir, { recursive: true });
const compile = (rel, out, rewrite = []) => {
  let js = ts.transpileModule(fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
  }).outputText;
  for (const [from, to] of rewrite) {
    js = js.split(from).join(to);
  }
  fs.writeFileSync(path.join(outDir, out), js);
};
fs.writeFileSync(path.join(outDir, 'CapabilitiesStub.cjs'), 'exports.Capabilities = { runtime: () => ({}), runtimeLoginSites: () => ({ sites: [] }), runtimeAttached: () => false };\n');
fs.writeFileSync(path.join(outDir, 'TaskCompatStub.cjs'), 'exports.normalizePanTask = (raw) => raw;\nexports.mapPythonTaskState = (v, s) => v || (s === "已完成" ? "completed" : "created");\n');
compile('models/AppModels.ets', 'AppModels.cjs');
compile('models/DownloadTask.ets', 'DownloadTask.cjs', [['require("./AppModels")', 'require("./AppModels.cjs")']]);
compile('services/ArtifactPolicy.ets', 'ArtifactPolicy.cjs', [['require("../models/AppModels")', 'require("./AppModels.cjs")']]);
compile('services/RuntimeCompat.ets', 'RuntimeCompat.cjs', [
  ['require("./Capabilities")', 'require("./CapabilitiesStub.cjs")'],
  ['require("./TaskCompat")', 'require("./TaskCompatStub.cjs")'],
  ['require("../models/AppModels")', 'require("./AppModels.cjs")'],
  ['require("../models/PanModels")', 'require("./PanModels.cjs")']
]);
fs.writeFileSync(path.join(outDir, 'PanModels.cjs'), 'exports.__unused = true;\n');
compile('stores/DownloadStore.ets', 'DownloadStore.cjs', [
  ['require("../models/AppModels")', 'require("./AppModels.cjs")'],
  ['require("../models/DownloadTask")', 'require("./DownloadTask.cjs")'],
  ['require("../services/TaskCompat")', 'require("./TaskCompatStub.cjs")']
]);
const P = require(path.join(outDir, 'ArtifactPolicy.cjs'));
const R = require(path.join(outDir, 'RuntimeCompat.cjs'));
const { DownloadStore } = require(path.join(outDir, 'DownloadStore.cjs'));
let passed = 0;
const assert = (cond, msg) => { if (!cond) throw new Error('FAIL: ' + msg); passed++; };

// 可计数 remux 替身：只有 plan.mergeInputs 非空才计一次，图集/字幕永不触发。
let remuxCalls = 0;
const fakeRemux = (plan, onMerge) => { if (plan.mergeInputs.length === 2) { remuxCalls++; return onMerge(plan.mergeInputs); } return null; };
const choice = (kind, format, streams) => JSON.stringify([kind, format, streams, '', 0]);

// 单图 / 多图 / 选第 1,3,5 张
const single = P.planDownloadArtifacts({ files: ['/tmp/a/1.jpg'], gallery: true, choice: choice('gallery', 'gallery', [['gallery', 0]]) }, []);
assert(single.role === 'gallery' && single.files.length === 1 && single.mergeInputs.length === 0, 'single gallery');
assert(fakeRemux(single, () => 'merged') === null && remuxCalls === 0, 'single gallery no remux');
assert(P.artifactPreservesNames(single), 'gallery keeps original filename');
const multiFiles = ['/tmp/a/001.jpg', '/tmp/a/003.jpg', '/tmp/a/005.jpg'];
const multi = P.planDownloadArtifacts({ files: multiFiles, gallery: true, choice: choice('gallery', 'gallery', [['gallery', 0]]) }, []);
assert(multi.role === 'gallery' && multi.files.length === 3 && multi.files[1].endsWith('003.jpg'), 'selected 1,3,5 outputs 3 images in order');
assert(fakeRemux(multi, () => 'merged') === null && remuxCalls === 0, 'multi gallery zero remux');
// 旧任务没有 gallery 布尔但 choice 明确是 gallery 也不能误合流
const legacyGallery = P.planDownloadArtifacts({ files: multiFiles, choice: choice('gallery', 'gallery+live', [['gallery', 0]]) }, []);
assert(legacyGallery.role === 'gallery' && legacyGallery.mergeInputs.length === 0, 'choice gallery role without flag');

// 双流 + 字幕：仅两路明确配对音视频进入一次合流，字幕独立计数
const subs = [{ path: '/tmp/a/zh.srt', lang: 'zh', name: '中文' }, { path: '/tmp/a/en.vtt', lang: 'en', name: 'English' }];
const paired = P.planDownloadArtifacts({
  files: ['/tmp/a/video.f137.mp4', '/tmp/a/audio.f140.m4a'],
  choice: choice('video', '137+140', [['video', 137], ['audio', 140]])
}, subs);
assert(paired.role === 'paired-av' && paired.mergeInputs.length === 2 && paired.subtitleCount === 2, 'paired AV + two subs');
assert(fakeRemux(paired, (inputs) => inputs.join('+')) === '/tmp/a/video.f137.mp4+/tmp/a/audio.f140.m4a' && remuxCalls === 1, 'exactly one remux');
assert(paired.files.indexOf('/tmp/a/zh.srt') < 0, 'subs never merged into media inputs');
// 无 choice 的多文件、非配对类型只能作为附件，不能猜测合流
const unknownMulti = P.planDownloadArtifacts({ files: ['/tmp/a/x', '/tmp/a/y'] }, []);
assert(unknownMulti.role === 'attachments' && unknownMulti.mergeInputs.length === 0, 'unknown multi files no merge');
const singleStream = P.planDownloadArtifacts({ files: ['/tmp/a/x', '/tmp/a/y'], choice: choice('video', 'best', [['video', 1]]) }, []);
assert(singleStream.mergeInputs.length === 0, 'single declared stream pair rejected');
// 无产物合法返回
const empty = P.planDownloadArtifacts({ files: [], choice: choice('gallery', 'gallery', []) }, []);
assert(empty.role === 'empty' && empty.files.length === 0, 'empty artifacts');

// RuntimeCompat 下载归一化保留 gallery/numbers/count/images/ext 与字幕对象/字符串
const norm = R.normalizePythonDownload({
  files: multiFiles, gallery: true, numbers: [1, 3, 5], count: 8, images: 3, ext: 'jpg', subs: ['/tmp/a/zh.srt', { path: '/tmp/a/en.vtt', lang: 'en' }],
  title: 't', choice: choice('gallery', 'gallery', [['gallery', 0]])
});
assert(norm.valid, 'normalize gallery valid');
assert(norm.data.artifactGallery === true && norm.data.galleryNumbers.join(',') === '1,3,5', 'normalize gallery roles');
assert(norm.data.galleryCount === 8 && norm.data.imageCount === 3 && norm.data.artifactExt === 'jpg', 'normalize gallery counts');
assert(norm.data.subFiles.length === 2 && norm.data.subFiles[0].name === 'zh.srt' && norm.data.subFiles[1].lang === 'en', 'normalize subtitle info');
const normalizedPlan = P.planDownloadArtifacts({ files: norm.data.files, choice: norm.data.choice, gallery: norm.data.artifactGallery }, norm.data.subFiles);
assert(normalizedPlan.role === 'gallery' && normalizedPlan.mergeInputs.length === 0, 'normalized gallery reaches business policy');
const badNumbers = R.normalizePythonDownload({ files: ['a'], numbers: ['x'] });
assert(!badNumbers.valid, 'invalid numbers rejected');

// 任务记录重启持久化保留图集角色
const store = new DownloadStore();
const loaded = store.load(JSON.stringify({ schemaVersion: 2, tasks: [{
  id: 'g1', title: '图集', path: multiFiles.join('\n'), status: '已完成', time: 1,
  artifactGallery: true, galleryNumbers: [1, 3, 5], galleryCount: 8, imageCount: 3, artifactExt: 'jpg', choice: choice('gallery', 'gallery', [['gallery', 0]])
}] }));
assert(loaded[0].artifactGallery === true && loaded[0].galleryNumbers.length === 3, 'store keeps gallery metadata');
const updated = store.update('g1', { completedAt: 5 });
assert(updated.artifactGallery === true && updated.imageCount === 3, 'store patch preserves gallery metadata');

// 实际业务层只按规划结果合流，不再按文件数猜测
const svc = fs.readFileSync(path.join(root, 'entry/src/main/ets/services/DownloadService.ets'), 'utf8');
assert(svc.includes('planDownloadArtifacts('), 'DownloadService uses artifact plan');
assert(svc.includes('artifactPlan.mergeInputs.length === 2'), 'DownloadService merges only explicit pair');
assert(!svc.includes('else if (files.length > 1)'), 'no files.length>1 remux branch');
assert(svc.includes('ExportService.exportFiles(files, parsedSubs, title, this.saveDir') && svc.includes('artifactPreservesNames'), 'export keeps role names and subs separate');
console.log('PASS test_artifacts: ' + passed + ' assertions');
