import { FileItem } from '../../models/FileItem';
import { MediaInfo, MediaService } from '../../services/MediaService';
import { MediaProcessRequest } from 'libffmpegwrap.so';
import { Radius, Space, Type } from '../../design/Tokens';
import { AppCard, EmptyState, PillTag } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { QButton } from '../../components/ui/Controls';
import { SubPageHeader } from '../../components/ui/SettingsWidgets';

interface MediaToolFile {
  file: FileItem;
  label: string;
}

@Component
export struct MediaToolsPage {
  @Prop files: FileItem[] = [];
  @Prop glassEnabled: boolean = true;
  onBack: () => void = () => {};
  @State mode: string = 'extract';
  @State stage: string = 'source';
  @State sourcePath: string = '';
  @State sourceTitle: string = '';
  @State audioPath: string = '';
  @State audioTitle: string = '';
  @State target: string = 'mp3';
  @State busy: boolean = false;
  @State message: string = '';
  @State infoText: string = '';
  @State progressText: string = '';
  private progressTimer: number = -1;
  private alive: boolean = true;

  aboutToDisappear(): void {
    this.alive = false;
    this.stopProgress();
  }

  private stopProgress(): void {
    if (this.progressTimer >= 0) {
      clearInterval(this.progressTimer);
      this.progressTimer = -1;
    }
  }

  private mediaFiles(): MediaToolFile[] {
    const out: MediaToolFile[] = [];
    for (let i = 0; i < this.files.length; i++) {
      const f = this.files[i];
      if (f.category === 'video' || f.category === 'audio') {
        out.push({ file: f, label: f.category === 'video' ? '视频' : '音频' });
      }
    }
    return out;
  }

  private baseName(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  private extName(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot) : '';
  }

  private outputPath(file: FileItem, suffix: string, ext: string): string {
    const slash = file.path.lastIndexOf('/');
    const dir = slash >= 0 ? file.path.substring(0, slash) : '';
    const base = this.baseName(file.name);
    return dir + '/' + base + suffix + ext;
  }

  private probe(file: FileItem): void {
    const info: MediaInfo | null = MediaService.probe(file.path);
    if (info === null) {
      this.infoText = '无法读取媒体信息，文件可能已移动、损坏或格式暂不受支持。';
      return;
    }
    const lines: string[] = [];
    lines.push('容器：' + (info.format.length > 0 ? info.format : '未知') + ' · 时长 ' + info.duration.toFixed(1) + ' 秒');
    if (info.bitrate > 0) {
      lines.push('总码率：' + Math.round(info.bitrate / 1000).toString() + ' kbps');
    }
    for (let i = 0; i < info.streams.length; i++) {
      const s = info.streams[i];
      if (s.type === 'video') {
        lines.push('视频 #' + s.index.toString() + '：' + s.codec + ' · ' + s.width.toString() + '×' + s.height.toString() +
          (s.fps > 0 ? ' · ' + s.fps.toFixed(1) + ' fps' : ''));
      } else if (s.type === 'audio') {
        lines.push('音频 #' + s.index.toString() + '：' + s.codec +
          (s.sample_rate > 0 ? ' · ' + s.sample_rate.toString() + ' Hz' : '') +
          (s.channels > 0 ? ' · ' + s.channels.toString() + ' 声道' : ''));
      } else {
        lines.push('轨道 #' + s.index.toString() + '：' + s.type + ' · ' + s.codec);
      }
    }
    this.infoText = lines.join('\n');
  }

  private startProgress(): void {
    this.stopProgress();
    this.progressTimer = setInterval(() => {
      if (!this.alive || !this.busy) {
        return;
      }
      const p = MediaService.progress();
      if (p.running && p.totalMs > 0) {
        const pct = Math.max(0, Math.min(100, Math.round(p.doneMs * 100 / p.totalMs)));
        this.progressText = '处理中 ' + pct.toString() + '%';
      } else {
        this.progressText = '处理中…';
      }
    }, 400);
  }

  private async runProcess(request: MediaProcessRequest): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.message = '';
    this.progressText = '准备处理…';
    this.startProgress();
    try {
      const res = await MediaService.process(request);
      if (!this.alive) {
        return;
      }
      if (res.ok) {
        this.message = '处理完成：' + res.output + (res.doneMs > 0 ? '（耗时 ' + (res.doneMs / 1000).toFixed(1) + ' 秒）' : '');
      } else {
        this.message = '处理失败：' + (res.error.length > 0 ? res.error : '未返回错误信息');
      }
    } catch (e) {
      if (this.alive) {
        this.message = '处理失败：' + String(e);
      }
    }
    this.busy = false;
    this.progressText = '';
    this.stopProgress();
  }

  private extractAudio(): void {
    if (this.sourcePath.length === 0) {
      this.message = '请先选择要处理的媒体文件';
      return;
    }
    const file = this.findByPath(this.sourcePath);
    if (!file) {
      this.message = '源文件已不存在，请返回刷新文件列表';
      return;
    }
    const codec = MediaService.audioCodecFor(this.target, MediaService.probe(file.path));
    const req: MediaProcessRequest = {
      inputs: [file.path],
      output: this.outputPath(file, '_audio_' + Date.now().toString(), '.' + this.target),
      audioOnly: true,
      audioCodec: this.target === 'm4a' ? 'aac' : (codec.length > 0 ? codec : 'libmp3lame'),
      audioBitrate: this.target === 'flac' ? 0 : 192000,
      start: 0,
      duration: 0,
      title: file.name
    };
    this.runProcess(req);
  }

  private mergeAv(): void {
    if (this.sourcePath.length === 0 || this.audioPath.length === 0) {
      this.message = '合流需要分别选择视频源和音频源，且音频源不能与视频源相同';
      return;
    }
    if (this.sourcePath === this.audioPath) {
      this.message = '视频源与音频源不能是同一个文件；请重新选择音频源';
      return;
    }
    const video = this.findByPath(this.sourcePath);
    if (!video) {
      this.message = '视频源已不存在，请返回刷新文件列表';
      return;
    }
    const req: MediaProcessRequest = {
      inputs: [video.path, this.audioPath],
      output: this.outputPath(video, '_merged_' + Date.now().toString(), '.mp4'),
      audioOnly: false,
      audioCodec: 'copy',
      audioBitrate: 0,
      start: 0,
      duration: 0,
      title: video.name
    };
    this.runProcess(req);
  }

  private cancel(): void {
    MediaService.cancel();
    this.message = '已请求取消，正在收尾…';
  }

  private findByPath(path: string): FileItem | null {
    for (let i = 0; i < this.files.length; i++) {
      if (this.files[i].path === path) {
        return this.files[i];
      }
    }
    return null;
  }

  private chooseFile(file: FileItem): void {
    if (this.busy) {
      return;
    }
    if (this.mode === 'info') {
      this.sourcePath = file.path;
      this.sourceTitle = file.name;
      this.probe(file);
      return;
    }
    if (this.mode === 'merge' && this.stage === 'audio') {
      this.audioPath = file.path;
      this.audioTitle = file.name;
      this.stage = 'source';
      return;
    }
    this.sourcePath = file.path;
    this.sourceTitle = file.name;
    this.stage = this.mode === 'merge' ? 'audio' : 'source';
  }

  private fileList(): MediaToolFile[] {
    let rows: MediaToolFile[] = this.mediaFiles();
    if (this.mode === 'merge' && this.stage === 'audio') {
      rows = rows.filter((it: MediaToolFile) => it.file.category === 'audio' || it.file.path !== this.sourcePath);
    }
    return rows;
  }

  private modeTitle(): string {
    if (this.mode === 'info') {
      return '媒体信息';
    }
    if (this.mode === 'merge') {
      return '音视频合流';
    }
    return '音频提取';
  }

  private targetLabel(value: string): string {
    if (value === 'm4a') {
      return 'M4A (AAC)';
    }
    if (value === 'flac') {
      return 'FLAC 无损';
    }
    return 'MP3';
  }

  private stageHint(): string {
    if (this.mode === 'info') {
      return '选择下方任一媒体文件，即时查看容器、时长、编码与轨道信息。';
    }
    if (this.mode === 'merge') {
      return this.stage === 'audio' ? '已选择视频源，请选择要合入的音频源。' : '先选择视频源，再选择用于合流的音频源。';
    }
    return '选择媒体文件后，提取音轨为独立音频文件，不修改原文件。';
  }

  @Builder
  fileRow(item: MediaToolFile) {
    Row({ space: 12 }) {
      Stack() {
        AppIcon({ name: item.file.category === 'video' ? 'play' : 'media', glyphSize: 18,
          tint: item.file.category === 'video' ? $r('app.color.ds_primary_text') : $r('app.color.ds_success_text') })
      }
      .width(40)
      .height(40)
      .borderRadius(13)
      .backgroundColor($r('app.color.ds_chip_bg'))
      Column({ space: 3 }) {
        Text(item.file.name)
          .fontSize(Type.small)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(item.label + ' · ' + this.extName(item.file.name).toUpperCase() + (item.file.size > 0 ? ' · ' + Math.round(item.file.size / 1024).toString() + ' KB' : ''))
          .fontSize(11)
          .fontColor($r('app.color.ds_text_body'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.sourcePath === item.file.path || (this.mode === 'merge' && this.audioPath === item.file.path)) {
        PillTag({ text: this.mode === 'merge' && this.audioPath === item.file.path ? '音频源' : (this.mode === 'merge' ? '视频源' : '已选择') })
      }
    }
    .width('100%')
    .padding(12)
    .borderRadius(Radius.card)
    .backgroundColor(this.sourcePath === item.file.path || (this.mode === 'merge' && this.audioPath === item.file.path) ?
      $r('app.color.ds_selected_bg') : $r('app.color.ds_card_bg'))
    .border({ width: 1, color: $r('app.color.ds_divider') })
    .onClick(() => {
      this.chooseFile(item.file);
    })
    .accessibilityText('选择媒体文件 ' + item.file.name)
  }

  build() {
    Column() {
      Scroll() {
        Column({ space: 14 }) {
          SubPageHeader({ title: '媒体工具', subtitle: '本机进程内 FFmpeg · 原文件不会被改写', onBack: () => {
            this.onBack();
          } })
          Row({ space: 8 }) {
            QButton({ label: '音频提取', icon: 'media', compact: true, primary: this.mode === 'extract', onPress: () => {
              if (!this.busy) {
                this.mode = 'extract';
                this.stage = 'source';
                this.infoText = '';
                this.message = '';
              }
            } })
            QButton({ label: '音视频合流', icon: 'tasks', compact: true, primary: this.mode === 'merge', onPress: () => {
              if (!this.busy) {
                this.mode = 'merge';
                this.stage = 'source';
                this.audioPath = '';
                this.audioTitle = '';
                this.infoText = '';
                this.message = '';
              }
            } })
            QButton({ label: '媒体信息', icon: 'help', compact: true, primary: this.mode === 'info', onPress: () => {
              if (!this.busy) {
                this.mode = 'info';
                this.stage = 'source';
                this.infoText = '';
                this.message = '';
              }
            } })
          }
          .width('100%')

          AppCard({ radius: Radius.hero, pad: 16, glass: this.glassEnabled, elevated: true }) {
            Column({ space: 10 }) {
              Row({ space: 8 }) {
                AppIcon({ name: 'media', glyphSize: 20, tint: $r('app.color.ds_primary_text') })
                Text(this.modeTitle())
                  .fontSize(Type.cardTitle)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ds_text_primary'))
                  .layoutWeight(1)
                if (this.busy) {
                  PillTag({ text: this.progressText.length > 0 ? this.progressText : '处理中' })
                }
              }
              .width('100%')
              Text(this.stageHint())
                .fontSize(12)
                .fontColor($r('app.color.ds_text_body'))
                .lineHeight(18)
                .width('100%')
              if (this.sourceTitle.length > 0) {
                Text((this.mode === 'merge' && this.stage === 'audio' ? '视频源：' : '已选择：') + this.sourceTitle)
                  .fontSize(12)
                  .fontColor($r('app.color.ds_primary_text'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              if (this.mode === 'merge' && this.audioTitle.length > 0) {
                Text('音频源：' + this.audioTitle)
                  .fontSize(12)
                  .fontColor($r('app.color.ds_primary_text'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width('100%')
              }
              if (this.mode === 'extract') {
                Row({ space: 8 }) {
                  ForEach(['mp3', 'm4a', 'flac'], (value: string) => {
                    Text(this.targetLabel(value))
                      .fontSize(12)
                      .fontWeight(this.target === value ? FontWeight.Bold : FontWeight.Regular)
                      .fontColor(this.target === value ? $r('app.color.ds_primary_text') : $r('app.color.ds_text_body'))
                      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                      .borderRadius(12)
                      .backgroundColor(this.target === value ? $r('app.color.ds_selected_bg') : $r('app.color.ds_chip_bg'))
                      .onClick(() => {
                        if (!this.busy) {
                          this.target = value;
                        }
                      })
                  }, (value: string) => value)
                }
                .width('100%')
              }
              Row({ space: 8 }) {
                if (this.mode === 'extract') {
                  QButton({ label: this.busy ? '处理中…' : '开始提取', icon: 'download', primary: true, compact: true,
                    disabled: this.busy || this.sourcePath.length === 0, onPress: () => {
                      this.extractAudio();
                    } })
                } else if (this.mode === 'merge') {
                  QButton({ label: this.busy ? '处理中…' : '开始合流', icon: 'tasks', primary: true, compact: true,
                    disabled: this.busy || this.sourcePath.length === 0 || this.audioPath.length === 0, onPress: () => {
                      this.mergeAv();
                    } })
                }
                if (this.busy) {
                  QButton({ label: '取消处理', icon: 'close', compact: true, primary: false, onPress: () => {
                    this.cancel();
                  } })
                }
              }
              .width('100%')
              if (this.message.length > 0) {
                Text(this.message)
                  .fontSize(12)
                  .fontColor(this.message.indexOf('失败') >= 0 || this.message.indexOf('需要') >= 0 ? $r('app.color.ds_error_text') : $r('app.color.ds_text_body'))
                  .lineHeight(18)
                  .width('100%')
              }
            }
            .width('100%')
          }

          if (this.infoText.length > 0) {
            AppCard({ radius: Radius.card, pad: 14, glass: false }) {
              Column({ space: 6 }) {
                Text('媒体信息结果')
                  .fontSize(Type.small)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.ds_text_primary'))
                Text(this.infoText)
                  .fontSize(12)
                  .fontColor($r('app.color.ds_text_body'))
                  .lineHeight(20)
                  .width('100%')
              }
              .width('100%')
            }
          }

          if (this.fileList().length === 0) {
            EmptyState({
              icon: 'media',
              title: this.mode === 'info' ? '还没有可检测的媒体文件' : '还没有可处理的媒体文件',
              description: '请先完成一次下载，再回到这里选择视频或音频文件。'
            })
          } else {
            Column({ space: 8 }) {
              ForEach(this.fileList(), (item: MediaToolFile) => {
                this.fileRow(item)
              }, (item: MediaToolFile) => item.file.path)
            }
            .width('100%')
          }
          Column().height(96)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 8 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.ds_page_bg'))
  }
}
