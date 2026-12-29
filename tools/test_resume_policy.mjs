#!/usr/bin/env node
// R5.1: 恢复/重解析回退决策与协议归一化的离线单测（DevEco TypeScript 转译后在 Node 执行）。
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
const outDir = path.join(root, '.build/test_resume_policy');
fs.mkdirSync(outDir, { recursive: true });
const compile = (rel, out, rewrite) => {
  const src = fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
  let js = ts.transpileModule(src, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 } }).outputText;
  if (rewrite) {
    for (const [from, to] of rewrite) {
      js = js.split(from).join(to);
    }
  }
  fs.writeFileSync(path.join(outDir, out), js);
};
compile('services/ResumePolicy.ets', 'ResumePolicy.cjs');
fs.writeFileSync(path.join(outDir, 'TaskCompatStub.cjs'), 'exports.normalizePanTask = (raw) => raw;\n');
fs.writeFileSync(path.join(outDir, 'CapabilitiesStub.cjs'), 'exports.Capabilities = { runtime: () => ({}), runtimeLoginSites: () => ({ sites: [] }), runtimeAttached: () => false };\n');
compile('services/RuntimeCompat.ets', 'RuntimeCompat.cjs', [
  ['require("./Capabilities")', 'require("./CapabilitiesStub.cjs")'],
  ['require("./TaskCompat")', 'require("./TaskCompatStub.cjs")']
]);
const P = require(path.join(outDir, 'ResumePolicy.cjs'));
const R = require(path.join(outDir, 'RuntimeCompat.cjs'));
let passed = 0;
const assert = (cond, msg) => {
  if (!cond) {
    throw new Error('FAIL: ' + msg);
  }
  passed++;
};

// 恢复计划顺序与唯一性。
assert(JSON.stringify(P.recoveryPlan({ parseKey: 'k', resumeToken: 't', sourceUrl: 'u' }, true))
  === JSON.stringify(['resume', 'restart', 'download']), 'restarted with all → resume,restart,download');
assert(JSON.stringify(P.recoveryPlan({ parseKey: '', resumeToken: 't', sourceUrl: 'u' }, false))
  === JSON.stringify(['resume', 'restart']), 'missing key with token/url → resume,restart');
assert(JSON.stringify(P.recoveryPlan({ parseKey: 'k', resumeToken: '', sourceUrl: 'u' }, true))
  === JSON.stringify(['restart', 'download']), 'restarted without token → restart,download');
assert(JSON.stringify(P.recoveryPlan({ parseKey: 'k', resumeToken: '', sourceUrl: '' }, false))
  === JSON.stringify(['download']), 'normal queued task → download only');
assert(JSON.stringify(P.recoveryPlan({ parseKey: '', resumeToken: '', sourceUrl: '' }, true))
  === JSON.stringify([]), 'no token/url/key → no action');
assert(P.recoveryPlan({ parseKey: 'k', resumeToken: 't', sourceUrl: 'u' }, true).length === 3, 'never more than 3 actions');

// ack 分类：只有忙是临时态。
assert(P.classifyStartAck(true, '') === 'started', 'ok → started');
assert(P.classifyStartAck(false, '已有任务进行中') === 'busy', '已有任务进行中 → busy');
assert(P.classifyStartAck(false, '恢复凭据无效') === 'rejected', 'other error → rejected');

// 降级计划：缓存冲突换新目录，其余原目录保留进度。
const conflict = P.planResumeFailure('/data/task-1', true, 1700000000000);
assert(conflict.outDir === '/data/task-1-r1700000000000', 'conflict gets fresh outDir');
assert(conflict.status.includes('新目录'), 'conflict status mentions new dir');
const keep = P.planResumeFailure('/data/task-2', false, 1700000000000);
assert(keep.outDir === '/data/task-2', 'non-conflict keeps outDir');
assert(keep.status.includes('重新解析'), 'non-conflict status mentions reparse');

// 恢复证据归一化：绝不凭尝试就写 resumed。
assert(P.resolveResumeMode('resumed_bytes', 'resuming') === 'resumed_bytes', 'resumed_bytes kept');
assert(P.resolveResumeMode('resumed_existing', 'resuming') === 'resumed_existing', 'resumed_existing kept');
assert(P.resolveResumeMode('redownloaded', 'resuming') === 'redownloaded', 'redownloaded kept');
assert(P.resolveResumeMode('', 'resuming') === 'unknown', 'missing evidence while resuming → unknown');
assert(P.resolveResumeMode('resumed', 'resuming') === 'unknown', 'legacy/unknown word resumed not trusted');
assert(P.resolveResumeMode('', 'fresh') === 'fresh', 'fresh preserved when no data mode');
assert(P.resolveResumeMode('cancelled', 'resuming') === 'cancelled', 'cancelled kept');
assert(P.resolveResumeMode('failed', 'resuming') === 'failed', 'failed kept');
assert(P.isActuallyResumed('resumed_bytes') && P.isActuallyResumed('resumed_existing'), 'real reuse modes');
assert(!P.isActuallyResumed('redownloaded') && !P.isActuallyResumed('unknown') &&
  !P.isActuallyResumed('reparse') && !P.isActuallyResumed('resuming'), 'non-evidence modes never resumed');

// 模拟 pump：每个动作最多一次；忙时停止等待，不降级不判失败；重复 pump 不会重复下发。
function simulate(task, restarted, acks) {
  const calls = [];
  const queue = [task.id];
  const ran = new Set();
  let attempts = 0;
  const pump = () => {
    while (queue.length > 0) {
      const id = queue.shift();
      if (ran.has(id)) {
        continue;
      }
      attempts++;
      if (attempts > 10) {
        throw new Error('pump loop detected');
      }
      const actions = P.recoveryPlan(task, restarted);
      let wait = false;
      for (const action of actions) {
        calls.push(action);
        const outcome = P.classifyStartAck(acks[action] === true, acks[action] === true ? '' : (acks[action] || '失败'));
        if (outcome === 'started') {
          ran.add(id);
          break;
        }
        if (outcome === 'busy') {
          wait = true;
          break;
        }
      }
      if (wait) {
        queue.unshift(id);
        break;
      }
    }
  };
  pump();
  return { calls, queue, ran };
}
const baseTask = { id: 't1', parseKey: 'parse:1', resumeToken: 'tok', sourceUrl: 'https://example.test/v' };
let r = simulate(baseTask, true, { resume: true });
assert(JSON.stringify(r.calls) === JSON.stringify(['resume']), 'resume ack ok → single dispatch');
r = simulate(baseTask, true, { resume: '凭据过期', restart: true });
assert(JSON.stringify(r.calls) === JSON.stringify(['resume', 'restart']), 'resume rejected → one restart fallback');
assert(r.ran.has('t1'), 'restart started task');
r = simulate(baseTask, true, { resume: '凭据过期', restart: '解析失败', download: true });
assert(JSON.stringify(r.calls) === JSON.stringify(['resume', 'restart', 'download']), 'each fallback at most once');
r = simulate(baseTask, true, { resume: '凭据过期', restart: '解析失败', download: '启动失败' });
assert(JSON.stringify(r.calls) === JSON.stringify(['resume', 'restart', 'download']), 'all rejected → no loop');
assert(r.queue.length === 0 && r.ran.size === 0, 'all rejected does not requeue');
r = simulate(baseTask, true, { resume: '已有任务进行中' });
assert(JSON.stringify(r.calls) === JSON.stringify(['resume']), 'busy → no fallback');
assert(r.queue.length === 1 && r.queue[0] === 't1', 'busy → task requeued once at front');

// RuntimeCompat: video_key/reselect/resumeMode pass-through and not buried in extra only.
const parsed = R.normalizePythonParse({
  key: 'parse:one', video_key: 'vk-1', title: 'T', platform: 'P', uploader: 'U', duration: 12,
  options: [{ tag: 'hd', choice: 'c1' }]
});
assert(parsed.valid && parsed.data.video_key === 'vk-1', 'video_key preserved on parse');
assert(parsed.data.extra === undefined || parsed.data.extra.video_key === undefined, 'video_key not duplicated in extra');
const ev = R.normalizePythonEvent({
  event: 'error', phase: 'download', task_id: 't', message: '档位变化，请重新选择',
  reselect: true, reason: 'option_changed'
});
assert(ev.valid && ev.event.reselect === true && ev.event.reason === 'option_changed', 'reselect/reason preserved');
const done = R.normalizePythonDownload({
  files: ['/tmp/a.mp4'], key: 'parse:one', choice: 'c1', index: 1,
  resumed: true, resumeMode: 'resumed_bytes'
});
assert(done.valid && done.data.resumed === true && done.data.resumeMode === 'resumed_bytes', 'resume evidence normalized');
assert(done.data.extra === undefined || done.data.extra.resumed === undefined, 'resume evidence not duplicated in extra');
const cancelled = R.normalizePythonDownload({ error: '已取消', cancelled: true, resumeMode: 'cancelled', resumed: false });
assert(cancelled.valid && cancelled.data.resumed === false && cancelled.data.resumeMode === 'cancelled', 'cancelled evidence normalized');

console.log('PASS test_resume_policy: ' + passed + ' assertions');
