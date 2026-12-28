import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import pan from 'libpanl6napi.so';

const MEGA_LINK: string = 'https://mega.nz/file/2IBEFaqT#cC8wP0RewD4PnZhNz_geTYd7rWeI0NcglmKCvNwvZ4w';
const EXPECTED_NAME: string = 'Kotkin_Stalin-Stiven-Kotkin-_2_Stalin-Tom-2-V-predchuvstvii-Gitlera-1929-1941.826349.fb2.epub';
const EXPECTED_SIZE: number = 6423678;
const EXPECTED_SHA256: string = 'bd4effafd253e6760a553c3db36145fd276838f19fd08121763ba9df0be37acd';
const SPEED_LIMIT_KB: number = 256;

interface Extra {
  key?: string;
  kind?: string;
  sub?: string;
}

interface ShareLink {
  provider: string;
  providerName: string;
  url: string;
  id: string;
  pwd: string;
  extra?: Extra;
}

interface Entry {
  id: string;
  name: string;
  isDir: boolean;
  size: number;
  path: string;
  modTime: number;
}

interface TaskView {
  batchId: string;
  batchSize: number;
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
  code: string;
  speed: number;
  eta: number;
  conns: number;
  createdAt: number;
  finishedAt: number;
  retryAt: number;
  verified: string;
  files: Object[];
}

interface ProgressItem {
  id: string;
  downloaded: number;
  size: number;
  speed: number;
  eta: number;
  conns: number;
  phase: string;
}

interface WireMessage {
  id?: number;
  method?: string;
  result?: Object;
  error?: string;
  code?: string;
  event?: string;
  data?: Object;
}

interface WireRequest {
  id: number;
  method: string;
  params: Object;
}

interface DetectResult {
  shares: ShareLink[];
  direct: Object[];
  unknown: string[];
}

interface OpenResult {
  sessionId: string;
  provider: string;
  providerName: string;
  title: string;
  entries: Entry[];
  needPassword: boolean;
  downloadNote: string;
}

interface AddTasksResult {
  added: TaskView[];
  errors: Object[];
}

interface Settings {
  downloadDir: string;
  maxConcurrent: number;
  connsPerTask: number;
  speedLimitKB: number;
  maxAutoRetries: number;
  clipboardWatch: boolean;
  proxy: string;
  closeAction: string;
  theme: string;
}

interface DetectParams {
  text: string;
}

interface OpenShareParams {
  link: ShareLink;
  pwd: string;
}

interface ListDirParams {
  sessionId: string;
  dirId: string;
}

interface AddTasksParams {
  sessionId: string;
  entries: Entry[];
  saveDir: string;
}

interface IdParams {
  id: string;
}

interface RemoveManyParams {
  ids: string[];
  deleteFile: boolean;
}

interface SettingsParams {
  settings: Settings;
}

interface ReadyData {
  version: string;
}

interface TasksData {
  updated?: TaskView[] | null;
  removed?: string[] | null;
}

interface ProgressData {
  items?: ProgressItem[] | null;
  totalSpeed: number;
  running: number;
}

interface RemoveReport {
  deleted: number;
  kept: number;
  missing: number;
  failed: number;
  items: RemovalItem[];
}

interface RemovalItem {
  id: string;
  kind: string;
  index: number;
  status: string;
}

class Report {
  status: string = 'RUNNING';
  engineVersion: string = '';
  provider: string = '';
  libraryLoaded: boolean = false;
  originalProtocolReused: boolean = false;
  commandDispatchReused: boolean = false;
  shareDetected: boolean = false;
  listReused: boolean = false;
  progressReached: boolean = false;
  progressEvents: number = 0;
  pause: boolean = false;
  pausedDownloaded: number = 0;
  pausedStable: boolean = false;
  pausedPartialExists: boolean = false;
  resume: boolean = false;
  resumedDownloaded: number = 0;
  completed: boolean = false;
  downloaded: number = 0;
  verified: string = '';
  finalPath: string = '';
  fileSizeOnDisk: number = 0;
  sha256Actual: string = '';
  sha256Expected: string = EXPECTED_SHA256;
  partialAfterComplete: boolean = true;
  cancelProgress: boolean = false;
  cancelRemoved: boolean = false;
  cancelPartialGone: boolean = false;
  cancelFinalGone: boolean = false;
  errors: string[] = [];
}

@Entry
@Component
struct Index {
  @State output: string = 'RUNNING';
  @State summary: string = '准备运行真实 Mega 测试...';

  private busy: boolean = false;
  private inited: boolean = false;
  private seq: number = 0;
  private replies: Map<number, WireMessage> = new Map<number, WireMessage>();
  private tasks: Map<string, TaskView> = new Map<string, TaskView>();
  private progress: Map<string, ProgressItem> = new Map<string, ProgressItem>();
  private removedIds: string[] = [];
  private readySeen: boolean = false;
  private readyVersion: string = '';
  private engineError: string = '';
  private progressEvents: number = 0;
  private runRoot: string = '';

  aboutToAppear(): void {
    this.startRun();
  }

  aboutToDisappear(): void {
    this.stopEngine();
  }

  private startRun(): void {
    this.runAll();
  }

  private async runAll(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.output = 'RUNNING';
    this.summary = '运行中：真实 Mega 分享识别、下载、暂停恢复、取消清理';
    const report = new Report();
    try {
      await this.runProbe(report);
    } catch (e) {
      report.errors.push(String(e));
      if (this.runRoot.length > 0) {
        try {
          const logText = fs.readTextSync(this.runRoot + '/data/pan-native.log');
          report.errors.push('engineLogTail: ' + logText.slice(-1800));
        } catch (logErr) {
          report.errors.push('engineLogRead: ' + String(logErr));
        }
      }
    }
    this.stopEngine();
    report.status = report.errors.length === 0 ? 'PASS' : 'FAIL';
    report.progressEvents = this.progressEvents;
    const json = JSON.stringify(report);
    try {
      this.writeResult(json);
    } catch (e) {
      report.errors.push('writeResult: ' + String(e));
    }
    this.output = JSON.stringify(report, null, 2);
    this.summary = 'L6 ' + report.status;
    this.logResult(json);
    hilog.info(0x0000, 'PanL6', 'L6_STEP=finished status=%{public}s', report.status);
    this.busy = false;
  }

  private stopEngine(): void {
    if (!this.inited) {
      return;
    }
    this.inited = false;
    try {
      const err = pan.shutdown();
      if (err.length > 0) {
        hilog.error(0x0000, 'PanL6', 'L6_STEP=shutdown error=%{public}s', err);
      }
    } catch (e) {
      hilog.error(0x0000, 'PanL6', 'L6_STEP=shutdown exception=%{public}s', String(e));
    }
  }

  private writeResult(json: string): void {
    const ctx = getContext(this) as common.UIAbilityContext;
    const file = fs.openSync(ctx.filesDir + '/l6-result.json',
      fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    fs.writeSync(file.fd, json);
    fs.closeSync(file.fd);
  }

  private logResult(json: string): void {
    const chunk = 600;
    let idx = 0;
    let pos = 0;
    while (pos < json.length) {
      const part = json.substring(pos, pos + chunk);
      const name = 'L6_RESULT_' + idx.toString().padStart(3, '0');
      hilog.info(0x0000, 'PanL6', '%{public}s=%{public}s', name, part);
      idx++;
      pos += chunk;
    }
    hilog.info(0x0000, 'PanL6', 'L6_RESULT_END count=%{public}d', idx);
  }

  private step(text: string): void {
    hilog.info(0x0000, 'PanL6', 'L6_STEP=%{public}s', text);
  }

  private async runProbe(report: Report): Promise<void> {
    const ctx = getContext(this) as common.UIAbilityContext;
    const runDir = ctx.filesDir + '/l6-run-' + Date.now().toString();
    this.runRoot = runDir;
    const dataDir = runDir + '/data';
    const downloadsDir = runDir + '/downloads';
    const cancelDir = runDir + '/cancel';
    fs.mkdirSync(downloadsDir, true);
    fs.mkdirSync(cancelDir, true);

    const initErr = pan.init(dataDir, downloadsDir, 'l6-probe');
    if (initErr.length > 0) {
      throw new Error('PanInit: ' + initErr);
    }
    this.inited = true;
    report.libraryLoaded = true;
    report.originalProtocolReused = true;
    report.commandDispatchReused = true;
    this.step('PanInit ok; waiting ready');
    await this.waitFor((): boolean => this.readySeen, 'ready event', 20000);
    report.engineVersion = this.readyVersion;
    if (this.engineError.length > 0) {
      throw new Error('engine error: ' + this.engineError);
    }

    const settings = await this.call('getSettings', new Object(), 10000) as Settings;
    settings.downloadDir = downloadsDir;
    settings.maxConcurrent = 1;
    settings.connsPerTask = 1;
    settings.speedLimitKB = SPEED_LIMIT_KB;
    settings.maxAutoRetries = 0;
    settings.clipboardWatch = false;
    const sp: SettingsParams = { settings: settings };
    await this.call('saveSettings', sp, 10000);
    this.step('original settings saved speedLimitKB=' + SPEED_LIMIT_KB);

    const dp: DetectParams = { text: MEGA_LINK };
    const det = await this.call('detect', dp, 15000) as DetectResult;
    if (det.shares.length !== 1 || det.shares[0].provider !== 'mega') {
      throw new Error('detect did not return exactly one Mega share');
    }
    report.shareDetected = true;
    this.step('detect ok id=' + det.shares[0].id);

    const op: OpenShareParams = { link: det.shares[0], pwd: '' };
    const opened = await this.call('openShare', op, 30000) as OpenResult;
    report.provider = opened.provider;
    if (opened.provider !== 'mega' || opened.entries.length !== 1 ||
      opened.entries[0].isDir || opened.entries[0].size !== EXPECTED_SIZE) {
      throw new Error('openShare unexpected entries');
    }
    const entry = opened.entries[0];
    if (entry.name !== EXPECTED_NAME) {
      throw new Error('unexpected Mega filename: ' + entry.name);
    }
    this.step('openShare ok provider=' + opened.provider + ' size=' + entry.size);

    const lp: ListDirParams = { sessionId: opened.sessionId, dirId: '' };
    const listed = await this.call('listDir', lp, 30000) as Entry[];
    if (listed.length !== 1 || listed[0].size !== EXPECTED_SIZE || listed[0].name !== EXPECTED_NAME) {
      throw new Error('listDir unexpected result');
    }
    report.listReused = true;
    this.step('listDir ok count=' + listed.length);

    const ap: AddTasksParams = { sessionId: opened.sessionId, entries: [entry], saveDir: downloadsDir };
    const added = await this.call('addShareTasks', ap, 15000) as AddTasksResult;
    if (added.added.length !== 1) {
      throw new Error('addShareTasks returned no task');
    }
    const taskId = added.added[0].id;
    this.step('addShareTasks ok id=' + taskId);

    await this.waitFor((): boolean => {
      const p = this.progress.get(taskId);
      const s = this.taskStatus(taskId);
      return (p !== undefined && p.downloaded > 0 && p.speed > 0) ||
        s === 'failed' || s === 'completed';
    }, 'first progress', 60000);
    const firstTaskState = this.tasks.get(taskId);
    if (firstTaskState !== undefined && firstTaskState.status === 'failed') {
      throw new Error('download failed before progress: ' + firstTaskState.error +
        ' code=' + firstTaskState.code + ' phase=' + firstTaskState.phase);
    }
    report.progressReached = true;
    const firstProgress = this.progress.get(taskId);
    if (firstProgress === undefined) {
      throw new Error('progress missing');
    }
    this.step('progress ok downloaded=' + firstProgress.downloaded + ' speed=' + firstProgress.speed);

    await this.sleep(300);
    const pauseParams: IdParams = { id: taskId };
    await this.call('pause', pauseParams, 10000);
    await this.waitFor((): boolean => this.taskStatus(taskId) === 'paused', 'paused status', 15000);
    const pausedTask = this.tasks.get(taskId);
    if (pausedTask === undefined) {
      throw new Error('paused task missing');
    }
    report.pausedDownloaded = pausedTask.downloaded;
    report.pause = pausedTask.status === 'paused' && pausedTask.speed === 0;
    const partialPath = downloadsDir + '/' + entry.name + '.pandl';
    const finalPath = downloadsDir + '/' + entry.name;
    report.pausedPartialExists = this.exists(partialPath);
    await this.pumpFor(1500);
    const pausedAgain = this.tasks.get(taskId);
    if (pausedAgain !== undefined) {
      report.pausedStable = pausedAgain.status === 'paused' &&
        pausedAgain.downloaded === report.pausedDownloaded && pausedAgain.speed === 0;
    }
    if (!report.pause || !report.pausedStable || !report.pausedPartialExists) {
      throw new Error('pause check failed: pause=' + report.pause + ' stable=' + report.pausedStable +
        ' partial=' + report.pausedPartialExists);
    }
    this.step('pause ok downloaded=' + report.pausedDownloaded + ' partial=true');

    await this.call('resume', pauseParams, 10000);
    await this.waitFor((): boolean => this.taskStatus(taskId) === 'running', 'resumed status', 15000);
    await this.waitFor((): boolean => {
      const p = this.progress.get(taskId);
      return p !== undefined && p.downloaded >= report.pausedDownloaded + 32768;
    }, 'progress after resume', 30000);
    const resumedProgress = this.progress.get(taskId);
    if (resumedProgress === undefined) {
      throw new Error('resumed progress missing');
    }
    report.resumedDownloaded = resumedProgress.downloaded;
    report.resume = report.resumedDownloaded > report.pausedDownloaded;
    this.step('resume ok downloaded=' + report.resumedDownloaded);
    settings.speedLimitKB = 0;
    await this.call('saveSettings', sp, 10000);
    this.step('resume speed limit released');

    await this.waitFor((): boolean => {
      const s = this.taskStatus(taskId);
      return s === 'completed' || s === 'failed';
    }, 'download terminal state', 240000);
    const doneTask = this.tasks.get(taskId);
    if (doneTask === undefined) {
      throw new Error('finished task missing');
    }
    if (doneTask.status !== 'completed') {
      throw new Error('download ended status=' + doneTask.status + ' error=' + doneTask.error + ' code=' + doneTask.code);
    }
    report.completed = true;
    report.downloaded = doneTask.downloaded;
    report.verified = doneTask.verified;
    report.finalPath = doneTask.filePath;
    const stat = fs.statSync(finalPath);
    report.fileSizeOnDisk = stat.size;
    if (doneTask.downloaded !== EXPECTED_SIZE || stat.size !== EXPECTED_SIZE) {
      throw new Error('size mismatch downloaded=' + doneTask.downloaded + ' disk=' + stat.size);
    }
    if (doneTask.verified !== 'Mega MAC') {
      throw new Error('engine verify mismatch: ' + doneTask.verified);
    }
    const partialAfter = this.exists(partialPath);
    report.partialAfterComplete = partialAfter;
    if (partialAfter) {
      throw new Error('partial file still exists after completion');
    }
    report.sha256Actual = await this.sha256File(finalPath);
    if (report.sha256Actual !== EXPECTED_SHA256) {
      throw new Error('SHA-256 mismatch: ' + report.sha256Actual);
    }
    this.step('completed size=' + stat.size + ' sha256=' + report.sha256Actual);

    settings.speedLimitKB = SPEED_LIMIT_KB;
    await this.call('saveSettings', sp, 10000);
    const ap2: AddTasksParams = { sessionId: opened.sessionId, entries: [entry], saveDir: cancelDir };
    const added2 = await this.call('addShareTasks', ap2, 15000) as AddTasksResult;
    if (added2.added.length !== 1) {
      throw new Error('second addShareTasks returned no task');
    }
    const cancelId = added2.added[0].id;
    await this.waitFor((): boolean => {
      const p = this.progress.get(cancelId);
      return p !== undefined && p.downloaded > 0;
    }, 'cancel task progress', 60000);
    report.cancelProgress = true;
    this.step('cancel task progress ok id=' + cancelId);
    const cancelPartial = cancelDir + '/' + entry.name + '.pandl';
    const cancelFinal = cancelDir + '/' + entry.name;
    const rp: RemoveManyParams = { ids: [cancelId], deleteFile: true };
    const removed = await this.call('removeMany', rp, 30000) as RemoveReport;
    await this.waitFor((): boolean => this.removedIds.indexOf(cancelId) >= 0, 'cancel removed event', 15000);
    report.cancelRemoved = removed.deleted >= 1 && removed.failed === 0 &&
      removed.items.length > 0 && removed.items[0].status === 'deleted' &&
      this.removedIds.indexOf(cancelId) >= 0;
    const cancelFiles = fs.listFileSync(cancelDir);
    report.cancelPartialGone = cancelFiles.indexOf(entry.name + '.pandl') < 0 && !this.exists(cancelPartial);
    report.cancelFinalGone = cancelFiles.indexOf(entry.name) < 0 && !this.exists(cancelFinal);
    if (!report.cancelRemoved || !report.cancelPartialGone || !report.cancelFinalGone) {
      throw new Error('cancel cleanup failed: removed=' + report.cancelRemoved +
        ' partialGone=' + report.cancelPartialGone + ' finalGone=' + report.cancelFinalGone);
    }
    this.step('cancel cleanup ok partial=false final=false');

    this.stopEngine();
    this.step('all checks passed');
  }

  private taskStatus(id: string): string {
    const t = this.tasks.get(id);
    return t === undefined ? '' : t.status;
  }

  private exists(path: string): boolean {
    try {
      return fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  private consume(msg: WireMessage): void {
    if (msg.id !== undefined) {
      this.replies.set(msg.id, msg);
      return;
    }
    if (msg.event === undefined) {
      return;
    }
    if (msg.event === 'ready' && msg.data !== undefined) {
      const data = msg.data as ReadyData;
      this.readySeen = true;
      this.readyVersion = data.version;
      return;
    }
    if ((msg.event === 'error' || msg.event === 'fatal') && msg.data !== undefined) {
      this.engineError = JSON.stringify(msg.data);
      return;
    }
    if (msg.event === 'tasks' && msg.data !== undefined) {
      const data = msg.data as TasksData;
      if (data.updated !== undefined && data.updated !== null) {
        for (const t of data.updated) {
          this.tasks.set(t.id, t);
        }
      }
      if (data.removed !== undefined && data.removed !== null) {
        for (const id of data.removed) {
          this.removedIds.push(id);
        }
      }
      return;
    }
    if (msg.event === 'progress' && msg.data !== undefined) {
      const data = msg.data as ProgressData;
      this.progressEvents++;
      if (data.items !== undefined && data.items !== null) {
        for (const item of data.items) {
          this.progress.set(item.id, item);
        }
      }
    }
  }

  private async pump(): Promise<void> {
    for (let i = 0; i < 200; i++) {
      const raw = pan.pollEvents();
      if (raw.length === 0) {
        break;
      }
      const lines = raw.split('\n');
      for (const line of lines) {
        if (line.length > 0) {
          const msg = JSON.parse(line) as WireMessage;
          this.consume(msg);
        }
      }
    }
  }

  private sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void) => {
      setTimeout(() => {
        resolve();
      }, ms);
    });
  }

  private async pumpFor(ms: number): Promise<void> {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      await this.pump();
      await this.sleep(50);
    }
  }

  private async waitFor(cond: () => boolean, label: string, timeoutMs: number): Promise<void> {
    const end = Date.now() + timeoutMs;
    while (Date.now() < end) {
      await this.pump();
      if (cond()) {
        return;
      }
      if (this.engineError.length > 0) {
        throw new Error('engine error while waiting ' + label + ': ' + this.engineError);
      }
      await this.sleep(50);
    }
    throw new Error('timeout waiting ' + label);
  }

  private async call(method: string, params: Object, timeoutMs: number): Promise<Object> {
    this.seq++;
    const id = this.seq;
    const req: WireRequest = { id: id, method: method, params: params };
    const err = pan.invoke(JSON.stringify(req));
    if (err.length > 0) {
      throw new Error(method + ' invoke error: ' + err);
    }
    const end = Date.now() + timeoutMs;
    while (Date.now() < end) {
      await this.pump();
      const reply = this.replies.get(id);
      if (reply !== undefined) {
        this.replies.delete(id);
        if (reply.error !== undefined && reply.error.length > 0) {
          throw new Error(method + ' reply error: ' + reply.error);
        }
        return reply.result !== undefined && reply.result !== null ? reply.result : new Object();
      }
      await this.sleep(25);
    }
    throw new Error('timeout waiting reply for ' + method);
  }

  private async sha256File(path: string): Promise<string> {
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const md = cryptoFramework.createMd('SHA256');
      const buf = new ArrayBuffer(65536);
      while (true) {
        const n = fs.readSync(file.fd, buf);
        if (n <= 0) {
          break;
        }
        await md.update({ data: new Uint8Array(buf, 0, n) });
      }
      const out = await md.digest();
      let hex = '';
      for (let i = 0; i < out.data.length; i++) {
        const v = out.data[i];
        hex += (v < 16 ? '0' : '') + v.toString(16);
      }
      return hex;
    } finally {
      fs.closeSync(file);
    }
  }

  build() {
    Scroll() {
      Column({ space: 10 }) {
        Text(this.summary)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .width('100%')
        Button('重新运行 L6')
          .enabled(!this.busy)
          .onClick(() => {
            this.startRun();
          })
        Text(this.output)
          .fontSize(11)
          .width('100%')
          .padding(8)
      }
      .width('100%')
      .padding(12)
    }
    .width('100%')
    .height('100%')
  }
}
