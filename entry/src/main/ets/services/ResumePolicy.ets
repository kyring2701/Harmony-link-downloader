/** 恢复/重新解析的唯一决策逻辑（纯函数，便于离线单测）。 */
export type RecoveryAction = 'resume' | 'restart' | 'download';
export type StartOutcome = 'started' | 'busy' | 'rejected';

export interface RecoveryTaskLike {
  parseKey: string;
  resumeToken: string;
  sourceUrl: string;
}

/**
 * 返回一次调度允许尝试的动作顺序（每个动作最多一次）。
 * 重启/无解析 key 的任务：先凭据恢复，再重新解析，最后才用仍然有效的 key 直接下载。
 */
export function recoveryPlan(task: RecoveryTaskLike, restarted: boolean): RecoveryAction[] {
  const hasKey = task.parseKey.length > 0;
  if (restarted || !hasKey) {
    const actions: RecoveryAction[] = [];
    if (task.resumeToken.length > 0) {
      actions.push('resume');
    }
    if (task.sourceUrl.length > 0) {
      actions.push('restart');
    }
    if (hasKey) {
      actions.push('download');
    }
    return actions;
  }
  return ['download'];
}

/** 桥接 ack 失败分类：只有“已有任务进行中”是临时忙，等当前任务结束再试，不降级也不判失败。 */
export function classifyStartAck(ok: boolean, error: string): StartOutcome {
  if (ok) {
    return 'started';
  }
  if ((error ?? '').indexOf('已有任务进行中') >= 0) {
    return 'busy';
  }
  return 'rejected';
}

export interface ResumeFailurePlan {
  outDir: string;
  status: string;
  toStatus: string;
}

/** 恢复失败后的降级计划：冲突（restart=true）换新目录避免覆盖原目录；否则原目录保留进度重解析。 */
export function planResumeFailure(outDir: string, restart: boolean, now: number): ResumeFailurePlan {
  if (restart) {
    return {
      outDir: outDir + '-r' + now.toString(),
      status: '恢复缓存无法安全续用，等待重新解析到新目录…',
      toStatus: '恢复缓存无法安全续用，将重新解析原链接到新目录…'
    };
  }
  return {
    outDir: outDir,
    status: '恢复凭据不可用，等待重新解析…',
    toStatus: '恢复凭据不可用，将重新解析原链接…'
  };
}

const RESUME_MODES: string[] = [
  'resumed_bytes', 'resumed_existing', 'redownloaded', 'reparse', 'reparse_reused',
  'new_directory', 'unknown', 'cancelled', 'failed', 'resuming'
];

/** 只采用桥接返回的明确证据；缺失或未知值一律标记 unknown，绝不凭“尝试过恢复”就写 resumed。 */
export function resolveResumeMode(dataMode: string, taskMode: string): string {
  if (dataMode.length > 0) {
    return RESUME_MODES.indexOf(dataMode) >= 0 ? dataMode : 'unknown';
  }
  if (taskMode === 'resuming') {
    return 'unknown';
  }
  return taskMode.length > 0 ? taskMode : 'unknown';
}

export function isActuallyResumed(mode: string): boolean {
  return mode === 'resumed_bytes' || mode === 'resumed_existing';
}
