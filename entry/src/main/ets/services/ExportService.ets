import { common } from '@kit.AbilityKit';
import { fileIo as fs, fileShare, picker, fileUri } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { SubFile } from '../models/AppModels';

export interface ExportedPaths {
  paths: string;
  error: string;
}

export interface SaveAsReply {
  ok: boolean;
  path: string;
  error: string;
}

/**
 * 统一下载产物保存/授权/另存逻辑。
 * 自动导出统一走异步 fs.copyFile，串行选名避免并发任务生成同名文件。
 */
export class ExportService {
  private static chain: Promise<void> = Promise.resolve();

  private static runExclusive(task: () => Promise<ExportedPaths>): Promise<ExportedPaths> {
    const next: Promise<ExportedPaths> = ExportService.chain.then(
      () => task(),
      () => task()
    );
    ExportService.chain = next.then(() => {}, () => {});
    return next;
  }

  static directoryPolicy(uri: string): fileShare.PolicyInfo {
    return {
      uri: uri,
      operationMode: fileShare.OperationMode.READ_MODE | fileShare.OperationMode.WRITE_MODE
    };
  }

  /** 用户通过系统目录选择器选定目录后，持久化读写授权。 */
  static async authorizeDirectory(uri: string): Promise<string> {
    if (uri.length === 0) {
      return '未选择目录';
    }
    const policy: fileShare.PolicyInfo[] = [ExportService.directoryPolicy(uri)];
    try {
      await fileShare.persistPermission(policy);
    } catch (e) {
      // DOWNLOAD 模式返回的目录由系统直接授予持久访问；旧版普通目录仍需 fileShare 持久化。
      // 无论接口返回如何，都以实际写入探针确认目录当前可写，避免误判。
    }
    return ExportService.verifyDirectory(uri);
  }

  /**
   * API 12 手机不支持 FOLDER 模式目录选择器；DOWNLOAD 保存模式由系统返回
   * 用户所选目录的 URI（仅用于保存文件，不访问目录内已有隐私内容），
   * 并支持后续通过 fileShare 持久化授权或直接使用系统持久访问。
   */
  static async pickDirectory(ctx: common.Context): Promise<string[]> {
    const options = new picker.DocumentSaveOptions();
    options.pickerMode = picker.DocumentPickerMode.DOWNLOAD;
    return await new picker.DocumentViewPicker(ctx).save(options);
  }

  /** 重启后激活并检查已保存目录；失效时返回明确提示，不清除用户设置或沙盒文件。 */
  static async restoreDirectory(uri: string): Promise<string> {
    if (uri.length === 0) {
      return '';
    }
    const policy: fileShare.PolicyInfo[] = [ExportService.directoryPolicy(uri)];
    try {
      let states = await fileShare.checkPersistentPermission(policy);
      if (!states || states.length === 0 || !states[0]) {
        // 兼容升级前已选择但尚未持久化授权的历史保存目录。
        await fileShare.persistPermission(policy);
        states = await fileShare.checkPersistentPermission(policy);
      }
      if (states && states.length > 0 && states[0]) {
        await fileShare.activatePermission(policy);
      }
    } catch (e) {
      // DOWNLOAD 模式目录可能不需要或不允许重复持久化，继续用写探针验证真实可访问性。
    }
    const writeError = ExportService.verifyDirectory(uri);
    if (writeError.length > 0) {
      return '原保存目录授权已失效，请重新选择保存目录（下载文件仍在应用内）';
    }
    return '';
  }

  /** 用临时文件的创建与删除验证目录真实可写；探针失败不影响目录内已有文件。 */
  private static verifyDirectory(uri: string): string {
    const baseDir = uri.endsWith('/') ? uri.substring(0, uri.length - 1) : uri;
    const probe = baseDir + '/.hld_access_' + Date.now().toString() + '.tmp';
    try {
      if (!fs.accessSync(ExportService.localPath(baseDir))) {
        return '目录或源文件不存在';
      }
      const probePath = ExportService.localPath(probe);
      const file = fs.openSync(probePath, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      fs.closeSync(file);
      fs.unlinkSync(probePath);
      return '';
    } catch (e) {
      const err = e as BusinessError;
      const hint = ExportService.friendlyError(e);
      return hint.length > 0 ? hint : (err.message ?? String(e));
    }
  }

  static async exportFiles(files: string[], subs: SubFile[], title: string, directory: string, preserveNames: boolean = false): Promise<ExportedPaths> {
    const baseDir = directory.endsWith('/') ? directory.substring(0, directory.length - 1) : directory;
    if (baseDir.length === 0) {
      return { paths: '', error: '' };
    }
    return ExportService.runExclusive(async (): Promise<ExportedPaths> => {
      const result: ExportedPaths = { paths: '', error: '' };
      const exported: string[] = [];
      try {
        if (!fs.accessSync(ExportService.localPath(baseDir))) {
          result.error = '保存目录不可访问或授权已失效';
          return result;
        }
      } catch (e) {
        const err = e as BusinessError;
        result.error = '保存目录不可访问或授权已失效: ' + (err.message ?? String(e));
        return result;
      }
      for (let i = 0; i < files.length; i++) {
        const src = files[i];
        const slash = src.lastIndexOf('/');
        let name = slash >= 0 ? src.substring(slash + 1) : src;
        if (i === 0 && title.length > 0 && files.length === 1 && !preserveNames) {
          const dot = name.lastIndexOf('.');
          const ext = dot >= 0 ? name.substring(dot) : '';
          let safe = title.replace(/[\\/:*?"<>|]/g, '_').trim();
          if (safe.length > 60) {
            safe = safe.substring(0, 60);
          }
          if (safe.length > 0) {
            name = safe + ext;
          }
        }
        const dst = baseDir + '/' + encodeURIComponent(ExportService.uniqueName(baseDir, name));
        try {
          await ExportService.copyFileAsync(src, dst);
          exported.push(dst);
        } catch (e) {
          result.error = ExportService.friendlyError(e) + '（' + name + '）';
          result.paths = exported.join('\n');
          return result;
        }
      }
      for (let i = 0; i < subs.length; i++) {
        const sub = subs[i];
        if (!sub.path) {
          continue;
        }
        const slash = sub.path.lastIndexOf('/');
        const name = slash >= 0 ? sub.path.substring(slash + 1) : sub.path;
        const dst = baseDir + '/' + encodeURIComponent(ExportService.uniqueName(baseDir, name));
        try {
          await ExportService.copyFileAsync(sub.path, dst);
          exported.push(dst);
        } catch (e) {
          result.error = '字幕 ' + name + ': ' + ExportService.friendlyError(e);
        }
      }
      result.paths = exported.join('\n');
      return result;
    });
  }

  /** 目标目录已有同名文件时追加 (1)/(2)…，绝不静默覆盖。 */
  private static uniqueName(baseDir: string, name: string): string {
    if (!ExportService.pathExists(baseDir + '/' + encodeURIComponent(name))) {
      return name;
    }
    const dot = name.lastIndexOf('.');
    const stem = dot > 0 ? name.substring(0, dot) : name;
    const ext = dot > 0 ? name.substring(dot) : '';
    for (let i = 1; i < 1000; i++) {
      const candidate = stem + ' (' + i.toString() + ')' + ext;
      if (!ExportService.pathExists(baseDir + '/' + encodeURIComponent(candidate))) {
        return candidate;
      }
    }
    return stem + ' (' + Date.now().toString() + ')' + ext;
  }

  private static pathExists(path: string): boolean {
    try {
      return fs.accessSync(ExportService.localPath(path));
    } catch (e) {
      return false;
    }
  }

  private static friendlyError(e: Object): string {
    const err = e as BusinessError;
    const code = err.code ?? 0;
    if (code === 13900012) {
      return '没有写入权限或目录授权已失效';
    }
    if (code === 13900002) {
      return '目录或源文件不存在';
    }
    if (code === 13900042 || code === 13900011) {
      return '空间不足或系统资源不足';
    }
    return err.message ?? String(e);
  }

  /** 异步复制并创建全新目标文件；失败时清理本次产生的半成品。 */
  private static async copyFileAsync(srcPath: string, dstUri: string): Promise<void> {
    const src = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
    const dstPath = ExportService.localPath(dstUri);
    let dst: fs.File | null = null;
    let created = false;
    let failed = false;
    try {
      dst = fs.openSync(dstPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      created = true;
      await fs.copyFile(src.fd, dst.fd);
    } catch (e) {
      failed = true;
      throw e as Error;
    } finally {
      try {
        fs.closeSync(src);
      } catch (e) {
      }
      if (dst !== null) {
        try {
          fs.closeSync(dst);
        } catch (e) {
        }
      }
      if (failed && created) {
        try {
          fs.unlinkSync(dstPath);
        } catch (e) {
        }
      }
    }
  }

  /** DOWNLOAD 目录 URI 需转换为本地路径后再创建其子文件。 */
  /** 面向用户展示的可读位置；不改变持久化的完整 URI。 */
  static displayPath(uriOrPath: string): string {
    if (uriOrPath.length === 0) {
      return '';
    }
    let text = uriOrPath;
    if (text.startsWith('file://')) {
      try {
        text = decodeURIComponent(text);
      } catch (e) {
      }
      const prefix = 'file://docs/storage/Users/currentUser/';
      if (text.startsWith(prefix)) {
        text = text.substring(prefix.length);
      } else if (text.startsWith('file://')) {
        text = text.substring(7);
      }
    }
    return text;
  }

  private static localPath(uriOrPath: string): string {
    return uriOrPath.startsWith('file://') ? new fileUri.FileUri(uriOrPath).path : uriOrPath;
  }

  /** 手动“另存为”：系统文件选择器负责同名确认，复制本身异步执行。 */
  static async saveAs(ctx: common.Context, sourcePath: string, title: string): Promise<SaveAsReply> {
    try {
      const pickerOptions = new picker.DocumentSaveOptions();
      pickerOptions.newFileNames = [ExportService.manualName(title, sourcePath)];
      const uris = await new picker.DocumentViewPicker(ctx).save(pickerOptions);
      if (!uris || uris.length === 0 || uris[0].length === 0) {
        return { ok: false, path: '', error: '已取消另存为' };
      }
      const dstUri = uris[0];
      const dstPath = ExportService.localPath(dstUri);
      const src = fs.openSync(sourcePath, fs.OpenMode.READ_ONLY);
      let dst: fs.File | null = null;
      try {
        dst = fs.openSync(dstPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
        await fs.copyFile(src.fd, dst.fd);
      } finally {
        fs.closeSync(src);
        if (dst !== null) {
          fs.closeSync(dst);
        }
      }
      return { ok: true, path: dstUri, error: '' };
    } catch (e) {
      return { ok: false, path: '', error: ExportService.friendlyError(e) };
    }
  }

  private static manualName(title: string, sourcePath: string): string {
    const slash = sourcePath.lastIndexOf('/');
    const name = slash >= 0 ? sourcePath.substring(slash + 1) : sourcePath;
    if (title.trim().length === 0) {
      return name.length > 0 ? name : '下载文件';
    }
    const dot = name.lastIndexOf('.');
    const ext = dot >= 0 ? name.substring(dot) : '';
    let safe = title.replace(/[\\/:*?"<>|]/g, '_').trim();
    if (safe.length > 60) {
      safe = safe.substring(0, 60);
    }
    return (safe.length > 0 ? safe : '下载文件') + ext;
  }
}
