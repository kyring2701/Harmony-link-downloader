// Shared ArkTS data models (moved from pages/Index.ets; no business logic).

export interface OptionItem {
  choice?: string;
  label?: string;
  tag?: string;
  kind?: string;
  size?: number;
  res?: number;
  preview?: boolean;
  streams?: number;
  direct?: boolean;
  save?: string;
  format?: string;
  convert?: string;
  limit?: number;
  video_order?: number;
  /** 原版新增字段原样保留（仅 JSON 值），不因归一化丢失。 */
  extra?: Record<string, Object>;
}

export interface ExtractResult {
  ok?: boolean;
  urls?: string[];
  error?: string;
}

export interface VideoInfo {
  key?: string;
  /** 稳定作品标识（同平台同作品一致，用于重启后重新解析时确认仍是原视频）。 */
  video_key?: string;
  title?: string;
  platform?: string;
  extractor?: string;
  uploader?: string;
  duration?: number;
  url?: string;
  thumbnail?: string;
  notice?: string;
  gallery?: string;
  novel?: string;
  subs?: string[];
  options?: OptionItem[];
  collection?: CollectionInfo;
  comment_count?: number;
  danmaku?: boolean;
  images?: Object[];
  /** 图文帖原图集合（来自上游 vd_gallery；1 基序号用于 bridge pick）。 */
  vd_gallery?: GalleryImage[];
  series_url?: string;
  /** 原版后续新增的顶层/视频字段原样保留，UI 可按需读取。 */
  extra?: Record<string, Object>;
}

export interface CollectionInfo {
  key?: string;
  kind?: string;
  title?: string;
  current?: number;
  count?: number;
  pos?: string;
}

export interface CollectionEntry {
  url?: string;
  title?: string;
  duration?: number;
}

export interface CollectionData {
  error?: string;
  kind?: string;
  title?: string;
  current?: number;
  entries?: CollectionEntry[];
  episodes?: number;
}

export interface PlaylistInfo {
  key?: string;
  kind?: string;
  title?: string;
  platform?: string;
  uploader?: string;
  label?: string;
  summary?: string;
  current?: number;
  entries?: CollectionEntry[];
  episodes?: number;
  source?: string;
  posts?: PostsState;
}

export interface PostsState {
  next?: number;
  total?: number;
  alt?: boolean;
  note?: string;
  offset?: string;
}

export interface CollectionMore {
  entries?: CollectionEntry[];
  posts?: PostsState;
  error?: string;
}

export interface BiliStatus {
  logged_in?: boolean;
  name?: string;
  vip_label?: string;
  expired?: boolean;
  offline?: boolean;
  error?: string;
}

export interface QrReply {
  ok?: boolean;
  error?: string;
  status?: string;
  msg?: string;
  logged_in?: boolean;
  name?: string;
  vip_label?: string;
}

export interface CoverReply {
  path?: string;
  ext?: string;
  error?: string;
}

export interface PortData extends VideoInfo {
  error?: string;
  body?: string;
  act?: string;
  videos?: VideoInfo[];
  playlist?: PlaylistInfo;
  files?: string[];
  /** 下载完成返回的字幕文件对象（与解析阶段的字幕字符串列表分开，避免类型冲突）。 */
  subFiles?: SubFile[];
  /** 桥接层显式的图集/产物角色；下载归一化必须保留，供业务层决策。 */
  artifactGallery?: boolean;
  galleryNumbers?: number[];
  galleryCount?: number;
  imageCount?: number;
  artifactExt?: string;
  task_dir?: string;
  note?: string;
  cancelled?: boolean;
  tag?: string;
  index?: number;
  choice?: string;
  /** 恢复证据：resumed_bytes / resumed_existing / redownloaded / reparse / reparse_reused /
   * new_directory / unknown / cancelled / failed；只有前两个表示确实复用了已有字节。 */
  resumeMode?: string;
  resumed?: boolean;
}

export interface PortEvent {
  event: string;
  data?: PortData;
  message?: string;
  code?: string;
  restart?: boolean;
  /** 重新解析无法唯一确认原视频/原档位：保留进度并要求用户重新选择。 */
  reselect?: boolean;
  reason?: string;
  done?: number;
  total?: number;
  speed?: number;
  stage?: string;
  task_id?: string;
  request_id?: string;
  url?: string;
  phase?: string;
}

export interface PollReply {
  ok: boolean;
  error?: string;
  events?: PortEvent[];
}

export interface Ack {
  ok: boolean;
  error?: string;
}

export interface ResumeTokenReply {
  ok: boolean;
  token?: string;
  error?: string;
}

export interface ClipReadReply {
  ok: boolean;
  length?: number;
  data?: string;
  error?: string;
}

export interface RuntimeCapsReply {
  ok?: boolean;
  schemaVersion?: number;
  protocol?: string;
  coreVersion?: string;
  whitelist?: Record<string, string[]>;
  parseParams?: string[];
  downloadParams?: string[];
  resume?: Record<string, boolean>;
  clip?: Record<string, Object>;
  loginSites?: SiteMeta[];
  loginSitesSource?: string;
}

export interface SiteMeta {
  site: string;
  name: string;
  url: string;
  domains: string[];
  use?: string;
  common?: boolean;
  logged_in?: boolean;
}

export interface CallReply {
  ok: boolean;
  error?: string;
  result?: string;
}

export interface RpcAck {
  ok: boolean;
  id?: string;
  error?: string;
}

export interface RpcReply {
  ok: boolean;
  id?: string;
  state?: string;
  result?: Object | null;
  error?: string;
}

export interface HistoryRec {
  id: number;
  title?: string;
  platform?: string;
  quality?: string;
  filepath?: string;
  size?: number;
  ts?: number;
  url?: string;
  section_id?: number;
  orig_title?: string;
}

export interface ParseRec {
  id: number;
  kind?: string;
  title?: string;
  platform?: string;
  url?: string;
  info?: string;
  ts?: number;
  section_id?: number;
}

export interface SectionRec {
  id: number;
  name?: string;
  icon?: string;
  builtin?: boolean;
  count?: number;
  kind?: string;
  hidden?: boolean;
}

export interface CountRec {
  all: number;
  video: number;
  pan: number;
  downloads: number;
}

export interface SubFile {
  path?: string;
  lang?: string;
  name?: string;
  ext?: string;
}

export interface TaskRec {
  title: string;
  path: string;
  status: string;
  time: number;
  subs?: SubFile[];
}

export interface SettingsRec {
  connections?: number;
  codecPref?: string;
  showHdr?: boolean;
  wantSubs?: boolean;
  themeMode?: string;
  saveDir?: string;
  defaultRes?: number;
  audioOnly?: boolean;
  audioQuality?: string;
  speedLimitKB?: number;
  proxy?: string;
  wifiOnly?: boolean;
  dataSaver?: boolean;
  fontScale?: number;
  accentColor?: string;
  glassEnabled?: boolean;
  reduceMotion?: boolean;
}

export interface GalleryImage {
  url: string;
  thumb: string;
  ext: string;
  live: boolean;
  width: number;
  height: number;
}
