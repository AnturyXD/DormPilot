import { Condition, DEVICE_NAMES, MAX_VALUES, METRICS, OPS, Rule, UNITS, validateDraft } from '../domain/Model';

const GREEN = '#106D59';
const INK = '#102E32';
const MUTED = '#58716B';
const MINT = '#DDF4E8';
const PALE = '#F3F6F4';
const RED = '#AB3D35';

@Component
struct ChoiceStrip {
  labels: string[] = [];
  @Prop selected: number;
  pick: (index: number) => void = () => {};

  build() {
    Row({ space: 6 }) {
      ForEach(this.labels, (label: string, index: number) => {
        Button(label).layoutWeight(1).height(35).padding(0)
          .fontSize(15).fontWeight(this.selected === index ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.selected === index ? '#FFFFFF' : MUTED)
          .backgroundColor(this.selected === index ? GREEN : PALE)
          .onClick(() => this.pick(index));
      }, (label: string) => label);
    }.width('100%');
  }
}

@Component
struct FineSlider {
  controlId: string = '';
  @Prop value: number;
  @Prop maximum: number;
  minimum: number = 0;
  change: (value: number) => void = () => {};

  build() {
    Row({ space: 4 }) {
      Button('−').width(36).height(36).padding(0).fontSize(21).fontColor(GREEN).backgroundColor(MINT)
        .id(this.controlId + 'Minus').enabled(this.value > this.minimum).onClick(() => this.change(this.value - 1));
      Slider({ value: this.value, min: this.minimum, max: this.maximum, step: 1 })
        .id(this.controlId).layoutWeight(1).height(36).selectedColor(GREEN).trackColor('#DDE9E4')
        .blockColor(GREEN).onChange((value: number) => this.change(Math.round(value)));
      Button('+').width(36).height(36).padding(0).fontSize(21).fontColor(GREEN).backgroundColor(MINT)
        .id(this.controlId + 'Plus').enabled(this.value < this.maximum).onClick(() => this.change(this.value + 1));
    }.width('100%');
  }
}

@Component
struct ConditionPanel {
  @Prop condition: Condition;
  positionId: number = 0;
  change: (condition: Condition) => void = () => {};

  private selectMetric(metric: number): void {
    if (metric !== this.condition.metric) {
      // 切换单位时使用新指标的常用阈值，避免把 700 lx 当成 700 ℃。
      const defaults: number[] = [28, 40, 100];
      this.change({ metric: metric, op: this.condition.op, value: defaults[metric] });
    }
  }

  build() {
    Column({ space: 8 }) {
      ChoiceStrip({ labels: METRICS, selected: this.condition.metric,
        pick: (metric: number) => this.selectMetric(metric) });
      ChoiceStrip({ labels: OPS, selected: this.condition.op,
        pick: (op: number) => this.change({ metric: this.condition.metric, op: op, value: this.condition.value }) });
      FineSlider({ controlId: 'threshold' + this.positionId, value: this.condition.value,
        maximum: MAX_VALUES[this.condition.metric],
        change: (value: number) => this.change({ metric: this.condition.metric, op: this.condition.op, value: value }) });
    }.width('100%');
  }
}

@Component
export struct RuleEditor {
  @Prop initial: Rule;
  @Prop creating: boolean;
  onSave: (r: Rule) => void = () => {};
  onCancel: () => void = () => {};
  onRemove: () => void = () => {};
  @State private ruleName: string = '';
  @State private priorityValue: number = 60;
  @State private device: number = 0;
  @State private turnOn: boolean = true;
  @State private parts: Condition[] = [];
  @State private error: string = '';

  aboutToAppear(): void {
    // 编辑器只操作副本。取消时不发出保存事件，父页面的规则与历史不会被修改。
    this.ruleName = this.initial.name;
    this.priorityValue = this.initial.priority;
    this.device = this.initial.device;
    this.turnOn = this.initial.on;
    this.parts = this.initial.conditions.map((c: Condition): Condition => {
      return { metric: c.metric, op: c.op, value: c.value };
    });
  }

  private save(): void {
    const result: Rule = {
      id: this.initial.id, name: this.ruleName.trim(), enabled: this.initial.enabled,
      priority: this.priorityValue, conditions: this.parts, device: this.device, on: this.turnOn
    };
    this.error = validateDraft(result);
    if (this.error.length === 0) {
      this.onSave(result);
    }
  }

  private remove(): void {
    this.getUIContext().showAlertDialog({
      title: '删除「' + this.initial.name + '」？',
      message: '删除后，该规则不再参与联动，之前的执行记录仍会保留。',
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: { value: '删除', fontColor: RED, action: () => this.onRemove() }
    });
  }

  private toggleSecond(): void {
    this.error = '';
    if (this.parts.length === 2) {
      this.parts.pop();
    } else if (this.parts[0].metric === 2) {
      this.parts.push({ metric: 0, op: 0, value: 28 });
    } else {
      this.parts.push({ metric: 2, op: 1, value: 50 });
    }
  }

  @Builder
  conditionField(i: number) {
    Row() {
      Text(i === 0 ? '当' : '且').fontColor(INK).fontSize(16).fontWeight(FontWeight.Bold);
      Text(METRICS[this.parts[i].metric] + ' ' + OPS[this.parts[i].op] + ' ' +
        this.parts[i].value + ' ' + UNITS[this.parts[i].metric])
        .margin({ left: 8 }).fontColor(GREEN).fontSize(16).fontWeight(FontWeight.Bold);
      Blank();
      if (i === 0) {
        Button(this.parts.length === 1 ? '+ 添加条件' : '移除条件二')
          .id('toggleSecond').padding({ left: 10, right: 10 }).height(32)
          .fontSize(13).fontColor(GREEN).backgroundColor(MINT).onClick(() => this.toggleSecond());
      }
    }.width('100%');
    ConditionPanel({ positionId: i, condition: this.parts[i],
      change: (c: Condition) => { this.parts[i] = c; this.error = ''; } });
  }

  build() {
    Column() {
      Row({ space: 10 }) {
        Button('‹').id('cancelRule').width(38).height(38).padding({ bottom: 3 })
          .fontSize(28).fontColor(INK).backgroundColor('#FFFFFF').accessibilityText('返回并取消编辑')
          .onClick(() => this.onCancel());
        Text(this.creating ? '新建规则' : '编辑规则').fontSize(24).fontColor(INK).fontWeight(FontWeight.Bold);
        Blank();
        if (!this.creating) {
          Button('删除').id('removeRule').height(36).fontSize(15).fontColor(RED).backgroundColor('#FCE8E4')
            .onClick(() => this.remove());
        }
      }.width('100%').height(60);

      Scroll() {
        Column({ space: 10 }) {
          Row({ space: 10 }) {
            Text('名称').fontColor(INK).fontSize(16).fontWeight(FontWeight.Bold);
            TextInput({ text: this.ruleName, placeholder: '输入规则名称' })
              .id('ruleName').height(40).layoutWeight(1).maxLength(12).fontSize(16).fontColor(INK)
              .backgroundColor(PALE).borderRadius(12)
              .onChange((name: string) => { this.ruleName = name; this.error = ''; });
            Text(this.ruleName.length + '/12').fontSize(12).fontColor(MUTED);
          }.width('100%').padding({ left: 16, right: 16, top: 10, bottom: 10 }).backgroundColor('#FFFFFF').borderRadius(18);

          Column({ space: 8 }) {
            this.conditionField(0);
            if (this.parts.length === 2) {
              Divider().color('#E4EEEA');
              this.conditionField(1);
            }
          }.width('100%').padding(14).backgroundColor('#FFFFFF').borderRadius(18);

          Column({ space: 8 }) {
            Text('执行动作').width('100%').fontColor(INK).fontSize(16).fontWeight(FontWeight.Bold);
            ChoiceStrip({ labels: DEVICE_NAMES, selected: this.device, pick: (id: number) => { this.device = id; } });
            ChoiceStrip({ labels: ['开启', '关闭'], selected: this.turnOn ? 0 : 1,
              pick: (id: number) => { this.turnOn = id === 0; } });
          }.width('100%').padding(14).backgroundColor('#FFFFFF').borderRadius(18);

          Column({ space: 6 }) {
            Row({ space: 8 }) {
              Text('优先级').fontSize(16).fontWeight(FontWeight.Bold).fontColor(INK);
              Text(this.priorityValue.toString()).fontSize(18).fontWeight(FontWeight.Bold).fontColor(GREEN);
              Blank();
              Text('1～100，数值越大越优先').fontSize(12).fontColor(MUTED);
            }.width('100%');
            FineSlider({ controlId: 'priority', value: this.priorityValue, minimum: 1, maximum: 100,
              change: (value: number) => { this.priorityValue = value; } });
          }.width('100%').padding(14).backgroundColor('#FFFFFF').borderRadius(18);
        }.width('100%').padding({ top: 4, bottom: 8 });
      }.width('100%').layoutWeight(1).align(Alignment.TopStart).scrollBar(BarState.Off);

      if (this.error.length > 0) {
        Text(this.error).fontSize(14).fontColor(RED).width('100%');
      }
      Button('保存规则').id('saveRule').width('100%').height(48).backgroundColor(GREEN)
        .margin({ top: 8, bottom: 12 }).fontSize(17).fontWeight(FontWeight.Bold).onClick(() => this.save());
    }.width('100%').height('100%').padding({ left: 16, right: 16 }).backgroundColor(PALE);
  }
}
