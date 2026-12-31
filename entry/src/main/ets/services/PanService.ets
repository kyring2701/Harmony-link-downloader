import { common } from '@kit.AbilityKit';
import { asset } from '@kit.AssetStoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  PanAccount, PanAddProgress, PanAddTasksResult, PanAddTasksParams, PanCleanupWarning,
  PanDetectParams, PanDetectResult, PanEntry, PanListDirParams, PanOpenResult,
  PanOpenShareParams, PanProgressData, PanProgressItem, PanQRPoll, PanQRView,
  PanRemovalReport, PanSettings, PanShareLink, PanTaskView, PanTasksData,
  PanXunleiWeb, PanLoginTokenParams, PanListTreeParams, PanXunleiReplyParams, PanCaptchaItem,
  PanSaveSettingsParams, PanStageNote, PanStageNoteParams, PanManyIdsParams, PanTrackerParams
} from '../models/PanModels';
import { PanBridge } from './PanBridge';
import { TaskBoundary, normalizePanTask, shouldAcceptGoProgress } from './TaskCompat';
import { Capabilities } from './Capabilities';
import { AssetKeyAccess, resolveMasterKey } from './AssetKeyPolicy';
import {
  normalizePanAccount, normalizePanAccounts, normalizePanAddTasks, normalizePanDetect,
  normalizePanEntries, normalizePanOpenResult, normalizePanProgress, normalizePanQRPoll,
  normalizePanQRView, normalizePanRemoval, normalizePanSettings, normalizePanTaskList,
  normalizePanTasksData
} from './RuntimeCompat';

const PAN_KEY_ALIAS = 'com.videodl.app.pan.master.v1';

let activePanService: PanService | null = null;

/** 应用进程退出时释放 Go 网盘引擎（队列与断点状态由原版持久化到 dataDir）。 */
export function shutdownPanEngineGlobal(): void {
  if (activePanService !== null) {
    activePanService.shutdown();
    activePanService = null;
  }
}

function stringToBytes(value: string): Uint8Array {
  const out = new Uint8Array(value.length);
  for (let i = 0; i < value.length; i++) {
    out[i] = value.charCodeAt(i) & 0x7f;
  }
  return out;
}

function bytesToHex(bytes: Uint8Array): string {
  const digits = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    const b = bytes[i] & 0xff;
    out += digits.charAt((b >> 4) & 0x0f) + digits.charAt(b & 0x0f);
  }
  return out;
}

export function panStatusLabel(status: string): string {
  switch (status) {
    case 'queued':
      return '排队中';
    case 'running':
      return '下载中';
    case 'paused':
      return '已暂停';
    case 'completed':
      return '已完成';
    case 'failed':
      return '失败';
    default:
      return status.length > 0 ? status : '等待中';
  }
}

export class PanService {
  bridge: PanBridge = new PanBridge();
  ready: boolean = false;
  error: string = '';
  version: string = '';
  keyProtected: boolean = false;
  downloadDir: string = '';
  dataDir: string = '';
  settings: PanSettings = {
    downloadDir: '', maxConcurrent: 2, connsPerTask: 8, speedLimitKB: 0,
    maxAutoRetries: 0, proxy: '', clipboardWatch: false, closeAction: '', theme: ''
  };
  accounts: PanAccount[] = [];
  captchas: PanCaptchaItem[] = [];

  onChanged: () => void = () => {};
  onReady: () => void = () => {};
  onNotice: (message: string) => void = () => {};
  onError: (message: string) => void = () => {};
  onTaskFinished: (task: PanTaskView) => void = () => {};
  onTaskRemoved: () => void = () => {};
  onXunleiWeb: (req: PanXunleiWeb) => void = () => {};

  private tasks: Map<string, PanTaskView> = new Map<string, PanTaskView>();
  private progress: Map<string, PanProgressItem> = new Map<string, PanProgressItem>();
  private removedIds: Set<string> = new Set<string>();
  private startTask: Promise<void> | null = null;
  private listenersBound: boolean = false;
  private lastEmitAt: number = 0;
  private emitPending: boolean = false;

  constructor() {
    activePanService = this;
    this.bindBridge();
  }

  private bindBridge(): void {
    if (this.listenersBound) {
      return;
    }
    this.listenersBound = true;
    const b = this.bridge;
    b.onReady = (version: string) => {
      this.version = version;
      this.ready = true;
    };
    b.onTasks = (data: PanTasksData) => {
      const norm = normalizePanTasksData(data as Object);
      if (!norm.valid) {
        this.onNotice('任务事件协议错误: ' + norm.error);
        return;
      }
      for (let i = 0; i < norm.updated.length; i++) {
        const incoming = norm.updated[i];
        const prev = this.tasks.get(incoming.id);
        this.tasks.set(incoming.id, incoming);
        const item = this.progress.get(incoming.id);
        if (item !== undefined && (incoming.status === 'running' || incoming.status === 'queued')) {
          incoming.downloaded = item.downloaded;
          incoming.size = item.size > 0 ? item.size : incoming.size;
          incoming.speed = item.speed;
          incoming.eta = item.eta;
        }
        if (incoming.status === 'completed' || incoming.status === 'failed') {
          if (prev === undefined || prev.status !== incoming.status) {
            this.onTaskFinished(incoming);
          }
        }
      }
      for (let i = 0; i < norm.warnings.length; i++) {
        this.onNotice(norm.warnings[i]);
      }
      for (let i = 0; i < norm.removed.length; i++) {
        this.removedIds.add(norm.removed[i]);
        this.tasks.delete(norm.removed[i]);
        this.progress.delete(norm.removed[i]);
      }
      if (norm.removed.length > 0) {
        this.onTaskRemoved();
      }
      this.emitChanged();
    };
    b.onProgress = (data: PanProgressData) => {
      const norm = normalizePanProgress(data as Object);
      if (!norm.valid || norm.data === null) {
        this.onNotice('进度事件协议错误: ' + norm.error);
        return;
      }
      const items = norm.data.items;
      for (let i = 0; i < items.length; i++) {
        const p = items[i];
        const t = this.tasks.get(p.id);
        // 终态任务（completed/failed/cancelled/canceled）不接受迟到进度，防止界面回退成下载中
        if (t === undefined || !shouldAcceptGoProgress(t.status)) {
          continue;
        }
        this.progress.set(p.id, p);
        t.downloaded = p.downloaded;
        if (p.size > 0) {
          t.size = p.size;
        }
        t.speed = p.speed;
        t.eta = p.eta;
        t.conns = p.conns;
        t.phase = p.phase.length > 0 ? p.phase : t.phase;
      }
      this.emitChanged();
    };
    b.onAddProgress = (data: PanAddProgress) => {
      if (data.phase.length > 0) {
        this.onNotice('正在处理：' + data.name + ' · ' + data.phase);
      }
    };
    b.onListProgress = (data: Object) => {
      this.onNotice('正在读取目录列表…');
    };
    b.onCaptcha = () => {
      this.call('pendingCaptchas', new Object(), 10000).then((res) => {
        const arr = res as PanCaptchaItem[];
        if (Array.isArray(arr)) {
          this.captchas = arr;
          this.onNotice('网盘需要验证码，请在网盘页面输入');
          this.emitChanged();
        }
      }).catch(() => {});
    };
    b.onCleanupWarning = (data: Object) => {
      const w = data as PanCleanupWarning;
      if (w.message !== undefined && w.message.length > 0) {
        this.onNotice(w.message);
      }
    };
    b.onFatal = (message: string) => {
      this.error = '网盘服务异常：' + message;
      this.onError(this.error);
    };
    b.onXunleiWeb = (req: PanXunleiWeb) => {
      this.onXunleiWeb(req);
    };
    b.onProtocolError = (message: string) => {
      this.onNotice(message);
    };
  }

  private emitChanged(): void {
    const now = Date.now();
    if (now - this.lastEmitAt >= 150) {
      this.lastEmitAt = now;
      this.onChanged();
      return;
    }
    if (!this.emitPending) {
      this.emitPending = true;
      setTimeout(() => {
        this.emitPending = false;
        this.lastEmitAt = Date.now();
        this.onChanged();
      }, 150);
    }
  }

  async ensureStarted(ctx: common.UIAbilityContext, filesDir: string, defaultDownloadDir: string, appVersion: string): Promise<void> {
    if (this.ready) {
      return;
    }
    if (this.startTask !== null) {
      return this.startTask;
    }
    this.startTask = this.doStart(ctx, filesDir, defaultDownloadDir, appVersion);
    try {
      await this.startTask;
    } catch (e) {
      this.startTask = null;
      throw e as Error;
    }
  }

  private async doStart(ctx: common.UIAbilityContext, filesDir: string, defaultDownloadDir: string, appVersion: string): Promise<void> {
    const startedAt = Date.now();
    this.error = '';
    this.dataDir = filesDir + '/pan-engine';
    this.downloadDir = defaultDownloadDir;
    const keyHex = await this.loadOrCreateKey(filesDir);
    this.keyProtected = keyHex.length === 64;
    const err = this.bridge.initEngine(this.dataDir, this.downloadDir, appVersion, keyHex);
    if (err.length > 0) {
      this.error = err;
      throw new Error(err);
    }
    for (let i = 0; i < 150 && !this.bridge.ready; i++) {
      this.bridge.pump();
      if (this.bridge.engineError.length > 0) {
        break;
      }
      await new Promise<void>((resolve) => {
        setTimeout(() => { resolve(); }, 20);
      });
    }
    if (!this.bridge.ready) {
      this.error = this.bridge.engineError.length > 0 ? this.bridge.engineError : '网盘功能启动超时';
      throw new Error(this.error);
    }
    this.version = this.bridge.version;
    this.ready = true;
    // 复用原版设置与任务持久化：应用重启后重新同步队列
    try {
      const s = await this.call('getSettings', new Object(), 10000);
      this.settings = normalizePanSettings(s);
    } catch (e) {
      // 设置读取失败不阻断引擎使用
    }
    try {
      const listed = await this.call('listTasks', new Object(), 15000);
      const normList = normalizePanTaskList(listed);
      if (normList.valid) {
        for (let i = 0; i < normList.updated.length; i++) {
          this.tasks.set(normList.updated[i].id, normList.updated[i]);
        }
        for (let i = 0; i < normList.warnings.length; i++) {
          this.onNotice(normList.warnings[i]);
        }
      } else {
        this.onNotice('任务列表协议错误: ' + normList.error);
      }
    } catch (e) {
      // 队列同步失败下一次事件/操作会重试
    }
    try {
      const accs = await this.call('accounts', new Object(), 10000);
      const normAcc = normalizePanAccounts(accs);
      if (normAcc.valid) {
        this.accounts = normAcc.accounts;
      } else {
        this.onNotice('账号列表协议错误: ' + normAcc.error);
      }
    } catch (e) {
    }
    this.pumpEvents();
    console.info('[startup] pan_engine_ready ms=' + (Date.now() - startedAt).toString());
    this.onReady();
    this.emitChanged();
  }

  private fileExists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  /** 读取原版 Go 沙箱 account.key（32 字节原始密钥，仅用于迁移，绝不输出内容）。 */
  private readSandboxKey(path: string): string {
    try {
      const stat = fs.statSync(path);
      if (stat.size !== 32) {
        return 'bad';
      }
      const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
      try {
        const buf = new ArrayBuffer(32);
        const n = fs.readSync(file.fd, buf);
        if (n !== 32) {
          return 'bad';
        }
        return bytesToHex(new Uint8Array(buf));
      } finally {
        fs.closeSync(file);
      }
    } catch (e) {
      return '';
    }
  }

  private async queryMasterKey(): Promise<Uint8Array | null> {
    const alias = stringToBytes(PAN_KEY_ALIAS);
    const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    query.set(asset.Tag.ALIAS, alias);
    query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
    const rows = await asset.query(query);
    if (rows.length === 0) {
      return null;
    }
    const secret = rows[0].get(asset.Tag.SECRET);
    if (secret instanceof Uint8Array && secret.length === 32) {
      return secret;
    }
    return new Uint8Array(0);
  }

  private async storeMasterKey(keyBytes: Uint8Array): Promise<void> {
    const alias = stringToBytes(PAN_KEY_ALIAS);
    const attrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
    attrs.set(asset.Tag.ALIAS, alias);
    attrs.set(asset.Tag.SECRET, keyBytes);
    attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_POWERED_ON);
    attrs.set(asset.Tag.AUTH_TYPE, asset.AuthType.NONE);
    attrs.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
    await asset.add(attrs);
  }

  /**
   * 账号主密钥来源必须稳定：
   * - AssetStore 有可用密钥 → 使用；
   * - 密钥不存在且无旧数据 → 生成并保存（系统密钥库不可用时才退回 Go 沙箱密钥）；
   * - 已有沙箱 account.key → 采用该密钥并迁移进 AssetStore，保持旧账号可解密；
   * - 密钥暂时不可访问/已损坏/已有账号但密钥缺失 → 报错停止，绝不生成不同密钥覆盖账号数据。
   * 返回值 '' 表示由 Go 原版沙箱 account.key Protector 接管。
   */
  private async loadOrCreateKey(filesDir: string): Promise<string> {
    const dataDir = filesDir + '/pan-engine';
    const sandboxPath = dataDir + '/account.key';
    const access = new AssetKeyAccess();
    access.hasSandboxKey = () => this.fileExists(sandboxPath);
    access.hasAccounts = () => this.fileExists(dataDir + '/accounts.dat');
    access.queryMasterKey = () => this.queryMasterKey();
    access.storeMasterKey = (key: Uint8Array) => this.storeMasterKey(key);
    access.readSandboxKey = () => this.readSandboxKey(sandboxPath);
    access.generateKey = () => {
      const random = cryptoFramework.createRandom();
      const generated = random.generateRandomSync(32);
      return new Uint8Array(generated.data);
    };
    access.isAlreadyExistsError = (e: Error) => {
      return (e as BusinessError).code === 24000003;
    };
    return await resolveMasterKey(access);
  }

  /** 拉取原版事件并处理超时/回复。由 Index 定时器与等待循环调用。 */
  pumpEvents(): void {
    if (!this.bridge.ready && !this.bridge.engineError) {
      return;
    }
    this.bridge.pump();
  }

  call(method: string, params: Object, timeoutMs: number = 30000): Promise<Object> {
    return this.bridge.invoke(method, params, timeoutMs);
  }

  /** 可取消调用：返回 Promise 的同时通过 onRequestId 暴露原版请求号。 */
  callCancelable(method: string, params: Object, timeoutMs: number,
    onRequestId: (requestId: number) => void): Promise<Object> {
    return this.bridge.invoke(method, params, timeoutMs, onRequestId);
  }

  /** 原版 cancel：按请求号终止仍在进行的分享读取/目录请求。 */
  cancelRequest(requestId: number): void {
    if (!this.ready || requestId <= 0) {
      return;
    }
    const p: Record<string, number> = { 'request': requestId };
    this.bridge.notify('cancel', p);
  }

  taskList(): PanTaskView[] {
    const out: PanTaskView[] = [];
    for (const task of this.tasks.values()) {
      out.push(task);
    }
    out.sort((a: PanTaskView, b: PanTaskView) => b.createdAt - a.createdAt);
    return out;
  }

  /** Go 任务统一边界视图（大小/速度/可执行动作与 Python 任务同形）。 */
  taskBoundaries(): TaskBoundary[] {
    const out: TaskBoundary[] = [];
    for (const task of this.tasks.values()) {
      const norm = normalizePanTask(task);
      if (norm.boundary !== null) {
        out.push(norm.boundary);
      }
    }
    return out;
  }

  removedTaskIds(): string[] {
    const out: string[] = [];
    for (const id of this.removedIds.values()) {
      out.push(id);
    }
    return out;
  }

  /** 运行时引擎带宽预算（KB/s），仅供应用内跨引擎协调器调用；不写入用户设置。 */
  private speedBudgetDegraded: boolean = false;

  async setSpeedBudgetKB(kb: number): Promise<void> {
    if (!this.ready || this.speedBudgetDegraded) {
      return;
    }
    const p: Record<string, number> = { 'speedBudgetKB': kb };
    try {
      await this.call('setSpeedBudget', p, 8000);
    } catch (e) {
      // 旧引擎没有该扩展命令时安全降级（不再下发），其它错误原样抛出。
      const err = e as BusinessError;
      const msg = err.message ?? String(e);
      if (msg.indexOf('未知的方法') >= 0 || msg.indexOf('unknown method') >= 0) {
        this.speedBudgetDegraded = true;
        return;
      }
      throw e as Error;
    }
  }

  /** 同步引擎级网络门禁；同时更新持久标记，冷启动在 Go Start 之前读取。 */
  async setNetworkBlocked(blocked: boolean): Promise<void> {
    if (!this.ready) {
      return;
    }
    const p: Record<string, boolean> = { 'blocked': blocked };
    await this.call('setNetworkBlocked', p, 8000);
  }

  private assertProviderOpen(provider: string): void {
    if (!Capabilities.providerAllowed(provider)) {
      throw new Error('该平台暂缓开放或尚未完成兼容: ' + provider);
    }
  }

  async saveSettings(next: PanSettings): Promise<void> {
    const p: PanSaveSettingsParams = { settings: next };
    await this.call('saveSettings', p, 15000);
    this.settings = next;
  }

  async detect(text: string): Promise<PanDetectResult> {
    const p: PanDetectParams = { text: text };
    return normalizePanDetect(await this.call('detect', p, 15000));
  }

  async openShare(link: PanShareLink, pwd: string): Promise<PanOpenResult> {
    this.assertProviderOpen(link.provider);
    const p: PanOpenShareParams = { link: link, pwd: pwd };
    // BT 磁力/种子元数据最多等待约 3 分钟
    const timeout = link.provider === 'torrent' ? 200000 : 45000;
    return normalizePanOpenResult(await this.call('openShare', p, timeout));
  }

  async listDir(sessionId: string, dirId: string): Promise<PanEntry[]> {
    const p: PanListDirParams = { sessionId: sessionId, dirId: dirId };
    return normalizePanEntries(await this.call('listDir', p, 45000));
  }

  async listTree(sessionId: string, dirIds: string[]): Promise<PanEntry[]> {
    const p: PanListTreeParams = { sessionId: sessionId, dirIds: dirIds };
    return normalizePanEntries(await this.call('listTree', p, 45000));
  }

  /** 原版分享下载提醒；登录过期/需临时转存时返回明确文案，供界面在加入任务前展示。 */
  async downloadNote(sessionId: string): Promise<string> {
    if (sessionId.length === 0) {
      return '';
    }
    const p: PanSessionParams = { sessionId: sessionId };
    const res = await this.call('downloadNote', p, 20000);
    return typeof res === 'string' ? res as string : '';
  }

  /** 原版加入任务前的空间/转存提醒（ShareStageNote，不重复实现云端空间判断）。 */
  async stageNote(sessionId: string, sizes: number[], folders: number): Promise<PanStageNote> {
    const p: PanStageNoteParams = { sessionId: sessionId, sizes: sizes, folders: folders };
    const raw = await this.call('stageNote', p, 30000);
    const r = raw as Object as Record<string, Object>;
    return {
      text: typeof r['text'] === 'string' ? r['text'] as string : '',
      warn: r['warn'] === true,
      login: r['login'] === true
    };
  }

  async loginToken(provider: string, token: string): Promise<PanAccount> {
    this.assertProviderOpen(provider);
    const p: PanLoginTokenParams = { provider: provider, token: token };
    const acc = normalizePanAccount(await this.call('loginToken', p, 45000));
    await this.refreshAccounts();
    return acc;
  }

  async xunleiWebReply(id: string, webResult: Object): Promise<void> {
    const p: PanXunleiReplyParams = { id: id, webResult: webResult };
    // Go 端会忽略取消/超时后的迟到回复，这里吞掉对应的错误避免打断界面
    try {
      await this.call('xunleiWebReply', p, 10000);
    } catch (e) {
    }
  }

  async reloadPendingCaptchas(): Promise<void> {
    await this.reloadCaptchas();
  }

  async addShareTasks(sessionId: string, entries: PanEntry[], saveDir: string, repeatBatch: string): Promise<PanAddTasksResult> {
    const p: PanAddTasksParams = { sessionId: sessionId, entries: entries, saveDir: saveDir, repeatBatch: repeatBatch };
    return normalizePanAddTasks(await this.call('addShareTasks', p, 45000));
  }

  async closeShare(sessionId: string): Promise<void> {
    if (sessionId.length === 0) {
      return;
    }
    const p: PanSessionParams = { sessionId: sessionId };
    try {
      await this.call('closeShare', p, 10000);
    } catch (e) {
    }
  }

  async pauseTask(id: string): Promise<void> {
    const p: PanIdParams = { id: id };
    await this.call('pause', p, 10000);
  }

  async resumeTask(id: string): Promise<void> {
    const p: PanIdParams = { id: id };
    await this.call('resume', p, 10000);
  }

  /** 按任务设置 BT Tracker：多行、去重、上限由 Go 引擎规范化；运行中的种子热更新并持久化。 */
  async setTaskTrackers(id: string, trackers: string[]): Promise<void> {
    const p: PanTrackerParams = { id: id, trackers: trackers };
    const raw = await this.call('setTrackers', p, 15000);
    const norm = normalizePanTask(raw as PanTaskView);
    if (norm.valid && norm.task !== null) {
      this.tasks.set(norm.task.id, norm.task);
      this.emitChanged();
    }
  }

  /** 原版批量暂停（队列/重登交接场景共用协议）。 */
  async pauseTasks(ids: string[]): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    const p: PanManyIdsParams = { ids: ids };
    await this.call('pauseMany', p, 15000);
  }

  /** 原版批量恢复；登录后交接只允许本次登录回执的 loginId 继续。 */
  async resumeTasks(ids: string[], provider: string = '', loginId: string = ''): Promise<void> {
    if (ids.length === 0) {
      return;
    }
    const p: PanManyIdsParams = { ids: ids };
    if (provider.length > 0 && loginId.length > 0) {
      p.provider = provider;
      p.loginId = loginId;
    }
    await this.call('resumeMany', p, 15000);
  }

  async removeTasks(ids: string[], deleteFile: boolean): Promise<PanRemovalReport> {
    const p: PanRemoveManyParams = { ids: ids, deleteFile: deleteFile };
    return normalizePanRemoval(await this.call('removeMany', p, 45000));
  }

  async pauseAll(): Promise<void> {
    await this.call('pauseAll', new Object(), 10000);
  }

  async resumeAll(): Promise<void> {
    await this.call('resumeAll', new Object(), 10000);
  }

  async clearCompleted(): Promise<void> {
    await this.call('clearCompleted', new Object(), 10000);
    const keep: Map<string, PanTaskView> = new Map<string, PanTaskView>();
    for (const task of this.tasks.values()) {
      if (task.status !== 'completed' && task.status !== 'failed') {
        keep.set(task.id, task);
      }
    }
    this.tasks = keep;
    this.emitChanged();
  }

  async retryFailed(): Promise<number> {
    const n = await this.call('retryFailed', new Object(), 10000);
    if (typeof n !== 'number' || !isFinite(n as number)) {
      throw new Error('重试返回协议不兼容: 期望数值');
    }
    return n as number;
  }

  async refreshAccounts(): Promise<PanAccount[]> {
    const norm = normalizePanAccounts(await this.call('accounts', new Object(), 10000));
    if (!norm.valid) {
      this.onNotice('账号列表协议错误: ' + norm.error);
      return this.accounts;
    }
    this.accounts = norm.accounts;
    this.emitChanged();
    return this.accounts;
  }

  async startQR(provider: string): Promise<PanQRView> {
    this.assertProviderOpen(provider);
    const p: PanProviderParams = { provider: provider };
    return normalizePanQRView(await this.call('startQR', p, 45000));
  }

  async pollQR(provider: string, qrId: string): Promise<PanQRPoll> {
    const p: PanPollQRParams = { provider: provider, qrId: qrId };
    return normalizePanQRPoll(await this.call('pollQR', p, 45000));
  }

  async logout(provider: string): Promise<void> {
    const p: PanProviderParams = { provider: provider };
    await this.call('logout', p, 30000);
    await this.refreshAccounts();
  }

  async refreshAccount(provider: string, force: boolean): Promise<PanAccount> {
    const p: PanRefreshAccountParams = { provider: provider, force: force };
    return normalizePanAccount(await this.call('refreshAccount', p, 30000));
  }

  async submitCaptcha(id: string, code: string): Promise<void> {
    const p: PanCaptchaParams = { id: id, code: code };
    await this.call('submitCaptcha', p, 10000);
    await this.reloadCaptchas();
  }

  async cancelCaptcha(id: string): Promise<void> {
    const p: PanIdParams = { id: id };
    await this.call('cancelCaptcha', p, 10000);
    await this.reloadCaptchas();
  }

  async refreshCaptcha(id: string): Promise<void> {
    const p: PanIdParams = { id: id };
    await this.call('refreshCaptcha', p, 20000);
    await this.reloadCaptchas();
  }

  private async reloadCaptchas(): Promise<void> {
    try {
      const arr = await this.call('pendingCaptchas', new Object(), 10000) as PanCaptchaItem[];
      this.captchas = Array.isArray(arr) ? arr : [];
      this.emitChanged();
    } catch (e) {
    }
  }

  shutdown(): void {
    if (this.ready || this.bridge.ready) {
      try {
        this.bridge.shutdown();
      } catch (e) {
      }
    }
    this.ready = false;
    this.startTask = null;
  }
}

interface PanSessionParams {
  sessionId: string;
}

interface PanIdParams {
  id: string;
}

interface PanRemoveManyParams {
  ids: string[];
  deleteFile: boolean;
}

interface PanProviderParams {
  provider: string;
}

interface PanPollQRParams {
  provider: string;
  qrId: string;
}

interface PanRefreshAccountParams {
  provider: string;
  force: boolean;
}

interface PanCaptchaParams {
  id: string;
  code: string;
}
