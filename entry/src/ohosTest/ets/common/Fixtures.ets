import { Detail, factory, preset, Rule, Snapshot } from '../../../main/ets/domain/Model';

// 用固定时间和室内读数代替时钟与传感器，便于对照两轮演练结果。
export const START: number = 1798203600000;

export function night(): Snapshot {
  const state = factory();
  state.env = preset(1);
  return state;
}

export function fanRule(id: number, priority: number, on: boolean): Rule {
  return {
    id: id, name: '风扇规则' + id, enabled: true, priority: priority,
    conditions: [{ metric: 0, op: 0, value: 28 }], device: 0, on: on
  };
}

// 按规则编号读取日志，避免把规则的创建顺序误作执行顺序。
export function detailOf(state: Snapshot, id: number): Detail {
  const detail = state.history[0].details.find((item: Detail) => item.ruleId === id);
  if (!detail) {
    throw new Error('缺少规则 ' + id + ' 的执行明细');
  }
  return detail;
}
