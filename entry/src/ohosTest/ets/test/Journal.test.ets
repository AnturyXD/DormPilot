import { describe, expect, it } from '@ohos/hypium';
import { Journal, StoragePort } from '../../../main/ets/data/Journal';
import { evaluate } from '../../../main/ets/domain/Engine';
import { factory } from '../../../main/ets/domain/Model';
import { night, START } from '../common/Fixtures';

// 仅替换磁盘端口。序列化、双槽选择、保存队列和分片由真实的 Journal 执行。
class MemoryPort implements StoragePort {
  private fields: Map<string, string> = new Map<string, string>();
  failRead: boolean = false;
  failNextWrite: boolean = false;
  flushCount: number = 0;

  async read(key: string): Promise<string> {
    if (this.failRead) {
      throw new Error('模拟读取异常');
    }
    return this.fields.get(key) ?? '';
  }

  async write(key: string, value: string): Promise<void> {
    if (this.failNextWrite) {
      this.failNextWrite = false;
      throw new Error('模拟写入异常');
    }
    this.fields.set(key, value);
  }

  async flush(): Promise<void> {
    this.flushCount++;
  }
}

export default function journalTest(): void {
  describe('DormPilotJournal', () => {
    it('J01_damaged_head_recovers_previous_and_can_save_again', 0, async () => {
      const port = new MemoryPort();
      const writer = new Journal(port);
      const previous = evaluate(factory(), START);
      const latest = evaluate(night(), START + 1);
      await writer.save(previous);
      await writer.save(latest);
      const currentSlot = await port.read('head');
      await port.write(currentSlot + '_0', '');
      const reader = new Journal(port);
      const recovered = await reader.load();
      expect(recovered.note).assertEqual('已恢复备份');
      expect(recovered.snapshot).assertDeepEquals(previous);
      // 修复应重写损坏的槽位，不能覆盖唯一能用的备份。
      await reader.save(latest);
      expect(await port.read('head')).assertEqual(currentSlot);
      const verified = await new Journal(port).load();
      expect(verified.snapshot).assertDeepEquals(latest);
    });

    it('J02_read_error_is_not_first_launch', 0, async () => {
      const port = new MemoryPort();
      const journal = new Journal(port);
      const first = await journal.load();
      expect(first.snapshot).assertDeepEquals(factory());
      port.failRead = true;
      let message = '';
      try {
        await journal.load();
      } catch (error) {
        message = (error as Error).message;
      }
      expect(message).assertEqual('模拟读取异常');
      expect(port.flushCount).assertEqual(0);
    });

    it('J03_failed_write_does_not_poison_queue', 0, async () => {
      const port = new MemoryPort();
      const journal = new Journal(port);
      port.failNextWrite = true;
      const bad = journal.save(factory());
      const retry = journal.save(night());
      let message = '';
      try {
        await bad;
      } catch (error) {
        message = (error as Error).message;
      }
      expect(message).assertEqual('模拟写入异常');
      await retry;
      expect(port.flushCount).assertEqual(1);
      const restored = await new Journal(port).load();
      expect(restored.snapshot).assertDeepEquals(night());
    });

    it('J04_queued_saves_capture_values_at_enqueue_time', 0, async () => {
      const port = new MemoryPort();
      const journal = new Journal(port);
      const state = factory();
      // 连续拖动滑块，最后一笔未保存的修改不能渗入已排队的写入。
      state.env.temperature = 21;
      const first = journal.save(state);
      state.env.temperature = 26;
      const second = journal.save(state);
      state.env.temperature = 36;
      const last = journal.save(state);
      state.env.temperature = 45;
      await first;
      await second;
      await last;
      const restored = await new Journal(port).load();
      expect(port.flushCount).assertEqual(3);
      expect(restored.snapshot.env.temperature).assertEqual(36);
    });

    it('J05_ten_rounds_restore_from_multiple_parts', 0, async () => {
      const port = new MemoryPort();
      let state = night();
      for (let i = 0; i < 10; i++) {
        state.env.lux = i * 100;
        state = evaluate(state, START + i);
      }
      await new Journal(port).save(state);
      const slot = await port.read('head');
      const count = Number(await port.read(slot + '_count'));
      expect(count).assertLarger(1);
      for (let i = 0; i < count; i++) {
        const text = await port.read(slot + '_' + i);
        expect(text.length).assertLarger(0);
        expect(text.length).assertLessOrEqual(1800);
      }
      const restored = await new Journal(port).load();
      expect(restored.snapshot.history.length).assertEqual(10);
      expect(restored.snapshot).assertDeepEquals(state);
    });

    it('J06_both_slots_damaged_refuse_to_overwrite', 0, async () => {
      const port = new MemoryPort();
      const journal = new Journal(port);
      await journal.save(factory());
      await journal.save(night());
      await port.write('A_0', '');
      await port.write('B_0', '');
      let message = '';
      try {
        await new Journal(port).load();
      } catch (error) {
        message = (error as Error).message;
      }
      expect(message).assertEqual('存档不完整');
      expect(port.flushCount).assertEqual(2);
    });
  });
}
