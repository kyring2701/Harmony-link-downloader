import { FileItem, categoryLabel } from '../../models/FileItem';
import { accentPrimary, accentSelectedBg } from '../../utils/Theme';
import { Space, Type } from '../../design/Tokens';
import { formatBytes } from '../../design/Format';
import { AppIcon } from '../../components/ui/Icon';
import { FilterTabs, QButton, RoundIconButton, SearchField } from '../../components/ui/Controls';

@Component
export struct FilesPage {
  @Prop files: FileItem[] = [];
  @Prop saveDir: string = '';
  @Prop scanning: boolean = false;
  @Prop glassEnabled: boolean = true;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('systemDark') systemDark: boolean = false;
  @Link expandedPath: string;
  @Link selectMode: boolean;
  @Link selectedPaths: string[];
  @Link searchOpen: boolean;
  @State search: string = '';
  @State categoryIndex: number = 0;
  @State sortIndex: number = 0;
  @State gridMode: boolean = false;
  onOpenFile: (file: FileItem) => void = (file: FileItem) => {};
  onShareFile: (file: FileItem) => void = (file: FileItem) => {};
  onSaveAs: (file: FileItem) => void = (file: FileItem) => {};
  onDeleteFile: (file: FileItem) => void = (file: FileItem) => {};
  onRefresh: () => void = () => {};
  onOpenHistory: () => void = () => {};
  onOpenStorage: () => void = () => {};
  onCopyPath: (path: string) => void = (path: string) => {};

  private categoryKey(index: number): string {
    if (index === 1) {
      return 'video';
    }
    if (index === 2) {
      return 'audio';
    }
    if (index === 3) {
      return 'image';
    }
    if (index === 4) {
      return 'other';
    }
    return 'all';
  }

  private visible(): FileItem[] {
    const q = this.search.trim().toLowerCase();
    const kind = this.categoryKey(this.categoryIndex);
    const out: FileItem[] = [];
    for (let i = 0; i < this.files.length; i++) {
      const f = this.files[i];
      if (!this.isSavedFile(f.name)) {
        continue;
      }
      if (kind !== 'all') {
        if (kind === 'other') {
          if (f.category !== 'document' && f.category !== 'other') {
            continue;
          }
        } else if (f.category !== kind) {
          continue;
        }
      }
      if (q.length > 0 && f.name.toLowerCase().indexOf(q) < 0 && f.displayPath.toLowerCase().indexOf(q) < 0) {
        continue;
      }
      out.push(f);
    }
    if (this.sortIndex === 1) {
      out.sort((a: FileItem, b: FileItem) => a.name.localeCompare(b.name));
    } else if (this.sortIndex === 2) {
      out.sort((a: FileItem, b: FileItem) => b.size - a.size);
    } else {
      out.sort((a: FileItem, b: FileItem) => b.mtime - a.mtime);
    }
    return out;
  }

  private totalBytes(): number {
    let n = 0;
    for (let i = 0; i < this.files.length; i++) {
      if (this.isSavedFile(this.files[i].name)) {
        n += this.files[i].size;
      }
    }
    return n;
  }

  private isSavedFile(name: string): boolean {
    const lower = name.toLowerCase();
    return lower.indexOf('.part') < 0 && lower.indexOf('.vstate') < 0 && lower.indexOf('.tmp') < 0 &&
      !lower.endsWith('.download') && !lower.endsWith('.ytdl');
  }

  private baseName(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }

  private extName(name: string): string {
    const dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(dot + 1).toUpperCase() : '';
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

  private dateText(ms: number): string {
    if (ms <= 0) {
      return '时间未知';
    }
    const d = new Date(ms);
    const pad = (n: number): string => n.toString().padStart(2, '0');
    return (d.getMonth() + 1).toString().padStart(2, '0') + '-' + pad(d.getDate()) + ' ' +
      pad(d.getHours()) + ':' + pad(d.getMinutes());
  }

  private isSelected(path: string): boolean {
    return this.selectedPaths.indexOf(path) >= 0;
  }

  private enterSelect(file: FileItem): void {
    this.selectMode = true;
    this.expandedPath = '';
    if (!this.isSelected(file.path)) {
      this.selectedPaths = [...this.selectedPaths, file.path];
    }
  }

  private toggleSelect(file: FileItem): void {
    if (this.isSelected(file.path)) {
      this.selectedPaths = this.selectedPaths.filter((item: string) => item !== file.path);
    } else {
      this.selectedPaths = [...this.selectedPaths, file.path];
    }
  }

  private exitSelect(): void {
    this.selectMode = false;
    this.selectedPaths = [];
  }

  private selectAllVisible(): void {
    const all: string[] = [];
    const list = this.visible();
    for (let i = 0; i < list.length; i++) {
      all.push(list[i].path);
    }
    this.selectedPaths = all;
  }

  private selectedFiles(): FileItem[] {
    const out: FileItem[] = [];
    for (let i = 0; i < this.files.length; i++) {
      if (this.isSelected(this.files[i].path)) {
        out.push(this.files[i]);
      }
    }
    return out;
  }

  private shareSelected(): void {
    const list = this.selectedFiles();
    for (let i = 0; i < list.length; i++) {
      this.onShareFile(list[i]);
    }
  }

  private saveSelected(): void {
    const list = this.selectedFiles();
    for (let i = 0; i < list.length; i++) {
      this.onSaveAs(list[i]);
    }
  }

  private deleteSelected(): void {
    const list = this.selectedFiles();
    this.exitSelect();
    for (let i = 0; i < list.length; i++) {
      this.onDeleteFile(list[i]);
    }
  }

  private copySelectedPaths(): void {
    let text = '';
    const list = this.selectedFiles();
    for (let i = 0; i < list.length; i++) {
      text += (i > 0 ? '\n' : '') + list[i].path;
    }
    if (text.length > 0) {
      this.onCopyPath(text);
    }
  }

  private expandedFile(): FileItem | null {
    for (let i = 0; i < this.files.length; i++) {
      if (this.files[i].path === this.expandedPath) {
        return this.files[i];
      }
    }
    return null;
  }

  private fileMenuItems(): MenuElement[] {
    return [
      { value: this.gridMode ? '切换为列表视图' : '切换为网格视图', action: () => { this.gridMode = !this.gridMode; } },
      { value: '按时间排序', action: () => { this.sortIndex = 0; } },
      { value: '按名称排序', action: () => { this.sortIndex = 1; } },
      { value: '按大小排序', action: () => { this.sortIndex = 2; } },
      { value: '刷新文件', action: () => { this.onRefresh(); } },
      { value: '历史记录', action: () => { this.onOpenHistory(); } },
      { value: '存储位置', action: () => { this.onOpenStorage(); } }
    ];
  }

  private selectMenuItems(): MenuElement[] {
    return [
      { value: '复制路径', action: () => { this.copySelectedPaths(); } },
      { value: '全选当前列表', action: () => { this.selectAllVisible(); } },
      { value: '取消选择', action: () => { this.exitSelect(); } }
    ];
  }

  private sortLabel(): string {
    if (this.sortIndex === 1) {
      return '名称';
    }
    if (this.sortIndex === 2) {
      return '大小';
    }
    return '时间';
  }

  @Builder
  header() {
    if (this.selectMode) {
      Row({ space: 6 }) {
        Text('已选 ' + this.selectedPaths.length.toString() + ' 项')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
          .layoutWeight(1)
        QButton({ label: '全选', compact: true, primary: false, onPress: () => { this.selectAllVisible(); } })
        QButton({ label: '取消', compact: true, primary: false, onPress: () => { this.exitSelect(); } })
      }
      .width('100%')
      .height(52)
    } else {
      Row() {
        Text('文件')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.ds_text_primary'))
        Blank()
        RoundIconButton({
          icon: 'search',
          plain: true,
          label: this.searchOpen ? '关闭搜索' : '搜索文件',
          onPress: () => {
            this.searchOpen = !this.searchOpen;
            if (!this.searchOpen) {
              this.search = '';
            }
          }
        })
        RoundIconButton({ icon: 'more', plain: true, label: '排序、视图与更多' })
          .bindMenu(this.fileMenuItems())
      }
      .width('100%')
      .height(52)
    }
  }

  @Builder
  fileRow(file: FileItem) {
    Row({ space: 12 }) {
      if (this.selectMode) {
        Stack() {
          if (this.isSelected(file.path)) {
            AppIcon({ name: 'check', glyphSize: 15, tint: $r('app.color.ds_on_primary') })
          }
        }
        .width(22)
        .height(22)
        .borderRadius(11)
        .backgroundColor(this.isSelected(file.path) ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_chip_bg'))
        .border({ width: 1, color: this.isSelected(file.path) ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_divider') })
      }
      Stack() {
        AppIcon({ name: this.iconOf(file.category), glyphSize: 19, tint: $r('app.color.ds_text_body') })
      }
      .width(42)
      .height(42)
      .borderRadius(13)
      .backgroundColor($r('app.color.ds_chip_bg'))

      Column({ space: 3 }) {
        Row({ space: 5 }) {
          Text(this.baseName(file.name))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.extName(file.name).length > 0) {
            Text(this.extName(file.name))
              .fontSize(10)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.ds_text_muted'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .borderRadius(5)
              .backgroundColor($r('app.color.ds_chip_bg'))
          }
        }
        .width('100%')
        Text(formatBytes(file.size) + ' · ' + this.dateText(file.mtime) + ' · ' + categoryLabel(file.category))
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_body'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.selectMode) {
        Column().width(4)
      } else {
        RoundIconButton({
          icon: 'more',
          diameter: 34,
          plain: true,
          label: '文件操作：' + file.name,
          onPress: () => {
            this.expandedPath = file.path;
          }
        })
      }
    }
    .width('100%')
    .padding({ left: this.selectMode ? 10 : 14, right: 8, top: 11, bottom: 11 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.selectMode && this.isSelected(file.path) ? accentSelectedBg(this.uiAccentColor, this.uiThemeMode) : Color.Transparent)
    .onClick(() => {
      if (this.selectMode) {
        this.toggleSelect(file);
      } else {
        this.onOpenFile(file);
      }
    })
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction(() => {
          this.enterSelect(file);
        })
    )
  }

  @Builder
  gridCard(file: FileItem) {
    Column({ space: 8 }) {
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          AppIcon({ name: this.iconOf(file.category), glyphSize: 30, tint: $r('app.color.ds_text_secondary') })
        }
        .width('100%')
        .height(92)
        .justifyContent(FlexAlign.Center)
        .borderRadius(13)
        .backgroundColor($r('app.color.ds_chip_bg'))
        if (this.selectMode) {
          Stack() {
            if (this.isSelected(file.path)) {
              AppIcon({ name: 'check', glyphSize: 12, tint: $r('app.color.ds_on_primary') })
            }
          }
          .width(21)
          .height(21)
          .borderRadius(11)
          .backgroundColor(this.isSelected(file.path) ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_card_bg'))
          .border({ width: 1, color: this.isSelected(file.path) ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : $r('app.color.ds_divider') })
          .margin({ top: 8, right: 8 })
        } else {
          RoundIconButton({ icon: 'more', diameter: 30, plain: true, label: '文件操作：' + file.name, onPress: () => {
            this.expandedPath = file.path;
          } })
            .margin({ top: 4, right: 4 })
        }
      }
      .width('100%')

      Text(this.baseName(file.name))
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ds_text_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
      Text(formatBytes(file.size) + ' · ' + categoryLabel(file.category))
        .fontSize(11)
        .fontColor($r('app.color.ds_text_body'))
        .maxLines(1)
        .width('100%')
    }
    .width('48.5%')
    .padding(9)
    .borderRadius(18)
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: this.selectMode && this.isSelected(file.path) ? 1 : 0,
      color: this.selectMode && this.isSelected(file.path) ? accentPrimary(this.uiAccentColor, this.uiThemeMode) : Color.Transparent })
    .onClick(() => {
      if (this.selectMode) {
        this.toggleSelect(file);
      } else {
        this.onOpenFile(file);
      }
    })
    .gesture(
      LongPressGesture({ repeat: false })
        .onAction(() => {
          this.enterSelect(file);
        })
    )
  }

  @Builder
  selectionBar() {
    Row({ space: 6 }) {
      Text('已选 ' + this.selectedPaths.length.toString() + ' 项')
        .fontSize(Type.caption)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ds_text_primary'))
        .padding({ left: 8, right: 2 })
      Blank()
      QButton({ label: '分享', compact: true, primary: false, disabled: this.selectedPaths.length === 0, onPress: () => {
        this.shareSelected();
      } })
      QButton({ label: '导出', icon: 'download', compact: true, primary: false, disabled: this.selectedPaths.length === 0, onPress: () => {
        this.saveSelected();
      } })
      QButton({ label: '删除', icon: 'trash', compact: true, primary: false, danger: true, disabled: this.selectedPaths.length === 0, onPress: () => {
        this.deleteSelected();
      } })
      RoundIconButton({ icon: 'more', diameter: 36, label: '更多文件操作' })
        .bindMenu(this.selectMenuItems())
    }
    .width('94%')
    .padding({ left: 12, right: 8, top: 8, bottom: 8 })
    .borderRadius(28)
    .backgroundColor($r('app.color.ds_glass_tint'))
    .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE)
    .border({ width: 1, color: $r('app.color.ds_glass_stroke') })
    .shadow({ radius: 20, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: 4 })
    .margin({ bottom: 18 })
  }

  @Builder
  actionSheet(file: FileItem) {
    Column({ space: 0 }) {
      Column()
        .width(36)
        .height(4)
        .borderRadius(2)
        .backgroundColor($r('app.color.ds_divider'))
        .margin({ top: 8, bottom: 8 })
      Row({ space: 10 }) {
        Stack() {
          AppIcon({ name: this.iconOf(file.category), glyphSize: 20, tint: $r('app.color.ds_text_body') })
        }
        .width(42)
        .height(42)
        .borderRadius(13)
        .backgroundColor($r('app.color.ds_chip_bg'))
        Column({ space: 2 }) {
          Text(this.baseName(file.name))
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(formatBytes(file.size) + ' · ' + categoryLabel(file.category) + ' · ' + this.dateText(file.mtime))
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_text_body'))
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        RoundIconButton({ icon: 'close', diameter: 34, plain: true, label: '关闭文件操作', onPress: () => {
          this.expandedPath = '';
        } })
      }
      .width('100%')
      .padding({ left: 16, right: 8, bottom: 10 })

      Column() {
        Row({ space: 12 }) {
          AppIcon({ name: 'play', glyphSize: 18, tint: $r('app.color.ds_text_primary') })
          Text('打开')
            .fontSize(15)
            .fontColor($r('app.color.ds_text_primary'))
            .layoutWeight(1)
        }
        .width('100%')
        .height(46)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.expandedPath = '';
          this.onOpenFile(file);
        })
        Row({ space: 12 }) {
          AppIcon({ name: 'next', glyphSize: 18, tint: $r('app.color.ds_text_primary') })
          Text('分享')
            .fontSize(15)
            .fontColor($r('app.color.ds_text_primary'))
            .layoutWeight(1)
        }
        .width('100%')
        .height(46)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.expandedPath = '';
          this.onShareFile(file);
        })
        Row({ space: 12 }) {
          AppIcon({ name: 'download', glyphSize: 18, tint: $r('app.color.ds_text_primary') })
          Text('导出副本')
            .fontSize(15)
            .fontColor($r('app.color.ds_text_primary'))
            .layoutWeight(1)
        }
        .width('100%')
        .height(46)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.expandedPath = '';
          this.onSaveAs(file);
        })
        Row({ space: 12 }) {
          AppIcon({ name: 'edit', glyphSize: 18, tint: $r('app.color.ds_text_body') })
          Text('复制位置')
            .fontSize(15)
            .fontColor($r('app.color.ds_text_body'))
            .layoutWeight(1)
        }
        .width('100%')
        .height(46)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.onCopyPath(file.path);
          this.expandedPath = '';
        })
        Row({ space: 12 }) {
          AppIcon({ name: 'trash', glyphSize: 18, tint: $r('app.color.ds_error_text') })
          Text('删除实际文件')
            .fontSize(15)
            .fontColor($r('app.color.ds_error_text'))
            .layoutWeight(1)
          Text('不可恢复')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
        }
        .width('100%')
        .height(48)
        .padding({ left: 16, right: 16 })
        .onClick(() => {
          this.expandedPath = '';
          this.onDeleteFile(file);
        })
      }
      .width('100%')
      .padding({ bottom: 12 })
    }
    .width('100%')
    .padding({ left: 6, right: 6 })
    .borderRadius({ topLeft: 28, topRight: 28 })
    .backgroundColor($r('app.color.ds_glass_tint'))
    .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE)
    .border({ width: { top: 1 }, color: $r('app.color.ds_glass_stroke') })
    .shadow({ radius: 24, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: -4 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column({ space: 12 }) {
          this.header()
          if (this.searchOpen) {
            SearchField({ value: $search, placeholder: '搜索文件名或位置', onSearch: () => {} })
          }
          Row() {
            Text(this.visible().length.toString() + ' 项 · ' + formatBytes(this.totalBytes()) +
              (this.sortIndex === 0 ? '' : ' · 按' + this.sortLabel()))
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_text_muted'))
            Blank()
            if (this.scanning) {
              LoadingProgress().width(16).height(16).color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
            }
          }
          .width('100%')
          .padding({ left: 4, right: 4 })

          if (!this.selectMode) {
            FilterTabs({
              selected: $categoryIndex,
              labels: ['全部', '视频', '音频', '图片', '其他'],
              onChange: (index: number) => {
                this.categoryIndex = index;
              }
            })
          }

          if (this.visible().length > 0) {
            if (this.gridMode) {
              Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
                ForEach(this.visible(), (file: FileItem) => {
                  this.gridCard(file)
                }, (file: FileItem) => file.path + '|' + file.mtime.toString())
              }
              .width('100%')
            } else {
              Column() {
                ForEach(this.visible(), (file: FileItem) => {
                  Column() {
                    this.fileRow(file)
                    Divider()
                      .strokeWidth(0.5)
                      .color($r('app.color.ds_divider_soft'))
                      .margin({ left: this.selectMode ? 44 : 68, right: 8 })
                  }
                }, (file: FileItem) => file.path + '|' + file.mtime.toString())
              }
              .width('100%')
              .borderRadius(20)
              .backgroundColor($r('app.color.ds_card_bg'))
            }
          } else {
            Column({ space: 8 }) {
              AppIcon({ name: 'files', glyphSize: 34, tint: $r('app.color.ds_text_muted') })
              Text(this.files.length === 0 ? '还没有本地文件' : '没有找到匹配的文件')
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.ds_text_primary'))
              Text(this.files.length === 0 ? '下载完成的文件会按类型整理在这里' : '试试切换分类或清空搜索关键词')
                .fontSize(Type.caption)
                .fontColor($r('app.color.ds_text_body'))
              if (this.files.length === 0) {
                QButton({ label: '查看历史记录', compact: true, primary: false, onPress: () => {
                  this.onOpenHistory();
                } })
                  .margin({ top: 8 })
              }
            }
            .width('100%')
            .padding({ top: 64, bottom: 40 })
          }
          Column().height(this.selectMode ? 112 : 164)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 6 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      if (this.selectMode) {
        this.selectionBar()
      }

      if (this.expandedPath.length > 0 && !this.selectMode && this.expandedFile() !== null) {
        Stack({ alignContent: Alignment.Bottom }) {
          Column()
            .width('100%')
            .height('100%')
            .backgroundColor($r('app.color.ds_scrim'))
            .opacity(0.32)
            .onClick(() => {
              this.expandedPath = '';
            })
          this.actionSheet(this.expandedFile() as FileItem)
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}
