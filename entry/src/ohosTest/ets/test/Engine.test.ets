import { describe, expect, it } from '@ohos/hypium';
import { decode, encode } from '../../../main/ets/domain/Codec';
import { evaluate, previewRound } from '../../../main/ets/domain/Engine';
import { Device, factory, validateDraft, validateRule } from '../../../main/ets/domain/Model';
import { detailOf, fanRule, night, START } from '../common/Fixtures';

export default function engineTest(): void {
  describe('DormPilotEngine', () => {
    it('E01_afternoon_controls_independent_devices', 0, () => {
      const state = factory();
      state.env = { temperature: 32, humidity: 32, lux: 850 };
      const result = evaluate(state, START);
      // 顺序为风扇、台灯、加湿器、窗帘。亮度充足不亮灯。
      expect(result.devices.map((d: Device) => d.on)).assertDeepEquals([true, false, true, false]);
      expect(detailOf(result, 2).status).assertEqual('未命中');
      expect(detailOf(result, 4).status).assertEqual('执行');
    });

    it('E02_night_quiet_wins_conflict', 0, () => {
      const state = night();
      state.devices[0].on = true;
      const result = evaluate(state, START);
      expect(result.devices[0].on).assertFalse();
      expect(result.devices[1].on).assertTrue();
      expect(result.history[0].details[0].ruleId).assertEqual(5);
      expect(detailOf(result, 5).status).assertEqual('执行');
      expect(detailOf(result, 5).before).assertTrue();
      expect(detailOf(result, 5).after).assertFalse();
      expect(detailOf(result, 1).status).assertEqual('冲突');
      expect(detailOf(result, 1).reason).assertContain('夜间静音');
    });

    it('E03_priority_change_reverses_winner', 0, () => {
      const first = evaluate(night(), START);
      first.rules[0].priority = 100;
      const second = evaluate(first, START + 1);
      expect(second.devices[0].on).assertTrue();
      expect(detailOf(second, 5).status).assertEqual('冲突');
      expect(detailOf(second, 1).status).assertEqual('执行');
      expect(second.history[1].details[0].ruleId).assertEqual(5);
      expect(second.history[0].details[0].ruleId).assertEqual(1);
    });

    it('E04_disabled_rule_cannot_block_fan', 0, () => {
      const state = night();
      state.rules[4].enabled = false;
      const result = evaluate(state, START);
      expect(detailOf(result, 5).status).assertEqual('停用');
      expect(detailOf(result, 1).status).assertEqual('执行');
      expect(result.devices[0].on).assertTrue();
    });

    it('E05_equal_priority_smaller_id_locks_unchanged_device', 0, () => {
      const state = night();
      // 故意反转数组顺序。第一条有效动作虽未改变开关，也必须阻止后一条。
      state.rules = [fanRule(2, 60, true), fanRule(1, 60, false)];
      state.devices[0].on = false;
      const result = evaluate(state, START);
      expect(result.history[0].details[0].ruleId).assertEqual(1);
      expect(detailOf(result, 1).status).assertEqual('维持');
      expect(detailOf(result, 2).status).assertEqual('冲突');
      expect(result.devices[0].on).assertFalse();
    });

    it('E06_duplicate_action_is_not_conflict', 0, () => {
      const state = night();
      state.rules = [fanRule(1, 80, true), fanRule(2, 70, true)];
      const result = evaluate(state, START);
      expect(detailOf(result, 1).status).assertEqual('执行');
      expect(detailOf(result, 2).status).assertEqual('重复');
      expect(result.devices[0].on).assertTrue();
    });

    it('E07_both_inclusive_thresholds_and_adjacent_readings', 0, () => {
      const state = night();
      state.env = { temperature: 28, humidity: 65, lux: 50 };
      const exact = evaluate(state, START);
      expect(detailOf(exact, 1).status).assertEqual('冲突');
      expect(exact.devices[0].on).assertFalse();
      // 两组单条件失配，分别排除只检查照度和只检查温度的实现。
      state.env.lux = 51;
      const brighter = evaluate(state, START + 1);
      expect(detailOf(brighter, 5).status).assertEqual('未命中');
      expect(brighter.devices[0].on).assertTrue();
      state.env.lux = 50;
      state.env.temperature = 27;
      state.devices[0].on = true;
      const cooler = evaluate(state, START + 2);
      expect(detailOf(cooler, 5).status).assertEqual('未命中');
      expect(cooler.devices[0].on).assertTrue();
    });

    it('E08_strict_operators_exclude_equality', 0, () => {
      const state = night();
      state.rules = [fanRule(1, 60, true)];
      state.env.temperature = 28;
      state.rules[0].conditions[0].op = 2;
      expect(detailOf(evaluate(state, START), 1).status).assertEqual('未命中');
      state.env.temperature = 29;
      expect(evaluate(state, START).devices[0].on).assertTrue();
      state.rules[0].conditions[0].op = 3;
      state.env.temperature = 28;
      expect(detailOf(evaluate(state, START), 1).status).assertEqual('未命中');
      state.env.temperature = 27;
      expect(evaluate(state, START).devices[0].on).assertTrue();
    });

    it('E09_no_rules_no_device_changes', 0, () => {
      const state = factory();
      state.rules = [];
      const result = evaluate(state, START);
      expect(result.devices).assertDeepEquals(state.devices);
      expect(result.history[0].details.length).assertEqual(0);
    });

    it('E10_evaluation_preserves_input_and_past_observations', 0, () => {
      const state = night();
      const input = JSON.stringify(state);
      const result = evaluate(state, START);
      expect(JSON.stringify(state)).assertEqual(input);
      result.env.lux = 888;
      result.rules[4].name = '临时改名';
      result.rules[4].conditions[0].value = 100;
      expect(result.history[0].env.lux).assertEqual(20);
      expect(detailOf(result, 5).name).assertEqual('夜间静音');
      expect(JSON.stringify(state)).assertEqual(input);
    });

    it('E11_only_ten_newest_rounds_retained', 0, () => {
      let state = factory();
      for (let i = 0; i < 11; i++) {
        state = evaluate(state, START + i);
      }
      expect(state.history.length).assertEqual(10);
      expect(state.history[0].time).assertEqual(START + 10);
      expect(state.history[9].time).assertEqual(START + 1);
    });

    it('E12_invalid_sensor_or_time_rejected_without_writes', 0, () => {
      const state = factory();
      state.env.humidity = 101;
      expect(() => evaluate(state, START)).assertThrowError('模拟环境数值无效');
      state.env.humidity = 50;
      expect(() => evaluate(state, -1)).assertThrowError('运行时间无效');
      expect(state.history.length).assertEqual(0);
    });

    it('E13_invalid_editor_fields_rejected', 0, () => {
      const rule = fanRule(1, 1, true);
      expect(validateRule(rule)).assertEqual('');
      rule.name = '   ';
      expect(validateRule(rule).length).assertLarger(0);
      rule.name = '调节通风';
      rule.device = 4;
      expect(validateRule(rule).length).assertLarger(0);
      rule.device = 0;
      rule.priority = 0;
      expect(validateRule(rule).length).assertLarger(0);
      rule.priority = 100;
      rule.conditions[0].value = 46;
      expect(validateRule(rule).length).assertLarger(0);
      rule.conditions[0].value = 45;
      expect(validateRule(rule)).assertEqual('');
    });

    it('E14_strict_limits_rejected_only_for_new_edits', 0, () => {
      const state = factory();
      const rule = state.rules[0];
      rule.conditions = [{ metric: 0, op: 2, value: 45 }];
      expect(validateDraft(rule)).assertContain('温度');
      // 旧版允许保存该条件。重启后能打开原数据，编辑修正后才能再次保存。
      const restored = decode(encode(state));
      expect(detailOf(evaluate(restored, START), rule.id).status).assertEqual('未命中');
      restored.rules[0].conditions[0].op = 0;
      expect(validateDraft(restored.rules[0])).assertEqual('');
      rule.conditions = [{ metric: 2, op: 3, value: 0 }];
      expect(validateDraft(rule)).assertContain('照度');
      rule.conditions[0].op = 1;
      expect(validateDraft(rule)).assertEqual('');
    });

    it('E15_integer_intersection_can_be_empty_or_a_single_value', 0, () => {
      const rule = fanRule(1, 60, true);
      rule.conditions = [{ metric: 0, op: 0, value: 35 }, { metric: 0, op: 1, value: 30 }];
      expect(validateDraft(rule)).assertContain('温度');
      rule.conditions = [{ metric: 1, op: 2, value: 40 }, { metric: 1, op: 3, value: 41 }];
      expect(validateDraft(rule)).assertContain('湿度');
      // 调成 40 < 湿度 < 42 后刚好允许 41，比较顺序不能改变结果。
      rule.conditions[1].value = 42;
      expect(validateDraft(rule)).assertEqual('');
      rule.conditions.reverse();
      expect(validateDraft(rule)).assertEqual('');
    });

    it('E16_different_metrics_use_independent_ranges', 0, () => {
      const rule = fanRule(1, 60, true);
      rule.conditions = [{ metric: 2, op: 0, value: 850 }, { metric: 0, op: 1, value: 10 }];
      expect(validateDraft(rule)).assertEqual('');
      rule.conditions[1].value = -1;
      expect(validateDraft(rule)).assertContain('温度阈值');
    });

    it('E17_same_name_conflict_identifies_the_winning_rule', 0, () => {
      const state = night();
      state.rules[0].name = state.rules[4].name;
      state.rules[0].priority = state.rules[4].priority;
      const result = evaluate(state, START);
      expect(detailOf(result, 5).status).assertEqual('冲突');
      expect(detailOf(result, 5).reason).assertContain('#1「夜间静音」');
      expect(result.devices[0].on).assertTrue();
    });

    it('E18_preview_matches_run_and_preserves_the_entire_snapshot', 0, () => {
      const state = evaluate(factory(), START);
      state.env = night().env;
      const before = JSON.stringify(state);
      const preview = previewRound(state);
      expect(preview.time).assertEqual(0);
      const actual = evaluate(state, START + 1).history[0];
      expect(preview.details).assertDeepEquals(actual.details);
      expect(preview.env).assertDeepEquals(actual.env);
      preview.env.lux = 888;
      preview.details[0].name = '测试副本';
      expect(JSON.stringify(state)).assertEqual(before);
    });
  });
}
