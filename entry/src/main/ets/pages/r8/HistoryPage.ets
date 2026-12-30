import { CountRec, HistoryRec, ParseRec, SectionRec } from '../../models/AppModels';
import { Radius, Space, Type } from '../../design/Tokens';
import { formatBytes } from '../../design/Format';
import { AppCard, EmptyState, PillTag } from '../../components/ui/Surfaces';
import { AppIcon } from '../../components/ui/Icon';
import { FilterTabs, QButton, SearchField } from '../../components/ui/Controls';
import { PageHeading } from '../../components/ui/SettingsWidgets';

@Component
export struct HistoryPage {
  @Prop parses: ParseRec[] = [];
  @Prop downloads: HistoryRec[] = [];
  @Prop sections: SectionRec[] = [];
  @Prop counts: CountRec = { all: 0, video: 0, pan: 0, downloads: 0 };
  @Prop sectionId: number = -1;
  @Prop glassEnabled: boolean = true;
  @Link search: string;
  @Link renameKey: string;
  @Link renameText: string;
  @Link moveKey: string;
  @Link selectMode: boolean;
  @Link selectedKeys: string[];
  @State activeTabIndex: number = 0;
  @State tabReady: boolean = false;
  onTabChange: (kind: string) => void = (kind: string) => {};
  onSearch: () => void = () => {};
  onSection: (id: number, kind: string) => void = (id: number, kind: string) => {};
  onReparse: (rec: ParseRec) => void = (rec: ParseRec) => {};
  onShowDetail: (rec: HistoryRec) => void = (rec: HistoryRec) => {};
  onRenameInput: (text: string) => void = (text: string) => {};
  onRenameStart: (key: string, text: string) => void = (key: string, text: string) => {};
  onRenameCommit: (isParse: boolean, id: number) => void = (isParse: boolean, id: number) => {};
  onRenameCancel: () => void = () => {};
  onMove: (isParse: boolean, id: number, section: number) => void = (isParse: boolean, id: number, section: number) => {};
  onDelete: (isParse: boolean, id: number, title: string) => void = (isParse: boolean, id: number, title: string) => {};
  onBatchDelete: (keys: string[]) => void = (keys: string[]) => {};
  onClear: () => void = () => {};
  onExitSelect: () => void = () => {};

  aboutToAppear(): void {
    this.activeTabIndex = this.tabReady ? this.activeTabIndex : 0;
    this.tabReady = true;
  }

  private metaTime(ts: number | undefined): string {
    const t = ts ?? 0;
    if (t <= 0) {
      return '';
    }
    const d = new Date(t * 1000);
    const mm = (d.getMonth() + 1).toString().padStart(2, '0');
    const dd = d.getDate().toString().padStart(2, '0');
    const hh = d.getHours().toString().padStart(2, '0');
    const mi = d.getMinutes().toString().padStart(2, '0');
    return d.getFullYear().toString() + '-' + mm + '-' + dd + ' ' + hh + ':' + mi;
  }

  private toggleSelect(key: string): void {
    if (this.selectedKeys.indexOf(key) >= 0) {
      this.selectedKeys = this.selectedKeys.filter((it: string) => it !== key);
    } else {
      const next = this.selectedKeys.slice();
      next.push(key);
      this.selectedKeys = next;
    }
  }

  private isSelected(key: string): boolean {
    return this.selectedKeys.indexOf(key) >= 0;
  }

  private allSelected(count: number): boolean {
    return count > 0 && this.selectedKeys.length === count;
  }

  private currentRecordKeys(): string[] {
    const out: string[] = [];
    if (this.activeTabIndex === 1) {
      for (let i = 0; i < this.downloads.length; i++) {
        out.push('d' + this.downloads[i].id.toString());
      }
    } else {
      for (let i = 0; i < this.parses.length; i++) {
        out.push('p' + this.parses[i].id.toString());
      }
    }
    return out;
  }

  private sectionName(id: number | undefined): string {
    if (id === undefined || id === null || id < 0) {
      return '';
    }
    for (let i = 0; i < this.sections.length; i++) {
      if (this.sections[i].id === id) {
        return this.sections[i].name ?? '';
      }
    }
    return '';
  }

  @Builder
  recordMenu(isParse: boolean, id: number, title: string, key: string) {
    Column({ space: 8 }) {
      if (this.renameKey === key) {
        Row({ space: 8 }) {
          TextInput({ text: this.renameText, placeholder: '输入新的记录标题' })
            .height(42)
            .fontSize(Type.small)
            .fontColor($r('app.color.ds_text_primary'))
            .backgroundColor($r('app.color.ds_input_bg'))
            .borderRadius(12)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.onRenameInput(value);
            })
            .onSubmit(() => {
              this.onRenameCommit(isParse, id);
            })
          QButton({ label: '保存', compact: true, primary: true, onPress: () => {
            this.onRenameCommit(isParse, id);
          } })
          QButton({ label: '取消', compact: true, primary: false, onPress: () => {
            this.onRenameCancel();
          } })
        }
        .width('100%')
        Text('只修改本机记录标题，不会改写文件或原视频信息。')
          .fontSize(11)
          .fontColor($r('app.color.ds_text_muted'))
          .width('100%')
      } else if (this.moveKey === key) {
        Text('移动到分组')
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .width('100%')
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap }) {
          QButton({ label: '未分组', compact: true, primary: this.sectionId < 0, onPress: () => {
            this.onMove(isParse, id, -1);
          } })
          ForEach(this.sections, (sec: SectionRec) => {
            QButton({ label: sec.name ?? '分组', compact: true, primary: false, onPress: () => {
              this.onMove(isParse, id, sec.id);
            } })
          }, (sec: SectionRec) => sec.id.toString())
        }
      } else {
        Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
          if (isParse) {
            QButton({ label: '重新解析', icon: 'play', compact: true, primary: true, onPress: () => {
              const actual = this.parses.find((it: ParseRec) => it.id === id);
              if (actual !== undefined) {
                this.onReparse(actual);
              }
            } })
          } else {
            QButton({ label: '查看详情', icon: 'info', compact: true, primary: true, onPress: () => {
              const actual = this.downloads.find((it: HistoryRec) => it.id === id);
              if (actual !== undefined) {
                this.onShowDetail(actual);
              }
            } })
          }
          QButton({ label: '重命名', compact: true, primary: false, onPress: () => {
            this.onRenameStart(key, title);
          } })
          QButton({ label: '移动', compact: true, primary: false, onPress: () => {
            this.moveKey = key;
            this.renameKey = '';
          } })
          QButton({ label: '删除记录', icon: 'trash', compact: true, primary: false, danger: true, onPress: () => {
            this.onDelete(isParse, id, title);
          } })
        }
      }
    }
    .width('100%')
    .padding({ top: 8 })
    .border({ width: { top: 1 }, color: $r('app.color.ds_divider') })
  }

  @Builder
  parseCard(rec: ParseRec) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        if (this.selectMode) {
          Stack() {
            if (this.isSelected('p' + rec.id.toString())) {
              AppIcon({ name: 'check', glyphSize: 15, tint: $r('app.color.ds_on_primary') })
            }
          }
          .width(24)
          .height(24)
          .borderRadius(8)
          .backgroundColor(this.isSelected('p' + rec.id.toString()) ? $r('app.color.ds_primary') : $r('app.color.ds_chip_bg'))
          .border({ width: 1, color: this.isSelected('p' + rec.id.toString()) ? $r('app.color.ds_primary') : $r('app.color.ds_divider') })
        } else {
          Stack() {
            AppIcon({ name: rec.kind === 'pan' ? 'folder' : 'play', glyphSize: 18, tint: $r('app.color.ds_primary_text') })
          }
          .width(38)
          .height(38)
          .borderRadius(13)
          .backgroundColor($r('app.color.ds_selected_bg'))
        }
        Column({ space: 3 }) {
          Text(rec.title ?? '未命名记录')
            .fontSize(Type.cardTitle)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row({ space: 6 }) {
            PillTag({ text: rec.kind === 'pan' ? '网盘分享' : '视频解析' })
            if ((rec.platform ?? '').length > 0) {
              Text(rec.platform ?? '')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .maxLines(1)
            }
            if ((rec.ts ?? 0) > 0) {
              Text(this.metaTime(rec.ts))
                .fontSize(11)
                .fontColor($r('app.color.ds_text_muted'))
                .maxLines(1)
            }
          }
          if (this.sectionName(rec.section_id).length > 0) {
            Text('分组 · ' + this.sectionName(rec.section_id))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      if (!this.selectMode) {
        this.recordMenu(true, rec.id, rec.title ?? '未命名记录', 'p' + rec.id.toString())
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(Radius.card)
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: 1, color: $r('app.color.ds_divider') })
    .gesture(LongPressGesture().onAction(() => {
      this.selectMode = true;
      if (!this.isSelected('p' + rec.id.toString())) {
        this.toggleSelect('p' + rec.id.toString());
      }
    }))
    .onClick(() => {
      if (this.selectMode) {
        this.toggleSelect('p' + rec.id.toString());
      }
    })
  }

  @Builder
  downloadCard(rec: HistoryRec) {
    Column({ space: 8 }) {
      Row({ space: 10 }) {
        if (this.selectMode) {
          Stack() {
            if (this.isSelected('d' + rec.id.toString())) {
              AppIcon({ name: 'check', glyphSize: 15, tint: $r('app.color.ds_on_primary') })
            }
          }
          .width(24)
          .height(24)
          .borderRadius(8)
          .backgroundColor(this.isSelected('d' + rec.id.toString()) ? $r('app.color.ds_primary') : $r('app.color.ds_chip_bg'))
          .border({ width: 1, color: this.isSelected('d' + rec.id.toString()) ? $r('app.color.ds_primary') : $r('app.color.ds_divider') })
        } else {
          Stack() {
            AppIcon({ name: 'download', glyphSize: 18, tint: $r('app.color.ds_success_text') })
          }
          .width(38)
          .height(38)
          .borderRadius(13)
          .backgroundColor($r('app.color.ds_chip_bg'))
        }
        Column({ space: 4 }) {
          Text(rec.title ?? '未命名内容')
            .fontSize(Type.cardTitle)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Flex({ direction: FlexDirection.Row, wrap: FlexWrap.Wrap, alignItems: ItemAlign.Center }) {
            if ((rec.quality ?? '').length > 0) {
              PillTag({ text: rec.quality ?? '' })
            }
            Text((rec.platform ?? '').length > 0 ? rec.platform ?? '' : '来源未知')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .margin({ left: 6 })
            Text(formatBytes(rec.size ?? 0))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .margin({ left: 8 })
            Text(this.metaTime(rec.ts))
              .fontSize(11)
              .fontColor($r('app.color.ds_text_muted'))
              .margin({ left: 8 })
          }
          if ((rec.filepath ?? '').length === 0) {
            Text('此记录没有关联文件路径')
              .fontSize(11)
              .fontColor($r('app.color.ds_warning_text'))
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
      }
      .width('100%')
      if (!this.selectMode) {
        this.recordMenu(false, rec.id, rec.title ?? '未命名内容', 'd' + rec.id.toString())
      }
    }
    .width('100%')
    .padding(14)
    .borderRadius(Radius.card)
    .backgroundColor($r('app.color.ds_card_bg'))
    .border({ width: 1, color: $r('app.color.ds_divider') })
    .gesture(LongPressGesture().onAction(() => {
      this.selectMode = true;
      if (!this.isSelected('d' + rec.id.toString())) {
        this.toggleSelect('d' + rec.id.toString());
      }
    }))
    .onClick(() => {
      if (this.selectMode) {
        this.toggleSelect('d' + rec.id.toString());
      }
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column({ space: 14 }) {
          Row() {
            PageHeading({ title: '历史', subtitle: '找回解析过的链接和下载记录' })
            .layoutWeight(1)
            QButton({ label: '清空', icon: 'trash', compact: true, primary: false, danger: true, onPress: () => {
              this.onClear();
            } })
          }
          .width('100%')
          Text('清理记录不会删除磁盘上的文件；重新解析会重新读取链接内容。')
            .fontSize(11)
            .fontColor($r('app.color.ds_text_muted'))
            .width('100%')
          SearchField({ value: $search, placeholder: '搜索标题、平台或链接', onSearch: (text: string) => {
            this.onSearch();
          } })
          FilterTabs({
            selected: this.activeTabIndex,
            labels: ['解析记录 ' + this.counts.all, '已下载 ' + this.counts.downloads],
            onChange: (index: number) => {
              this.activeTabIndex = index;
              this.onTabChange(index === 0 ? 'parses' : 'downloads');
            }
          })
          if (this.sections.length > 0) {
            Scroll() {
              Row({ space: 8 }) {
                QButton({ label: '全部', compact: true, primary: this.sectionId < 0, onPress: () => {
                  this.onSection(-1, 'all');
                } })
                ForEach(this.sections, (sec: SectionRec) => {
                  QButton({
                    label: (sec.name ?? '分组') + (sec.count !== undefined ? ' ' + sec.count.toString() : ''),
                    compact: true,
                    primary: this.sectionId === sec.id,
                    onPress: () => {
                      this.onSection(sec.id, sec.kind === 'pan' ? 'pan' : 'video');
                    }
                  })
                }, (sec: SectionRec) => sec.id.toString() + '|' + (sec.count ?? 0).toString())
              }
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }
          if (this.activeTabIndex === 0) {
            if (this.parses.length === 0) {
              EmptyState({ icon: 'history', title: '还没有解析记录', description: '粘贴链接并解析后，记录会自动保存在这里，方便随时重新解析。' })
            } else {
              ForEach(this.parses, (rec: ParseRec) => {
                this.parseCard(rec)
              }, (rec: ParseRec) => rec.id.toString() + '|' + (rec.title ?? '') + '|' + this.renameKey + '|' + this.moveKey + '|' + this.selectMode.toString() + '|' + this.isSelected('p' + rec.id.toString()).toString())
            }
          } else {
            if (this.downloads.length === 0) {
              EmptyState({ icon: 'download', title: '还没有下载记录', description: '完成一次下载后，可以在这里查看文件位置、清晰度并再次打开。' })
            } else {
              ForEach(this.downloads, (rec: HistoryRec) => {
                this.downloadCard(rec)
              }, (rec: HistoryRec) => rec.id.toString() + '|' + (rec.title ?? '') + '|' + this.renameKey + '|' + this.moveKey + '|' + this.selectMode.toString() + '|' + this.isSelected('d' + rec.id.toString()).toString())
            }
          }
          Column().height(this.selectMode ? 150 : 108)
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 14 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      if (this.selectMode) {
        Row({ space: 8 }) {
          Text('已选 ' + this.selectedKeys.length.toString() + ' 项')
            .fontSize(Type.small)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.ds_text_primary'))
          Blank()
          QButton({ label: this.allSelected(this.currentRecordKeys().length) ? '取消全选' : '全选', compact: true, primary: false, onPress: () => {
            if (this.allSelected(this.currentRecordKeys().length)) {
              this.selectedKeys = [];
            } else {
              this.selectedKeys = this.currentRecordKeys();
            }
          } })
          QButton({ label: '删除', icon: 'trash', compact: true, primary: false, danger: true, disabled: this.selectedKeys.length === 0, onPress: () => {
            this.onBatchDelete(this.selectedKeys.slice());
          } })
          QButton({ label: '完成', compact: true, primary: true, onPress: () => {
            this.onExitSelect();
          } })
        }
        .width('100%')
        .padding({ left: Space.page, right: Space.page, top: 10, bottom: 104 })
        .backgroundColor($r('app.color.ds_card_bg'))
        .border({ width: { top: 1 }, color: $r('app.color.ds_divider') })
      }
    }
    .width('100%')
    .height('100%')
  }
}
