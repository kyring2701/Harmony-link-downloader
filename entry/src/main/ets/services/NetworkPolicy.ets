import { connection } from '@kit.NetworkKit';

/** 当前默认网络的只读快照；known=false 表示平台未提供或读取失败。 */
export interface NetworkSnapshot {
  known: boolean;
  connected: boolean;
  wifi: boolean;
}

export function wifiOnlyAllows(snapshot: NetworkSnapshot, wifiOnly: boolean): boolean {
  if (!wifiOnly) {
    return true;
  }
  return snapshot.known && snapshot.connected && snapshot.wifi;
}

export function networkPolicyNotice(snapshot: NetworkSnapshot, wifiOnly: boolean): string {
  if (wifiOnlyAllows(snapshot, wifiOnly)) {
    return '';
  }
  if (!snapshot.known) {
    return '无法确认当前网络，仅 Wi-Fi 下载已暂停新任务；连接 Wi-Fi 后自动继续';
  }
  if (!snapshot.connected) {
    return '当前无可用网络，仅 Wi-Fi 下载等待连接后继续';
  }
  return '当前为移动网络，仅 Wi-Fi 下载已暂停新任务；连接 Wi-Fi 后自动继续';
}

/** 读取默认网络承载类型；任何平台异常都降级为 unknown，不误报为 Wi-Fi。 */
export function currentNetworkSnapshot(): NetworkSnapshot {
  try {
    const handle = connection.getDefaultNetSync();
    if (!handle || handle.netId === 0) {
      return { known: true, connected: false, wifi: false };
    }
    const caps = connection.getNetCapabilitiesSync(handle);
    const bearers = caps.bearerTypes ?? [];
    let wifi = false;
    for (let i = 0; i < bearers.length; i++) {
      const b = bearers[i];
      if (b === connection.NetBearType.BEARER_WIFI || b === connection.NetBearType.BEARER_ETHERNET) {
        wifi = true;
        break;
      }
    }
    return { known: true, connected: true, wifi: wifi };
  } catch (e) {
    return { known: false, connected: false, wifi: false };
  }
}
