import { describe, expect, it } from '@ohos/hypium';
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { openJournal } from '../../../main/ets/data/Journal';
import { evaluate } from '../../../main/ets/domain/Engine';
import { night, START } from '../common/Fixtures';

// 仅使用测试专属文件。先落盘 20，再改为 51，分别观察实例缓存与移除缓存后重新读取的结果。
async function probe(context: common.UIAbilityContext, mode: string, expected: number): Promise<void> {
  const name = 'dp_test_' + mode;
  const store = await preferences.getPreferences(context, { name: name });
  try {
    await store.put('lux', 20);
    await store.flush();
    await store.put('lux', 51);
    if (mode === 'async') {
      await store.flush();
    } else if (mode === 'sync') {
      // 仅实验对照，不在正式页面主线程执行同步写盘。
      store.flushSync();
    }
    const cached = await preferences.getPreferences(context, { name: name });
    const value = await cached.get('lux', -1);
    await preferences.removePreferencesFromCache(context, name);
    const reopened = await preferences.getPreferences(context, { name: name });
    const cold = await reopened.get('lux', -1);
    console.info('[DPStore] mode=' + mode + ' cached=' + value + ' reopened=' + cold +
      ' MAX_VALUE_LENGTH=' + preferences.MAX_VALUE_LENGTH);
    expect(value).assertEqual(51);
    expect(cold).assertEqual(expected);
  } finally {
    await preferences.deletePreferences(context, name);
  }
}

export default function deviceStoreTest(context: common.UIAbilityContext): void {
  describe('DormPilotDeviceStore', () => {
    it('D01_put_without_flush_only_changes_the_cached_read', 0, async () => {
      await probe(context, 'none', 20);
    });
    it('D02_flush_survives_cache_eviction', 0, async () => {
      await probe(context, 'async', 51);
    });
    it('D03_flushSync_survives_cache_eviction', 0, async () => {
      await probe(context, 'sync', 51);
    });
    it('D04_journal_reopens_ten_real_rounds_after_cache_eviction', 0, async () => {
      const name = 'dp_test_journal';
      const writer = await openJournal(context, name);
      try {
        let state = night();
        for (let i = 0; i < 10; i++) {
          state.env.lux = 45 + i;
          state = evaluate(state, START + i);
          await writer.save(state);
        }
        await preferences.removePreferencesFromCache(context, name);
        const reader = await openJournal(context, name);
        const result = await reader.load();
        console.info('[DPStore] journal rounds=' + result.snapshot.history.length +
          ' lux=' + result.snapshot.env.lux + ' note=' + result.note);
        expect(result.note).assertEqual('已恢复');
        expect(result.snapshot.history.length).assertEqual(10);
        expect(result.snapshot).assertDeepEquals(state);
      } finally {
        await preferences.deletePreferences(context, name);
      }
    });
  });
}
