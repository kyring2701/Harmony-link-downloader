import { OptionItem, VideoInfo } from '../models/AppModels';

export interface FormatPick {
  index: number;
  error: string;
}

function optionHeight(o: OptionItem): number {
  if (typeof o.res === 'number' && o.res > 0) {
    return o.res;
  }
  const text = (o.tag ?? '') + ' ' + (o.label ?? '');
  const m = text.match(/(\d{3,4})\s*[pP]/);
  if (m) {
    return Number(m[1]);
  }
  if (text.indexOf('4K') >= 0 || text.indexOf('4k') >= 0) {
    return 2160;
  }
  return 0;
}

function isAudio(o: OptionItem): boolean {
  const text = (o.tag ?? '') + ' ' + (o.label ?? '');
  return o.kind === 'audio' || text.indexOf('仅音频') >= 0 || text.indexOf('音频') >= 0 ||
    text.indexOf('Audio') >= 0 || text.indexOf('audio') >= 0;
}

function isVideo(o: OptionItem): boolean {
  return !isAudio(o) && o.kind !== 'image' && o.kind !== 'text';
}

function audioKbps(o: OptionItem): number {
  const text = (o.label ?? '') + ' ' + (o.tag ?? '');
  const m = text.match(/(\d{2,4})\s*(?:kbps|k|K)/);
  return m ? Number(m[1]) : 0;
}

function audioRank(o: OptionItem): number {
  const text = ((o.label ?? '') + ' ' + (o.tag ?? '')).toLowerCase();
  let rank = audioKbps(o);
  if (text.indexOf('无损') >= 0 || text.indexOf('flac') >= 0 || text.indexOf('lossless') >= 0) {
    rank += 100000;
  }
  if (text.indexOf('杜比') >= 0 || text.indexOf('dolby') >= 0 || text.indexOf('全景声') >= 0) {
    rank += 50000;
  }
  return rank;
}

function pickAudio(opts: OptionItem[], compact: boolean): number {
  let best = -1;
  let bestScore = -1;
  for (let i = 0; i < opts.length; i++) {
    if (!isAudio(opts[i])) {
      continue;
    }
    const rank = audioRank(opts[i]);
    const score = compact ? (rank > 0 && rank < 50000 ? 100000 - rank : 1) : rank;
    if (score > bestScore) {
      best = i;
      bestScore = score;
    }
  }
  return best;
}

/** 与解析结果卡片和实际下载共用：返回索引，-1 表示当前约束下不可下载。 */
export function pickDefaultFormat(info: VideoInfo, defaultRes: number, audioOnly: boolean,
  audioQuality: string): FormatPick {
  const opts = info.options ?? [];
  if (opts.length === 0) {
    if (audioOnly) {
      return { index: -1, error: '该内容没有可用的音频流，未自动回退为完整视频' };
    }
    return { index: 0, error: '' };
  }
  if (audioOnly) {
    const index = pickAudio(opts, audioQuality === 'compact');
    if (index < 0) {
      return { index: -1, error: '该视频没有可用的音频流，未自动回退为完整视频' };
    }
    return { index: index, error: '' };
  }
  let lowest = -1;
  let lowestH = 0;
  let highest = -1;
  let highestH = 0;
  let firstVideo = -1;
  for (let i = 0; i < opts.length; i++) {
    if (!isVideo(opts[i])) {
      continue;
    }
    if (firstVideo < 0) {
      firstVideo = i;
    }
    const h = optionHeight(opts[i]);
    if (h > 0 && (highest < 0 || h > highestH)) {
      highest = i;
      highestH = h;
    }
    if (h > 0 && (lowest < 0 || h < lowestH)) {
      lowest = i;
      lowestH = h;
    }
  }
  if (firstVideo < 0) {
    return { index: 0, error: '' };
  }
  if (defaultRes <= 0) {
    return { index: highest >= 0 ? highest : firstVideo, error: '' };
  }
  let bestUnder = -1;
  let bestUnderH = 0;
  for (let i = 0; i < opts.length; i++) {
    if (!isVideo(opts[i])) {
      continue;
    }
    const h = optionHeight(opts[i]);
    if (h > 0 && h <= defaultRes && (bestUnder < 0 || h > bestUnderH)) {
      bestUnder = i;
      bestUnderH = h;
    }
  }
  if (bestUnder >= 0) {
    return { index: bestUnder, error: '' };
  }
  // 没有不超过目标高度的档位：“优先选较低”改为可用的最低档，避免直接跳到最高档。
  return { index: lowest >= 0 ? lowest : firstVideo, error: '' };
}

export function validateFormatSelection(info: VideoInfo, index: number, audioOnly: boolean): string {
  const opts = info.options ?? [];
  if (index < 0) {
    return audioOnly ? '该视频没有可用的音频流，已阻止下载完整视频' : '所选格式不可用，请重新解析';
  }
  if (opts.length > 0 && index >= opts.length) {
    return '所选格式已失效，请重新解析';
  }
  if (audioOnly && opts.length > 0 && !isAudio(opts[index])) {
    return '当前仅允许音频下载，所选格式不是音频流';
  }
  return '';
}

/** 解析结果卡片中的格式文案：仅由归一化后的 OptionItem 决定，兼容缺失标签。 */
export function formatOptionLabel(opt: OptionItem, index: number): string {
  const label = (opt.label ?? '').trim();
  if (label.length > 0) {
    return label;
  }
  const tag = (opt.tag ?? '').trim();
  if (tag.length > 0) {
    return tag;
  }
  return '格式 ' + (index + 1).toString();
}

export function formatOptionKindLabel(opt: OptionItem): string {
  if ((opt.kind ?? '') === 'audio') {
    return '音频';
  }
  if ((opt.kind ?? '') === 'video') {
    return '视频';
  }
  return '';
}
