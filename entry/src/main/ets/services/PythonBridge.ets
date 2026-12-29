import linkdown from 'liblinkdown.so';
import {
  Ack, CallReply, ClipReadReply, ExtractResult, PollReply, ResumeTokenReply, RpcAck, RpcReply
} from '../models/AppModels';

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

  parse(url: string, requestId: string = '', playlet: string = '', privatePick: string = '',
    probe: boolean = true): Ack {
    const raw = linkdown.invoke('parse', JSON.stringify({
      url: url,
      request_id: requestId,
      playlet: playlet,
      private_pick: privatePick,
      probe: probe
    }));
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
    tag: string = '', choice: string = '', pick: string = ''): Ack {
    const raw = linkdown.invoke('download', JSON.stringify({
      key: key,
      index: index,
      choice: choice,
      want_subs: wantSubs,
      out_dir: outDir,
      task_id: taskId,
      tag: tag,
      pick: pick,
    }));
    return parseAck(raw, 'invoke');
  }

  /** 应用重启后重试：重新解析原链接，再把所选档位下载到原目录（保留临时文件）。 */
  restartDownload(sourceUrl: string, index: number, tag: string, wantSubs: boolean, outDir: string,
    taskId: string, choice: string = '', videoKey: string = '', title: string = '',
    platform: string = '', uploader: string = '', duration: number = 0, pick: string = ''): Ack {
    const raw = linkdown.invoke('download', JSON.stringify({
      key: '',
      index: index,
      tag: tag,
      choice: choice,
      want_subs: wantSubs,
      out_dir: outDir,
      task_id: taskId,
      reparse_url: sourceUrl,
      video_key: videoKey,
      title: title,
      platform: platform,
      uploader: uploader,
      duration: duration,
      pick: pick,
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

  /** 原版恢复凭据：由历史解析记录 + 所选 choice 生成，重启后用于真实续传核验。 */
  resumeToken(key: string, choice: string): ResumeTokenReply {
    try {
      const raw = linkdown.invoke('resume_token', JSON.stringify({ key: key, choice: choice }));
      const obj = parseReplyObject(raw);
      if (obj === null) {
        return { ok: false, error: '恢复凭据协议解析失败' };
      }
      return obj as ResumeTokenReply;
    } catch (e) {
      return { ok: false, error: '恢复凭据获取失败' };
    }
  }

  /** 真实续传：交给 upstream video_resume 核实作品/档位/缓存，再下载到原目录。 */
  resumeDownload(token: string, outDir: string, taskId: string, wantSubs: boolean,
    choice: string = '', index: number = 0, pick: string = ''): Ack {
    const raw = linkdown.invoke('resume_download', JSON.stringify({
      token: token,
      out_dir: outDir,
      task_id: taskId,
      want_subs: wantSubs,
      choice: choice,
      index: index,
      pick: pick
    }));
    return parseAck(raw, 'invoke');
  }

  /** 原版 clip_prepare/clip_read/clip_error/clip_close 复用（数据面 base64 分块）。 */
  clipPrepare(key: string, index: number | string, start: number, end: number, outDir: string,
    requestId: string = ''): Ack {
    const raw = linkdown.invoke('clip_prepare', JSON.stringify({
      key: key, index: index, start: start, end: end, out_dir: outDir, request_id: requestId
    }));
    return parseAck(raw, 'invoke');
  }

  clipRead(id: number, start: number, end: number): ClipReadReply {
    try {
      const raw = linkdown.invoke('clip_read', JSON.stringify({ id: id, start: start, end: end }));
      const obj = parseReplyObject(raw);
      if (obj === null) {
        return { ok: false, error: '片段读取协议解析失败' };
      }
      return obj as ClipReadReply;
    } catch (e) {
      return { ok: false, error: '片段读取失败' };
    }
  }

  clipError(id: number): string {
    try {
      const raw = linkdown.invoke('clip_error', JSON.stringify({ id: id }));
      const obj = parseReplyObject(raw) as Record<string, Object> | null;
      if (obj === null || obj['ok'] !== true) {
        return '片段状态查询失败';
      }
      return typeof obj['error'] === 'string' ? obj['error'] as string : '';
    } catch (e) {
      return '片段状态查询失败';
    }
  }

  clipClose(id: number): Ack {
    const raw = linkdown.invoke('clip_close', JSON.stringify({ id: id }));
    return parseAck(raw, 'invoke');
  }

  /** 原版站点登录元数据（只含站点/域名/登录页，不含 Cookie 值）。 */
  loginSites(): Object | null {
    try {
      return parseReplyObject(linkdown.invoke('login_sites', '{}'));
    } catch (e) {
      return null;
    }
  }

  /** 运行时能力发现：版本化快照；失败返回 null 由 Capabilities 回退到编译期清单。 */
  runtimeCaps(): Object | null {
    try {
      return parseReplyObject(linkdown.invoke('runtime_caps', '{}'));
    } catch (e) {
      return null;
    }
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
