import { describe, expect, it } from '@ohos/hypium';
import { CircularShuffleOrder, INDEX_UNSET, ShufflePersist } from '../main/ets/playback/ShuffleOrder';

export default function shuffleOrderTest() {
  describe('CircularShuffleOrder', () => {
    it('reproducible_and_permutation', 0, () => {
      const a: CircularShuffleOrder = CircularShuffleOrder.fromSeed(2, 10, 42);
      const b: CircularShuffleOrder = CircularShuffleOrder.fromSeed(2, 10, 42);
      expect(a.getShuffled().join(',')).assertEqual(b.getShuffled().join(','));
      // 从首曲顺链走一遍：覆盖全部且不重复
      const seen: boolean[] = new Array<boolean>(10).fill(false);
      let cur: number = a.firstIndex;
      let count: number = 0;
      while (cur !== INDEX_UNSET && count < 10) {
        expect(seen[cur]).assertFalse();
        seen[cur] = true;
        count++;
        cur = a.getNextIndex(cur);
      }
      expect(count).assertEqual(10);
    });

    it('first_index_rotation_and_bounds', 0, () => {
      const order: CircularShuffleOrder = CircularShuffleOrder.fromSeed(3, 8, 7);
      expect(order.firstIndex).assertEqual(3);
      expect(order.getPreviousIndex(order.firstIndex)).assertEqual(INDEX_UNSET);
      expect(order.getNextIndex(order.lastIndex)).assertEqual(INDEX_UNSET);
    });

    it('insert_keeps_old_relative_order', 0, () => {
      const base: CircularShuffleOrder = CircularShuffleOrder.fromSeed(0, 4, 11);
      const oldShuffled: number[] = base.getShuffled();
      const inserted: CircularShuffleOrder = base.cloneAndInsert(1, 2);
      expect(inserted.length).assertEqual(6);
      // 旧项相对顺序保持（≥insertionIndex 的旧项已 +2 移位，需反移位比较）
      const merged: number[] = inserted.getShuffled();
      const filtered: number[] = merged
        .filter((v: number): boolean => v < 1 || v >= 3)
        .map((v: number): number => (v >= 3 ? v - 2 : v));
      expect(filtered.join(',')).assertEqual(oldShuffled.join(','));
      // 新项（4,5）插在旧序位置 1 之后
      const posOld1: number = merged.indexOf(oldShuffled[0]);
      expect(posOld1 >= 0).assertTrue();
      const pos4: number = merged.indexOf(4);
      const pos5: number = merged.indexOf(5);
      expect(pos4 >= posOld1).assertTrue();
      expect(pos5 >= posOld1).assertTrue();
    });

    it('remove_and_move', 0, () => {
      const base: CircularShuffleOrder = CircularShuffleOrder.fromSeed(0, 5, 5);
      const removed: CircularShuffleOrder = base.cloneAndRemove(0, 2);
      expect(removed.length).assertEqual(3);
      const oldShuffled: number[] = base.getShuffled();
      const kept: number[] = oldShuffled.filter((v: number): boolean => v >= 2)
        .map((v: number): number => v - 2);
      expect(removed.getShuffled().join(',')).assertEqual(kept.join(','));
      // 移动：单项从 0 移到 3
      const moved: CircularShuffleOrder = base.cloneAndMove(0, 1, 3);
      const movedList: number[] = moved.getShuffled();
      expect(moved.length).assertEqual(5);
      const pos0: number = movedList.indexOf(0);
      expect(pos0 >= 2).assertTrue();
    });

    it('serialize_roundtrip_and_bad_data', 0, () => {
      const order: CircularShuffleOrder = CircularShuffleOrder.fromSeed(1, 6, 99);
      const restored: ShufflePersist =
        CircularShuffleOrder.deserialize(order.serialize());
      expect(restored.indices !== null).assertTrue();
      expect(restored.indices !== null ? restored.indices.join(',') : '')
        .assertEqual(order.getShuffled().join(','));
      const bad = CircularShuffleOrder.deserialize('not-a-seed;x,y');
      expect(bad.indices === null).assertTrue();
      const empty = CircularShuffleOrder.deserialize(null);
      expect(empty.indices === null).assertTrue();
    });
  });
}
