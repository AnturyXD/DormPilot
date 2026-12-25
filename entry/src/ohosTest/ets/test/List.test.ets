import engineTest from './Engine.test';
import codecTest from './Codec.test';
import journalTest from './Journal.test';

export default function testsuite(): void {
  engineTest();
  codecTest();
  journalTest();
}
