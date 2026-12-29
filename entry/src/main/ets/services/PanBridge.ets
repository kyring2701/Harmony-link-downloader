import pan from 'libpanbridge.so';
import {
  PanAccount, PanAddProgress, PanAddTasksResult, PanDetectResult, PanEntry, PanOpenResult,
  PanProgressData, PanProgressItem, PanQRPoll, PanQRView, PanReadyData, PanRemovalReport, PanSettings,
  PanShareLink, PanTaskView, PanTasksData, PanWireMessage, PanXunleiWeb
} from '../models/PanModels';

interface PanPending {
  resolve: (value: Object) => void;
  reject: (reason: Error) => void;
  timer: number;
}

interface PanWireRequest {
  id: number;
  method: string;
  params: Object;
}

/** 通过 libpanengine.so 的 NAPI 桥接复用原版 pan-engine 命令与事件协议。 */
export class PanBridge {
  seq: number = 1;
  ready: boolean = false;
  version: string = '';
  engineError: string = '';
  onReady: (version: string) => void = () => {};
  onTasks: (data: PanTasksData) => void = () => {};
  onProgress: (data: PanProgressData) => void = () => {};
  onAddProgress: (data: PanAddProgress) => void = () => {};
  onListProgress: (data: Object) => void = () => {};
  onCaptcha: () => void = () => {};
  onCleanupWarning: (data: Object) => void = () => {};
  onFatal: (message: string) => void = () => {};
  onXunleiWeb: (req: PanXunleiWeb) => void = () => {};
  onProtocolError: (message: string) => void = () => {};
  private pending: Map<number, PanPending> = new Map<number, PanPending>();

  initEngine(dataDir: string, downloadDir: string, version: string, accountKeyHex: string): string {
    this.engineError = '';
    return pan.init(dataDir, downloadDir, version, accountKeyHex);
  }

  invoke(method: string, params: Object, timeoutMs: number = 30000,
    onRequestId?: (requestId: number) => void): Promise<Object> {
    return new Promise<Object>((resolve, reject) => {
      if (!this.ready && method !== 'ping') {
        reject(new Error('网盘服务尚未就绪'));
        return;
      }
      const id = this.seq++;
      if (onRequestId !== undefined) {
        onRequestId(id);
      }
      const req: PanWireRequest = { id: id, method: method, params: params };
      const err = pan.invoke(JSON.stringify(req));
      if (err.length > 0) {
        reject(new Error(method + ' invoke error: ' + err));
        return;
      }
      const timer = setTimeout(() => {
        if (this.pending.has(id)) {
          this.pending.delete(id);
          reject(new Error('等待网盘服务响应超时：' + method));
        }
      }, timeoutMs);
      this.pending.set(id, { resolve: resolve, reject: reject, timer: timer });
    });
  }

  /** 原版无回复命令（例如按请求号 cancel）：以 id=0 发送，不占用待回复表。 */
  notify(method: string, params: Object): void {
    if (!this.ready) {
      return;
    }
    const req: PanWireRequest = { id: 0, method: method, params: params };
    pan.invoke(JSON.stringify(req));
  }

  /** 拉取并分发一批原版事件/回复；返回本次处理的行数。 */
  pump(): number {
    let total = 0;
    for (let round = 0; round < 32; round++) {
      const raw = pan.pollEvents();
      if (raw.length === 0) {
        break;
      }
      const lines = raw.split('\n');
      for (let i = 0; i < lines.length; i++) {
        const line = lines[i];
        if (line.length === 0) {
          continue;
        }
        total++;
        try {
          const parsed = JSON.parse(line) as Object;
          if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
            this.onProtocolError('事件协议解析失败: 消息必须是对象');
            continue;
          }
          this.consume(parsed as PanWireMessage);
        } catch (e) {
          // 单行异常不阻断其它原版回复和关键事件，但明确上报，便于诊断协议不兼容
          this.onProtocolError('事件协议解析失败: 非合法 JSON');
        }
      }
      if (raw.split('\n').length < 256) {
        break;
      }
    }
    return total;
  }

  private consume(msg: PanWireMessage): void {
    if (msg.id !== undefined && msg.id !== null && msg.method === undefined) {
      const wait = this.pending.get(msg.id);
      if (wait !== undefined) {
        this.pending.delete(msg.id);
        clearTimeout(wait.timer);
        if (msg.error !== undefined && msg.error !== null) {
          if (typeof msg.error !== 'string') {
            wait.reject(new Error('网盘接口错误字段类型不兼容'));
            return;
          }
          if (msg.error.length > 0) {
            wait.reject(new Error(msg.error));
            return;
          }
        }
        {
          wait.resolve(msg.result !== undefined && msg.result !== null ? msg.result : new Object());
        }
      }
      return;
    }
    const event = msg.event ?? '';
    if (msg.event !== undefined && msg.event !== null && typeof msg.event !== 'string') {
      this.onProtocolError('事件协议解析失败: event 必须是字符串');
      return;
    }
    const data = msg.data ?? new Object();
    switch (event) {
      case 'ready': {
        const ready = data as PanReadyData;
        this.version = ready.version ?? '';
        this.ready = true;
        this.onReady(this.version);
        break;
      }
      case 'tasks':
        this.onTasks(data as PanTasksData);
        break;
      case 'progress':
        this.onProgress(data as PanProgressData);
        break;
      case 'addProgress':
        this.onAddProgress(data as PanAddProgress);
        break;
      case 'listProgress':
        this.onListProgress(data);
        break;
      case 'captcha':
        this.onCaptcha();
        break;
      case 'cleanupWarning':
        this.onCleanupWarning(data);
        break;
      case 'xunleiWeb':
        this.onXunleiWeb(data as PanXunleiWeb);
        break;
      case 'error':
      case 'fatal': {
        this.engineError = JSON.stringify(data);
        this.onFatal(this.engineError);
        break;
      }
      default:
        break;
    }
  }

  shutdown(): string {
    for (const entry of this.pending.values()) {
      clearTimeout(entry.timer);
      entry.reject(new Error('网盘服务已关闭'));
    }
    this.pending.clear();
    this.ready = false;
    const res = pan.shutdown();
    return res;
  }
}
