import { connection } from '@kit.NetworkKit';

export type NetworkKind = 'wifi' | 'ethernet' | 'cellular' | 'vpn' | 'other' | 'none' | 'unknown';

/** 当前默认网络的只读快照；known=false 表示平台未提供或读取失败。errorCode 已脱敏，仅数字错误码或分类。 */
export interface NetworkSnapshot {
  known: boolean;
  connected: boolean;
  /** 仅 Wi-Fi 为 true；有线、蜂窝、VPN 等不会再被误标为 Wi-Fi。 */
  wifi: boolean;
  kind?: NetworkKind;
  errorCode?: string;
}

function kindOf(snapshot: NetworkSnapshot): NetworkKind {
  if (snapshot.kind) {
    return snapshot.kind;
  }
  if (!snapshot.known) {
    return 'unknown';
  }
  if (!snapshot.connected) {
    return 'none';
  }
  return snapshot.wifi ? 'wifi' : 'cellular';
}

/** 仅 Wi-Fi/省流量策略下，只有确认的 Wi-Fi 或有线以太网免流量放行。 */
export function wifiOnlyAllows(snapshot: NetworkSnapshot, restricted: boolean): boolean {
  if (!restricted) {
    return true;
  }
  if (!snapshot.known || !snapshot.connected) {
    return false;
  }
  const kind = kindOf(snapshot);
  return kind === 'wifi' || kind === 'ethernet';
}

/** 新入口统一检查：wifiOnly 与省流量任一开启即进入受限网络策略。 */
export function networkPolicyAllows(snapshot: NetworkSnapshot, wifiOnly: boolean, dataSaver: boolean): boolean {
  return wifiOnlyAllows(snapshot, wifiOnly || dataSaver);
}

export function networkPolicyNotice(snapshot: NetworkSnapshot, wifiOnly: boolean, dataSaver: boolean = false): string {
  if (networkPolicyAllows(snapshot, wifiOnly, dataSaver)) {
    return '';
  }
  const policy = wifiOnly && dataSaver ? '仅 Wi-Fi / 省流量' : (wifiOnly ? '仅 Wi-Fi' : '省流量');
  const kind = kindOf(snapshot);
  if (!snapshot.known || kind === 'unknown') {
    return '无法确认当前网络，' + policy + '下载已暂停；连接 Wi-Fi 或有线网络后自动继续';
  }
  if (!snapshot.connected || kind === 'none') {
    return '当前无可用网络，' + policy + '下载等待连接后继续';
  }
  if (kind === 'vpn') {
    return '当前为 VPN 网络，无法确认底层承载；' + policy + '下载已暂停，连接 Wi-Fi 或有线网络后自动继续';
  }
  if (kind === 'ethernet') {
    return '当前为有线以太网，' + policy + '策略未放行；下载已暂停';
  }
  return '当前为移动网络，' + policy + '下载已暂停；连接 Wi-Fi 或有线网络后自动继续';
}

/** 异常仅保留数字业务错误码（若存在），不把原始错误消息/路径写入日志或界面。 */
export function sanitizeNetworkErrorCode(e: Object | null | undefined): string {
  try {
    const code = (e as Record<string, Object> | null)?.code;
    if (typeof code === 'number' && Number.isFinite(code)) {
      return 'ERR_' + Math.trunc(code).toString();
    }
    if (typeof code === 'string' && /^[0-9]{1,12}$/.test(code)) {
      return 'ERR_' + code;
    }
  } catch (ignored) {
  }
  return 'ERR_UNKNOWN';
}

/** 读取默认网络承载类型；任何平台异常都降级为 unknown，不误报为 Wi-Fi，并返回脱敏错误码。 */
export function currentNetworkSnapshot(): NetworkSnapshot {
  try {
    const handle = connection.getDefaultNetSync();
    if (!handle || handle.netId === 0) {
      return { known: true, connected: false, wifi: false, kind: 'none', errorCode: '' };
    }
    const caps = connection.getNetCapabilitiesSync(handle);
    const bearers = caps.bearerTypes ?? [];
    let kind: NetworkKind = 'other';
    for (let i = 0; i < bearers.length; i++) {
      const b = bearers[i];
      if (b === connection.NetBearType.BEARER_WIFI) {
        kind = 'wifi';
        break;
      }
      if (b === connection.NetBearType.BEARER_ETHERNET) {
        kind = 'ethernet';
        break;
      }
      if (b === connection.NetBearType.BEARER_CELLULAR) {
        kind = 'cellular';
      } else if (b === connection.NetBearType.BEARER_VPN && kind !== 'cellular') {
        kind = 'vpn';
      }
    }
    return { known: true, connected: true, wifi: kind === 'wifi', kind: kind, errorCode: '' };
  } catch (e) {
    return { known: false, connected: false, wifi: false, kind: 'unknown', errorCode: sanitizeNetworkErrorCode(e as Object) };
  }
}
