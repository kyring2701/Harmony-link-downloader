import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { BiliStatus, QrReply, RpcAck, RpcReply } from '../models/AppModels';
import { PythonBridge } from './PythonBridge';

interface LoginRpcJob {
  id: string;
  kind: string;
  gen: number;
  path: string;
  topic: string;
}

/**
 * B站登录状态与二维码生命周期。
 * 所有网络请求通过 bridge.rpcSubmit 交给 Python 后台线程，使用代数令牌丢弃旧结果。
 */
export class LoginService {
  bridge: PythonBridge;
  filesDir: string = '';

  onQrState: (uri: string, message: string) => void = () => {};
  onBiliStatus: (status: BiliStatus) => void = () => {};
  onNotice: (message: string) => void = () => {};
  onError: (message: string) => void = () => {};
  onGeneric: (topic: string, result: Object | null, error: string) => void = () => {};

  private qrGen: number = 0;
  private statusGen: number = 0;
  private qrActive: boolean = false;
  private qrReady: boolean = false;
  private pollInFlight: boolean = false;
  private poleFailures: number = 0;
  private qrTimer: number = -1;
  private rpcTimer: number = -1;
  private pending: LoginRpcJob[] = [];
  private lastQrPath: string = '';

  constructor(bridge: PythonBridge) {
    this.bridge = bridge;
  }

  private ensureRpcTimer(): void {
    if (this.rpcTimer >= 0) {
      return;
    }
    this.rpcTimer = setInterval(() => {
      this.drainRpc();
    }, 120);
  }

  private parseObject(raw: Object | null | undefined): Object | null {
    if (raw === null || raw === undefined) {
      return null;
    }
    if (typeof raw === 'string') {
      try {
        return JSON.parse(raw as string) as Object;
      } catch (e) {
        return null;
      }
    }
    return raw;
  }

  callRpcTopic(topic: string, name: string, argsJson: string, gen: number = 0): void {
    this.submit('generic', name, argsJson, gen, '', topic);
  }

  private submit(kind: string, name: string, argsJson: string, gen: number, path: string = '', topic: string = ''): void {
    let ack: RpcAck;
    try {
      ack = this.bridge.rpcSubmit(name, argsJson);
    } catch (e) {
      const err = e as Error;
      this.handleRpcFailure(kind, gen, err.message ?? String(e), topic);
      return;
    }
    if (!ack.ok || !ack.id) {
      this.handleRpcFailure(kind, gen, ack.error ?? '后台任务提交失败', topic);
      return;
    }
    this.pending.push({ id: ack.id, kind: kind, gen: gen, path: path, topic: topic });
    this.ensureRpcTimer();
  }

  private drainRpc(): void {
    if (this.pending.length === 0) {
      if (this.rpcTimer >= 0) {
        clearInterval(this.rpcTimer);
        this.rpcTimer = -1;
      }
      return;
    }
    const current = this.pending.slice();
    for (let i = 0; i < current.length; i++) {
      const job = current[i];
      let reply: RpcReply;
      try {
        reply = this.bridge.rpcTake(job.id);
      } catch (e) {
        const err = e as Error;
        this.removeJob(job.id);
        this.handleRpcFailure(job.kind, job.gen, err.message ?? String(e), job.topic);
        continue;
      }
      if (reply.state === 'pending') {
        continue;
      }
      this.removeJob(job.id);
      if (reply.state === 'done' && reply.ok) {
        this.handleRpcDone(job, reply);
      } else {
        this.handleRpcFailure(job.kind, job.gen, reply.error ?? '网络请求失败', job.topic);
      }
    }
  }

  private removeJob(id: string): void {
    for (let i = this.pending.length - 1; i >= 0; i--) {
      if (this.pending[i].id === id) {
        this.pending.splice(i, 1);
      }
    }
  }

  private handleRpcDone(job: LoginRpcJob, reply: RpcReply): void {
    if (job.kind === 'generic') {
      const generic = this.parseObject(reply.result) ?? null;
      this.onGeneric(job.topic, generic, generic === null ? '响应解析失败' : '');
      return;
    }
    if (job.kind === 'status') {
      if (job.gen !== this.statusGen) {
        return;
      }
      const st = (this.parseObject(reply.result) ?? {}) as BiliStatus;
      this.onBiliStatus(st ?? { offline: true, error: '账号状态为空' });
      return;
    }
    if (job.kind === 'logout') {
      if (job.gen !== this.statusGen) {
        return;
      }
      const st = (this.parseObject(reply.result) ?? {}) as BiliStatus;
      this.cancelQr();
      this.onBiliStatus(st ?? { logged_in: false });
      this.onNotice('已退出 B站登录');
      return;
    }
    if (job.gen !== this.qrGen) {
      return;
    }
    if (job.kind === 'qr_start') {
      if (!this.qrActive) {
        return;
      }
      const qr = (this.parseObject(reply.result) ?? null) as QrReply | null;
      if (!qr || qr.error) {
        this.stopQrTimer();
        this.qrReady = false;
        this.qrUri = '';
        this.onQrState('', qr?.error ?? '二维码生成失败');
        return;
      }
      this.qrReady = true;
      this.poleFailures = 0;
      this.onQrState(job.path.length > 0 ? fileUri.getUriFromPath(job.path) : '',
        '等待扫码… 可用另一台设备扫码，或截图后在 B站 App「扫一扫 → 相册」识别');
      this.startQrTimer();
      return;
    }
    if (job.kind === 'qr_poll') {
      this.pollInFlight = false;
      if (!this.qrActive) {
        return;
      }
      this.handleQrReply((this.parseObject(reply.result) ?? null) as QrReply | null);
    }
  }

  private handleQrReply(reply: QrReply | null): void {
    if (!reply) {
      this.handleQrFailure('查询登录状态失败: 空响应');
      return;
    }
    if ((reply.error ?? '').length > 0) {
      this.handleQrFailure('查询登录状态失败: ' + (reply.error ?? ''));
      return;
    }
    const state = reply.status ?? 'error';
    if (state === 'success') {
      const st: BiliStatus = {
        logged_in: reply.logged_in,
        name: reply.name,
        vip_label: reply.vip_label
      };
      this.finishQr('登录成功', true);
      this.onBiliStatus(st);
      this.onNotice('B站登录成功' + ((reply.name ?? '').length > 0 ? '：' + reply.name : ''));
      this.refreshStatus();
    } else if (state === 'waiting') {
      this.poleFailures = 0;
      this.onQrState(this.qrUri, '等待扫码… 可用另一台设备扫码，或截图后在 B站 App「扫一扫 → 相册」识别');
    } else if (state === 'scanned') {
      this.poleFailures = 0;
      this.onQrState(this.qrUri, '已扫码，请在手机上确认登录…');
    } else if (state === 'expired') {
      this.finishQr('二维码已过期，请点击“刷新二维码”', false);
    } else {
      this.handleQrFailure('查询登录状态失败: ' + (reply.msg ?? '请稍后重试'));
    }
  }

  private handleQrFailure(message: string): void {
    this.pollInFlight = false;
    if (!this.qrActive) {
      return;
    }
    this.poleFailures++;
    if (this.poleFailures >= 4) {
      this.stopQrTimer();
      this.qrReady = false;
      this.onQrState(this.qrUri, message + '（已停止自动轮询，请点击刷新二维码）');
    } else {
      this.onQrState(this.qrUri, '网络异常，正在重试… ' + message);
    }
  }

  private handleRpcFailure(kind: string, gen: number, message: string, topic: string = ''): void {
    if (kind === 'generic') {
      this.onGeneric(topic, null, message);
      return;
    }
    if (kind === 'status') {
      if (gen === this.statusGen) {
        this.onError('刷新 B站账号状态失败: ' + message);
      }
      return;
    }
    if (kind === 'logout') {
      if (gen === this.statusGen) {
        this.onError('退出登录失败: ' + message);
      }
      return;
    }
    if (gen !== this.qrGen) {
      return;
    }
    if (kind === 'qr_start') {
      this.stopQrTimer();
      this.qrReady = false;
      this.qrUri = '';
      this.onQrState('', '二维码生成失败: ' + message);
      return;
    }
    if (kind === 'qr_poll') {
      this.handleQrFailure('查询登录状态失败: ' + message);
    }
  }

  private startQrTimer(): void {
    this.stopQrTimer();
    if (!this.qrActive || !this.qrReady) {
      return;
    }
    this.qrTimer = setInterval(() => {
      this.pollQr();
    }, 3000);
  }

  private stopQrTimer(): void {
    if (this.qrTimer >= 0) {
      clearInterval(this.qrTimer);
      this.qrTimer = -1;
    }
  }

  private unlinkQrFile(): void {
    if (this.lastQrPath.length > 0) {
      const path = this.lastQrPath;
      this.lastQrPath = '';
      try {
        fs.unlinkSync(path);
      } catch (e) {
      }
    }
  }

  private finishQr(message: string, success: boolean): void {
    this.qrActive = false;
    this.qrReady = false;
    this.qrGen++;
    this.pollInFlight = false;
    this.stopQrTimer();
    this.qrUri = '';
    this.unlinkQrFile();
    this.onQrState('', message);
  }

  private pollQr(): void {
    if (!this.qrActive || !this.qrReady || this.pollInFlight) {
      return;
    }
    this.pollInFlight = true;
    this.submit('qr_poll', 'qr_poll', '{}', this.qrGen);
  }

  private qrUri: string = '';

  refreshStatus(): void {
    this.statusGen++;
    this.submit('status', 'bili_status', '{}', this.statusGen);
  }

  startQr(): void {
    this.cancelQr();
    const gen = ++this.qrGen;
    this.qrActive = true;
    this.qrReady = false;
    this.pollInFlight = false;
    this.poleFailures = 0;
    this.qrUri = '';
    this.onQrState('', '正在获取二维码…');
    try {
      const dir = this.filesDir + '/qr';
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const path = dir + '/bili_qr_' + Date.now().toString() + '.png';
      this.lastQrPath = path;
      this.submit('qr_start', 'qr_start', JSON.stringify({ out_png: path }), gen, path);
    } catch (e) {
      const err = e as Error;
      this.finishQr('二维码生成失败: ' + (err.message ?? String(e)), false);
      this.onNotice('B站登录二维码生成失败: ' + (err.message ?? String(e)));
    }
  }

  cancelQr(): void {
    this.qrActive = false;
    this.qrReady = false;
    this.qrGen++;
    this.pollInFlight = false;
    this.stopQrTimer();
    this.qrUri = '';
    this.unlinkQrFile();
    this.onQrState('', '');
  }

  pauseQr(): void {
    this.stopQrTimer();
  }

  resumeQr(): void {
    if (this.qrActive && this.qrReady && this.qrTimer < 0) {
      this.startQrTimer();
    }
  }

  logout(): void {
    this.statusGen++;
    this.submit('logout', 'bili_logout', '{}', this.statusGen);
  }

  dispose(): void {
    this.cancelQr();
    this.statusGen++;
    if (this.rpcTimer >= 0) {
      clearInterval(this.rpcTimer);
      this.rpcTimer = -1;
    }
    this.pending = [];
  }
}
