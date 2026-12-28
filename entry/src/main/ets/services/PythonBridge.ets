import linkdown from 'liblinkdown.so';
import { Ack, CallReply, ExtractResult, PollReply, RpcAck, RpcReply } from '../models/AppModels';

/**
 * Thin typed facade over the NAPI `linkdown` module.
 * Keeps native method names, JSON payload keys and return semantics in one place.
 */
export class PythonBridge {
  initRuntime(pyHome: string): string {
    return linkdown.init(pyHome);
  }

  initCore(filesDir: string, cacheDir: string, connections: number, codecPref: string, showHdr: boolean,
    speedLimitKB: number = 0): Ack {
    const raw = linkdown.invoke('init', JSON.stringify({
      files_dir: filesDir,
      cache_dir: cacheDir,
      connections: connections,
      codec_pref: codecPref,
      show_hdr: showHdr,
      speed_limit_kb: speedLimitKB,
    }));
    return JSON.parse(raw) as Ack;
  }

  /** 应用级下载限速（KB/s，0 表示不限速）；视频与网盘设置共用该值。 */
  setSpeedLimitKB(speedLimitKB: number): Ack {
    const raw = linkdown.invoke('set_speed_limit', JSON.stringify({ speed_limit_kb: speedLimitKB }));
    return JSON.parse(raw) as Ack;
  }

  parse(url: string, requestId: string = ''): Ack {
    const raw = linkdown.invoke('parse', JSON.stringify({ url: url, request_id: requestId }));
    return JSON.parse(raw) as Ack;
  }

  /** 统一入口：从分享文案/多行文本提取真实 URL（复用上游 app/core/links.py）。 */
  extractLinks(text: string): ExtractResult {
    try {
      const raw = linkdown.invoke('extract_links', JSON.stringify({ text: text }));
      return JSON.parse(raw) as ExtractResult;
    } catch (e) {
      return { ok: false, urls: [], error: '链接识别失败，请重试' };
    }
  }

  download(key: string, index: number, wantSubs: boolean, outDir: string = '', taskId: string = '',
    tag: string = '', choice: string = ''): Ack {
    const raw = linkdown.invoke('download', JSON.stringify({
      key: key,
      index: index,
      choice: choice,
      want_subs: wantSubs,
      out_dir: outDir,
      task_id: taskId,
      tag: tag,
    }));
    return JSON.parse(raw) as Ack;
  }

  /** 应用重启后重试：重新解析原链接，再把所选档位下载到原目录（保留临时文件）。 */
  restartDownload(sourceUrl: string, index: number, tag: string, wantSubs: boolean, outDir: string,
    taskId: string, choice: string = ''): Ack {
    const raw = linkdown.invoke('download', JSON.stringify({
      key: '',
      index: index,
      tag: tag,
      choice: choice,
      want_subs: wantSubs,
      out_dir: outDir,
      task_id: taskId,
      reparse_url: sourceUrl,
    }));
    return JSON.parse(raw) as Ack;
  }

  cancel(): Ack {
    const raw = linkdown.invoke('cancel', '');
    return JSON.parse(raw) as Ack;
  }

  pause(): Ack {
    const raw = linkdown.invoke('cancel', JSON.stringify({ mode: 'pause' }));
    return JSON.parse(raw) as Ack;
  }

  releaseKeys(): Ack {
    const raw = linkdown.invoke('release_keys', '');
    return JSON.parse(raw) as Ack;
  }

  /** 任务持有解析 key：排队/暂停期间不被后续解析淘汰。 */
  pinKey(taskId: string, key: string): Ack {
    const raw = linkdown.invoke('pin_task_key', JSON.stringify({ task_id: taskId, key: key }));
    return JSON.parse(raw) as Ack;
  }

  unpinKey(taskId: string): Ack {
    const raw = linkdown.invoke('unpin_task_key', JSON.stringify({ task_id: taskId }));
    return JSON.parse(raw) as Ack;
  }

  poll(): PollReply {
    const raw = linkdown.invoke('poll', '');
    return JSON.parse(raw) as PollReply;
  }

  call(name: string, argsJson: string): CallReply {
    const raw = linkdown.invoke('call', '{"name":' + JSON.stringify(name) + ',"args":' + argsJson + '}');
    return JSON.parse(raw) as CallReply;
  }

  callText(name: string, argsJson: string): string {
    const reply = this.call(name, argsJson);
    if (!reply.ok) {
      throw new Error(reply.error ?? '接口调用失败');
    }
    if (reply.result === undefined || reply.result === null) {
      return '';
    }
    return String(reply.result);
  }

  /** 把网络型桥接调用提交到 Python 后台线程，立即返回任务 id。 */
  rpcSubmit(name: string, argsJson: string): RpcAck {
    const raw = linkdown.invoke('rpc_submit', '{"name":' + JSON.stringify(name) + ',"args":' + argsJson + '}');
    return JSON.parse(raw) as RpcAck;
  }

  /** 非阻塞收取后台调用结果；pending 时继续轮询。 */
  rpcTake(id: string): RpcReply {
    const raw = linkdown.invoke('rpc_take', JSON.stringify({ id: id }));
    return JSON.parse(raw) as RpcReply;
  }

  remux(videoPath: string, audioPath: string, outPath: string): string {
    return linkdown.remux(videoPath, audioPath, outPath);
  }
}
