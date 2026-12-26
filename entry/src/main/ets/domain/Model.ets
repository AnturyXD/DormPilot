// 编号同时用于界面选项和存档，调整顺序时须同步更新存档版本。
export const DEVICE_NAMES: string[] = ['风扇', '台灯', '加湿器', '窗帘'];
export const METRICS: string[] = ['温度', '湿度', '照度'];
export const UNITS: string[] = ['℃', '%', 'lx'];
export const MAX_VALUES: number[] = [45, 100, 1000];
export const OPS: string[] = ['≥', '≤', '>', '<'];
export const MAX_RULES: number = 12;
export const MAX_HISTORY: number = 10;
export const VERSION: number = 1;

export interface Environment {
  temperature: number;
  humidity: number;
  lux: number;
}

export interface Device {
  id: number;
  on: boolean;
}

export interface Condition {
  metric: number;
  op: number;
  value: number;
}

export interface Rule {
  id: number;
  name: string;
  enabled: boolean;
  priority: number;
  conditions: Condition[];
  device: number;
  on: boolean;
}

// 明细保留当时的名称、判断依据和动作，不用当前规则回填旧日志。
export interface Detail {
  ruleId: number;
  name: string;
  priority: number;
  device: number;
  on: boolean;
  before: boolean;
  after: boolean;
  reason: string;
  status: string;
}

export interface Round {
  time: number;
  env: Environment;
  details: Detail[];
}

export interface Snapshot {
  version: number;
  env: Environment;
  devices: Device[];
  rules: Rule[];
  nextId: number;
  history: Round[];
}

export function preset(index: number): Environment {
  if (index === 0) {
    return { temperature: 32, humidity: 32, lux: 850 };
  }
  if (index === 1) {
    return { temperature: 29, humidity: 65, lux: 20 };
  }
  throw new Error('场景不存在');
}

export function factory(): Snapshot {
  const devices: Device[] = [
    { id: 0, on: false }, { id: 1, on: false }, { id: 2, on: false }, { id: 3, on: true }
  ];
  const rules: Rule[] = [
    { id: 1, name: '高温通风', enabled: true, priority: 60, device: 0, on: true,
      conditions: [{ metric: 0, op: 0, value: 28 }] },
    { id: 2, name: '暗光照明', enabled: true, priority: 50, device: 1, on: true,
      conditions: [{ metric: 2, op: 1, value: 100 }] },
    { id: 3, name: '干燥加湿', enabled: true, priority: 40, device: 2, on: true,
      conditions: [{ metric: 1, op: 1, value: 40 }] },
    { id: 4, name: '强光遮阳', enabled: true, priority: 70, device: 3, on: false,
      conditions: [{ metric: 2, op: 0, value: 700 }] },
    { id: 5, name: '夜间静音', enabled: true, priority: 90, device: 0, on: false,
      conditions: [{ metric: 2, op: 1, value: 50 }, { metric: 0, op: 0, value: 28 }] }
  ];
  return { version: VERSION, env: preset(0), devices: devices, rules: rules, nextId: 6, history: [] };
}

export function describe(c: Condition): string {
  return `${METRICS[c.metric]} ${OPS[c.op]} ${c.value} ${UNITS[c.metric]}`;
}

export function inRange(n: number, min: number, max: number): boolean {
  return Number.isSafeInteger(n) && n >= min && n <= max;
}

// 读档和执行时只检查数据是否合法，允许旧版中永远不会命中的规则被载入并修正。
export function validateRule(r: Rule): string {
  if (!r || !Number.isSafeInteger(r.id) || r.id < 1) {
    return '规则编号无效';
  }
  if (typeof r.name !== 'string' || r.name.trim().length === 0 || r.name.length > 12) {
    return '请输入 1～12 个字符的规则名称';
  }
  if (!inRange(r.priority, 1, 100)) {
    return '优先级须为 1～100 的整数';
  }
  if (!inRange(r.device, 0, DEVICE_NAMES.length - 1) ||
    typeof r.enabled !== 'boolean' || typeof r.on !== 'boolean') {
    return '设备、动作或启用状态无效';
  }
  if (!Array.isArray(r.conditions) || !inRange(r.conditions.length, 1, 2)) {
    return '每条规则需要一至两个条件';
  }
  for (const c of r.conditions) {
    if (!c || !inRange(c.metric, 0, METRICS.length - 1) || !inRange(c.op, 0, OPS.length - 1)) {
      return '请选择有效的指标和比较符';
    }
    if (!inRange(c.value, 0, MAX_VALUES[c.metric])) {
      return `${METRICS[c.metric]}阈值须为 0～${MAX_VALUES[c.metric]} 的整数`;
    }
  }
  return '';
}

// 新建或修改时进一步检查是否存在可触发的整数读数。不同指标各自求交集。
export function validateDraft(r: Rule): string {
  const error = validateRule(r);
  if (error) {
    return error;
  }
  const lower: number[] = [0, 0, 0];
  const upper = MAX_VALUES.slice();
  for (const c of r.conditions) {
    const m = c.metric;
    // 将严格不等式换成闭区间，例如温度 > 28 等价于至少 29 ℃。
    if (c.op === 0 || c.op === 2) {
      lower[m] = Math.max(lower[m], c.value + (c.op === 2 ? 1 : 0));
    } else {
      upper[m] = Math.min(upper[m], c.value - (c.op === 3 ? 1 : 0));
    }
    if (lower[m] > upper[m]) {
      return `${METRICS[m]}在 0～${MAX_VALUES[m]} ${UNITS[m]} 内没有符合条件的整数，请调整阈值或比较符`;
    }
  }
  return '';
}
