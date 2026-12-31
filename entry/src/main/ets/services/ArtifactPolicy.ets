import { SubFile } from '../models/AppModels';

export type DownloadArtifactRole = 'gallery' | 'paired-av' | 'single-media' | 'attachments' | 'empty';

export interface DownloadArtifactInput {
  files?: string[];
  choice?: string;
  gallery?: boolean;
}

export interface DownloadArtifactPlan {
  role: DownloadArtifactRole;
  files: string[];
  /** 仅明确配对的音视频两路流，按 [video, audio] 顺序交给原生无损合流。 */
  mergeInputs: string[];
  /** 字幕独立于媒体产物，由导出服务逐个复制，绝不参与合流。 */
  subtitleCount: number;
}

function cleanFiles(input: string[] | undefined): string[] {
  const out: string[] = [];
  if (!input) {
    return out;
  }
  for (let i = 0; i < input.length; i++) {
    const p = input[i];
    if (typeof p === 'string' && p.length > 0) {
      out.push(p);
    }
  }
  return out;
}

function parseChoice(choice: string | undefined): Object[] | null {
  if (!choice || choice.length === 0) {
    return null;
  }
  try {
    const parsed = JSON.parse(choice) as Object;
    return Array.isArray(parsed) ? parsed as Object[] : null;
  } catch (e) {
    return null;
  }
}

/**
 * 根据桥接层返回的显式角色（gallery / choice）决定产物处理方式。
 * 不再用“文件数 > 1”猜测；图集多图不是音视频，字幕也不进入合流。
 */
export function planDownloadArtifacts(input: DownloadArtifactInput, subs?: SubFile[]): DownloadArtifactPlan {
  const files = cleanFiles(input.files);
  const subCount = subs ? subs.length : 0;
  const choice = parseChoice(input.choice);
  const kind = choice && choice.length > 0 && typeof choice[0] === 'string' ? choice[0] as string : '';
  const format = choice && choice.length > 1 && typeof choice[1] === 'string' ? choice[1] as string : '';
  const streams = choice && choice.length > 2 && Array.isArray(choice[2]) ? (choice[2] as Object[]) : [];
  const isGallery = input.gallery === true || kind === 'gallery' || format.indexOf('gallery') === 0;
  if (files.length === 0) {
    return { role: 'empty', files: files, mergeInputs: [], subtitleCount: subCount };
  }
  if (isGallery) {
    return { role: 'gallery', files: files, mergeInputs: [], subtitleCount: subCount };
  }
  // 只有 choice 明确记录“视频 + 单路音频”且恰好下载两路文件时才允许合流。
  if (files.length === 2 && kind === 'video' && streams.length === 2) {
    return { role: 'paired-av', files: files, mergeInputs: [files[0], files[1]], subtitleCount: subCount };
  }
  if (files.length === 1) {
    return { role: 'single-media', files: files, mergeInputs: [], subtitleCount: subCount };
  }
  return { role: 'attachments', files: files, mergeInputs: [], subtitleCount: subCount };
}

/** 导出文件名是否保留原文件名（图集不能被帖子标题覆盖成单个文件名）。 */
export function artifactPreservesNames(plan: DownloadArtifactPlan): boolean {
  return plan.role !== 'single-media' && plan.role !== 'paired-av';
}
