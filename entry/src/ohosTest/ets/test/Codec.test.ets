import { describe, expect, it } from '@ohos/hypium';
import { decode, encode } from '../../../main/ets/domain/Codec';
import { evaluate } from '../../../main/ets/domain/Engine';
import { factory } from '../../../main/ets/domain/Model';
import { detailOf, fanRule, night, START } from '../common/Fixtures';

export default function codecTest(): void {
  describe('DormPilotCodec', () => {
    it('C01_restore_custom_rule_devices_and_history', 0, () => {
      const state = night();
      state.rules.push(fanRule(state.nextId, 99, true));
      state.nextId++;
      const result = evaluate(state, START);
      const restored = decode(encode(result));
      expect(restored).assertDeepEquals(result);
      expect(restored.nextId).assertEqual(7);
      expect(restored.devices[0].on).assertTrue();
      expect(restored.history[0].time).assertEqual(START);
      expect(detailOf(restored, 5).status).assertEqual('冲突');
      // 重载后仍可继续编辑和运行，旧日志的优先级和判定保持不变。
      restored.rules[5].enabled = false;
      const rerun = evaluate(restored, START + 1);
      expect(rerun.devices[0].on).assertFalse();
      expect(rerun.history[1]).assertDeepEquals(result.history[0]);
    });

    it('C02_truncated_json_rejected', 0, () => {
      const raw = encode(factory());
      expect(() => decode(raw.slice(0, -1))).assertThrowError('无法解析 JSON');
    });

    it('C03_unknown_snapshot_version_rejected', 0, () => {
      const state = factory();
      state.version++;
      expect(() => decode(JSON.stringify(state))).assertThrowError('存档版本不受支持');
    });

    it('C04_duplicate_rule_id_rejected_on_read_and_write', 0, () => {
      const state = factory();
      state.rules[1].id = state.rules[0].id;
      expect(() => encode(state)).assertThrowError('规则编号重复');
      expect(() => decode(JSON.stringify(state))).assertThrowError('规则编号重复');
    });

    it('C05_invalid_threshold_in_mock_file_rejected', 0, () => {
      const state = factory();
      state.rules[0].conditions[0].value = 46;
      expect(() => decode(JSON.stringify(state))).assertThrowError('温度阈值');
    });

    it('C06_sensor_range_endpoints_survive_round_trip', 0, () => {
      const state = factory();
      state.env = { temperature: 0, humidity: 0, lux: 0 };
      const first = evaluate(state, START);
      first.env = { temperature: 45, humidity: 100, lux: 1000 };
      const second = evaluate(first, START + 1);
      const restored = decode(encode(second));
      expect(restored.history[1].env).assertDeepEquals(state.env);
      expect(restored.env).assertDeepEquals(first.env);
      expect(restored.history[0].env).assertDeepEquals(first.env);
    });
  });
}
