import linkdown from 'liblinkdown.so';
import { Ack, CallReply, PollReply } from '../models/AppModels';

/**
 * Thin typed facade over the NAPI `linkdown` module.
 * Keeps native method names, JSON payload keys and return semantics in one place.
 */
export class PythonBridge {
  initRuntime(pyHome: string): string {
    return linkdown.init(pyHome);
  }

  initCore(filesDir: string, cacheDir: string, connections: number, codecPref: string, showHdr: boolean): Ack {
    const raw = linkdown.invoke('init', JSON.stringify({
      files_dir: filesDir,
      cache_dir: cacheDir,
      connections: connections,
      codec_pref: codecPref,
      show_hdr: showHdr,
    }));
    return JSON.parse(raw) as Ack;
  }

  parse(url: string, requestId: string = ''): Ack {
    const raw = linkdown.invoke('parse', JSON.stringify({ url: url, request_id: requestId }));
    return JSON.parse(raw) as Ack;
  }

  download(key: string, index: number, wantSubs: boolean, outDir: string = '', taskId: string = '',
    tag: string = ''): Ack {
    const raw = linkdown.invoke('download', JSON.stringify({
      key: key,
      index: index,
      want_subs: wantSubs,
      out_dir: outDir,
      task_id: taskId,
      tag: tag,
    }));
    return JSON.parse(raw) as Ack;
  }

  /** 应用重启后重试：重新解析原链接，再把所选档位下载到原目录（保留临时文件）。 */
  restartDownload(sourceUrl: string, index: number, tag: string, wantSubs: boolean, outDir: string,
    taskId: string): Ack {
    const raw = linkdown.invoke('download', JSON.stringify({
      key: '',
      index: index,
      tag: tag,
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

  remux(videoPath: string, audioPath: string, outPath: string): string {
    return linkdown.remux(videoPath, audioPath, outPath);
  }
}
