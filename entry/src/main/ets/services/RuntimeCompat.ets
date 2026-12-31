import {
  OptionItem, VideoInfo, PortData, PortEvent, PollReply, CollectionInfo, PlaylistInfo, PostsState,
  CollectionEntry, SubFile, GalleryImage
} from '../models/AppModels';
import {
  PanAccount, PanTaskView, PanSettings, PanEntry, PanOpenResult, PanDetectResult, PanShareLink,
  PanAddTasksResult, PanRemovalReport, PanRemovalItem, PanQRView, PanQRPoll, PanProgressData,
  PanProgressItem, PanTasksData
} from '../models/PanModels';
import { Capabilities } from './Capabilities';
import { normalizePanTask } from './TaskCompat';

/**
 * 运行时协议适配：Python 原始 JSON、Go 命令回复与异步事件 → 稳定内部模型。
 * 规则：缺失可选字段补默认；未知可选字段忽略；未知枚举保留但不改变终态；
 * 关键字段缺失/类型变化抛出明确错误，绝不静默使用错误单位或数据。
 */

export interface PythonParseNormalize {
  valid: boolean;
  error: string;
  data: PortData | null;
  warnings: string[];
}

export interface PythonEventNormalize {
  valid: boolean;
  event: PortEvent | null;
  error: string;
  warnings: string[];
}

export interface PythonDownloadNormalize {
  valid: boolean;
  error: string;
  data: PortData | null;
  warnings: string[];
}

export interface PanAccountsNormalize {
  valid: boolean;
  error: string;
  accounts: PanAccount[];
  warnings: string[];
}

export interface PanTasksNormalize {
  valid: boolean;
  error: string;
  updated: PanTaskView[];
  removed: string[];
  warnings: string[];
}

export interface PanProgressNormalize {
  valid: boolean;
  error: string;
  data: PanProgressData | null;
  warnings: string[];
}

interface RawOption {
  choice?: Object; label?: Object; tag?: Object; kind?: Object; size?: Object; res?: Object;
  preview?: Object; streams?: Object; direct?: Object; save?: Object; format?: Object;
  convert?: Object; limit?: Object; video_order?: Object;
}

interface RawVideo {
  key?: Object; video_key?: Object; title?: Object; platform?: Object; extractor?: Object; uploader?: Object;
  duration?: Object; url?: Object; thumbnail?: Object; notice?: Object; gallery?: Object;
  novel?: Object; subs?: Object; options?: Object; collection?: Object;
  comment_count?: Object; danmaku?: Object; images?: Object; vd_gallery?: Object; series_url?: Object;
}

interface RawParse extends RawVideo {
  error?: Object; body?: Object; act?: Object; videos?: Object; playlist?: Object;
  files?: Object; task_dir?: Object; note?: Object; cancelled?: Object; tag?: Object;
  index?: Object; choice?: Object; resumed?: Object; resumeMode?: Object;
  gallery?: Object; numbers?: Object; count?: Object; images?: Object; ext?: Object; subs?: Object;
}

interface RawSub { path?: Object; lang?: Object; name?: Object; ext?: Object; title?: Object; }
interface RawPollReply { ok?: Object; error?: Object; events?: Object; }

interface RawEvent {
  event?: Object; data?: Object; message?: Object; done?: Object; total?: Object;
  speed?: Object; stage?: Object; task_id?: Object; request_id?: Object; url?: Object;
  phase?: Object; code?: Object; restart?: Object; reselect?: Object; reason?: Object;
}

interface RawCollection { key?: Object; kind?: Object; title?: Object; current?: Object; count?: Object; pos?: Object; }
interface RawEntry { url?: Object; title?: Object; duration?: Object; }
interface RawPosts { next?: Object; total?: Object; alt?: Object; note?: Object; offset?: Object; }
interface RawPlaylist {
  key?: Object; kind?: Object; title?: Object; platform?: Object; uploader?: Object; label?: Object;
  summary?: Object; current?: Object; entries?: Object; episodes?: Object; source?: Object; posts?: Object;
}

interface RawAccount {
  provider?: Object; providerName?: Object; loggedIn?: Object; expired?: Object; checked?: Object;
  uid?: Object; loginId?: Object; nickname?: Object; vip?: Object; isVip?: Object;
  expiresAt?: Object; canLogin?: Object; note?: Object;
}

interface RawSettings {
  downloadDir?: Object; maxConcurrent?: Object; connsPerTask?: Object; speedLimitKB?: Object;
  maxAutoRetries?: Object; proxy?: Object; clipboardWatch?: Object; closeAction?: Object; theme?: Object;
}

interface RawEntryFile {
  id?: Object; name?: Object; isDir?: Object; size?: Object; path?: Object; modTime?: Object;
}

interface RawShare {
  provider?: Object; providerName?: Object; url?: Object; id?: Object; pwd?: Object;
}

interface RawDetect { shares?: Object; direct?: Object; unknown?: Object; }

interface RawOpen {
  sessionId?: Object; provider?: Object; providerName?: Object; title?: Object; entries?: Object;
  needPassword?: Object; passwordLabel?: Object; wrongPassword?: Object; downloadNote?: Object;
}

interface RawAdd {
  added?: Object; errors?: Object;
}

interface RawRemovalItem { id?: Object; name?: Object; status?: Object; reason?: Object; }
interface RawRemoval { deleted?: Object; failed?: Object; items?: Object; }

interface RawQRView { id?: Object; image?: Object; hint?: Object; link?: Object; link2?: Object; }
interface RawQRPoll { state?: Object; message?: Object; account?: Object; }

interface RawProgressItem {
  id?: Object; downloaded?: Object; size?: Object; speed?: Object; eta?: Object; conns?: Object; phase?: Object;
}

interface RawProgress { items?: Object; totalSpeed?: Object; running?: Object; }
interface RawTasks { updated?: Object; removed?: Object; }

function isObj(v: Object | null | undefined): boolean {
  return v !== null && v !== undefined && typeof v === 'object' && !Array.isArray(v);
}

function asString(v: Object | null | undefined, fallback: string): string {
  return typeof v === 'string' ? v as string : fallback;
}

function asNumber(v: Object | null | undefined, fallback: number): number {
  return typeof v === 'number' && isFinite(v as number) ? v as number : fallback;
}

function asBool(v: Object | null | undefined, fallback: boolean): boolean {
  return typeof v === 'boolean' ? v as boolean : fallback;
}

function asStringArray(v: Object | null | undefined): string[] {
  if (!Array.isArray(v)) {
    return [];
  }
  const out: string[] = [];
  const arr = v as Object[];
  for (let i = 0; i < arr.length; i++) {
    if (typeof arr[i] === 'string') {
      out.push(arr[i] as string);
    }
  }
  return out;
}

/** 选项结构转换：未知 kind/新清晰度/新普通格式原样保留；仅有坏类型的可选字段时降级并告警。 */
const OPTION_KNOWN_KEYS: string[] = [
  'choice', 'label', 'tag', 'kind', 'size', 'res', 'preview', 'streams', 'direct', 'save',
  'format', 'convert', 'limit', 'video_order'
];
const VIDEO_KNOWN_KEYS: string[] = [
  'key', 'video_key', 'title', 'platform', 'extractor', 'uploader', 'duration', 'url', 'thumbnail', 'notice',
  'gallery', 'novel', 'subs', 'options', 'collection', 'comment_count', 'danmaku', 'images', 'vd_gallery',
  'series_url', 'extra'
];
const PARSE_KNOWN_KEYS: string[] = VIDEO_KNOWN_KEYS.concat([
  'error', 'body', 'act', 'videos', 'playlist', 'files', 'task_dir', 'note', 'cancelled', 'tag',
  'index', 'choice', 'resumed', 'resumeMode', 'subs', 'numbers', 'count', 'images', 'ext'
]);

/** 保留原版新增/未知字段（JSON 可序列化值），不参与业务判断也不丢弃。 */
function copyUnknownFields(raw: Object, known: string[]): Record<string, Object> | undefined {
  const src = raw as Record<string, Object>;
  const keys = Object.keys(src);
  const out: Record<string, Object> = {};
  let count = 0;
  for (let i = 0; i < keys.length; i++) {
    const key = keys[i];
    if (known.indexOf(key) < 0) {
      out[key] = src[key];
      count++;
    }
  }
  return count > 0 ? out : undefined;
}

function copyObjectArray(v: Object | null | undefined): Object[] | undefined {
  if (!Array.isArray(v)) {
    return undefined;
  }
  const arr = v as Object[];
  const out: Object[] = [];
  for (let i = 0; i < arr.length; i++) {
    const item = arr[i];
    if (item !== null && item !== undefined && typeof item === 'object') {
      out.push(item);
    }
  }
  return out;
}

export function normalizeGallery(raw: Object | null | undefined): GalleryImage[] {
  const arr = copyObjectArray(raw);
  const out: GalleryImage[] = [];
  if (arr === undefined) {
    return out;
  }
  for (let i = 0; i < arr.length; i++) {
    const o = arr[i] as Record<string, Object>;
    const url = asString(o.url, '');
    if (url.length === 0) {
      continue;
    }
    const thumb = asString(o.thumb, '');
    const ext = asString(o.ext, '');
    const live = o.live === true;
    out.push({
      url: url,
      thumb: thumb.length > 0 ? thumb : url,
      ext: ext.length > 0 ? ext : (live ? 'mp4' : 'jpg'),
      live: live,
      width: asNumber(o.width, 0),
      height: asNumber(o.height, 0)
    });
  }
  return out;
}

function normalizeOption(raw: Object | null | undefined, index: number, warnings: string[]): OptionItem | null {
  if (!isObj(raw)) {
    throw new Error('解析结果不兼容: options 第 ' + (index + 1).toString() + ' 项必须是对象');
  }
  const r = raw as RawOption;
  const kind = asString(r.kind, '');
  let label = asString(r.label, '');
  const tag = asString(r.tag, '');
  let choice = asString(r.choice, '');
  if (label.length === 0) {
    label = tag.length > 0 ? tag : (choice.length > 0 ? choice : '格式 ' + (index + 1).toString());
  }
  if (choice.length === 0 && label.length === 0 && tag.length === 0 && kind.length === 0) {
    warnings.push('忽略空格式项 #' + (index + 1).toString());
    return null;
  }
  const o: OptionItem = {};
  o.label = label;
  if (tag.length > 0) {
    o.tag = tag;
  }
  if (kind.length > 0) {
    o.kind = kind;
  }
  if (choice.length > 0) {
    o.choice = choice;
  }
  if (typeof r.res === 'number' && isFinite(r.res as number) && (r.res as number) > 0) {
    o.res = r.res as number;
  } else if (r.res !== undefined && r.res !== null) {
    warnings.push('格式项 res 类型/数值无效，已忽略');
  }
  if (typeof r.size === 'number' && isFinite(r.size as number) && (r.size as number) >= 0) {
    o.size = r.size as number;
  }
  if (typeof r.streams === 'number' && isFinite(r.streams as number) && (r.streams as number) >= 0) {
    o.streams = r.streams as number;
  }
  if (typeof r.preview === 'boolean') {
    o.preview = r.preview as boolean;
  }
  if (typeof r.direct === 'boolean') {
    o.direct = r.direct as boolean;
  }
  if (typeof r.save === 'string') {
    o.save = r.save as string;
  }
  if (typeof r.format === 'string') {
    o.format = r.format as string;
  }
  if (typeof r.convert === 'string') {
    o.convert = r.convert as string;
  }
  if (typeof r.limit === 'number' && isFinite(r.limit as number)) {
    o.limit = r.limit as number;
  }
  if (typeof r.video_order === 'number' && isFinite(r.video_order as number)) {
    o.video_order = r.video_order as number;
  }
  const extraOpt = copyUnknownFields(raw as Object, OPTION_KNOWN_KEYS);
  if (extraOpt !== undefined) {
    o.extra = extraOpt;
  }
  return o;
}

function normalizeCollection(raw: Object | null | undefined): CollectionInfo | undefined {
  if (!isObj(raw)) {
    return undefined;
  }
  const r = raw as RawCollection;
  const c: CollectionInfo = {};
  c.key = asString(r.key, '');
  c.kind = asString(r.kind, '');
  c.title = asString(r.title, '');
  c.current = asNumber(r.current, 0);
  c.count = asNumber(r.count, 0);
  c.pos = asString(r.pos, '');
  return c;
}

function normalizeEntries(v: Object | null | undefined): CollectionEntry[] {
  if (v === undefined || v === null) {
    return [];
  }
  if (!Array.isArray(v)) {
    throw new Error('解析结果不兼容: entries 必须是数组');
  }
  const out: CollectionEntry[] = [];
  const arr = v as Object[];
  for (let i = 0; i < arr.length; i++) {
    if (!isObj(arr[i])) {
      continue;
    }
    const r = arr[i] as RawEntry;
    const e: CollectionEntry = {};
    e.url = asString(r.url, '');
    e.title = asString(r.title, '');
    e.duration = asNumber(r.duration, 0);
    out.push(e);
  }
  return out;
}

function normalizePosts(v: Object | null | undefined): PostsState | undefined {
  if (!isObj(v)) {
    return undefined;
  }
  const r = v as RawPosts;
  const p: PostsState = {};
  p.next = asNumber(r.next, 0);
  p.total = asNumber(r.total, 0);
  p.alt = asBool(r.alt, false);
  p.note = asString(r.note, '');
  p.offset = asString(r.offset, '');
  return p;
}

function normalizePlaylist(v: Object | null | undefined): PlaylistInfo | undefined {
  if (v === undefined || v === null) {
    return undefined;
  }
  if (!isObj(v)) {
    throw new Error('解析结果不兼容: playlist 必须是对象');
  }
  const r = v as RawPlaylist;
  const p: PlaylistInfo = {};
  p.key = asString(r.key, '');
  p.kind = asString(r.kind, '');
  p.title = asString(r.title, '');
  p.platform = asString(r.platform, '');
  p.uploader = asString(r.uploader, '');
  p.label = asString(r.label, '');
  p.summary = asString(r.summary, '');
  p.current = asNumber(r.current, 0);
  p.entries = normalizeEntries(r.entries);
  p.episodes = asNumber(r.episodes, 0);
  p.source = asString(r.source, '');
  p.posts = normalizePosts(r.posts);
  return p;
}

function normalizeVideo(raw: Object | null | undefined, warnings: string[]): VideoInfo {
  if (!isObj(raw)) {
    throw new Error('解析结果不兼容: 视频信息必须是对象');
  }
  const r = raw as RawParse;
  const out: VideoInfo = {};
  out.key = asString(r.key, '');
  out.video_key = asString(r.video_key, '');
  let title = asString(r.title, '');
  if (title.length === 0) {
    title = '未命名';
  }
  out.title = title;
  out.platform = asString(r.platform, '');
  if (typeof r.extractor === 'string') {
    out.extractor = r.extractor as string;
  }
  out.uploader = asString(r.uploader, '');
  out.duration = asNumber(r.duration, 0);
  out.url = asString(r.url, '');
  out.thumbnail = asString(r.thumbnail, '');
  out.notice = asString(r.notice, '');
  out.gallery = asString(r.gallery, '');
  out.novel = asString(r.novel, '');
  out.subs = asStringArray(r.subs);
  out.collection = normalizeCollection(r.collection);
  if (typeof r.comment_count === 'number' && isFinite(r.comment_count as number)) {
    out.comment_count = r.comment_count as number;
  }
  if (typeof r.danmaku === 'boolean') {
    out.danmaku = r.danmaku as boolean;
  }
  const images = copyObjectArray(r.images);
  if (images !== undefined) {
    out.images = images;
  }
  const galleryItems = normalizeGallery(r.vd_gallery);
  if (galleryItems.length > 0) {
    out.vd_gallery = galleryItems;
  }
  if (typeof r.series_url === 'string') {
    out.series_url = r.series_url as string;
  }
  if (r.options !== undefined && r.options !== null) {
    if (!Array.isArray(r.options)) {
      throw new Error('解析结果不兼容: options 必须是数组');
    }
    const arr = r.options as Object[];
    const opts: OptionItem[] = [];
    for (let i = 0; i < arr.length; i++) {
      const o = normalizeOption(arr[i], i, warnings);
      if (o !== null) {
        opts.push(o);
      }
    }
    out.options = opts;
  } else {
    out.options = [];
  }
  const extraVideo = copyUnknownFields(raw as Object, VIDEO_KNOWN_KEYS);
  if (extraVideo !== undefined) {
    out.extra = extraVideo;
  }
  return out;
}

/** Python 解析结果（单视频或 videos 列表）→ 稳定 PortData；关键字段不兼容时 valid=false 且 error 明确。 */
export function normalizePythonParse(raw: Object | null | undefined): PythonParseNormalize {
  const warnings: string[] = [];
  try {
    if (!isObj(raw)) {
      throw new Error('解析结果不兼容: 返回值必须是对象');
    }
    const r = raw as RawParse;
    const out: PortData = {};
    if (r.error !== undefined && r.error !== null) {
      if (typeof r.error !== 'string') {
        throw new Error('解析结果不兼容: error 必须是字符串');
      }
      out.error = r.error as string;
      out.body = asString(r.body, '');
      out.act = asString(r.act, '');
      return { valid: true, error: '', data: out, warnings: warnings };
    }
    const one = normalizeVideo(r, warnings);
    out.key = one.key;
    out.video_key = one.video_key;
    out.title = one.title;
    out.platform = one.platform;
    out.uploader = one.uploader;
    out.duration = one.duration;
    out.url = one.url;
    out.thumbnail = one.thumbnail;
    out.notice = one.notice;
    out.gallery = one.gallery;
    out.novel = one.novel;
    out.subs = one.subs;
    out.collection = one.collection;
    out.options = one.options;
    if (one.vd_gallery !== undefined) {
      out.vd_gallery = one.vd_gallery;
    }
    if (one.images !== undefined) {
      out.images = one.images;
    }
    if (one.comment_count !== undefined) {
      out.comment_count = one.comment_count;
    }
    if (one.danmaku !== undefined) {
      out.danmaku = one.danmaku;
    }
    if (one.series_url !== undefined) {
      out.series_url = one.series_url;
    }
    out.body = asString(r.body, '');
    out.act = asString(r.act, '');
    if (r.videos !== undefined && r.videos !== null) {
      if (!Array.isArray(r.videos)) {
        throw new Error('解析结果不兼容: videos 必须是数组');
      }
      const arr = r.videos as Object[];
      const videos: VideoInfo[] = [];
      for (let i = 0; i < arr.length; i++) {
        videos.push(normalizeVideo(arr[i], warnings));
      }
      out.videos = videos;
    }
    if (r.playlist !== undefined && r.playlist !== null) {
      out.playlist = normalizePlaylist(r.playlist);
    }
    if (r.files !== undefined && r.files !== null) {
      if (!Array.isArray(r.files)) {
        throw new Error('解析结果不兼容: files 必须是数组');
      }
      const files = asStringArray(r.files);
      if (files.length !== (r.files as Object[]).length) {
        throw new Error('解析结果不兼容: files 仅允许字符串路径');
      }
      out.files = files;
    }
    out.task_dir = asString(r.task_dir, '');
    out.note = asString(r.note, '');
    out.cancelled = asBool(r.cancelled, false);
    out.tag = asString(r.tag, '');
    out.index = asNumber(r.index, 0);
    out.choice = asString(r.choice, '');
    if (r.resumed === true) {
      out.extra = out.extra ?? {};
      out.extra['resumed'] = true;
    }
    const topExtra = copyUnknownFields(raw as Object, PARSE_KNOWN_KEYS);
    if (topExtra !== undefined) {
      const merged: Record<string, Object> = out.extra ?? {};
      const keys = Object.keys(topExtra);
      for (let i = 0; i < keys.length; i++) {
        merged[keys[i]] = topExtra[keys[i]];
      }
      out.extra = merged;
    }
    return { valid: true, error: '', data: out, warnings: warnings };
  } catch (e) {
    const err = e as Error;
    return { valid: false, error: err.message ?? String(e), data: null, warnings: warnings };
  }
}

function normalizeDownloadData(raw: Object | null | undefined, warnings: string[]): PortData {
  if (!isObj(raw)) {
    throw new Error('下载结果协议不兼容: 返回值必须是对象');
  }
  const r = raw as RawParse;
  const out: PortData = {};
  if (r.files !== undefined && r.files !== null) {
    if (!Array.isArray(r.files)) {
      throw new Error('下载结果协议不兼容: files 必须是数组');
    }
    const files = asStringArray(r.files);
    if (files.length !== (r.files as Object[]).length) {
      throw new Error('下载结果协议不兼容: files 仅允许字符串路径');
    }
    out.files = files;
  } else {
    out.files = [];
  }
  if (r.subs !== undefined && r.subs !== null) {
    if (!Array.isArray(r.subs)) {
      throw new Error('下载结果协议不兼容: subs 必须是数组');
    }
    const subsIn = r.subs as Object[];
    const subs: SubFile[] = [];
    for (let i = 0; i < subsIn.length; i++) {
      const item = subsIn[i];
      if (typeof item === 'string') {
        const path = item as string;
        if (path.length > 0) {
          const slash = path.lastIndexOf('/');
          const name = slash >= 0 ? path.substring(slash + 1) : path;
          const dot = name.lastIndexOf('.');
          subs.push({ path: path, name: name, lang: '', ext: dot > 0 ? name.substring(dot + 1) : '' });
        }
        continue;
      }
      if (!isObj(item)) {
        warnings.push('忽略无效字幕项 #' + (i + 1).toString());
        continue;
      }
      const subRaw = item as RawSub;
      if (typeof subRaw.path === 'string' && (subRaw.path as string).length > 0) {
        const sub: SubFile = {};
        sub.path = subRaw.path;
        const rawName = typeof subRaw.name === 'string' ? subRaw.name : subRaw.title;
        const fallbackName = (subRaw.path as string).substring((subRaw.path as string).lastIndexOf('/') + 1);
        sub.name = typeof rawName === 'string' && (rawName as string).length > 0 ? rawName as string : fallbackName;
        sub.lang = typeof subRaw.lang === 'string' ? subRaw.lang as string : '';
        const fallbackExt = fallbackName.lastIndexOf('.') > 0 ? fallbackName.substring(fallbackName.lastIndexOf('.') + 1) : '';
        sub.ext = typeof subRaw.ext === 'string' ? subRaw.ext as string : fallbackExt;
        subs.push(sub);
      }
    }
    out.subFiles = subs;
  }
  out.artifactGallery = asBool(r.gallery, false);
  if (r.numbers !== undefined && r.numbers !== null) {
    if (!Array.isArray(r.numbers)) {
      throw new Error('下载结果协议不兼容: numbers 必须是数组');
    }
    const nums: number[] = [];
    const rawNums = r.numbers as Object[];
    for (let i = 0; i < rawNums.length; i++) {
      if (typeof rawNums[i] !== 'number' || !Number.isFinite(rawNums[i] as number)) {
        throw new Error('下载结果协议不兼容: numbers 仅允许数字');
      }
      nums.push(rawNums[i] as number);
    }
    out.galleryNumbers = nums;
  } else {
    out.galleryNumbers = [];
  }
  out.galleryCount = asNumber(r.count, 0);
  out.imageCount = asNumber(r.images, 0);
  out.artifactExt = asString(r.ext, '');
  if (r.error !== undefined && r.error !== null && typeof r.error !== 'string') {
    throw new Error('下载结果协议不兼容: error 必须是字符串');
  }
  out.error = asString(r.error, '');
  out.cancelled = asBool(r.cancelled, false);
  out.key = asString(r.key, '');
  out.title = asString(r.title, '');
  out.task_dir = asString(r.task_dir, '');
  out.note = asString(r.note, '');
  out.tag = asString(r.tag, '');
  out.index = asNumber(r.index, 0);
  out.choice = asString(r.choice, '');
  out.resumed = asBool(r.resumed, false);
  out.resumeMode = asString(r.resumeMode, '');
  const extraDownload = copyUnknownFields(raw as Object, PARSE_KNOWN_KEYS);
  if (extraDownload !== undefined) {
    out.extra = extraDownload;
  }
  return out;
}

export function normalizePythonDownload(raw: Object | null | undefined): PythonDownloadNormalize {
  const warnings: string[] = [];
  try {
    const data = normalizeDownloadData(raw, warnings);
    return { valid: true, error: '', data: data, warnings: warnings };
  } catch (e) {
    const err = e as Error;
    return { valid: false, error: err.message ?? String(e), data: null, warnings: warnings };
  }
}

/** Python 异步事件 → 稳定 PortEvent；新增未知事件名保留供上层忽略；坏关键数值明确报错。 */
export function normalizePythonEvent(raw: Object | null | undefined): PythonEventNormalize {
  const warnings: string[] = [];
  try {
    if (!isObj(raw)) {
      throw new Error('事件协议不兼容: 事件必须是对象');
    }
    const r = raw as RawEvent;
    if (typeof r.event !== 'string' || (r.event as string).length === 0) {
      throw new Error('事件协议不兼容: 缺少 event');
    }
    const name = r.event as string;
    const ev: PortEvent = { event: name };
    if (r.message !== undefined && r.message !== null) {
      if (typeof r.message !== 'string') {
        throw new Error('事件协议不兼容: message 必须是字符串');
      }
      ev.message = r.message as string;
    }
    if (r.request_id !== undefined && r.request_id !== null && typeof r.request_id === 'string') {
      ev.request_id = r.request_id as string;
    }
    if (r.task_id !== undefined && r.task_id !== null && typeof r.task_id === 'string') {
      ev.task_id = r.task_id as string;
    }
    if (r.url !== undefined && r.url !== null && typeof r.url === 'string') {
      ev.url = r.url as string;
    }
    if (r.stage !== undefined && r.stage !== null && typeof r.stage === 'string') {
      ev.stage = r.stage as string;
    }
    if (r.phase !== undefined && r.phase !== null && typeof r.phase === 'string') {
      ev.phase = r.phase as string;
    }
    if (r.code !== undefined && r.code !== null && typeof r.code === 'string') {
      ev.code = r.code as string;
    }
    if (typeof r.restart === 'boolean') {
      ev.restart = r.restart as boolean;
    }
    if (typeof r.reselect === 'boolean') {
      ev.reselect = r.reselect as boolean;
    }
    if (typeof r.reason === 'string') {
      ev.reason = r.reason as string;
    }
    const numeric: string[] = ['done', 'total', 'speed'];
    for (let i = 0; i < numeric.length; i++) {
      const key = numeric[i];
      let v: Object | undefined = undefined;
      if (key === 'done') {
        v = r.done;
      } else if (key === 'total') {
        v = r.total;
      } else {
        v = r.speed;
      }
      if (v !== undefined && v !== null) {
        if (typeof v !== 'number' || !isFinite(v as number) || (v as number) < 0) {
          throw new Error('事件协议不兼容: ' + key + ' 必须是非负数值');
        }
        if (key === 'done') {
          ev.done = v as number;
        } else if (key === 'total') {
          ev.total = v as number;
        } else {
          ev.speed = v as number;
        }
      }
    }
    if (r.data !== undefined && r.data !== null) {
      if (!isObj(r.data)) {
        throw new Error('事件协议不兼容: data 必须是对象');
      }
      if (name === 'parsed') {
        const p = normalizePythonParse(r.data);
        if (!p.valid || p.data === null) {
          throw new Error(p.error);
        }
        ev.data = p.data;
        for (let i = 0; i < p.warnings.length; i++) {
          warnings.push(p.warnings[i]);
        }
      } else if (name === 'progress') {
        ev.data = r.data as PortData;
      } else if (name === 'paused') {
        const d = normalizeDownloadData(r.data, warnings);
        ev.data = d;
      } else if (name === 'download_done') {
        const d = normalizeDownloadData(r.data, warnings);
        ev.data = d;
      } else {
        ev.data = r.data as PortData;
      }
    } else if (name === 'download_done' || name === 'progress' || name === 'paused') {
      ev.data = {};
    }
    return { valid: true, event: ev, error: '', warnings: warnings };
  } catch (e) {
    const err = e as Error;
    return { valid: false, event: null, error: err.message ?? String(e), warnings: warnings };
  }
}

/** Python poll 回复整体校验；事件逐条转换，不兼容关键协议时返回明确错误。 */
export function normalizePythonPollReply(raw: Object | null | undefined): PollReply {
  if (!isObj(raw)) {
    return { ok: false, error: '轮询协议不兼容: 返回值必须是对象', events: [] };
  }
  const r = raw as RawPollReply;
  if (typeof r.ok !== 'boolean') {
    return { ok: false, error: '轮询协议不兼容: 缺少 ok', events: [] };
  }
  if (!(r.ok as boolean)) {
    return { ok: false, error: asString(r.error, '未知错误'), events: [] };
  }
  if (r.events === undefined || r.events === null) {
    return { ok: true, events: [] };
  }
  if (!Array.isArray(r.events)) {
    return { ok: false, error: '轮询协议不兼容: events 必须是数组', events: [] };
  }
  const rawEvents = r.events as Object[];
  const events: PortEvent[] = [];
  for (let i = 0; i < rawEvents.length; i++) {
    const n = normalizePythonEvent(rawEvents[i]);
    if (!n.valid || n.event === null) {
      events.push({ event: 'error', message: n.error });
    } else {
      events.push(n.event);
    }
  }
  return { ok: true, events: events };
}

export function normalizePanAccount(raw: Object | null | undefined): PanAccount {
  if (!isObj(raw)) {
    throw new Error('网盘账号协议不兼容: 账号项必须是对象');
  }
  const r = raw as RawAccount;
  if (typeof r.provider !== 'string' || (r.provider as string).length === 0) {
    throw new Error('网盘账号协议不兼容: 缺少 provider');
  }
  const provider = r.provider as string;
  const acc: PanAccount = {
    provider: provider,
    providerName: asString(r.providerName, Capabilities.providerName(provider)),
    loggedIn: asBool(r.loggedIn, false),
    expired: asBool(r.expired, false),
    checked: asBool(r.checked, false),
    uid: asString(r.uid, ''),
    loginId: asString(r.loginId, ''),
    nickname: asString(r.nickname, ''),
    vip: asString(r.vip, ''),
    isVip: asBool(r.isVip, false),
    expiresAt: asNumber(r.expiresAt, 0),
    canLogin: asBool(r.canLogin, false) && Capabilities.providerAllowed(provider) &&
      Capabilities.providerCanLogin(provider),
    note: asString(r.note, ''),
  };
  return acc;
}

/** Go accounts 回复 → 稳定账号列表；未授权/暂缓 Provider 不进入 UI，未知字段忽略。 */
export function normalizePanAccounts(raw: Object | null | undefined): PanAccountsNormalize {
  const warnings: string[] = [];
  try {
    if (!Array.isArray(raw)) {
      throw new Error('网盘账号列表协议不兼容: 返回值必须是数组');
    }
    const arr = raw as Object[];
    const out: PanAccount[] = [];
    for (let i = 0; i < arr.length; i++) {
      const acc = normalizePanAccount(arr[i]);
      if (!Capabilities.providerAllowed(acc.provider)) {
        warnings.push('已隐藏未授权/暂缓的网盘账号: ' + acc.provider);
        continue;
      }
      out.push(acc);
    }
    return { valid: true, error: '', accounts: out, warnings: warnings };
  } catch (e) {
    const err = e as Error;
    return { valid: false, error: err.message ?? String(e), accounts: [], warnings: warnings };
  }
}

export function normalizePanSettings(raw: Object | null | undefined): PanSettings {
  if (!isObj(raw)) {
    throw new Error('网盘设置协议不兼容: 返回值必须是对象');
  }
  const r = raw as RawSettings;
  const strFields: string[] = ['downloadDir', 'proxy', 'closeAction', 'theme'];
  for (let i = 0; i < strFields.length; i++) {
    const key = strFields[i];
    let v: Object | undefined = undefined;
    if (key === 'downloadDir') {
      v = r.downloadDir;
    } else if (key === 'proxy') {
      v = r.proxy;
    } else if (key === 'closeAction') {
      v = r.closeAction;
    } else {
      v = r.theme;
    }
    if (v !== undefined && v !== null && typeof v !== 'string') {
      throw new Error('网盘设置协议不兼容: ' + key + ' 必须是字符串');
    }
  }
  const numFields: string[] = ['maxConcurrent', 'connsPerTask', 'speedLimitKB', 'maxAutoRetries'];
  for (let i = 0; i < numFields.length; i++) {
    const key = numFields[i];
    let v: Object | undefined = undefined;
    if (key === 'maxConcurrent') {
      v = r.maxConcurrent;
    } else if (key === 'connsPerTask') {
      v = r.connsPerTask;
    } else if (key === 'speedLimitKB') {
      v = r.speedLimitKB;
    } else {
      v = r.maxAutoRetries;
    }
    if (v !== undefined && v !== null && (typeof v !== 'number' || !isFinite(v as number))) {
      throw new Error('网盘设置协议不兼容: ' + key + ' 必须是数值');
    }
  }
  if (r.clipboardWatch !== undefined && r.clipboardWatch !== null && typeof r.clipboardWatch !== 'boolean') {
    throw new Error('网盘设置协议不兼容: clipboardWatch 必须是布尔值');
  }
  return {
    downloadDir: asString(r.downloadDir, ''),
    maxConcurrent: asNumber(r.maxConcurrent, 2),
    connsPerTask: asNumber(r.connsPerTask, 8),
    speedLimitKB: asNumber(r.speedLimitKB, 0),
    maxAutoRetries: asNumber(r.maxAutoRetries, 0),
    proxy: asString(r.proxy, ''),
    clipboardWatch: asBool(r.clipboardWatch, false),
    closeAction: asString(r.closeAction, ''),
    theme: asString(r.theme, '')
  };
}

export function normalizePanEntries(raw: Object | null | undefined): PanEntry[] {
  if (!Array.isArray(raw)) {
    throw new Error('网盘目录协议不兼容: entries 必须是数组');
  }
  const arr = raw as Object[];
  const out: PanEntry[] = [];
  for (let i = 0; i < arr.length; i++) {
    if (!isObj(arr[i])) {
      throw new Error('网盘目录协议不兼容: 目录项必须是对象');
    }
    const r = arr[i] as RawEntryFile;
    if (typeof r.id !== 'string' || typeof r.name !== 'string') {
      throw new Error('网盘目录协议不兼容: 缺少 id 或 name');
    }
    out.push({
      id: r.id as string,
      name: r.name as string,
      isDir: asBool(r.isDir, false),
      size: asNumber(r.size, 0),
      path: asString(r.path, ''),
      modTime: asNumber(r.modTime, 0)
    });
  }
  return out;
}

function normalizeShare(raw: Object | null | undefined): PanShareLink {
  if (!isObj(raw)) {
    throw new Error('网盘识别结果不兼容: shares 项必须是对象');
  }
  const r = raw as RawShare;
  if (typeof r.provider !== 'string' || (r.provider as string).length === 0) {
    throw new Error('网盘识别结果不兼容: 缺少 provider');
  }
  if (typeof r.url !== 'string' || (r.url as string).length === 0) {
    throw new Error('网盘识别结果不兼容: 缺少 url');
  }
  const provider = r.provider as string;
  const link: PanShareLink = {
    provider: provider,
    providerName: asString(r.providerName, Capabilities.providerName(provider)),
    url: r.url as string,
    id: asString(r.id, ''),
    pwd: asString(r.pwd, '')
  };
  return link;
}

/** Go detect 回复：未授权/暂缓 Provider 过滤；关键字段坏类型明确报错。 */
export function normalizePanDetect(raw: Object | null | undefined): PanDetectResult {
  if (!isObj(raw)) {
    throw new Error('网盘识别结果不兼容: 返回值必须是对象');
  }
  const r = raw as RawDetect;
  if (r.shares !== undefined && r.shares !== null && !Array.isArray(r.shares)) {
    throw new Error('网盘识别结果不兼容: shares 必须是数组');
  }
  const out: PanDetectResult = { shares: [], direct: [], unknown: [] };
  if (r.shares !== undefined && r.shares !== null) {
    const arr = r.shares as Object[];
    for (let i = 0; i < arr.length; i++) {
      const link = normalizeShare(arr[i]);
      if (Capabilities.providerAllowed(link.provider)) {
        out.shares.push(link);
      }
    }
  }
  out.direct = asStringArray(r.direct);
  out.unknown = asStringArray(r.unknown);
  return out;
}

export function normalizePanOpenResult(raw: Object | null | undefined): PanOpenResult {
  if (!isObj(raw)) {
    throw new Error('打开分享返回不兼容: 返回值必须是对象');
  }
  const r = raw as RawOpen;
  if (typeof r.sessionId !== 'string' || (r.sessionId as string).length === 0) {
    throw new Error('打开分享返回不兼容: 缺少 sessionId');
  }
  if (typeof r.provider !== 'string' || (r.provider as string).length === 0) {
    throw new Error('打开分享返回不兼容: 缺少 provider');
  }
  const provider = r.provider as string;
  if (!Capabilities.providerAllowed(provider)) {
    throw new Error('该平台暂缓开放或尚未完成兼容: ' + provider);
  }
  return {
    sessionId: r.sessionId as string,
    provider: provider,
    providerName: asString(r.providerName, Capabilities.providerName(provider)),
    title: asString(r.title, ''),
    entries: normalizePanEntries(r.entries),
    needPassword: asBool(r.needPassword, false),
    passwordLabel: asString(r.passwordLabel, '提取码'),
    wrongPassword: asBool(r.wrongPassword, false),
    downloadNote: asString(r.downloadNote, '')
  };
}

export function normalizePanAddTasks(raw: Object | null | undefined): PanAddTasksResult {
  if (!isObj(raw)) {
    throw new Error('加入下载返回不兼容: 返回值必须是对象');
  }
  const r = raw as RawAdd;
  if (r.added !== undefined && r.added !== null && !Array.isArray(r.added)) {
    throw new Error('加入下载返回不兼容: added 必须是数组');
  }
  const out: PanAddTasksResult = { added: [], errors: asStringArray(r.errors) };
  if (r.added !== undefined && r.added !== null) {
    const arr = r.added as Object[];
    for (let i = 0; i < arr.length; i++) {
      const n = normalizePanTask(arr[i] as PanTaskView);
      if (n.valid && n.task !== null) {
        out.added.push(n.task);
      }
    }
  }
  return out;
}

export function normalizePanRemoval(raw: Object | null | undefined): PanRemovalReport {
  if (!isObj(raw)) {
    throw new Error('删除任务返回不兼容: 返回值必须是对象');
  }
  const r = raw as RawRemoval;
  if (r.items !== undefined && r.items !== null && !Array.isArray(r.items)) {
    throw new Error('删除任务返回不兼容: items 必须是数组');
  }
  const items: PanRemovalItem[] = [];
  if (r.items !== undefined && r.items !== null) {
    const arr = r.items as Object[];
    for (let i = 0; i < arr.length; i++) {
      if (!isObj(arr[i])) {
        continue;
      }
      const it = arr[i] as RawRemovalItem;
      items.push({
        id: asString(it.id, ''),
        name: asString(it.name, ''),
        status: asString(it.status, ''),
        reason: asString(it.reason, '')
      });
    }
  }
  return {
    deleted: asNumber(r.deleted, 0),
    failed: asNumber(r.failed, 0),
    items: items
  };
}

export function normalizePanQRView(raw: Object | null | undefined): PanQRView {
  if (!isObj(raw)) {
    throw new Error('登录二维码返回不兼容: 返回值必须是对象');
  }
  const r = raw as RawQRView;
  if (r.id !== undefined && r.id !== null && typeof r.id !== 'string') {
    throw new Error('登录二维码返回不兼容: id 必须是字符串');
  }
  return {
    id: asString(r.id, ''),
    image: asString(r.image, ''),
    hint: asString(r.hint, ''),
    link: asString(r.link, ''),
    link2: asString(r.link2, '')
  };
}

export function normalizePanQRPoll(raw: Object | null | undefined): PanQRPoll {
  if (!isObj(raw)) {
    throw new Error('登录轮询返回不兼容: 返回值必须是对象');
  }
  const r = raw as RawQRPoll;
  if (typeof r.state !== 'string') {
    throw new Error('登录轮询返回不兼容: 缺少 state');
  }
  let account: PanAccount | null = null;
  if (r.account !== undefined && r.account !== null) {
    const a = normalizePanAccount(r.account);
    if (Capabilities.providerAllowed(a.provider)) {
      account = a;
    }
  }
  return {
    state: r.state as string,
    message: asString(r.message, ''),
    account: account
  };
}

export function normalizePanProgress(raw: Object | null | undefined): PanProgressNormalize {
  const warnings: string[] = [];
  try {
    if (!isObj(raw)) {
      throw new Error('进度事件协议不兼容: data 必须是对象');
    }
    const r = raw as RawProgress;
    if (r.items !== undefined && r.items !== null && !Array.isArray(r.items)) {
      throw new Error('进度事件协议不兼容: items 必须是数组');
    }
    const items: PanProgressItem[] = [];
    if (r.items !== undefined && r.items !== null) {
      const arr = r.items as Object[];
      for (let i = 0; i < arr.length; i++) {
        if (!isObj(arr[i])) {
          warnings.push('忽略无效进度项 #' + (i + 1).toString());
          continue;
        }
        const p = arr[i] as RawProgressItem;
        if (typeof p.id !== 'string' || (p.id as string).length === 0) {
          warnings.push('忽略缺少 id 的进度项 #' + (i + 1).toString());
          continue;
        }
        const nums: (Object | undefined)[] = [p.downloaded, p.size, p.speed, p.eta, p.conns];
        for (let k = 0; k < nums.length; k++) {
          if (nums[k] !== undefined && nums[k] !== null && typeof nums[k] !== 'number') {
            throw new Error('进度事件协议不兼容: 进度字段必须是数值');
          }
        }
        items.push({
          id: p.id as string,
          downloaded: asNumber(p.downloaded, 0),
          size: asNumber(p.size, 0),
          speed: asNumber(p.speed, 0),
          eta: asNumber(p.eta, 0),
          conns: asNumber(p.conns, 0),
          phase: asString(p.phase, '')
        });
      }
    }
    return {
      valid: true,
      error: '',
      data: {
        items: items,
        totalSpeed: asNumber(r.totalSpeed, 0),
        running: asNumber(r.running, 0)
      },
      warnings: warnings
    };
  } catch (e) {
    const err = e as Error;
    return { valid: false, error: err.message ?? String(e), data: null, warnings: warnings };
  }
}

/** Go tasks 事件/回复：逐任务转换为稳定任务；无效任务进入 warnings 不丢失其它有效任务。 */
export function normalizePanTasksData(raw: Object | null | undefined): PanTasksNormalize {
  const warnings: string[] = [];
  try {
    if (!isObj(raw)) {
      throw new Error('任务事件协议不兼容: data 必须是对象');
    }
    const r = raw as RawTasks;
    if (r.updated !== undefined && r.updated !== null && !Array.isArray(r.updated)) {
      throw new Error('任务事件协议不兼容: updated 必须是数组');
    }
    const updated: PanTaskView[] = [];
    if (r.updated !== undefined && r.updated !== null) {
      const arr = r.updated as Object[];
      for (let i = 0; i < arr.length; i++) {
        const n = normalizePanTask(arr[i] as PanTaskView);
        if (n.valid && n.task !== null) {
          updated.push(n.task);
          if (n.boundary !== null) {
            for (let w = 0; w < n.boundary.warnings.length; w++) {
              warnings.push(n.boundary.warnings[w]);
            }
          }
        } else {
          warnings.push('忽略无效网盘任务: ' + n.errors.join('; '));
        }
      }
    }
    const removed: string[] = [];
    if (r.removed !== undefined && r.removed !== null) {
      if (!Array.isArray(r.removed)) {
        throw new Error('任务事件协议不兼容: removed 必须是数组');
      }
      const arrR = r.removed as Object[];
      for (let i = 0; i < arrR.length; i++) {
        if (typeof arrR[i] === 'string') {
          removed.push(arrR[i] as string);
        }
      }
    }
    return { valid: true, error: '', updated: updated, removed: removed, warnings: warnings };
  } catch (e) {
    const err = e as Error;
    return { valid: false, error: err.message ?? String(e), updated: [], removed: [], warnings: warnings };
  }
}

export function normalizePanTaskList(raw: Object | null | undefined): PanTasksNormalize {
  if (!Array.isArray(raw)) {
    return { valid: false, error: '任务列表协议不兼容: 返回值必须是数组', updated: [], removed: [], warnings: [] };
  }
  const wrap: RawTasks = { updated: raw };
  return normalizePanTasksData(wrap as Object);
}
