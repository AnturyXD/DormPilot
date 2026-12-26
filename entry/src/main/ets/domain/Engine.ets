import { Condition, Detail, Device, Environment, MAX_HISTORY, METRICS, OPS, Round, Rule, Snapshot, UNITS } from './Model';
import { checkSnapshot, checkTime, encode } from './Codec';

function matches(input: number, c: Condition): boolean {
  switch (c.op) {
    case 0: return input >= c.value;
    case 1: return input <= c.value;
    case 2: return input > c.value;
    case 3: return input < c.value;
    default: throw new Error('无效的比较符');
  }
}

function decide(rule: Rule, values: number[], device: Device, winners: Map<number, Rule>): Detail {
  const detail: Detail = {
    ruleId: rule.id, name: rule.name, priority: rule.priority, device: rule.device, on: rule.on,
    before: device.on, after: device.on, reason: '规则已停用，不参与判断', status: '停用'
  };
  if (!rule.enabled) {
    return detail;
  }

  // 双条件不短路，便于从记录中看到每个条件各自的判断结果。
  const reasons: string[] = [];
  let hit = true;
  for (const c of rule.conditions) {
    const input = values[c.metric];
    const ok = matches(input, c);
    const comparison = `${METRICS[c.metric]} ${input} ${OPS[c.op]} ${c.value} ${UNITS[c.metric]}`;
    reasons.push(comparison + (ok ? ' 成立' : ' 不成立'));
    if (!ok) {
      hit = false;
    }
  }
  detail.reason = reasons.join('，且');
  if (!hit) {
    detail.status = '未命中';
    return detail;
  }

  const winner = winners.get(device.id);
  if (winner !== undefined) {
    detail.status = winner.on === rule.on ? '重复' : '冲突';
    detail.reason += `。已由规则 #${winner.id}「${winner.name}」决定${winner.on ? '开启' : '关闭'}`;
    return detail;
  }
  // 即使设备已经处于目标状态，也必须锁定它，防止低优先级请求覆盖决定。
  winners.set(device.id, rule);
  detail.status = device.on === rule.on ? '维持' : '执行';
  device.on = rule.on;
  detail.after = device.on;
  return detail;
}

function copyEnv(env: Environment): Environment {
  return { temperature: env.temperature, humidity: env.humidity, lux: env.lux };
}

// 预览和正式执行使用同一套判断，只修改调用者提供的设备副本。
function runRound(next: Snapshot, time: number): Round {
  const values: number[] = [next.env.temperature, next.env.humidity, next.env.lux];
  const ordered = next.rules.slice().sort((a: Rule, b: Rule): number => {
    return a.priority === b.priority ? a.id - b.id : b.priority - a.priority;
  });
  const winners = new Map<number, Rule>();
  const round: Round = { time: time, env: copyEnv(next.env), details: [] };
  for (const rule of ordered) {
    round.details.push(decide(rule, values, next.devices[rule.device], winners));
  }
  return round;
}

// 拖动滑块时只复制四台设备。历史记录既不参与判断，也不需要逐帧序列化。
export function previewRound(state: Snapshot): Round {
  const draft: Snapshot = {
    version: state.version, env: state.env, devices: state.devices,
    rules: state.rules, nextId: state.nextId, history: []
  };
  checkSnapshot(draft);
  draft.devices = state.devices.map((d: Device): Device => {
    return { id: d.id, on: d.on };
  });
  return runRound(draft, 0);
}

// 一次运行只读取一份环境。时间由调用者注入，测试时无需读取系统时钟。
export function evaluate(state: Snapshot, time: number): Snapshot {
  checkTime(time);
  // 存档只包含 JSON 数据。先校验再深拷贝，后续编辑条件也不会篡改运行前的快照。
  const next = JSON.parse(encode(state)) as Snapshot;
  next.history.unshift(runRound(next, time));
  if (next.history.length > MAX_HISTORY) {
    next.history.pop();
  }
  return next;
}
