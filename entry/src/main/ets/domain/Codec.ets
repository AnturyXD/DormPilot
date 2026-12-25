import {
  DEVICE_NAMES, Environment, MAX_HISTORY, MAX_RULES, MAX_VALUES, Round, Snapshot, VERSION, inRange, validateRule
} from './Model';

const STATUSES: string[] = ['执行', '维持', '冲突', '重复', '未命中', '停用'];

export function checkTime(time: number): void {
  if (!inRange(time, 0, 8640000000000000)) {
    throw new Error('运行时间无效');
  }
}

function checkEnvironment(env: Environment): void {
  if (!env || !inRange(env.temperature, 0, MAX_VALUES[0]) ||
    !inRange(env.humidity, 0, MAX_VALUES[1]) || !inRange(env.lux, 0, MAX_VALUES[2])) {
    throw new Error('模拟环境数值无效');
  }
}

function checkRound(round: Round, nextId: number): void {
  if (!round || !Array.isArray(round.details) || round.details.length > MAX_RULES) {
    throw new Error('存档中的运行记录无效');
  }
  checkTime(round.time);
  checkEnvironment(round.env);
  // 已删除的规则仍可出现在旧记录里，同一轮却不能出现两个相同编号。
  const seen = new Set<number>();
  for (const d of round.details) {
    if (!d || !inRange(d.ruleId, 1, nextId - 1) || seen.has(d.ruleId) ||
      typeof d.name !== 'string' || d.name.trim().length === 0 || d.name.length > 12 ||
      !inRange(d.priority, 1, 100) || !inRange(d.device, 0, DEVICE_NAMES.length - 1) ||
      typeof d.on !== 'boolean' || typeof d.before !== 'boolean' || typeof d.after !== 'boolean' ||
      typeof d.reason !== 'string' || !inRange(d.reason.length, 1, 256) || STATUSES.indexOf(d.status) < 0) {
      throw new Error('存档中的执行明细无效');
    }
    seen.add(d.ruleId);
  }
}

// JSON.parse 的类型断言不会验证实际字段。读档、写档和运行共用同一套检查。
export function checkSnapshot(state: Snapshot): void {
  if (!state || state.version !== VERSION) {
    throw new Error('存档版本不受支持');
  }
  checkEnvironment(state.env);
  if (!Array.isArray(state.devices) || state.devices.length !== DEVICE_NAMES.length) {
    throw new Error('设备列表不完整');
  }
  for (let i = 0; i < state.devices.length; i++) {
    const device = state.devices[i];
    if (!device || device.id !== i || typeof device.on !== 'boolean') {
      throw new Error('设备编号或开关状态无效');
    }
  }
  if (!Array.isArray(state.rules) || state.rules.length > MAX_RULES ||
    !Number.isSafeInteger(state.nextId) || state.nextId < 1) {
    throw new Error('规则列表或下一编号无效');
  }
  const seen = new Set<number>();
  for (const rule of state.rules) {
    const error = validateRule(rule);
    if (error.length > 0) {
      throw new Error(error);
    }
    if (seen.has(rule.id)) {
      throw new Error('规则编号重复');
    }
    if (rule.id >= state.nextId) {
      throw new Error('下一编号必须大于已有编号');
    }
    seen.add(rule.id);
  }
  if (!Array.isArray(state.history) || state.history.length > MAX_HISTORY) {
    throw new Error('历史记录列表无效');
  }
  for (const round of state.history) {
    checkRound(round, state.nextId);
  }
}

export function encode(state: Snapshot): string {
  checkSnapshot(state);
  return JSON.stringify(state);
}

export function decode(raw: string): Snapshot {
  let state: Snapshot;
  try {
    state = JSON.parse(raw) as Snapshot;
  } catch {
    throw new Error('存档格式错误，无法解析 JSON');
  }
  checkSnapshot(state);
  return state;
}
