import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { factory, Snapshot } from '../domain/Model';
import { encode, decode } from '../domain/Codec';

// 用一个窄接口隔离 Preferences，测试时可注入可控的内存实现。
export interface StoragePort {
  read(key: string): Promise<string>;
  write(key: string, value: string): Promise<void>;
  flush(): Promise<void>;
}

class LocalPort implements StoragePort {
  private store: preferences.Preferences;

  constructor(store: preferences.Preferences) {
    this.store = store;
  }

  async read(key: string): Promise<string> {
    return await this.store.get(key, '') as string;
  }

  async write(key: string, value: string): Promise<void> {
    await this.store.put(key, value);
  }

  async flush(): Promise<void> {
    await this.store.flush();
  }
}

export interface LoadResult {
  snapshot: Snapshot;
  note: string;
}

// 以 UTF-16 码元分段，预留多字节编码空间，边界不拆开代理对。
function splitText(raw: string): string[] {
  const parts: string[] = [];
  let start = 0;
  while (start < raw.length) {
    let end = Math.min(start + 1800, raw.length);
    const last = raw.charCodeAt(end - 1);
    if (last >= 0xD800 && last <= 0xDBFF) {
      end--;
    }
    parts.push(raw.substring(start, end));
    start = end;
  }
  return parts;
}

export class Journal {
  private port: StoragePort;
  private active: string = 'B';
  private tail: Promise<void> = Promise.resolve();

  constructor(port: StoragePort) {
    this.port = port;
  }

  private async readSlot(slot: string): Promise<Snapshot> {
    const length = Number(await this.port.read(slot + '_count'));
    if (!Number.isInteger(length) || length < 1 || length > 64) {
      throw new Error('存档段数错误');
    }
    const parts: string[] = [];
    for (let i = 0; i < length; i++) {
      const segment = await this.port.read(slot + '_' + i);
      if (!segment) {
        throw new Error('存档不完整');
      }
      parts.push(segment);
    }
    return decode(parts.join(''));
  }

  async load(): Promise<LoadResult> {
    const head = await this.port.read('head');
    if (head === '') {
      return { snapshot: factory(), note: '本地模拟' };
    }
    if (head !== 'A' && head !== 'B') {
      throw new Error('存档索引无法识别');
    }
    this.active = head;
    try {
      const current = await this.readSlot(head);
      return { snapshot: current, note: '已恢复' };
    } catch {
      this.active = head === 'A' ? 'B' : 'A';
      const previous = await this.readSlot(this.active);
      return { snapshot: previous, note: '已恢复备份' };
    }
  }

  private async commit(raw: string): Promise<void> {
    // 非活动槽完整写入后才换索引；落盘失败时内存中的活动槽不变。
    const slot = this.active === 'A' ? 'B' : 'A';
    const parts = splitText(raw);
    for (let i = 0; i < parts.length; i++) {
      await this.port.write(slot + '_' + i, parts[i]);
    }
    await this.port.write(slot + '_count', parts.length.toString());
    await this.port.write('head', slot);
    await this.port.flush();
    this.active = slot;
  }

  async save(state: Snapshot): Promise<void> {
    // 入队时固定快照。一次失败不能让后面的写入都被拒绝。
    const raw = encode(state);
    const task = this.tail.then(() => this.commit(raw));
    this.tail = task.catch(() => {});
    return task;
  }
}

export async function openJournal(context: common.UIAbilityContext): Promise<Journal> {
  const store = await preferences.getPreferences(context, { name: 'dorm_pilot_v1' });
  return new Journal(new LocalPort(store));
}
