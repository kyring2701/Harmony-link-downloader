import { FileItem, categoryLabel } from '../../models/FileItem';
import { Radius, Space, Type } from '../../design/Tokens';
import { formatBytes } from '../../design/Format';
import { AppCard, EmptyState, PillTag } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { FilterTabs, QButton, SearchField } from '../../components/ui/Controls';
import { PageHeading } from '../../components/ui/SettingsWidgets';

@Component
export struct FilesPage {
  @Prop files: FileItem[] = [];
  @Prop saveDir: string = '';
  @Prop scanning: boolean = false;
  @Prop glassEnabled: boolean = true;
  @Link expandedPath: string;
  @State search: string = '';
  @State categoryIndex: number = 0;
  onOpenFile: (file: FileItem) => void = (file: FileItem) => {};
  onShareFile: (file: FileItem) => void = (file: FileItem) => {};
  onSaveAs: (file: FileItem) => void = (file: FileItem) => {};
  onDeleteFile: (file: FileItem) => void = (file: FileItem) => {};
  onRefresh: () => void = () => {};
  onOpenHistory: () => void = () => {};
  onOpenStorage: () => void = () => {};
  onCopyPath: (path: string) => void = (path: string) => {};

  private categories: string[] = ['all', 'video', 'audio', 'image', 'document', 'other'];

  private visible(): FileItem[] {
    const q = this.search.trim().toLowerCase();
    const kind = this.categories[this.categoryIndex] ?? 'all';
    const out: FileItem[] = [];
    for (let i = 0; i < this.files.length; i++) {
      const f = this.files[i];
      if (kind !== 'all' && f.category !== kind) {
        continue;
      }
      if (q.length > 0 && f.name.toLowerCase().indexOf(q) < 0 && f.displayPath.toLowerCase().indexOf(q) < 0) {
        continue;
      }
      out.push(f);
    }
    return out;
  }

  private totalBytes(): number {
    let n = 0;
    for (let i = 0; i < this.files.length; i++) {
      n += this.files[i].size;
    }
    return n;
  }

  private baseName(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  private extName(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot) : '';
  }

  private iconOf(kind: string): string {
    if (kind === 'video') {
      return 'play';
    }
    if (kind === 'audio') {
      return 'media';
    }
    if (kind === 'image') {
      return 'star';
    }
    if (kind === 'document') {
      return 'files';
    }
    return 'download';
  }

  private tintOf(kind: string): ResourceColor {
    if (kind === 'video') {
      return $r('app.color.ds_primary_text');
    }
    if (kind === 'audio') {
      return $r('app.color.ds_success_text');
    }
    if (kind === 'image') {
      return $r('app.color.ds_warning_text');
    }
    return $r('app.color.ds_text_secondary');
  }

  private dateText(ms: number): string {
    if (ms <= 0) {
      return '时间未知';
    }
    const d = new Date(ms);
    const pad = (n: number): string => n.toString().padStart(2, '0');
    return d.getFullYear().toString() + '-' + pad(d.getMonth() + 1) + '-' + pad(d.getDate()) + ' ' +
      pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  private categorySummary(): string {
    const parts: string[] = [];
    const keys = ['video', 'audio', 'image', 'document', 'other'];
    for (let k = 0; k < keys.length; k++) {
      let n = 0;
      for (let i = 0; i < this.files.length; i++) {
        if (this.files[i].category === keys[k]) {
          n++;
        }
      }
      if (n > 0) {
        parts.push(categoryLabel(keys[k]) + ' ' + n.toString());
      }
    }
    return parts.length > 0 ? parts.join(' · ') : '下载完成的内容会自动汇集到这里';
  }

  @Builder
  fileCard(file: FileItem) {
    Column({ space: 10 }) {
      Row({ space: 12 }) {
        Stack() {
          AppIcon({ name: this.iconOf(file.category), glyphSize: 20, tint: this.tintOf(file.category) })
        }
        .width(44)
        .height(44)
        .borderRadius(15)
        .backgroundColor($r('app.color.ds_chip_bg'))
        Column({ space: 4 }) {
          Row() {
            Text(this.baseName(file.name))
              .fontSize(Type.small)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Text(this.extName(file.name))
              .fontSize(11)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_text_secondary'))
              .maxLines(1)
          }
          .width('100%')
          Row({ space: 6 }) {
            Text(formatBytes(file.size))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
            Text('·')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
            Text(this.dateText(file.mtime))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .maxLines(1)
            Blank()
            PillTag({ text: categoryLabel(file.category) })
          }
          .width('100%')
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        AppIcon({ name: this.expandedPath === file.path ? 'back' : 'next', glyphSize: 15, tint: $r('app.color.ds_text_muted') })
      }
      .width('100%')
      if (this.expandedPath === file.path) {
        Column({ space: 8 }) {
          Row() {
            Text('相对位置')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
            Blank()
            Text(file.displayPath)
              .fontSize(11)
              .fontColor($r('app.color.ds_text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: '68%' })
          }
          .width('100%')
          Text('完整路径仅保存在应用私有目录；点击复制可方便排查或导出。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
            .lineHeight(16)
          Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            QButton({ label: '打开', icon: 'play', compact: true, primary: true, onPress: () => {
              this.onOpenFile(file);
            } })
            QButton({ label: '分享', compact: true, primary: false, onPress: () => {
              this.onShareFile(file);
            } })
            QButton({ label: '导出副本', icon: 'download', compact: true, primary: false, onPress: () => {
              this.onSaveAs(file);
            } })
            QButton({ label: '复制路径', compact: true, primary: false, onPress: () => {
              this.onCopyPath(file.path);
            } })
            QButton({ label: '删除实际文件', icon: 'trash', compact: true, primary: false, danger: true, onPress: () => {
              this.onDeleteFile(file);
            } })
          }
        }
        .width('100%')
        .padding({ top: 10 })
        .border({ width: { top: 1 }, color: $r('app.color.ds_divider') })
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(Radius.card)
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: 1, color: this.expandedPath === file.path ? $r('app.color.ds_primary') : $r('app.color.ds_divider') })
    .onClick(() => {
      this.expandedPath = this.expandedPath === file.path ? '' : file.path;
    })
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Row() {
          PageHeading({ title: '文件', subtitle: '已下载的内容，都在这里' })
            .layoutWeight(1)
          QButton({ label: '刷新', icon: 'refresh', compact: true, primary: false, loading: this.scanning, onPress: () => {
            this.onRefresh();
          } })
        }
        .width('100%')
        AppCard({ radius: Radius.hero, pad: 16, glass: this.glassEnabled, elevated: true }) {
          Row() {
            Column({ space: 4 }) {
              Text('应用内文件占用')
                .fontSize(Type.caption)
                .fontColor($r('app.color.ds_text_body'))
              Text(formatBytes(this.totalBytes()))
                .fontSize(26)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_text_primary'))
              Text(this.categorySummary())
                .fontSize(11)
                .fontColor($r('app.color.ds_text_muted'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)
            Column({ space: 4 }) {
              Text(this.files.length.toString())
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor($r('app.color.ds_primary_text'))
              Text('个文件')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
            }
            .alignItems(HorizontalAlign.End)
          }
          .width('100%')
          Row({ space: 8 }) {
            QButton({ label: '历史记录', icon: 'history', compact: true, primary: false, onPress: () => {
              this.onOpenHistory();
            } })
            QButton({ label: '存储设置', icon: 'settings', compact: true, primary: false, onPress: () => {
              this.onOpenStorage();
            } })
          }
          .width('100%')
          .margin({ top: 12 })
          Text(this.saveDir.length > 0 ? '已设置自动另存目录' : '默认保存到应用沙箱，可以在存储设置中更改')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
            .margin({ top: 8 })
        }
        SearchField({ value: $search, placeholder: '搜索文件名或位置', onSearch: () => {} })
        FilterTabs({
          selected: this.categoryIndex,
          labels: ['全部', '视频', '音频', '图片', '文档', '其他'],
          onChange: (index: number) => {
            this.categoryIndex = index;
          }
        })
        if (this.visible().length > 0) {
          ForEach(this.visible(), (file: FileItem) => {
            this.fileCard(file)
          }, (file: FileItem) => file.path + '|' + file.mtime.toString() + '|' + file.size.toString())
        } else {
          EmptyState({
            icon: 'files',
            title: this.files.length === 0 ? '还没有本地文件' : '没有找到匹配的文件',
            description: this.files.length === 0 ? '完成下载后，视频、音频、图片和文档会按类型自动整理在这里。' :
              '试试切换分类，或清空搜索关键词。',
            actionText: this.files.length === 0 ? '查看历史记录' : '',
            onAction: () => {
              this.onOpenHistory();
            }
          })
        }
        Column().height(108)
      }
      .width('100%')
      .padding({ left: Space.page, right: Space.page, top: 14 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }
}
