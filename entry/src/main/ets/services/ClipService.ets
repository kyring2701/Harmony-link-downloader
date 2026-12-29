import { PortEvent, PortData } from '../models/AppModels';
import { PythonBridge } from './PythonBridge';
import { MediaService, MediaOutput } from './MediaService';
import { MediaProcessRequest } from 'libffmpegwrap.so';

export interface ClipStream {
  kind?: string;
  id?: number;
  size?: number;
  path?: string;
  offset?: number;
}

export interface ClipPrepareResult {
  ok: boolean;
  title: string;
  tag: string;
  index: number;
  choice: string;
  ext: string;
  note: string;
  cover: boolean;
  streams: ClipStream[];
  cancelled: boolean;
  whole: boolean;
  error: string;
}

export interface ClipErrorResult {
  error: string;
  whole: boolean;
  cancelled: boolean;
}

function asNumber(v: Object | undefined, fallback: number): number {
  return typeof v === 'number' && isFinite(v as number) ? v as number : fallback;
}

function asString(v: Object | undefined, fallback: string): string {
  return typeof v === 'string' ? v as string : fallback;
}

/**
 * 原版片段业务适配：clip_prepare/clip_read/clip_error/clip_close 经 PythonBridge 调用，
 * 本地区间处理复用进程内 FFmpeg（MediaService）。只负责协议与生命周期，不重写原版算法。
 */
export class ClipService {
  private bridge: PythonBridge;
  private waiters: Map<string, (ev: PortEvent) => void> = new Map<string, (ev: PortEvent) => void>();
  private openIds: number[] = [];
  private seq: number = 0;

  constructor(bridge: PythonBridge) {
    this.bridge = bridge;
  }

  /** 由事件轮询方（DownloadService.onClipEvent）转发 clip_ready。 */
  onEvent(ev: PortEvent): void {
    if (ev.event !== 'clip_ready' || (ev.request_id ?? '').length === 0) {
      return;
    }
    const id = ev.request_id ?? '';
    const waiter = this.waiters.get(id);
    if (waiter !== undefined) {
      this.waiters.delete(id);
      waiter(ev);
    }
  }

  prepare(key: string, index: number | string, start: number, end: number, outDir: string,
    timeoutMs: number = 30000): Promise<ClipPrepareResult> {
    const requestId = 'clip-' + Date.now().toString() + '-' + (++this.seq).toString();
    return new Promise<ClipPrepareResult>((resolve) => {
      let finished = false;
      const finish = (res: ClipPrepareResult): void => {
        if (finished) {
          return;
        }
        finished = true;
        clearTimeout(timer);
        resolve(res);
      };
      const timer = setTimeout(() => {
        this.waiters.delete(requestId);
        finish(ClipService.failure('片段准备超时，请重试', false));
      }, timeoutMs);
      this.waiters.set(requestId, (ev: PortEvent) => {
        const res = ClipService.fromEvent(ev);
        for (let i = 0; i < res.streams.length; i++) {
          const sid = res.streams[i].id;
          if (typeof sid === 'number') {
            this.track(sid);
          }
        }
        finish(res);
      });
      const ack = this.bridge.clipPrepare(key, index, start, end, outDir, requestId);
      if (!ack.ok) {
        this.waiters.delete(requestId);
        finish(ClipService.failure(ack.error ?? '片段准备启动失败', false));
      }
    });
  }

  private static failure(error: string, cancelled: boolean): ClipPrepareResult {
    return {
      ok: false, title: '', tag: '', index: 0, choice: '', ext: '', note: '', cover: false,
      streams: [], cancelled: cancelled, whole: false, error: error
    };
  }

  private static fromEvent(ev: PortEvent): ClipPrepareResult {
    const raw: Object = ev.data === undefined ? new Object() : ev.data as Object;
    const extra = raw as PortData;
    const data: Object | undefined = extra.extra !== undefined ? extra.extra as Object : raw;
    const obj = (data !== undefined && data !== null) ? data as Record<string, Object> : {} as Record<string, Object>;
    const err = asString(obj['error'], ev.message ?? '');
    const streams: ClipStream[] = [];
    const list = obj['streams'];
    if (Array.isArray(list)) {
      const arr = list as Object[];
      for (let i = 0; i < arr.length; i++) {
        const s = arr[i] as Record<string, Object>;
        const item: ClipStream = {};
        if (typeof s['kind'] === 'string') {
          item.kind = s['kind'] as string;
        }
        if (typeof s['id'] === 'number') {
          item.id = s['id'] as number;
        }
        if (typeof s['size'] === 'number') {
          item.size = s['size'] as number;
        }
        if (typeof s['path'] === 'string') {
          item.path = s['path'] as string;
        }
        if (typeof s['offset'] === 'number') {
          item.offset = s['offset'] as number;
        }
        streams.push(item);
      }
    }
    const res: ClipPrepareResult = {
      ok: err.length === 0,
      title: asString(obj['title'], asString(extra.title, '')),
      tag: asString(obj['tag'], ''),
      index: asNumber(obj['index'], 0),
      choice: asString(obj['choice'], ''),
      ext: asString(obj['ext'], ''),
      note: asString(obj['note'], ''),
      cover: obj['cover'] === true,
      streams: streams,
      cancelled: obj['cancelled'] === true,
      whole: obj['whole'] === true,
      error: err
    };
    return res;
  }

  /** 读取原版直链片段的 [start,end) 字节（base64 由桥接返回，单个分块上限 2 MiB）。 */
  readChunk(id: number, start: number, end: number): string {
    const reply = this.bridge.clipRead(id, start, end);
    if (!reply.ok) {
      throw new Error(reply.error ?? '片段读取失败');
    }
    return reply.data ?? '';
  }

  errorDetail(id: number): ClipErrorResult {
    const raw = this.bridge.clipError(id);
    if (raw.length === 0) {
      return { error: '', whole: false, cancelled: false };
    }
    try {
      const obj = JSON.parse(raw) as Record<string, Object>;
      if (obj !== null && typeof obj === 'object') {
        return {
          error: asString(obj['error'], raw),
          whole: obj['whole'] === true,
          cancelled: obj['cancelled'] === true
        };
      }
    } catch (e) {
    }
    return { error: raw, whole: false, cancelled: false };
  }

  error(id: number): string {
    return this.errorDetail(id).error;
  }

  close(id: number): void {
    try {
      this.bridge.clipClose(id);
    } catch (e) {
    }
  }

  closeAll(): void {
    for (let i = 0; i < this.openIds.length; i++) {
      this.close(this.openIds[i]);
    }
    this.openIds = [];
  }

  track(id: number): void {
    if (this.openIds.indexOf(id) < 0) {
      this.openIds.push(id);
    }
  }

  /** 原版无法只下片段时，使用本地已有媒体按时间区间流复制/音频提取（复用 MediaService）。 */
  async processRange(input: string, output: string, startSec: number, endSec: number,
    audioOnly: boolean, audioCodec: string = 'copy'): Promise<MediaOutput> {
    const start = Math.max(0, startSec);
    const duration = endSec - start;
    if (duration <= 0) {
      return { ok: false, error: '时间区间无效', output: output, doneMs: 0, totalMs: 0 };
    }
    const req: MediaProcessRequest = {
      inputs: [input],
      output: output,
      audioOnly: audioOnly,
      audioCodec: audioOnly ? audioCodec : 'copy',
      audioBitrate: 0,
      start: start,
      duration: duration,
      title: ''
    };
    return MediaService.process(req);
  }
}
