import engineTest from './Engine.test';
import codecTest from './Codec.test';

export default function testsuite(): void {
  engineTest();
  codecTest();
}
