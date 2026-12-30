import { fileIo as fs } from '@kit.CoreFileKit';
import { FileItem, kindOfName } from '../models/FileItem';

/** 仅读取应用沙箱内的下载产物，不触碰用户授权目录以外的数据。 */
export class FileCatalog {
  static scan(root: string): FileItem[] {
    const out: FileItem[] = [];
    if (root.length === 0) {
      return out;
    }
    const dir = root + '/downloads';
    FileCatalog.walk(dir, dir, 2, out);
    out.sort((a: FileItem, b: FileItem) => b.mtime - a.mtime);
    return out;
  }

  private static walk(base: string, dir: string, depth: number, out: FileItem[]): void {
    if (depth < 0) {
      return;
    }
    try {
      const names: string[] = fs.listFileSync(dir);
      for (let i = 0; i < names.length; i++) {
        const name = names[i];
        if (name.startsWith('.')) {
          continue;
        }
        const path = dir + '/' + name;
        try {
          const st = fs.statSync(path);
          if (st.isDirectory()) {
            FileCatalog.walk(base, path, depth - 1, out);
          } else if (st.isFile()) {
            const lower = name.toLowerCase();
            if (lower.endsWith('.part') || lower.endsWith('.tmp') || lower.endsWith('.download') ||
              lower.endsWith('.ytdl') || name === '.DS_Store') {
              continue;
            }
            out.push({
              path: path,
              name: name,
              size: st.size,
              mtime: st.mtime > 100000000000 ? st.mtime : st.mtime * 1000,
              category: kindOfName(name),
              source: '应用下载',
              displayPath: path.indexOf(base) === 0 ? path.substring(base.length + 1) : name
            });
          }
        } catch (e) {
          // 单文件在扫描期间被移走时跳过，不影响其余文件展示。
        }
      }
    } catch (e) {
      // 下载目录尚未创建属于正常空状态。
    }
  }

  static exists(path: string): boolean {
    try {
      return path.length > 0 && fs.accessSync(path);
    } catch (e) {
      return false;
    }
  }

  static removeFile(path: string): boolean {
    try {
      if (!FileCatalog.exists(path)) {
        return false;
      }
      fs.unlinkSync(path);
      return true;
    } catch (e) {
      return false;
    }
  }
}
