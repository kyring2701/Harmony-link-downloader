import { DownloadTaskState } from '../models/DownloadTask';

export function formatBytes(bytes: number | undefined): string {
  const n = bytes ?? 0;
  if (n <= 0) {
    return '—';
  }
  const units: string[] = ['B', 'KB', 'MB', 'GB', 'TB'];
  let value = n;
  let unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit += 1;
  }
  return (unit === 0 ? value.toFixed(0) : value.toFixed(value >= 100 ? 0 : (value >= 10 ? 1 : 2))) + ' ' + units[unit];
}

export function formatSpeed(bytesPerSecond: number | undefined): string {
  const n = bytesPerSecond ?? 0;
  if (n <= 0) {
    return '0 B/s';
  }
  return formatBytes(n) + '/s';
}

export function formatClock(totalSeconds: number | undefined): string {
  const sec = Math.max(0, Math.floor(totalSeconds ?? 0));
  if (sec < 60) {
    return sec.toString() + ' 秒';
  }
  const m = Math.floor(sec / 60);
  const s = sec % 60;
  if (m < 60) {
    return m.toString() + ':' + s.toString().padStart(2, '0');
  }
  const h = Math.floor(m / 60);
  return h.toString() + ':' + (m % 60).toString().padStart(2, '0') + ':' + s.toString().padStart(2, '0');
}

export function taskStateText(state: DownloadTaskState): string {
  switch (state) {
    case DownloadTaskState.Created: return '已创建';
    case DownloadTaskState.Resolving: return '解析中';
    case DownloadTaskState.Queued: return '等待中';
    case DownloadTaskState.Downloading: return '下载中';
    case DownloadTaskState.Paused: return '已暂停';
    case DownloadTaskState.Merging: return '合流中';
    case DownloadTaskState.Exporting: return '导出中';
    case DownloadTaskState.Completed: return '已完成';
    case DownloadTaskState.Failed: return '失败';
    case DownloadTaskState.Cancelled: return '已取消';
    default: return '处理中';
  }
}

export function isTaskActive(state: DownloadTaskState): boolean {
  return state === DownloadTaskState.Downloading || state === DownloadTaskState.Resolving ||
    state === DownloadTaskState.Queued || state === DownloadTaskState.Merging ||
    state === DownloadTaskState.Exporting || state === DownloadTaskState.Created;
}

export function greetingText(hour: number): string {
  if (hour < 6) {
    return '夜深了，下载交给它';
  }
  if (hour < 12) {
    return '早上好，开始一次高效保存';
  }
  if (hour < 18) {
    return '下午好，想保存点什么？';
  }
  return '晚上好，想保存点什么？';
}
