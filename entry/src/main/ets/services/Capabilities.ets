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
}

export interface CapabilityManifest {
  schemaVersion: number;
  generatedBy: string;
  engines: Record<string, EngineDescriptor>;
  providers: ProviderDescriptor[];
  settings: SettingDescriptor[];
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
}
