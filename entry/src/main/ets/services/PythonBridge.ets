import linkdown from 'liblinkdown.so';
import { Ack, CallReply, ExtractResult, PollReply, RpcAck, RpcReply } from '../models/AppModels';

function parseReplyObject(raw: string): Object | null {
  try {
    const v = JSON.parse(raw) as Object;
    if (v === null || v === undefined || typeof v !== 'object' || Array.isArray(v)) {
      return null;
    }
    return v;
  } catch (e) {
    return null;
  }
}

function parseAck(raw: string, label: string): Ack {
  const v = parseReplyObject(raw);
  if (v === null) {
    return { ok: false, error: '协议回复解析失败: ' + label };
  }
  return v as Ack;
}

function parsePollReply(raw: string): PollReply {
  const v = parseReplyObject(raw);
  if (v === null) {
    return { ok: false, error: '协议回复解析失败: poll', events: [] };
  }
  return v as PollReply;
}

function parseCallReply(raw: string): CallReply {
  const v = parseReplyObject(raw);
  if (v === null) {
    return { ok: false, error: '协议回复解析失败: call' };
  }
  return v as CallReply;
}

function parseRpcAck(raw: string): RpcAck {
  const v = parseReplyObject(raw);
  if (v === null) {
    return { ok: false, error: '协议回复解析失败: rpc_submit' };
  }
  return v as RpcAck;
}

function parseRpcReply(raw: string): RpcReply {
  const v = parseReplyObject(raw);
  if (v === null) {
    return { ok: false, error: '协议回复解析失败: rpc_take' };
  }
  return v as RpcReply;
}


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
    return parseAck(raw, 'invoke');
  }

  /** 应用级下载限速（KB/s，0 表示不限速）；视频与网盘设置共用该值。 */
  setProxy(proxy: string): Ack {
    const raw = linkdown.invoke('set_proxy', JSON.stringify({ proxy: proxy }));
    return parseAck(raw, 'invoke');
  }

  setSpeedLimitKB(speedLimitKB: number): Ack {
    const raw = linkdown.invoke('set_speed_limit', JSON.stringify({ speed_limit_kb: speedLimitKB }));
    return parseAck(raw, 'invoke');
  }

  parse(url: string, requestId: string = ''): Ack {
    const raw = linkdown.invoke('parse', JSON.stringify({ url: url, request_id: requestId }));
    return parseAck(raw, 'invoke');
  }

  /** 统一入口：从分享文案/多行文本提取真实 URL（复用上游 app/core/links.py）。 */
  extractLinks(text: string): ExtractResult {
    try {
      const raw = linkdown.invoke('extract_links', JSON.stringify({ text: text }));
      const obj = parseReplyObject(raw);
      if (obj === null) {
        return { ok: false, urls: [], error: '协议回复解析失败: extract_links' };
      }
      return obj as ExtractResult;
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
    return parseAck(raw, 'invoke');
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
    return parseAck(raw, 'invoke');
  }

  cancel(): Ack {
    const raw = linkdown.invoke('cancel', '');
    return parseAck(raw, 'invoke');
  }

  pause(): Ack {
    const raw = linkdown.invoke('cancel', JSON.stringify({ mode: 'pause' }));
    return parseAck(raw, 'invoke');
  }

  releaseKeys(): Ack {
    const raw = linkdown.invoke('release_keys', '');
    return parseAck(raw, 'invoke');
  }

  /** 任务持有解析 key：排队/暂停期间不被后续解析淘汰。 */
  pinKey(taskId: string, key: string): Ack {
    const raw = linkdown.invoke('pin_task_key', JSON.stringify({ task_id: taskId, key: key }));
    return parseAck(raw, 'invoke');
  }

  unpinKey(taskId: string): Ack {
    const raw = linkdown.invoke('unpin_task_key', JSON.stringify({ task_id: taskId }));
    return parseAck(raw, 'invoke');
  }

  poll(): PollReply {
    const raw = linkdown.invoke('poll', '');
    return parsePollReply(raw);
  }

  call(name: string, argsJson: string): CallReply {
    const raw = linkdown.invoke('call', '{"name":' + JSON.stringify(name) + ',"args":' + argsJson + '}');
    return parseCallReply(raw);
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
    return parseRpcAck(raw);
  }

  /** 非阻塞收取后台调用结果；pending 时继续轮询。 */
  rpcTake(id: string): RpcReply {
    const raw = linkdown.invoke('rpc_take', JSON.stringify({ id: id }));
    return parseRpcReply(raw);
  }

  remux(videoPath: string, audioPath: string, outPath: string): string {
    return linkdown.remux(videoPath, audioPath, outPath);
  }
}
