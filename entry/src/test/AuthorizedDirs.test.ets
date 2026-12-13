import { describe, expect, it } from '@ohos/hypium';
import { AuthorizedDirs } from '../main/ets/data/AuthorizedDirs';

export default function authorizedDirsTest() {
  describe('AuthorizedDirs.mergeUris', () => {
    it('dedup_append', 0, () => {
      const merged: string[] | null = AuthorizedDirs.mergeUris(['a', 'b'], ['b', 'c']);
      expect(merged !== null).assertTrue();
      expect(merged !== null ? merged.length : 0).assertEqual(3);
      expect(merged !== null ? merged[2] : '').assertEqual('c');
    });

    it('over_cap_returns_null', 0, () => {
      const existing: string[] = [];
      for (let i: number = 0; i < AuthorizedDirs.MAX_DIRS; i++) {
        existing.push(`uri${i}`);
      }
      expect(AuthorizedDirs.mergeUris(existing, ['new'])).assertEqual(null);
      // 重复的不计数
      expect(AuthorizedDirs.mergeUris(existing, [`uri${existing.length - 1}`]) !== null)
        .assertTrue();
    });

    it('empty_picked_keeps_existing', 0, () => {
      const merged: string[] | null = AuthorizedDirs.mergeUris(['a'], []);
      expect(merged !== null ? merged.length : 0).assertEqual(1);
    });
  });
}
