/** 原版 pan-engine 协议的数据模型（字段名与上游 Android / Go JSON 保持一致）。 */
export interface PanExtra {
  key?: string;
  kind?: string;
  sub?: string;
}

export interface PanShareLink {
  provider: string;
  providerName: string;
  url: string;
  id: string;
  pwd: string;
  extra?: PanExtra;
}

export interface PanEntry {
  id: string;
  name: string;
  isDir: boolean;
  size: number;
  path: string;
  modTime: number;
}

export interface PanOutputFile {
  relative: string;
  id: string;
  size: number;
  modified: number;
}

export interface PanTaskView {
  id: string;
  provider: string;
  name: string;
  saveDir: string;
  filePath: string;
  size: number;
  downloaded: number;
  status: string;
  phase: string;
  error: string;
  code?: string;
  needLogin?: boolean;
  speed: number;
  eta: number;
  conns: number;
  createdAt: number;
  finishedAt: number;
  retryAt: number;
  pauseReason?: string;
  verified: string;
  files?: number;
  batchId?: string;
  batchSize?: number;
  notice?: string;
  outputs?: PanOutputFile[];
  /** 用户按任务自定义的 BT Tracker 列表（BT / 磁力任务）。 */
  trackers?: string[];
}

export interface PanProgressItem {
  id: string;
  downloaded: number;
  size: number;
  speed: number;
  eta: number;
  conns: number;
  phase: string;
}

export interface PanProgress {
  items: PanProgressItem[];
  totalSpeed: number;
  running: number;
}

export interface PanDetectResult {
  shares: PanShareLink[];
  direct: string[];
  unknown: string[];
}

export interface PanOpenResult {
  sessionId: string;
  provider: string;
  providerName: string;
  title: string;
  entries: PanEntry[];
  needPassword: boolean;
  passwordLabel: string;
  wrongPassword: boolean;
  downloadNote: string;
}

export interface PanAddTasksResult {
  added: PanTaskView[];
  errors: string[];
}

export interface PanErrorItem {
  name: string;
  error: string;
}

export interface PanRemovalItem {
  id: string;
  name: string;
  status: string;
  reason: string;
}

export interface PanRemovalReport {
  deleted: number;
  failed: number;
  items: PanRemovalItem[];
}

export interface PanSettings {
  downloadDir: string;
  maxConcurrent: number;
  connsPerTask: number;
  speedLimitKB: number;
  maxAutoRetries: number;
  proxy: string;
  clipboardWatch: boolean;
  closeAction: string;
  theme: string;
}

export interface PanAccount {
  provider: string;
  providerName: string;
  loggedIn: boolean;
  expired: boolean;
  checked: boolean;
  uid: string;
  loginId: string;
  nickname: string;
  vip: string;
  isVip: boolean;
  expiresAt: number;
  canLogin: boolean;
  note: string;
}

export interface PanQRView {
  id: string;
  image: string;
  hint: string;
  link: string;
  link2: string;
}

export interface PanQRPoll {
  state: string;
  message: string;
  account: PanAccount | null;
}

export interface PanCleanupWarning {
  provider: string;
  message: string;
}

export interface PanTasksData {
  updated?: PanTaskView[] | null;
  removed?: string[] | null;
}

export interface PanProgressData extends PanProgress {
}

export interface PanAddProgress {
  id: string;
  name: string;
  phase: string;
  loaded?: number;
  total?: number;
}

export interface PanWireMessage {
  id?: number;
  method?: string;
  result?: Object;
  error?: string;
  code?: string;
  event?: string;
  data?: Object;
}

export interface PanReadyData {
  version: string;
}

export interface PanSaveSettingsParams {
  settings: PanSettings;
}

export interface PanDetectParams {
  text: string;
}

export interface PanOpenShareParams {
  link: PanShareLink;
  pwd: string;
}

export interface PanListDirParams {
  sessionId: string;
  dirId: string;
}

export interface PanAddTasksParams {
  sessionId: string;
  entries: PanEntry[];
  saveDir: string;
  repeatBatch: string;
}

export interface PanStageNote {
  text: string;
  warn: boolean;
  login: boolean;
}

export interface PanStageNoteParams {
  sessionId: string;
  sizes: number[];
  folders: number;
}

export interface PanTrackerParams {
  id: string;
  trackers: string[];
}

export interface PanManyIdsParams {
  ids: string[];
  provider?: string;
  loginId?: string;
}

/** Go 迅雷网页请求事件（字段与原版 XunleiRequest 白名单一致）。 */
export interface PanXunleiWeb {
  id: string;
  op: string;
  profile?: string;
  owner?: string;
  shareId?: string;
  pass?: string;
  folder?: string;
  page?: string;
  fileId?: string;
  name?: string;
  bytes?: string;
  digest?: string;
  dir?: string;
  backup?: string;
  infoHash?: string;
  taskId?: string;
  path?: string;
}

export interface PanCaptchaItem {
  id: string;
  expiresAt?: number;
  provider?: string;
  prompt?: string;
  image?: string;
  hint?: string;
}

export interface PanLoginTokenParams {
  provider: string;
  token: string;
}

export interface PanListTreeParams {
  sessionId: string;
  dirIds: string[];
}

export interface PanXunleiReplyParams {
  id: string;
  webResult: Object;
}

export interface PanSpeedBudgetParams {
  speedBudgetKB: number;
}
