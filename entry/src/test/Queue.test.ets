import { describe, expect, it } from '@ohos/hypium';
import { Queue } from '../main/ets/playback/Queue';
import { Song } from '../main/ets/model/LibraryEntities';

function song(path: string): Song {
  const s: Song = new Song();
  s.path = path;
  s.title = path;
  return s;
}

export default function queueTest() {
  describe('Queue', () => {
    it('set_next_previous_jump', 0, () => {
      const q: Queue = new Queue();
      q.setQueue([song('a'), song('b'), song('c')], 0);
      expect(q.size).assertEqual(3);
      expect(q.current !== null ? q.current.path : '').assertEqual('a');
      q.setQueue([song('a'), song('b'), song('c')], 0);
      const n1: Song | null = q.next();
      expect(n1 !== null ? n1.path : '').assertEqual('b');
      const p1: Song | null = q.previous();
      expect(p1 !== null ? p1.path : '').assertEqual('a');
      expect(q.previous() === null).assertTrue();
      const j: Song | null = q.jumpTo(2);
      expect(j !== null ? j.path : '').assertEqual('c');
      expect(q.next() === null).assertTrue();
      expect(q.jumpTo(9) === null).assertTrue();
    });

    it('remove_adjusts_current', 0, () => {
      const q: Queue = new Queue();
      q.setQueue([song('a'), song('b'), song('c')], 2);
      // 删当前之前：当前元素位置前移
      q.removeAt(0);
      expect(q.index).assertEqual(1);
      expect(q.current !== null ? q.current.path : '').assertEqual('c');
      // 删当前：收敛到新位置
      q.removeAt(1);
      expect(q.index).assertEqual(0);
      expect(q.current !== null ? q.current.path : '').assertEqual('b');
      // 删空
      q.removeAt(0);
      expect(q.isEmpty).assertTrue();
      expect(q.current === null).assertTrue();
    });

    it('move_maps_current', 0, () => {
      const q: Queue = new Queue();
      q.setQueue([song('a'), song('b'), song('c')], 1);
      // 当前被移动：跟随
      q.move(1, 2);
      expect(q.index).assertEqual(2);
      expect(q.current !== null ? q.current.path : '').assertEqual('b');
      // 当前在前、移动目标跨过当前：回退
      q.setQueue([song('a'), song('b'), song('c')], 2);
      q.move(0, 2);
      expect(q.index).assertEqual(1);
      expect(q.current !== null ? q.current.path : '').assertEqual('c');
      // 当前在后、目标跨过当前：前进
      q.setQueue([song('a'), song('b'), song('c')], 0);
      q.move(2, 0);
      expect(q.index).assertEqual(1);
      expect(q.current !== null ? q.current.path : '').assertEqual('a');
      // 非法移动忽略
      q.move(5, 0);
      expect(q.index).assertEqual(1);
    });

    it('add_sets_first_current_and_clear', 0, () => {
      const q: Queue = new Queue();
      expect(q.current === null).assertTrue();
      q.add(song('a'));
      expect(q.current !== null ? q.current.path : '').assertEqual('a');
      q.addAll([song('b'), song('c')]);
      expect(q.size).assertEqual(3);
      q.clear();
      expect(q.isEmpty).assertTrue();
      expect(q.index).assertEqual(-1);
    });
  });
}
