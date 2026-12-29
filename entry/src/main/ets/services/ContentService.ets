export interface CommentOptions {
  sort: string;
  max_main: number;
  sub_mode: string;
  sub_limit: number;
  images: boolean;
  image_quality: string;
  avatars: boolean;
  formats: string[];
}

export interface CommentProgress {
  count?: number;
  count_goal?: number;
  main?: number;
  main_target?: number;
  main_total?: number;
  sub?: number;
  sub_target?: number;
  media?: number;
  media_total?: number;
  phase?: string;
  note?: string;
}

export interface CommentFetchResult {
  ok?: boolean;
  error?: string;
  need_login?: boolean;
  out_dir?: string;
  folder?: string;
  files?: Record<string, string>;
  title?: string;
  n_main?: number;
  n_sub?: number;
  n_pics?: number;
  stopped?: string;
  notes?: string[];
}

export interface CommentFileItem {
  format: string;
  label: string;
  path: string;
}

export interface DanmakuReply {
  xml?: string;
  layout?: string;
  count?: number;
  error?: string;
}

export class ContentService {
  static defaultOptions(): CommentOptions {
    return {
      sort: 'hot', max_main: 200, sub_mode: 'limit', sub_limit: 20,
      images: true, image_quality: 'compressed', avatars: true, formats: ['html']
    };
  }

  static commentsSupported(url: string): boolean {
    const u = url.toLowerCase();
    return u.indexOf('bilibili.com') >= 0 || u.indexOf('b23.tv') >= 0 ||
      u.indexOf('youtube.com') >= 0 || u.indexOf('youtu.be') >= 0 ||
      u.indexOf('douyin.com') >= 0 || u.indexOf('iesdouyin.com') >= 0;
  }

  static buildOptionsJson(opts: CommentOptions): string {
    return JSON.stringify(opts);
  }

  static resultFiles(res: CommentFetchResult): CommentFileItem[] {
    const out: CommentFileItem[] = [];
    if (!res.out_dir || !res.files) {
      return out;
    }
    const formats: string[] = ['html', 'xlsx', 'csv'];
    const labels: string[] = ['网页（含图）', 'Excel 表格', 'CSV 表格'];
    for (let i = 0; i < formats.length; i++) {
      const name = res.files[formats[i]] ?? '';
      if (name.length > 0) {
        out.push({ format: formats[i], label: labels[i], path: res.out_dir + '/' + name });
      }
    }
    return out;
  }

  static progressText(obj: Object | null): string {
    if (obj === null || obj === undefined) {
      return '';
    }
    const p = obj as CommentProgress;
    const parts: string[] = [];
    if (p.phase && p.phase.length > 0) {
      parts.push(p.phase);
    }
    if ((p.main_total ?? 0) > 0) {
      parts.push('主评论 ' + (p.main ?? 0) + '/' + (p.main_total ?? 0));
    } else if ((p.main ?? 0) > 0) {
      parts.push('主评论 ' + (p.main ?? 0));
    }
    if ((p.sub ?? 0) > 0) {
      parts.push('回复 ' + (p.sub ?? 0));
    }
    if ((p.media_total ?? 0) > 0) {
      parts.push('图片/表情 ' + (p.media ?? 0) + '/' + (p.media_total ?? 0));
    }
    if (p.note && p.note.length > 0) {
      parts.push(p.note);
    }
    return parts.join(' · ');
  }
}
