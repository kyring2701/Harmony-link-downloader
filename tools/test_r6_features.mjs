#!/usr/bin/env node
// R6: 网络策略、字号档位、图文数据归一化离线单测（DevEco TypeScript 转译后在 Node 执行）。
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
const outDir = path.join(root, '.build/test_r6_features');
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
fs.writeFileSync(path.join(outDir, 'NetStub.cjs'), [
  'const c = {',
  '  NetBearType: { BEARER_CELLULAR: 0, BEARER_WIFI: 1, BEARER_ETHERNET: 3, BEARER_VPN: 4 },',
  '  mode: "wifi",',
  '  getDefaultNetSync() {',
  '    if (c.mode === "none") return { netId: 0 };',
  '    if (c.mode === "throw") { const e = new Error("secret /data/path"); e.code = 201; throw e; }',
  '    return { netId: 1 };',
  '  },',
  '  getNetCapabilitiesSync() {',
  '    if (c.mode === "wifi") return { bearerTypes: [1] };',
  '    if (c.mode === "ethernet") return { bearerTypes: [3] };',
  '    if (c.mode === "cellular") return { bearerTypes: [0] };',
  '    if (c.mode === "vpn") return { bearerTypes: [4] };',
  '    return { bearerTypes: [] };',
  '  }',
  '};',
  'exports.connection = c;',
  ''
].join('\n'));
fs.writeFileSync(path.join(outDir, 'CapabilitiesStub.cjs'), 'exports.Capabilities = { runtime: () => ({}), runtimeLoginSites: () => ({ sites: [] }), runtimeAttached: () => false };\n');
fs.writeFileSync(path.join(outDir, 'TaskCompatStub.cjs'), 'exports.normalizePanTask = (raw) => raw;\n');
compile('utils/Appearance.ets', 'Appearance.cjs');
compile('services/NetworkPolicy.ets', 'NetworkPolicy.cjs', [['require("@kit.NetworkKit")', 'require("./NetStub.cjs")']]);
compile('services/RuntimeCompat.ets', 'RuntimeCompat.cjs', [
  ['require("./Capabilities")', 'require("./CapabilitiesStub.cjs")'],
  ['require("./TaskCompat")', 'require("./TaskCompatStub.cjs")']
]);
const A = require(path.join(outDir, 'Appearance.cjs'));
const N = require(path.join(outDir, 'NetworkPolicy.cjs'));
const R = require(path.join(outDir, 'RuntimeCompat.cjs'));
const net = require(path.join(outDir, 'NetStub.cjs')).connection;
let passed = 0;
const assert = (cond, msg, extra) => {
  if (!cond) {
    throw new Error('FAIL: ' + msg + (extra !== undefined ? ' :: ' + JSON.stringify(extra) : ''));
  }
  passed++;
};

// 字号档位归一化：合法档位保留，非法/越界/NaN 回退到最接近的合法档或标准。
assert(A.FONT_SCALE_CHOICES.length === 4, 'four font scale presets');
assert(A.normalizeFontScale(0.9) === 0.9 && A.normalizeFontScale(1.3) === 1.3, 'valid scales kept');
assert(A.normalizeFontScale(1.14) === 1.15 && A.normalizeFontScale(2) === 1.3, 'nearest scale');
assert(A.normalizeFontScale(undefined) === 1.0 && A.normalizeFontScale(NaN) === 1.0, 'invalid scale defaults to 1.0');

// 网络策略：关闭 wifiOnly 永不阻断；开启后仅确认连接 Wi-Fi/以太网才放行。
assert(N.wifiOnlyAllows({ known: true, connected: false, wifi: false }, false), 'policy off allows offline');
assert(!N.wifiOnlyAllows({ known: true, connected: false, wifi: false }, true), 'wifi-only blocks offline');
assert(!N.wifiOnlyAllows({ known: false, connected: false, wifi: false }, true), 'wifi-only blocks unknown');
assert(N.wifiOnlyAllows({ known: true, connected: true, wifi: true }, true), 'wifi-only allows wifi');
assert(N.networkPolicyNotice({ known: true, connected: true, wifi: false }, true).indexOf('移动网络') >= 0, 'cellular notice');
assert(N.networkPolicyNotice({ known: false, connected: false, wifi: false }, true).indexOf('无法确认') >= 0, 'unknown notice');
assert(N.networkPolicyNotice({ known: true, connected: true, wifi: true }, true) === '', 'allowed has no notice');
net.mode = 'wifi';
let snap = N.currentNetworkSnapshot();
assert(snap.known && snap.connected && snap.wifi, 'snapshot wifi', snap);
net.mode = 'cellular';
snap = N.currentNetworkSnapshot();
assert(snap.known && snap.connected && !snap.wifi, 'snapshot cellular', snap);
net.mode = 'ethernet';
snap = N.currentNetworkSnapshot();
assert(!snap.wifi && snap.kind === 'ethernet', 'ethernet distinguished from wifi', snap);
assert(N.wifiOnlyAllows(snap, true), 'ethernet allowed as unmetered');
net.mode = 'vpn';
snap = N.currentNetworkSnapshot();
assert(!snap.wifi && snap.kind === 'vpn', 'vpn distinguished', snap);
assert(!N.wifiOnlyAllows(snap, true) && N.networkPolicyNotice(snap, true).indexOf('VPN') >= 0, 'vpn blocked conservatively');
assert(!N.networkPolicyAllows({ known: true, connected: true, wifi: true, kind: 'wifi' }, false, true) === false, 'data saver allows wifi');
assert(!N.networkPolicyAllows({ known: true, connected: true, wifi: false, kind: 'cellular' }, false, true), 'data saver blocks cellular');
net.mode = 'none';
snap = N.currentNetworkSnapshot();
assert(snap.known && !snap.connected, 'no default network is known offline', snap);
net.mode = 'throw';
snap = N.currentNetworkSnapshot();
assert(!snap.known && !snap.connected && !snap.wifi && snap.kind === 'unknown', 'platform error degrades to unknown', snap);
assert(snap.errorCode === 'ERR_201', 'error code sanitized numeric', snap);
assert(N.sanitizeNetworkErrorCode(new Error('raw secret')) === 'ERR_UNKNOWN', 'raw error text not leaked');

// 图文归一化：丢弃空 URL，补齐缩略图/扩展名/实况字段，并通过 parse 输出保留。
const gal = R.normalizeGallery([
  { url: 'https://img.test/a.jpg', ext: 'jpg', width: 800, height: 600 },
  { url: '', ext: 'jpg' },
  { url: 'https://img.test/live.mp4', thumb: 'https://img.test/t.jpg', live: true }
]);
assert(gal.length === 2, 'empty gallery url dropped', gal);
assert(gal[0].thumb === 'https://img.test/a.jpg' && gal[0].ext === 'jpg' && gal[0].width === 800, 'gallery defaults');
assert(gal[1].live === true && gal[1].thumb === 'https://img.test/t.jpg' && gal[1].ext === 'mp4', 'live photo fields');
const parsed = R.normalizePythonParse({
  key: 'parse:g', title: 'Gallery', platform: 'Test', uploader: 'u', duration: 0,
  url: 'https://example.test/g', options: [{ choice: 'c-gal', label: '图文', tag: '图文', kind: 'gallery' }],
  vd_gallery: [{ url: 'https://img.test/1.jpg', ext: 'jpg' }]
});
assert(parsed.valid && parsed.data.vd_gallery && parsed.data.vd_gallery.length === 1, 'parse keeps vd_gallery', parsed);
console.log('PASS test_r6_features: ' + passed + ' assertions');
