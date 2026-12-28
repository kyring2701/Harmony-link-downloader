import { fileIo as fs } from '@kit.CoreFileKit';
import { PanTaskView } from '../models/PanModels';
import { ExportService } from './ExportService';

export interface PanExportEntry {
  id: string;
  signature: string;
  paths: string;
  error: string;
}

/** Go 网盘任务的完成态自动导出记录；小文件 JSON 持久化，导出内容统一由 ExportService 异步复制。 */
export class PanExportService {
  private filePath: string = '';
  private records: Map<string, PanExportEntry> = new Map<string, PanExportEntry>();
  private inFlight: Set<string> = new Set<string>();
  private tail: Promise<void> = Promise.resolve();

  load(path: string): void {
    this.filePath = path;
    this.records.clear();
    try {
      if (!fs.accessSync(path)) {
        return;
      }
      const arr = JSON.parse(fs.readTextSync(path)) as PanExportEntry[];
      if (!Array.isArray(arr)) {
        return;
      }
      for (let i = 0; i < arr.length; i++) {
        const e = arr[i];
        if (e && typeof e.id === 'string' && e.id.length > 0) {
          this.records.set(e.id, {
            id: e.id,
            signature: e.signature ?? '',
            paths: e.paths ?? '',
            error: e.error ?? ''
          });
        }
      }
    } catch (e) {
      this.records.clear();
    }
  }

  recordFor(id: string): PanExportEntry {
    return this.records.get(id) ?? { id: id, signature: '', paths: '', error: '' };
  }

  /** 任务完成后自动导出；同一完成态只自动导出一次，失败记录明确提示，沙盒原文件保留。 */
  request(task: PanTaskView, directory: string, files: string[], onUpdate: (message: string) => void): void {
    if (directory.length === 0 || files.length === 0 || task.status !== 'completed') {
      return;
    }
    const signature = task.status + '|' + task.size.toString() + '|' + (task.files ?? 0).toString() + '|' +
      task.finishedAt.toString() + '|' + directory + '|' + files.length.toString() + '|' + (task.verified ?? '');
    const existing = this.records.get(task.id);
    if (existing && existing.signature === signature) {
      return;
    }
    const key = task.id + '\n' + signature;
    if (this.inFlight.has(key)) {
      return;
    }
    this.inFlight.add(key);
    const snapshot = files.slice();
    this.tail = this.tail.then(async () => {
      try {
        const res = await ExportService.exportFiles(snapshot, [], task.name, directory);
        this.records.set(task.id, {
          id: task.id,
          signature: signature,
          paths: res.error.length > 0 ? '' : res.paths,
          error: res.error
        });
        this.persist();
        if (res.error.length > 0) {
          onUpdate('自动导出失败（原下载文件仍保留，可在任务中点击“导出”重新另存）：' + res.error);
        } else {
          onUpdate('已自动保存到所选目录：' + task.name);
        }
      } catch (e) {
        const err = e as Error;
        this.records.set(task.id, {
          id: task.id,
          signature: signature,
          paths: '',
          error: err.message ?? String(e)
        });
        this.persist();
        onUpdate('自动导出失败（原下载文件仍保留，可在任务中点击“导出”重新另存）：' + (err.message ?? String(e)));
      } finally {
        this.inFlight.delete(key);
      }
    }, () => {
      this.inFlight.delete(key);
    });
  }

  private persist(): void {
    if (this.filePath.length === 0) {
      return;
    }
    try {
      const arr: PanExportEntry[] = [];
      this.records.forEach((e: PanExportEntry) => {
        arr.push(e);
      });
      const f = fs.openSync(this.filePath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(f.fd, JSON.stringify(arr));
      } finally {
        fs.closeSync(f);
      }
    } catch (e) {
    }
  }
}
