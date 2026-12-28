import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import probe from 'libprobenapi.so';

@Entry
@Component
struct Index {
  @State output: string = 'RUNNING';

  aboutToAppear(): void {
    try {
      const ctx = getContext(this) as common.UIAbilityContext;
      const result: string = probe.runProbe(ctx.filesDir + '/go_probe_io.txt');
      this.output = result;
      hilog.info(0x0000, 'GoOhosProbe', 'PROBE_OUTPUT=%{public}s', result.split('\n').join(' | '));
    } catch (e) {
      this.output = 'PROBE_RESULT=FAIL exception=' + String(e);
      hilog.error(0x0000, 'GoOhosProbe', 'PROBE_OUTPUT=%{public}s', this.output);
    }
  }

  build() {
    Scroll() {
      Text(this.output)
        .fontSize(11)
        .width('100%')
        .padding(12)
    }
    .width('100%')
    .height('100%')
  }
}
