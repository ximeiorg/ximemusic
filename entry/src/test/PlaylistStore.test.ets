import { describe, expect, it } from '@ohos/hypium';
import { reorder } from '../main/ets/data/PlaylistStore';

export default function playlistStoreTest() {
  describe('PlaylistStore', () => {
    it('reorder_moves_element', 0, () => {
      const res: number[] = reorder([1, 2, 3, 4], 0, 2);
      expect(res.join(',')).assertEqual('2,3,1,4');
    });

    it('reorder_backwards', 0, () => {
      const res: string[] = reorder(['a', 'b', 'c'], 2, 0);
      expect(res.join(',')).assertEqual('c,a,b');
    });

    it('reorder_same_index_no_change', 0, () => {
      const res: number[] = reorder([1, 2, 3], 1, 1);
      expect(res.join(',')).assertEqual('1,2,3');
    });

    it('reorder_out_of_range_returns_copy', 0, () => {
      const src: number[] = [1, 2];
      const res: number[] = reorder(src, 5, 0);
      expect(res.join(',')).assertEqual('1,2');
      expect(res === src).assertFalse();
    });
  });
}