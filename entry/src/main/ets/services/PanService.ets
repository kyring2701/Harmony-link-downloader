import { common } from '@kit.AbilityKit';
import { asset } from '@kit.AssetStoreKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import {
  PanAccount, PanAddProgress, PanAddTasksResult, PanAddTasksParams, PanCleanupWarning,
  PanDetectParams, PanDetectResult, PanEntry, PanListDirParams, PanOpenResult,
  PanOpenShareParams, PanProgressData, PanProgressItem, PanQRPoll, PanQRView,
  PanRemovalReport, PanSettings, PanShareLink, PanTaskView, PanTasksData
} from '../models/PanModels';
import { PanBridge } from './PanBridge';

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
  captchas: Object[] = [];

  onChanged: () => void = () => {};
  onReady: () => void = () => {};
  onNotice: (message: string) => void = () => {};
  onError: (message: string) => void = () => {};
  onTaskFinished: (task: PanTaskView) => void = () => {};
  onTaskRemoved: () => void = () => {};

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
      const updated = data.updated;
      if (updated !== undefined && updated !== null) {
        for (let i = 0; i < updated.length; i++) {
          const incoming = updated[i];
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
      }
      const removed = data.removed;
      if (removed !== undefined && removed !== null) {
        for (let i = 0; i < removed.length; i++) {
          this.removedIds.add(removed[i]);
          this.tasks.delete(removed[i]);
          this.progress.delete(removed[i]);
        }
        if (removed.length > 0) {
          this.onTaskRemoved();
        }
      }
      this.emitChanged();
    };
    b.onProgress = (data: PanProgressData) => {
      const items = data.items;
      if (items !== undefined && items !== null) {
        for (let i = 0; i < items.length; i++) {
          const p = items[i];
          this.progress.set(p.id, p);
          const t = this.tasks.get(p.id);
          if (t !== undefined) {
            t.downloaded = p.downloaded;
            if (p.size > 0) {
              t.size = p.size;
            }
            t.speed = p.speed;
            t.eta = p.eta;
            t.conns = p.conns;
            t.phase = p.phase.length > 0 ? p.phase : t.phase;
          }
        }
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
        const arr = res as Object[];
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
      this.error = '网盘引擎异常：' + message;
      this.onError(this.error);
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
    this.error = '';
    this.dataDir = filesDir + '/pan-engine';
    this.downloadDir = defaultDownloadDir;
    const keyHex = await this.loadOrCreateKey();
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
      this.error = this.bridge.engineError.length > 0 ? this.bridge.engineError : '网盘引擎启动超时';
      throw new Error(this.error);
    }
    this.version = this.bridge.version;
    this.ready = true;
    // 复用原版设置与任务持久化：应用重启后重新同步队列
    try {
      const s = await this.call('getSettings', new Object(), 10000) as PanSettings;
      if (s !== undefined && s !== null) {
        this.settings = s;
      }
    } catch (e) {
      // 设置读取失败不阻断引擎使用
    }
    try {
      const listed = await this.call('listTasks', new Object(), 15000) as PanTaskView[];
      if (Array.isArray(listed)) {
        for (let i = 0; i < listed.length; i++) {
          this.tasks.set(listed[i].id, listed[i]);
        }
      }
    } catch (e) {
      // 队列同步失败下一次事件/操作会重试
    }
    try {
      const accs = await this.call('accounts', new Object(), 10000) as PanAccount[];
      if (Array.isArray(accs)) {
        this.accounts = accs;
      }
    } catch (e) {
    }
    this.pumpEvents();
    this.onReady();
    this.emitChanged();
  }

  private async loadOrCreateKey(): Promise<string> {
    try {
      const alias = stringToBytes(PAN_KEY_ALIAS);
      const query: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      query.set(asset.Tag.ALIAS, alias);
      query.set(asset.Tag.RETURN_TYPE, asset.ReturnType.ALL);
      const rows = await asset.query(query);
      if (rows.length > 0) {
        const secret = rows[0].get(asset.Tag.SECRET);
        if (secret instanceof Uint8Array && secret.length === 32) {
          return bytesToHex(secret);
        }
      }
      const random = cryptoFramework.createRandom();
      const generated = random.generateRandomSync(32);
      const keyBytes = new Uint8Array(generated.data);
      const attrs: asset.AssetMap = new Map<asset.Tag, asset.Value>();
      attrs.set(asset.Tag.ALIAS, alias);
      attrs.set(asset.Tag.SECRET, keyBytes);
      attrs.set(asset.Tag.ACCESSIBILITY, asset.Accessibility.DEVICE_POWERED_ON);
      attrs.set(asset.Tag.AUTH_TYPE, asset.AuthType.NONE);
      attrs.set(asset.Tag.SYNC_TYPE, asset.SyncType.NEVER);
      await asset.add(attrs);
      return bytesToHex(keyBytes);
    } catch (e) {
      // AssetStore 不可用时退回原版 Go 的沙箱 account.key Protector
      return '';
    }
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

  taskList(): PanTaskView[] {
    const out: PanTaskView[] = [];
    for (const task of this.tasks.values()) {
      out.push(task);
    }
    out.sort((a: PanTaskView, b: PanTaskView) => b.createdAt - a.createdAt);
    return out;
  }

  removedTaskIds(): string[] {
    const out: string[] = [];
    for (const id of this.removedIds.values()) {
      out.push(id);
    }
    return out;
  }

  async detect(text: string): Promise<PanDetectResult> {
    const p: PanDetectParams = { text: text };
    return await this.call('detect', p, 15000) as PanDetectResult;
  }

  async openShare(link: PanShareLink, pwd: string): Promise<PanOpenResult> {
    const p: PanOpenShareParams = { link: link, pwd: pwd };
    return await this.call('openShare', p, 45000) as PanOpenResult;
  }

  async listDir(sessionId: string, dirId: string): Promise<PanEntry[]> {
    const p: PanListDirParams = { sessionId: sessionId, dirId: dirId };
    return await this.call('listDir', p, 45000) as PanEntry[];
  }

  async addShareTasks(sessionId: string, entries: PanEntry[], saveDir: string, repeatBatch: string): Promise<PanAddTasksResult> {
    const p: PanAddTasksParams = { sessionId: sessionId, entries: entries, saveDir: saveDir, repeatBatch: repeatBatch };
    return await this.call('addShareTasks', p, 45000) as PanAddTasksResult;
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

  async removeTasks(ids: string[], deleteFile: boolean): Promise<PanRemovalReport> {
    const p: PanRemoveManyParams = { ids: ids, deleteFile: deleteFile };
    return await this.call('removeMany', p, 45000) as PanRemovalReport;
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
    const n = await this.call('retryFailed', new Object(), 10000) as number;
    return n ?? 0;
  }

  async refreshAccounts(): Promise<PanAccount[]> {
    const res = await this.call('accounts', new Object(), 10000) as PanAccount[];
    if (Array.isArray(res)) {
      this.accounts = res;
      this.emitChanged();
    }
    return this.accounts;
  }

  async startQR(provider: string): Promise<PanQRView> {
    const p: PanProviderParams = { provider: provider };
    return await this.call('startQR', p, 45000) as PanQRView;
  }

  async pollQR(provider: string, qrId: string): Promise<PanQRPoll> {
    const p: PanPollQRParams = { provider: provider, qrId: qrId };
    return await this.call('pollQR', p, 45000) as PanQRPoll;
  }

  async logout(provider: string): Promise<void> {
    const p: PanProviderParams = { provider: provider };
    await this.call('logout', p, 30000);
    await this.refreshAccounts();
  }

  async refreshAccount(provider: string, force: boolean): Promise<PanAccount> {
    const p: PanRefreshAccountParams = { provider: provider, force: force };
    return await this.call('refreshAccount', p, 30000) as PanAccount;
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

  private async reloadCaptchas(): Promise<void> {
    try {
      const arr = await this.call('pendingCaptchas', new Object(), 10000) as Object[];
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
