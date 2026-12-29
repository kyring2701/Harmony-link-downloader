/** 站点网页登录元数据与 Cookie 转换。只保留站点所需 Cookie，不写日志、不落明文。 */
export interface SiteLoginSpec {
  site: string;
  label: string;
  startUrl: string;
  cookieUrls: string[];
  hostSuffixes: string[];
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

export class SiteLoginService {
  static spec(site: string): SiteLoginSpec | null {
    for (let i = 0; i < SITE_LOGIN_SPECS.length; i++) {
      if (SITE_LOGIN_SPECS[i].site === site) {
        return SITE_LOGIN_SPECS[i];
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
