import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { factory, Snapshot } from '../domain/Model';
import { encode, decode } from '../domain/Codec';

const PART_SIZE = 1800;
const MAX_PARTS = 64;

// 仅用来标记已读到但不可信的数据。端口读写异常应向上抛出，不能当作损坏而重置。
export class JournalDataError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'JournalDataError';
  }
}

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
    if (parts.length >= MAX_PARTS) {
      throw new Error('存档过大，无法保存');
    }
    let end = Math.min(start + PART_SIZE, raw.length);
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
  private active: string = '';
  private readFailed: boolean = false;
  private pendingRollback: string = '';
  private tail: Promise<void> = Promise.resolve();

  constructor(port: StoragePort) {
    this.port = port;
  }

  private async readSlot(slot: string, count: string): Promise<Snapshot> {
    const length = Number(count);
    if (!Number.isInteger(length) || length < 1 || length > MAX_PARTS || length.toString() !== count) {
      throw new JournalDataError('存档段数错误');
    }
    const parts: string[] = [];
    for (let i = 0; i < length; i++) {
      const segment = await this.port.read(slot + '_' + i);
      if (typeof segment !== 'string' || !segment || segment.length > PART_SIZE) {
        throw new JournalDataError('存档不完整');
      }
      parts.push(segment);
    }
    try {
      return decode(parts.join(''));
    } catch (error) {
      throw new JournalDataError((error as Error).message);
    }
  }

  private async candidate(slot: string, count: string): Promise<Snapshot | undefined> {
    if (count === '') {
      return undefined;
    }
    try {
      return await this.readSlot(slot, count);
    } catch (error) {
      if (error instanceof JournalDataError) {
        return undefined;
      }
      throw error as Error;
    }
  }

  private async restore(): Promise<LoadResult> {
    const head = await this.port.read('head');
    if (head === 'A' || head === 'B') {
      const current = await this.candidate(head, await this.port.read(head + '_count'));
      if (current) {
        this.active = head;
        return { snapshot: current, note: '已恢复' };
      }
      const other = head === 'A' ? 'B' : 'A';
      const previous = await this.readSlot(other, await this.port.read(other + '_count'));
      this.active = other;
      return { snapshot: previous, note: '已恢复备份' };
    }

    // 无索引时，旧格式没有提交序号。最后一次运行时间不能反映后续规则修改的先后。
    const countA = await this.port.read('A_count');
    const countB = await this.port.read('B_count');
    if (head === '' && countA === '' && countB === '') {
      this.active = '';
      return { snapshot: factory(), note: '本地模拟' };
    }
    const a = await this.candidate('A', countA);
    const b = await this.candidate('B', countB);
    if (a && b) {
      throw new JournalDataError('存档索引损坏，无法判断两份存档的新旧');
    }
    const only = a ?? b;
    if (!only) {
      throw new JournalDataError('索引异常且没有可恢复的存档');
    }
    this.active = a ? 'A' : 'B';
    return { snapshot: only, note: '已恢复备份' };
  }

  async load(): Promise<LoadResult> {
    await this.tail;
    try {
      await this.rollbackIfNeeded();
      const result = await this.restore();
      this.readFailed = false;
      return result;
    } catch (error) {
      this.readFailed = !(error instanceof JournalDataError);
      throw error as Error;
    }
  }

  private async rollbackIfNeeded(): Promise<void> {
    if (!this.pendingRollback) {
      return;
    }
    // put 可能已更新进程内缓存。除恢复索引外还须撤销段数，避免把失败的首次保存当备份。
    await this.port.write(this.pendingRollback + '_count', '');
    await this.port.write('head', this.active);
    await this.port.flush();
    this.pendingRollback = '';
  }

  private async commit(parts: string[]): Promise<void> {
    if (this.readFailed) {
      throw new Error('请先重新读取存档');
    }
    await this.rollbackIfNeeded();
    const slot = this.active === 'A' ? 'B' : 'A';
    // 先使目标槽失效。完成全部分片并成功落盘后才更新内存中的活动槽。
    await this.port.write(slot + '_count', '');
    this.pendingRollback = slot;
    try {
      for (let i = 0; i < parts.length; i++) {
        await this.port.write(slot + '_' + i, parts[i]);
      }
      await this.port.write(slot + '_count', parts.length.toString());
      await this.port.write('head', slot);
      await this.port.flush();
      this.active = slot;
      this.pendingRollback = '';
    } catch (error) {
      // 回滚失败则保留标志，下次读写会先重试回滚。
      await this.rollbackIfNeeded();
      throw error as Error;
    }
  }

  async save(state: Snapshot): Promise<void> {
    // 入队时固定快照。一次失败不能让后面的写入都被拒绝。
    const parts = splitText(encode(state));
    const task = this.tail.then(() => this.commit(parts));
    this.tail = task.catch(() => {});
    return task;
  }
}

export async function openJournal(context: common.Context, name: string = 'dorm_pilot_v1'): Promise<Journal> {
  const store = await preferences.getPreferences(context, { name: name });
  return new Journal(new LocalPort(store));
}
