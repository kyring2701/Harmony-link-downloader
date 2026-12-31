import { Capabilities, codecOptionLabel, audioQualityOptionLabel } from '../../services/Capabilities';
import { Space, Type } from '../../design/Tokens';
import { ChipChoice, ChoiceChips, SettingGroup, SubPageHeader, ToggleSettingRow } from '../../components/ui/SettingsWidgets';

@Component
export struct DownloadsSettingsPage {
  @Prop connections: number = 8;
  @Prop codecPref: string = 'compat';
  @Prop showHdr: boolean = true;
  @Prop wantSubs: boolean = true;
  @Prop defaultRes: number = 0;
  @Prop audioOnly: boolean = false;
  @Prop audioQuality: string = 'best';
  @Prop speedLimitKB: number = 0;
  @Prop speedLimitNotice: string = '';
  onBack: () => void = () => {};
  onConnections: (n: number) => void = (n: number) => {};
  onCodec: (value: string) => void = (value: string) => {};
  onShowHdr: (value: boolean) => void = (value: boolean) => {};
  onWantSubs: (value: boolean) => void = (value: boolean) => {};
  onDefaultRes: (value: number) => void = (value: number) => {};
  onAudioOnly: (value: boolean) => void = (value: boolean) => {};
  onAudioQuality: (value: string) => void = (value: string) => {};
  onSpeedIndex: (index: number) => void = (index: number) => {};
  onSpeedLimit: (kb: number) => void = (kb: number) => {};
  @State speedUnit: string = 'KB/s';
  @State speedDraftKB: number = 0;
  @State speedText: string = '0';

  aboutToAppear(): void {
    this.speedDraftKB = Math.max(0, Math.floor(this.speedLimitKB));
    this.speedUnit = this.speedDraftKB >= 1024 ? 'MB/s' : 'KB/s';
    this.speedText = this.formatSpeedInput(this.speedDraftKB);
  }

  private formatSpeedInput(kb: number): string {
    if (kb <= 0) {
      return '0';
    }
    if (this.speedUnit === 'MB/s') {
      const rounded = Math.round(kb / 1024 * 100) / 100;
      return rounded.toString();
    }
    return Math.round(kb).toString();
  }

  private speedLabel(kb: number): string {
    if (kb <= 0) {
      return '不限速';
    }
    const mb = kb / 1024;
    if (mb >= 1 && Math.floor(mb * 100) === mb * 100) {
      return mb.toString() + ' MB/s';
    }
    return kb.toString() + ' KB/s';
  }

  private applySpeedInput(): void {
    const raw = parseFloat(this.speedText);
    if (isNaN(raw) || raw < 0) {
      this.speedText = this.formatSpeedInput(this.speedDraftKB);
      return;
    }
    const kb = this.speedUnit === 'MB/s' ? raw * 1024 : raw;
    this.commitSpeed(kb);
  }

  private commitSpeed(kb: number): void {
    let next = Math.max(0, Math.round(kb));
    if (next > 1048576) {
      next = 1048576;
    }
    // 双引擎同时活动时按 total/2 拆分；1 KB/s 会被拆成 0（Go 把 0 当作不限速），自定义值最小 2 KB/s。
    if (next > 0 && next < 2) {
      next = 2;
    }
    this.speedDraftKB = next;
    this.speedText = this.formatSpeedInput(next);
    this.onSpeedLimit(next);
  }

  private resChoices(): ChipChoice[] {
    const out: ChipChoice[] = [];
    const values: number[] = [0, 1080, 720, 480, 360];
    for (let i = 0; i < values.length; i++) {
      out.push({ value: values[i].toString(), label: values[i] === 0 ? '自动（最高）' : values[i].toString() + 'P' });
    }
    return out;
  }

  private connectionChoices(): ChipChoice[] {
    const out: ChipChoice[] = [];
    const values = Capabilities.connectionOptions();
    for (let i = 0; i < values.length; i++) {
      out.push({ value: values[i].toString(), label: values[i].toString() + ' 连接' });
    }
    return out;
  }

  private codecChoices(): ChipChoice[] {
    const out: ChipChoice[] = [];
    const values = Capabilities.codecOptions();
    for (let i = 0; i < values.length; i++) {
      out.push({ value: values[i], label: codecOptionLabel(values[i]) });
    }
    return out;
  }

  private qualityChoices(): ChipChoice[] {
    const out: ChipChoice[] = [];
    const values = Capabilities.audioQualityOptions();
    for (let i = 0; i < values.length; i++) {
      out.push({ value: values[i], label: audioQualityOptionLabel(values[i]) });
    }
    return out;
  }

  private speedOptions(): SelectOption[] {
    return [
      { value: '不限速' }, { value: '256 KB/s' }, { value: '512 KB/s' }, { value: '1 MB/s' },
      { value: '2 MB/s' }, { value: '5 MB/s' }, { value: '10 MB/s' }, { value: '20 MB/s' }
    ];
  }

  private speedIndex(): number {
    const limits: number[] = [0, 256, 512, 1024, 2048, 5120, 10240, 20480];
    for (let i = 0; i < limits.length; i++) {
      if (limits[i] === this.speedLimitKB) {
        return i;
      }
    }
    return 0;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        SubPageHeader({ title: '下载与限速', subtitle: '连接、画质、编码与队列统一设置', onBack: () => {
          this.onBack();
        } })
        SettingGroup({ title: '全局限速', caption: '视频、网盘、磁力与种子任务共享总限速；保存后立即协调各引擎。' }) {
          Column({ space: 10 }) {
            Row({ space: 8 }) {
              Text('当前：' + this.speedLabel(this.speedLimitKB))
                .fontSize(Type.small)
                .fontColor($r('app.color.ds_text_primary'))
                .layoutWeight(1)
              Button('不限速')
                .height(30)
                .fontSize(11)
                .fontColor($r('app.color.ds_primary_text'))
                .backgroundColor($r('app.color.ds_selected_bg'))
                .onClick(() => {
                  this.speedUnit = 'KB/s';
                  this.commitSpeed(0);
                })
            }
            .width('100%')
            Slider({ value: this.speedDraftKB, min: 0, max: 20480, step: 64, style: SliderStyle.OutSet })
              .width('100%')
              .blockColor($r('app.color.ds_primary'))
              .trackColor($r('app.color.ds_selected_bg'))
              .selectedColor($r('app.color.ds_primary'))
              .showTips(true)
              .onChange((value: number, mode: SliderChangeMode) => {
                const next = Math.round(value);
                this.speedDraftKB = next;
                this.speedText = this.formatSpeedInput(next);
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.commitSpeed(next);
                }
              })
            Row({ space: 8 }) {
              TextInput({ text: this.speedText, placeholder: '0 表示不限速' })
                .type(InputType.Number)
                .height(38)
                .fontSize(13)
                .fontColor($r('app.color.ds_text_primary'))
                .backgroundColor($r('app.color.ds_input_bg'))
                .layoutWeight(1)
                .onChange((value: string) => {
                  this.speedText = value;
                })
                .onSubmit(() => {
                  this.applySpeedInput();
                })
              Button(this.speedUnit)
                .height(38)
                .fontSize(12)
                .fontColor($r('app.color.ds_primary_text'))
                .backgroundColor($r('app.color.ds_selected_bg'))
                .onClick(() => {
                  this.speedUnit = this.speedUnit === 'KB/s' ? 'MB/s' : 'KB/s';
                  this.speedText = this.formatSpeedInput(this.speedDraftKB);
                })
              Button('应用')
                .height(38)
                .fontSize(12)
                .fontColor($r('app.color.ds_on_primary'))
                .backgroundColor($r('app.color.ds_primary'))
                .onClick(() => {
                  this.applySpeedInput();
                })
            }
            .width('100%')
            if (this.speedLimitNotice.length > 0) {
              Text(this.speedLimitNotice)
                .fontSize(11)
                .fontColor($r('app.color.ds_primary_text'))
                .width('100%')
            }
          }
          .width('100%')
          .padding({ top: 10, bottom: 10 })
        }
        if (Capabilities.settingAvailable('connections') && Capabilities.connectionOptions().length > 0) {
          SettingGroup({ title: '同时连接数', caption: '网络较差或经常中断时可以适当调小。' }) {
            Column() {
              ChoiceChips({ choices: this.connectionChoices(), selected: this.connections.toString(), onChoose: (value: string) => {
                this.onConnections(parseInt(value));
              } })
            }
            .width('100%')
            .padding({ top: 8 })
          }
        }
        SettingGroup({ title: '画质与格式', caption: '默认策略可在解析结果中逐个手动更改。' }) {
          Column({ space: 8 }) {
            Text('默认清晰度')
              .fontSize(11)
              .fontColor($r('app.color.ds_text_body'))
              .width('100%')
            ChoiceChips({ choices: this.resChoices(), selected: this.defaultRes.toString(), onChoose: (value: string) => {
              this.onDefaultRes(parseInt(value));
            } })
            ToggleSettingRow({
              icon: 'media',
              label: '默认仅下载音频',
              caption: '结果页仍可手动切回视频格式。',
              isOn: this.audioOnly,
              onToggle: (value: boolean) => {
                this.onAudioOnly(value);
              }
            })
            if (this.audioOnly && Capabilities.settingAvailable('audioQuality') &&
              Capabilities.audioQualityOptions().length > 0) {
              Text('默认音频质量')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
              ChoiceChips({ choices: this.qualityChoices(), selected: this.audioQuality, onChoose: (value: string) => {
                this.onAudioQuality(value);
              } })
            }
            if (Capabilities.settingAvailable('codecPref') && Capabilities.codecOptions().length > 0) {
              Text('编码偏好')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_body'))
                .width('100%')
              Text('兼容优先 H.264；体积优先 AV1 / H.265；也可以指定编码。')
                .fontSize(11)
                .fontColor($r('app.color.ds_text_muted'))
                .width('100%')
              ChoiceChips({ choices: this.codecChoices(), selected: this.codecPref, onChoose: (value: string) => {
                this.onCodec(value);
              } })
            }
          }
          .width('100%')
          .padding({ top: 6 })
        }
        SettingGroup({ title: '视频附加内容' }) {
          Column() {
            if (Capabilities.settingAvailable('showHdr')) {
              ToggleSettingRow({
                icon: 'spark',
                label: '显示 HDR / 杜比视界版本',
                caption: '在清晰度列表中提供 HDR 版本，适合支持 HDR 的屏幕。',
                isOn: this.showHdr,
                onToggle: (value: boolean) => {
                  this.onShowHdr(value);
                }
              })
            }
            if (Capabilities.settingAvailable('wantSubs')) {
              ToggleSettingRow({
                icon: 'document',
                label: '同时下载字幕与歌词',
                caption: '存在字幕或歌词时保存到「字幕」文件夹。',
                isOn: this.wantSubs,
                onToggle: (value: boolean) => {
                  this.onWantSubs(value);
                }
              })
            }
          }
          .width('100%')
        }
        Column().height(40)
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
