import { describe, expect, it } from '@ohos/hypium';
import { fastScrollIndex } from '../main/ets/ui/FastScroll';

export default function fastScrollTest() {
  describe('FastScroll', () => {
    it('boundaries', 0, () => {
      expect(fastScrollIndex(0, 100)).assertEqual(0);
      expect(fastScrollIndex(1, 100)).assertEqual(99);
      expect(fastScrollIndex(-1, 100)).assertEqual(0);
      expect(fastScrollIndex(2, 100)).assertEqual(99);
    });

    it('rounds_to_nearest', 0, () => {
      expect(fastScrollIndex(0.5, 101)).assertEqual(50);
      expect(fastScrollIndex(0.25, 100)).assertEqual(25);
    });

    it('empty_list', 0, () => {
      expect(fastScrollIndex(0.5, 0)).assertEqual(0);
    });
  });
}
