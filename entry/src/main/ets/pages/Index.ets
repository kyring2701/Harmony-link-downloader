import { zlib, BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { inputMethod } from '@kit.IMEKit';
import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { fileIo as fs, picker, fileUri } from '@kit.CoreFileKit';
import { webview } from '@kit.ArkWeb';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { applyThemeMode, applyFontScale, normalizeThemeMode, normalizeAccent, accentPrimary, accentPrimaryText,
  accentSelectedBg, themePageBg, isDarkAppearance, DEFAULT_ACCENT, THEME_CHOICES, ThemeChoice, THEME_SYSTEM } from '../utils/Theme';
import { FONT_SCALE_CHOICES, FontScaleChoice, normalizeFontScale } from '../utils/Appearance';
import { currentNetworkSnapshot, wifiOnlyAllows, networkPolicyNotice } from '../services/NetworkPolicy';
import { PY_REV } from '../generated/PythonRev';
import { Capabilities, codecOptionLabel, audioQualityOptionLabel } from '../services/Capabilities';
import { FileCatalog } from '../services/FileCatalog';
import { FileItem } from '../models/FileItem';
import { BottomNav, AmbientWash } from '../components/navigation/BottomNav';
import { MiniTaskBar } from '../components/navigation/MiniTaskBar';
import { HomePage } from './r8/HomePage';
import { TasksPage } from './r8/TasksPage';
import { TaskDetailPage } from './r8/TaskDetailPage';
import { FilesPage } from './r8/FilesPage';
import { HistoryPage } from './r8/HistoryPage';
import { FavoritesPage } from './r8/FavoritesPage';
import { SettingsPage } from './r8/SettingsPage';
import { MediaToolsPage } from './r8/MediaToolsPage';
import { SubPageHeader } from '../components/ui/SettingsWidgets';
import { AppIcon } from '../components/ui/Icon';

import {
  OptionItem,
  VideoInfo,
  CollectionInfo,
  CollectionEntry,
  CollectionData,
  PlaylistInfo,
  PostsState,
  CollectionMore,
  BiliStatus,
  CoverReply,
  PortData,
  PortEvent,
  PollReply,
  Ack,
  CallReply,
  HistoryRec,
  ParseRec,
  SectionRec,
  CountRec,
  SubFile,
  SettingsRec,
  GalleryImage
} from '../models/AppModels';
import {
  DownloadTask,
  DownloadTaskSource,
  DownloadTaskState
} from '../models/DownloadTask';
import { PythonBridge } from '../services/PythonBridge';
import { DownloadService, DownloadResult } from '../services/DownloadService';
import { DownloadStore } from '../stores/DownloadStore';
import { canRemoveTaskRecord } from '../services/TaskLifecycle';
import { PanService, panStatusLabel } from '../services/PanService';
import { PanExportService } from '../services/PanExportService';
import { LoginService } from '../services/LoginService';
import { ExportService } from '../services/ExportService';
import { SiteLoginService, SITE_LOGIN_SPECS, SiteLoginSpec, SiteAccount, SiteAccountsReply, SiteCheck } from '../services/SiteLoginService';
import { ContentService, CommentOptions, CommentFetchResult, CommentFileItem, CommentProgress, DanmakuReply } from '../services/ContentService';
import { pickDefaultFormat, validateFormatSelection, formatOptionLabel } from '../services/VideoFormatPolicy';
import {
  PanAccount, PanDetectResult, PanEntry, PanOpenResult, PanQRPoll, PanQRView, PanRemovalReport,
  PanSettings, PanShareLink, PanTaskView, PanAddTasksResult, PanXunleiWeb, PanCaptchaItem
} from '../models/PanModels';

interface PanCrumb {
  id: string;
  name: string;
}

interface PanRow {
  entry: PanEntry;
  depth: number;
  parentId: string;
}

interface PanTaskStatusOnly {
  status?: string;
}

interface PanTasksFile {
  tasks?: PanTaskStatusOnly[];
}

interface PanPersistedInfo {
  total: number;
  unfinished: boolean;
}

interface PanWebFailResult {
  ok: boolean;
  error: string;
}

interface CoreInfoReply {
  version?: string;
  bundled?: string;
  downloaded?: string;
  active?: string;
  error?: string;
}

interface CoreLatestReply {
  ok?: boolean;
  latest?: string;
  newer?: boolean;
  uptodate?: boolean;
  error?: string;
}

interface AppCheckReply {
  ok?: boolean;
  version?: string;
  page?: string;
  notes?: string;
  error?: string;
}

interface HelpReply {
  qq?: string;
  qq_text?: string;
}

interface CommentProgressReply {
  progress?: CommentProgress;
  cancel_requested?: boolean;
}

interface BiliFavReply {
  error?: string;
  playlist?: PlaylistInfo;
}

interface PanSettingsDraft {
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

interface XunleiSimpleResult {
  error?: string;
  status?: string;
  uid?: string;
  title?: string;
  next?: string;
  files?: Object[];
  file?: Object;
  url?: string;
  digest?: string;
  dir?: string;
  backup?: string;
  owned?: boolean;
  taskId?: string;
}

@Entry
@Component
struct Index {
  @State url: string = '';
  @State status: string = '正在启动…';
  @State ready: boolean = false;
  @State busy: boolean = false;
  @State parsing: boolean = false;
  @State taskType: string = '';
  @State cards: VideoInfo[] = [];
  @State selIndices: number[] = [];
  @State progress: number = 0;
  @State progressText: string = '';
  @State files: string[] = [];
  @State subtitleFiles: SubFile[] = [];
  @State note: string = '';
  @State lastTitle: string = '';
  @State exportMsg: string = '';
  @State playingUri: string = '';
  @State playingTitle: string = '';
  @State collectionOpen: boolean = false;
  @State collectionTitle: string = '';
  @State collectionKind: string = '';
  @State collectionCurrent: number = -1;
  @State collectionEntries: CollectionEntry[] = [];
  @State collectionKey: string = '';
  @State collectionSource: string = '';
  @State collectionPosts: PostsState | null = null;
  @State collectionLoading: boolean = false;
  @State collectionNote: string = '';
  @State playlistData: PlaylistInfo | null = null;
  @StorageLink('sharedText') @Watch('onSharedChanged') sharedText: string = '';
  @StorageLink('appInForeground') @Watch('onForegroundChanged') appInForeground: boolean = true;
  @State activeTitle: string = '';
  @State @Watch('onPageChanged') page: string = 'home';
  @State drawerOpen: boolean = false;
  @State historyMode: string = 'parses';
  @State historySearch: string = '';
  @State historySection: number = -1;
  @State historyRecords: HistoryRec[] = [];
  @State parseRecords: ParseRec[] = [];
  @State sections: SectionRec[] = [];
  @State counts: CountRec = { all: 0, video: 0, pan: 0, downloads: 0 };
  @State tasks: DownloadTask[] = [];
  @State connections: number = 8;
  @State codecPref: string = 'compat';
  @State showHdr: boolean = true;
  @State wantSubs: boolean = true;
  @State themeMode: string = THEME_SYSTEM;
  @State accentColor: string = DEFAULT_ACCENT;
  @State glassEnabled: boolean = true;
  @State reduceMotion: boolean = false;
  @State fontScale: number = 1.0;
  @State wifiOnly: boolean = false;
  @State dataSaver: boolean = false;
  @State networkBlockedNotice: string = '';
  @State networkBlocked: boolean = false;
  @State galleryOpen: boolean = false;
  @State galleryCard: number = -1;
  @State galleryPicked: number[] = [];
  @State galleryPicks: string[] = [];
  @State saveDir: string = '';
  @State defaultRes: number = 0;
  @State audioOnly: boolean = false;
  @State audioQuality: string = 'best';
  @State speedLimitKB: number = 0;
  @State speedLimitNotice: string = '';
  @State batchOpen: boolean = false;
  @State batchUrls: string = '';
  @State collectionSelected: number[] = [];
  @State biliLoggedIn: boolean = false;
  @State biliName: string = '';
  @State biliVip: string = '';
  @State biliOffline: boolean = false;
  @State biliExpired: boolean = false;
  @State qrUri: string = '';
  @State qrMsg: string = '';
  @State panReady: boolean = false;
  @State panStarting: boolean = false;
  @State panError: string = '';
  @State panNotice: string = '';
  @State panVersion: string = '';
  @State panTasks: PanTaskView[] = [];
  @State trackerTaskId: string = '';
  @State trackerDraft: string = '';
  @State trackerNotice: string = '';
  @State trackerBusy: boolean = false;
  @State panAccounts: PanAccount[] = [];
  @State panSettings: PanSettings = {
    downloadDir: '', maxConcurrent: 2, connsPerTask: 8, speedLimitKB: 0,
    maxAutoRetries: 0, proxy: '', clipboardWatch: false, closeAction: '', theme: ''
  };
  @State panLinkInput: string = '';
  @State panPwd: string = '';
  @State panDetected: PanShareLink[] = [];
  @State panSessionId: string = '';
  @State panProvider: string = '';
  @State panProviderName: string = '';
  @State panShareTitle: string = '';
  @State panEntries: PanEntry[] = [];
  @State panCrumbs: PanCrumb[] = [];
  @State panSelectedIds: string[] = [];
  @State panNeedPassword: boolean = false;
  @State panPasswordLabel: string = '提取码';
  @State panWrongPassword: boolean = false;
  @State panDownloadNote: string = '';
  @State panLoading: boolean = false;
  @State panAdding: boolean = false;
  @State panBusyTaskId: string = '';
  @State panQrProvider: string = '';
  @State panQrId: string = '';
  @State panQrImage: string = '';
  @State panQrHint: string = '';
  @State panQrLink: string = '';
  @State panQrState: string = '';
  @State panLoginMsg: string = '';
  @State panRows: PanRow[] = [];
  @State panExpanded: string[] = [];
  @State panCaptchas: PanCaptchaItem[] = [];
  @State panCaptchaCode: string = '';
  @State panCaptchaBusy: boolean = false;
  @State panWebOpen: boolean = false;
  @State panWebUrl: string = '';
  @State panWebKind: string = '';
  @State panWebMsg: string = '';
  @State siteAccounts: SiteAccount[] = [];
  @State siteLoginSpecs: SiteLoginSpec[] = SITE_LOGIN_SPECS;
  @State siteChecks: SiteCheck[] = [];
  @State siteCheckSites: string[] = [];
  @State siteMsg: string = '';
  @State siteBusy: boolean = false;
  @State proxyUrl: string = '';
  @State proxyMsg: string = '';
  @State biliFavMsg: string = '';
  @State biliFavBusy: boolean = false;
  @State commentsOpen: boolean = false;
  @State commentsUrl: string = '';
  @State commentsTitle: string = '';
  @State commentsSort: string = 'hot';
  @State commentsMax: number = 200;
  @State commentsSubMode: string = 'limit';
  @State commentsFormat: string = 'html';
  @State commentsImages: boolean = true;
  @State commentsAvatars: boolean = true;
  @State commentsBusy: boolean = false;
  @State commentsMsg: string = '';
  @State commentsProgress: string = '';
  @State commentsFiles: CommentFileItem[] = [];
  @State commentsNeedLogin: boolean = false;
  @State danmakuBusy: boolean = false;
  @State renameKey: string = '';
  @State renameText: string = '';
  @State moveKey: string = '';
  @State coreVersion: string = '';
  @State coreLatestMsg: string = '';
  @State appLatestMsg: string = '';
  @State updateMsg: string = '';
  @State helpRemoteMsg: string = '';
  @State diagMsg: string = '';
  private pendingSiteTest: string = '';
  private pendingDanmakuTitle: string = '';
  private commentsTimer: number = -1;
  @State panExportRev: number = 0;
  @State panTokenOpen: boolean = false;
  @State panTokenProviderName: string = '';
  @State panTokenInput: string = '';
  @State panTokenMsg: string = '';
  @State optionCard: number = -1;
  @State settingsSection: string = '';
  @State expandedFilePath: string = '';
  @State fileItems: FileItem[] = [];
  @State fileScanning: boolean = false;
  @State selectedTaskId: string = '';
  @State historySelectMode: boolean = false;
  @State historySelectedKeys: string[] = [];
  @State taskSelectMode: boolean = false;
  @State taskSelectedIds: string[] = [];
  @State taskSearchOpen: boolean = false;
  @State fileSelectMode: boolean = false;
  @State fileSelectedPaths: string[] = [];
  @State fileSearchOpen: boolean = false;
  @State pageReturn: string = 'home';
  @State returnSection: string = '';
  private panAutoPausedIds: Set<string> = new Set<string>();
  private timer: number = -1;
  private activeKey: string = '';
  private bridge: PythonBridge = new PythonBridge();
  private loginService: LoginService = new LoginService(this.bridge);
  private activeIndex: number = 0;
  // 默认清晰度档位属于鸿蒙本地展示策略；可用能力与选项由能力清单驱动。
  private resOptions: number[] = [0, 1080, 720, 480, 360];
  private store: DownloadStore = new DownloadStore();
  private service: DownloadService = new DownloadService(new PythonBridge(), new DownloadStore());
  private activeTaskId: string = '';
  private parseRequestId: string = '';
  private parseCounter: number = 0;
  private parseQueue: string[] = [];
  private parseTotal: number = 0;
  private parseDone: number = 0;
  private parseFailed: number = 0;
  private parseCurrentUrl: string = '';
  private autoQueue: boolean = false;
  private filesDirPath: string = '';
  private rawInputText: string = '';
  private pan: PanService = new PanService();
  private panQrTimer: number = -1;
  private panQrInFlight: Set<string> = new Set<string>();
  private panQrSession: number = 0;
  private panExportService: PanExportService = new PanExportService();
  private panInitializing: boolean = false;
  private panStartTask: Promise<boolean> | null = null;
  private speedLimitLoaded: boolean = false;
  private budgetPy: number = -1;
  private budgetGo: number = -1;
  private startupAt: number = Date.now();
  private panChildrenMap: Map<string, PanEntry[]> = new Map<string, PanEntry[]>();
  private panPersistedTotal: number = 0;
  private panTokenProvider: string = '';
  private xunleiWeb: webview.WebviewController = new webview.WebviewController();
  private loginWeb: webview.WebviewController = new webview.WebviewController();
  private xunleiWebAttached: boolean = false;
  private xunleiScript: string = '';
  private xunleiQueue: PanXunleiWeb[] = [];
  private xunleiPending: PanXunleiWeb | null = null;
  private xunleiPayload: string = '';
  private xunleiBusy: boolean = false;
  private xunleiInjected: boolean = false;
  private xunleiResultTimer: number = -1;
  private xunleiTimeoutTimer: number = -1;
  private xunleiStartedAt: number = 0;
  private loginPollTimer: number = -1;
  private loginPollBusy: boolean = false;
  private loginPollAttempts: number = 0;
  private updateTimer: number = -1;
  private networkCheckedAt: number = 0;
  private networkIsWifi: boolean = false;
  private networkKnown: boolean = false;

  aboutToAppear(): void {
    this.bridge = this.service.bridge;
    this.store = this.service.store;
    this.bindService();
    this.bindLogin();
    this.bindPan();
    this.startupAt = Date.now();
    console.info('[startup] about_to_appear');
    this.timer = setInterval(() => {
      this.poll();
    }, 400);
    // 首页先完成首帧渲染，再延迟启动 CPython/Go，避免初始化阻塞首页显示。
    setTimeout(() => {
      console.info('[startup] boot_begin ms=' + (Date.now() - this.startupAt).toString());
      this.boot();
    }, 80);
  }

  aboutToDisappear(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
    }
    this.loginService.dispose();
    this.clearPanQr();
    this.stopLoginPoll();
    this.stopXunleiTimers();
    this.stopCommentsTimer();
    if (this.updateTimer >= 0) {
      clearInterval(this.updateTimer);
      this.updateTimer = -1;
    }
  }

  private async boot(): Promise<void> {
    try {
      this.loadSettings();
      this.syncAppearanceStorage();
      applyThemeMode(getContext(this), this.themeMode);
      applyFontScale(getContext(this), this.fontScale);
      this.loadTasks();
      const ctx = getContext(this);
      const filesDir = ctx.filesDir;
      this.filesDirPath = filesDir;
      this.refreshFiles();
      this.panExportService.load(filesDir + '/pan_exports.json');
      const pyHome = filesDir + '/python';
      const zipPath = filesDir + '/python312.zip';
      const marker = pyHome + '/.rev_' + PY_REV;
      if (!fs.accessSync(marker)) {
        this.status = '正在准备下载功能…';
        const data = await ctx.resourceManager.getRawFileContent('python312.zip');
        const zipFile = fs.openSync(zipPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        fs.writeSync(zipFile.fd, data.buffer as ArrayBuffer);
        fs.closeSync(zipFile.fd);
        if (fs.accessSync(pyHome)) {
          fs.rmdirSync(pyHome);
        }
        fs.mkdirSync(pyHome, true);
        this.status = '首次启动准备中，请稍候…';
        await zlib.decompressFile(zipPath, pyHome);
        const markFile = fs.openSync(marker, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        fs.writeSync(markFile.fd, 'ok');
        fs.closeSync(markFile.fd);
      }

      this.status = '正在准备下载功能…';
      const tRuntime = Date.now();
      const initRes = this.bridge.initRuntime(pyHome);
      if (initRes !== 'OK') {
        throw new Error(initRes);
      }
      const tCore = Date.now();
      const initAck = this.bridge.initCore(filesDir, ctx.cacheDir, this.connections, this.codecPref, this.showHdr,
        this.speedLimitKB);
      if (!initAck.ok) {
        throw new Error(initAck.error ?? '解析服务初始化失败');
      }
      console.info('[startup] py_runtime_ms=' + (tCore - tRuntime).toString() +
        ' py_core_ms=' + (Date.now() - tCore).toString() +
        ' python_ready_ms=' + (Date.now() - this.startupAt).toString());
      this.applyRuntimeCapabilities();
      this.ready = true;
      this.service.filesDir = filesDir;
      this.service.saveDir = this.saveDir;
      this.service.wantSubs = this.wantSubs;
      this.loginService.filesDir = filesDir;
      this.service.attachContext(ctx as common.UIAbilityContext);
      this.refreshNetworkPolicy(true);
      this.service.restore();
      this.tasks = this.store.list();
      this.status = '就绪，粘贴链接开始解析';
      this.loadHistory();
      await this.restoreSaveDirectory();
      await this.applyProxy(false);
      this.refreshCoreInfo();
      this.loadHelpRemote();
      this.refreshBiliStatus();
      // 网盘 / BT 服务随应用自动就绪，用户无需手动启用
      const tPan = Date.now();
      this.panEnsureStarted().then((ok: boolean) => {
        console.info('[startup] pan_ready_ms=' + (Date.now() - this.startupAt).toString() +
          ' pan_start_wait_ms=' + (Date.now() - tPan).toString() + ' ok=' + (ok ? '1' : '0'));
        this.syncSpeedBudget(true);
      }).catch(() => {
        console.info('[startup] pan_failed ms=' + (Date.now() - this.startupAt).toString());
      });
      this.consumeShared();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '启动失败，请重试: ' + (err.message ?? String(e));
    }
  }

  private onSharedChanged(): void {
    this.consumeShared();
  }

  /** 运行时能力发现：失败时保留编译期 Capabilities/SiteLoginService 快照，不影响启动。 */
  private applyRuntimeCapabilities(): void {
    try {
      const caps = this.bridge.runtimeCaps();
      const attached = Capabilities.attachRuntime(caps);
      let meta: Object | null = Capabilities.runtimeLoginSites();
      if (meta === null) {
        meta = this.bridge.loginSites();
      }
      const count = meta !== null ? SiteLoginService.applyMetadata(meta) : 0;
      this.siteLoginSpecs = SiteLoginService.specs();
      console.info('[startup] runtime_caps=' + (attached ? '1' : '0') + ' login_sites=' + count.toString() +
        ' source=' + SiteLoginService.source());
    } catch (e) {
      this.siteLoginSpecs = SiteLoginService.specs();
      console.info('[startup] runtime_caps=0 login_sites=fallback');
    }
  }

  private consumeShared(): void {
    if (this.sharedText.length === 0) {
      return;
    }
    if (!this.ready && !this.looksLikeGoInput(this.sharedText)) {
      return;
    }
    const text = this.sharedText;
    this.sharedText = '';
    this.page = 'home';
    this.drawerOpen = false;
    this.submitInput(text, true);
  }

  private poll(): void {
    if (this.panReady || this.panInitializing) {
      this.pan.pumpEvents();
    }
    this.syncSpeedBudget();
    if (!this.panReady && !this.panStarting && this.page === 'tasks' && this.panPersistedTotal > 0) {
      this.panEnsureStarted();
    }
    if (!this.ready) {
      return;
    }
    this.refreshNetworkPolicy(false);
    this.service.pollEvents();
  }

  /** 周期读取默认网络承载；策略变化时才更新服务与提示，避免重复调度。 */
  private refreshNetworkPolicy(force: boolean): void {
    const now = Date.now();
    if (!force && now - this.networkCheckedAt < 1000) {
      return;
    }
    this.networkCheckedAt = now;
    const snap = currentNetworkSnapshot();
    this.networkKnown = snap.known;
    this.networkIsWifi = snap.known && snap.connected && snap.wifi;
    const wifiOnly = this.wifiOnly || this.dataSaver;
    const blocked = !wifiOnlyAllows(snap, wifiOnly);
    const notice = networkPolicyNotice(snap, wifiOnly, this.dataSaver);
    const changed = this.networkBlockedNotice !== notice;
    if ((snap.errorCode ?? '').length > 0 && changed) {
      console.info('[network] kind=' + (snap.kind ?? 'unknown') + ' code=' + snap.errorCode);
    }
    this.networkBlockedNotice = blocked ? notice : '';
    const wasBlocked = this.networkBlocked;
    this.networkBlocked = blocked;
    this.service.setNetworkBlocked(blocked, notice);
    if (blocked && changed) {
      if (this.panReady) {
        this.panNoteAutoPaused();
        this.pan.setNetworkBlocked(true).catch(() => {});
      }
    } else if (!blocked && wasBlocked) {
      if (this.panReady) {
        this.pan.setNetworkBlocked(false).then(() => {
          this.panResumeAutoPaused();
        }).catch(() => {});
      }
    }
  }

  /** 只记录门禁前处于活动/待重试状态的任务，已手动暂停的任务不会自动恢复。 */
  private panNoteAutoPaused(): void {
    const list = this.pan.taskList();
    for (let i = 0; i < list.length; i++) {
      const t = list[i];
      if (t.status === 'running' || t.status === 'queued' || (t.status === 'failed' && (t.retryAt ?? 0) > 0)) {
        this.panAutoPausedIds.add(t.id);
      }
    }
  }

  private panResumeAutoPaused(): void {
    if (this.networkBlocked) {
      return;
    }
    const ids: string[] = [];
    this.panAutoPausedIds.forEach((id: string) => { ids.push(id); });
    const list = this.pan.taskList();
    for (let i = 0; i < list.length; i++) {
      if (list[i].status === 'paused' && list[i].pauseReason === 'network' && ids.indexOf(list[i].id) < 0) {
        ids.push(list[i].id);
      }
    }
    this.panAutoPausedIds.clear();
    for (let i = 0; i < ids.length; i++) {
      const t = this.panTaskById(ids[i]);
      if (t && (t.status === 'paused' || t.status === 'failed')) {
        this.pan.resumeTask(ids[i]).then(() => {
          this.panTasks = this.pan.taskList();
          this.service.refreshBackground();
        }).catch(() => {});
      }
    }
  }

  private panTaskById(id: string): PanTaskView | null {
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].id === id) {
        return this.panTasks[i];
      }
    }
    return null;
  }

  private bindService(): void {
    const svc = this.service;
    svc.onTasksChanged = () => {
      this.tasks = this.store.list();
    };
    svc.onActiveChanged = () => {
      this.busy = svc.busy;
      this.progress = svc.progress;
      this.progressText = svc.progressText;
      this.activeTitle = svc.activeTitle;
      this.activeTaskId = svc.activeTaskId;
      this.activeKey = svc.activeKey;
      this.activeIndex = svc.activeIndex;
      this.syncSpeedBudget();
    };
    svc.onStatus = (text: string) => {
      this.status = text;
    };
    svc.persistTasks = () => {
      this.persistTasks();
    };
    svc.onHistoryChanged = () => {
      if (this.ready) {
        this.loadHistory();
      }
    };
    svc.onParsed = (ev: PortEvent) => {
      this.handleParsedEvent(ev);
    };
    svc.onParseError = (ev: PortEvent) => {
      this.handleParseError(ev);
    };
    svc.externalActive = () => this.panActiveCount() > 0;
    svc.onResult = (res: DownloadResult) => {
      this.lastTitle = res.title;
      this.files = res.files;
      this.subtitleFiles = res.subs;
      this.note = res.note;
      this.progress = 100;
      this.status = res.status;
      if (res.error.length > 0) {
        this.status = res.status + '：' + res.error;
      }
      this.loadHistory();
    };
  }

  private bindLogin(): void {
    const login = this.loginService;
    login.onQrState = (uri: string, message: string) => {
      this.qrUri = uri;
      this.qrMsg = message;
    };
    login.onBiliStatus = (st: BiliStatus) => {
      this.applyBiliStatus(st);
    };
    login.onNotice = (message: string) => {
      this.status = message;
    };
    login.onError = (message: string) => {
      this.status = message;
    };
    login.onGeneric = (topic: string, result: Object | null, error: string) => {
      this.handleGeneric(topic, result, error);
    };
  }

  private onForegroundChanged(): void {
    if (!this.appInForeground) {
      this.loginService.pauseQr();
      this.stopPanQrTimer();
      if (this.qrUri.length > 0 || this.qrMsg.length > 0) {
        this.qrMsg = '应用已进入后台，登录轮询已暂停';
      }
      if (this.panQrId.length > 0) {
        this.panQrState = '应用已进入后台，登录轮询已暂停';
      }
      return;
    }
    this.loginService.resumeQr();
    if (this.page === 'settings' && this.settingsSection === 'accounts') {
      this.panResumeQrTimer();
    }
  }

  private onPageChanged(): void {
    if (this.page !== 'settings') {
      this.loginService.cancelQr();
      this.clearPanQr();
    } else if (this.ready) {
      this.refreshSiteAccounts();
      this.refreshCoreInfo();
    }
    if (this.page === 'files') {
      this.refreshFiles();
    } else if (this.page === 'tasks') {
      // 页面切换只刷新内存视图。磁盘 tasks.json 只在真实启动时水合一次；
      // 否则会把仍在进行的下载误标为“应用重启中断”，并用旧快照覆盖最新进度。
      this.tasks = this.store.list();
    } else if (this.page === 'history') {
      this.loadHistory();
    }
  }

  onBackPress(): boolean {
    if (this.drawerOpen) {
      this.drawerOpen = false;
      return true;
    }
    if (this.optionCard >= 0) {
      this.optionCard = -1;
      return true;
    }
    if (this.playingUri.length > 0) {
      this.playingUri = '';
      this.playingTitle = '';
      return true;
    }
    if (this.galleryOpen) {
      this.closeGallery();
      return true;
    }
    if (this.collectionOpen) {
      this.collectionOpen = false;
      this.collectionPosts = null;
      this.collectionSource = '';
      this.collectionKey = '';
      this.collectionNote = '';
      this.collectionLoading = false;
      return true;
    }
    if (this.panWebOpen) {
      this.closePanWeb();
      return true;
    }
    if (this.commentsOpen) {
      if (this.commentsBusy) {
        this.cancelComments();
      } else {
        this.closeComments();
      }
      return true;
    }
    if (this.panTokenOpen) {
      this.panTokenOpen = false;
      this.panTokenInput = '';
      return true;
    }
    if (this.selectedTaskId.length > 0) {
      this.selectedTaskId = '';
      return true;
    }
    if (this.settingsSection === 'network') {
      this.settingsSection = '';
      return true;
    }
    if (this.page === 'settings' && this.settingsSection.length > 0) {
      if (this.settingsSection === 'accounts') {
        this.loginService.cancelQr();
      }
      this.settingsSection = '';
      return true;
    }
    if (this.page === 'history' && this.historySelectMode) {
      this.historySelectMode = false;
      this.historySelectedKeys = [];
      return true;
    }
    if (this.page === 'tasks' && this.taskSelectMode) {
      this.taskSelectMode = false;
      this.taskSelectedIds = [];
      return true;
    }
    if (this.page === 'tasks' && this.taskSearchOpen) {
      this.taskSearchOpen = false;
      return true;
    }
    if (this.page === 'files' && this.fileSelectMode) {
      this.fileSelectMode = false;
      this.fileSelectedPaths = [];
      return true;
    }
    if (this.page === 'files' && this.fileSearchOpen) {
      this.fileSearchOpen = false;
      return true;
    }
    if (this.page === 'files' && this.expandedFilePath.length > 0) {
      this.expandedFilePath = '';
      return true;
    }
    if (this.page === 'history' || this.page === 'favorites' || this.page === 'pan' || this.page === 'media') {
      const target = this.pageReturn;
      this.page = target.length > 0 ? target : 'home';
      if (target === 'settings') {
        this.settingsSection = this.returnSection;
      }
      return true;
    }
    if (this.page !== 'home') {
      if (this.page === 'settings' && (this.pageReturn === 'files' || this.pageReturn === 'favorites')) {
        const target = this.pageReturn;
        this.pageReturn = 'home';
        this.returnSection = '';
        this.page = target;
        return true;
      }
      this.page = 'home';
      return true;
    }
    if (this.batchOpen) {
      this.batchOpen = false;
      return true;
    }
    return false;
  }

  private cancelParse(): void {
    if (!this.parsing) {
      return;
    }
    this.parseRequestId = '';
    this.parsing = false;
    this.progress = 0;
    this.progressText = '';
    this.status = '已取消本次解析，可修改链接后重试';
  }

  private refreshFiles(): void {
    if (this.filesDirPath.length === 0) {
      return;
    }
    this.fileScanning = true;
    try {
      this.fileItems = FileCatalog.scan(this.filesDirPath);
    } catch (e) {
      this.fileItems = [];
    }
    this.fileScanning = false;
  }

  private fileTotalBytes(): number {
    let total = 0;
    for (let i = 0; i < this.fileItems.length; i++) {
      total += this.fileItems[i].size;
    }
    return total;
  }

  private goTab(target: string): void {
    const dest = target === 'me' ? 'settings' : target;
    this.taskSelectMode = false;
    this.taskSelectedIds = [];
    this.taskSearchOpen = false;
    this.fileSelectMode = false;
    this.fileSelectedPaths = [];
    this.fileSearchOpen = false;
    if (dest === 'settings') {
      this.settingsSection = '';
    }
    if (dest === 'files') {
      this.expandedFilePath = '';
    }
    if (this.page === dest) {
      this.selectedTaskId = '';
      return;
    }
    if (this.page === 'settings') {
      this.settingsSection = '';
    }
    this.selectedTaskId = '';
    this.pageReturn = 'home';
    this.returnSection = '';
    this.page = dest;
  }

  private activeTab(): string {
    if (this.page === 'tasks') {
      return 'tasks';
    }
    if (this.page === 'files') {
      return 'files';
    }
    if (this.page === 'settings' || this.page === 'help' || this.page === 'favorites') {
      return 'me';
    }
    return 'home';
  }

  private hasRunningTransfer(): boolean {
    for (let i = 0; i < this.tasks.length; i++) {
      const st = this.tasks[i].state;
      if (st === DownloadTaskState.Downloading || st === DownloadTaskState.Resolving ||
        st === DownloadTaskState.Merging || st === DownloadTaskState.Exporting) {
        return true;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        return true;
      }
    }
    return false;
  }

  private openHomeTarget(target: string): void {
    if (target === 'tasks') {
      this.goTab('tasks');
    } else if (target === 'pan') {
      this.pageReturn = 'home';
      this.returnSection = '';
      this.page = 'pan';
    } else if (target === 'history') {
      this.pageReturn = 'home';
      this.returnSection = '';
      this.page = 'history';
      this.loadHistory();
    } else if (target === 'favorites') {
      this.pageReturn = 'home';
      this.returnSection = '';
      this.page = 'favorites';
    } else if (target === 'files') {
      this.goTab('files');
    } else if (target === 'media') {
      this.pageReturn = 'home';
      this.returnSection = '';
      this.page = 'media';
    }
  }

  private copyText(text: string): void {
    if (text.length === 0) {
      return;
    }
    try {
      const data = pasteboard.createData('text/plain', text);
      pasteboard.getSystemPasteboard().setDataSync(data);
      this.status = '已复制到剪贴板';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '复制失败：' + (err.message ?? String(e));
    }
  }

  private openTaskDetail(index: number): void {
    const task = index >= 0 && index < this.tasks.length ? this.tasks[index] : null;
    if (task) {
      this.selectedTaskId = task.id;
    }
  }

  private openMediaFile(file: FileItem): void {
    if (file.category === 'video' || file.category === 'audio') {
      this.playFile(file.path, file.name);
    } else if (file.category === 'image') {
      this.openFilesGallery(file.path, file.name);
    } else {
      this.shareFile(file.path, file.name, 'file');
    }
  }

  private openFilesGallery(path: string, title: string): void {
    this.playingUri = fileUri.getUriFromPath(path);
    this.playingTitle = title;
  }

  private confirmDeleteFile(file: FileItem): void {
    AlertDialog.show({
      title: '删除实际文件',
      message: '将从磁盘删除“' + file.name + '”，此操作不可撤销。历史记录不受影响。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除文件',
        action: () => {
          try {
            FileCatalog.removeFile(file.path);
            this.refreshFiles();
            this.status = '已删除文件：' + file.name;
          } catch (e) {
            const err = e as BusinessError;
            this.status = '删除文件失败：' + (err.message ?? String(e));
          }
        }
      }
    });
  }

  private confirmBatchRemove(ids: string[]): void {
    if (ids.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '删除任务记录',
      message: '将移除 ' + ids.length.toString() + ' 条任务记录，不会删除沙盒中的下载文件或已导出的副本。进行中的任务需先暂停或取消。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除记录',
        action: () => {
          this.service.removeTasks(ids);
          this.tasks = this.store.list();
        }
      }
    });
  }

  private confirmRemoveTask(task: DownloadTask): void {
    if (!canRemoveTaskRecord(task, this.activeTaskId, this.busy)) {
      this.status = '请先暂停或取消当前下载，再删除该任务';
      return;
    }
    AlertDialog.show({
      title: '删除任务记录',
      message: '将移除“' + task.title + '”的任务记录，不会删除已下载的文件或另存副本。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除记录',
        action: () => {
          const list = this.store.list();
          for (let i = 0; i < list.length; i++) {
            if (list[i].id === task.id) {
              this.service.removeTask(i);
              break;
            }
          }
          this.tasks = this.store.list();
        }
      }
    });
  }

  private confirmClearTasks(): void {
    AlertDialog.show({
      title: '清理已结束的任务',
      message: '仅移除已完成、失败或已取消的终态任务记录；不会删除任何磁盘文件，活动与可恢复任务保留。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '清理', action: () => { this.clearTasks(); } }
    });
  }

  private exitHistorySelect(): void {
    this.historySelectMode = false;
    this.historySelectedKeys = [];
  }

  private confirmBatchDeleteHistory(keys: string[]): void {
    if (keys.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '删除历史记录',
      message: '将移除 ' + keys.length.toString() + ' 条本机历史记录，不会删除文件或下载任务。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除记录',
        action: () => {
          for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            const id = parseInt(key.substring(1), 10);
            if (isNaN(id)) {
              continue;
            }
            try {
              if (key.substring(0, 1) === 'p') {
                this.callBridge('parse_delete', '{"row_id":' + id.toString() + '}');
              } else {
                this.callBridge('history_delete', '{"row_id":' + id.toString() + '}');
              }
            } catch (e) {
            }
          }
          this.exitHistorySelect();
          this.loadHistory();
        }
      }
    });
  }

  private confirmClearHistory(): void {
    AlertDialog.show({
      title: '清空历史记录',
      message: '将清空当前分类的全部历史记录，不会删除任何文件或下载任务。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '清空',
        action: () => {
          this.clearHistory();
          this.exitHistorySelect();
        }
      }
    });
  }

  private openSettingsFromFiles(section: string): void {
    this.pageReturn = 'files';
    this.returnSection = '';
    this.settingsSection = section;
    this.page = 'settings';
  }

  private openSettingsFromFavorites(section: string): void {
    this.pageReturn = 'settings';
    this.returnSection = section;
    this.settingsSection = section;
    this.page = 'settings';
  }

  private openHistoryFromFiles(): void {
    this.pageReturn = 'files';
    this.returnSection = '';
    this.page = 'history';
    this.loadHistory();
  }

  private webOverlayTitle(): string {
    if (this.panWebKind.indexOf('site:') === 0) {
      return this.siteName(this.panWebKind.substring(5)) + ' 登录';
    }
    if (this.panWebKind === 'uc') {
      return 'UC 网盘登录';
    }
    if (this.panWebKind === 'xunlei') {
      return '迅雷登录';
    }
    if (this.panWebKind === 'pikpak') {
      return 'PikPak 授权登录';
    }
    return '网页授权';
  }

  private siteSummary(site: string): string {
    const acc = this.siteAccount(site);
    const chk = this.siteCheck(site);
    let out = '';
    if (acc !== null) {
      out = '已保存登录' + (acc.name && acc.name.length > 0 ? '：' + acc.name : '') +
        (acc.count !== undefined ? '（' + acc.count.toString() + ' 项）' : '');
    } else {
      out = '未保存登录信息';
    }
    if (chk !== null) {
      const state = chk.state ?? '';
      out = out + ' · ' + (state === 'valid' ? '有效' : (chk.offline ? '离线未确认' : (state === 'invalid' ? '已失效' : state)));
      if (chk.text && chk.text.length > 0) {
        out = out + '：' + chk.text;
      }
    }
    return out;
  }

  private looksWeixin(info: VideoInfo): boolean {
    const all = ((info.url ?? '') + ' ' + (info.platform ?? '') + ' ' + (info.title ?? '') + ' ' +
      (info.extractor ?? '')).toLowerCase();
    return all.indexOf('weixin') >= 0 || all.indexOf('channels') >= 0 ||
      all.indexOf('视频号') >= 0 || all.indexOf('元宝') >= 0;
  }

  private async restoreSaveDirectory(): Promise<void> {
    if (this.saveDir.length === 0) {
      return;
    }
    const err = await ExportService.restoreDirectory(this.saveDir);
    if (err.length > 0) {
      this.status = err;
    }
  }

  private handleParsedEvent(ev: PortEvent): void {
    if (ev.request_id && ev.request_id.length > 0 && ev.request_id !== this.parseRequestId) {
      return;
    }
    this.handleParsed(ev.data ?? {}, ev.request_id ?? '');
  }

  /** 解析结束后收起输入法，避免键盘长期遮挡结果卡片与下载主操作。 */
  private dismissInputKeyboard(): void {
    try {
      inputMethod.getController().stopInputSession().then(() => {
      }).catch((e: BusinessError) => {
      });
    } catch (e) {
    }
  }

  private handleParseError(ev: PortEvent): void {
    if (ev.request_id && ev.request_id.length > 0 && ev.request_id !== this.parseRequestId) {
      return;
    }
    this.handleParsed({ error: ev.message ?? '解析失败', body: '' }, ev.request_id ?? '');
  }

  private handleParsed(data: PortData, requestId: string): void {
    let blocked = 0;
    if (data.error) {
      this.parseFailed++;
      this.note = data.body ?? '';
      this.status = '解析失败: ' + data.error;
    } else {
      let list: VideoInfo[] = [];
      if (data.videos && data.videos.length > 0) {
        list = data.videos;
      } else if (data.key) {
        list = [data];
      }
      if (list.length > 0) {
        if (this.autoQueue) {
          for (let i = 0; i < list.length; i++) {
            const pick = pickDefaultFormat(list[i], this.defaultRes, this.audioOnly, this.audioQuality);
            if (pick.index < 0) {
              this.parseFailed++;
              blocked++;
              this.note = pick.error;
              continue;
            }
            const id = this.service.enqueue(list[i], pick.index, this.parseCurrentUrl);
            if (id.length === 0) {
              this.parseFailed++;
              blocked++;
            }
          }
        } else {
          const merged: VideoInfo[] = this.cards.slice();
          for (let i = 0; i < list.length; i++) {
            merged.push(list[i]);
          }
          this.cards = merged;
          const picked: number[] = [];
          for (let i = 0; i < merged.length; i++) {
            const pick = pickDefaultFormat(merged[i], this.defaultRes, this.audioOnly, this.audioQuality);
            picked.push(pick.index);
            if (pick.index < 0) {
              blocked++;
            }
          }
          this.selIndices = picked;
        }
      }
      if ((data.notice ?? '').length > 0) {
        this.note = data.notice ?? '';
      }
      const pl = data.playlist;
      if (pl && this.cards.length === 0) {
        this.playlistData = pl;
        if (this.openPlaylist(pl)) {
          this.status = '这是一个播放列表，请选择要解析的视频';
        }
      }
    }
    this.parseDone++;
    if (!this.parsing) {
      this.parsing = true;
    }
    const total = this.parseTotal;
    if (this.parseDone >= total || this.parseQueue.length === 0) {
      this.parsing = false;
      this.parseRequestId = '';
      const okCount = this.parseDone - this.parseFailed;
      if (this.autoQueue) {
        this.status = total > 1 ? ('批量完成：' + okCount + ' / ' + total + ' 个链接已加入下载队列' +
          (this.parseFailed > 0 ? ('，' + this.parseFailed + ' 个失败') : '')) :
          '已加入下载队列';
        this.autoQueue = false;
      } else if (this.cards.length > 0) {
        this.status = blocked > 0 ?
          ('解析成功，但有 ' + blocked.toString() + ' 个内容没有可用音频流，未自动回退为完整视频；请手动选择格式或关闭仅音频') :
          (total > 1 ? ('批量解析完成：成功 ' + okCount + ' / ' + total + ' 个链接，共 ' +
            this.cards.length + ' 个视频') : '解析成功，共 ' + this.cards.length + ' 个视频，请选择清晰度');
      } else if (this.status.indexOf('解析失败') < 0) {
        this.status = '没有解析出可下载的内容';
      }
      this.dismissInputKeyboard();
      this.loadHistory();
      return;
    }
    this.parseNext();
  }

  /** 按设置挑选默认选项：仅音频 / 默认清晰度 / 默认音频质量。 */
  private pickDefaultIndex(info: VideoInfo): number {
    return pickDefaultFormat(info, this.defaultRes, this.audioOnly, this.audioQuality).index;
  }

  private parseNext(): void {
    if (this.parseQueue.length === 0) {
      this.parsing = false;
      this.parseRequestId = '';
      this.status = '解析完成';
      return;
    }
    const next = this.parseQueue.shift() as string;
    this.parseCurrentUrl = next;
    this.parseCounter++;
    const req = 'parse-' + Date.now().toString() + '-' + this.parseCounter.toString();
    this.parseRequestId = req;
    this.parsing = true;
    this.status = this.parseTotal > 1 ?
      ('正在解析第 ' + (this.parseDone + 1).toString() + ' / ' + this.parseTotal.toString() + ' 个链接…') : '解析中…';
    const ack = this.bridge.parse(next, req);
    if (!ack.ok) {
      this.parseFailed++;
      this.parseDone++;
      this.status = '解析启动失败: ' + (ack.error ?? '未知错误');
      if (this.parseQueue.length > 0) {
        this.parseNext();
      } else {
        this.parsing = false;
        this.parseRequestId = '';
      }
    }
  }

  private extract(): void {
    if (this.parsing) {
      this.status = '当前链接仍在解析，请稍候';
      return;
    }
    this.submitInput(this.url, false);
  }

  private startBatchParse(): void {
    if (this.parsing) {
      this.status = '当前仍在解析，请稍候';
      return;
    }
    if (!this.ready) {
      this.status = '解析服务尚未就绪';
      return;
    }
    const res = this.bridge.extractLinks(this.batchUrls);
    const urls = res.urls ?? [];
    if (!res.ok || urls.length === 0) {
      this.status = (res.error && res.error.length > 0) ? res.error : '没有识别到有效链接，请粘贴视频、网盘或分享链接';
      return;
    }
    this.rawInputText = this.batchUrls;
    this.batchUrls = urls.join('\n');
    this.extractMany(urls);
  }

  /** 手动输入、粘贴按钮、系统分享、历史重解析共用的统一入口。 */
  private submitInput(text: string, queueWhileParsing: boolean = false): void {
    const raw = text ?? '';
    if (raw.trim().length === 0) {
      this.status = '请先粘贴链接或分享文本';
      return;
    }
    if (this.looksLikeGoInput(raw)) {
      this.handleGoInput(raw);
      return;
    }
    if (!this.ready) {
      this.status = '解析服务尚未就绪';
      return;
    }
    if (this.parsing && !queueWhileParsing) {
      this.status = '当前链接仍在解析，请稍候';
      return;
    }
    const res = this.bridge.extractLinks(raw);
    const urls = res.urls ?? [];
    if (!res.ok || urls.length === 0) {
      this.status = (res.error && res.error.length > 0) ? res.error : '没有识别到有效链接，请粘贴视频、网盘或分享链接';
      return;
    }
    this.rawInputText = raw;
    this.url = urls[0];
    if (urls.length > 1) {
      this.batchUrls = urls.join('\n');
    }
    if (this.parsing) {
      let added = 0;
      for (let i = 0; i < urls.length; i++) {
        const u = urls[i];
        if (u === this.parseCurrentUrl || this.parseQueue.indexOf(u) >= 0) {
          continue;
        }
        this.parseQueue.push(u);
        this.parseTotal++;
        added++;
      }
      this.status = added > 0 ? ('已接收 ' + added.toString() + ' 个链接，将按顺序解析') : '这些链接已在解析队列中';
      return;
    }
    this.extractMany(urls);
  }

  private extractMany(urls: string[], autoQueue: boolean = false): void {
    this.cards = [];
    this.selIndices = [];
    this.galleryPicks = [];
    this.files = [];
    this.subtitleFiles = [];
    this.note = '';
    this.lastTitle = '';
    this.parseQueue = urls.slice();
    this.parseTotal = urls.length;
    this.parseDone = 0;
    this.parseFailed = 0;
    this.autoQueue = autoQueue;
    if (autoQueue) {
      this.collectionOpen = false;
    }
    this.batchOpen = false;
    this.parsing = true;
    this.parseNext();
  }

  private startDownload(info: VideoInfo, optIndex: number, cardIndex: number = -1): void {
    if (!this.ready) {
      this.status = '解析服务尚未就绪';
      return;
    }
    if (optIndex < 0 || optIndex >= (info.options ?? []).length) {
      this.status = this.audioOnly ? '当前没有选中可用格式（仅音频模式下不会自动下载完整视频，请手动选择或关闭仅音频）' :
        '请选择要下载的清晰度';
      return;
    }
    const formatError = validateFormatSelection(info, optIndex, this.audioOnly);
    if (formatError.length > 0) {
      this.status = formatError;
      return;
    }
    const chosen = (info.options ?? [])[optIndex];
    this.refreshNetworkPolicy(true);
    if (this.networkBlocked) {
      this.status = (this.networkBlockedNotice.length > 0 ? this.networkBlockedNotice : '当前网络策略受限，') +
        '；未创建新下载任务';
      return;
    }
    this.files = [];
    this.subtitleFiles = [];
    this.note = '';
    this.lastTitle = '';
    const pick = chosen?.kind === 'gallery' || chosen?.kind === 'gallery+live' ?
      (cardIndex >= 0 ? (this.galleryPicks[cardIndex] ?? '') : '') : '';
    const id = this.service.enqueue(info, optIndex, this.url, pick);
    if (id.length === 0) {
      this.status = '加入下载队列失败';
    }
  }

  private openGallery(cardIndex: number): void {
    const info = this.cards[cardIndex];
    const count = info?.vd_gallery?.length ?? 0;
    if (count === 0) {
      return;
    }
    this.galleryCard = cardIndex;
    const saved = this.galleryPicks[cardIndex] ?? '';
    const picked: number[] = [];
    if (saved.length === 0) {
      for (let i = 0; i < count; i++) {
        picked.push(i);
      }
    } else {
      const parts = saved.split(',');
      for (let i = 0; i < parts.length; i++) {
        const n = parseInt(parts[i], 10);
        if (n >= 1 && n <= count) {
          picked.push(n - 1);
        }
      }
    }
    this.galleryPicked = picked;
    this.galleryOpen = true;
  }

  private toggleGalleryImage(index: number): void {
    const next: number[] = [];
    let found = false;
    for (let i = 0; i < this.galleryPicked.length; i++) {
      if (this.galleryPicked[i] === index) {
        found = true;
      } else {
        next.push(this.galleryPicked[i]);
      }
    }
    if (!found) {
      next.push(index);
    }
    next.sort((a: number, b: number) => a - b);
    this.galleryPicked = next;
  }

  private setGalleryAll(all: boolean): void {
    const count = this.cards[this.galleryCard]?.vd_gallery?.length ?? 0;
    const next: number[] = [];
    if (all) {
      for (let i = 0; i < count; i++) {
        next.push(i);
      }
    }
    this.galleryPicked = next;
  }

  private confirmGallery(): void {
    const count = this.cards[this.galleryCard]?.vd_gallery?.length ?? 0;
    if (this.galleryPicked.length === 0) {
      this.status = '请至少选择一张图片，或点击“全选”';
      return;
    }
    const picks = this.galleryPicks.slice();
    while (picks.length <= this.galleryCard) {
      picks.push('');
    }
    if (this.galleryPicked.length === count) {
      picks[this.galleryCard] = '';
    } else {
      const parts: string[] = [];
      for (let i = 0; i < this.galleryPicked.length; i++) {
        parts.push((this.galleryPicked[i] + 1).toString());
      }
      picks[this.galleryCard] = parts.join(',');
    }
    this.galleryPicks = picks;
    this.galleryOpen = false;
    this.status = this.galleryPicked.length === count ? '已选择全部图片' :
      ('已选择 ' + this.galleryPicked.length.toString() + ' 张图片；选择图文档位后点下载');
  }

  private closeGallery(): void {
    this.galleryOpen = false;
    this.galleryCard = -1;
  }

  private galleryPickLabel(cardIndex: number): string {
    const total = this.cards[cardIndex]?.vd_gallery?.length ?? 0;
    const pick = cardIndex < this.galleryPicks.length ? this.galleryPicks[cardIndex] : '';
    if (pick.length === 0) {
      return '图集：全部 ' + total.toString() + ' 张';
    }
    let n = 0;
    const parts = pick.split(',');
    for (let i = 0; i < parts.length; i++) {
      if (parts[i].length > 0) {
        n++;
      }
    }
    return '图集：已选 ' + n.toString() + '/' + total.toString() + ' 张';
  }

  private pauseTask(): void {
    this.service.pauseActive();
  }

  private cancelTask(): void {
    this.service.cancelActive();
  }

  private resumeTask(task: DownloadTask): void {
    this.service.resumeTask(task.id);
  }

  private cancelQueuedTask(task: DownloadTask): void {
    this.service.cancelQueuedTask(task.id);
  }

  private removeTask(index: number): void {
    this.service.removeTask(index);
  }

  private clearTasks(): void {
    this.service.clearTasks();
    if (this.panReady) {
      this.panClearCompleted();
    }
  }

  private pauseAllTasks(): void {
    this.service.pauseAll();
    if (this.panReady) {
      this.panPauseAll();
    }
  }

  private resumeAllTasks(): void {
    this.service.resumeAll();
    if (this.panReady) {
      this.panResumeAll();
    }
  }

  private queuedCount(): number {
    return this.service.queuedCount();
  }

  // ================= 网盘 / BT 引擎（原版 Go pan-engine） =================

  private looksLikeGoInput(text: string): boolean {
    const lower = text.toLowerCase();
    if (lower.indexOf('magnet:?') >= 0 || lower.indexOf('.torrent') >= 0) {
      return true;
    }
    const hosts: string[] = [
      'mega.nz', 'mega.co.nz', 'pan.baidu.com', 'yun.baidu.com',
      '123pan.com', '123684.com', '123865.com', '123912.com', '123pan.cn',
      'pan.quark.cn', 'pikpak.com', 'mypikpak.com'
    ];
    for (let i = 0; i < hosts.length; i++) {
      if (lower.indexOf(hosts[i]) >= 0) {
        return true;
      }
    }
    return false;
  }

  private bindPan(): void {
    const p = this.pan;
    p.onChanged = () => {
      this.panTasks = p.taskList();
      this.panAccounts = p.accounts.slice();
      this.panSettings = p.settings;
      this.panCaptchas = p.captchas.slice();
      this.service.refreshBackground();
      this.syncSpeedBudget();
    };
    p.onReady = () => {
      this.panReady = true;
      this.panVersion = p.version;
      this.panSettings = p.settings;
      this.panTasks = p.taskList();
      this.panAccounts = p.accounts.slice();
      this.panCaptchas = p.captchas.slice();
      this.service.refreshBackground();
      this.syncSpeedBudget();
    };
    p.onNotice = (message: string) => {
      this.panNotice = message;
    };
    p.onError = (message: string) => {
      this.panError = message;
    };
    p.onTaskFinished = (task: PanTaskView) => {
      if (this.panInitializing) {
        return;
      }
      if (task.status === 'completed') {
        this.service.notifyExternal(task.id, '网盘下载完成：' + task.name,
          this.formatSize(task.size) + ' · ' + task.saveDir);
        this.autoExportPanTask(task);
      } else if (task.status === 'failed') {
        this.service.notifyExternal(task.id, '网盘下载失败：' + task.name,
          task.error.length > 0 ? task.error : '可打开应用重试');
      }
    };
    p.onTaskRemoved = () => {
      const alive: Set<string> = new Set<string>();
      const now = p.taskList();
      for (let i = 0; i < now.length; i++) {
        alive.add(now[i].id);
      }
      const stale: string[] = [];
      this.panAutoPausedIds.forEach((id: string) => {
        if (!alive.has(id)) {
          stale.push(id);
        }
      });
      for (let i = 0; i < stale.length; i++) {
        this.panAutoPausedIds.delete(stale[i]);
      }
      this.panTasks = now;
      this.service.refreshBackground();
      this.syncSpeedBudget();
    };
    p.onXunleiWeb = (req: PanXunleiWeb) => {
      // 迅雷适配已移除；若收到原版引擎的事件直接回复失败，避免原版请求悬挂
      const fail: PanWebFailResult = { ok: false, error: '迅雷适配已移除' };
      this.pan.xunleiWebReply(req.id, fail);
    };
  }

  /** 读取 Go 队列持久化的任务摘要，用于冷启动判断是否需要恢复引擎。 */
  private readPanPersisted(): PanPersistedInfo {
    const out: PanPersistedInfo = { total: 0, unfinished: false };
    try {
      if (this.filesDirPath.length === 0) {
        return out;
      }
      const path = this.filesDirPath + '/pan-engine/tasks.json';
      if (!fs.accessSync(path)) {
        return out;
      }
      const stat = fs.statSync(path);
      if (stat.size <= 0) {
        return out;
      }
      if (stat.size > 16 * 1024 * 1024) {
        // 超大任务文件不阻塞冷启动，交给引擎内部恢复
        out.total = 1;
        out.unfinished = true;
        return out;
      }
      const text = fs.readTextSync(path);
      const parsed = JSON.parse(text) as PanTasksFile;
      const list = parsed.tasks ?? [];
      out.total = list.length;
      for (let i = 0; i < list.length; i++) {
        const st = list[i].status ?? '';
        if (st === 'queued' || st === 'running' || st === 'paused') {
          out.unfinished = true;
          break;
        }
      }
    } catch (e) {
      // 任务文件异常时保持按需启动，进入网盘页会重新校验
    }
    this.panPersistedTotal = out.total;
    return out;
  }

  private panActiveCount(): number {
    let n = 0;
    for (let i = 0; i < this.panTasks.length; i++) {
      const st = this.panTasks[i].status;
      if (st === 'running' || st === 'queued') {
        n++;
      }
    }
    return n;
  }

  private panHasPaused(): boolean {
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'paused') {
        return true;
      }
    }
    return false;
  }

  private allPausedLabel(): string {
    if (this.service.isQueuePausedAll()) {
      return '全部继续';
    }
    if (this.panHasPaused() && this.panActiveCount() === 0) {
      return '全部继续';
    }
    return '全部暂停';
  }

  private anyActive(): boolean {
    return this.busy || this.parsing || this.queuedCount() > 0 || this.panActiveCount() > 0 || this.panStarting;
  }

  private panSpeedOptions(): SelectOption[] {
    return [
      { value: '不限速' }, { value: '256 KB/s' }, { value: '512 KB/s' }, { value: '1 MB/s' },
      { value: '2 MB/s' }, { value: '5 MB/s' }, { value: '10 MB/s' }, { value: '20 MB/s' }
    ];
  }

  /**
   * 跨引擎全局限速协调：总限速由应用统一持有。仅一个引擎活动时它独占；Python 视频与
   * Go 网盘/BT 同时活动时对半分配（Go 引擎内部再在 BT 与网盘 HTTP 之间按任务分配）。
   * 不重写下载器，只调用两边已有的限速接口；运行时预算不落盘，重启后由设置恢复。
   */
  private syncSpeedBudget(force: boolean = false): void {
    let total = Math.max(0, Math.floor(this.speedLimitKB));
    if (total > 0 && total < 2) {
      total = 2;
    }
    const pyActive = this.ready && this.service.busy;
    const goActive = this.panReady && this.panActiveCount() > 0;
    let py = total;
    let go = total;
    if (total > 0 && pyActive && goActive) {
      py = Math.max(1, Math.floor(total / 2));
      go = total - py;
    }
    if (this.ready && (force || py !== this.budgetPy)) {
      try {
        const ack = this.bridge.setSpeedLimitKB(py);
        if (ack.ok) {
          this.budgetPy = py;
        }
      } catch (e) {
      }
    }
    if (this.panReady && (force || go !== this.budgetGo)) {
      const next = go;
      this.budgetGo = next;
      this.pan.setSpeedBudgetKB(next).catch(() => {
        if (this.budgetGo === next) {
          this.budgetGo = -1;
        }
      });
    }
  }

  private panSpeedIndex(): number {
    const limits: number[] = [0, 256, 512, 1024, 2048, 5120, 10240, 20480];
    for (let i = 0; i < limits.length; i++) {
      if (limits[i] === this.speedLimitKB) {
        return i;
      }
    }
    return 0;
  }

  private panSpeedLabel(): string {
    const kb = Math.max(0, Math.floor(this.speedLimitKB));
    if (kb <= 0) {
      return '不限速';
    }
    const mb = kb / 1024;
    if (mb >= 1 && Math.floor(mb * 100) === mb * 100) {
      return mb.toString() + ' MB/s';
    }
    return kb.toString() + ' KB/s';
  }

  private async panChangeSpeed(index: number): Promise<void> {
    const limits: number[] = [0, 256, 512, 1024, 2048, 5120, 10240, 20480];
    if (index < 0 || index >= limits.length) {
      return;
    }
    await this.panChangeSpeedKB(limits[index]);
  }

  /** 接受滑块、数值输入（KB/s 或 MB/s）与不限速的自定义总限速；保存后立即向两引擎下发新预算。 */
  private async panChangeSpeedKB(input: number): Promise<void> {
    let kb = Math.max(0, Math.round(input));
    if (kb > 1048576) {
      kb = 1048576;
    }
    // 双引擎同时活动时按 total/2 拆分，1 KB/s 会让 Go 拿到 0（代表不限速）；自定义值最小 2 KB/s。
    if (kb > 0 && kb < 2) {
      kb = 2;
    }
    if (!Capabilities.settingAccepts('speedLimitKB', kb)) {
      this.speedLimitNotice = '不支持的限速设置';
      return;
    }
    this.speedLimitKB = kb;
    this.speedLimitLoaded = true;
    this.persistSettings();
    this.speedLimitNotice = '正在保存…';
    try {
      if (this.panReady) {
        const prev = this.panSettings;
        const next: PanSettings = {
          downloadDir: prev.downloadDir, maxConcurrent: prev.maxConcurrent, connsPerTask: prev.connsPerTask,
          speedLimitKB: kb, maxAutoRetries: prev.maxAutoRetries, proxy: prev.proxy,
          clipboardWatch: prev.clipboardWatch, closeAction: prev.closeAction, theme: prev.theme
        };
        await this.pan.saveSettings(next);
        this.panSettings = this.pan.settings;
      }
      this.syncSpeedBudget(true);
      this.speedLimitNotice = '已保存：' + this.panSpeedLabel() + '（立即生效）';
    } catch (e) {
      const err = e as Error;
      this.speedLimitNotice = '保存限速失败：' + (err.message ?? String(e));
    }
  }

  private panEnsureStarted(): Promise<boolean> {
    if (this.panReady) {
      return Promise.resolve(true);
    }
    if (this.panStartTask !== null) {
      return this.panStartTask;
    }
    const task: Promise<boolean> = this.startPanEngine();
    this.panStartTask = task;
    return task;
  }

  private async startPanEngine(): Promise<boolean> {
    this.panStarting = true;
    this.panInitializing = true;
    this.panError = '';
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const dir = this.filesDirPath + '/downloads';
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const panDir = this.filesDirPath + '/pan-engine';
      if (!fs.accessSync(panDir)) {
        fs.mkdirSync(panDir, true);
      }
      const flag = panDir + '/network-blocked.flag';
      if (this.networkBlocked) {
        const f = fs.openSync(flag, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        fs.writeSync(f.fd, '1\n');
        fs.closeSync(f);
      } else if (fs.accessSync(flag)) {
        fs.unlinkSync(flag);
      }
      await this.pan.ensureStarted(ctx, this.filesDirPath, dir, '1.0.0');
      this.panReady = this.pan.ready;
      this.panVersion = this.pan.version;
      this.panSettings = this.pan.settings;
      this.panTasks = this.pan.taskList();
      this.panAccounts = this.pan.accounts.slice();
      this.panNotice = '';
      this.service.refreshBackground();
      // 旧版本只把限速保存在 Go 设置中，首次升级时迁移到应用级设置。
      if (!this.speedLimitLoaded) {
        if (this.panSettings.speedLimitKB > 0) {
          this.speedLimitKB = this.panSettings.speedLimitKB;
          this.speedLimitLoaded = true;
          this.persistSettings();
        }
      } else if (this.panSettings.speedLimitKB !== this.speedLimitKB) {
        try {
          const prev = this.panSettings;
          const next: PanSettings = {
            downloadDir: prev.downloadDir, maxConcurrent: prev.maxConcurrent, connsPerTask: prev.connsPerTask,
            speedLimitKB: this.speedLimitKB, maxAutoRetries: prev.maxAutoRetries, proxy: prev.proxy,
            clipboardWatch: prev.clipboardWatch, closeAction: prev.closeAction, theme: prev.theme
          };
          await this.pan.saveSettings(next);
          this.panSettings = this.pan.settings;
        } catch (e) {
          const err = e as Error;
          this.speedLimitNotice = '同步网盘下载限速失败：' + (err.message ?? String(e));
        }
      }
      this.syncSpeedBudget(true);
      return true;
    } catch (e) {
      const err = e as Error;
      this.panError = '网盘功能暂时不可用：' + (err.message ?? String(e));
      return false;
    } finally {
      this.panStarting = false;
      this.panInitializing = false;
      this.panStartTask = null;
    }
  }

  private async handleGoInput(raw: string): Promise<void> {
    this.refreshNetworkPolicy(true);
    if (this.networkBlocked) {
      this.status = (this.networkBlockedNotice.length > 0 ? this.networkBlockedNotice : '当前网络策略受限，') +
        '；请连接 Wi-Fi 或有线网络后重试';
      return;
    }
    this.status = '正在识别网盘 / 磁力 / 种子链接…';
    const ok = await this.panEnsureStarted();
    if (!ok) {
      this.status = this.panError;
      return;
    }
    try {
      const det: PanDetectResult = await this.pan.detect(raw);
      this.panDetected = (det.shares ?? []).filter((s: PanShareLink): boolean =>
        Capabilities.providerAllowed(s.provider));
      if (this.panDetected.length === 0) {
        this.panNotice = '未识别到可用的网盘、磁力或种子分享链接';
        this.page = 'settings';
        this.drawerOpen = false;
        this.status = this.panNotice;
        return;
      }
      this.page = 'settings';
      this.drawerOpen = false;
      this.panLinkInput = raw;
      this.panNotice = '';
      if (this.panDetected.length > 1) {
        this.panNotice = '识别到 ' + this.panDetected.length.toString() + ' 个链接，请选择要打开的一个';
        this.status = '请选择网盘链接';
        return;
      }
      const link = this.panDetected[0];
      this.panPwd = link.pwd ?? '';
      this.status = '已识别 ' + link.providerName + ' 链接';
      await this.panOpenShare(link, this.panPwd);
    } catch (e) {
      const err = e as Error;
      this.panError = '识别链接失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
      this.page = 'settings';
      this.drawerOpen = false;
    }
  }

  private async panDetectFromInput(): Promise<void> {
    const raw = this.panLinkInput.trim();
    if (raw.length === 0) {
      this.panNotice = '请先粘贴网盘分享链接或磁力链接';
      return;
    }
    if (this.panLoading) {
      return;
    }
    await this.handleGoInput(raw);
  }

  private async panOpenShare(link: PanShareLink, pwd: string): Promise<void> {
    if (this.panLoading) {
      return;
    }
    this.panLoading = true;
    this.panError = '';
    this.panNotice = '正在打开 ' + link.providerName + ' 分享…';
    try {
      if (this.panSessionId.length > 0) {
        const oldSession = this.panSessionId;
        this.panSessionId = '';
        await this.pan.closeShare(oldSession);
      }
      const res: PanOpenResult = await this.pan.openShare(link, pwd);
      this.panProvider = res.provider;
      this.panProviderName = res.providerName;
      this.panShareTitle = res.title;
      if (res.needPassword && res.sessionId.length === 0) {
        this.panNeedPassword = true;
        this.panPasswordLabel = res.passwordLabel.length > 0 ? res.passwordLabel : '提取码';
        this.panWrongPassword = res.wrongPassword;
        this.panEntries = [];
        this.panCrumbs = [];
        this.panSelectedIds = [];
        this.panNotice = res.wrongPassword ? (this.panPasswordLabel + '错误，请重新输入') : ('请输入' + this.panPasswordLabel);
        return;
      }
      if (res.sessionId.length === 0) {
        this.panError = '打开分享失败：网盘服务未返回会话';
        this.panNotice = this.panError;
        return;
      }
      this.panSessionId = res.sessionId;
      this.panNeedPassword = false;
      this.panWrongPassword = false;
      this.panPasswordLabel = res.passwordLabel;
      this.panDownloadNote = res.downloadNote ?? '';
      this.panEntries = res.entries ?? [];
      this.panSelectedIds = [];
      this.panResetTree();
      const root: PanCrumb = { id: '', name: '根目录' };
      this.panCrumbs = [root];
      this.panNotice = this.panEntries.length > 0 ? ('共 ' + this.panEntries.length.toString() + ' 项') : '分享内没有文件';
    } catch (e) {
      const err = e as Error;
      this.panError = '打开分享失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
    } finally {
      this.panLoading = false;
    }
  }

  private async panSubmitPassword(): Promise<void> {
    if (this.panLoading) {
      return;
    }
    if (this.panDetected.length === 0) {
      this.panNeedPassword = false;
      this.panNotice = '请先重新识别分享链接';
      return;
    }
    const link = this.panDetected[0];
    const pwd = this.panPwd.trim();
    await this.panOpenShare(link, pwd);
  }

  private async panChooseLink(link: PanShareLink): Promise<void> {
    this.panPwd = link.pwd ?? '';
    await this.panOpenShare(link, this.panPwd);
  }

  private async panLoadDir(dirId: string): Promise<boolean> {
    if (this.panSessionId.length === 0) {
      return false;
    }
    this.panLoading = true;
    this.panError = '';
    try {
      const entries: PanEntry[] = await this.pan.listDir(this.panSessionId, dirId);
      this.panEntries = entries ?? [];
      this.panSelectedIds = [];
      this.panResetTree();
      return true;
    } catch (e) {
      const err = e as Error;
      this.panError = '读取目录失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
      return false;
    } finally {
      this.panLoading = false;
    }
  }

  private async panEnterEntry(entry: PanEntry): Promise<void> {
    if (!entry.isDir) {
      this.togglePanEntry(entry.id);
      return;
    }
    if (this.panLoading) {
      return;
    }
    const ok = await this.panLoadDir(entry.id);
    if (ok) {
      const next = this.panCrumbs.slice();
      const crumb: PanCrumb = { id: entry.id, name: entry.name };
      next.push(crumb);
      this.panCrumbs = next;
      this.panNotice = '共 ' + this.panEntries.length.toString() + ' 项';
    }
  }

  private async panGoParent(): Promise<void> {
    if (this.panCrumbs.length <= 1) {
      this.panNotice = '已在分享根目录';
      return;
    }
    if (this.panLoading) {
      return;
    }
    const next = this.panCrumbs.slice();
    next.pop();
    const target = next[next.length - 1];
    const ok = await this.panLoadDir(target.id);
    if (ok) {
      this.panCrumbs = next;
      this.panNotice = '共 ' + this.panEntries.length.toString() + ' 项';
    }
  }

  private async panRefreshDir(): Promise<void> {
    if (this.panCrumbs.length === 0) {
      return;
    }
    const cur = this.panCrumbs[this.panCrumbs.length - 1];
    const ok = await this.panLoadDir(cur.id);
    if (ok) {
      this.panNotice = '已刷新，共 ' + this.panEntries.length.toString() + ' 项';
    }
  }

  private async panReopenCurrent(): Promise<void> {
    if (this.panDetected.length === 0) {
      return;
    }
    await this.panOpenShare(this.panDetected[0], this.panPwd);
  }

  private panCurrentPath(): string {
    let out = '';
    for (let i = 0; i < this.panCrumbs.length; i++) {
      if (i > 0) {
        out += ' / ';
      }
      out += this.panCrumbs[i].name;
    }
    return out;
  }

  private panResetTree(): void {
    this.panChildrenMap.clear();
    this.panExpanded = [];
    this.panRebuildRows();
  }

  /** 展开状态变化后重建可见行（先序：目录后紧跟其展开的子项）。 */
  private panRebuildRows(): void {
    const rows: PanRow[] = [];
    this.appendPanRows(rows, this.panEntries, 0, '');
    this.panRows = rows;
  }

  private appendPanRows(out: PanRow[], entries: PanEntry[], depth: number, parentId: string): void {
    for (let i = 0; i < entries.length; i++) {
      const e = entries[i];
      out.push({ entry: e, depth: depth, parentId: parentId });
      if (e.isDir && this.panExpanded.indexOf(e.id) >= 0 && depth < 8) {
        const children = this.panChildrenMap.get(e.id);
        if (children !== undefined) {
          this.appendPanRows(out, children, depth + 1, e.id);
        }
      }
    }
  }

  private isPanExpanded(id: string): boolean {
    return this.panExpanded.indexOf(id) >= 0;
  }

  private async panToggleExpand(entry: PanEntry): Promise<void> {
    if (!entry.isDir || this.panLoading || this.panSessionId.length === 0) {
      return;
    }
    const expanded = this.panExpanded.slice();
    const at = expanded.indexOf(entry.id);
    if (at >= 0) {
      expanded.splice(at, 1);
      this.panExpanded = expanded;
      this.panRebuildRows();
      return;
    }
    if (!this.panChildrenMap.has(entry.id)) {
      this.panLoading = true;
      this.panError = '';
      try {
        const children: PanEntry[] = await this.pan.listDir(this.panSessionId, entry.id);
        this.panChildrenMap.set(entry.id, children ?? []);
      } catch (e) {
        const err = e as Error;
        this.panError = '读取子目录失败：' + (err.message ?? String(e));
        return;
      } finally {
        this.panLoading = false;
      }
    }
    expanded.push(entry.id);
    this.panExpanded = expanded;
    this.panRebuildRows();
  }

  private isPanEntrySelected(id: string): boolean {
    return this.panSelectedIds.indexOf(id) >= 0;
  }

  private togglePanEntry(id: string): void {
    const next = this.panSelectedIds.slice();
    const at = next.indexOf(id);
    if (at >= 0) {
      next.splice(at, 1);
    } else {
      next.push(id);
    }
    this.panSelectedIds = next;
  }

  private panSelectAll(): void {
    if (this.panRows.length > 0 && this.panSelectedIds.length === this.panRows.length) {
      this.panSelectedIds = [];
      return;
    }
    const ids: string[] = [];
    for (let i = 0; i < this.panRows.length; i++) {
      ids.push(this.panRows[i].entry.id);
    }
    this.panSelectedIds = ids;
  }

  private panSelectedCountLabel(): string {
    return '下载选中（' + this.panSelectedIds.length.toString() + '）';
  }

  private panRowsSummary(): string {
    let total = 0;
    let selected = 0;
    let selectedCount = 0;
    let hasFolder = false;
    for (let i = 0; i < this.panRows.length; i++) {
      const e = this.panRows[i].entry;
      if (e.isDir) {
        if (this.panSelectedIds.indexOf(e.id) >= 0) {
          selectedCount++;
          hasFolder = true;
        }
      } else {
        if (e.size > 0) {
          total += e.size;
        }
        if (this.panSelectedIds.indexOf(e.id) >= 0) {
          selectedCount++;
          if (e.size > 0) {
            selected += e.size;
          }
        }
      }
    }
    return '共 ' + this.panRows.length.toString() + ' 项 · 文件合计 ' + this.formatSize(total) +
      ' · 已选 ' + selectedCount.toString() + (selectedCount > 0 ? ' 项' : '') +
      (selectedCount > 0 ? (' / ' + this.formatSize(selected) + (hasFolder ? '（含文件夹，大小以下载为准）' : '')) : '');
  }

  private async panAddSelected(): Promise<void> {
    this.refreshNetworkPolicy(true);
    if (this.networkBlocked) {
      this.panNotice = (this.networkBlockedNotice.length > 0 ? this.networkBlockedNotice : '当前网络策略受限，') +
        '；未加入新任务';
      return;
    }
    if (this.panAdding || this.panLoading) {
      return;
    }
    if (this.panSessionId.length === 0) {
      this.panNotice = '请先打开分享并选择文件';
      return;
    }
    const entries: PanEntry[] = [];
    for (let i = 0; i < this.panRows.length; i++) {
      if (this.panSelectedIds.indexOf(this.panRows[i].entry.id) >= 0) {
        entries.push(this.panRows[i].entry);
      }
    }
    if (entries.length === 0) {
      this.panNotice = '请先勾选要下载的文件或文件夹';
      return;
    }
    try {
      let sizes: number[] = [];
      let folders = 0;
      for (let i = 0; i < entries.length; i++) {
        if (entries[i].isDir) {
          folders++;
        } else {
          sizes.push(entries[i].size);
        }
      }
      const note = await this.pan.stageNote(this.panSessionId, sizes, folders);
      this.panDownloadNote = note.text;
      if (note.warn || note.login) {
        this.panNotice = note.text.length > 0 ? note.text : '原版服务提示当前内容无法下载，请检查空间或登录状态';
        return;
      }
    } catch (e) {
      // 原版提醒接口失败不阻断队列提交，由后续 addShareTasks 返回明确错误。
    }
    this.panAdding = true;
    this.panError = '';
    this.panNotice = '正在加入下载队列…';
    try {
      let saveDir = this.panSettings.downloadDir;
      if (saveDir.length === 0) {
        saveDir = this.filesDirPath + '/downloads';
      }
      if (!fs.accessSync(saveDir)) {
        fs.mkdirSync(saveDir, true);
      }
      const res: PanAddTasksResult = await this.pan.addShareTasks(this.panSessionId, entries, saveDir, '');
      const added = res.added ?? [];
      const errs = res.errors ?? [];
      if (added.length > 0) {
        this.panSelectedIds = [];
      }
      let msg = '已加入 ' + added.length.toString() + ' 个下载任务';
      if (errs.length > 0) {
        msg += '；' + errs.length.toString() + ' 个失败：' + errs[0];
      }
      this.panNotice = msg;
      this.panTasks = this.pan.taskList();
      this.service.refreshBackground();
    } catch (e) {
      const err = e as Error;
      this.panError = '加入下载失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
    } finally {
      this.panAdding = false;
    }
  }

  private panPercent(t: PanTaskView): number {
    if (t.status === 'completed') {
      return 100;
    }
    if (t.size <= 0) {
      return 0;
    }
    const p = Math.floor(t.downloaded * 100 / t.size);
    return Math.max(0, Math.min(100, p));
  }

  private formatSpeed(bps: number): string {
    if (bps <= 0) {
      return '';
    }
    if (bps >= 1048576) {
      return (bps / 1048576).toFixed(2) + ' MB/s';
    }
    if (bps >= 1024) {
      return (bps / 1024).toFixed(1) + ' KB/s';
    }
    return bps.toString() + ' B/s';
  }

  private formatEta(sec: number): string {
    if (sec <= 0) {
      return '';
    }
    if (sec >= 3600) {
      return Math.floor(sec / 3600).toString() + ' 小时 ' + Math.floor(sec % 3600 / 60).toString() + ' 分';
    }
    if (sec >= 60) {
      return Math.floor(sec / 60).toString() + ' 分 ' + Math.floor(sec % 60).toString() + ' 秒';
    }
    return sec.toString() + ' 秒';
  }

  private panTaskProgressText(t: PanTaskView): string {
    let text = this.formatSize(t.downloaded);
    if (t.size > 0) {
      text += ' / ' + this.formatSize(t.size);
    }
    const sp = this.formatSpeed(t.speed);
    if (sp.length > 0) {
      text += ' · ' + sp;
    }
    const eta = this.formatEta(t.eta);
    if (eta.length > 0 && (t.status === 'running' || t.status === 'queued')) {
      text += ' · 剩余 ' + eta;
    }
    if (t.conns > 0) {
      text += ' · ' + t.conns.toString() + ' 连接';
    }
    return text;
  }

  private panTaskFiles(t: PanTaskView): string[] {
    const out: string[] = [];
    const outputs = t.outputs ?? [];
    for (let i = 0; i < outputs.length; i++) {
      const rel = outputs[i].relative;
      if (rel.length > 0) {
        out.push(t.saveDir + '/' + rel);
      }
    }
    if (out.length === 0 && t.filePath.length > 0) {
      out.push(t.filePath);
    }
    return out;
  }

  private autoExportPanTask(task: PanTaskView): void {
    if (this.saveDir.length === 0) {
      return;
    }
    this.panExportService.request(task, this.saveDir, this.panTaskFiles(task), (message: string) => {
      this.panNotice = message;
      this.panExportRev++;
    });
  }

  private panExportPaths(t: PanTaskView): string {
    const rev = this.panExportRev;
    const rec = this.panExportService.recordFor(t.id);
    return rev >= 0 ? rec.paths : '';
  }

  private panExportError(t: PanTaskView): string {
    const rev = this.panExportRev;
    const rec = this.panExportService.recordFor(t.id);
    return rev >= 0 ? rec.error : '';
  }

  private panShareKind(path: string): string {
    const lower = path.toLowerCase();
    if (lower.endsWith('.mp4') || lower.endsWith('.mkv') || lower.endsWith('.mov') || lower.endsWith('.ts') || lower.endsWith('.webm')) {
      return 'video';
    }
    if (lower.endsWith('.mp3') || lower.endsWith('.flac') || lower.endsWith('.m4a') || lower.endsWith('.wav')) {
      return 'audio';
    }
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') || lower.endsWith('.webp')) {
      return 'image';
    }
    return 'file';
  }

  private panTaskActionText(t: PanTaskView): string {
    if (t.status === 'running' && t.phase.length > 0) {
      return t.phase;
    }
    if (t.status === 'paused' && (this.panAutoPausedIds.has(t.id) || t.pauseReason === 'network')) {
      return '网络策略已暂停 · 等待 Wi-Fi / 有线';
    }
    if (t.status === 'paused') {
      return '已手动暂停';
    }
    return panStatusLabel(t.status);
  }

  private normalizeTrackerDraft(text: string): string[] {
    const lines: string[] = text.replace(/\r/g, '\n').split('\n');
    const out: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      const raw = lines[i].trim();
      if (raw.length === 0) {
        continue;
      }
      const lower = raw.toLowerCase();
      const schemeEnd = lower.indexOf('://');
      if (schemeEnd <= 0) {
        continue;
      }
      const scheme = lower.substring(0, schemeEnd);
      if (scheme !== 'udp' && scheme !== 'http' && scheme !== 'https') {
        continue;
      }
      const rest = raw.substring(schemeEnd + 3);
      if (rest.length === 0 || rest.indexOf('/') === 0) {
        continue;
      }
      if (out.indexOf(raw) < 0) {
        out.push(raw);
      }
      if (out.length >= 100) {
        break;
      }
    }
    return out;
  }

  private async saveTaskTrackers(t: PanTaskView): Promise<void> {
    if (this.trackerBusy) {
      return;
    }
    const list = this.normalizeTrackerDraft(this.trackerDraft);
    this.trackerBusy = true;
    this.trackerNotice = '正在保存并下发到 BT 引擎…';
    try {
      if (this.panReady) {
        await this.pan.setTaskTrackers(t.id, list);
      }
      this.panTasks = this.pan.taskList();
      this.trackerDraft = list.join('\n');
      this.trackerNotice = list.length > 0 ? ('已应用 ' + list.length.toString() + ' 个 Tracker（去重后）') : '已清空自定义 Tracker，恢复默认公开列表';
    } catch (e) {
      const err = e as Error;
      this.trackerNotice = '保存 Tracker 失败：' + (err.message ?? String(e));
    }
    this.trackerBusy = false;
  }

  private async removeTaskTracker(t: PanTaskView, target: string): Promise<void> {
    if (this.trackerBusy) {
      return;
    }
    const cur: string[] = t.trackers ?? [];
    const next: string[] = [];
    for (let i = 0; i < cur.length; i++) {
      if (cur[i] !== target) {
        next.push(cur[i]);
      }
    }
    this.trackerBusy = true;
    this.trackerNotice = '正在删除并下发到 BT 引擎…';
    try {
      if (this.panReady) {
        await this.pan.setTaskTrackers(t.id, next);
      }
      this.panTasks = this.pan.taskList();
      this.trackerDraft = next.join('\n');
      this.trackerNotice = '已删除该 Tracker 并应用';
    } catch (e) {
      const err = e as Error;
      this.trackerNotice = '删除 Tracker 失败：' + (err.message ?? String(e));
    }
    this.trackerBusy = false;
  }

  private async panPauseTask(t: PanTaskView): Promise<void> {
    if (t.id === this.panBusyTaskId) {
      return;
    }
    this.panBusyTaskId = t.id;
    this.panAutoPausedIds.delete(t.id);
    try {
      await this.pan.pauseTask(t.id);
      this.panNotice = '已暂停：' + t.name;
    } catch (e) {
      const err = e as Error;
      this.panError = '暂停失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
    } finally {
      this.panBusyTaskId = '';
    }
  }

  private async panResumeTask(t: PanTaskView): Promise<void> {
    this.refreshNetworkPolicy(true);
    if (this.networkBlocked) {
      this.panNotice = (this.networkBlockedNotice.length > 0 ? this.networkBlockedNotice : '当前网络策略受限，') +
        '；等待 Wi-Fi 或有线网络后再继续';
      return;
    }
    if (t.id === this.panBusyTaskId) {
      return;
    }
    this.panBusyTaskId = t.id;
    this.panAutoPausedIds.delete(t.id);
    try {
      await this.pan.resumeTask(t.id);
      this.panNotice = (t.status === 'failed' ? '已重试：' : '已继续：') + t.name;
      this.panTasks = this.pan.taskList();
      this.service.refreshBackground();
    } catch (e) {
      const err = e as Error;
      this.panError = '继续失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
    } finally {
      this.panBusyTaskId = '';
    }
  }

  private panRequestRemove(t: PanTaskView): void {
    if (t.id === this.panBusyTaskId) {
      return;
    }
    if (t.status === 'completed') {
      this.panRemoveTask(t, false);
      return;
    }
    AlertDialog.show({
      title: '移除未完成任务',
      message: '将取消并移除“' + t.name + '”的任务记录，同时清理该任务尚未完成的沙盒临时文件；已导出的副本和其他任务文件不会受影响。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '移除记录',
        action: () => { this.panRemoveTask(t, false); }
      }
    });
  }

  private panRequestDelete(t: PanTaskView): void {
    if (t.id === this.panBusyTaskId) {
      return;
    }
    AlertDialog.show({
      title: '删除任务与文件',
      message: '将取消“' + t.name + '”并永久删除该任务在沙盒中的下载文件及任务记录，此操作不可撤销；已导出或另存的副本不受影响。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除任务与文件',
        action: () => { this.panRemoveTask(t, true); }
      }
    });
  }

  private async panRemoveTask(t: PanTaskView, deleteFile: boolean): Promise<void> {
    if (t.id === this.panBusyTaskId) {
      return;
    }
    this.panBusyTaskId = t.id;
    try {
      const wasCompleted = t.status === 'completed';
      const report: PanRemovalReport = await this.pan.removeTasks([t.id], deleteFile);
      let msg = deleteFile ? '已删除任务及其沙盒文件（已导出的副本不受影响）：' + t.name :
        '已移除任务记录（沙盒文件与已导出的副本仍保留）：' + t.name;
      if (!deleteFile && !wasCompleted) {
        msg = report.deleted > 0 ? '已移除未完成任务并清理其沙盒临时文件（已导出的副本不受影响）：' + t.name :
          '已移除任务记录（已导出的副本不受影响）：' + t.name;
      }
      if (report.failed > 0) {
        msg = '任务记录已处理，但有 ' + report.failed.toString() + ' 个沙盒文件清理失败（已导出的副本不受影响）';
      }
      this.panNotice = msg;
      this.panTasks = this.pan.taskList();
      this.service.refreshBackground();
    } catch (e) {
      const err = e as Error;
      this.panError = '取消/删除失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
    } finally {
      this.panBusyTaskId = '';
    }
  }

  private async panRetryFailed(): Promise<void> {
    this.refreshNetworkPolicy(true);
    if (this.networkBlocked) {
      this.panNotice = (this.networkBlockedNotice.length > 0 ? this.networkBlockedNotice : '当前网络策略受限，') +
        '；等待 Wi-Fi 或有线网络后再重试';
      return;
    }
    if (!this.panReady) {
      return;
    }
    try {
      const n = await this.pan.retryFailed();
      this.panNotice = '已重试 ' + n.toString() + ' 个失败任务';
      this.panTasks = this.pan.taskList();
      this.service.refreshBackground();
    } catch (e) {
      const err = e as Error;
      this.panError = '重试失败：' + (err.message ?? String(e));
    }
  }

  private async panPauseAll(): Promise<void> {
    if (!this.panReady) {
      return;
    }
    this.panAutoPausedIds.clear();
    try {
      await this.pan.pauseAll();
      this.panNotice = '已暂停全部网盘任务';
    } catch (e) {
      const err = e as Error;
      this.panError = '全部暂停失败：' + (err.message ?? String(e));
    }
  }

  private async panResumeAll(): Promise<void> {
    this.refreshNetworkPolicy(true);
    if (this.networkBlocked) {
      this.panNotice = (this.networkBlockedNotice.length > 0 ? this.networkBlockedNotice : '当前网络策略受限，') +
        '；等待 Wi-Fi 或有线网络后再继续';
      return;
    }
    if (!this.panReady) {
      return;
    }
    this.panAutoPausedIds.clear();
    try {
      await this.pan.resumeAll();
      this.panNotice = '已继续全部网盘任务';
      this.panTasks = this.pan.taskList();
      this.service.refreshBackground();
    } catch (e) {
      const err = e as Error;
      this.panError = '全部继续失败：' + (err.message ?? String(e));
    }
  }

  private async panClearCompleted(): Promise<void> {
    if (!this.panReady) {
      return;
    }
    try {
      await this.pan.clearCompleted();
      this.panTasks = this.pan.taskList();
    } catch (e) {
      const err = e as Error;
      this.panError = '清理网盘记录失败：' + (err.message ?? String(e));
    }
  }

  private async panRefreshAccounts(): Promise<void> {
    if (!this.panReady) {
      return;
    }
    try {
      this.panAccounts = await this.pan.refreshAccounts();
      this.panNotice = '账号状态已刷新';
    } catch (e) {
      const err = e as Error;
      this.panLoginMsg = '刷新账号失败：' + (err.message ?? String(e));
    }
  }

  private panAccountActiveText(a: PanAccount): string {
    if (!a.loggedIn) {
      return '未登录';
    }
    if (a.expired) {
      return '登录已失效';
    }
    if (!a.checked) {
      return '已保存登录信息（待联网校验）';
    }
    return '已登录';
  }

  private visiblePanAccounts(): PanAccount[] {
    // 是否展示完全由能力清单的 allowed / deferred 决定；暂缓 Provider 的账号数据仍保留。
    return this.panAccounts.filter((a: PanAccount): boolean => Capabilities.providerAllowed(a.provider));
  }

  private panSharePlaceholder(): string {
    const names = Capabilities.shareProviderNames();
    const prefix = names.length > 0 ? names.join(' / ') + ' ' : '';
    return '粘贴 ' + prefix + '分享链接或磁力链接';
  }

  private panAccountLoginLabel(a: PanAccount): string {
    return Capabilities.providerLoginButtonLabel(a.provider, a.loggedIn, this.panIsQrFor(a.provider));
  }

  private panTokenFallbackLabel(a: PanAccount): string {
    return Capabilities.providerFallbackLabel(a.provider);
  }

  private panWebLoginHelp(provider: string): string {
    if (provider === 'pan123') {
      return '网页登录凭证：在电脑浏览器登录 123云盘网页版，F12 → 应用 → 本地存储，复制 authorToken 的值。';
    }
    if (provider === 'baidu') {
      return '网页登录凭证：在电脑浏览器登录百度网盘网页版，F12 → 应用 → Cookie，复制 BDUSS 和 STOKEN，按「BDUSS=…; STOKEN=…」粘贴。';
    }
    if (provider === 'quark') {
      return '网页登录凭证：在电脑浏览器登录夸克网盘网页版，F12 → 网络 → 任意 drive-pc.quark.cn 请求，复制请求头里整段 Cookie。';
    }
    if (provider === 'pikpak') {
      return 'PikPak 请在应用内网页授权登录；如浏览器授权后未自动完成，可粘贴网页登录后的凭证，仅保存在本机账号库。';
    }
    return '从浏览器登录后的 Cookie / 凭证中复制，仅保存在本机账号库';
  }

  private panIsQrFor(provider: string): boolean {
    return this.panQrProvider === provider && this.panQrId.length > 0;
  }

  private stopPanQrTimer(): void {
    if (this.panQrTimer >= 0) {
      clearInterval(this.panQrTimer);
      this.panQrTimer = -1;
    }
  }

  private clearPanQr(): void {
    this.panQrSession++;
    this.stopPanQrTimer();
    this.closePanWebOnly();
    this.panQrProvider = '';
    this.panQrId = '';
    this.panQrImage = '';
    this.panQrHint = '';
    this.panQrLink = '';
    this.panQrState = '';
  }

  private panResumeQrTimer(): void {
    if (this.panQrTimer >= 0 || !this.appInForeground || this.page !== 'settings') {
      return;
    }
    if (this.panQrProvider.length === 0 || this.panQrId.length === 0 || this.panQrId === 'web') {
      return;
    }
    this.panQrTimer = setInterval(() => {
      this.panPollQr();
    }, 2000);
    this.panPollQr();
  }

  private async panStartLogin(a: PanAccount): Promise<void> {
    if (!this.panReady) {
      this.panLoginMsg = '网盘服务尚未就绪';
      return;
    }
    if (!a.canLogin || !Capabilities.providerCanLogin(a.provider)) {
      const note = a.note.length > 0 ? a.note : '该平台暂不支持应用内账号登录';
      this.panLoginMsg = a.providerName + '：' + note;
      return;
    }
    const loginMethods = Capabilities.providerLoginMethods(a.provider);
    if (loginMethods.indexOf('qr') < 0 && loginMethods.indexOf('web') < 0) {
      // 仅凭证登录的 Provider 直接进入凭证粘贴，不再调用不存在的二维码流程。
      this.openPanTokenFallback(a);
      this.panLoginMsg = '请粘贴 ' + a.providerName + ' 登录凭证';
      return;
    }
    if (this.panIsQrFor(a.provider)) {
      this.clearPanQr();
      this.panLoginMsg = '已取消 ' + a.providerName + ' 登录';
      return;
    }
    this.clearPanQr();
    const session = this.panQrSession;
    this.panLoginMsg = '正在获取 ' + a.providerName + ' 登录二维码…';
    try {
      const view: PanQRView = await this.pan.startQR(a.provider);
      if (session !== this.panQrSession || this.page !== 'settings') {
        return;
      }
      this.panQrProvider = a.provider;
      this.panQrId = view.id;
      this.panQrImage = view.image ?? '';
      this.panQrHint = view.hint ?? '';
      const qrLink = view.link ?? '';
      this.panQrLink = qrLink;
      this.panQrState = '等待扫码';
      this.panLoginMsg = '';
      const authUrl = qrLink.length > 0 ? qrLink : (view.link2 ?? '');
      if (authUrl.length > 0) {
        // PikPak 等需要在浏览器打开链接完成授权，链接由原版引擎给出
        if (Capabilities.providerSupportsLoginMethod(a.provider, 'web') && loginMethods.indexOf('qr') < 0) {
          // 仅打开授权页面，保留原版 qr id 以便自动轮询授权结果
          this.panWebKind = a.provider;
          this.panWebUrl = authUrl;
          this.panWebMsg = '';
          this.panWebOpen = true;
          this.panLoginMsg = '请在授权页面完成登录';
          this.panNotice = '请在授权页面完成登录，完成后会自动返回';
        } else {
          this.panNotice = '请在浏览器打开授权链接，完成后回到此页';
        }
      }
      if (this.panQrId.length > 0) {
        this.panResumeQrTimer();
      } else if (this.panQrLink.length > 0) {
        this.panLoginMsg = '请复制授权链接到浏览器登录，完成后刷新账号状态';
      } else {
        this.panLoginMsg = a.providerName + ' 登录入口已调用，但未返回二维码或链接';
      if (Capabilities.providerSupportsLoginMethod(a.provider, 'cookie')) {
        this.panLoginMsg = a.providerName + ' 未返回二维码，可改用凭证粘贴登录';
      }
      }
    } catch (e) {
      if (session !== this.panQrSession || this.page !== 'settings') {
        return;
      }
      const err = e as Error;
      const reason = err.message ?? String(e);
      this.panLoginMsg = a.providerName + '：' + reason;
      this.panNotice = this.panLoginMsg;
      this.clearPanQr();
    }
  }

  private async panPollQr(): Promise<void> {
    if (!this.appInForeground || this.page !== 'settings') {
      this.stopPanQrTimer();
      return;
    }
    if (this.panQrProvider.length === 0 || this.panQrId.length === 0 || this.panQrId === 'web') {
      return;
    }
    const session = this.panQrSession;
    const provider = this.panQrProvider;
    const qrId = this.panQrId;
    const flightKey = session.toString() + '\n' + provider + '\n' + qrId;
    if (this.panQrInFlight.has(flightKey)) {
      // 原版百度 pollQR 为约 30 秒长轮询，禁止定时器重入并发查询
      return;
    }
    this.panQrInFlight.add(flightKey);
    let res: PanQRPoll;
    try {
      res = await this.pan.pollQR(provider, qrId);
    } catch (e) {
      this.panQrInFlight.delete(flightKey);
      if (session !== this.panQrSession || provider !== this.panQrProvider || qrId !== this.panQrId) {
        return;
      }
      const err = e as Error;
      this.panLoginMsg = '查询登录状态失败：' + (err.message ?? String(e));
      return;
    }
    this.panQrInFlight.delete(flightKey);
    if (session !== this.panQrSession || provider !== this.panQrProvider || qrId !== this.panQrId) {
      return;
    }
    const pollMsg = res.message ?? '';
    if (pollMsg.length > 0) {
      this.panQrState = pollMsg;
    }
    if (res.state === 'confirmed') {
      this.clearPanQr();
      const refreshSession = this.panQrSession;
      this.panLoginMsg = '登录成功，正在刷新账号状态…';
      try {
        const accounts = await this.pan.refreshAccounts();
        if (refreshSession !== this.panQrSession) {
          return;
        }
        this.panAccounts = accounts;
        this.panLoginMsg = '登录成功，账号状态已刷新';
        this.panNotice = this.panLoginMsg;
      } catch (e) {
        if (refreshSession !== this.panQrSession) {
          return;
        }
        const err = e as Error;
        this.panLoginMsg = '登录成功，但账号状态刷新失败：' + (err.message ?? String(e));
        this.panNotice = this.panLoginMsg;
      }
    } else if (res.state === 'scanned') {
      this.panQrState = '已扫码，请在手机上确认登录';
    } else if (res.state === 'waiting') {
      this.panQrState = '等待扫码';
    } else if (res.state === 'expired') {
      this.panLoginMsg = pollMsg.length > 0 ? pollMsg : '二维码已过期，请重新获取';
      this.clearPanQr();
    } else if (res.state === 'rejected') {
      this.panLoginMsg = pollMsg.length > 0 ? pollMsg : '登录被拒绝';
      this.clearPanQr();
    }
  }

  private async panLogout(a: PanAccount): Promise<void> {
    if (!this.panReady) {
      return;
    }
    try {
      await this.pan.logout(a.provider);
      this.panAccounts = this.pan.accounts.slice();
      this.panLoginMsg = '已退出 ' + a.providerName + ' 登录';
      this.panNotice = this.panLoginMsg;
    } catch (e) {
      const err = e as Error;
      this.panLoginMsg = '退出登录失败：' + (err.message ?? String(e));
    }
  }

  // ───────────── 统一网页登录（UC / 迅雷 / PikPak 授权）与验证码 ─────────────

  private stopLoginPoll(): void {
    if (this.loginPollTimer >= 0) {
      clearInterval(this.loginPollTimer);
      this.loginPollTimer = -1;
    }
  }

  private closePanWebOnly(): void {
    this.stopLoginPoll();
    this.panWebOpen = false;
    this.panWebUrl = '';
    this.panWebKind = '';
    this.panWebMsg = '';
  }

  private closePanWeb(): void {
    this.clearPanQr();
    this.panLoginMsg = '已关闭登录页面';
  }

  private openWebLogin(provider: string, providerName: string, url: string, kind: string): void {
    this.clearPanQr();
    this.loginPollAttempts = 0;
    this.panQrProvider = provider;
    this.panQrId = 'web';
    this.panWebKind = kind;
    this.panWebUrl = url;
    this.panWebMsg = '';
    this.panWebOpen = true;
    this.panLoginMsg = kind === 'pikpak' ? '请在授权页面完成登录' :
      ('请在页面内完成 ' + providerName + ' 登录');
    if (kind === 'uc' || kind === 'xunlei') {
      this.loginPollTimer = setInterval(() => {
        this.pollWebLogin();
      }, 1000);
    }
  }

  private async pollWebLogin(): Promise<void> {
    if (!this.panWebOpen) {
      this.stopLoginPoll();
      return;
    }
    if (this.panWebKind === 'uc') {
      let raw = '';
      try {
        raw = webview.WebCookieManager.fetchCookieSync('https://pc-api.uc.cn/1/clouddrive/member', false);
      } catch (e) {
        return;
      }
      const token = this.ucLoginCookie(raw);
      if (token.length === 0) {
        return;
      }
      this.stopLoginPoll();
      await this.finishWebLogin('uc', token);
      return;
    }
    if (this.panWebKind === 'xunlei') {
      if (this.loginPollBusy) {
        return;
      }
      this.loginPollBusy = true;
      try {
        const res = await this.loginWeb.runJavaScriptExt(
          "(function(){try{return location.origin === 'https://pan.xunlei.com' && !!window.$nuxt?.$store?.getters['users/isLogin'];}catch(e){return false;}})()"
        );
        let logged = false;
        if (res.getType() === webview.JsMessageType.BOOLEAN) {
          logged = res.getBoolean();
        }
        if (!logged || !this.panWebOpen || this.panWebKind !== 'xunlei') {
          return;
        }
        this.stopLoginPoll();
        try {
          await webview.WebCookieManager.saveCookieAsync();
        } catch (e) {
        }
        const random = cryptoFramework.createRandom();
        const generated = random.generateRandomSync(16);
        const bytes = new Uint8Array(generated.data);
        let profileId = '';
        const digits = '0123456789abcdef';
        for (let i = 0; i < bytes.length; i++) {
          profileId += digits.charAt((bytes[i] >> 4) & 0x0f) + digits.charAt(bytes[i] & 0x0f);
        }
        await this.finishWebLogin('xunlei', profileId);
      } catch (e) {
        // 页面跳转期间脚本执行失败，下一轮继续
      } finally {
        this.loginPollBusy = false;
      }
    }
  }

  private async finishWebLogin(provider: string, token: string): Promise<void> {
    if (!this.panWebOpen) {
      return;
    }
    this.panWebMsg = '正在校验登录状态…';
    try {
      await this.pan.loginToken(provider, token);
      this.panAccounts = this.pan.accounts.slice();
      this.clearPanQr();
      this.panLoginMsg = '登录成功，账号状态已刷新';
      this.panNotice = this.panLoginMsg;
      this.panWebMsg = '';
    } catch (e) {
      const err = e as Error;
      this.panWebMsg = '登录校验失败：' + (err.message ?? String(e));
      if (provider === 'uc' || provider === 'xunlei') {
        // 可能登录尚未完全落盘，继续轮询几次
        this.loginPollAttempts++;
        if (this.loginPollTimer < 0 && this.panWebOpen && this.loginPollAttempts < 3) {
          this.loginPollTimer = setInterval(() => {
            this.pollWebLogin();
          }, 1500);
        }
      }
    }
  }

  /** 与 Android UcLoginActivity.ucLoginCookie 相同的校验规则。 */
  private ucLoginCookie(raw: string): string {
    if (raw.length === 0) {
      return '';
    }
    let pus = '';
    let puus = '';
    const parts = raw.split(';');
    for (let i = 0; i < parts.length; i++) {
      const seg = parts[i].trim();
      const eq = seg.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const name = seg.substring(0, eq).trim();
      const value = seg.substring(eq + 1).trim();
      if (name !== '__pus' && name !== '__puus') {
        continue;
      }
      if (value.length === 0 || value.length > 4096) {
        return '';
      }
      for (let j = 0; j < value.length; j++) {
        const code = value.charCodeAt(j);
        if (code < 33 || code > 126 || value.charAt(j) === '"' || value.charAt(j) === '\\' ||
          value.charAt(j) === ',') {
          return '';
        }
      }
      if (name === '__pus') {
        if (pus.length > 0 && pus !== value) {
          return '';
        }
        pus = value;
      } else {
        if (puus.length > 0 && puus !== value) {
          return '';
        }
        puus = value;
      }
    }
    if (pus.length === 0) {
      return '';
    }
    return '__pus=' + pus + (puus.length > 0 ? '; __puus=' + puus : '');
  }

  private async submitPanCaptcha(c: PanCaptchaItem): Promise<void> {
    if (this.panCaptchaBusy) {
      return;
    }
    const code = this.panCaptchaCode.trim();
    this.panCaptchaBusy = true;
    try {
      if (code.length === 0) {
        await this.pan.cancelCaptcha(c.id);
      } else {
        await this.pan.submitCaptcha(c.id, code);
      }
      this.panCaptchaCode = '';
      await this.pan.reloadPendingCaptchas();
    } catch (e) {
      const err = e as Error;
      this.panError = '提交验证码失败：' + (err.message ?? String(e));
    } finally {
      this.panCaptchaBusy = false;
      this.panCaptchas = this.pan.captchas.slice();
    }
  }

  private async refreshPanCaptcha(c: PanCaptchaItem): Promise<void> {
    if (this.panCaptchaBusy) {
      return;
    }
    this.panCaptchaBusy = true;
    try {
      await this.pan.refreshCaptcha(c.id);
      this.panCaptchaCode = '';
    } catch (e) {
      // 这张已作废时重新拉取
      await this.pan.reloadPendingCaptchas();
    } finally {
      this.panCaptchaBusy = false;
      this.panCaptchas = this.pan.captchas.slice();
    }
  }

  // ───────────── 原版迅雷网页请求（xunleiWeb 事件）：隐藏 ArkWeb 执行官网脚本 ─────────────

  private stopXunleiTimers(): void {
    if (this.xunleiResultTimer >= 0) {
      clearInterval(this.xunleiResultTimer);
      this.xunleiResultTimer = -1;
    }
    if (this.xunleiTimeoutTimer >= 0) {
      clearTimeout(this.xunleiTimeoutTimer);
      this.xunleiTimeoutTimer = -1;
    }
  }

  private handleXunleiWeb(req: PanXunleiWeb): void {
    if (req.op === 'cancel') {
      if (this.xunleiPending !== null && this.xunleiPending.id === req.id) {
        this.stopXunleiTimers();
        this.xunleiPending = null;
        this.xunleiBusy = false;
        this.xunleiInjected = false;
        this.processXunleiQueue();
      }
      return;
    }
    if (req.op === 'forget') {
      // ArkWeb 只有全局 Cookie 罐：退出迅雷账号时清除网页登录态
      try {
        webview.WebCookieManager.clearAllCookiesSync(false);
        webview.WebCookieManager.saveCookieAsync().catch(() => {});
      } catch (e) {
      }
      const ok: XunleiSimpleResult = { status: 'OK' };
      this.pan.xunleiWebReply(req.id, ok);
      return;
    }
    this.xunleiQueue.push(req);
    this.processXunleiQueue();
  }

  private processXunleiQueue(): void {
    if (this.xunleiBusy || !this.xunleiWebAttached || this.xunleiQueue.length === 0) {
      return;
    }
    const req = this.xunleiQueue.shift() as PanXunleiWeb;
    this.xunleiPending = req;
    this.xunleiInjected = false;
    this.xunleiBusy = true;
    this.xunleiPayload = this.xunleiPayloadJson(req);
    this.xunleiStartedAt = Date.now();
    this.stopXunleiTimers();
    this.xunleiTimeoutTimer = setTimeout(() => {
      if (this.xunleiPending !== null && this.xunleiPending.id === req.id) {
        this.finishXunleiRequest({ error: 'timeout' });
      }
    }, 58000);
    let target = 'https://pan.xunlei.com/';
    if ((req.op === 'list' || req.op === 'link' || req.op === 'stage') &&
      req.shareId !== undefined && req.shareId.length > 0) {
      target = 'https://pan.xunlei.com/s/' + req.shareId;
    }
    try {
      this.xunleiWeb.loadUrl(target);
    } catch (e) {
      this.finishXunleiRequest({ error: 'browser' });
    }
  }

  private xunleiPayloadJson(req: PanXunleiWeb): string {
    const parts: string[] = [];
    const add = (key: string, value: string | undefined): void => {
      if (value !== undefined && value.length > 0) {
        parts.push(JSON.stringify(key) + ':' + JSON.stringify(value));
      }
    };
    add('op', req.op);
    add('owner', req.owner);
    add('shareId', req.shareId);
    add('pass', req.pass);
    add('folder', req.folder);
    add('page', req.page);
    add('fileId', req.fileId);
    add('name', req.name);
    add('bytes', req.bytes);
    add('digest', req.digest);
    add('dir', req.dir);
    add('backup', req.backup);
    add('infoHash', req.infoHash);
    add('taskId', req.taskId);
    add('path', req.path);
    return '{' + parts.join(',') + '}';
  }

  private async onXunleiPageEnd(url: string): Promise<void> {
    if (this.xunleiPending === null || this.xunleiInjected) {
      return;
    }
    if (url.indexOf('https://pan.xunlei.com') !== 0) {
      return;
    }
    this.xunleiInjected = true;
    const req = this.xunleiPending;
    try {
      if (this.xunleiScript.length === 0) {
        const data = getContext(this).resourceManager.getRawFileContentSync('xunlei_web.js');
        this.xunleiScript = util.TextDecoder.create('utf-8').decodeToString(data);
      }
      await this.xunleiWeb.runJavaScriptExt("window.__vdXunleiResult = '';");
      await this.xunleiWeb.runJavaScriptExt(this.xunleiScript);
      if (this.xunleiPending === null || this.xunleiPending.id !== req.id) {
        return;
      }
      const payload = this.xunleiPayload;
      const call = "(function(){try{var __r = readXunlei(" + payload + ");" +
        "Promise.resolve(__r).then(function(v){window.__vdXunleiResult = JSON.stringify(v);})" +
        ".catch(function(){window.__vdXunleiResult = JSON.stringify({error:'network'});});}" +
        "catch(e){window.__vdXunleiResult = JSON.stringify({error:'network'});}})()";
      await this.xunleiWeb.runJavaScriptExt(call);
      this.pollXunleiResult();
    } catch (e) {
      this.finishXunleiRequest({ error: 'browser' });
    }
  }

  private pollXunleiResult(): void {
    if (this.xunleiResultTimer >= 0) {
      clearInterval(this.xunleiResultTimer);
    }
    const req = this.xunleiPending;
    if (req === null) {
      return;
    }
    this.xunleiResultTimer = setInterval(() => {
      this.readXunleiResultDelayed(req.id);
    }, 150);
  }

  private async readXunleiResultDelayed(reqId: string): Promise<void> {
    const pend = this.xunleiPending;
    if (pend === null || pend.id !== reqId) {
      return;
    }
    if (Date.now() - this.xunleiStartedAt > 58000) {
      this.finishXunleiRequest({ error: 'timeout' });
      return;
    }
    try {
      const res = await this.xunleiWeb.runJavaScriptExt("window.__vdXunleiResult || ''");
      if (res.getType() !== webview.JsMessageType.STRING) {
        return;
      }
      const text = res.getString();
      if (text.length === 0 || this.xunleiPending === null || this.xunleiPending.id !== reqId) {
        return;
      }
      if (text.indexOf('Not support type') === 0) {
        return;
      }
      const parsed = JSON.parse(text) as XunleiSimpleResult;
      this.finishXunleiRequest(parsed);
    } catch (e) {
      // 页面跳转中执行失败：继续等待或由超时收口
    }
  }

  private finishXunleiRequest(result: XunleiSimpleResult): void {
    const req = this.xunleiPending;
    if (req === null) {
      return;
    }
    this.stopXunleiTimers();
    this.xunleiPending = null;
    this.xunleiBusy = false;
    this.xunleiInjected = false;
    this.pan.xunleiWebReply(req.id, result);
    this.processXunleiQueue();
  }

  private onXunleiWebError(): void {
    if (this.xunleiPending !== null && !this.xunleiInjected) {
      this.finishXunleiRequest({ error: 'network' });
    }
  }

  // ───────────── 本地 .torrent 选择与导入 ─────────────

  private async pickTorrentFile(): Promise<void> {
    if (this.panLoading || this.panAdding) {
      return;
    }
    try {
      const opts = new picker.DocumentSelectOptions();
      opts.maxSelectNumber = 1;
      opts.fileSuffixFilters = ['种子文件 (.torrent)|.torrent'];
      const uris = await new picker.DocumentViewPicker(getContext(this)).select(opts);
      if (!uris || uris.length === 0) {
        return;
      }
      const ok = await this.panEnsureStarted();
      if (!ok) {
        return;
      }
      const src = fs.openSync(uris[0], fs.OpenMode.READ_ONLY);
      try {
        const stat = fs.statSync(src.fd);
        if (stat.size <= 0) {
          this.panError = '所选种子文件为空';
          return;
        }
        if (stat.size > 32 * 1024 * 1024) {
          this.panError = '种子文件不能超过 32 MiB';
          return;
        }
        const dir = this.filesDirPath + '/torrents';
        if (!fs.accessSync(dir)) {
          fs.mkdirSync(dir, true);
        }
        const dest = dir + '/import-' + Date.now().toString() + '.torrent';
        fs.copyFileSync(src.fd, dest);
        await this.handleGoInput(dest);
      } finally {
        fs.closeSync(src);
      }
    } catch (e) {
      const err = e as Error;
      this.panError = '读取本地种子失败：' + (err.message ?? String(e));
      this.panNotice = this.panError;
    }
  }

  /** 网页登录只允许停留在对应平台的正常域名内，防止在 ArkWeb 中跳转到无关站点。 */
  private isWebHostAllowed(url: string, kind: string): boolean {
    if (url.length === 0 || url.indexOf('about:') === 0 || url.indexOf('data:') === 0 ||
      url.indexOf('blob:') === 0) {
      return true;
    }
    if (url.indexOf('https://') !== 0 && url.indexOf('http://') !== 0) {
      return false;
    }
    const rest = url.substring(url.indexOf('://') + 3);
    let host = rest;
    const slash = rest.indexOf('/');
    if (slash >= 0) {
      host = rest.substring(0, slash);
    }
    const colon = host.indexOf(':');
    if (colon >= 0) {
      host = host.substring(0, colon);
    }
    host = host.toLowerCase();
    if (kind === 'uc') {
      return host === 'uc.cn' || host.endsWith('.uc.cn');
    }
    if (kind === 'xunlei') {
      return host === 'xunlei.com' || host.endsWith('.xunlei.com') ||
        host === 'xunlei.cn' || host.endsWith('.xunlei.cn');
    }
    if (kind.indexOf('site:') === 0) {
      return SiteLoginService.hostAllowed(url, kind.substring(5));
    }
    return true;
  }

  private openPanTokenFallback(a: PanAccount): void {
    this.panTokenProvider = a.provider;
    this.panTokenProviderName = a.providerName;
    this.panTokenInput = '';
    this.panTokenMsg = this.panWebLoginHelp(a.provider);
    this.panTokenOpen = true;
  }

  private async submitPanToken(): Promise<void> {
    const token = this.panTokenInput.trim();
    if (token.length === 0) {
      this.panTokenMsg = '请粘贴登录凭证';
      return;
    }
    this.panTokenMsg = '正在校验凭证…';
    try {
      await this.pan.loginToken(this.panTokenProvider, token);
      this.panAccounts = this.pan.accounts.slice();
      this.panTokenOpen = false;
      this.panTokenInput = '';
      this.panLoginMsg = '登录成功，账号状态已刷新';
      this.panNotice = this.panLoginMsg;
    } catch (e) {
      const err = e as Error;
      this.panTokenMsg = '凭证无效或已过期：' + (err.message ?? String(e));
    }
  }
  private pasteAndParse(): void {
    if (this.parsing) {
      return;
    }
    try {
      const data = pasteboard.getSystemPasteboard().getDataSync();
      const text = data.getPrimaryText();
      if (!text || text.length === 0) {
        this.status = '剪贴板里没有文字，先去 App 里复制链接';
        return;
      }
      this.url = text;
      this.submitInput(text, false);
    } catch (e) {
      const err = e as BusinessError;
      this.status = '读取剪贴板失败: ' + (err.message ?? String(e));
    }
  }

  private newSession(): void {
    if (this.parsing) {
      return;
    }
    this.page = 'home';
    this.drawerOpen = false;
    this.url = '';
    this.cards = [];
    this.selIndices = [];
    this.galleryPicks = [];
    this.files = [];
    this.subtitleFiles = [];
    this.note = '';
    this.lastTitle = '';
    if (!this.busy) {
      this.progress = 0;
      this.progressText = '';
      this.status = '就绪，粘贴链接开始解析';
    } else {
      this.status = '下载任务仍在后台进行，可在「任务」页查看';
    }
  }

  private optionSelects(info: VideoInfo): SelectOption[] {
    const arr: SelectOption[] = [];
    const opts = info.options ?? [];
    for (let i = 0; i < opts.length; i++) {
      arr.push({ value: formatOptionLabel(opts[i], i) });
    }
    return arr;
  }

  private selectedLabel(info: VideoInfo, cardIndex: number): string {
    const opts = info.options ?? [];
    if (opts.length === 0) {
      return '没有可用格式';
    }
    const idx = this.selIndices[cardIndex] ?? 0;
    if (idx < 0 || idx >= opts.length) {
      return '请选择格式';
    }
    return formatOptionLabel(opts[idx], idx);
  }

  private selectOption(cardIndex: number, optIndex: number): void {
    const next = this.selIndices.slice();
    while (next.length <= cardIndex) {
      next.push(0);
    }
    next[cardIndex] = optIndex;
    this.selIndices = next;
  }

  private formatDuration(sec: number): string {
    const s = Math.floor(sec);
    if (s <= 0) {
      return '';
    }
    if (s >= 3600) {
      return Math.floor(s / 3600) + ':' + Math.floor(s / 60 % 60).toString().padStart(2, '0') + ':' +
        Math.floor(s % 60).toString().padStart(2, '0');
    }
    return Math.floor(s / 60) + ':' + Math.floor(s % 60).toString().padStart(2, '0');
  }

  private formatSize(n: number): string {
    if (!n || n <= 0) {
      return '大小未知';
    }
    if (n >= 1073741824) {
      return (n / 1073741824).toFixed(2) + ' GB';
    }
    if (n >= 1048576) {
      return (n / 1048576).toFixed(1) + ' MB';
    }
    return Math.max(1, Math.round(n / 1024)) + ' KB';
  }

  private baseName(path: string): string {
    const i = path.lastIndexOf('/');
    return i >= 0 ? path.substring(i + 1) : path;
  }

  private playFile(path: string, title: string): void {
    try {
      if (!fs.accessSync(path)) {
        this.exportMsg = '文件不存在，无法播放';
        return;
      }
      this.playingUri = fileUri.getUriFromPath(path);
      this.playingTitle = title.length > 0 ? title : this.baseName(path);
    } catch (e) {
      this.exportMsg = '文件不存在，无法播放';
    }
  }

  private collectionSummary(info: VideoInfo): string {
    const c = info.collection;
    if (!c) {
      return '';
    }
    const kind = c.kind ?? '合集';
    if ((c.pos ?? '').length > 0) {
      return kind + ' ' + (c.pos ?? '');
    }
    if ((c.count ?? -1) > 0) {
      return kind + ' ' + (c.count ?? 0) + ' 个';
    }
    return kind;
  }

  private showCollectionEntries(title: string, kind: string, current: number, entries: CollectionEntry[]): boolean {
    if (entries.length === 0) {
      this.status = '这个选集暂无可用视频';
      return false;
    }
    this.collectionKey = '';
    this.collectionSource = '';
    this.collectionPosts = null;
    this.collectionLoading = false;
    this.collectionNote = '';
    this.collectionEntries = entries;
    this.collectionSelected = [];
    this.collectionTitle = title.length > 0 ? title : '选集';
    this.collectionKind = kind;
    this.collectionCurrent = current;
    this.collectionOpen = true;
    return true;
  }

  private openCollection(info: VideoInfo): void {
    const c = info.collection;
    if (!c) {
      return;
    }
    try {
      const raw = this.callBridge('collection_entries', '{"key":' + JSON.stringify(info.key ?? '') + '}');
      const data = JSON.parse(raw) as CollectionData;
      if ((data.error ?? '').length > 0) {
        this.status = '读取选集失败: ' + (data.error ?? '');
        return;
      }
      this.showCollectionEntries(data.title ?? c.title ?? '选集', data.kind ?? c.kind ?? '',
        data.current ?? c.current ?? -1, data.entries ?? []);
    } catch (e) {
      const err = e as BusinessError;
      this.status = '读取选集失败: ' + (err.message ?? String(e));
    }
  }

  private openPlaylist(pl: PlaylistInfo): boolean {
    const title = pl.title ?? pl.kind ?? '播放列表';
    const kind = pl.label ?? pl.kind ?? '';
    const current = pl.current ?? -1;
    let entries: CollectionEntry[] = pl.entries ?? [];
    let finalTitle = title;
    let finalKind = kind;
    let finalCurrent = current;
    this.collectionKey = pl.key ?? '';
    this.collectionSource = pl.source ?? '';
    this.collectionPosts = pl.posts ?? null;
    this.collectionLoading = false;
    this.collectionNote = (pl.posts && pl.posts.note) ? pl.posts.note : '';
    if ((pl.key ?? '').length > 0) {
      try {
        const raw = this.callBridge('collection_entries', '{"key":' + JSON.stringify(pl.key ?? '') + '}');
        const data = JSON.parse(raw) as CollectionData;
        if ((data.error ?? '').length > 0) {
          this.status = '读取播放列表失败: ' + (data.error ?? '');
          return false;
        }
        entries = data.entries ?? [];
        finalTitle = data.title ?? title;
        finalKind = data.kind ?? kind;
        finalCurrent = data.current ?? current;
      } catch (e) {
        const err = e as BusinessError;
        this.status = '读取播放列表失败: ' + (err.message ?? String(e));
        return false;
      }
    }
    const hasMore = this.collectionPosts !== null && (this.collectionPosts.next ?? 0) > 0 &&
      this.collectionSource.length > 0 && this.collectionKey.length > 0;
    if (entries.length === 0 && !hasMore) {
      this.status = '这个选集暂无可用视频';
      return false;
    }
    this.collectionEntries = entries;
    this.collectionSelected = [];
    this.collectionTitle = finalTitle.length > 0 ? finalTitle : '选集';
    this.collectionKind = finalKind;
    this.collectionCurrent = finalCurrent;
    this.collectionOpen = true;
    return true;
  }

  private collectionSummaryText(): string {
    const total = this.collectionPosts !== null ? (this.collectionPosts.total ?? 0) : 0;
    const countText = total > 0 ? ('已加载 ' + this.collectionEntries.length + ' / 共 ' + total + ' 个')
      : ('共 ' + this.collectionEntries.length + ' 个');
    return (this.collectionKind.length > 0 ? this.collectionKind + ' · ' : '') + countText +
      '，点击“解析”打开对应视频';
  }

  private loadMorePlaylist(): void {
    if (this.collectionLoading) {
      return;
    }
    const posts = this.collectionPosts;
    if (posts === null || (posts.next ?? 0) <= 0 || this.collectionKey.length === 0 ||
      this.collectionSource.length === 0) {
      return;
    }
    this.collectionLoading = true;
    const seen: string[] = [];
    for (let i = 0; i < this.collectionEntries.length; i++) {
      const u = this.collectionEntries[i].url ?? '';
      if (u.length > 0) {
        seen.push(u);
      }
    }
    try {
      const raw = this.callBridge('collection_more', JSON.stringify({
        key: this.collectionKey,
        source: this.collectionSource,
        cursor: JSON.stringify(posts),
        urls: seen.join('\n')
      }));
      const data = JSON.parse(raw) as CollectionMore;
      if ((data.error ?? '').length > 0) {
        this.collectionNote = '加载更多失败: ' + (data.error ?? '');
        this.status = this.collectionNote;
        return;
      }
      const page = data.entries ?? [];
      const merged: CollectionEntry[] = [];
      for (let i = 0; i < this.collectionEntries.length; i++) {
        merged.push(this.collectionEntries[i]);
      }
      for (let i = 0; i < page.length; i++) {
        merged.push(page[i]);
      }
      this.collectionEntries = merged;
      const state = data.posts ?? null;
      if (state !== null) {
        this.collectionPosts = state;
      }
      this.collectionNote = state !== null ? (state.note ?? '') : '';
      if (page.length === 0 && this.collectionNote.length === 0) {
        this.collectionNote = '这一页没有读到新的视频';
      }
      this.status = '已加载 ' + this.collectionEntries.length + ' 个视频' +
        ((state !== null && (state.total ?? 0) > 0) ? '，共 ' + (state?.total ?? 0) + ' 个' : '');
    } catch (e) {
      const err = e as BusinessError;
      this.collectionNote = '加载更多失败: ' + (err.message ?? String(e));
      this.status = this.collectionNote;
    } finally {
      this.collectionLoading = false;
    }
  }

  private pickCollectionEntry(entry: CollectionEntry): void {
    this.collectionOpen = false;
    if ((entry.url ?? '').length === 0) {
      this.status = '这个条目没有可用链接';
      return;
    }
    if (this.parsing) {
      this.status = '当前链接仍在解析，请稍候再试';
      return;
    }
    this.page = 'home';
    this.url = entry.url ?? '';
    this.extract();
  }

  private async saveAs(path: string, title: string): Promise<void> {
    const res = await ExportService.saveAs(getContext(this), path, title);
    if (res.ok) {
      this.exportMsg = '已导出：' + ExportService.displayPath(res.path);
    } else if (res.error === '已取消另存为') {
      this.exportMsg = '已取消导出';
    } else {
      this.exportMsg = '导出未完成（原下载文件仍保留，可重试另存为；请检查存储空间或目标位置）：' + res.error;
    }
  }

  private async saveCover(info: VideoInfo): Promise<void> {
    try {
      const dir = getContext(this).filesDir + '/covers';
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
      const raw = this.callBridge('cover', JSON.stringify({ key: info.key ?? '', out_dir: dir }));
      const res = JSON.parse(raw) as CoverReply;
      if ((res.error ?? '').length > 0 || !res.path) {
        this.status = '封面获取失败: ' + (res.error ?? '未返回封面路径');
        return;
      }
      this.status = '封面已获取，请选择保存位置…';
      await this.saveAs(res.path, (info.title ?? 'cover') + ' 封面');
      this.status = this.exportMsg;
    } catch (e) {
      const err = e as BusinessError;
      this.status = '封面获取失败: ' + (err.message ?? String(e));
    }
  }


  private handleGeneric(topic: string, result: Object | null, error: string): void {
    if (error.length > 0) {
      if (topic === 'site-status' || topic === 'site-save' || topic === 'site-clear' || topic === 'site-check-all') {
        this.siteBusy = false;
        this.siteMsg = '登录状态请求失败：' + error;
      } else if (topic === 'comments-fetch') {
        this.commentsBusy = false;
        this.stopCommentsTimer();
        this.commentsMsg = '评论获取失败：' + error;
      } else if (topic === 'bili-favorites') {
        this.biliFavBusy = false;
        this.biliFavMsg = '收藏夹加载失败：' + error;
      } else if (topic === 'danmaku') {
        this.danmakuBusy = false;
        this.status = '弹幕获取失败：' + error;
      } else if (topic === 'core-latest' || topic === 'app-check') {
        this.updateMsg = '检查更新失败：' + error;
      }
      return;
    }
    if (topic === 'site-status' || topic === 'site-clear' || topic === 'site-save') {
      const r = result as SiteAccountsReply;
      if (r !== null && r.error && r.error.length > 0) {
        this.siteBusy = false;
        this.siteMsg = r.error;
        if (topic === 'site-save') {
          this.panWebMsg = r.error;
        }
        return;
      }
      this.siteAccounts = (r !== null && r.sites) ? r.sites : [];
      if (topic === 'site-save') {
        const site = this.panWebKind.indexOf('site:') === 0 ? this.panWebKind.substring(5) : this.pendingSiteTest;
        this.pendingSiteTest = site;
        this.siteMsg = '登录信息已保存，正在校验有效性…';
        this.panWebMsg = '';
        this.panWebOpen = false;
        this.panWebUrl = '';
        this.panWebKind = '';
        this.testSiteLogin(site);
      } else if (topic === 'site-clear') {
        this.siteMsg = '已退出所选站点登录';
        this.siteChecks = [];
        this.siteCheckSites = [];
      }
      this.siteBusy = false;
      this.refreshSiteChecks();
      return;
    }
    if (topic === 'site-check-all') {
      const map = result as Record<string, SiteCheck>;
      const checks: SiteCheck[] = [];
      const sites: string[] = [];
      const keys = Object.keys(map);
      for (let i = 0; i < keys.length; i++) {
        checks.push(map[keys[i]]);
        sites.push(keys[i]);
      }
      this.siteChecks = checks;
      this.siteCheckSites = sites;
      this.siteBusy = false;
      return;
    }
    if (topic === 'site-test') {
      const c = result as SiteCheck;
      const site = this.pendingSiteTest;
      let text = c.text ?? '';
      if (c.state === 'valid') {
        text = '登录有效' + (text.length > 0 ? '：' + text : '');
      } else if (c.state && c.state.length > 0) {
        text = (c.offline ? '网络离线，暂未确认：' : '登录状态：') + text;
      }
      this.siteMsg = text;
      this.siteBusy = false;
      if (site.length > 0) {
        const list = this.siteChecks.slice();
        const sites = this.siteCheckSites.slice();
        let found = false;
        for (let i = 0; i < sites.length; i++) {
          if (sites[i] === site) {
            list[i] = c;
            found = true;
          }
        }
        if (!found) {
          sites.push(site);
          list.push(c);
        }
        this.siteChecks = list;
        this.siteCheckSites = sites;
      }
      return;
    }
    if (topic === 'bili-favorites') {
      this.biliFavBusy = false;
      const r = result as BiliFavReply;
      if (r !== null && r.error && r.error.length > 0) {
        this.biliFavMsg = r.error;
        return;
      }
      if (r !== null && r.playlist) {
        this.biliFavMsg = '已加载收藏夹';
        if (!this.openPlaylist(r.playlist)) {
          this.biliFavMsg = '收藏夹为空或暂时无法打开';
        }
      } else {
        this.biliFavMsg = '没有可用的收藏夹内容';
      }
      return;
    }
    if (topic === 'comments-progress') {
      const prog = (result as CommentProgressReply).progress ?? null;
      this.commentsProgress = ContentService.progressText(prog);
      return;
    }
    if (topic === 'comments-fetch') {
      this.commentsBusy = false;
      this.stopCommentsTimer();
      const r = result as CommentFetchResult;
      if (r === null || r.error && r.error.length > 0) {
        this.commentsMsg = (r !== null && r.error) ? r.error : '评论获取失败';
        this.commentsNeedLogin = (r !== null && r.need_login === true);
        return;
      }
      this.commentsNeedLogin = r.need_login === true;
      this.commentsFiles = ContentService.resultFiles(r);
      const stopped = r.stopped ?? '';
      this.commentsMsg = '已获取主评论 ' + (r.n_main ?? 0) + ' 条、回复 ' + (r.n_sub ?? 0) +
        ' 条、图片 ' + (r.n_pics ?? 0) + ' 张' + (stopped.length > 0 ? '（' + stopped + '）' : '');
      if (this.commentsFiles.length === 0) {
        this.commentsMsg = this.commentsMsg + '，但没有生成可保存的文件';
      }
      return;
    }
    if (topic === 'danmaku') {
      this.danmakuBusy = false;
      const r = result as DanmakuReply;
      if (r === null || (r.error ?? '').length > 0) {
        this.status = '弹幕获取失败：' + ((r !== null && r.error) ? r.error : '空响应');
        return;
      }
      if ((r.xml ?? '').length === 0) {
        this.status = '弹幕获取失败：未返回弹幕文件';
        return;
      }
      this.status = '弹幕已获取（' + (r.count ?? 0) + ' 条），请选择保存位置…';
      this.saveAs(r.xml ?? '', this.pendingDanmakuTitle + ' 弹幕');
      return;
    }
    if (topic === 'core-latest') {
      const r = result as CoreLatestReply;
      if (r === null || r.error && r.error.length > 0) {
        this.coreLatestMsg = '内核检查失败：' + ((r !== null && r.error) ? r.error : '空响应');
      } else {
        this.coreLatestMsg = (r.uptodate === true ? '已是最新内核（' : '最新内核：') +
          (r.latest ?? '') + (r.uptodate === true ? '）' : '，' + (r.newer === true ? '有新版本可用' : '当前无需更新'));
      }
      return;
    }
    if (topic === 'app-check') {
      const r = result as AppCheckReply;
      if (r === null || r.error && r.error.length > 0) {
        this.appLatestMsg = '应用更新检查失败：' + ((r !== null && r.error) ? r.error : '空响应');
      } else {
        this.appLatestMsg = '最新应用版本：' + (r.version ?? '未知') +
          ((r.page ?? '').length > 0 ? ' · 发布页：' + (r.page ?? '') : '') +
          ((r.notes ?? '').length > 0 ? '\n' + (r.notes ?? '') : '');
      }
      return;
    }
  }

  private refreshSiteAccounts(): void {
    this.siteBusy = true;
    this.siteMsg = '正在读取已保存的站点登录…';
    this.loginService.callRpcTopic('site-status', 'cookies_status', '{}');
  }

  private refreshSiteChecks(): void {
    if (this.siteAccounts.length === 0) {
      this.siteChecks = [];
      this.siteCheckSites = [];
      return;
    }
    this.loginService.callRpcTopic('site-check-all', 'logins_check', '{"force":false}');
  }

  private siteName(site: string): string {
    const spec = SiteLoginService.spec(site);
    return spec !== null ? spec.label : site;
  }

  private siteAccount(site: string): SiteAccount | null {
    for (let i = 0; i < this.siteAccounts.length; i++) {
      if (this.siteAccounts[i].site === site) {
        return this.siteAccounts[i];
      }
    }
    return null;
  }

  private siteCheck(site: string): SiteCheck | null {
    for (let i = 0; i < this.siteCheckSites.length; i++) {
      if (this.siteCheckSites[i] === site) {
        return this.siteChecks[i];
      }
    }
    return null;
  }

  private openSiteLogin(site: string): void {
    const spec = SiteLoginService.spec(site);
    if (spec === null) {
      return;
    }
    this.pendingSiteTest = site;
    this.openWebLogin(site, spec.label, spec.startUrl, 'site:' + site);
    this.panWebMsg = '请在网页内手动完成 ' + spec.label + ' 官方登录，完成后点击「保存登录」。应用不会读取密码或验证码。';
  }

  private saveSiteCookiesFromWeb(): void {
    if (this.panWebKind.indexOf('site:') !== 0) {
      return;
    }
    const spec = SiteLoginService.spec(this.panWebKind.substring(5));
    if (spec === null) {
      return;
    }
    const headers: string[] = [];
    for (let i = 0; i < spec.cookieUrls.length; i++) {
      try {
        const raw = webview.WebCookieManager.fetchCookieSync(spec.cookieUrls[i], false);
        if (raw.length > 0) {
          headers.push(raw);
        }
      } catch (e) {
      }
    }
    if (headers.length === 0) {
      this.panWebMsg = '尚未获取到登录 Cookie，请确认已在网页内完成登录后重试';
      return;
    }
    const cookiesJson = SiteLoginService.buildCookiesJson(spec, headers);
    this.panWebMsg = '正在保存并校验登录…';
    this.siteBusy = true;
    this.loginService.callRpcTopic('site-save', 'site_cookies_save', JSON.stringify({
      site: spec.site,
      cookies_json: cookiesJson
    }));
  }

  private testSiteLogin(site: string): void {
    if (site.length === 0) {
      return;
    }
    this.pendingSiteTest = site;
    this.siteBusy = true;
    this.siteMsg = '正在检查登录有效性…';
    this.loginService.callRpcTopic('site-test', 'login_test', JSON.stringify({ site: site }));
  }

  private confirmLogoutSite(site: string): void {
    AlertDialog.show({
      title: '退出登录',
      message: '确定清除 ' + this.siteName(site) + ' 的本地登录信息？之后需要重新授权才能访问该站点的账号内容。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '退出登录',
        action: () => {
          this.siteBusy = true;
          this.siteMsg = '正在退出登录…';
          this.loginService.callRpcTopic('site-clear', 'cookies_clear', JSON.stringify({ site: site }));
        }
      }
    });
  }

  private loadBiliFavorites(): void {
    if (this.biliFavBusy) {
      return;
    }
    this.biliFavBusy = true;
    this.biliFavMsg = '正在加载 B站收藏夹…';
    this.loginService.callRpcTopic('bili-favorites', 'bili_favorites', '{}');
  }

  private openComments(info: VideoInfo): void {
    this.commentsUrl = info.url ?? '';
    this.commentsTitle = info.title ?? '评论';
    this.commentsOpen = true;
    this.commentsFiles = [];
    this.commentsMsg = '';
    this.commentsProgress = '';
    this.commentsNeedLogin = false;
    this.commentsBusy = false;
    this.stopCommentsTimer();
  }

  private stopCommentsTimer(): void {
    if (this.commentsTimer >= 0) {
      clearInterval(this.commentsTimer);
      this.commentsTimer = -1;
    }
  }

  private closeComments(): void {
    if (this.commentsBusy) {
      this.cancelComments();
    }
    this.stopCommentsTimer();
    this.commentsOpen = false;
  }

  private startCommentsFetch(): void {
    if (this.commentsBusy) {
      return;
    }
    if (this.commentsUrl.length === 0) {
      this.commentsMsg = '缺少视频链接，请重新解析后再试';
      return;
    }
    const opts: CommentOptions = ContentService.defaultOptions();
    opts.sort = this.commentsSort;
    opts.max_main = Math.max(1, Math.floor(this.commentsMax));
    opts.sub_mode = this.commentsSubMode;
    opts.formats = [this.commentsFormat];
    opts.images = this.commentsImages;
    opts.avatars = this.commentsAvatars;
    const outRoot = this.filesDirPath + '/comments';
    this.commentsBusy = true;
    this.commentsMsg = '正在获取评论…';
    this.commentsProgress = '';
    this.commentsFiles = [];
    this.commentsNeedLogin = false;
    this.loginService.callRpcTopic('comments-fetch', 'comments_fetch', JSON.stringify({
      url: this.commentsUrl,
      opts_json: ContentService.buildOptionsJson(opts),
      out_root: outRoot,
      yt_key: ''
    }));
    this.stopCommentsTimer();
    this.commentsTimer = setInterval(() => {
      if (this.commentsBusy) {
        this.loginService.callRpcTopic('comments-progress', 'comments_status', '{}');
      }
    }, 700);
  }

  private cancelComments(): void {
    if (!this.commentsBusy) {
      return;
    }
    this.commentsMsg = '正在停止评论获取，已抓取的内容会保留…';
    this.loginService.callRpcTopic('comments-cancel', 'comments_cancel', '{}');
  }

  private async saveCommentFile(file: CommentFileItem): Promise<void> {
    await this.saveAs(file.path, this.commentsTitle + ' 评论-' + file.format);
    this.commentsMsg = this.exportMsg;
  }

  private fetchDanmaku(info: VideoInfo, cardIndex: number): void {
    if (this.danmakuBusy) {
      return;
    }
    if ((info.key ?? '').length === 0) {
      this.status = '缺少解析结果，请重新解析后再获取弹幕';
      return;
    }
    const dir = this.filesDirPath + '/danmaku';
    try {
      if (!fs.accessSync(dir)) {
        fs.mkdirSync(dir, true);
      }
    } catch (e) {
    }
    this.danmakuBusy = true;
    this.pendingDanmakuTitle = info.title ?? '视频';
    this.status = '正在获取弹幕…';
    this.loginService.callRpcTopic('danmaku', 'danmaku_prepare', JSON.stringify({
      key: info.key ?? '',
      index: this.selIndices[cardIndex] ?? 0,
      out_dir: dir
    }));
  }

  private refreshCoreInfo(): void {
    try {
      const raw = this.callBridge('core_info', '{}');
      const info = JSON.parse(raw) as CoreInfoReply;
      const active = (info.active ?? '').length > 0 ? (info.active ?? '') : (info.version ?? '');
      const bundled = info.bundled ?? '';
      const downloaded = info.downloaded ?? '';
      this.coreVersion = '当前内核：' + (active.length > 0 ? active : '未知') +
        (bundled.length > 0 ? ' · 随包：' + bundled : '') +
        (downloaded.length > 0 ? ' · 已下载：' + downloaded : '');
      if ((info.error ?? '').length > 0) {
        this.coreVersion = this.coreVersion + '（' + (info.error ?? '') + '）';
      }
    } catch (e) {
      const err = e as BusinessError;
      this.coreVersion = '读取内核信息失败：' + (err.message ?? String(e));
    }
  }

  private checkCoreLatest(): void {
    this.coreLatestMsg = '正在检查解析内核更新…';
    this.loginService.callRpcTopic('core-latest', 'core_latest', '{}');
  }

  private confirmResetCore(): void {
    AlertDialog.show({
      title: '重置解析内核',
      message: '确定清除已下载的内核版本并恢复随包内核？不会删除账号、历史、任务和下载文件。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '重置',
        action: () => {
          try {
            const raw = this.callBridge('core_reset', '{}');
            this.updateMsg = '内核已重置：' + raw;
            this.refreshCoreInfo();
          } catch (e) {
            const err = e as BusinessError;
            this.updateMsg = '内核重置失败：' + (err.message ?? String(e));
          }
        }
      }
    });
  }

  private checkAppUpdate(): void {
    this.appLatestMsg = '正在检查应用更新…';
    this.loginService.callRpcTopic('app-check', 'app_check', JSON.stringify({ current: '0.5.0-alpha.1' }));
  }

  private loadHelpRemote(): void {
    try {
      const raw = this.callBridge('help_json', '{}');
      const help = JSON.parse(raw) as HelpReply;
      this.helpRemoteMsg = help.qq_text ?? '';
    } catch (e) {
      this.helpRemoteMsg = '帮助说明读取失败';
    }
  }

  private async exportDiagnostics(): Promise<void> {
    try {
      let log = this.readText('bridge.log');
      if (log.length === 0) {
        log = '暂无本地错误日志';
      }
      log = log.replace(/(cookie|token|password|secret|authorization)[^\\n]*/gi, '$1=[已脱敏]');
      const name = 'diagnostics-' + Date.now().toString() + '.log';
      this.writeText(name, log);
      this.diagMsg = '正在导出脱敏日志…';
      await this.saveAs(getContext(this).filesDir + '/' + name, 'Harmony-link-downloader 诊断日志');
      this.diagMsg = this.exportMsg;
    } catch (e) {
      const err = e as BusinessError;
      this.diagMsg = '导出日志失败：' + (err.message ?? String(e));
    }
  }

  private async applyProxy(showResult: boolean): Promise<void> {
    const value = this.proxyUrl.trim();
    try {
      const ack = this.bridge.setProxy(value);
      if (!ack.ok) {
        this.proxyMsg = ack.error ?? '代理设置失败';
        return;
      }
      this.persistSettings();
      if (this.panReady) {
        const cur = this.pan.settings;
        const next: PanSettings = {
          downloadDir: cur.downloadDir, maxConcurrent: cur.maxConcurrent, connsPerTask: cur.connsPerTask,
          speedLimitKB: cur.speedLimitKB, maxAutoRetries: cur.maxAutoRetries, proxy: value,
          clipboardWatch: cur.clipboardWatch, closeAction: cur.closeAction, theme: cur.theme
        };
        try {
          await this.pan.saveSettings(next);
        } catch (e) {
        }
      }
      this.proxyMsg = showResult ? (value.length > 0 ? '代理已生效（Python 解析/下载与网盘引擎）' : '已恢复直连（不使用代理）') : '';
    } catch (e) {
      const err = e as BusinessError;
      this.proxyMsg = '代理设置失败：' + (err.message ?? String(e));
    }
  }

  private renameRecord(isParse: boolean, id: number): void {
    const title = this.renameText.trim();
    if (title.length === 0) {
      this.status = '标题不能为空';
      return;
    }
    try {
      if (isParse) {
        this.callBridge('parse_rename', JSON.stringify({ row_id: id, title: title }));
      } else {
        this.callBridge('history_rename', JSON.stringify({ row_id: id, title: title }));
      }
      this.renameKey = '';
      this.renameText = '';
      this.loadHistory();
      this.status = '已重命名记录';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '重命名失败：' + (err.message ?? String(e));
    }
  }

  private moveRecord(isParse: boolean, id: number, sectionId: number): void {
    try {
      if (isParse) {
        this.callBridge('parse_move', JSON.stringify({ row_id: id, section_id: sectionId }));
      } else {
        this.callBridge('history_move', JSON.stringify({ row_id: id, section_id: sectionId }));
      }
      this.moveKey = '';
      this.loadHistory();
      this.status = sectionId < 0 ? '已移出分组' : '已移动到分组';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '移动失败：' + (err.message ?? String(e));
    }
  }

  private recordTime(ts: number): string {
    if (!ts) {
      return '';
    }
    const d = new Date(ts * 1000);
    const mm = (d.getMonth() + 1).toString().padStart(2, '0');
    const dd = d.getDate().toString().padStart(2, '0');
    const hh = d.getHours().toString().padStart(2, '0');
    const mi = d.getMinutes().toString().padStart(2, '0');
    return d.getFullYear() + '-' + mm + '-' + dd + ' ' + hh + ':' + mi;
  }

  private greeting(): string {
    const h = new Date().getHours();
    if (h < 6) {
      return '夜深了，想下载点什么？';
    }
    if (h < 12) {
      return '上午好，想下载点什么？';
    }
    if (h < 18) {
      return '下午好，想下载点什么？';
    }
    return '晚上好，想下载点什么？';
  }

  private pageTitle(): string {
    if (this.page === 'tasks') {
      return '下载任务';
    }
    if (this.page === 'history') {
      return '历史记录';
    }
    if (this.page === 'settings') {
      return '设置';
    }
    if (this.page === 'help') {
      return '新手帮助';
    }
    return '链接解析下载器';
  }

  private readText(name: string): string {
    try {
      const ctx = getContext(this);
      const path = ctx.filesDir + '/' + name;
      if (!fs.accessSync(path)) {
        return '';
      }
      return fs.readTextSync(path);
    } catch (e) {
      return '';
    }
  }

  private writeText(name: string, text: string): void {
    try {
      const ctx = getContext(this);
      const path = ctx.filesDir + '/' + name;
      const f = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      fs.writeSync(f.fd, text);
      fs.closeSync(f.fd);
    } catch (e) {
    }
  }

  private loadSettings(): void {
    const txt = this.readText('settings.json');
    if (txt.length === 0) {
      return;
    }
    try {
      const s = JSON.parse(txt) as SettingsRec;
      if (s.connections !== undefined && Capabilities.settingAvailable('connections') &&
        Capabilities.connectionOptions().indexOf(s.connections) >= 0) {
        this.connections = s.connections;
      }
      if (s.codecPref !== undefined && Capabilities.settingAvailable('codecPref') &&
        Capabilities.codecOptions().indexOf(s.codecPref) >= 0) {
        this.codecPref = s.codecPref;
      }
      if (s.showHdr !== undefined) {
        this.showHdr = s.showHdr;
      }
      if (s.wantSubs !== undefined) {
        this.wantSubs = s.wantSubs;
      }
      if (s.themeMode !== undefined) {
        this.themeMode = normalizeThemeMode(s.themeMode);
      }
      if (s.fontScale !== undefined) {
        this.fontScale = normalizeFontScale(s.fontScale);
      }
      if (s.accentColor !== undefined) {
        this.accentColor = normalizeAccent(s.accentColor);
      }
      if (s.glassEnabled !== undefined) {
        this.glassEnabled = s.glassEnabled;
      }
      if (s.reduceMotion !== undefined) {
        this.reduceMotion = s.reduceMotion;
      }
      if (s.wifiOnly !== undefined) {
        this.wifiOnly = s.wifiOnly;
      }
      if (s.dataSaver !== undefined) {
        this.dataSaver = s.dataSaver;
      }
      if (s.saveDir !== undefined) {
        this.saveDir = s.saveDir;
      }
      if (s.defaultRes !== undefined && this.resOptions.indexOf(s.defaultRes) >= 0) {
        this.defaultRes = s.defaultRes;
      }
      if (s.audioOnly !== undefined) {
        this.audioOnly = s.audioOnly;
      }
      if (s.audioQuality !== undefined && Capabilities.settingAvailable('audioQuality') &&
        Capabilities.audioQualityOptions().indexOf(s.audioQuality) >= 0) {
        this.audioQuality = s.audioQuality;
      }
      if (s.speedLimitKB !== undefined && s.speedLimitKB >= 0) {
        this.speedLimitKB = Math.floor(s.speedLimitKB);
        this.speedLimitLoaded = true;
      }
      if (s.proxy !== undefined) {
        this.proxyUrl = s.proxy;
      }
    } catch (e) {
    }
  }

  private persistSettings(): void {
    const s: SettingsRec = {
      connections: this.connections,
      codecPref: this.codecPref,
      showHdr: this.showHdr,
      wantSubs: this.wantSubs,
      themeMode: this.themeMode,
      saveDir: this.saveDir,
      defaultRes: this.defaultRes,
      audioOnly: this.audioOnly,
      audioQuality: this.audioQuality,
      speedLimitKB: this.speedLimitKB,
      proxy: this.proxyUrl,
      wifiOnly: this.wifiOnly,
      dataSaver: this.dataSaver,
      fontScale: this.fontScale,
      accentColor: this.accentColor,
      glassEnabled: this.glassEnabled,
      reduceMotion: this.reduceMotion
    };
    this.writeText('settings.json', JSON.stringify(s));
  }

  private syncAppearanceStorage(): void {
    AppStorage.setOrCreate('uiThemeMode', this.themeMode);
    AppStorage.setOrCreate('uiAccentColor', this.accentColor);
    AppStorage.setOrCreate('uiGlassEnabled', this.glassEnabled);
    AppStorage.setOrCreate('uiReduceMotion', this.reduceMotion);
  }

  private changeTheme(mode: string): void {
    this.themeMode = normalizeThemeMode(mode);
    this.syncAppearanceStorage();
    try {
      applyThemeMode(getContext(this), this.themeMode);
    } catch (e) {
    }
    this.persistSettings();
  }

  private changeAccent(value: string): void {
    this.accentColor = normalizeAccent(value);
    this.syncAppearanceStorage();
    this.persistSettings();
  }

  private changeGlass(on: boolean): void {
    this.glassEnabled = on;
    this.syncAppearanceStorage();
    this.persistSettings();
  }

  private changeReduceMotion(on: boolean): void {
    this.reduceMotion = on;
    this.syncAppearanceStorage();
    this.persistSettings();
  }

  private changeFontScale(scale: number): void {
    this.fontScale = normalizeFontScale(scale);
    applyFontScale(getContext(this), this.fontScale);
    this.persistSettings();
  }

  private changeWifiOnly(on: boolean): void {
    this.wifiOnly = on;
    this.persistSettings();
    this.refreshNetworkPolicy(true);
  }

  private changeDataSaver(on: boolean): void {
    this.dataSaver = on;
    this.persistSettings();
    this.refreshNetworkPolicy(true);
  }

  private loadTasks(): void {
    const txt = this.readText('tasks.json');
    this.tasks = this.store.load(txt);
    if (this.store.markInterrupted('应用重启时下载进程已结束')) {
      this.persistTasks();
    }
    this.tasks = this.store.list();
  }

  private persistTasks(): void {
    this.writeText('tasks.json', this.store.serialize());
  }

  private callBridge(name: string, argsJson: string): string {
    return this.bridge.callText(name, argsJson);
  }

  private loadHistory(): void {
    if (!this.ready) {
      return;
    }
    try {
      const q = JSON.stringify(this.historySearch);
      const parses = this.callBridge('parse_list',
        '{"search":' + q + ',"kind":"","section":' + this.historySection + ',"limit":100}');
      const dl = this.callBridge('history_list',
        '{"search":' + q + ',"section":' + this.historySection + ',"limit":100}');
      this.parseRecords = JSON.parse(parses) as ParseRec[];
      this.historyRecords = JSON.parse(dl) as HistoryRec[];
      this.sections = JSON.parse(this.callBridge('history_sections', '{}')) as SectionRec[];
      this.counts = JSON.parse(this.callBridge('parse_counts', '{}')) as CountRec;
    } catch (e) {
      const err = e as BusinessError;
      this.status = '读取历史失败: ' + (err.message ?? String(e));
    }
  }

  private searchHistory(): void {
    this.loadHistory();
  }

  private openSection(id: number, kind: string): void {
    this.historySection = id;
    this.historyMode = kind === 'pan' ? 'parses' : 'downloads';
    this.page = 'history';
    this.drawerOpen = false;
    this.loadHistory();
  }

  private openAllHistory(): void {
    this.historySection = -1;
    this.historyMode = 'parses';
    this.page = 'history';
    this.drawerOpen = false;
    this.loadHistory();
  }

  private reparseRecord(rec: ParseRec): void {
    if (this.parsing) {
      this.status = '当前链接仍在解析，请稍候再试';
      this.page = 'home';
      return;
    }
    this.page = 'home';
    this.url = rec.url ?? '';
    this.extract();
  }

  private showHistoryDetail(rec: HistoryRec): void {
    let exists = false;
    try {
      exists = fs.accessSync(rec.filepath ?? '');
    } catch (e) {
      exists = false;
    }
    const msg = '清晰度：' + (rec.quality ?? '未知') +
      '\n平台：' + (rec.platform ?? '未知') +
      '\n大小：' + this.formatSize(rec.size ?? 0) +
      '\n状态：' + (exists ? '文件存在' : '文件已不在沙箱') +
      '\n位置：' + (rec.filepath ?? '');
    if (exists) {
      AlertDialog.show({
        title: rec.title ?? '下载记录',
        message: msg,
        primaryButton: { value: '关闭', action: () => {} },
        secondaryButton: {
          value: '播放',
          action: () => {
            this.playFile(rec.filepath ?? '', rec.title ?? '');
          },
        },
      });
    } else {
      AlertDialog.show({
        title: rec.title ?? '下载记录',
        message: msg,
        confirm: { value: '关闭', action: () => {} },
      });
    }
  }

  private confirmDelete(isParse: boolean, id: number, title: string): void {
    AlertDialog.show({
      title: '删除记录',
      message: '确定删除“' + title + '”？',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        action: () => {
          this.doDelete(isParse, id);
        },
      },
    });
  }

  private doDelete(isParse: boolean, id: number): void {
    try {
      if (isParse) {
        this.callBridge('parse_delete', '{"row_id":' + id + '}');
      } else {
        this.callBridge('history_delete', '{"row_id":' + id + '}');
      }
      this.loadHistory();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '删除失败: ' + (err.message ?? String(e));
    }
  }

  private clearHistory(): void {
    try {
      if (this.historyMode === 'parses') {
        this.callBridge('parse_clear', '{"kind":""}');
      } else {
        this.callBridge('history_clear', '{}');
      }
      this.loadHistory();
    } catch (e) {
      const err = e as BusinessError;
      this.status = '清空失败: ' + (err.message ?? String(e));
    }
  }

  private changeConnections(n: number): void {
    if (!Capabilities.settingAccepts('connections', n)) {
      this.status = '不支持的连接数设置';
      return;
    }
    this.connections = n;
    this.persistSettings();
    if (this.ready) {
      try {
        this.callBridge('set_connections', '{"n":' + n + '}');
        this.status = '已设置每个文件的连接数为 ' + n;
      } catch (e) {
        const err = e as BusinessError;
        this.status = '设置连接数失败: ' + (err.message ?? String(e));
      }
    }
  }

  private changeCodec(v: string): void {
    if (!Capabilities.settingAccepts('codecPref', v)) {
      this.status = '不支持的编码偏好设置';
      return;
    }
    this.codecPref = v;
    this.persistSettings();
    if (this.ready) {
      try {
        this.callBridge('set_codec_pref', '{"pref":' + JSON.stringify(v) + '}');
        this.status = '编码偏好已保存，可重新解析链接后生效';
      } catch (e) {
        const err = e as BusinessError;
        this.status = '设置编码偏好失败: ' + (err.message ?? String(e));
      }
    }
  }

  private changeShowHdr(on: boolean): void {
    if (!Capabilities.settingAccepts('showHdr', on)) {
      return;
    }
    this.showHdr = on;
    this.persistSettings();
    if (this.ready) {
      try {
        this.callBridge('set_show_hdr', '{"on":' + (on ? 'true' : 'false') + '}');
        this.status = 'HDR 显示设置已保存，可重新解析链接后生效';
      } catch (e) {
        const err = e as BusinessError;
        this.status = '设置 HDR 显示失败: ' + (err.message ?? String(e));
      }
    }
  }

  private changeWantSubs(on: boolean): void {
    if (!Capabilities.settingAccepts('wantSubs', on)) {
      return;
    }
    this.wantSubs = on;
    this.service.wantSubs = on;
    this.persistSettings();
  }

  private refreshDefaultSelections(): void {
    if (this.autoQueue) {
      return;
    }
    const picked: number[] = [];
    for (let i = 0; i < this.cards.length; i++) {
      picked.push(this.pickDefaultIndex(this.cards[i]));
    }
    this.selIndices = picked;
  }

  private changeDefaultRes(res: number): void {
    this.defaultRes = res;
    this.persistSettings();
    this.refreshDefaultSelections();
    this.status = res > 0 ? ('默认清晰度已设为 ' + res.toString() + 'P') : '默认清晰度已设为自动（最高可用）';
  }

  private changeAudioOnly(on: boolean): void {
    this.audioOnly = on;
    this.persistSettings();
    this.refreshDefaultSelections();
    this.status = on ? '已开启仅音频下载（解析结果默认选择音频）' : '已关闭仅音频下载';
  }

  private changeAudioQuality(q: string): void {
    if (!Capabilities.settingAvailable('audioQuality') || Capabilities.audioQualityOptions().indexOf(q) < 0) {
      return;
    }
    this.audioQuality = q;
    this.persistSettings();
    this.refreshDefaultSelections();
    this.status = q === 'compact' ? '默认音频质量已设为省流量（较小体积）' : '默认音频质量已设为高音质（优先无损）';
  }

  private async pickSaveDir(): Promise<void> {
    try {
      const uris = await ExportService.pickDirectory(getContext(this));
      if (!uris || uris.length === 0) {
        this.status = '未选择保存目录';
        return;
      }
      const authError = await ExportService.authorizeDirectory(uris[0]);
      if (authError.length > 0) {
        this.status = authError;
        return;
      }
      this.saveDir = uris[0];
      this.service.saveDir = this.saveDir;
      this.persistSettings();
      this.status = '保存目录已设置，新完成的任务会另存到该目录';
    } catch (e) {
      const err = e as BusinessError;
      this.status = '选择保存目录失败: ' + (err.message ?? String(e));
    }
  }

  private resetSaveDir(): void {
    this.saveDir = '';
    this.service.saveDir = '';
    this.persistSettings();
    this.status = '已恢复默认保存目录（应用沙箱）';
  }

  private shareFile(path: string, title: string, kind: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      let type: string = utd.UniformDataType.VIDEO;
      if (kind === 'audio') {
        type = utd.UniformDataType.AUDIO;
      } else if (kind === 'image') {
        type = utd.UniformDataType.IMAGE;
      } else if (kind === 'file') {
        type = utd.UniformDataType.FILE;
      }
      const data: systemShare.SharedData = new systemShare.SharedData({
        utd: type,
        uri: fileUri.getUriFromPath(path),
        title: title.length > 0 ? title : this.baseName(path)
      });
      const controller: systemShare.ShareController = new systemShare.ShareController(data);
      const context = getContext(this) as common.UIAbilityContext;
      controller.show(context, {
        previewMode: systemShare.SharePreviewMode.DEFAULT,
        selectionMode: systemShare.SelectionMode.SINGLE
      }).catch((err: BusinessError) => {
        this.status = '分享失败: ' + (err.message ?? String(err));
      });
    } catch (e) {
      const err = e as BusinessError;
      this.status = '分享失败: ' + (err.message ?? String(e));
    }
  }

  private isEntrySelected(idx: number): boolean {
    return this.collectionSelected.indexOf(idx) >= 0;
  }

  private toggleEntry(idx: number): void {
    const next = this.collectionSelected.slice();
    const at = next.indexOf(idx);
    if (at >= 0) {
      next.splice(at, 1);
    } else {
      next.push(idx);
    }
    this.collectionSelected = next;
  }

  private selectAllEntries(): void {
    const all: number[] = [];
    for (let i = 0; i < this.collectionEntries.length; i++) {
      if ((this.collectionEntries[i].url ?? '').length > 0) {
        all.push(i);
      }
    }
    this.collectionSelected = all;
  }

  private clearSelectedEntries(): void {
    this.collectionSelected = [];
  }

  private enqueueSelectedEntries(): void {
    if (this.collectionSelected.length === 0) {
      this.status = '请先勾选要下载的视频';
      return;
    }
    if (this.parsing) {
      this.status = '当前仍在解析，请稍候再试';
      return;
    }
    const urls: string[] = [];
    const sorted = this.collectionSelected.slice();
    sorted.sort((a: number, b: number) => a - b);
    for (let i = 0; i < sorted.length; i++) {
      const entry = this.collectionEntries[sorted[i]];
      if (entry && (entry.url ?? '').length > 0) {
        urls.push(entry.url ?? '');
      }
    }
    if (urls.length === 0) {
      this.status = '所选条目没有可用链接';
      return;
    }
    this.page = 'home';
    this.collectionSelected = [];
    this.extractMany(urls, true);
  }

  private visibleSections(kind: string): SectionRec[] {
    const arr: SectionRec[] = [];
    for (let i = 0; i < this.sections.length; i++) {
      const s = this.sections[i];
      const sectionName = s.name ?? '';
      const deferred = kind === 'pan' &&
        (sectionName === 'UC网盘' || sectionName === '迅雷云盘' || sectionName === 'Telegram');
      if ((s.kind ?? 'video') === kind && !s.hidden && !deferred) {
        arr.push(s);
      }
    }
    return arr;
  }

  private recentTasks(): DownloadTask[] {
    return this.store.recent(6);
  }

  private metaLine(info: VideoInfo): string {
    return (info.platform ?? '') +
      ((info.uploader ?? '').length > 0 ? ' · ' + info.uploader : '') +
      (info.duration ? ' · ' + this.formatDuration(info.duration) : '') +
      ((info.gallery ?? '').length > 0 ? ' · ' + info.gallery : '') +
      ((info.novel ?? '').length > 0 ? ' · ' + info.novel : '');
  }

  @Builder
  topBar() {
    Row() {
      Text(this.page === 'home' ? '☰' : '‹')
        .fontSize(26)
        .fontColor($r('app.color.ds_text_secondary'))
        .width(44)
        .height(44)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          if (this.page === 'home') {
            this.drawerOpen = true;
          } else {
            this.page = 'home';
          }
        })
      Text(this.pageTitle())
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ds_text_primary'))
        .layoutWeight(1)
        .maxLines(1)
      if (this.page === 'home') {
        Row({ space: 4 }) {
          if (this.anyActive()) {
            Text('●')
              .fontSize(9)
              .fontColor($r('app.color.ds_warning_text'))
          }
          Text('任务')
            .fontSize(13)
            .fontColor($r('app.color.ds_text_secondary'))
            .padding({ left: 10, right: 4, top: 8, bottom: 8 })
            .onClick(() => {
              this.page = 'tasks';
            })
        }
      }
    }
    .width('100%')
    .height(56)
    .padding({ left: 8, right: 12 })
    .backgroundColor($r('app.color.ds_card_bg'))
  }

  @Builder
  drawerItem(label: string, target: string) {
    Text(label)
      .fontSize(15)
      .fontWeight(this.page === target ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.page === target ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_primary'))
      .backgroundColor(this.page === target ? $r('app.color.ds_selected_bg') : $r('app.color.ds_card_bg'))
      .borderRadius(10)
      .padding({ left: 12, right: 12, top: 10, bottom: 10 })
      .width('100%')
      .onClick(() => {
        this.page = target;
        this.drawerOpen = false;
        if (target === 'history') {
          this.loadHistory();
        }
      })
  }

  @Builder
  drawer() {
    Column({ space: 4 }) {
      Row({ space: 8 }) {
        Text('链接解析下载器')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .layoutWeight(1)
        Text('搜索')
          .fontSize(12)
          .fontColor($r('app.color.ds_text_body'))
          .padding(6)
          .onClick(() => {
            this.page = 'history';
            this.drawerOpen = false;
            this.loadHistory();
          })
      }
      .width('100%')
      .padding({ bottom: 10 })

      Scroll() {
        Column({ space: 4 }) {
          this.drawerItem('下载', 'home')
          this.drawerItem('历史记录', 'history')
          this.drawerItem('设置', 'settings')
          this.drawerItem('新手帮助', 'help')

          Divider().margin({ top: 6, bottom: 6 })
          if (this.visibleSections('video').length > 0) {
            Text('视频分区')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ left: 8, top: 4, bottom: 4 })
            ForEach(this.visibleSections('video'), (s: SectionRec) => {
              Row() {
                Text(s.name ?? '未命名分区')
                  .fontSize(14)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .layoutWeight(1)
                  .maxLines(1)
                Text((s.count ?? 0).toString())
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(8)
              .onClick(() => {
                this.openSection(s.id, 'video');
              })
            }, (s: SectionRec) => 'ds' + s.id)
          }
          if (this.visibleSections('pan').length > 0) {
            Text('网盘分区')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ left: 8, top: 4, bottom: 4 })
            ForEach(this.visibleSections('pan'), (s: SectionRec) => {
              Row() {
                Text(s.name ?? '未命名分区')
                  .fontSize(14)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .layoutWeight(1)
                  .maxLines(1)
                Text((s.count ?? 0).toString())
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .borderRadius(8)
              .onClick(() => {
                this.openSection(s.id, 'pan');
              })
            }, (s: SectionRec) => 'dp' + s.id)
          }
          Divider().margin({ top: 6, bottom: 6 })
          Text('最近下载')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
            .padding({ left: 8, bottom: 4 })
          if (this.tasks.length === 0) {
            Text('下载好的视频会出现在这里')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ left: 12, top: 6, bottom: 6 })
          }
          ForEach(this.recentTasks(), (t: DownloadTask) => {
            Text(t.title)
              .fontSize(13)
              .fontColor($r('app.color.ds_text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .onClick(() => {
                this.lastTitle = t.title;
                this.files = t.path.length > 0 ? [t.path] : [];
                this.page = 'home';
                this.drawerOpen = false;
                this.status = '最近下载：' + t.title;
              })
          }, (t: DownloadTask) => t.id)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Off)

      Button('解析新链接')
        .width('100%')
        .height(44)
        .backgroundColor($r('app.color.ds_button'))
        .enabled(!this.parsing)
        .onClick(() => {
          this.newSession();
        })
    }
    .width('84%')
    .height('100%')
    .backgroundColor($r('app.color.ds_card_bg'))
    .padding({ left: 14, right: 14, top: 24, bottom: 14 })
  }

  @Builder
  videoCard(info: VideoInfo, cardIndex: number) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        if ((info.thumbnail ?? '').length > 0) {
          Image(info.thumbnail)
            .width(112)
            .height(64)
            .objectFit(ImageFit.Cover)
            .borderRadius(8)
            .backgroundColor($r('app.color.ds_chip_bg'))
        }
        Column({ space: 5 }) {
          Text(info.title ?? '未命名')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.metaLine(info))
            .fontSize(12)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .maxLines(2)
        }
        .layoutWeight(1)
      }
      .width('100%')

      if ((info.notice ?? '').length > 0) {
        Text(info.notice ?? '')
          .fontSize(11)
          .fontColor($r('app.color.ds_warning_text'))
          .width('100%')
      }
      if ((info.subs ?? []).length > 0) {
        Text('字幕：' + (info.subs ?? []).join('、'))
          .fontSize(11)
          .fontColor($r('app.color.ds_primary_text'))
          .width('100%')
      }
      Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        if (ContentService.commentsSupported(info.url ?? '')) {
          Button((info.comment_count ?? 0) > 0 ? '评论 ' + (info.comment_count ?? 0).toString() : '评论')
            .height(36)
            .fontSize(11)
            .margin({ right: 6, bottom: 6 })
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.openComments(info);
            })
        }
        if (info.danmaku === true) {
          Button(this.danmakuBusy ? '弹幕获取中…' : '保存弹幕')
            .height(36)
            .fontSize(11)
            .margin({ right: 6, bottom: 6 })
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .enabled(!this.danmakuBusy)
            .onClick(() => {
              this.fetchDanmaku(info, cardIndex);
            })
        }
        if (this.looksWeixin(info)) {
          Button(this.siteAccount('tencent.com') !== null ? '元宝已登录' : '元宝登录')
            .height(36)
            .fontSize(11)
            .margin({ right: 6, bottom: 6 })
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.openSiteLogin('tencent.com');
            })
        }
      }
      .width('100%')
      if (info.collection || (info.thumbnail ?? '').length > 0 || (info.vd_gallery?.length ?? 0) > 0) {
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          if ((info.thumbnail ?? '').length > 0) {
            Button('保存封面')
              .height(36)
              .fontSize(12)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.saveCover(info);
              })
          }
          if (info.collection) {
            Button('选集：' + this.collectionSummary(info))
              .height(36)
              .fontSize(12)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.openCollection(info);
              })
          }
          if ((info.vd_gallery?.length ?? 0) > 0) {
            Button(this.galleryPickLabel(cardIndex))
              .height(36)
              .fontSize(12)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.openGallery(cardIndex);
              })
          }
        }
        .width('100%')
      }
      Row({ space: 8 }) {
        Select(this.optionSelects(info))
          .selected(Math.max(0, this.selIndices[cardIndex] ?? 0))
          .value(this.selectedLabel(info, cardIndex))
          .font({ size: 13 })
          .layoutWeight(1)
          .onSelect((index: number) => {
            this.selectOption(cardIndex, index);
          })
        Button('下载')
          .height(40)
          .fontSize(14)
          .backgroundColor($r('app.color.ds_button'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.startDownload(info, this.selIndices[cardIndex] ?? 0, cardIndex);
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.ds_card_bg'))
  }

  @Builder
  homeContent() {
    if (this.cards.length === 0) {
      Column({ space: 8 }) {
        Text(this.greeting())
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
          .padding({ top: 24 })
        Text('粘贴视频、网盘或分享链接，解析后选择清晰度下载。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
      }
      .width('100%')
      .padding({ bottom: 6 })
    }

    Column({ space: 6 }) {
      Text(this.status)
        .fontSize(13)
        .fontColor($r('app.color.ds_text_secondary'))
        .width('100%')
      if (this.progressText.length > 0 && this.busy) {
        Text(this.progressText)
          .fontSize(11)
          .fontColor($r('app.color.ds_text_tertiary'))
          .width('100%')
      }
      if (this.busy) {
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .color($r('app.color.ds_primary'))
      }
      if (this.note.length > 0) {
        Text('说明：' + this.note)
          .fontSize(11)
          .fontColor($r('app.color.ds_warning_text'))
          .width('100%')
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor($r('app.color.ds_card_bg'))


    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text('批量下载')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .layoutWeight(1)
        Text(this.batchOpen ? '收起' : '多链接输入')
          .fontSize(12)
          .fontColor($r('app.color.ds_primary_text'))
          .padding({ top: 6, bottom: 6, left: 8, right: 8 })
          .onClick(() => {
            this.batchOpen = !this.batchOpen;
          })
      }
      .width('100%')
      if (this.batchOpen) {
        TextArea({ placeholder: '每行粘贴一个视频链接，可一次解析多条并逐条加入下载队列…', text: this.batchUrls })
          .caretColor($r('app.color.ds_primary'))
          .height(110)
          .fontSize(12)
          .borderRadius(10)
          .backgroundColor($r('app.color.ds_page_bg'))
          .border({ width: 1, color: $r('app.color.ds_divider') })
          .enabled(!this.parsing)
          .onChange((value: string) => {
            this.batchUrls = value;
          })
        Button(this.parsing ? '正在批量解析…' : '解析全部链接')
          .height(38)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_button'))
          .fontColor($r('app.color.ds_on_primary'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.startBatchParse();
          })
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor($r('app.color.ds_card_bg'))

    if (this.playlistData) {
      Row({ space: 10 }) {
        Column({ space: 3 }) {
          Text('播放列表：' + (this.playlistData.title ?? this.playlistData.kind ?? '未命名'))
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
            .maxLines(2)
          Text((this.playlistData.platform ?? '') +
            ((this.playlistData.uploader ?? '').length > 0 ? ' · ' + (this.playlistData.uploader ?? '') : '') +
            ' · ' + ((this.playlistData.entries ?? []).length) + ' 个')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
        }
        .layoutWeight(1)
        Button('选择视频')
          .height(36)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_button'))
          .fontColor($r('app.color.ds_on_primary'))
          .onClick(() => {
            const p = this.playlistData;
            if (p) {
              this.openPlaylist(p);
            }
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_selected_bg'))
    }

    if (this.cards.length > 0) {
      Text('解析结果')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ds_text_primary'))
        .width('100%')
      ForEach(this.cards, (info: VideoInfo, cardIndex: number) => {
        this.videoCard(info, cardIndex)
      }, (info: VideoInfo, cardIndex: number) => (info.key ?? 'card') + cardIndex)
    }

    if (this.files.length > 0) {
      Column({ space: 6 }) {
        Text((this.lastTitle.length > 0 ? this.lastTitle : '下载结果'))
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('保存位置：')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
        ForEach(this.files, (path: string) => {
          Text(path)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_tertiary'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }, (path: string, i: number) => path + i)
        if (this.subtitleFiles.length > 0) {
          Text('字幕文件：')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
          ForEach(this.subtitleFiles, (sub: SubFile, subIndex: number) => {
            Row({ space: 6 }) {
              Text((sub.name ?? '字幕') + ' · ' + (sub.path ?? ''))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_tertiary'))
                .layoutWeight(1)
                .copyOption(CopyOptions.LocalDevice)
              Button('导出字幕')
                .height(30)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.saveAs(sub.path ?? '',
                    this.lastTitle + ' ' + (sub.name ?? ('字幕 ' + (subIndex + 1).toString())));
                })
            }
            .width('100%')
          }, (sub: SubFile, subIndex: number) => (sub.path ?? '') + subIndex)
        }
        Row({ space: 8 }) {
          Button('播放')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_button'))
            .fontColor($r('app.color.ds_on_primary'))
            .onClick(() => {
              this.playFile(this.files[0], this.lastTitle);
            })
          Button('导出 / 另存为')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.saveAs(this.files[0], this.lastTitle);
            })
        }
        if (this.exportMsg.length > 0) {
          Text(this.exportMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_secondary'))
            .width('100%')
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }

    if (this.page === 'home') {
      Text('功能迭代版：已接入解析下载、无损音视频合流、任务记录、历史记录、分享接收，以及网盘、磁力、种子解析与下载任务管理。Telegram 等能力按原版命令逐步开放。')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
        .padding({ top: 4, bottom: 8 })
    }
  }

  @Builder
  composer() {
    Column({ space: 8 }) {
      TextInput({ placeholder: '粘贴视频、网盘或 Telegram 链接…', text: this.url })
      .caretColor($r('app.color.ds_primary'))
        .height(48)
        .borderRadius(14)
        .backgroundColor($r('app.color.ds_page_bg'))
        .border({ width: 1, color: $r('app.color.ds_divider') })
        .enabled(!this.parsing)
        .onChange((value: string) => {
          this.url = value;
        })
      Row({ space: 6 }) {
        // 鸿蒙系统剪贴板需通过安全控件 PasteButton 获得一次性读取授权；
        // 普通 Button 调用 getDataSync() 在 API 26 上会读不到内容。
        PasteButton({ icon: PasteIconStyle.LINES, text: PasteDescription.PASTE, buttonType: ButtonType.Capsule })
          .height(36)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_chip_bg'))
          .fontColor($r('app.color.ds_text_secondary'))
          .onClick((event: ClickEvent, result: PasteButtonOnClickResult) => {
            if (result === PasteButtonOnClickResult.SUCCESS) {
              this.pasteAndParse();
            } else {
              this.status = '剪贴板授权失败，请重试或长按输入框粘贴';
            }
          })
        Button(this.batchOpen ? '收起' : '批量')
          .height(36)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_chip_bg'))
          .fontColor($r('app.color.ds_text_secondary'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.batchOpen = !this.batchOpen;
          })
        if (Capabilities.settingAvailable('wantSubs')) {
          Toggle({ type: ToggleType.Switch, isOn: this.wantSubs })
          .selectedColor($r('app.color.ds_primary'))
          .switchPointColor($r('app.color.ds_on_primary'))
            .width(40)
            .height(24)
            .onChange((isOn: boolean) => {
              this.changeWantSubs(isOn);
            })
          Text('字幕')
            .fontSize(12)
            .fontColor($r('app.color.ds_text_body'))
        }
        Blank()
        if (this.busy) {
          if (Capabilities.taskActionAllowed('python', 'pause')) {
            Button('暂停')
              .height(36)
              .fontSize(12)
              .padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.pauseTask();
              })
          }
          if (Capabilities.taskActionAllowed('python', 'cancel')) {
            Button('取消')
              .height(36)
              .fontSize(12)
              .padding({ left: 10, right: 10 })
              .backgroundColor($r('app.color.ds_error_form'))
              .onClick(() => {
                this.cancelTask();
              })
          }
        }
        Button(this.parsing ? '解析中…' : '解析')
          .height(40)
          .fontSize(14)
          .padding({ left: 16, right: 16 })
          .backgroundColor($r('app.color.ds_button'))
          .enabled(!this.parsing)
          .onClick(() => {
            this.extract();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 12 })
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: { top: 1 }, color: $r('app.color.ds_divider_soft') })
  }

  @Builder
  historyPage() {
    Row({ space: 8 }) {
      TextInput({ placeholder: '搜索标题或平台', text: this.historySearch })
      .caretColor($r('app.color.ds_primary'))
        .height(42)
        .borderRadius(10)
        .backgroundColor($r('app.color.ds_card_bg'))
        .layoutWeight(1)
        .onChange((value: string) => {
          this.historySearch = value;
        })
        .onSubmit(() => {
          this.searchHistory();
        })
      Button('搜索')
        .height(42)
        .fontSize(13)
        .backgroundColor($r('app.color.ds_button'))
        .onClick(() => {
          this.searchHistory();
        })
    }
    .width('100%')

    Row({ space: 8 }) {
      Text('解析记录 ' + this.counts.all)
        .fontSize(13)
        .fontColor(this.historyMode === 'parses' ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))
        .fontWeight(this.historyMode === 'parses' ? FontWeight.Medium : FontWeight.Normal)
        .padding({ top: 8, bottom: 8, left: 4, right: 8 })
        .onClick(() => {
          this.historyMode = 'parses';
          this.loadHistory();
        })
      Text('已下载 ' + this.counts.downloads)
        .fontSize(13)
        .fontColor(this.historyMode === 'downloads' ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))
        .fontWeight(this.historyMode === 'downloads' ? FontWeight.Medium : FontWeight.Normal)
        .padding({ top: 8, bottom: 8, left: 8, right: 8 })
        .onClick(() => {
          this.historyMode = 'downloads';
          this.loadHistory();
        })
      Blank()
      if (this.historySection >= 0) {
        Text('全部')
          .fontSize(12)
          .fontColor($r('app.color.ds_primary_text'))
          .padding(8)
          .onClick(() => {
            this.historySection = -1;
            this.loadHistory();
          })
      }
      Text('清空')
        .fontSize(12)
        .fontColor($r('app.color.ds_error_text'))
        .padding(8)
        .onClick(() => {
          AlertDialog.show({
            title: '清空记录',
            message: this.historyMode === 'parses' ? '确定清空所有解析记录？' : '确定清空所有已下载记录？文件本身不会被删除。',
            primaryButton: { value: '取消', action: () => {} },
            secondaryButton: {
              value: '清空',
              action: () => {
                this.clearHistory();
              },
            },
          });
        })
    }
    .width('100%')

    if (this.historyMode === 'parses') {
      if (this.parseRecords.length === 0) {
        Text('还没有解析记录')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
          .padding({ top: 30 })
          .textAlign(TextAlign.Center)
      }
      ForEach(this.parseRecords, (rec: ParseRec) => {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(rec.title ?? '未命名')
              .fontSize(14)
              .fontColor($r('app.color.ds_text_primary'))
              .fontWeight(FontWeight.Medium)
              .layoutWeight(1)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('删除')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .onClick(() => {
                this.confirmDelete(true, rec.id, rec.title ?? '未命名');
              })
          }
          Text((rec.kind === 'pan' ? '网盘分享' : '视频') +
            ((rec.platform ?? '').length > 0 ? ' · ' + rec.platform : '') +
            ((rec.ts ?? 0) > 0 ? ' · ' + this.recordTime(rec.ts ?? 0) : ''))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
          Row({ space: 10 }) {
            Text('重命名')
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.renameKey = 'p' + rec.id;
                this.renameText = rec.title ?? '';
                this.moveKey = '';
              })
            Text('移动到分组')
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.moveKey = 'p' + rec.id;
                this.renameKey = '';
              })
          }
          .width('100%')
          if (this.renameKey === 'p' + rec.id) {
            Row({ space: 6 }) {
              TextInput({ text: this.renameText, placeholder: '新标题' })
                .height(34)
                .fontSize(12)
                .backgroundColor($r('app.color.ds_input_bg'))
                .fontColor($r('app.color.ds_text_primary'))
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.renameText = value;
                })
              Button('保存')
                .height(32)
                .fontSize(11)
                .onClick(() => {
                  this.renameRecord(true, rec.id ?? 0);
                })
              Button('取消')
                .height(32)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_chip_bg'))
                .fontColor($r('app.color.ds_text_secondary'))
                .onClick(() => {
                  this.renameKey = '';
                })
            }
            .width('100%')
          }
          if (this.moveKey === 'p' + rec.id) {
            Flex({ wrap: FlexWrap.Wrap }) {
              if (this.sections.length === 0) {
                Text('还没有分组，请先在历史页新建分组')
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
              }
              ForEach(this.sections, (sec: SectionRec) => {
                Text(sec.name ?? ('分组 ' + (sec.id ?? 0).toString()))
                  .fontSize(11)
                  .fontColor($r('app.color.ds_primary_text'))
                  .backgroundColor($r('app.color.ds_selected_bg'))
                  .borderRadius(6)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .margin({ right: 6, bottom: 4 })
                  .onClick(() => {
                    this.moveRecord(true, rec.id ?? 0, sec.id ?? -1);
                  })
              }, (sec: SectionRec) => 'ps-' + (sec.id ?? 0))
              Text('移出分组')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_secondary'))
                .backgroundColor($r('app.color.ds_chip_bg'))
                .borderRadius(6)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .onClick(() => {
                  this.moveRecord(true, rec.id ?? 0, -1);
                })
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
        .onClick(() => {
          this.reparseRecord(rec);
        })
      }, (rec: ParseRec) => 'pr' + rec.id)
    } else {
      if (this.historyRecords.length === 0) {
        Text('还没有下载完成的视频')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
          .padding({ top: 30 })
          .textAlign(TextAlign.Center)
      }
      ForEach(this.historyRecords, (rec: HistoryRec) => {
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            Text(rec.title ?? '未命名')
              .fontSize(14)
              .fontColor($r('app.color.ds_text_primary'))
              .fontWeight(FontWeight.Medium)
              .layoutWeight(1)
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('删除')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .onClick(() => {
                this.confirmDelete(false, rec.id, rec.title ?? '未命名');
              })
          }
          Text(((rec.platform ?? '').length > 0 ? rec.platform + ' · ' : '') +
            ((rec.quality ?? '').length > 0 ? rec.quality + ' · ' : '') +
            this.formatSize(rec.size ?? 0) +
            ((rec.ts ?? 0) > 0 ? ' · ' + this.recordTime(rec.ts ?? 0) : ''))
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
          Row({ space: 10 }) {
            Text('重命名')
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.renameKey = 'h' + rec.id;
                this.renameText = rec.title ?? '';
                this.moveKey = '';
              })
            Text('移动到分组')
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.moveKey = 'h' + rec.id;
                this.renameKey = '';
              })
          }
          .width('100%')
          if (this.renameKey === 'h' + rec.id) {
            Row({ space: 6 }) {
              TextInput({ text: this.renameText, placeholder: '新标题' })
                .height(34)
                .fontSize(12)
                .backgroundColor($r('app.color.ds_input_bg'))
                .fontColor($r('app.color.ds_text_primary'))
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.renameText = value;
                })
              Button('保存')
                .height(32)
                .fontSize(11)
                .onClick(() => {
                  this.renameRecord(false, rec.id ?? 0);
                })
              Button('取消')
                .height(32)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_chip_bg'))
                .fontColor($r('app.color.ds_text_secondary'))
                .onClick(() => {
                  this.renameKey = '';
                })
            }
            .width('100%')
          }
          if (this.moveKey === 'h' + rec.id) {
            Flex({ wrap: FlexWrap.Wrap }) {
              if (this.sections.length === 0) {
                Text('还没有分组，请先在历史页新建分组')
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
              }
              ForEach(this.sections, (sec: SectionRec) => {
                Text(sec.name ?? ('分组 ' + (sec.id ?? 0).toString()))
                  .fontSize(11)
                  .fontColor($r('app.color.ds_primary_text'))
                  .backgroundColor($r('app.color.ds_selected_bg'))
                  .borderRadius(6)
                  .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                  .margin({ right: 6, bottom: 4 })
                  .onClick(() => {
                    this.moveRecord(false, rec.id ?? 0, sec.id ?? -1);
                  })
              }, (sec: SectionRec) => 'hs-' + (sec.id ?? 0))
              Text('移出分组')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_secondary'))
                .backgroundColor($r('app.color.ds_chip_bg'))
                .borderRadius(6)
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .onClick(() => {
                  this.moveRecord(false, rec.id ?? 0, -1);
                })
            }
            .width('100%')
          }
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
        .onClick(() => {
          this.showHistoryDetail(rec);
        })
      }, (rec: HistoryRec) => 'hr' + rec.id)
    }
  }

  @Builder
  panTaskCard(t: PanTaskView) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Text(t.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .layoutWeight(1)
          .maxLines(2)
        Text('网盘')
          .fontSize(10)
          .fontColor($r('app.color.ds_primary_text'))
          .backgroundColor($r('app.color.ds_selected_bg'))
          .borderRadius(6)
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
        Text(this.panTaskActionText(t))
          .fontSize(11)
          .fontColor(t.status === 'failed' ? $r('app.color.ds_error_text') :
            (t.status === 'completed' ? $r('app.color.ds_success') : $r('app.color.ds_primary_text')))
      }
      .width('100%')
      if (t.status !== 'completed') {
        Progress({ value: this.panPercent(t), total: 100, type: ProgressType.Linear })
          .width('100%')
          .color($r('app.color.ds_primary'))
        Text(this.panTaskProgressText(t))
          .fontSize(11)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
      }
      if (t.phase.length > 0 && t.status === 'running') {
        Text(t.phase)
          .fontSize(11)
          .fontColor($r('app.color.ds_text_tertiary'))
          .width('100%')
      }
      if (t.error.length > 0) {
        Text(t.needLogin ? ('需要登录/授权：' + t.error) : ('错误：' + t.error))
          .fontSize(11)
          .fontColor($r('app.color.ds_error_text'))
          .width('100%')
      }
      if (t.verified.length > 0) {
        Text('完整性校验通过：' + t.verified)
          .fontSize(11)
          .fontColor($r('app.color.ds_success_text'))
          .width('100%')
      }
      if ((t.notice ?? '').length > 0) {
        Text(t.notice ?? '')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_tertiary'))
          .width('100%')
      }
      if ((t.files ?? 0) > 1) {
        Text('批量任务：' + (t.files ?? 0).toString() + ' 个文件')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
      }
      Text(t.saveDir)
        .fontSize(10)
        .fontColor($r('app.color.ds_text_tertiary'))
        .width('100%')
        .copyOption(CopyOptions.LocalDevice)
      if (this.panExportPaths(t).length > 0) {
        Text('已自动导出：' + this.panExportPaths(t))
          .fontSize(10)
          .fontColor($r('app.color.ds_success_text'))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
      }
      if (this.panExportError(t).length > 0) {
        Text('自动导出失败（沙盒原文件仍在，可用下方“导出”重新另存）：' + this.panExportError(t))
          .fontSize(10)
          .fontColor($r('app.color.ds_error_text'))
          .width('100%')
      }
      if (t.provider === 'torrent') {
        Row({ space: 8 }) {
          Button('Tracker' + ((t.trackers ?? []).length > 0 ? (' (' + (t.trackers ?? []).length.toString() + ')') : ''))
            .height(30)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              if (this.trackerTaskId === t.id) {
                this.trackerTaskId = '';
              } else {
                this.trackerTaskId = t.id;
                this.trackerDraft = (t.trackers ?? []).join('\n');
                this.trackerNotice = '';
              }
            })
          Text(t.status === 'running' ? '运行中：保存后立即生效' : '未运行：保存后下次启动生效')
            .fontSize(10)
            .fontColor($r('app.color.ds_text_tertiary'))
            .layoutWeight(1)
        }
        .width('100%')
        if (this.trackerTaskId === t.id) {
          Column({ space: 6 }) {
            Text('手动 Tracker（每行一个，支持 udp:// http:// https://，自动去重去空白，最多 100 个）')
              .fontSize(10)
              .fontColor($r('app.color.ds_text_tertiary'))
              .width('100%')
            TextArea({ text: this.trackerDraft, placeholder: 'udp://tracker.example.org:1337/announce' })
              .height(96)
              .fontSize(11)
              .fontColor($r('app.color.ds_text_primary'))
              .backgroundColor($r('app.color.ds_input_bg'))
              .width('100%')
              .onChange((value: string) => {
                this.trackerDraft = value;
              })
            Row({ space: 8 }) {
              Button('保存并应用')
                .height(30)
                .fontSize(11)
                .enabled(!this.trackerBusy)
                .onClick(() => {
                  this.saveTaskTrackers(t);
                })
              Button('清空草稿')
                .height(30)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.trackerDraft = '';
                })
            }
            .width('100%')
            if ((t.trackers ?? []).length > 0) {
              Text('当前自定义 Tracker（' + (t.trackers ?? []).length.toString() + ' 个）')
                .fontSize(10)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
              ForEach(t.trackers ?? [], (tr: string) => {
                Row({ space: 6 }) {
                  Text(tr)
                    .fontSize(10)
                    .fontColor($r('app.color.ds_text_body'))
                    .layoutWeight(1)
                    .maxLines(2)
                    .copyOption(CopyOptions.LocalDevice)
                  Button('删除')
                    .height(26)
                    .fontSize(10)
                    .backgroundColor($r('app.color.ds_error_bg_soft'))
                    .fontColor($r('app.color.ds_error_text'))
                    .enabled(!this.trackerBusy)
                    .onClick(() => {
                      this.removeTaskTracker(t, tr);
                    })
                }
                .width('100%')
              }, (tr: string) => tr)
            } else {
              Text('当前未设置自定义 Tracker，使用公开列表（私有种子只使用种子自身 Tracker）。')
                .fontSize(10)
                .fontColor($r('app.color.ds_text_tertiary'))
                .width('100%')
            }
            if (this.trackerNotice.length > 0) {
              Text(this.trackerNotice)
                .fontSize(10)
                .fontColor($r('app.color.ds_primary_text'))
                .width('100%')
            }
          }
          .width('100%')
          .padding({ top: 6, bottom: 6 })
        }
      }
      Row({ space: 8 }) {
        if (t.status === 'running' || t.status === 'queued') {
          if (Capabilities.taskActionAllowed('go', 'pause')) {
            Button('暂停')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .enabled(this.panBusyTaskId !== t.id)
              .onClick(() => {
                this.panPauseTask(t);
              })
          }
          if (Capabilities.taskActionAllowed('go', 'cancel')) {
            Button('取消并清理')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_error_form'))
              .fontColor($r('app.color.ds_error_text'))
              .enabled(this.panBusyTaskId !== t.id)
              .onClick(() => {
                this.panRequestRemove(t);
              })
          }
        } else if (t.status === 'paused') {
          if (Capabilities.taskActionAllowed('go', 'resume')) {
            Button('继续')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .enabled(this.panBusyTaskId !== t.id)
              .onClick(() => {
                this.panResumeTask(t);
              })
          }
          if (Capabilities.taskActionAllowed('go', 'cancel')) {
            Button('删除并清理')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_error_form'))
              .fontColor($r('app.color.ds_error_text'))
              .enabled(this.panBusyTaskId !== t.id)
              .onClick(() => {
                this.panRequestRemove(t);
              })
          }
        } else if (t.status === 'failed') {
          if (Capabilities.taskActionAllowed('go', 'retry')) {
            Button('重试')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .enabled(this.panBusyTaskId !== t.id)
              .onClick(() => {
                this.panResumeTask(t);
              })
          }
          if (t.needLogin) {
            Button('去登录')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.page = 'settings';
              })
          }
          Button('删除并清理')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_error_form'))
            .fontColor($r('app.color.ds_error_text'))
            .enabled(this.panBusyTaskId !== t.id)
            .onClick(() => {
              this.panRequestRemove(t);
            })
        } else if (t.status === 'completed') {
          Button('移除记录')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .enabled(this.panBusyTaskId !== t.id)
            .onClick(() => {
              this.panRequestRemove(t);
            })
          Button('删除文件…')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_error_bg_soft'))
            .fontColor($r('app.color.ds_error_text'))
            .enabled(this.panBusyTaskId !== t.id)
            .onClick(() => {
              this.panRequestDelete(t);
            });
        }
      }
      if (t.status === 'completed' && this.panTaskFiles(t).length > 0) {
        ForEach(this.panTaskFiles(t), (file: string) => {
          Row({ space: 6 }) {
            Text(this.baseName(file))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .layoutWeight(1)
              .maxLines(2)
            Button('打开')
              .height(28)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.playFile(file, this.baseName(file));
              })
            Button('分享')
              .height(28)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.shareFile(file, this.baseName(file), this.panShareKind(file));
              })
            Button('导出')
              .height(28)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.saveAs(file, this.baseName(file));
              })
          }
          .width('100%')
        }, (file: string, idx: number) => file + idx)
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(12)
    .backgroundColor($r('app.color.ds_card_bg'))
  }

  @Builder
  panPage() {
    Column({ space: 12 }) {
      if (this.panError.length > 0) {
        Row({ space: 8 }) {
          Text(this.panError)
            .fontSize(12)
            .fontColor($r('app.color.ds_error_text'))
            .layoutWeight(1)
          Button('重试')
            .height(30)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.panEnsureStarted();
            })
        }
        .width('100%')
        .padding(10)
        .borderRadius(10)
        .backgroundColor($r('app.color.ds_card_bg'))
      }
      if (this.panNotice.length > 0 && this.panError.length === 0) {
        Text(this.panNotice)
          .fontSize(12)
          .fontColor($r('app.color.ds_primary_text'))
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor($r('app.color.ds_card_bg'))
      }

      Column({ space: 8 }) {
        Text('分享链接')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        TextInput({ text: this.panLinkInput, placeholder: this.panSharePlaceholder() })
          .height(46)
          .fontSize(13)
          .backgroundColor($r('app.color.ds_input_bg'))
          .fontColor($r('app.color.ds_text_primary'))
          .placeholderColor($r('app.color.ds_text_muted'))
          .onChange((value: string) => {
            this.panLinkInput = value;
          })
        Row({ space: 8 }) {
          Button(this.panLoading ? '正在读取…' : '识别并打开')
            .height(38)
            .fontSize(12)
            .layoutWeight(1)
            .backgroundColor($r('app.color.ds_button'))
            .fontColor($r('app.color.ds_on_primary'))
            .enabled(!this.panLoading)
            .onClick(() => {
              this.panDetectFromInput();
            })
          Button('清空')
            .height(38)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.panLinkInput = '';
              this.panDetected = [];
              this.panNotice = '';
              this.panError = '';
            })
        }
        .width('100%')
        Button('选择本地 .torrent 种子')
          .height(38)
          .fontSize(12)
          .width('100%')
          .backgroundColor($r('app.color.ds_chip_bg'))
          .fontColor($r('app.color.ds_text_secondary'))
          .enabled(!this.panLoading && !this.panAdding)
          .onClick(() => {
            this.pickTorrentFile();
          })
        if (this.panDetected.length > 1) {
          ForEach(this.panDetected, (link: PanShareLink) => {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(link.providerName + ' · ' + link.id)
                  .fontSize(12)
                  .fontColor($r('app.color.ds_text_primary'))
                  .width('100%')
                  .maxLines(1)
                Text(link.url)
                  .fontSize(10)
                  .fontColor($r('app.color.ds_text_muted'))
                  .width('100%')
                  .maxLines(1)
              }
              .layoutWeight(1)
              Button('打开')
                .height(30)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.panChooseLink(link);
                })
            }
            .width('100%')
            .padding(8)
            .borderRadius(8)
            .backgroundColor($r('app.color.ds_page_bg'))
          }, (link: PanShareLink, idx: number) => link.provider + link.id + idx)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      if (this.panNeedPassword) {
        Column({ space: 8 }) {
          Text((this.panProviderName.length > 0 ? this.panProviderName + ' · ' : '') + '需要' + this.panPasswordLabel)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
          Row({ space: 8 }) {
            TextInput({ text: this.panPwd, placeholder: '输入' + this.panPasswordLabel })
              .height(42)
              .fontSize(13)
              .layoutWeight(1)
              .backgroundColor($r('app.color.ds_input_bg'))
              .fontColor($r('app.color.ds_text_primary'))
              .onChange((value: string) => {
                this.panPwd = value;
              })
            Button('打开分享')
              .height(42)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .enabled(!this.panLoading)
              .onClick(() => {
                this.panSubmitPassword();
              })
          }
          .width('100%')
          if (this.panWrongPassword) {
            Text('提取码/解密密钥错误，请重试')
              .fontSize(11)
              .fontColor($r('app.color.ds_error_text'))
              .width('100%')
          }
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

      if (this.panSessionId.length > 0) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(this.panShareTitle.length > 0 ? this.panShareTitle : '分享文件')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
                .width('100%')
                .maxLines(2)
              Text(this.panProviderName + ' · ' + this.panCurrentPath())
                .fontSize(11)
                .fontColor($r('app.color.ds_text_secondary'))
                .width('100%')
                .maxLines(2)
            }
            .layoutWeight(1)
            Button('刷新')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.panRefreshDir();
              })
          }
          .width('100%')
          if (this.panDownloadNote.length > 0) {
            Text(this.panDownloadNote)
              .fontSize(11)
              .fontColor($r('app.color.ds_warning_text'))
              .width('100%')
          }
          Row({ space: 8 }) {
            Button('返回上级')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.panGoParent();
              })
            Button(this.panRows.length > 0 && this.panSelectedIds.length === this.panRows.length ? '取消全选' : '全选')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.panSelectAll();
              })
            Button('重新打开')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.panReopenCurrent();
              })
          }
          .width('100%')
          if (this.panLoading) {
            Text('正在读取目录列表…')
              .fontSize(12)
              .fontColor($r('app.color.ds_primary_text'))
              .width('100%')
          }
          if (!this.panLoading && this.panRows.length === 0) {
            Text('当前目录为空')
              .fontSize(12)
              .fontColor($r('app.color.ds_text_muted'))
              .width('100%')
              .padding({ top: 12, bottom: 12 })
          }
          if (this.panRows.length > 0) {
            Text(this.panRowsSummary())
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
              .width('100%')
          }
          ForEach(this.panRows, (row: PanRow) => {
            Row({ space: 8 }) {
              Checkbox()
                .select(this.isPanEntrySelected(row.entry.id))
                .selectedColor($r('app.color.ds_primary'))
                .width(22)
                .height(22)
                .onChange((value: boolean) => {
                  if (value !== this.isPanEntrySelected(row.entry.id)) {
                    this.togglePanEntry(row.entry.id);
                  }
                })
              AppIcon({ name: row.entry.isDir ? 'folder' : 'files', glyphSize: 18 })
              Column({ space: 2 }) {
                Text((row.entry.isDir ? (this.isPanExpanded(row.entry.id) ? '▾ ' : '▸ ') : '') +
                  row.entry.name)
                  .fontSize(13)
                  .fontColor($r('app.color.ds_text_primary'))
                  .width('100%')
                  .maxLines(2)
                Text(row.entry.isDir ? ('文件夹 · 点击展开/收起') : this.formatSize(row.entry.size))
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_muted'))
                  .width('100%')
              }
              .padding({ left: row.depth * 14 })
              .layoutWeight(1)
              .onClick(() => {
                if (row.entry.isDir) {
                  this.panToggleExpand(row.entry);
                } else {
                  this.togglePanEntry(row.entry.id);
                }
              })
              if (row.entry.isDir) {
                Button('进入')
                  .height(30)
                  .fontSize(11)
                  .backgroundColor($r('app.color.ds_selected_bg'))
                  .fontColor($r('app.color.ds_primary_text'))
                  .onClick(() => {
                    this.panEnterEntry(row.entry);
                  })
              }
            }
            .width('100%')
            .padding({ top: 10, bottom: 10, left: 2, right: 2 })
          }, (row: PanRow) => this.panSessionId + row.entry.id + row.depth + (this.isPanExpanded(row.entry.id) ? '1' : '0') + (this.isPanEntrySelected(row.entry.id) ? '1' : '0'))
          Button(this.panAdding ? '正在加入下载任务…' : this.panSelectedCountLabel())
            .height(40)
            .fontSize(13)
            .width('100%')
            .backgroundColor(this.panSelectedIds.length > 0 ? $r('app.color.ds_button') : $r('app.color.ds_disabled_bg'))
            .fontColor($r('app.color.ds_on_primary'))
            .enabled(this.panSelectedIds.length > 0 && !this.panAdding && !this.panLoading)
            .onClick(() => {
              this.panAddSelected();
            })
          Button('查看下载任务')
            .height(34)
            .fontSize(12)
            .width('100%')
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.page = 'tasks';
            })
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

      Column({ space: 8 }) {
        if (this.panCaptchas.length > 0) {
          Column({ space: 6 }) {
            Text('需要完成平台验证')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_warning_text'))
              .width('100%')
            ForEach(this.panCaptchas, (c: PanCaptchaItem) => {
              Column({ space: 6 }) {
                Text((c.provider ?? '网盘') + ' · ' + ((c.prompt ?? '').length > 0 ? (c.prompt ?? '') : '请输入验证码'))
                  .fontSize(12)
                  .fontColor($r('app.color.ds_text_primary'))
                  .width('100%')
                if ((c.image ?? '').length > 0) {
                  Image(c.image ?? '')
                    .width(180)
                    .height(64)
                    .objectFit(ImageFit.Contain)
                }
                Row({ space: 6 }) {
                  TextInput({ text: this.panCaptchaCode, placeholder: '验证码' })
                    .height(38)
                    .fontSize(12)
                    .layoutWeight(1)
                    .backgroundColor($r('app.color.ds_input_bg'))
                    .fontColor($r('app.color.ds_text_primary'))
                    .onChange((value: string) => {
                      this.panCaptchaCode = value;
                    })
                  Button('提交')
                    .height(38)
                    .fontSize(11)
                    .backgroundColor($r('app.color.ds_button'))
                    .fontColor($r('app.color.ds_on_primary'))
                    .enabled(!this.panCaptchaBusy)
                    .onClick(() => {
                      this.submitPanCaptcha(c);
                    })
                  Button('换一张')
                    .height(38)
                    .fontSize(11)
                    .backgroundColor($r('app.color.ds_chip_bg'))
                    .fontColor($r('app.color.ds_text_secondary'))
                    .enabled(!this.panCaptchaBusy)
                    .onClick(() => {
                      this.refreshPanCaptcha(c);
                    })
                }
                .width('100%')
              }
              .width('100%')
              .padding(8)
              .borderRadius(8)
              .backgroundColor($r('app.color.ds_page_bg'))
            }, (c: PanCaptchaItem) => c.id + (c.image ?? '').length)
          }
          .width('100%')
          .padding(10)
          .borderRadius(10)
          .backgroundColor($r('app.color.ds_card_bg'))
        }
        Row({ space: 8 }) {
          Text('账号管理')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.ds_text_primary'))
            .layoutWeight(1)
          Button('刷新账号')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .enabled(this.panReady)
            .onClick(() => {
              this.panRefreshAccounts();
            })
        }
        .width('100%')
        if (this.panLoginMsg.length > 0) {
          Text(this.panLoginMsg)
            .fontSize(12)
            .fontColor($r('app.color.ds_primary_text'))
            .width('100%')
        }
        ForEach(this.visiblePanAccounts(), (a: PanAccount) => {
          Column({ space: 4 }) {
            Row({ space: 8 }) {
              Column({ space: 2 }) {
                Text(a.providerName)
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ds_text_primary'))
                  .width('100%')
                Text(this.panAccountActiveText(a) + (a.nickname.length > 0 ? ' · ' + a.nickname : '') +
                  (a.vip.length > 0 ? ' · ' + a.vip : ''))
                  .fontSize(11)
                  .fontColor(a.loggedIn && !a.expired ? $r('app.color.ds_success_text') : $r('app.color.ds_text_muted'))
                  .width('100%')
              }
              .layoutWeight(1)
              if (a.canLogin) {
                Button(this.panAccountLoginLabel(a))
                  .height(30)
                  .fontSize(11)
                  .backgroundColor($r('app.color.ds_selected_bg'))
                  .fontColor($r('app.color.ds_primary_text'))
                  .onClick(() => {
                    this.panStartLogin(a);
                  })
              }
              if (a.loggedIn) {
                Button('退出')
                  .height(30)
                  .fontSize(11)
                  .backgroundColor($r('app.color.ds_chip_bg'))
                  .fontColor($r('app.color.ds_text_secondary'))
                  .onClick(() => {
                    this.panLogout(a);
                  })
              }
            }
            .width('100%')
            if (a.canLogin) {
              Button(this.panTokenFallbackLabel(a))
                .height(28)
                .fontSize(10)
                .backgroundColor($r('app.color.ds_chip_bg'))
                .fontColor($r('app.color.ds_text_secondary'))
                .onClick(() => {
                  this.openPanTokenFallback(a);
                })
            }
            if (this.panIsQrFor(a.provider)) {
              Text(this.panQrState.length > 0 ? this.panQrState : '等待扫码')
                .fontSize(11)
                .fontColor($r('app.color.ds_primary_text'))
                .width('100%')
              if (this.panQrImage.length > 0) {
                Image(this.panQrImage)
                  .width(190)
                  .height(190)
                  .objectFit(ImageFit.Contain)
              }
              if (this.panQrHint.length > 0) {
                Text(this.panQrHint)
                  .fontSize(11)
                  .fontColor($r('app.color.ds_text_secondary'))
                  .width('100%')
              }
              if (this.panQrLink.length > 0) {
                Text(this.panQrLink)
                  .fontSize(11)
                  .fontColor($r('app.color.ds_primary_text'))
                  .width('100%')
                  .copyOption(CopyOptions.LocalDevice)
              }
            }
          }
          .width('100%')
          .padding({ top: 10, bottom: 10 })
        }, (a: PanAccount) => a.provider + a.loggedIn + a.expired + a.checked + this.panIsQrFor(a.provider) + this.panQrState)
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }
    .width('100%')
  }

  @Builder
  tasksPage() {
    if (this.tasks.length === 0 && !this.busy && this.panTasks.length === 0 && !this.panStarting) {
      Text('还没有下载任务')
        .fontSize(13)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
        .padding({ top: 30 })
        .textAlign(TextAlign.Center)
    }
    if (this.busy) {
      Column({ space: 6 }) {
        Text('正在下载：' + (this.activeTitle.length > 0 ? this.activeTitle : '任务'))
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Progress({ value: this.progress, total: 100, type: ProgressType.Linear })
          .width('100%')
          .color($r('app.color.ds_primary'))
        if (this.progressText.length > 0) {
          Text(this.progressText)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
        }
        Row({ space: 8 }) {
          if (Capabilities.taskActionAllowed('python', 'pause')) {
            Button('暂停')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.pauseTask();
              })
          }
          if (Capabilities.taskActionAllowed('python', 'cancel')) {
            Button('取消')
              .height(32)
              .fontSize(11)
              .backgroundColor($r('app.color.ds_error_form'))
              .onClick(() => {
                this.cancelTask();
              })
          }
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }
    if (this.parsing) {
      Text('正在解析新链接…（不影响后台下载）')
        .fontSize(12)
        .fontColor($r('app.color.ds_primary_text'))
        .width('100%')
        .padding(10)
        .borderRadius(10)
        .backgroundColor($r('app.color.ds_selected_bg'))
    }
    if (this.queuedCount() > 0) {
      Text('队列中还有 ' + this.queuedCount().toString() + ' 个任务等待开始')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_secondary'))
        .width('100%')
    }
    if (this.exportMsg.length > 0) {
      Text(this.exportMsg)
        .fontSize(11)
        .fontColor($r('app.color.ds_text_secondary'))
        .width('100%')
    }
    if (this.service.exportError.length > 0) {
      Text(this.service.exportError)
        .fontSize(11)
        .fontColor($r('app.color.ds_error_text'))
        .width('100%')
    }
    if (this.tasks.length > 0 || this.panTasks.length > 0) {
      Text('删除任务记录不会删除沙盒下载文件或已经导出的副本；导出失败时原下载文件始终保留，可在下方任务中重新“导出 / 另存为”。')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
      Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
        if (Capabilities.taskActionAllowed('python',
          this.allPausedLabel() === '全部继续' ? 'resume' : 'pause')) {
          Button(this.allPausedLabel())
            .height(40)
            .fontSize(12)
            .margin({ right: 8, bottom: 6 })
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              if (this.allPausedLabel() === '全部继续') {
                this.resumeAllTasks();
              } else {
                this.pauseAllTasks();
              }
            })
        }
        Button('清理已完成/失败/取消记录')
          .height(40)
          .fontSize(12)
          .margin({ right: 8, bottom: 6 })
          .backgroundColor($r('app.color.ds_chip_bg'))
          .fontColor($r('app.color.ds_text_secondary'))
          .onClick(() => {
            this.clearTasks();
          })
      }
      .width('100%')
    }
    ForEach(this.tasks, (t: DownloadTask, i: number) => {
      Column({ space: 4 }) {
        Row({ space: 8 }) {
          Text(t.title)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .layoutWeight(1)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(t.status)
            .fontSize(11)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .fontColor(t.state === DownloadTaskState.Failed ? $r('app.color.ds_error_text') :
              (t.state === DownloadTaskState.Completed ? $r('app.color.ds_success') :
                $r('app.color.ds_primary_text')))
        }
        if (t.state !== DownloadTaskState.Completed && t.state !== DownloadTaskState.Failed &&
          t.state !== DownloadTaskState.Cancelled) {
          Progress({ value: t.progress, total: 100, type: ProgressType.Linear })
            .width('100%')
            .color($r('app.color.ds_primary'))
            .accessibilityText(t.title + ' 下载进度 ' + Math.round(t.progress).toString() + '%')
          Text(t.downloadedBytes > 0 ?
            (t.downloadedBytes / 1048576).toFixed(1) + ' MB' +
              (t.totalBytes > 0 ? ' / ' + (t.totalBytes / 1048576).toFixed(1) + ' MB' : '') :
            '等待开始')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
        }
        if ((t.exportPath ?? '').length > 0) {
          Text('已另存到所选目录：' + ExportService.displayPath(t.exportPath ?? ''))
            .fontSize(11)
            .fontColor($r('app.color.ds_success_text'))
            .width('100%')
        }
        if (t.path.length > 0) {
          Text(t.path)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_tertiary'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        Text(this.recordTime(t.time / 1000))
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          if (t.id === this.activeTaskId && this.busy) {
            if (Capabilities.taskActionAllowed('python', 'pause')) {
              Button('暂停')
                .height(36)
                .fontSize(11)
                .margin({ right: 8, bottom: 6 })
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.pauseTask();
                })
            }
            if (Capabilities.taskActionAllowed('python', 'cancel')) {
              Button('取消')
                .height(36)
                .fontSize(11)
                .margin({ right: 8, bottom: 6 })
                .backgroundColor($r('app.color.ds_error_form'))
                .onClick(() => {
                  this.cancelTask();
                })
            }
          } else if (t.state === DownloadTaskState.Queued &&
            Capabilities.taskActionAllowed('python', 'cancelQueued')) {
            Button('取消排队')
              .height(36)
              .fontSize(11)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_error_form'))
              .onClick(() => {
                this.cancelQueuedTask(t);
              })
          } else if ((t.state === DownloadTaskState.Paused || t.state === DownloadTaskState.Failed ||
            t.state === DownloadTaskState.Cancelled) &&
            Capabilities.taskActionAllowed('python',
              t.state === DownloadTaskState.Paused ? 'resume' : 'retry') &&
            (t.sourceUrl.length > 0 || t.parseKey.length > 0)) {
            Button(t.state === DownloadTaskState.Paused ? '继续' : '重试')
              .height(36)
              .fontSize(11)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.resumeTask(t);
              })
          }
          if (t.path.length > 0) {
            Button('打开')
              .height(36)
              .fontSize(11)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.playFile(t.path, t.title);
              })
            Button('分享')
              .height(36)
              .fontSize(11)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                const target = (t.exportPath ?? '').length > 0 ? ((t.exportPath ?? '').split('\n')[0]) : t.path;
                this.shareFile(target.indexOf('file://') === 0 ? t.path : target, t.title, t.contentType);
              })
            Button('导出 / 另存为')
              .height(36)
              .fontSize(11)
              .margin({ right: 8, bottom: 6 })
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.saveAs(t.path, t.title);
              })
          }
          Button('删除记录（保留文件）')
            .height(36)
            .fontSize(11)
            .margin({ right: 8, bottom: 6 })
            .backgroundColor($r('app.color.ds_error_bg_soft'))
            .fontColor($r('app.color.ds_error_text'))
            .onClick(() => {
              this.removeTask(i);
            })
        }
        if (t.subs && t.subs.length > 0) {
          ForEach(t.subs, (sub: SubFile, si: number) => {
            Row({ space: 6 }) {
              Text('字幕 · ' + (sub.name ?? sub.lang ?? '字幕'))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .layoutWeight(1)
              Button('导出字幕')
                .height(28)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.saveAs(sub.path ?? '', t.title + ' ' + (sub.name ?? ('字幕 ' + (si + 1).toString())));
                })
            }
            .width('100%')
          }, (sub: SubFile, si: number) => (sub.path ?? '') + si)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }, (t: DownloadTask, i: number) => t.id + '|' + t.state + '|' + t.progress + '|' + t.status + '|' + t.downloadedBytes)
    if (this.panTasks.length > 0) {
      Row({ space: 8 }) {
        Text('网盘任务（' + this.panTasks.length.toString() + '）')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .layoutWeight(1)
        if (Capabilities.taskActionAllowed('go', 'retry')) {
          Button('重试失败')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.panRetryFailed();
            })
        }
        if (Capabilities.goCommandSupported('clearCompleted', null)) {
          Button('清理终态')
            .height(32)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.panClearCompleted();
            })
        }
      }
      .width('100%')
      Text('“删除任务与文件”只清理网盘任务的沙盒文件，不会删除通过另存/导出保存到其他目录的副本。')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
      ForEach(this.panTasks, (t: PanTaskView) => {
        this.panTaskCard(t)
      }, (t: PanTaskView) => t.id + '|' + t.status + '|' + t.downloaded + '|' + t.size + '|' + t.phase + '|' + t.speed + '|' + t.error + '|' + t.verified)
    }
    if (this.tasks.length > 0 || this.panTasks.length > 0) {
      Button('清理终态任务记录（保留进行中、暂停和可恢复任务）')
        .height(38)
        .fontSize(12)
        .backgroundColor($r('app.color.ds_chip_bg'))
        .fontColor($r('app.color.ds_text_secondary'))
        .onClick(() => {
          this.clearTasks();
        })
    }
  }

  private applyBiliStatus(res: BiliStatus): void {
    this.biliLoggedIn = res.logged_in === true;
    this.biliName = res.name ?? '';
    this.biliVip = res.vip_label ?? '';
    this.biliOffline = res.offline === true;
    this.biliExpired = res.expired === true;
  }

  private refreshBiliStatus(): void {
    if (!this.ready) {
      return;
    }
    this.loginService.refreshStatus();
  }

  private cancelQrLogin(): void {
    this.loginService.cancelQr();
  }

  private startBiliQr(): void {
    if (!this.ready) {
      this.qrMsg = '解析服务尚未初始化';
      return;
    }
    this.loginService.startQr();
  }

  private logoutBili(): void {
    this.loginService.logout();
  }

  @Builder
  private settingsPage() {
    Column({ space: 10 }) {
      Column({ space: 8 }) {
        Text('下载限速')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('视频、网盘、磁力与种子任务统一使用该限速；保存后对新开始的任务生效。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Row({ space: 8 }) {
          Text('全局限速')
            .fontSize(12)
            .fontColor($r('app.color.ds_text_secondary'))
            .layoutWeight(1)
          Select(this.panSpeedOptions())
            .selected(this.panSpeedIndex())
            .value(this.panSpeedLabel())
            .font({ size: 12 })
            .onSelect((index: number) => {
              this.panChangeSpeed(index);
            })
        }
        .width('100%')
        if (this.speedLimitNotice.length > 0) {
          Text(this.speedLimitNotice)
            .fontSize(11)
            .fontColor($r('app.color.ds_primary_text'))
            .width('100%')
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 8 }) {
        Text('B站登录（扫码）')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        if (this.biliLoggedIn) {
          Text('已登录' + (this.biliName.length > 0 ? '：' + this.biliName : '') +
            (this.biliVip.length > 0 ? '（' + this.biliVip + '）' : '') +
            (this.biliOffline ? ' · 当前网络查询失败，暂按已登录处理' : ''))
            .fontSize(12)
            .fontColor($r('app.color.ds_success_text'))
            .width('100%')
          Button('退出 B站登录')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_error_bg_soft'))
            .fontColor($r('app.color.ds_error_text'))
            .onClick(() => {
              this.logoutBili();
            })
        } else {
          Text(this.biliExpired ? 'B站登录已过期，请重新扫码。' :
            '扫码登录后可读取 UP 主投稿、收藏夹等需要账号的内容；二维码约几分钟内有效。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
          if (this.qrUri.length > 0) {
            Image(this.qrUri)
              .width(220)
              .height(220)
              .objectFit(ImageFit.Contain)
              .backgroundColor($r('app.color.ds_card_bg'))
          }
          if (this.qrMsg.length > 0) {
            Text(this.qrMsg)
              .fontSize(12)
              .fontColor($r('app.color.ds_text_secondary'))
              .width('100%')
          }
          Row({ space: 8 }) {
            Button(this.qrUri.length > 0 ? '刷新二维码' : '生成登录二维码')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.startBiliQr();
              })
            if (this.qrUri.length > 0) {
              Button('取消')
                .height(34)
                .fontSize(12)
                .backgroundColor($r('app.color.ds_chip_bg'))
                .fontColor($r('app.color.ds_text_secondary'))
                .onClick(() => {
                  this.cancelQrLogin();
                })
            }
          }
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
      this.panPage()
      if (Capabilities.settingAvailable('connections') && Capabilities.connectionOptions().length > 0) {
        Column({ space: 10 }) {
          Text(Capabilities.settingLabel('connections').length > 0 ? Capabilities.settingLabel('connections') : '每个文件连接数')
            .fontSize(14)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
          Text('下载视频时同时用几条连接分段下载；越多一般越快，网络差或经常失败时调小。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(Capabilities.connectionOptions(), (n: number) => {
              Text(n.toString())
                .fontSize(12)
                .fontColor(this.connections === n ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
                .backgroundColor(this.connections === n ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
                .borderRadius(8)
                .padding({ left: 14, right: 14, top: 7, bottom: 7 })
                .margin({ right: 6, bottom: 4 })
                .onClick(() => {
                  this.changeConnections(n);
                })
            }, (n: number) => 'c' + n)
          }
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

      if (Capabilities.settingAvailable('codecPref') && Capabilities.codecOptions().length > 0) {
        Column({ space: 10 }) {
          Text(Capabilities.settingLabel('codecPref').length > 0 ? Capabilities.settingLabel('codecPref') : '编码偏好')
            .fontSize(14)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
          Text('兼容优先 H.264；体积优先 AV1 / H.265；画质优先码率；也可以指定编码。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(Capabilities.codecOptions(), (value: string) => {
              Text(codecOptionLabel(value))
                .fontSize(12)
                .fontColor(this.codecPref === value ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
                .backgroundColor(this.codecPref === value ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
                .borderRadius(8)
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .margin({ right: 6, bottom: 4 })
                .onClick(() => {
                  this.changeCodec(value);
                })
            }, (value: string) => 'k' + value)
          }
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

      if (Capabilities.settingAvailable('showHdr')) {
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text('显示 HDR / 杜比视界版本')
              .fontSize(14)
              .fontColor($r('app.color.ds_text_primary'))
            Text('开启后清晰度列表会多出 HDR 等版本；对支持 HDR 的屏幕显示更鲜艳。')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.showHdr })
          .selectedColor($r('app.color.ds_primary'))
          .switchPointColor($r('app.color.ds_on_primary'))
            .onChange((isOn: boolean) => {
              this.changeShowHdr(isOn);
            })
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

      if (Capabilities.settingAvailable('wantSubs')) {
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text('同时下载字幕')
              .fontSize(14)
              .fontColor($r('app.color.ds_text_primary'))
            Text('视频有中文或原语言字幕、歌曲有歌词时一起下载，存在「字幕」文件夹里。')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.wantSubs })
          .selectedColor($r('app.color.ds_primary'))
          .switchPointColor($r('app.color.ds_on_primary'))
            .onChange((isOn: boolean) => {
              this.changeWantSubs(isOn);
            })
        }
        .width('100%')
        .padding(12)
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

      Column({ space: 10 }) {
        Text('下载默认值')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('默认清晰度：新解析的视频优先选择不超过该高度的最高档；自动表示最高可用。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(this.resOptions, (res: number) => {
            Text(res === 0 ? '自动（最高）' : res.toString() + 'P')
              .fontSize(12)
              .fontColor(this.defaultRes === res ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.defaultRes === res ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 12, right: 12, top: 7, bottom: 7 })
              .margin({ right: 6, bottom: 4 })
              .onClick(() => {
                this.changeDefaultRes(res);
              })
          }, (res: number) => 'res' + res)
        }
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text('仅音频下载（默认）')
              .fontSize(13)
              .fontColor($r('app.color.ds_text_primary'))
            Text('解析结果默认选中音频格式；仍可在结果卡片中手动切换回视频。')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.audioOnly })
          .selectedColor($r('app.color.ds_primary'))
          .switchPointColor($r('app.color.ds_on_primary'))
            .onChange((isOn: boolean) => {
              this.changeAudioOnly(isOn);
            })
        }
        .width('100%')
        if (this.audioOnly && Capabilities.settingAvailable('audioQuality') &&
          Capabilities.audioQualityOptions().length > 0) {
          Text('默认音频质量')
            .fontSize(12)
            .fontColor($r('app.color.ds_text_secondary'))
            .width('100%')
          Row({ space: 8 }) {
            ForEach(Capabilities.audioQualityOptions(), (q: string) => {
              Text(audioQualityOptionLabel(q))
                .fontSize(12)
                .fontColor(this.audioQuality === q ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
                .backgroundColor(this.audioQuality === q ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
                .borderRadius(8)
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .onClick(() => {
                  this.changeAudioQuality(q);
                })
            }, (q: string) => 'aq' + q)
          }
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 10 }) {
        Text('保存目录')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('默认保存在应用沙箱。可选择系统授权的文件夹，新完成的任务会自动另存一份到该目录。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Text(this.saveDir.length > 0 ? ('当前目录：' + this.saveDir) : '当前目录：应用沙箱（默认）')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
        Row({ space: 8 }) {
          Button(this.saveDir.length > 0 ? '更改目录' : '选择保存目录')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.pickSaveDir();
            })
          if (this.saveDir.length > 0) {
            Button('恢复默认')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.resetSaveDir();
              })
          }
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 10 }) {
        Text('外观')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('选择浅色、深色、纯黑 OLED，或跟随系统外观自动切换。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(THEME_CHOICES, (item: ThemeChoice) => {
            Text(item.label)
              .fontSize(12)
              .fontColor(this.themeMode === item.value ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.themeMode === item.value ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .margin({ right: 6, bottom: 4 })
              .onClick(() => {
                this.changeTheme(item.value);
              })
          }, (item: ThemeChoice) => 'theme-' + item.value)
        }
        Text('字号')
          .fontSize(12)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(FONT_SCALE_CHOICES, (item: FontScaleChoice) => {
            Text(item.label)
              .fontSize(12)
              .fontColor(this.fontScale === item.value ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.fontScale === item.value ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 14, right: 14, top: 7, bottom: 7 })
              .margin({ right: 6, bottom: 4 })
              .onClick(() => {
                this.changeFontScale(item.value);
              })
          }, (item: FontScaleChoice) => 'font-' + item.value)
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 10 }) {
        Text('网络与流量')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text('仅 Wi-Fi 下载')
              .fontSize(13)
              .fontColor($r('app.color.ds_text_primary'))
            Text('移动网络或无法确认网络时暂停新下载与网盘批量队列，连接 Wi-Fi 后自动继续。')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.wifiOnly })
            .selectedColor($r('app.color.ds_primary'))
            .switchPointColor($r('app.color.ds_on_primary'))
            .onChange((isOn: boolean) => {
              this.changeWifiOnly(isOn);
            })
        }
        .width('100%')
        Row({ space: 10 }) {
          Column({ space: 4 }) {
            Text('省流量模式')
              .fontSize(13)
              .fontColor($r('app.color.ds_text_primary'))
            Text('比仅 Wi-Fi 更严格：非 Wi-Fi 网络下所有新下载与网盘批量队列都等待 Wi-Fi，连接后自动继续。')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Start)
          Toggle({ type: ToggleType.Switch, isOn: this.dataSaver })
            .selectedColor($r('app.color.ds_primary'))
            .switchPointColor($r('app.color.ds_on_primary'))
            .onChange((isOn: boolean) => {
              this.changeDataSaver(isOn);
            })
        }
        .width('100%')
        if (this.networkBlockedNotice.length > 0) {
          Text(this.networkBlockedNotice)
            .fontSize(11)
            .fontColor($r('app.color.ds_warning_text'))
            .width('100%')
        }
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 8 }) {
        Text('B站收藏夹')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('读取当前 B站账号的收藏夹、收藏的合集与稍后再看；登录失效时会提示重新扫码。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        Row({ space: 8 }) {
          Button(this.biliFavBusy ? '正在加载…' : '打开我的收藏夹')
            .height(34)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .enabled(!this.biliFavBusy)
            .onClick(() => {
              this.loadBiliFavorites();
            })
          if (this.biliFavMsg.length > 0) {
            Text(this.biliFavMsg)
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .layoutWeight(1)
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 8 }) {
        Text('站点登录与账号状态')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('在官方页面手动完成授权后保存登录；Cookie 仅保存在应用沙箱，不写入日志。可随时退出并清除。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        if (this.siteMsg.length > 0) {
          Text(this.siteMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_primary_text'))
            .width('100%')
        }
        ForEach(this.siteLoginSpecs, (spec: SiteLoginSpec) => {
          Column({ space: 5 }) {
            Text(spec.label)
              .fontSize(13)
              .fontColor($r('app.color.ds_text_primary'))
              .width('100%')
            Text(this.siteSummary(spec.site))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .width('100%')
            Row({ space: 6 }) {
              Button(this.siteAccount(spec.site) !== null ? '重新授权' : '前往登录')
                .height(30)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_selected_bg'))
                .fontColor($r('app.color.ds_primary_text'))
                .onClick(() => {
                  this.openSiteLogin(spec.site);
                })
              Button('检查有效')
                .height(30)
                .fontSize(11)
                .backgroundColor($r('app.color.ds_chip_bg'))
                .fontColor($r('app.color.ds_text_secondary'))
                .enabled(!this.siteBusy)
                .onClick(() => {
                  this.testSiteLogin(spec.site);
                })
              if (this.siteAccount(spec.site) !== null) {
                Button('退出登录')
                  .height(30)
                  .fontSize(11)
                  .backgroundColor($r('app.color.ds_error_bg_soft'))
                  .fontColor($r('app.color.ds_error_text'))
                  .onClick(() => {
                    this.confirmLogoutSite(spec.site);
                  })
              }
            }
            .width('100%')
          }
          .width('100%')
          .padding(8)
          .borderRadius(8)
          .backgroundColor($r('app.color.ds_chip_bg'))
        }, (spec: SiteLoginSpec) => 'site-' + spec.site)
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 8 }) {
        Text('网络代理')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('例如 http://127.0.0.1:7890 或 socks5://127.0.0.1:1080；留空表示直连。同时作用于 Python 解析/下载与 Go 网盘引擎的新任务。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
        TextInput({ text: this.proxyUrl, placeholder: '留空为直连' })
          .height(40)
          .fontSize(12)
          .backgroundColor($r('app.color.ds_input_bg'))
          .fontColor($r('app.color.ds_text_primary'))
          .onChange((value: string) => {
            this.proxyUrl = value;
          })
        Row({ space: 8 }) {
          Button('保存代理')
            .height(32)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_selected_bg'))
            .fontColor($r('app.color.ds_primary_text'))
            .onClick(() => {
              this.applyProxy(true);
            })
          if (this.proxyMsg.length > 0) {
            Text(this.proxyMsg)
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .layoutWeight(1)
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 8 }) {
        Text('解析内核、应用更新与诊断')
          .fontSize(14)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text(this.coreVersion.length > 0 ? this.coreVersion : '点击下方按钮读取当前解析内核版本')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_body'))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
        Row({ space: 6 }) {
          Button('检查内核更新')
            .height(30)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.checkCoreLatest();
            })
          Button('重置为随包内核')
            .height(30)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_error_bg_soft'))
            .fontColor($r('app.color.ds_error_text'))
            .onClick(() => {
              this.confirmResetCore();
            })
          Button('检查应用更新')
            .height(30)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.checkAppUpdate();
            })
        }
        .width('100%')
        if (this.coreLatestMsg.length > 0) {
          Text(this.coreLatestMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        if (this.appLatestMsg.length > 0) {
          Text(this.appLatestMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        if (this.updateMsg.length > 0) {
          Text(this.updateMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_body'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        Row({ space: 6 }) {
          Button('导出脱敏错误日志')
            .height(30)
            .fontSize(11)
            .backgroundColor($r('app.color.ds_chip_bg'))
            .fontColor($r('app.color.ds_text_secondary'))
            .onClick(() => {
              this.exportDiagnostics();
            })
          if (this.diagMsg.length > 0) {
            Text(this.diagMsg)
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .layoutWeight(1)
          }
        }
        .width('100%')
        Text('应用更新与解析内核更新相互独立；内核更新只接受受校验的版本，不下载或执行任意远程代码。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Text('原版的导入字体、独立侧栏字号、电池优化提示、昵称头像与 Telegram 等设置仍在继续移植。')
        .fontSize(11)
        .fontColor($r('app.color.ds_text_muted'))
        .width('100%')
        .padding({ top: 4, bottom: 12 })
    }
    .width('100%')
  }

  @Builder
  helpPage() {
    Column({ space: 10 }) {
      Column({ space: 6 }) {
        Text('基本使用')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('1. 在首页粘贴视频或分享链接（或点「粘贴」读取剪贴板并解析）。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('2. 解析完成后，在卡片中通过清晰度下拉框选择视频/音频格式。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('3. 点击「下载」。分离的视频流和音频流会自动无损合并为 MP4。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('4. 下载完成的文件保存在应用沙箱中，可在「任务」或「历史记录」查看路径。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 6 }) {
        Text('当前移植说明')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Text('本版本是 HarmonyOS NEXT 原生应用，界面使用 ArkUI 重写。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('已支持：链接解析、多清晰度选择、后台下载与通知、队列全部暂停/继续、暂停续传、音视频无损合流、默认清晰度/仅音频/默认音频质量、多链接批量解析、合集多选批量入队、图集预览与选图、自定义保存目录、已完成文件打开与分享、任务记录、历史记录、仅 Wi-Fi/省流量模式、四档字号、OLED 纯黑主题、设置与剪贴板解析。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
        Text('说明：视频解析下载与网盘、磁力、种子下载均在应用内完成。仍在继续完善：导入自定义字体、Telegram 登录与文件浏览、部分高级媒体处理、组件更新与更多真机体验验证。')
          .fontSize(13)
          .fontColor($r('app.color.ds_text_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))

      Column({ space: 6 }) {
        Text('原版帮助与反馈')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        if (this.helpRemoteMsg.length > 0) {
          Text(this.helpRemoteMsg)
            .fontSize(13)
            .fontColor($r('app.color.ds_text_secondary'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        Text('问题反馈：https://github.com/MoyerZhang-Claude/link-downloader/issues')
          .fontSize(12)
          .fontColor($r('app.color.ds_primary_text'))
          .width('100%')
          .copyOption(CopyOptions.LocalDevice)
        if (this.coreVersion.length > 0) {
          Text(this.coreVersion)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
            .copyOption(CopyOptions.LocalDevice)
        }
        Button('加载原版帮助')
          .height(32)
          .fontSize(12)
          .width('100%')
          .backgroundColor($r('app.color.ds_selected_bg'))
          .fontColor($r('app.color.ds_primary_text'))
          .onClick(() => {
            this.loadHelpRemote();
          })
      }
      .width('100%')
      .padding(12)
      .borderRadius(12)
      .backgroundColor($r('app.color.ds_card_bg'))
    }
    .width('100%')
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      AmbientWash({ showAmbient: this.themeMode !== 'oled' &&
        (this.page === 'home' || this.page === 'tasks' || this.page === 'settings' || this.page === 'files'), intensity: 1 })
      Column() {
        if (this.selectedTaskId.length > 0) {
          TaskDetailPage({
            tasks: this.tasks,
            taskId: this.selectedTaskId,
            activeTaskId: this.activeTaskId,
            busy: this.busy,
            glassEnabled: this.glassEnabled,
            onBack: () => {
              this.selectedTaskId = '';
            },
            onPause: () => {
              this.pauseTask();
            },
            onCancel: () => {
              this.cancelTask();
            },
            onResume: (task: DownloadTask) => {
              this.resumeTask(task);
            },
            onCancelQueued: (task: DownloadTask) => {
              this.cancelQueuedTask(task);
            },
            onRemove: (task: DownloadTask) => {
              this.confirmRemoveTask(task);
            },
            onOpenFile: (task: DownloadTask) => {
              this.playFile(task.path, task.title);
            },
            onShare: (task: DownloadTask) => {
              this.shareFile(task.path, task.title, task.contentType === 'audio' ? 'audio' : 'video');
            },
            onSaveAs: (task: DownloadTask) => {
              this.saveAs(task.path, task.title);
            },
            onExportSub: (path: string, title: string) => {
              this.saveAs(path, title);
            },
            onReparse: (task: DownloadTask) => {
              if ((task.sourceUrl ?? '').length > 0) {
                this.url = task.sourceUrl;
                this.selectedTaskId = '';
                this.page = 'home';
                this.status = '已填入原链接，点击解析即可重新获取清晰度';
              } else {
                this.status = '该任务没有保存原链接，无法直接重新解析';
              }
            }
          })
          .width('100%')
          .height('100%')
        } else if (this.page === 'home') {
          HomePage({
            url: $url,
            status: $status,
            ready: this.ready,
            parsing: $parsing,
            cards: $cards,
            selIndices: $selIndices,
            progress: $progress,
            progressText: $progressText,
            files: $files,
            subtitleFiles: $subtitleFiles,
            note: $note,
            batchOpen: $batchOpen,
            batchUrls: $batchUrls,
            optionCard: $optionCard,
            recent: this.recentTasks(),
            busy: this.busy,
            glassEnabled: this.glassEnabled,
            actions: {
              onParse: () => {
                this.extract();
              },
              onCancel: () => {
                this.cancelParse();
              },
              onPasteParse: () => {
                this.pasteAndParse();
              },
              onBatchParse: () => {
                this.startBatchParse();
              },
              onStartDownload: (cardIndex: number, optIndex: number) => {
                const info = cardIndex >= 0 && cardIndex < this.cards.length ? this.cards[cardIndex] : null;
                if (info) {
                  this.startDownload(info, optIndex, cardIndex);
                }
              },
              onSelectOption: (cardIndex: number, optIndex: number) => {
                this.optionCard = cardIndex;
              },
              onOpenGallery: (cardIndex: number) => {
                this.openGallery(cardIndex);
              },
              onOpenCollection: (cardIndex: number) => {
                const info = cardIndex >= 0 && cardIndex < this.cards.length ? this.cards[cardIndex] : null;
                if (info) {
                  this.openCollection(info);
                }
              },
              onOpenComments: (cardIndex: number) => {
                const info = cardIndex >= 0 && cardIndex < this.cards.length ? this.cards[cardIndex] : null;
                if (info) {
                  this.openComments(info);
                }
              },
              onDanmaku: (cardIndex: number) => {
                const info = cardIndex >= 0 && cardIndex < this.cards.length ? this.cards[cardIndex] : null;
                if (info) {
                  this.fetchDanmaku(info, cardIndex);
                }
              },
              onSaveCover: (cardIndex: number) => {
                const info = cardIndex >= 0 && cardIndex < this.cards.length ? this.cards[cardIndex] : null;
                if (info) {
                  this.saveCover(info);
                }
              },
              onLoginSite: () => {
                this.pageReturn = 'home';
                this.returnSection = '';
                this.settingsSection = 'accounts';
                this.page = 'settings';
              },
              onOpen: (target: string) => {
                this.openHomeTarget(target);
              },
              onOpenTask: (index: number) => {
                this.openTaskDetail(index);
              },
              onClearResults: () => {
                this.newSession();
              }
            }
          })
          .width('100%')
          .height('100%')
        } else if (this.page === 'tasks') {
          TasksPage({
            tasks: this.tasks,
            panTasks: this.panTasks,
            activeTaskId: this.activeTaskId,
            busy: this.busy,
            queued: this.queuedCount(),
            activeTitle: this.activeTitle,
            parsing: this.parsing,
            exportMessage: this.exportMsg,
            exportError: '',
            panStarting: this.panStarting,
            glassEnabled: this.glassEnabled,
            selectMode: $taskSelectMode,
            selectedIds: $taskSelectedIds,
            searchOpen: $taskSearchOpen,
            onOpenTask: (index: number) => {
              this.openTaskDetail(index);
            },
            onPause: () => {
              this.pauseTask();
            },
            onCancel: () => {
              this.cancelTask();
            },
            onPauseAll: () => {
              this.pauseAllTasks();
            },
            onResumeAll: () => {
              this.resumeAllTasks();
            },
            onClearTasks: () => {
              this.confirmClearTasks();
            },
            onResumeTask: (task: DownloadTask) => {
              this.resumeTask(task);
            },
            onCancelQueuedTask: (task: DownloadTask) => {
              this.cancelQueuedTask(task);
            },
            onRemoveTask: (task: DownloadTask) => {
              this.confirmRemoveTask(task);
            },
            onOpenFile: (task: DownloadTask) => {
              if ((task.path ?? '').length > 0) {
                this.playFile(task.path, task.title);
              } else {
                this.status = '该任务尚未生成可打开的文件';
              }
            },
            onShareTask: (task: DownloadTask) => {
              this.shareFile(task.path, task.title, task.contentType === 'audio' ? 'audio' : 'video');
            },
            onSaveAs: (task: DownloadTask) => {
              this.saveAs(task.path, task.title);
            },
            onBatchPause: (ids: string[]) => {
              this.service.pauseTasks(ids);
              if (this.panReady) {
                this.panPauseAll();
              }
            },
            onBatchResume: (ids: string[]) => {
              this.service.resumeTasks(ids);
            },
            onBatchRemove: (ids: string[]) => {
              this.confirmBatchRemove(ids);
            },
            onPanPause: (task: PanTaskView) => {
              this.panPauseTask(task);
            },
            onPanResume: (task: PanTaskView) => {
              this.panResumeTask(task);
            },
            onPanRemove: (task: PanTaskView) => {
              this.panRequestRemove(task);
            },
            onPanDeleteFile: (task: PanTaskView) => {
              this.panRequestDelete(task);
            },
            onPanRetry: () => {
              this.panRetryFailed();
            },
            onPanClear: () => {
              this.panClearCompleted();
            },
            onOpenSpeed: () => {
              this.page = 'settings';
              this.settingsSection = 'downloads';
              this.pageReturn = 'tasks';
              this.returnSection = '';
            },
            onOpenPan: () => {
              this.pageReturn = 'tasks';
              this.returnSection = '';
              this.page = 'pan';
            }
          })
          .width('100%')
          .height('100%')
        } else if (this.page === 'files') {
          FilesPage({
            files: this.fileItems,
            saveDir: this.saveDir,
            scanning: this.fileScanning,
            glassEnabled: this.glassEnabled,
            expandedPath: $expandedFilePath,
            selectMode: $fileSelectMode,
            selectedPaths: $fileSelectedPaths,
            searchOpen: $fileSearchOpen,
            onOpenFile: (file: FileItem) => {
              this.openMediaFile(file);
            },
            onShareFile: (file: FileItem) => {
              this.shareFile(file.path, file.name, file.category === 'audio' ? 'audio' : (file.category === 'image' ? 'image' : (file.category === 'video' ? 'video' : 'file')));
            },
            onSaveAs: (file: FileItem) => {
              this.saveAs(file.path, file.name);
            },
            onDeleteFile: (file: FileItem) => {
              this.confirmDeleteFile(file);
            },
            onRefresh: () => {
              this.refreshFiles();
            },
            onOpenHistory: () => {
              this.pageReturn = 'settings';
              this.returnSection = '';
              this.page = 'history';
              this.loadHistory();
            },
            onOpenStorage: () => {
              this.openSettingsFromFiles('storage');
            },
            onCopyPath: (path: string) => {
              this.copyText(path);
            }
          })
          .width('100%')
          .height('100%')
        } else if (this.page === 'history') {
          Column() {
            SubPageHeader({ title: '历史记录', subtitle: '找回解析过的链接与下载任务', onBack: () => {
              this.onBackPress();
            } })
            HistoryPage({
              parses: this.parseRecords,
              downloads: this.historyRecords,
              sections: this.sections,
              counts: this.counts,
              sectionId: this.historySection,
              glassEnabled: this.glassEnabled,
              search: $historySearch,
              renameKey: $renameKey,
              renameText: $renameText,
              moveKey: $moveKey,
              selectMode: $historySelectMode,
              selectedKeys: $historySelectedKeys,
              onTabChange: (kind: string) => {
                this.historyMode = kind === 'downloads' ? 'downloads' : 'parses';
              },
              onSearch: () => {
                this.searchHistory();
              },
              onSection: (id: number, kind: string) => {
                this.openSection(id, kind);
              },
              onReparse: (rec: ParseRec) => {
                this.reparseRecord(rec);
              },
              onShowDetail: (rec: HistoryRec) => {
                this.showHistoryDetail(rec);
              },
              onRenameInput: (text: string) => {
                this.renameText = text;
              },
              onRenameStart: (key: string, text: string) => {
                this.renameKey = key;
                this.renameText = text;
              },
              onRenameCommit: (isParse: boolean, id: number) => {
                this.renameRecord(isParse, id);
              },
              onRenameCancel: () => {
                this.renameKey = '';
                this.renameText = '';
              },
              onMove: (isParse: boolean, id: number, section: number) => {
                this.moveRecord(isParse, id, section);
              },
              onDelete: (isParse: boolean, id: number, title: string) => {
                this.confirmDelete(isParse, id, title);
              },
              onBatchDelete: (keys: string[]) => {
                this.confirmBatchDeleteHistory(keys);
              },
              onClear: () => {
                this.confirmClearHistory();
              },
              onExitSelect: () => {
                this.exitHistorySelect();
              }
            })
            .width('100%')
            .layoutWeight(1)
          }
          .width('100%')
          .height('100%')
        } else if (this.page === 'favorites') {
          Column() {
            SubPageHeader({ title: '收藏夹', subtitle: 'B站账号收藏内容同步', onBack: () => {
              this.onBackPress();
            } })
            FavoritesPage({
              biliBusy: this.biliFavBusy,
              biliMsg: this.biliFavMsg,
              loggedIn: this.biliLoggedIn,
              glassEnabled: this.glassEnabled,
              onLoadBili: () => {
                this.loadBiliFavorites();
              },
              onLogin: () => {
                this.pageReturn = 'favorites';
                this.returnSection = 'accounts';
                this.settingsSection = 'accounts';
                this.page = 'settings';
              },
              onOpenHistory: () => {
                this.pageReturn = 'favorites';
                this.returnSection = '';
                this.page = 'history';
                this.loadHistory();
              },
              onOpenSettings: () => {
                this.pageReturn = 'favorites';
                this.returnSection = 'accounts';
                this.settingsSection = 'accounts';
                this.page = 'settings';
              }
            })
            .width('100%')
            .layoutWeight(1)
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.ds_page_bg'))
        } else if (this.page === 'settings') {
          SettingsPage({
            section: this.settingsSection,
            glassEnabled: this.glassEnabled,
            themeMode: this.themeMode,
            accentColor: this.accentColor,
            reduceMotion: this.reduceMotion,
            fontScale: this.fontScale,
            wifiOnly: this.wifiOnly,
            dataSaver: this.dataSaver,
            networkNotice: this.networkBlockedNotice,
            proxyUrl: this.proxyUrl,
            proxyMsg: this.proxyMsg,
            connections: this.connections,
            codecPref: this.codecPref,
            showHdr: this.showHdr,
            wantSubs: this.wantSubs,
            defaultRes: this.defaultRes,
            audioOnly: this.audioOnly,
            audioQuality: this.audioQuality,
            speedLimitKB: this.speedLimitKB,
            speedLimitNotice: this.speedLimitNotice,
            saveDir: this.saveDir,
            fileCount: this.fileItems.length,
            totalBytes: this.fileTotalBytes(),
            panLoggedCount: this.panAccounts.filter((a: PanAccount): boolean => a.loggedIn).length,
            biliLoggedIn: this.biliLoggedIn,
            biliName: this.biliName,
            biliVip: this.biliVip,
            biliOffline: this.biliOffline,
            biliExpired: this.biliExpired,
            qrUri: this.qrUri,
            qrMsg: this.qrMsg,
            favMsg: this.biliFavMsg,
            sites: this.siteLoginSpecs,
            accounts: this.siteAccounts,
            checks: this.siteChecks,
            checkSites: this.siteCheckSites,
            siteMsg: this.siteMsg,
            siteBusy: this.siteBusy,
            coreVersion: this.coreVersion,
            coreLatestMsg: this.coreLatestMsg,
            appLatestMsg: this.appLatestMsg,
            updateMsg: this.updateMsg,
            diagMsg: this.diagMsg,
            helpRemoteMsg: this.helpRemoteMsg,
            onSection: (section: string) => {
              this.settingsSection = section;
              if (section === 'core') {
                this.refreshCoreInfo();
              }
            },
            onBack: () => {
              this.onBackPress();
            },
            onTheme: (mode: string) => {
              this.changeTheme(mode);
            },
            onFontScale: (scale: number) => {
              this.changeFontScale(scale);
            },
            onAccent: (value: string) => {
              this.changeAccent(value);
            },
            onGlassChange: (value: boolean) => {
              this.changeGlass(value);
            },
            onReduceMotionChange: (value: boolean) => {
              this.changeReduceMotion(value);
            },
            onWifiOnly: (value: boolean) => {
              this.changeWifiOnly(value);
            },
            onDataSaver: (value: boolean) => {
              this.changeDataSaver(value);
            },
            onProxyInput: (text: string) => {
              this.proxyUrl = text;
            },
            onApplyProxy: () => {
              this.applyProxy(true);
            },
            onConnections: (n: number) => {
              this.changeConnections(n);
            },
            onCodec: (value: string) => {
              this.changeCodec(value);
            },
            onShowHdr: (value: boolean) => {
              this.changeShowHdr(value);
            },
            onWantSubs: (value: boolean) => {
              this.changeWantSubs(value);
            },
            onDefaultRes: (value: number) => {
              this.changeDefaultRes(value);
            },
            onAudioOnly: (value: boolean) => {
              this.changeAudioOnly(value);
            },
            onAudioQuality: (value: string) => {
              this.changeAudioQuality(value);
            },
            onSpeedIndex: (index: number) => {
              this.panChangeSpeed(index);
            },
            onSpeedLimit: (kb: number) => {
              this.panChangeSpeedKB(kb);
            },
            onPickSaveDir: () => {
              this.pickSaveDir();
            },
            onResetSaveDir: () => {
              this.resetSaveDir();
            },
            onOpenFiles: () => {
              this.goTab('files');
            },
            onOpenFavorites: () => {
              this.pageReturn = 'settings';
              this.returnSection = this.settingsSection;
              this.page = 'favorites';
            },
            onOpenHistory: () => {
              this.openHistoryFromFiles();
            },
            onOpenPanAccounts: () => {
              this.pageReturn = 'settings';
              this.returnSection = '';
              this.page = 'pan';
            },
            onStartQr: () => {
              this.startBiliQr();
            },
            onCancelQr: () => {
              this.cancelQrLogin();
            },
            onLogoutBili: () => {
              this.logoutBili();
            },
            onReloadAccounts: () => {
              this.refreshSiteAccounts();
            },
            onOpenSite: (site: string) => {
              this.openSiteLogin(site);
            },
            onTestSite: (site: string) => {
              this.testSiteLogin(site);
            },
            onLogoutSite: (site: string) => {
              this.confirmLogoutSite(site);
            },
            onCheckCore: () => {
              this.checkCoreLatest();
            },
            onResetCore: () => {
              this.confirmResetCore();
            },
            onCheckApp: () => {
              this.checkAppUpdate();
            },
            onExportDiag: () => {
              this.exportDiagnostics();
            },
            onLoadHelp: () => {
              this.loadHelpRemote();
            },
            onCopy: (text: string) => {
              this.copyText(text);
            }
          })
          .width('100%')
          .height('100%')
        } else if (this.page === 'pan') {
          Column() {
            SubPageHeader({ title: '网盘', subtitle: '聚合网盘分享、磁力与种子任务', onBack: () => {
              this.onBackPress();
            } })
            Scroll() {
              Column({ space: 12 }) {
                this.panPage()
              }
              .width('100%')
              .padding({ left: 16, right: 16, top: 8, bottom: 24 })
            }
            .layoutWeight(1)
            .width('100%')
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.ds_page_bg'))
        } else if (this.page === 'media') {
          MediaToolsPage({
            files: this.fileItems,
            glassEnabled: this.glassEnabled,
            onBack: () => {
              this.onBackPress();
            }
          })
          .width('100%')
          .height('100%')
        } else {
          Column() {
            SubPageHeader({ title: '帮助与反馈', subtitle: '使用指南与常见问题', onBack: () => {
              this.onBackPress();
            } })
            Scroll() {
              Column({ space: 12 }) {
                this.helpPage()
              }
              .width('100%')
              .padding(16)
            }
            .layoutWeight(1)
            .width('100%')
            .scrollBar(BarState.Off)
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.ds_page_bg'))
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Transparent)

      if (this.selectedTaskId.length === 0 && this.optionCard < 0 &&
        !(this.page === 'tasks' && this.taskSelectMode) &&
        !(this.page === 'files' && this.fileSelectMode) &&
        this.expandedFilePath.length === 0 &&
        (this.page === 'home' || this.page === 'tasks' || this.page === 'files' ||
        (this.page === 'settings' && this.settingsSection.length === 0))) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column() {
            if (this.page !== 'tasks' &&
              (this.activeTab() === 'files' || this.activeTab() === 'me') && this.hasRunningTransfer()) {
              MiniTaskBar({
                tasks: this.tasks,
                panTasks: this.panTasks,
                glassEnabled: this.glassEnabled,
                onOpenTasks: () => {
                  this.goTab('tasks');
                },
                onPause: () => {
                  if (this.busy) {
                    this.pauseTask();
                  }
                }
              })
                .margin({ left: 16, right: 16, bottom: 8 })
            }
            BottomNav({
              active: this.activeTab(),
              glassEnabled: this.glassEnabled,
              hasActiveTask: this.hasRunningTransfer(),
              onSelect: (key: string) => {
                this.goTab(key);
              }
            })
              .margin({ left: 16, right: 16, bottom: 6 })
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
      }

      if (this.drawerOpen) {
        Row() {
          this.drawer()
          Row()
            .layoutWeight(1)
            .height('100%')
            .onClick(() => {
              this.drawerOpen = false;
            })
        }
        .width('100%')
        .height('100%')
      }

      if (this.playingUri.length > 0) {
        Column({ space: 14 }) {
          Row({ space: 8 }) {
            Text(this.playingTitle)
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(Color.White)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text('关闭')
              .fontSize(13)
              .fontColor(Color.White)
              .textAlign(TextAlign.Center)
              .width(56)
            .height(38)
            .borderRadius(19)
            .backgroundColor('#26FFFFFF')
            .onClick(() => {
              this.playingUri = '';
              this.playingTitle = '';
            })
            .accessibilityText('关闭播放')
          }
          .width('100%')
          Video({ src: this.playingUri })
            .width('100%')
            .layoutWeight(1)
            .controls(true)
            .autoPlay(true)
            .objectFit(ImageFit.Contain)
            .backgroundColor(Color.Black)
        }
        .width('100%')
        .height('100%')
        .padding({ left: 18, right: 18, top: 58, bottom: 30 })
        .backgroundColor('#111216')
      }

      if (this.optionCard >= 0 && this.optionCard < this.cards.length) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor($r('app.color.ds_scrim'))
            .opacity(0.32)
            .onClick(() => {
              this.optionCard = -1;
            })
          Column({ space: 12 }) {
            Row() {
              Text('清晰度与格式')
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Blank()
              Text('完成')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_primary'))
                .padding({ left: 14, top: 8, bottom: 8 })
                .onClick(() => {
                  this.optionCard = -1;
                })
            }
            .width('100%')
            Scroll() {
              Column({ space: 4 }) {
                ForEach(this.cards[this.optionCard].options ?? [], (opt: OptionItem, idx: number) => {
                  Row({ space: 10 }) {
                    Text(formatOptionLabel(opt, idx))
                      .fontSize(14)
                      .fontWeight((this.selIndices[this.optionCard] ?? 0) === idx ?
                        FontWeight.Bold : FontWeight.Regular)
                      .fontColor((this.selIndices[this.optionCard] ?? 0) === idx ?
                        $r('app.color.ds_primary_text') : $r('app.color.ds_text_primary'))
                      .layoutWeight(1)
                      .maxLines(2)
                    if ((this.selIndices[this.optionCard] ?? 0) === idx) {
                      AppIcon({ name: 'check', glyphSize: 17, tint: $r('app.color.ds_primary') })
                    }
                  }
                  .width('100%')
                  .constraintSize({ minHeight: 52 })
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .borderRadius(14)
                  .backgroundColor((this.selIndices[this.optionCard] ?? 0) === idx ?
                    $r('app.color.ds_selected_bg') : Color.Transparent)
                  .onClick(() => {
                    this.selectOption(this.optionCard, idx);
                    this.optionCard = -1;
                  })
                  .accessibilityText(formatOptionLabel(opt, idx) +
                    ((this.selIndices[this.optionCard] ?? 0) === idx ? '，已选中' : ''))
                }, (opt: OptionItem, idx: number) => (opt.choice ?? opt.label ?? idx.toString()) + '_' + idx.toString())
              }
              .width('100%')
            }
            .width('100%')
            .constraintSize({ maxHeight: 520 })
            .scrollBar(BarState.Off)
            .edgeEffect(EdgeEffect.Spring)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 22, bottom: 30 })
          .backgroundColor($r('app.color.ds_card_bg'))
          .borderRadius({ topLeft: 28, topRight: 28 })
        }
        .width('100%')
        .height('100%')
      }

      if (this.galleryOpen) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('选择图片（' + this.galleryPicked.length.toString() + '/' +
                (this.cards[this.galleryCard]?.vd_gallery?.length ?? 0).toString() + '）')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
                .width('100%')
              Text('点缩略图切换选择；序号从 1 开始传给下载引擎，实况图会按原版规则一并处理。')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
            }
            .layoutWeight(1)
            Button('关闭')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.closeGallery();
              })
          }
          .width('100%')
          List({ space: 8 }) {
            ForEach(this.cards[this.galleryCard]?.vd_gallery ?? [], (item: GalleryImage, index: number) => {
              ListItem() {
                Row({ space: 8 }) {
                  Checkbox()
                    .select(this.galleryPicked.indexOf(index) >= 0)
                    .selectedColor($r('app.color.ds_primary'))
                    .width(22)
                    .height(22)
                    .onChange((value: boolean) => {
                      if (value !== (this.galleryPicked.indexOf(index) >= 0)) {
                        this.toggleGalleryImage(index);
                      }
                    })
                  Image(item.thumb)
                    .width(64)
                    .height(64)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(8)
                    .backgroundColor($r('app.color.ds_chip_bg'))
                    .accessibilityText('第 ' + (index + 1).toString() + ' 张图片' +
                      (this.galleryPicked.indexOf(index) >= 0 ? '，已选择' : '，未选择'))
                  Column({ space: 3 }) {
                    Text('第 ' + (index + 1).toString() + ' 张' + (item.live ? ' · 实况' : ''))
                      .fontSize(13)
                      .fontColor($r('app.color.ds_text_primary'))
                      .width('100%')
                    Text((item.width > 0 && item.height > 0 ? (item.width.toString() + '×' + item.height.toString() + ' · ') : '') +
                      item.ext.toUpperCase())
                      .fontSize(11)
                      .fontColor($r('app.color.ds_text_muted'))
                      .width('100%')
                  }
                  .layoutWeight(1)
                }
                .width('100%')
                .padding(8)
                .borderRadius(12)
                .backgroundColor(this.galleryPicked.indexOf(index) >= 0 ?
                  $r('app.color.ds_selected_bg') : $r('app.color.ds_card_bg'))
                .onClick(() => {
                  this.toggleGalleryImage(index);
                })
              }
            }, (item: GalleryImage, index: number) => index.toString() + '|' + item.url)
          }
          .width('100%')
          .layoutWeight(1)
          Row({ space: 8 }) {
            Button('全选')
              .height(36)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.setGalleryAll(true);
              })
            Button('全不选')
              .height(36)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.setGalleryAll(false);
              })
            Button('确定选择')
              .height(36)
              .fontSize(13)
              .layoutWeight(1)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.confirmGallery();
              })
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 64, bottom: 16 })
        .backgroundColor($r('app.color.ds_page_bg'))
      }

      if (this.collectionOpen) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(this.collectionTitle)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
                .width('100%')
                .maxLines(2)
              Text(this.collectionSummaryText())
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
            }
            .layoutWeight(1)
            Button('关闭')
              .height(34)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.collectionOpen = false;
                this.collectionPosts = null;
                this.collectionSource = '';
                this.collectionKey = '';
                this.collectionNote = '';
                this.collectionLoading = false;
              })
          }
          .width('100%')
          List({ space: 8 }) {
            ForEach(this.collectionEntries, (entry: CollectionEntry, idx: number) => {
              ListItem() {
                Row({ space: 8 }) {
                  Checkbox()
                    .select(this.isEntrySelected(idx))
                    .selectedColor($r('app.color.ds_primary'))
                    .width(22)
                    .height(22)
                    .onChange((value: boolean) => {
                      if (value !== this.isEntrySelected(idx)) {
                        this.toggleEntry(idx);
                      }
                    })
                  Column({ space: 3 }) {
                    Text((idx + 1) + '. ' + (entry.title ?? '未命名') +
                      ((idx === this.collectionCurrent) ? '（当前）' : ''))
                      .fontSize(13)
                      .fontColor($r('app.color.ds_text_primary'))
                      .width('100%')
                      .maxLines(2)
                    Text((entry.duration ?? 0) > 0 ? this.formatDuration(entry.duration ?? 0) : '时长未知')
                      .fontSize(11)
                      .fontColor($r('app.color.ds_text_muted'))
                      .width('100%')
                  }
                  .layoutWeight(1)
                  Button('解析')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor($r('app.color.ds_button'))
                    .fontColor($r('app.color.ds_on_primary'))
                    .onClick(() => {
                      this.pickCollectionEntry(entry);
                    })
                }
                .width('100%')
                .padding(12)
                .borderRadius(12)
                .backgroundColor($r('app.color.ds_card_bg'))
              }
            }, (entry: CollectionEntry, idx: number) => (entry.url ?? '') + idx)
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
          Row({ space: 8 }) {
            Button('全选')
              .height(36)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.selectAllEntries();
              })
            Button('取消全选')
              .height(36)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.clearSelectedEntries();
              })
            Button('加入队列（' + this.collectionSelected.length.toString() + '）')
              .height(36)
              .fontSize(12)
              .layoutWeight(1)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .enabled(this.collectionSelected.length > 0 && !this.parsing)
              .onClick(() => {
                this.enqueueSelectedEntries();
              })
          }
          .width('100%')
          if (this.collectionNote.length > 0) {
            Text(this.collectionNote)
              .fontSize(12)
              .fontColor($r('app.color.ds_text_tertiary'))
              .width('100%')
          }
          if (this.collectionPosts !== null && (this.collectionPosts.next ?? 0) > 0 &&
            this.collectionKey.length > 0 && this.collectionSource.length > 0) {
            Button(this.collectionLoading ? '正在加载更多…' : '加载更多')
              .height(40)
              .fontSize(13)
              .width('100%')
              .backgroundColor(this.collectionLoading ? $r('app.color.ds_disabled_bg') : $r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .enabled(!this.collectionLoading)
              .onClick(() => {
                this.loadMorePlaylist();
              })
          }
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 64, bottom: 16 })
        .backgroundColor($r('app.color.ds_page_bg'))
      }

      if (this.panWebOpen) {
        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text(this.webOverlayTitle())
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
                .width('100%')
              Text(this.panWebUrl)
                .fontSize(10)
                .fontColor($r('app.color.ds_text_muted'))
                .width('100%')
                .maxLines(1)
            }
            .layoutWeight(1)
            if (this.panWebKind.indexOf('site:') === 0) {
              Button('保存登录')
                .height(32)
                .fontSize(12)
                .backgroundColor($r('app.color.ds_button'))
                .fontColor($r('app.color.ds_on_primary'))
                .onClick(() => {
                  this.saveSiteCookiesFromWeb();
                })
            }
            Button('关闭')
              .height(32)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.closePanWeb();
              })
          }
          .width('100%')
          if (this.panWebMsg.length > 0) {
            Text(this.panWebMsg)
              .fontSize(11)
              .fontColor($r('app.color.ds_warning_text'))
              .width('100%')
          }
          Web({ src: this.panWebUrl, controller: this.loginWeb })
            .width('100%')
            .layoutWeight(1)
            .javaScriptAccess(true)
            .domStorageAccess(true)
            .fileAccess(false)
            .onLoadIntercept((event) => {
              const target = event.data.getRequestUrl();
              if (!this.isWebHostAllowed(target, this.panWebKind)) {
                this.panWebMsg = '已阻止跳转到非平台页面：' + target;
                return true;
              }
              return false;
            })
            .onErrorReceive((event) => {
              if (event.request.isMainFrame()) {
                this.panWebMsg = '页面加载失败，请检查网络后重试';
              }
            })
            .onPageEnd((event) => {
              if (this.panWebKind !== 'pikpak' && this.isWebHostAllowed(event.url, this.panWebKind)) {
                this.panWebMsg = '';
              }
            })
        }
        .width('100%')
        .height('100%')
        .padding({ left: 12, right: 12, top: 56, bottom: 12 })
        .backgroundColor($r('app.color.ds_page_bg'))
      }

      if (this.commentsOpen) {
        Column({ space: 10 }) {
          Row({ space: 8 }) {
            Column({ space: 2 }) {
              Text('评论获取与导出')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
                .width('100%')
              Text(this.commentsTitle)
                .fontSize(10)
                .fontColor($r('app.color.ds_text_muted'))
                .width('100%')
                .maxLines(1)
            }
            .layoutWeight(1)
            Button(this.commentsBusy ? '取消获取' : '关闭')
              .height(32)
              .fontSize(12)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                if (this.commentsBusy) {
                  this.cancelComments();
                } else {
                  this.closeComments();
                }
              })
          }
          .width('100%')
          Text('排序')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_secondary'))
            .width('100%')
          Row({ space: 6 }) {
            Text('热门（神评优先）')
              .fontSize(12)
              .fontColor(this.commentsSort === 'hot' ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.commentsSort === 'hot' ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .onClick(() => {
                this.commentsSort = 'hot';
              })
            Text('最新')
              .fontSize(12)
              .fontColor(this.commentsSort === 'time' ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_secondary'))
              .backgroundColor(this.commentsSort === 'time' ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
              .borderRadius(8)
              .padding({ left: 10, right: 10, top: 6, bottom: 6 })
              .onClick(() => {
                this.commentsSort = 'time';
              })
          }
          .width('100%')
          Row({ space: 8 }) {
            Text('主评论上限')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
            Select([{ value: '50' }, { value: '100' }, { value: '200' }, { value: '500' }])
              .selected(this.commentsMax === 50 ? 0 : (this.commentsMax === 100 ? 1 : (this.commentsMax === 200 ? 2 : 3)))
              .value(this.commentsMax.toString())
              .font({ size: 12 })
              .onSelect((index: number) => {
                const vals: number[] = [50, 100, 200, 500];
                if (index >= 0 && index < vals.length) {
                  this.commentsMax = vals[index];
                }
              })
            Text('导出格式')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
            Select([{ value: '网页 HTML' }, { value: 'Excel' }, { value: 'CSV' }])
              .selected(this.commentsFormat === 'html' ? 0 : (this.commentsFormat === 'xlsx' ? 1 : 2))
              .value(this.commentsFormat === 'html' ? '网页 HTML' : (this.commentsFormat === 'xlsx' ? 'Excel' : 'CSV'))
              .font({ size: 12 })
              .onSelect((index: number) => {
                this.commentsFormat = index === 0 ? 'html' : (index === 1 ? 'xlsx' : 'csv');
              })
          }
          .width('100%')
          Row({ space: 6 }) {
            Text('包含回复')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.commentsSubMode === 'limit' })
              .selectedColor($r('app.color.ds_primary'))
              .switchPointColor($r('app.color.ds_on_primary'))
              .onChange((isOn: boolean) => {
                this.commentsSubMode = isOn ? 'limit' : 'none';
              })
            Text('下载图片')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
            Toggle({ type: ToggleType.Switch, isOn: this.commentsImages })
              .selectedColor($r('app.color.ds_primary'))
              .switchPointColor($r('app.color.ds_on_primary'))
              .onChange((isOn: boolean) => {
                this.commentsImages = isOn;
              })
            Text('头像')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
            Toggle({ type: ToggleType.Switch, isOn: this.commentsAvatars })
              .selectedColor($r('app.color.ds_primary'))
              .switchPointColor($r('app.color.ds_on_primary'))
              .onChange((isOn: boolean) => {
                this.commentsAvatars = isOn;
              })
          }
          .width('100%')
          Button(this.commentsBusy ? '正在获取…' : '开始获取评论')
            .height(38)
            .fontSize(13)
            .width('100%')
            .backgroundColor($r('app.color.ds_button'))
            .fontColor($r('app.color.ds_on_primary'))
            .enabled(!this.commentsBusy)
            .onClick(() => {
              this.startCommentsFetch();
            })
          if (this.commentsProgress.length > 0) {
            Text('进度：' + this.commentsProgress)
              .fontSize(11)
              .fontColor($r('app.color.ds_primary_text'))
              .width('100%')
          }
          if (this.commentsMsg.length > 0) {
            Text(this.commentsMsg)
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .width('100%')
          }
          if (this.commentsNeedLogin) {
            Button('前往 B站登录 / 重新授权')
              .height(32)
              .fontSize(12)
              .width('100%')
              .backgroundColor($r('app.color.ds_selected_bg'))
              .fontColor($r('app.color.ds_primary_text'))
              .onClick(() => {
                this.closeComments();
                this.page = 'settings';
              })
          }
          Scroll() {
            Column({ space: 6 }) {
              ForEach(this.commentsFiles, (f: CommentFileItem) => {
                Row({ space: 8 }) {
                  Column({ space: 2 }) {
                    Text(f.label)
                      .fontSize(12)
                      .fontColor($r('app.color.ds_text_primary'))
                      .width('100%')
                    Text(f.path)
                      .fontSize(10)
                      .fontColor($r('app.color.ds_text_muted'))
                      .width('100%')
                      .maxLines(1)
                  }
                  .layoutWeight(1)
                  Button('导出')
                    .height(30)
                    .fontSize(11)
                    .backgroundColor($r('app.color.ds_selected_bg'))
                    .fontColor($r('app.color.ds_primary_text'))
                    .onClick(() => {
                      this.saveCommentFile(f);
                    })
                }
                .width('100%')
                .padding(8)
                .borderRadius(8)
                .backgroundColor($r('app.color.ds_chip_bg'))
              }, (f: CommentFileItem) => f.format)
            }
            .width('100%')
          }
          .layoutWeight(1)
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .padding({ left: 16, right: 16, top: 64, bottom: 16 })
        .backgroundColor($r('app.color.ds_page_bg'))
      }

      if (this.panTokenOpen) {
        Column({ space: 10 }) {
          Text('手动粘贴 ' + this.panTokenProviderName + ' 登录凭证')
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .width('100%')
          Text(this.panTokenMsg)
            .fontSize(11)
            .fontColor($r('app.color.ds_text_secondary'))
            .width('100%')
          TextInput({ text: this.panTokenInput, placeholder: 'Cookie / 凭证' })
            .height(44)
            .fontSize(12)
            .backgroundColor($r('app.color.ds_input_bg'))
            .fontColor($r('app.color.ds_text_primary'))
            .onChange((value: string) => {
              this.panTokenInput = value;
            })
          Row({ space: 8 }) {
            Button('取消')
              .height(38)
              .fontSize(12)
              .layoutWeight(1)
              .backgroundColor($r('app.color.ds_chip_bg'))
              .fontColor($r('app.color.ds_text_secondary'))
              .onClick(() => {
                this.panTokenOpen = false;
                this.panTokenInput = '';
              })
            Button('提交凭证')
              .height(38)
              .fontSize(12)
              .layoutWeight(1)
              .backgroundColor($r('app.color.ds_button'))
              .fontColor($r('app.color.ds_on_primary'))
              .onClick(() => {
                this.submitPanToken();
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .margin({ top: 120 })
        .borderRadius(12)
        .backgroundColor($r('app.color.ds_card_bg'))
      }

    }
    .width('100%')
    .height('100%')
    .backgroundColor(themePageBg(this.themeMode))
  }
}
