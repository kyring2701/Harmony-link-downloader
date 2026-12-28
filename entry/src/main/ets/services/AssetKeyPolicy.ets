/**
 * 账号主密钥来源策略（纯逻辑，供 PanService 与 Node 单测复用）。
 * 目标：已有账号绝不在密钥缺失/损坏/暂时不可访问时生成新密钥覆盖数据；
 * 旧 Go 沙箱 account.key 首次迁移时优先接管；首次全新安装才允许生成。
 */
export class AssetKeyAccess {
  hasSandboxKey: () => boolean = () => false;
  hasAccounts: () => boolean = () => false;
  queryMasterKey: () => Promise<Uint8Array | null> = async () => null;
  storeMasterKey: (key: Uint8Array) => Promise<void> = async () => {};
  readSandboxKey: () => string = () => '';
  generateKey: () => Uint8Array = () => new Uint8Array(32);
  isAlreadyExistsError: (e: Error) => boolean = () => false;
}

export function keyBytesToHex(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    out += (bytes[i] & 0xff).toString(16).padStart(2, '0');
  }
  return out;
}

export function keyHexToBytes(hex: string): Uint8Array {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) {
    out[i] = parseInt(hex.substring(i * 2, i * 2 + 2), 16);
  }
  return out;
}

export async function resolveMasterKey(access: AssetKeyAccess): Promise<string> {
  const hasSandbox = access.hasSandboxKey();
  const hasAccounts = access.hasAccounts();
  let rows: Uint8Array | null = null;
  let queryFailed = false;
  try {
    rows = await access.queryMasterKey();
  } catch (e) {
    queryFailed = true;
  }
  if (!queryFailed) {
    if (rows !== null) {
      if (rows.length === 32) {
        return keyBytesToHex(rows);
      }
      throw new Error('已保存的账号主密钥格式异常，已停止初始化以保护账号数据');
    }
    // 系统密钥库中确实不存在：优先接管旧沙箱密钥（迁移兼容）
    if (hasSandbox) {
      const legacy = access.readSandboxKey();
      if (legacy.length !== 64) {
        throw new Error('本地账号密钥文件异常，已停止初始化以保护账号数据');
      }
      const legacyBytes = keyHexToBytes(legacy);
      try {
        await access.storeMasterKey(legacyBytes);
      } catch (e) {
        // 迁移失败仍可继续用同一把旧密钥，不改变密钥来源
      }
      return legacy;
    }
    if (hasAccounts) {
      throw new Error('找不到已保存的账号主密钥，已停止初始化以保护已有账号数据');
    }
    const keyBytes = access.generateKey();
    try {
      await access.storeMasterKey(keyBytes);
      return keyBytesToHex(keyBytes);
    } catch (e) {
      if (access.isAlreadyExistsError(e as Error)) {
        // 并发下已被创建：以已存储的密钥为准
        const again = await access.queryMasterKey();
        if (again !== null && again.length === 32) {
          return keyBytesToHex(again);
        }
        throw new Error('账号主密钥写入冲突且无法读取，请重试');
      }
      if (hasAccounts) {
        throw new Error('系统密钥库不可用，已停止初始化以保护已有账号数据');
      }
      return '';
    }
  }
  // 查询失败：区分暂时不可访问与确实不存在（这里无法确认不存在，绝不新建）
  if (hasSandbox) {
    return '';
  }
  if (hasAccounts) {
    throw new Error('暂时无法访问系统账号主密钥，已停止初始化以保护已有账号数据，请稍后重试');
  }
  // 首次初始化且无任何账号数据：允许原版沙箱密钥兜底（后续会迁移到 AssetStore）
  return '';
}
