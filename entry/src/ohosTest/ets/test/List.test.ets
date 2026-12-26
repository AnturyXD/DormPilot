import { common } from '@kit.AbilityKit';
import engineTest from './Engine.test';
import codecTest from './Codec.test';
import journalTest from './Journal.test';
import deviceStoreTest from './DeviceStore.test';

export default function testsuite(context: common.UIAbilityContext): void {
  engineTest();
  codecTest();
  journalTest();
  deviceStoreTest(context);
}
