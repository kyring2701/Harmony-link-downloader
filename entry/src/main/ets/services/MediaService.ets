import ffmpegwrap, { MediaProgressInfo, MediaProcessRequest, MediaProcessResult } from 'libffmpegwrap.so';

export interface MediaStream {
  index: number;
  type: string;
  codec: string;
  width: number;
  height: number;
  fps: number;
  sample_rate: number;
  channels: number;
  bit_rate: number;
  duration: number;
}

export interface MediaInfo {
  format: string;
  duration: number;
  bitrate: number;
  streams: MediaStream[];
  error?: string;
}

export interface MediaOutput {
  ok: boolean;
  error: string;
  output: string;
  doneMs: number;
  totalMs: number;
}

/** 进程内 FFmpeg（LGPL，静态链接到 libffmpegcore.so）的 ArkTS 门面。 */
export class MediaService {
  static version(): string {
    return ffmpegwrap.version();
  }

  static probe(path: string): MediaInfo | null {
    try {
      const raw = ffmpegwrap.probe(path);
      const info = JSON.parse(raw) as MediaInfo;
      if (info.error && info.error.length > 0) {
        return null;
      }
      return info;
    } catch (e) {
      return null;
    }
  }

  static async process(request: MediaProcessRequest): Promise<MediaOutput> {
    const r = await ffmpegwrap.process(request);
    const res = r as MediaProcessResult;
    return {
      ok: res.ok,
      error: res.error ?? '',
      output: res.output ?? request.output,
      doneMs: res.doneMs ?? 0,
      totalMs: res.totalMs ?? 0
    };
  }

  static progress(): MediaProgressInfo {
    return ffmpegwrap.progress();
  }

  static cancel(): void {
    try {
      ffmpegwrap.cancel();
    } catch (e) {
    }
  }

  static audioCodecFor(target: string, info: MediaInfo | null): string {
    let codec = '';
    if (info) {
      for (let i = 0; i < info.streams.length; i++) {
        if (info.streams[i].type === 'audio') {
          codec = info.streams[i].codec;
          break;
        }
      }
    }
    if (target === 'm4a') {
      return (codec === 'aac' || codec === 'aac_latm') ? 'copy' : '';
    }
    if (target === 'mp3') {
      return codec === 'mp3' ? 'copy' : 'libmp3lame';
    }
    if (target === 'flac') {
      return codec === 'flac' ? 'copy' : 'flac';
    }
    return '';
  }
}
