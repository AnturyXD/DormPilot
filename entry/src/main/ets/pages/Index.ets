import { common } from '@kit.AbilityKit';
import { process } from '@kit.ArkTS';
import { Detail, DEVICE_NAMES, Environment, MAX_RULES, MAX_VALUES, METRICS, Round, Rule, Snapshot, UNITS,
  describe, factory, preset, validateDraft } from '../domain/Model';
import { decode, encode } from '../domain/Codec';
import { evaluate, previewRound } from '../domain/Engine';
import { Journal, JournalDataError, openJournal } from '../data/Journal';
import { RuleEditor } from './RuleEditor';

const INK = '#102E32';
const GREEN = '#106D59';
const MUTED = '#58716B';
const PALE = '#F3F6F4';
const MINT = '#DDF4E8';
const ORANGE = '#AB521D';
const WHITE = '#FFFFFF';
const ICONS: Resource[] = [$r('app.media.fan'), $r('app.media.lamp'), $r('app.media.mist'), $r('app.media.drape')];
const NAV: Resource[] = [$r('app.media.home'), $r('app.media.sliders'), $r('app.media.clock')];
const LABELS: string[] = ['模拟舱', '规则', '记录'];
const TITLES: string[] = ['宿舍智控台', '自动化规则', '执行记录'];

function pad(n: number): string {
  return n < 10 ? '0' + n : n.toString();
}

function clock(t: number): string {
  const d = new Date(t);
  const date = d.toDateString() === new Date().toDateString() ? '' : pad(d.getMonth() + 1) + '/' + pad(d.getDate()) + ' ';
  return date + pad(d.getHours()) + ':' + pad(d.getMinutes()) + ':' + pad(d.getSeconds());
}

function statusColor(status: string): string {
  if (status === '冲突') {
    return ORANGE;
  }
  if (status === '执行' || status === '维持') {
    return GREEN;
  }
  return MUTED;
}

function countOf(r: Round, status: string): number {
  return r.details.filter((d: Detail) => d.status === status).length;
}

function sensorValue(env: Environment, index: number): number {
  return index === 0 ? env.temperature : (index === 1 ? env.humidity : env.lux);
}

function labelState(on: boolean): string {
  return on ? '开' : '关';
}

@Entry
@Component
struct Index {
  @State private model: Snapshot = factory();
  @State private tab: number = 0;
  @State private selected: number = 0;
  @State private editing: boolean = false;
  @State private draft: Rule = factory().rules[0];
  @State private creating: boolean = false;
  @State private note: string = '正在读取';
  @State private ready: boolean = false;
  @State private problem: string = '';
  @State private canReset: boolean = false;
  private journal?: Journal;
  private revision: number = 0;

  aboutToAppear(): void {
    this.restore();
  }

  onBackPress(): boolean {
    if (this.editing) {
      this.editing = false;
      return true;
    }
    if (this.tab !== 0) {
      this.tab = 0;
      return true;
    }
    return false;
  }

  private async restore(): Promise<void> {
    this.problem = '';
    this.ready = false;
    this.canReset = false;
    this.journal = undefined;
    try {
      const journal = await openJournal(getContext(this) as common.UIAbilityContext);
      this.journal = journal;
      const result = await journal.load();
      this.model = result.snapshot;
      this.note = result.note;
      this.ready = true;
      console.info('[DormPilot] pid=' + process.pid + ' ' + this.note + ' rules=' + this.model.rules.length +
        ' history=' + this.model.history.length);
    } catch (error) {
      // 临时读错时禁止写默认值，避免以旧数据或空数据覆盖尚未读出的进度。
      this.canReset = error instanceof JournalDataError;
      this.problem = this.canReset ? (error as Error).message + '。可重试，或确认后重新开始。' :
        '暂时无法读取本地存档，请稍后重试。原数据未修改。';
    }
  }

  private resetAfterError(): void {
    this.getUIContext().showAlertDialog({
      title: '使用默认数据？',
      message: '保存默认规则会替换无法读取的当前存档。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '重新开始', action: () => {
        this.problem = '';
        this.ready = true;
        this.apply(factory());
      } }
    });
  }

  // 使用新对象通知 ArkUI 更新。快速操作时，只展示最后一次保存的状态。
  private async persist(): Promise<void> {
    const current = ++this.revision;
    this.note = '保存中';
    try {
      const journal = this.journal;
      if (!journal) {
        throw new Error('无法访问存储');
      }
      await journal.save(this.model);
      if (current === this.revision) {
        this.note = '已保存';
      }
    } catch {
      if (current === this.revision) {
        this.note = '保存失败，重试';
      }
    }
  }

  private apply(next: Snapshot): void {
    this.model = next;
    this.persist();
  }

  private copy(): Snapshot {
    return decode(encode(this.model));
  }

  private switchScene(index: number): void {
    const next = this.copy();
    next.env = preset(index);
    this.apply(next);
  }

  private sceneIndex(): number {
    for (let i = 0; i < 2; i++) {
      const e = preset(i);
      if (this.model.env.temperature === e.temperature && this.model.env.humidity === e.humidity &&
        this.model.env.lux === e.lux) {
        return i;
      }
    }
    return -1;
  }

  private setMetric(index: number, value: number, mode: SliderChangeMode): void {
    // 拖动期间仅刷新预览，释放时才写盘，避免每一帧写入完整历史。
    const env = this.model.env;
    const v = Math.max(0, Math.min(MAX_VALUES[index], Math.round(value)));
    this.model.env = {
      temperature: index === 0 ? v : env.temperature,
      humidity: index === 1 ? v : env.humidity,
      lux: index === 2 ? v : env.lux
    };
    if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
      this.persist();
    }
  }

  private toggleDevice(id: number): void {
    const next = this.copy();
    next.devices[id].on = !next.devices[id].on;
    this.apply(next);
  }

  private edit(rule: Rule): void {
    this.draft = rule;
    this.creating = false;
    this.editing = true;
  }

  private add(): void {
    if (this.model.rules.length >= MAX_RULES) {
      this.getUIContext().getPromptAction().showToast({ message: '最多保存 12 条规则，请先删除一条' });
      return;
    }
    const id = this.model.nextId;
    this.draft = {
      id: id, name: id === 6 ? '夜间通风' : '自定联动 ' + id, priority: 75, enabled: true,
      conditions: [{ metric: 2, op: 1, value: 50 }], device: 0, on: true
    };
    this.creating = true;
    this.editing = true;
  }

  private saveRule(rule: Rule): void {
    const next = this.copy();
    const error = validateDraft(rule);
    if (error) {
      this.getUIContext().getPromptAction().showToast({ message: error });
      return;
    }
    if (this.creating) {
      next.rules.push(rule);
      next.nextId++;
    } else {
      next.rules = next.rules.map((r: Rule) => r.id === rule.id ? rule : r);
    }
    this.editing = false;
    this.apply(next);
  }

  private removeRule(): void {
    const next = this.copy();
    next.rules = next.rules.filter((r: Rule) => r.id !== this.draft.id);
    this.editing = false;
    this.apply(next);
  }

  private toggleRule(id: number): void {
    const next = this.copy();
    for (const r of next.rules) {
      if (r.id === id) {
        r.enabled = !r.enabled;
      }
    }
    this.apply(next);
  }

  private run(): void {
    try {
      const next = evaluate(this.model, Date.now());
      this.apply(next);
      this.selected = 0;
      this.tab = 2;
    } catch {
      this.getUIContext().getPromptAction().showToast({ message: '规则或环境数据异常，本轮未执行' });
    }
  }

  // 预览只在副本中求值，不写设备或历史，实际执行仍由运行按钮触发。
  private preview(): string {
    const round = previewRound(this.model);
    const changes = round.details.filter((d: Detail) => d.status === '执行')
      .map((d: Detail) => DEVICE_NAMES[d.device] + '将' + (d.on ? '开启' : '关闭'));
    const summary = changes.length > 0 ? changes.join('，') : '本轮预计维持当前设备状态';
    const conflicts = round.details.filter((d: Detail) => d.status === '冲突');
    if (!conflicts.length) {
      return summary;
    }
    const winners = round.details.filter((d: Detail) => (d.status === '执行' || d.status === '维持') &&
      conflicts.some((c: Detail) => c.device === d.device));
    return summary + '。' + conflicts.length + ' 项冲突，' +
      winners.map((d: Detail) => DEVICE_NAMES[d.device] + '按 #' + d.ruleId + '「' + d.name + '」处理').join('，');
  }

  @Builder
  saveStatus() {
    Row({ space: 5 }) {
      Circle().width(7).height(7).fill(this.note.includes('失败') ? ORANGE : GREEN);
      Text(this.note).fontSize(13).fontColor(this.note.includes('失败') ? ORANGE : MUTED);
    }.id('saveStatus').height(36).onClick(() => { if (this.note.includes('失败')) { this.persist(); } });
  }

  @Builder
  header() {
    Row() {
      Text(TITLES[this.tab]).fontColor(INK).fontSize(25).fontWeight(FontWeight.Bold);
      Blank();
      if (this.tab === 1) {
        Button('＋ 新建规则').id('newRule').height(36).fontSize(14).fontWeight(FontWeight.Medium)
          .backgroundColor(GREEN).onClick(() => this.add());
      } else {
        this.saveStatus();
      }
    }.width('100%').height(58);
  }

  @Builder
  presetButton(index: number, name: string) {
    Button(name).id('scene' + index).height(34).fontSize(14).fontWeight(FontWeight.Medium)
      .fontColor(this.sceneIndex() === index ? INK : WHITE)
      .backgroundColor(this.sceneIndex() === index ? '#C0F2C7' : '#33FFFFFF')
      .onClick(() => this.switchScene(index));
  }

  @Builder
  hero() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Image(this.model.env.lux > 100 ? $r('app.media.afternoon') : $r('app.media.evening'))
        .width('47%').height(106).objectFit(ImageFit.Contain);
      Column({ space: 6 }) {
        Text('DORMPILOT   /   模拟场景').fontColor('#BADBD2').fontWeight(FontWeight.Medium).fontSize(12);
        Text(this.sceneIndex() === 0 ? '午后自习' : (this.sceneIndex() === 1 ? '闷热夜晚' : '自定义环境'))
          .fontWeight(FontWeight.Bold).fontSize(23).fontColor(WHITE);
        Row({ space: 6 }) {
          this.presetButton(0, '午后');
          this.presetButton(1, '夜晚');
        }
      }.alignItems(HorizontalAlign.Start).width('100%').padding(16);
    }.width('100%').backgroundColor(this.model.env.lux > 100 ? '#124D46' : '#202F4C').borderRadius(20).clip(true);
  }

  @Builder
  stepButton(index: number, delta: number) {
    Button(delta > 0 ? '＋' : '−', { type: ButtonType.Circle })
      .width(30).height(30).padding(0).fontSize(18).fontColor(GREEN).backgroundColor(PALE)
      .id((delta > 0 ? 'increase' : 'decrease') + index)
      .accessibilityText(METRICS[index] + (delta > 0 ? '增加一' : '减少一') + UNITS[index])
      .enabled(delta > 0 ? sensorValue(this.model.env, index) < MAX_VALUES[index] :
        sensorValue(this.model.env, index) > 0)
      .onClick(() => this.setMetric(index, sensorValue(this.model.env, index) + delta, SliderChangeMode.Click));
  }

  @Builder
  sensor(index: number) {
    Row({ space: 6 }) {
      Text(METRICS[index]).fontColor(INK).fontSize(15).fontWeight(FontWeight.Medium);
      Slider({ value: sensorValue(this.model.env, index), min: 0, max: MAX_VALUES[index], step: 1 })
        .id('env' + index).layoutWeight(1).height(40).trackThickness(5).blockSize({ width: 18, height: 18 })
        .selectedColor(index === 0 ? '#E19251' : (index === 1 ? '#4D96B0' : '#3B9F79'))
        .trackColor('#E7EEEA').blockColor(WHITE)
        .onChange((value: number, mode: SliderChangeMode) => this.setMetric(index, value, mode));
      this.stepButton(index, -1);
      Text(sensorValue(this.model.env, index) + ' ' + UNITS[index]).width(62)
        .textAlign(TextAlign.Center).fontSize(16).fontColor(INK).fontWeight(FontWeight.Bold);
      this.stepButton(index, 1);
    }.height(40).width('100%');
  }

  @Builder
  device(id: number) {
    Row({ space: 8 }) {
      Image(ICONS[id]).width(25).height(25).opacity(this.model.devices[id].on ? 1 : 0.75);
      Text(DEVICE_NAMES[id]).fontSize(15).fontWeight(FontWeight.Medium).fontColor(INK).layoutWeight(1);
      Text(labelState(this.model.devices[id].on)).fontSize(13).fontWeight(FontWeight.Bold)
        .fontColor(this.model.devices[id].on ? WHITE : MUTED).width(30).height(27).textAlign(TextAlign.Center)
        .backgroundColor(this.model.devices[id].on ? GREEN : '#EFF3F1').borderRadius(12);
    }.layoutWeight(1).height(60).padding({ left: 12, right: 12 }).id('device' + id)
      .backgroundColor(this.model.devices[id].on ? MINT : WHITE).borderRadius(16)
      .onClick(() => this.toggleDevice(id));
  }

  @Builder
  desk() {
    Column({ space: 12 }) {
      this.hero();
      Column() {
        this.sensor(0);
        this.sensor(1);
        this.sensor(2);
      }.padding({ left: 16, right: 16, top: 7, bottom: 7 }).width('100%').backgroundColor(WHITE).borderRadius(18);
      Row() {
        Text('设备控制').fontColor(INK).fontSize(18).fontWeight(FontWeight.Bold);
        Blank();
        Text('点击切换开关').fontSize(13).fontColor(MUTED);
      }.width('100%').margin({ top: 4 });
      Row({ space: 10 }) {
        this.device(0);
        this.device(1);
      }.width('100%');
      Row({ space: 10 }) {
        this.device(2);
        this.device(3);
      }.width('100%');
      Column({ space: 5 }) {
        Text('联动预览').fontSize(13).fontWeight(FontWeight.Bold).fontColor(GREEN);
        Text(this.preview()).fontColor(INK).fontSize(14).lineHeight(20);
      }.alignItems(HorizontalAlign.Start).width('100%').backgroundColor('#E4EEEA').borderRadius(15)
        .padding({ top: 12, bottom: 12, left: 14, right: 14 });
      if (this.model.history.length > 0) {
        Row({ space: 6 }) {
          Text('上次运行  ' + clock(this.model.history[0].time)).fontSize(13).fontColor(MUTED);
          Blank();
          Text(countOf(this.model.history[0], '执行') + ' 项变化  ·  ' +
            countOf(this.model.history[0], '冲突') + ' 项冲突').fontColor(GREEN).fontSize(13);
          Image($r('app.media.arrow')).width(14).height(14);
        }.height(40).width('100%').onClick(() => { this.selected = 0; this.tab = 2; });
      }
    }.width('100%').padding({ bottom: 6 });
  }

  @Builder
  ruleCard(rule: Rule) {
    Row({ space: 10 }) {
      Column({ space: 6 }) {
        Row({ space: 7 }) {
          Text(rule.name).fontColor(rule.enabled ? INK : MUTED).fontSize(16).fontWeight(FontWeight.Bold)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).constraintSize({ maxWidth: '72%' });
          Text('P' + rule.priority).fontColor(GREEN).fontSize(12).fontWeight(FontWeight.Bold)
            .backgroundColor(MINT).padding({ top: 3, bottom: 3, left: 7, right: 7 }).borderRadius(7);
        }
        Text(describe(rule.conditions[0]) + (rule.conditions.length === 2 ? ' 且 ' + describe(rule.conditions[1]) : ''))
          .fontColor(MUTED).fontSize(13);
        Row({ space: 6 }) {
          Image(ICONS[rule.device]).width(16).height(16);
          Text((rule.on ? '开启' : '关闭') + DEVICE_NAMES[rule.device]).fontSize(14).fontColor(GREEN);
          Text('#' + rule.id).fontColor(MUTED).fontSize(12);
          Text('编辑 ›').fontColor(MUTED).fontSize(13).margin({ left: 6 });
        }
      }.alignItems(HorizontalAlign.Start).layoutWeight(1).id('edit' + rule.id).onClick(() => this.edit(rule));
      Toggle({ type: ToggleType.Switch, isOn: rule.enabled }).selectedColor(GREEN).id('toggle' + rule.id)
        .onChange((checked: boolean) => { if (checked !== rule.enabled) { this.toggleRule(rule.id); } });
    }.width('100%').padding(14).backgroundColor(WHITE).borderRadius(18);
  }

  @Builder
  rules() {
    Column({ space: 10 }) {
      if (this.model.rules.length === 0) {
        Text('暂无规则，请点击右上角新建规则。').width('100%').padding(18).fontColor(MUTED);
      }
      ForEach(this.model.rules.slice().reverse(), (r: Rule) => {
        this.ruleCard(r);
      }, (r: Rule) => JSON.stringify(r));
    }.width('100%').padding({ bottom: 14 });
  }

  @Builder
  timeChip(r: Round, index: number) {
    Button((index === 0 ? '最新  ' : '') + clock(r.time)).id('round' + index)
      .fontSize(13).height(33).fontColor(this.selected === index ? WHITE : GREEN)
      .backgroundColor(this.selected === index ? GREEN : WHITE)
      .onClick(() => { this.selected = index; });
  }

  @Builder
  recordHead() {
    Row() {
      Column({ space: 6 }) {
        Text('本轮环境').fontColor('#B0DCD1').fontSize(13);
        Text(this.model.history[this.selected].env.temperature + ' ℃   ' + this.model.history[this.selected].env.humidity +
          ' %   ' + this.model.history[this.selected].env.lux + ' lx')
          .fontColor(WHITE).fontSize(16).fontWeight(FontWeight.Bold);
      }.alignItems(HorizontalAlign.Start);
      Blank();
      Column({ space: 6 }) {
        Text(countOf(this.model.history[this.selected], '执行') + ' 项变化').fontColor('#C0F2C7').fontSize(14);
        Text(countOf(this.model.history[this.selected], '冲突') + ' 项冲突').fontColor('#FFD2A0').fontSize(14);
      }.alignItems(HorizontalAlign.End);
    }.width('100%').padding(16).backgroundColor(INK).borderRadius(18);
  }

  @Builder
  detail(d: Detail, index: number) {
    Column({ space: 6 }) {
      Row({ space: 7 }) {
        Text(pad(index + 1)).fontSize(13).fontColor(MUTED);
        Text(d.name).fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK).layoutWeight(1)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis });
        Text('P' + d.priority).fontSize(13).fontColor(MUTED);
        Text(d.status).fontColor(statusColor(d.status)).fontSize(13).fontWeight(FontWeight.Bold)
          .padding({ left: 8, right: 8, top: 3, bottom: 3 }).borderRadius(7)
          .backgroundColor(d.status === '冲突' ? '#FFEAD7' : (statusColor(d.status) === GREEN ? MINT : PALE));
      }.width('100%');
      Text(d.reason).fontSize(13).lineHeight(19).fontColor(MUTED).width('100%');
      Row({ space: 6 }) {
        Image(ICONS[d.device]).width(16).height(16);
        Text(DEVICE_NAMES[d.device] + '   ' + labelState(d.before) + ' → ' + labelState(d.after))
          .fontSize(14).fontColor(GREEN).fontWeight(FontWeight.Medium);
        Blank();
        Text('#' + d.ruleId + '  设定' + (d.on ? '开启' : '关闭')).fontSize(12).fontColor(MUTED);
      }.width('100%');
    }.width('100%').padding(13).borderRadius(16).backgroundColor(WHITE);
  }

  @Builder
  records() {
    if (this.model.history.length === 0) {
      Column({ space: 16 }) {
        Image($r('app.media.clock')).width(46).height(46);
        Text('还没有运行记录').fontColor(INK).fontSize(20).fontWeight(FontWeight.Bold);
        Text('在模拟舱调整环境，再运行一次联动。').fontSize(14).fontColor(MUTED);
        Button('前往模拟舱').backgroundColor(GREEN).onClick(() => { this.tab = 0; });
      }.width('100%').padding({ top: 110 });
    } else {
      Column({ space: 10 }) {
        Scroll() {
          Row({ space: 7 }) {
            ForEach(this.model.history, (r: Round, i: number) => {
              this.timeChip(r, i);
            }, (r: Round, i: number) => r.time + '_' + i);
          }
        }.scrollable(ScrollDirection.Horizontal).scrollBar(BarState.Off).width('100%').align(Alignment.Start);
        this.recordHead();
        if (this.model.history[this.selected].details.length === 0) {
          Text('本轮没有规则，设备保持原状。').fontColor(MUTED).fontSize(15);
        }
        ForEach(this.model.history[this.selected].details, (d: Detail, i: number) => {
          this.detail(d, i);
        }, (d: Detail, i: number) => this.selected + '_' + i + '_' + JSON.stringify(d));
        Text('按执行顺序展示，保留最近 10 轮。').fontColor(MUTED).fontSize(12);
      }.width('100%').padding({ bottom: 12 });
    }
  }

  @Builder
  navItem(index: number) {
    Column({ space: 3 }) {
      Image(NAV[index]).width(23).height(23).opacity(this.tab === index ? 1 : 0.60);
      Text(LABELS[index]).fontSize(12).fontColor(this.tab === index ? GREEN : '#657B76')
        .fontWeight(this.tab === index ? FontWeight.Bold : FontWeight.Medium);
    }.layoutWeight(1).height(50).justifyContent(FlexAlign.Center).id('tab' + index)
      .onClick(() => {
        this.tab = index;
        this.selected = 0;
      });
  }

  build() {
    Column() {
      if (!this.ready) {
        Column({ space: 16 }) {
          if (!this.problem) {
            LoadingProgress().height(36).width(36).color(GREEN);
          } else {
            Text(this.problem).fontSize(16).fontColor(INK);
            Button('重新读取').backgroundColor(GREEN).onClick(() => this.restore());
            if (this.canReset) {
              Button('使用默认数据').fontColor(GREEN).backgroundColor(MINT).onClick(() => this.resetAfterError());
            }
          }
        }.justifyContent(FlexAlign.Center).width('100%').height('100%').padding(22);
      } else if (this.editing) {
        RuleEditor({ initial: this.draft, creating: this.creating, onSave: (r: Rule) => this.saveRule(r),
          onRemove: () => this.removeRule(), onCancel: () => { this.editing = false; } });
      } else {
        Column() {
          this.header();
          if (this.tab === 1) {
            Row({ space: 8 }) {
              Text('P 值越大越优先，同级按编号升序。').layoutWeight(1).fontSize(13).fontColor(MUTED);
              this.saveStatus();
            }.width('100%').margin({ bottom: 6 });
          }
          Scroll() {
            Column() {
              if (this.tab === 0) {
                this.desk();
              } else if (this.tab === 1) {
                this.rules();
              } else {
                this.records();
              }
            }.width('100%');
          }.layoutWeight(1).width('100%').align(Alignment.TopStart).scrollBar(BarState.Off);
          if (this.tab === 0) {
            Button() {
              Row({ space: 8 }) {
                Image($r('app.media.play')).width(18).height(18);
                Text('运行联动').fontColor(WHITE).fontWeight(FontWeight.Bold).fontSize(17);
                Text(this.model.rules.filter((r: Rule) => r.enabled).length + ' 条已启用')
                  .fontColor('#CEEEE0').fontSize(13);
              }
            }.id('run').width('100%').height(48).backgroundColor(GREEN)
              .margin({ top: 6, bottom: 12 }).onClick(() => this.run());
          }
        }.width('100%').layoutWeight(1).padding({ left: 16, right: 16 });
        Row() {
          this.navItem(0);
          this.navItem(1);
          this.navItem(2);
        }.width('100%').height(60).backgroundColor(WHITE);
      }
    }.width('100%').height('100%').backgroundColor(PALE);
  }
}
