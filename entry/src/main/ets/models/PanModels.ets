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
  verified: string;
  files?: number;
  batchId?: string;
  batchSize?: number;
  notice?: string;
  outputs?: PanOutputFile[];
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
