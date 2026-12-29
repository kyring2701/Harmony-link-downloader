import { CAPABILITIES_JSON } from '../generated/Capabilities';

export interface CapabilityFlags {
  interface: boolean;
  dependencies: boolean;
  ohosExecutable: boolean;
  clientIntegrated: boolean;
  allowed: boolean;
  methods?: string[];
  optional?: boolean;
  degrade?: string;
}

export interface ProviderDescriptor {
  id: string;
  name: string;
  iconFallback: string;
  loginMethods: string[];
  directory: boolean;
  batch: boolean;
  resume: boolean;
  share: boolean;
  minEngineVersion: string;
  deferred: boolean;
  deferReason: string;
  allowed: boolean;
  autoOpen: boolean;
}

export interface SettingDescriptor {
  id: string;
  type: string;
  default: string | number | boolean;
  options?: (string | number)[];
  min?: number;
  max?: number;
  capability: string;
  label: string;
}

export interface GoExtension {
  name: string;
  optional: boolean;
  required: string[];
  degrade: string;
}

export interface EngineDescriptor {
  protocol: string;
  available: boolean;
  methods: string[];
  protocolVersion?: string;
  capabilityApi?: boolean;
  baselineMethods?: string[];
  extensions?: GoExtension[];
  capabilities: Record<string, CapabilityFlags>;
  whitelist?: string[];
  rpcWhitelist?: string[];
  providers?: string[];
  deferredProviders?: string[];
}

export interface CapabilityManifest {
  schemaVersion: number;
  generatedBy: string;
  engines: Record<string, EngineDescriptor>;
  providers: ProviderDescriptor[];
  settings: SettingDescriptor[];
  upstream?: Record<string, string>;
}

/** 运行时版本化能力快照（协议 ohos-bridge-v1）；失败时回退到编译期 Capabilities。 */
export interface RuntimeCapabilitySnapshot {
  schemaVersion: number;
  protocol: string;
  source: string;
  coreVersion: string;
  call: string[];
  rpc: string[];
  parseParams: string[];
  downloadParams: string[];
  resume: Record<string, boolean>;
  clip: Record<string, Object>;
  loginSites: Object[];
  loginSitesSource: string;
}

function stringList(v: Object | null | undefined): string[] | null {
  if (!Array.isArray(v)) {
    return null;
  }
  const arr = v as Object[];
  const out: string[] = [];
  for (let i = 0; i < arr.length; i++) {
    if (typeof arr[i] !== 'string') {
      return null;
    }
    out.push(arr[i] as string);
  }
  return out;
}

function objectOrEmpty(v: Object | null | undefined): Record<string, Object> {
  if (v === null || v === undefined || typeof v !== 'object' || Array.isArray(v)) {
    return {};
  }
  return v as Record<string, Object>;
}

function boolMap(v: Object | null | undefined): Record<string, boolean> {
  const out: Record<string, boolean> = {};
  const obj = objectOrEmpty(v);
  const keys = Object.keys(obj);
  for (let i = 0; i < keys.length; i++) {
    if (typeof obj[keys[i]] === 'boolean') {
      out[keys[i]] = obj[keys[i]] as boolean;
    }
  }
  return out;
}

function emptyFlags(): CapabilityFlags {
  return {
    interface: false, dependencies: false, ohosExecutable: false,
    clientIntegrated: false, allowed: false
  };
}

/**
 * 静态能力清单（构建期生成）+ 轻量运行时判断。
 * 不初始化引擎、不轮询；仅当桥接已 ready 且契约/依赖等五维均满足时才允许开放。
 */
export class Capabilities {
  private static cached: CapabilityManifest | null = null;
  private static runtimeSnapshot: RuntimeCapabilitySnapshot | null = null;

  static manifest(): CapabilityManifest {
    if (Capabilities.cached === null) {
      Capabilities.cached = JSON.parse(CAPABILITIES_JSON) as CapabilityManifest;
    }
    return Capabilities.cached;
  }

  static engine(id: string): EngineDescriptor | null {
    const m = Capabilities.manifest();
    const e = m.engines[id];
    return e === undefined ? null : e;
  }

  /** 能力判断统一入口：未知/缺字段一律保守为 false，不因未知可选字段崩溃。 */
  static capability(engineId: string, capabilityId: string): CapabilityFlags {
    const e = Capabilities.engine(engineId);
    if (e === null) {
      return emptyFlags();
    }
    const c = e.capabilities[capabilityId];
    if (c === undefined) {
      return emptyFlags();
    }
    return c;
  }

  static capabilityAllowed(engineId: string, capabilityId: string): boolean {
    const c = Capabilities.capability(engineId, capabilityId);
    return c.interface && c.dependencies && c.ohosExecutable && c.clientIntegrated && c.allowed;
  }

  static pythonReady(bridgeReady: boolean, initError: string): boolean {
    const e = Capabilities.engine('python');
    return e !== null && e.available && bridgeReady && initError.length === 0;
  }

  static pythonWhitelisted(name: string): boolean {
    const e = Capabilities.engine('python');
    return e !== null && e.methods.indexOf(name) >= 0 && e.capabilities['parse'] !== undefined;
  }

  static goCommandSupported(command: string, runtimeMethods: string[] | null): boolean {
    const e = Capabilities.engine('go');
    if (e === null || !e.available) {
      return false;
    }
    if (runtimeMethods === null) {
      // 旧引擎没有能力接口：只承认 protocol.json 基线命令，扩展命令默认不开放。
      return e.baselineMethods !== undefined && e.baselineMethods.indexOf(command) >= 0;
    }
    return runtimeMethods.indexOf(command) >= 0;
  }

  static goAvailable(version: string, runtimeMethods: string[] | null): boolean {
    const e = Capabilities.engine('go');
    return e !== null && e.available && version.length > 0 &&
      Capabilities.goCommandSupported('ping', runtimeMethods);
  }

  static provider(id: string): ProviderDescriptor | null {
    const list = Capabilities.manifest().providers;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        return list[i];
      }
    }
    return null;
  }

  /** 同协议新增 Provider 只有出现在显式允许清单才自动开放；未知/暂缓一律关闭。 */
  static providerAllowed(id: string): boolean {
    const p = Capabilities.provider(id);
    return p !== null && p.allowed && !p.deferred;
  }

  static providerLoginMethodAllowed(id: string, method: string): boolean {
    const p = Capabilities.provider(id);
    return p !== null && p.allowed && !p.deferred && p.loginMethods.indexOf(method) >= 0;
  }

  static setting(id: string): SettingDescriptor | null {
    const list = Capabilities.manifest().settings;
    for (let i = 0; i < list.length; i++) {
      if (list[i].id === id) {
        return list[i];
      }
    }
    return null;
  }

  /** 轻量设置校验：布尔/枚举/数值/文本 + 范围/选项 + 能力条件。 */
  static settingAccepts(id: string, value: string | number | boolean): boolean {
    const d = Capabilities.setting(id);
    if (d === null) {
      return false;
    }
    const e = d.capability.indexOf('.');
    if (e > 0) {
      const engineId = d.capability.substring(0, e);
      const capId = d.capability.substring(e + 1);
      const c = Capabilities.capability(engineId, capId);
      if (!(c.interface && c.dependencies && c.ohosExecutable && c.clientIntegrated && c.allowed)) {
        return false;
      }
    } else if (!Capabilities.capabilityAllowed('python', 'dynamicRateLimit') &&
      !Capabilities.capabilityAllowed('go', 'dynamicRateLimit') && d.capability === 'dynamicRateLimit') {
      return false;
    }
    if (d.type === 'boolean') {
      return typeof value === 'boolean';
    }
    if (d.type === 'number') {
      if (typeof value !== 'number') {
        return false;
      }
      const n = value as number;
      if (d.options !== undefined && d.options.indexOf(n) < 0) {
        return false;
      }
      if (d.min !== undefined && n < d.min) {
        return false;
      }
      if (d.max !== undefined && n > d.max) {
        return false;
      }
      return true;
    }
    if (d.type === 'enum') {
      return typeof value === 'string' && d.options !== undefined && d.options.indexOf(value) >= 0;
    }
    if (d.type === 'text') {
      return typeof value === 'string';
    }
    return false;
  }

  /** 设置项是否可用：描述存在且其能力五维全部满足。动态 UI 只展示可用项。 */
  static settingAvailable(id: string): boolean {
    const d = Capabilities.setting(id);
    if (d === null) {
      return false;
    }
    const e = d.capability.indexOf('.');
    if (e > 0) {
      return Capabilities.capabilityAllowed(d.capability.substring(0, e), d.capability.substring(e + 1));
    }
    if (d.capability === 'local') {
      return true;
    }
    return Capabilities.capabilityAllowed('python', d.capability) ||
      Capabilities.capabilityAllowed('go', d.capability);
  }

  /** 动态选项来自能力清单，平台策略只决定是否展示；禁用/未知设置返回空数组。 */
  static settingOptions(id: string): (string | number)[] {
    if (!Capabilities.settingAvailable(id)) {
      return [];
    }
    const d = Capabilities.setting(id);
    if (d === null || d.options === undefined) {
      return [];
    }
    return d.options.slice();
  }

  static settingLabel(id: string): string {
    const d = Capabilities.setting(id);
    return d === null ? '' : d.label;
  }

  static settingDefault(id: string): string | number | boolean | null {
    const d = Capabilities.setting(id);
    return d === null ? null : d.default;
  }

  static settingAvailableList(): SettingDescriptor[] {
    const out: SettingDescriptor[] = [];
    const list = Capabilities.manifest().settings;
    for (let i = 0; i < list.length; i++) {
      if (Capabilities.settingAvailable(list[i].id)) {
        out.push(list[i]);
      }
    }
    return out;
  }

  static connectionOptions(): number[] {
    const raw = Capabilities.settingOptions('connections');
    const out: number[] = [];
    for (let i = 0; i < raw.length; i++) {
      if (typeof raw[i] === 'number') {
        out.push(raw[i] as number);
      }
    }
    return out;
  }

  static codecOptions(): string[] {
    const raw = Capabilities.settingOptions('codecPref');
    const out: string[] = [];
    for (let i = 0; i < raw.length; i++) {
      if (typeof raw[i] === 'string') {
        out.push(raw[i] as string);
      }
    }
    return out;
  }

  static audioQualityOptions(): string[] {
    const raw = Capabilities.settingOptions('audioQuality');
    const out: string[] = [];
    for (let i = 0; i < raw.length; i++) {
      if (typeof raw[i] === 'string') {
        out.push(raw[i] as string);
      }
    }
    return out;
  }

  /** 可展示的 Provider（显式 allowed 且非 deferred）；未知 Provider 永不出现。 */
  static allowedProviders(): ProviderDescriptor[] {
    const out: ProviderDescriptor[] = [];
    const list = Capabilities.manifest().providers;
    for (let i = 0; i < list.length; i++) {
      const p = list[i];
      if (p.allowed && !p.deferred) {
        out.push(p);
      }
    }
    return out;
  }

  static providerName(id: string): string {
    const p = Capabilities.provider(id);
    return p === null ? id : p.name;
  }

  static providerLoginMethods(id: string): string[] {
    const p = Capabilities.provider(id);
    if (p === null || !p.allowed || p.deferred) {
      return [];
    }
    return p.loginMethods.slice();
  }

  static providerCanLogin(id: string): boolean {
    const methods = Capabilities.providerLoginMethods(id);
    return methods.length > 0 && methods.indexOf('none') < 0;
  }

  static providerSupportsLoginMethod(id: string, method: string): boolean {
    return Capabilities.providerLoginMethods(id).indexOf(method) >= 0;
  }

  /** 任务操作能力（暂停/恢复/取消/重试）由引擎能力与基线命令决定。 */
  static taskActionAllowed(engineId: string, action: string): boolean {
    const e = Capabilities.engine(engineId);
    if (e === null || !e.available) {
      return false;
    }
    if (engineId === 'python') {
      if (!Capabilities.capabilityAllowed('python', 'parse')) {
        return false;
      }
      return action === 'pause' || action === 'cancel' || action === 'resume' ||
        action === 'retry' || action === 'cancelQueued';
    }
    if (engineId === 'go') {
      let command = '';
      if (action === 'pause') {
        command = 'pause';
      } else if (action === 'resume') {
        command = 'resume';
      } else if (action === 'cancel') {
        command = 'removeMany';
      } else if (action === 'retry') {
        command = 'retryFailed';
      } else {
        return false;
      }
      const methods = e.baselineMethods !== undefined ? e.baselineMethods : e.methods;
      return methods.indexOf(command) >= 0;
    }
    return false;
  }

  /** 可分享链接的 Provider 名称（仅 allowed 且非 deferred），用于动态输入提示。 */
  static shareProviderNames(): string[] {
    const out: string[] = [];
    const list = Capabilities.allowedProviders();
    for (let i = 0; i < list.length; i++) {
      if (list[i].share) {
        out.push(list[i].name);
      }
    }
    return out;
  }

  /** 需要账号登录的 Provider 名称（仅 allowed 且非 deferred）。 */
  static loginProviderNames(): string[] {
    const out: string[] = [];
    const list = Capabilities.allowedProviders();
    for (let i = 0; i < list.length; i++) {
      if (Capabilities.providerCanLogin(list[i].id)) {
        out.push(list[i].name);
      }
    }
    return out;
  }

  static loginMethodLabel(method: string): string {
    if (method === 'qr') {
      return '扫码';
    }
    if (method === 'web') {
      return '网页授权';
    }
    if (method === 'cookie') {
      return '凭证粘贴';
    }
    if (method === 'phone') {
      return '手机号';
    }
    if (method === 'token') {
      return '令牌';
    }
    return '';
  }

  /** 由能力清单生成登录方式描述；不暴露暂缓/未授权 Provider。 */
  static providerLoginSummary(): string {
    const list = Capabilities.allowedProviders();
    const parts: string[] = [];
    for (let i = 0; i < list.length; i++) {
      const p = list[i];
      if (!Capabilities.providerCanLogin(p.id)) {
        continue;
      }
      const labels: string[] = [];
      for (let j = 0; j < p.loginMethods.length; j++) {
        const label = Capabilities.loginMethodLabel(p.loginMethods[j]);
        if (label.length > 0) {
          labels.push(label);
        }
      }
      parts.push(p.name + '（' + labels.join(' / ') + '）');
    }
    if (parts.length === 0) {
      return '当前没有开放的账号登录方式。';
    }
    return '登录方式：' + parts.join('；') + '。';
  }

  /** 账号主按钮文案：优先使用清单中的登录方式（扫码/网页），其余走凭证登录。 */
  static providerLoginButtonLabel(id: string, loggedIn: boolean, qrActive: boolean): string {
    if (qrActive) {
      return '取消登录';
    }
    const methods = Capabilities.providerLoginMethods(id);
    if (methods.indexOf('web') >= 0 && methods.indexOf('qr') < 0) {
      return '网页登录';
    }
    return loggedIn ? '重新登录' : '登录';
  }

  static providerFallbackLabel(id: string): string {
    const methods = Capabilities.providerLoginMethods(id);
    if (methods.indexOf('qr') < 0 && methods.indexOf('web') < 0 && methods.indexOf('cookie') >= 0) {
      return '粘贴登录凭证';
    }
    return '网页登录 / 手动粘贴凭证';
  }

  /** 媒体后处理（音频转换/提取）能力：缺失时下载保持原文件，不提供不可用入口。 */
  static mediaAudioAllowed(): boolean {
    return Capabilities.capabilityAllowed('python', 'mediaAudio') &&
      Capabilities.capabilityAllowed('python', 'mediaCaps');
  }

  /** 编译期快照：运行时能力获取失败或尚未初始化时的稳定回退。 */
  static fallbackRuntime(): RuntimeCapabilitySnapshot {
    const py = Capabilities.engine('python');
    const m = Capabilities.manifest();
    const call = py === null || py.whitelist === undefined ? [] : py.whitelist.slice();
    const rpc = py === null || py.rpcWhitelist === undefined ? [] : py.rpcWhitelist.slice();
    const resumeFlags: Record<string, boolean> = {};
    resumeFlags['token'] = false;
    resumeFlags['download'] = false;
    const clipFlags: Record<string, Object> = {};
    return {
      schemaVersion: 1,
      protocol: py === null ? 'ohos-bridge-v1' : py.protocol,
      source: 'builtin',
      coreVersion: m.upstream === undefined ? '' : m.upstream.commit,
      call: call,
      rpc: rpc,
      parseParams: ['url', 'playlet', 'private_pick', 'probe', 'request_id'],
      downloadParams: ['key', 'index', 'choice', 'want_subs', 'out_dir', 'task_id', 'tag', 'pick', 'reparse_url'],
      resume: resumeFlags,
      clip: clipFlags,
      loginSites: [],
      loginSitesSource: 'builtin'
    };
  }

  /** 校验并挂载运行时能力；字段缺失/协议不兼容时保持既有快照，绝不抛错阻断启动。 */
  static attachRuntime(raw: Object | null | undefined): boolean {
    try {
      if (raw === null || raw === undefined || typeof raw !== 'object' || Array.isArray(raw)) {
        return false;
      }
      const r = raw as Record<string, Object>;
      if (r['ok'] !== true || r['schemaVersion'] !== 1) {
        return false;
      }
      const protocol = typeof r['protocol'] === 'string' ? r['protocol'] as string : '';
      const whitelist = objectOrEmpty(r['whitelist']);
      const call = stringList(whitelist['call']);
      const rpc = stringList(whitelist['rpc']);
      if (protocol !== 'ohos-bridge-v1' || call === null || rpc === null) {
        return false;
      }
      const parseParams = stringList(r['parseParams']);
      const downloadParams = stringList(r['downloadParams']);
      const sitesRaw = r['loginSites'];
      let loginSites: Object[] = [];
      if (Array.isArray(sitesRaw)) {
        const arr = sitesRaw as Object[];
        for (let i = 0; i < arr.length; i++) {
          if (arr[i] !== null && arr[i] !== undefined && typeof arr[i] === 'object' && !Array.isArray(arr[i])) {
            loginSites.push(arr[i]);
          }
        }
      }
      Capabilities.runtimeSnapshot = {
        schemaVersion: 1,
        protocol: protocol,
        source: 'runtime',
        coreVersion: typeof r['coreVersion'] === 'string' ? r['coreVersion'] as string : '',
        call: call,
        rpc: rpc,
        parseParams: parseParams === null ? [] : parseParams,
        downloadParams: downloadParams === null ? [] : downloadParams,
        resume: boolMap(r['resume']),
        clip: objectOrEmpty(r['clip']),
        loginSites: loginSites,
        loginSitesSource: typeof r['loginSitesSource'] === 'string' ? r['loginSitesSource'] as string : ''
      };
      return true;
    } catch (e) {
      return false;
    }
  }

  static runtime(): RuntimeCapabilitySnapshot {
    return Capabilities.runtimeSnapshot !== null ? Capabilities.runtimeSnapshot : Capabilities.fallbackRuntime();
  }

  static runtimeAttached(): boolean {
    return Capabilities.runtimeSnapshot !== null;
  }

  static resetRuntime(): void {
    Capabilities.runtimeSnapshot = null;
  }

  /** 运行时方法白名单查询；未挂载时退回编译期清单，未知方法始终拒绝。 */
  static runtimeMethodAllowed(kind: string, name: string): boolean {
    const snap = Capabilities.runtime();
    const list = kind === 'rpc' ? snap.rpc : (kind === 'go' ? [] : snap.call);
    return list.indexOf(name) >= 0;
  }

  /** 运行时登录站点元数据（供 SiteLoginService 解析）；无数据返回 null 保持回退。 */
  static runtimeLoginSites(): Object | null {
    const snap = Capabilities.runtime();
    if (snap.loginSites.length === 0) {
      return null;
    }
    const payload: Record<string, Object> = {};
    payload['ok'] = true;
    payload['sites'] = snap.loginSites;
    payload['source'] = snap.loginSitesSource;
    return payload as Object;
  }

}

/** 编码偏好的本地展示文案；未知值保持原样，由清单决定是否可选。 */
export function codecOptionLabel(value: string): string {
  if (value === 'compat') {
    return '兼容';
  }
  if (value === 'quality') {
    return '画质';
  }
  if (value === 'best') {
    return '体积';
  }
  if (value === 'h264') {
    return 'H.264';
  }
  if (value === 'h265') {
    return 'H.265';
  }
  if (value === 'av1') {
    return 'AV1';
  }
  if (value === 'vp9') {
    return 'VP9';
  }
  return value;
}

/** 音频质量偏好的本地展示文案；未知值保持原样。 */
export function audioQualityOptionLabel(value: string): string {
  if (value === 'best') {
    return '高音质（优先无损）';
  }
  if (value === 'compact') {
    return '省流量（较小体积）';
  }
  return value;
}
