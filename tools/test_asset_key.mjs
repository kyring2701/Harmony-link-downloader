#!/usr/bin/env node
// AssetKeyPolicy 纯逻辑单测：覆盖已有账号密钥读取失败、旧 account.key 迁移、暂时不可访问与异常密钥。
// 不接触任何真实账号/用户数据；全部依赖均以内存 fake 注入。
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
const outDir = path.join(root, '.build/test_asset_key');
fs.mkdirSync(outDir, { recursive: true });
const src = fs.readFileSync(path.join(root, 'entry/src/main/ets/services/AssetKeyPolicy.ets'), 'utf8');
const js = ts.transpileModule(src, {
  compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020 }
}).outputText;
const modPath = path.join(outDir, 'AssetKeyPolicy.cjs');
fs.writeFileSync(modPath, js);
const { AssetKeyAccess, resolveMasterKey } = require(modPath);

let passed = 0;
function assert(cond, msg) { if (!cond) throw new Error('ASSERT: ' + msg); passed++; }
function hex(byte) { return byte.toString(16).padStart(2, '0').repeat(32); }
const existingKey = new Uint8Array(32).fill(0xab);
const existingHex = 'ab'.repeat(32);
const generatedKey = new Uint8Array(32).fill(0xcd);
const generatedHex = 'cd'.repeat(32);

function makeAccess(overrides = {}) {
  const state = {
    sandbox: false, accounts: false, readValue: 'bad',
    stored: [], generateCalls: 0, queryCalls: 0, readCalls: 0,
    ...overrides
  };
  const access = new AssetKeyAccess();
  access.hasSandboxKey = () => state.sandbox;
  access.hasAccounts = () => state.accounts;
  access.readSandboxKey = () => { state.readCalls++; return state.readValue; };
  access.queryMasterKey = async () => {
    state.queryCalls++;
    if (state.query) return state.query(state.queryCalls);
    return state.queryResult === undefined ? null : state.queryResult;
  };
  access.storeMasterKey = async (key) => {
    if (state.storeError) throw state.storeError;
    state.stored.push(Array.from(key));
  };
  access.generateKey = () => { state.generateCalls++; return new Uint8Array(generatedKey); };
  access.isAlreadyExistsError = (e) => (e && e.code) === 24000003;
  return { access, state };
}

async function expectReject(access, substring) {
  let err = null;
  try { await resolveMasterKey(access); } catch (e) { err = e; }
  assert(err !== null, 'expected rejection containing: ' + substring);
  assert(String(err.message).includes(substring), 'unexpected message: ' + err.message);
}

// 1) 正常已有账号：直接使用 AssetStore 32 字节密钥，不迁移、不生成。
{
  const { access, state } = makeAccess({ accounts: true, queryResult: existingKey });
  const got = await resolveMasterKey(access);
  assert(got === existingHex, 'existing asset key used');
  assert(state.generateCalls === 0 && state.stored.length === 0 && state.readCalls === 0, 'no writes on healthy existing key');
}

// 2) 已有账号且密钥暂时不可访问（query 抛错）：报中文错误，绝不生成/覆盖。
{
  const { access, state } = makeAccess({ accounts: true, query: async () => { throw new Error('asset busy'); } });
  await expectReject(access, '暂时无法访问系统账号主密钥');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'temporary asset failure must not generate or write');
}

// 3) 已有账号但 AssetStore 中密钥缺失（无旧沙箱密钥）：停止初始化，绝不生成新密钥。
{
  const { access, state } = makeAccess({ accounts: true });
  await expectReject(access, '找不到已保存的账号主密钥');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'missing key with accounts must not generate');
}

// 4) 已有账号 + AssetStore 暂时不可访问 + 旧沙箱 account.key 存在：由旧密钥接管，不生成新密钥。
{
  const { access, state } = makeAccess({
    accounts: true, sandbox: true, readValue: existingHex,
    query: async () => { throw new Error('asset unavailable'); }
  });
  const got = await resolveMasterKey(access);
  assert(got === '', 'temporarily unavailable asset store falls back to legacy sandbox key');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'fallback preserves legacy key without writes');
}

// 5) AssetStore 密钥格式异常（长度不是 32）：停止初始化，绝不覆盖账号。
{
  const { access, state } = makeAccess({ accounts: true, queryResult: new Uint8Array(16) });
  await expectReject(access, '账号主密钥格式异常');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'invalid stored key must not be overwritten');
}

// 6) 旧 Go account.key 首次迁移：采用原密钥并写入 AssetStore，返回旧密钥。
{
  const { access, state } = makeAccess({ accounts: true, sandbox: true, readValue: existingHex });
  const got = await resolveMasterKey(access);
  assert(got === existingHex, 'legacy sandbox key adopted');
  assert(state.stored.length === 1 && state.stored[0].every((b) => b === 0xab), 'legacy key migrated to AssetStore');
  assert(state.generateCalls === 0, 'migration must not generate new key');
}

// 7) 旧密钥迁移写入 AssetStore 失败：仍使用同一个旧密钥，不改变密钥来源。
{
  const { access, state } = makeAccess({
    accounts: true, sandbox: true, readValue: existingHex, storeError: new Error('store busy')
  });
  const got = await resolveMasterKey(access);
  assert(got === existingHex, 'legacy key still used if migration store fails');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'failed migration leaves key source unchanged');
}

// 8) 旧 account.key 异常（长度/内容读取返回 bad）：报错停止，不生成覆盖。
{
  const { access, state } = makeAccess({ accounts: true, sandbox: true, readValue: 'bad' });
  await expectReject(access, '本地账号密钥文件异常');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'corrupt legacy key must not generate new key');
}

// 9) 全新安装：生成 32 字节密钥并持久化，返回新密钥。
{
  const { access, state } = makeAccess();
  const got = await resolveMasterKey(access);
  assert(got === generatedHex, 'first install generated key returned');
  assert(state.generateCalls === 1 && state.stored.length === 1, 'first install key stored once');
  assert(state.stored[0].every((b) => b === 0xcd), 'stored bytes match generated key');
}

// 10) 首次初始化且 AssetStore 暂时不可访问（无旧数据）：退回 Go 沙箱密钥，不生成新密钥。
{
  const { access, state } = makeAccess({ query: async () => { throw new Error('asset unavailable'); } });
  const got = await resolveMasterKey(access);
  assert(got === '', 'first install unavailable AssetStore falls back');
  assert(state.generateCalls === 0 && state.stored.length === 0, 'no key generation on transient query failure');
}

// 11) 首次生成写入冲突（24000003）：重新读取并发创建成功的密钥。
{
  let q = 0;
  const { access, state } = makeAccess({
    query: async () => { q++; return q === 1 ? null : existingKey; },
    storeError: Object.assign(new Error('duplicate'), { code: 24000003 })
  });
  const got = await resolveMasterKey(access);
  assert(got === existingHex, 'concurrent create conflict re-reads existing key');
  assert(state.generateCalls === 1 && state.stored.length === 0, 'conflict path does not overwrite');
}

// 12) 并发写入冲突且仍无法读取：报中文错误。
{
  const conflict = Object.assign(new Error('duplicate'), { code: 24000003 });
  const { access, state } = makeAccess({ storeError: conflict });
  await expectReject(access, '账号主密钥写入冲突且无法读取');
  assert(state.generateCalls === 1 && state.stored.length === 0, 'unresolvable conflict reported');
}

// 13) 首次生成保存失败（非冲突）：当前会话退回 Go 沙箱密钥，不阻断首次使用。
{
  const { access, state } = makeAccess({ storeError: new Error('keychain denied') });
  const got = await resolveMasterKey(access);
  assert(got === '', 'fresh install store failure falls back to sandbox key');
  assert(state.generateCalls === 1 && state.stored.length === 0, 'failed first store returns fallback');
}

console.log(`PASS test_asset_key: ${passed} assertions`);
