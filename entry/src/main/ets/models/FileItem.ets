export interface FileItem {
  path: string;
  name: string;
  size: number;
  mtime: number;
  category: string;
  source: string;
  displayPath: string;
}

export function kindOfName(name: string): string {
  const dot = name.lastIndexOf('.');
  const ext = dot >= 0 ? name.substring(dot + 1).toLowerCase() : '';
  if (['mp4', 'mkv', 'mov', 'webm', 'ts', 'm4v', 'avi', 'flv'].indexOf(ext) >= 0) {
    return 'video';
  }
  if (['mp3', 'flac', 'm4a', 'wav', 'aac', 'ogg', 'opus'].indexOf(ext) >= 0) {
    return 'audio';
  }
  if (['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp', 'heic'].indexOf(ext) >= 0) {
    return 'image';
  }
  if (['pdf', 'txt', 'md', 'doc', 'docx', 'xls', 'xlsx', 'csv', 'epub', 'html', 'srt', 'ass', 'vtt', 'json'].indexOf(ext) >= 0) {
    return 'document';
  }
  return 'other';
}

export function categoryLabel(kind: string): string {
  if (kind === 'video') {
    return '视频';
  }
  if (kind === 'audio') {
    return '音频';
  }
  if (kind === 'image') {
    return '图片';
  }
  if (kind === 'document') {
    return '文档';
  }
  return '其他';
}
