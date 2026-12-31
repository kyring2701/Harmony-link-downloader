import { DownloadTask, DownloadTaskState } from '../../models/DownloadTask';
import { accentPrimary, accentPrimaryText } from '../../utils/Theme';
import { PanTaskView } from '../../models/PanModels';
import { panStatusLabel } from '../../services/PanService';
import { Capabilities } from '../../services/Capabilities';
import { Space, Type } from '../../design/Tokens';
import { formatBytes, formatSpeed, isTaskActive } from '../../design/Format';
import { AppIcon } from '../../components/ui/Icon';
import { FilterTabs, QButton, RoundIconButton, SearchField } from '../../components/ui/Controls';
import { TaskCard } from '../../components/ui/TaskCard';
import { TaskRow } from './TaskRow';

@Component
export struct TasksPage {
  @Prop @Watch('onTasksPropChanged') tasks: DownloadTask[] = [];
  @Prop panTasks: PanTaskView[] = [];
  @Prop activeTaskId: string = '';
  @Prop busy: boolean = false;
  @Prop queued: number = 0;
  @Prop activeTitle: string = '';
  @Prop parsing: boolean = false;
  @Prop exportMessage: string = '';
  @Prop exportError: string = '';
  @Prop panStarting: boolean = false;
  @Prop glassEnabled: boolean = true;
  @StorageProp('uiThemeMode') uiThemeMode: string = 'system';
  @StorageProp('uiAccentColor') uiAccentColor: string = 'deepblue';
  @StorageProp('systemDark') systemDark: boolean = false;
  @Link selectMode: boolean;
  @Link selectedIds: string[];
  @Link searchOpen: boolean;
  @State @Watch('onListFilterChanged') filterIndex: number = 0;
  @State @Watch('onListFilterChanged') searchText: string = '';
  @State rows: TaskRow[] = [];
  onOpenTask: (index: number) => void = (index: number) => {};
  onPause: () => void = () => {};
  onCancel: () => void = () => {};
  onPauseAll: () => void = () => {};
  onResumeAll: () => void = () => {};
  onClearTasks: () => void = () => {};
  onResumeTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onCancelQueuedTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onRemoveTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onOpenFile: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onShareTask: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onSaveAs: (task: DownloadTask) => void = (task: DownloadTask) => {};
  onBatchPause: (ids: string[]) => void = (ids: string[]) => {};
  onBatchResume: (ids: string[]) => void = (ids: string[]) => {};
  onBatchRemove: (ids: string[]) => void = (ids: string[]) => {};
  onPanPause: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanResume: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanRemove: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanDeleteFile: (task: PanTaskView) => void = (task: PanTaskView) => {};
  onPanRetry: () => void = () => {};
  onPanClear: () => void = () => {};
  onOpenSpeed: () => void = () => {};
  onOpenPan: () => void = () => {};

  private entries(): TaskRow[] {
    const out: TaskRow[] = [];
    const q = this.searchText.trim().toLowerCase();
    for (let i = 0; i < this.tasks.length; i++) {
      const t = this.tasks[i];
      if (this.matches(t) && this.textMatches(t.title, t.filename, q)) {
        out.push(new TaskRow(t, i));
      }
    }
    return out;
  }

  aboutToAppear(): void {
    this.syncRows();
  }

  onTasksPropChanged(): void {
    this.syncRows();
  }

  onListFilterChanged(): void {
    this.syncRows();
  }

  /**
   * 稳定 key 的 ForEach 不会为同 ID 的 item 重新执行生成器；这里复用 TaskRow
   * 并原位替换 task 引用，@ObjectLink 子组件即可在进度/状态变化时局部刷新。
   */
  private syncRows(): void {
    const next = this.entries();
    const oldById = new Map<string, TaskRow>();
    for (let i = 0; i < this.rows.length; i++) {
      oldById.set(this.rows[i].id, this.rows[i]);
    }
    const merged: TaskRow[] = [];
    for (let i = 0; i < next.length; i++) {
      const item = next[i];
      const prev = oldById.get(item.id);
      if (prev !== undefined) {
        if (prev.task !== item.task) {
          prev.task = item.task;
        }
        if (prev.index !== item.index) {
          prev.index = item.index;
        }
        merged.push(prev);
        oldById.delete(item.id);
      } else {
        merged.push(item);
      }
    }
    if (merged.length !== this.rows.length || oldById.size > 0) {
      this.rows = merged;
      return;
    }
    for (let i = 0; i < merged.length; i++) {
      if (merged[i] !== this.rows[i]) {
        this.rows = merged;
        return;
      }
    }
  }

  private textMatches(title: string, filename: string, q: string): boolean {
    if (q.length === 0) {
      return true;
    }
    return (title ?? '').toLowerCase().indexOf(q) >= 0 || (filename ?? '').toLowerCase().indexOf(q) >= 0;
  }

  private matches(t: DownloadTask): boolean {
    if (this.filterIndex === 0) {
      return t.state !== DownloadTaskState.Cancelled;
    }
    if (this.filterIndex === 1) {
      return isTaskActive(t.state) || t.state === DownloadTaskState.Queued ||
        t.state === DownloadTaskState.Paused;
    }
    if (this.filterIndex === 2) {
      return t.state === DownloadTaskState.Completed;
    }
    if (this.filterIndex === 3) {
      return t.state === DownloadTaskState.Failed;
    }
    return true;
  }

  private visiblePanTasks(): PanTaskView[] {
    const out: PanTaskView[] = [];
    const q = this.searchText.trim().toLowerCase();
    for (let i = 0; i < this.panTasks.length; i++) {
      const t = this.panTasks[i];
      if (!this.textMatches(t.name, '', q)) {
        continue;
      }
      if (this.filterIndex === 0 || this.filterIndex === 1) {
        if (this.filterIndex === 0 || t.status === 'running' || t.status === 'paused') {
          out.push(t);
        }
      } else if (this.filterIndex === 2 && t.status === 'completed') {
        out.push(t);
      } else if (this.filterIndex === 3 && t.status === 'failed') {
        out.push(t);
      }
    }
    return out;
  }

  private activeCount(): number {
    let n = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (isTaskActive(this.tasks[i].state)) {
        n++;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        n++;
      }
    }
    return n;
  }

  private totalSpeed(): number {
    let bps = 0;
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].state === DownloadTaskState.Downloading) {
        bps += this.tasks[i].speedBps;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'running') {
        bps += this.panTasks[i].speed;
      }
    }
    return bps;
  }

  private anyPaused(): boolean {
    for (let i = 0; i < this.tasks.length; i++) {
      if (this.tasks[i].state === DownloadTaskState.Paused) {
        return true;
      }
    }
    for (let i = 0; i < this.panTasks.length; i++) {
      if (this.panTasks[i].status === 'paused') {
        return true;
      }
    }
    return false;
  }

  private isSelected(id: string): boolean {
    return this.selectedIds.indexOf(id) >= 0;
  }

  private toggleSelect(id: string): void {
    if (this.isSelected(id)) {
      this.selectedIds = this.selectedIds.filter((item: string) => item !== id);
    } else {
      this.selectedIds = [...this.selectedIds, id];
    }
  }

  private enterSelect(id: string): void {
    this.selectMode = true;
    if (!this.isSelected(id)) {
      this.selectedIds = [...this.selectedIds, id];
    }
  }

  private exitSelect(): void {
    this.selectMode = false;
    this.selectedIds = [];
  }

  private selectAllVisible(): void {
    const all: string[] = [];
    const list = this.entries();
    for (let i = 0; i < list.length; i++) {
      all.push(list[i].task.id);
    }
    this.selectedIds = all;
  }

  private removeSelected(): void {
    const ids = this.selectedIds;
    this.exitSelect();
    this.onBatchRemove(ids);
  }

  private taskMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    if (this.tasks.length > 0 || this.panTasks.length > 0) {
      items.push({
        value: this.anyPaused() ? '全部继续' : '全部暂停',
        action: () => {
          if (this.anyPaused()) {
            this.onResumeAll();
          } else {
            this.onPauseAll();
          }
        }
      });
    }
    items.push({ value: '全局限速', action: () => { this.onOpenSpeed(); } });
    if (this.tasks.length > 0) {
      items.push({ value: '清理已结束的任务记录', action: () => { this.onClearTasks(); } });
    }
    if (this.panTasks.length > 0 && Capabilities.goCommandSupported('clearCompleted', null)) {
      items.push({ value: '清理终态任务', action: () => { this.onPanClear(); } });
    }
    return items;
  }

  private panMenuItems(t: PanTaskView): MenuElement[] {
    const items: MenuElement[] = [];
    if (t.status === 'failed') {
      items.push({ value: '重试', action: () => { this.onPanResume(t); } });
    }
    items.push({ value: '移除记录', action: () => { this.onPanRemove(t); } });
    if (t.status === 'completed') {
      items.push({ value: '删除任务与文件…', action: () => { this.onPanDeleteFile(t); } });
    }
    return items;
  }

  private panActiveText(t: PanTaskView): string {
    return t.status === 'running' && t.phase.length > 0 ? t.phase : panStatusLabel(t.status);
  }

  private panPercent(t: PanTaskView): number {
    if (t.status === 'completed') {
      return 100;
    }
    if (t.size <= 0) {
      return 0;
    }
    return Math.max(0, Math.min(100, Math.floor(t.downloaded * 100 / t.size)));
  }

  private panMeta(t: PanTaskView): string {
    let text = this.panActiveText(t);
    if (t.size > 0 || t.downloaded > 0) {
      text += ' · ' + formatBytes(t.downloaded) + (t.size > 0 ? ' / ' + formatBytes(t.size) : '');
    }
    if (t.speed > 0) {
      text += ' · ' + formatSpeed(t.speed);
    }
    if (t.eta > 0 && t.status === 'running') {
      text += ' · 剩余 ' + this.etaLabel(t.eta);
    }
    return text;
  }

  private etaLabel(sec: number): string {
    if (sec >= 3600) {
      return Math.floor(sec / 3600).toString() + ' 小时 ' + Math.floor(sec % 3600 / 60).toString() + ' 分';
    }
    if (sec >= 60) {
      return Math.floor(sec / 60).toString() + ' 分';
    }
    return sec.toString() + ' 秒';
  }

  private hasAnyVisible(): boolean {
    return this.entries().length > 0 || this.visiblePanTasks().length > 0 || this.busy || this.panStarting;
  }

  @Builder
  header() {
    Row() {
      Text('任务')
        .fontSize(30)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.ds_text_primary'))
      Blank()
      RoundIconButton({
        icon: 'search',
        plain: true,
        label: this.searchOpen ? '关闭搜索' : '搜索任务',
        onPress: () => {
          this.searchOpen = !this.searchOpen;
          if (!this.searchOpen) {
            this.searchText = '';
          }
        }
      })
      if (this.tasks.length > 0 && !this.searchOpen) {
        RoundIconButton({
          icon: this.selectMode ? 'close' : 'check',
          plain: true,
          label: this.selectMode ? '退出多选' : '多选任务',
          onPress: () => {
            if (this.selectMode) {
              this.exitSelect();
            } else {
              this.selectMode = true;
              this.selectedIds = [];
            }
          }
        })
      }
      if (this.tasks.length > 0 || this.panTasks.length > 0) {
        RoundIconButton({
          icon: 'more',
          plain: true,
          label: '更多任务操作'
        })
          .bindMenu(this.taskMenuItems())
      }
    }
    .width('100%')
    .height(52)
  }

  @Builder
  statusStrip() {
    Row({ space: 8 }) {
      if (this.busy) {
        LoadingProgress()
          .width(16)
          .height(16)
          .color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
        Text(this.activeTitle.length > 0 ? this.activeTitle : '正在下载')
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      } else {
        Text(this.activeCount() > 0 ? '正在下载 ' + this.activeCount().toString() + ' 项' :
          (this.tasks.length === 0 && this.panTasks.length === 0 ? '' : '当前没有进行中的任务'))
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_body'))
          .layoutWeight(1)
      }
      if (this.busy || this.activeCount() > 0) {
        Text(formatSpeed(this.totalSpeed()))
          .fontSize(Type.caption)
          .fontWeight(FontWeight.Medium)
          .fontColor(accentPrimaryText(this.uiAccentColor, this.uiThemeMode))
      }
      if (this.queued > 0) {
        Text('等待 ' + this.queued.toString())
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_body'))
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 20 })
    .padding({ left: 2, right: 2 })
  }

  @Builder
  panRow(t: PanTaskView) {
    Row({ space: 10 }) {
      Stack() {
        AppIcon({ name: 'cloud', glyphSize: 18, tint: $r('app.color.ds_text_body') })
      }
      .width(42)
      .height(42)
      .borderRadius(13)
      .backgroundColor($r('app.color.ds_chip_bg'))

      Column({ space: 3 }) {
        Text(t.name.length > 0 ? t.name : '网盘任务')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.ds_text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (t.status === 'running' || (t.status !== 'completed' && t.status !== 'failed' && t.size > 0)) {
          Progress({ value: this.panPercent(t), total: 100, type: ProgressType.Linear })
            .width('100%')
            .height(3)
            .color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
            .backgroundColor($r('app.color.ds_chip_bg'))
            .style({ strokeWidth: 3, enableSmoothEffect: true })
        }
        Text(this.panMeta(t))
          .fontSize(Type.caption)
          .fontColor($r('app.color.ds_text_body'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (t.error.length > 0) {
          Text(t.error)
            .fontSize(Type.caption)
            .fontColor($r('app.color.ds_error_text'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (t.status === 'running') {
        RoundIconButton({
          icon: 'pause',
          diameter: 38,
          label: '暂停网盘任务',
          onPress: () => {
            this.onPanPause(t);
          }
        })
      } else if (t.status === 'paused') {
        RoundIconButton({
          icon: 'play',
          diameter: 38,
          label: '继续网盘任务',
          onPress: () => {
            this.onPanResume(t);
          }
        })
      } else {
        RoundIconButton({ icon: 'more', diameter: 38, label: '网盘任务更多操作' })
          .bindMenu(this.panMenuItems(t))
      }
    }
    .width('100%')
    .padding({ left: 12, right: 10, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  selectionBar() {
    Row({ space: 6 }) {
      Text('已选 ' + this.selectedIds.length.toString())
        .fontSize(Type.small)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.ds_text_primary'))
        .padding({ left: 8, right: 4 })
      Blank()
      QButton({ label: '全选', compact: true, primary: false, onPress: () => {
        this.selectAllVisible();
      } })
      QButton({ label: '暂停', icon: 'pause', compact: true, primary: false,
        disabled: this.selectedIds.length === 0, onPress: () => {
          this.onBatchPause(this.selectedIds);
        } })
      QButton({ label: '继续', icon: 'play', compact: true, primary: false,
        disabled: this.selectedIds.length === 0, onPress: () => {
          this.onBatchResume(this.selectedIds);
        } })
      QButton({ label: '删除', icon: 'trash', compact: true, primary: false, danger: true,
        disabled: this.selectedIds.length === 0, onPress: () => {
          this.removeSelected();
        } })
    }
    .width('92%')
    .padding({ left: 14, right: 10, top: 8, bottom: 8 })
    .borderRadius(28)
    .backgroundColor($r('app.color.ds_glass_tint'))
    .backgroundBlurStyle(this.glassEnabled ? BlurStyle.Thin : BlurStyle.NONE)
    .border({ width: 1, color: $r('app.color.ds_glass_stroke') })
    .shadow({ radius: 20, color: $r('app.color.ds_shadow'), offsetX: 0, offsetY: 4 })
    .margin({ bottom: 18 })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Scroll() {
        Column({ space: 12 }) {
          this.header()
          if (this.searchOpen) {
            SearchField({ value: $searchText, placeholder: '搜索任务名称' })
          }
          if (this.tasks.length > 0 || this.panTasks.length > 0) {
            this.statusStrip()
          }
          if (this.parsing) {
            Row({ space: 8 }) {
              LoadingProgress().width(16).height(16).color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
              Text('正在解析新链接，后台下载不受影响')
                .fontSize(Type.caption)
                .fontColor($r('app.color.ds_text_body'))
            }
            .width('100%')
            .padding({ left: 2 })
          }
          if (this.exportMessage.length > 0) {
            Text(this.exportMessage)
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_success_text'))
              .width('100%')
          }
          if (this.exportError.length > 0) {
            Text(this.exportError)
              .fontSize(Type.caption)
              .fontColor($r('app.color.ds_error_text'))
              .width('100%')
          }

          FilterTabs({
            selected: $filterIndex,
            labels: ['全部', '进行中', '已完成', '失败'],
            onChange: (index: number) => { this.filterIndex = index; }
          })

          if (this.rows.length > 0) {
            Column() {
              ForEach(this.rows, (row: TaskRow) => {
                Column() {
                  TaskCard({
                    row: row,
                    activeTaskId: this.activeTaskId,
                    busy: this.busy,
                    selectMode: this.selectMode,
                    selected: this.isSelected(row.task.id),
                    onOpen: () => {
                      this.onOpenTask(row.index);
                    },
                    onLongPress: () => {
                      this.enterSelect(row.task.id);
                    },
                    onToggleSelect: () => {
                      this.toggleSelect(row.task.id);
                    },
                    onPause: () => {
                      this.onPause();
                    },
                    onCancel: () => {
                      this.onCancel();
                    },
                    onCancelQueued: () => {
                      this.onCancelQueuedTask(row.task);
                    },
                    onResume: () => {
                      this.onResumeTask(row.task);
                    },
                    onOpenFile: () => {
                      this.onOpenFile(row.task);
                    },
                    onShare: () => {
                      this.onShareTask(row.task);
                    },
                    onSaveAs: () => {
                      this.onSaveAs(row.task);
                    },
                    onRemove: () => {
                      this.onRemoveTask(row.task);
                    }
                  })
                  Divider()
                    .strokeWidth(0.5)
                    .color($r('app.color.ds_divider_soft'))
                    .margin({ left: 54, right: 4 })
                }
              }, (row: TaskRow) => row.id)
            }
            .width('100%')
            .padding({ left: 4, right: 4 })
            .borderRadius(20)
            .backgroundColor($r('app.color.ds_card_bg'))
          }

          if (this.panTasks.length > 0 || this.panStarting) {
            if (this.visiblePanTasks().length > 0 || this.entries().length > 0) {
              Row() {
                Text('网盘与磁力')
                  .fontSize(13)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ds_text_body'))
                Blank()
                if (this.panStarting) {
                  LoadingProgress().width(16).height(16).color(accentPrimary(this.uiAccentColor, this.uiThemeMode))
                }
              }
              .width('100%')
              .padding({ left: 4, right: 4, top: 4 })
            }
            if (this.visiblePanTasks().length > 0) {
              Column() {
                ForEach(this.visiblePanTasks(), (t: PanTaskView) => {
                  Column() {
                    this.panRow(t)
                    Divider()
                      .strokeWidth(0.5)
                      .color($r('app.color.ds_divider_soft'))
                      .margin({ left: 54, right: 4 })
                  }
                }, (t: PanTaskView) => t.id)
              }
              .width('100%')
              .padding({ left: 4, right: 4 })
              .borderRadius(20)
              .backgroundColor($r('app.color.ds_card_bg'))
            }
          }

          if (!this.hasAnyVisible() && !this.parsing) {
            if (this.searchText.trim().length > 0) {
              Column({ space: 6 }) {
                AppIcon({ name: 'search', glyphSize: 28, tint: $r('app.color.ds_text_muted') })
                Text('没有找到相关任务')
                  .fontSize(Type.small)
                  .fontColor($r('app.color.ds_text_body'))
              }
              .width('100%')
              .padding({ top: 56, bottom: 40 })
            } else if (this.tasks.length === 0 && this.panTasks.length === 0) {
              Column({ space: 8 }) {
                AppIcon({ name: 'tasks', glyphSize: 34, tint: $r('app.color.ds_text_muted') })
                Text('还没有下载任务')
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.ds_text_primary'))
                Text('在下载页粘贴链接，解析后即可开始下载')
                  .fontSize(Type.caption)
                  .fontColor($r('app.color.ds_text_body'))
              }
              .width('100%')
              .padding({ top: 72, bottom: 40 })
            } else {
              Column({ space: 6 }) {
                AppIcon({ name: 'tasks', glyphSize: 28, tint: $r('app.color.ds_text_muted') })
                Text('这个分类下暂无任务')
                  .fontSize(Type.small)
                  .fontColor($r('app.color.ds_text_body'))
              }
              .width('100%')
              .padding({ top: 56, bottom: 40 })
            }
          }
          if (this.selectMode) {
            Column().height(112)
          } else {
            Column().height(158)
          }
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
    }
    .width('100%')
    .height('100%')
  }
}
