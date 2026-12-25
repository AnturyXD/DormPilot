import { abilityDelegatorRegistry, TestRunner } from '@kit.TestKit';
import { Want } from '@kit.AbilityKit';

export default class OpenHarmonyTestRunner implements TestRunner {
  onPrepare(): void {
    // 每个测试都使用独立的内存快照，无需清理用户存档。
  }

  async onRun(): Promise<void> {
    const args = abilityDelegatorRegistry.getArguments();
    const delegator = abilityDelegatorRegistry.getAbilityDelegator();
    const target: Want = {
      bundleName: args.bundleName,
      moduleName: args.parameters['-m'],
      abilityName: 'TestAbility'
    };
    try {
      await delegator.startAbility(target);
    } catch (error) {
      await delegator.finishTest('启动 TestAbility 失败：' + (error as Error).message, -1);
    }
  }
}
