/** 站点网页登录元数据与 Cookie 转换。只保留站点所需 Cookie，不写日志、不落明文。 */
export interface SiteLoginSpec {
  site: string;
  label: string;
  startUrl: string;
  cookieUrls: string[];
  hostSuffixes: string[];
  use?: string;
  common?: boolean;
}

export interface SiteAccount {
  site: string;
  name?: string;
  count?: number;
  age_days?: number;
  expires?: number;
}

export interface SiteAccountsReply {
  sites?: SiteAccount[];
  error?: string;
  verified?: boolean;
  logged_in?: boolean;
  state?: string;
  text?: string;
}

export interface SiteCheck {
  state?: string;
  text?: string;
  offline?: boolean;
  detail?: string;
}

interface MetadataSite {
  site?: Object;
  name?: Object;
  url?: Object;
  domains?: Object;
  use?: Object;
  common?: Object;
  logged_in?: Object;
}

interface MetadataReply {
  ok?: Object;
  sites?: Object;
}

/** 编译期回退快照：运行时原版元数据不可用时仍保证已有三个站点可登录。 */
export const SITE_LOGIN_SPECS: SiteLoginSpec[] = [
  {
    site: 'tencent.com',
    label: '腾讯元宝（视频号）',
    startUrl: 'https://yuanbao.tencent.com/',
    cookieUrls: ['https://yuanbao.tencent.com/', 'https://tencent.com/'],
    hostSuffixes: ['tencent.com', 'qq.com', 'weixin.qq.com']
  },
  {
    site: 'pixiv.net',
    label: 'Pixiv',
    startUrl: 'https://www.pixiv.net/',
    cookieUrls: ['https://www.pixiv.net/', 'https://accounts.pixiv.net/'],
    hostSuffixes: ['pixiv.net']
  },
  {
    site: 'douyin.com',
    label: '抖音',
    startUrl: 'https://www.douyin.com/',
    cookieUrls: ['https://www.douyin.com/'],
    hostSuffixes: ['douyin.com']
  }
];

let RUNTIME_SPECS: SiteLoginSpec[] = [];
let RUNTIME_SOURCE: string = 'builtin';

function validSiteKey(site: string): boolean {
  return site.length > 0 && site.length <= 256 && /^[a-z0-9][a-z0-9.-]*$/.test(site);
}

function validHttpsUrl(url: string): boolean {
  return url.length > 0 && url.length <= 2048 && url.toLowerCase().indexOf('https://') === 0;
}

function fallbackFor(site: string): SiteLoginSpec | null {
  for (let i = 0; i < SITE_LOGIN_SPECS.length; i++) {
    if (SITE_LOGIN_SPECS[i].site === site) {
      return SITE_LOGIN_SPECS[i];
    }
  }
  return null;
}

function appendUnique(out: string[], value: string): void {
  if (value.length > 0 && out.indexOf(value) < 0) {
    out.push(value);
  }
}

export class SiteLoginService {
  /** 使用原版 app.site_login 元数据构建登录规格；非法项跳过，空/损坏输入不覆盖已有回退。 */
  static applyMetadata(raw: string | Object | null | undefined): number {
    let obj: Object | null = null;
    if (typeof raw === 'string') {
      try {
        obj = JSON.parse(raw as string) as Object;
      } catch (e) {
        return 0;
      }
    } else if (raw !== null && raw !== undefined && typeof raw === 'object' && !Array.isArray(raw)) {
      obj = raw as Object;
    }
    if (obj === null) {
      return 0;
    }
    const reply = obj as MetadataReply;
    if (reply.sites === undefined || reply.sites === null || !Array.isArray(reply.sites)) {
      return 0;
    }
    const arr = reply.sites as Object[];
    const out: SiteLoginSpec[] = [];
    const seen: string[] = [];
    for (let i = 0; i < arr.length; i++) {
      const item = arr[i];
      if (item === null || item === undefined || typeof item !== 'object' || Array.isArray(item)) {
        continue;
      }
      const m = item as MetadataSite;
      const site = typeof m.site === 'string' ? (m.site as string).trim().toLowerCase() : '';
      const url = typeof m.url === 'string' ? (m.url as string).trim() : '';
      if (!validSiteKey(site) || !validHttpsUrl(url) || seen.indexOf(site) >= 0) {
        continue;
      }
      const name = typeof m.name === 'string' && (m.name as string).trim().length > 0 ?
        (m.name as string).trim() : site;
      const use = typeof m.use === 'string' ? (m.use as string).trim() : '';
      const domains: string[] = [];
      if (Array.isArray(m.domains)) {
        const rawDomains = m.domains as Object[];
        for (let j = 0; j < rawDomains.length; j++) {
          if (typeof rawDomains[j] === 'string') {
            const d = (rawDomains[j] as string).trim().toLowerCase();
            if (validSiteKey(d)) {
              appendUnique(domains, d);
            }
          }
        }
      }
      if (domains.length === 0) {
        domains.push(site);
      }
      const fallback = fallbackFor(site);
      const suffixes: string[] = [];
      for (let j = 0; j < domains.length; j++) {
        appendUnique(suffixes, domains[j]);
      }
      if (fallback !== null) {
        for (let j = 0; j < fallback.hostSuffixes.length; j++) {
          appendUnique(suffixes, fallback.hostSuffixes[j]);
        }
      }
      const cookieUrls: string[] = [];
      appendUnique(cookieUrls, url);
      appendUnique(cookieUrls, 'https://' + site + '/');
      if (fallback !== null) {
        for (let j = 0; j < fallback.cookieUrls.length; j++) {
          appendUnique(cookieUrls, fallback.cookieUrls[j]);
        }
      }
      const spec: SiteLoginSpec = {
        site: site,
        label: use.length > 0 ? name + '（' + use + '）' : name,
        startUrl: url,
        cookieUrls: cookieUrls,
        hostSuffixes: suffixes,
        use: use,
        common: m.common === true
      };
      out.push(spec);
      seen.push(site);
    }
    if (out.length === 0) {
      return 0;
    }
    RUNTIME_SPECS = out;
    RUNTIME_SOURCE = 'app.site_login';
    return out.length;
  }

  /** 当前生效的站点元数据（原版运行时优先，编译期快照回退）。 */
  static specs(): SiteLoginSpec[] {
    return RUNTIME_SPECS.length > 0 ? RUNTIME_SPECS : SITE_LOGIN_SPECS;
  }

  static source(): string {
    return RUNTIME_SOURCE;
  }

  static resetRuntimeMetadata(): void {
    RUNTIME_SPECS = [];
    RUNTIME_SOURCE = 'builtin';
  }

  static spec(site: string): SiteLoginSpec | null {
    const specs = SiteLoginService.specs();
    for (let i = 0; i < specs.length; i++) {
      if (specs[i].site === site) {
        return specs[i];
      }
    }
    return null;
  }

  static hostAllowed(url: string, site: string): boolean {
    const spec = SiteLoginService.spec(site);
    if (spec === null) {
      return false;
    }
    const lower = url.toLowerCase();
    if (lower.indexOf('https://') !== 0) {
      return false;
    }
    const rest = lower.substring(8);
    let host = rest;
    const slash = rest.indexOf('/');
    if (slash >= 0) {
      host = rest.substring(0, slash);
    }
    const colon = host.indexOf(':');
    if (colon >= 0) {
      host = host.substring(0, colon);
    }
    for (let i = 0; i < spec.hostSuffixes.length; i++) {
      const suffix = spec.hostSuffixes[i];
      if (host === suffix || host.endsWith('.' + suffix)) {
        return true;
      }
    }
    return false;
  }

  static hostAllowedForKind(url: string, kind: string): boolean {
    if (kind.indexOf('site:') !== 0) {
      return false;
    }
    return SiteLoginService.hostAllowed(url, kind.substring(5));
  }

  /** 将 WebCookieManager 返回的多个 Cookie 头合并成上游要求的 {site:{name:value}}。 */
  static buildCookiesJson(spec: SiteLoginSpec, headers: string[]): string {
    const pairs: Record<string, string> = {};
    for (let i = 0; i < headers.length; i++) {
      const parts = headers[i].split(';');
      for (let j = 0; j < parts.length; j++) {
        const item = parts[j].trim();
        const eq = item.indexOf('=');
        if (eq <= 0) {
          continue;
        }
        const name = item.substring(0, eq).trim();
        const value = item.substring(eq + 1).trim();
        if (name.length === 0 || value.length === 0) {
          continue;
        }
        pairs[name] = value;
      }
    }
    return '{"' + spec.site + '":' + JSON.stringify(pairs) + '}';
  }
}
