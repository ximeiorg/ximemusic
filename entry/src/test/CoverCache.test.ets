/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { describe, it, expect } from '@ohos/hypium';
import { fnvHash, thumbSizeFor, LruMap } from '../main/ets/data/CoverCache';

export default function coverCacheTest(): void {
  describe('CoverCache', () => {
    it('fnvHash_deterministic_and_distinct', 0, () => {
      expect(fnvHash('a.jpg')).assertEqual(fnvHash('a.jpg'));
      expect(fnvHash('a.jpg') === fnvHash('b.jpg')).assertFalse();
    });

    it('thumbSizeFor_tiers', 0, () => {
      expect(thumbSizeFor(40)).assertEqual(96);
      expect(thumbSizeFor(50)).assertEqual(96);
      expect(thumbSizeFor(100)).assertEqual(256);
      expect(thumbSizeFor(300)).assertEqual(512);
      expect(thumbSizeFor(600)).assertEqual(0);
    });

    it('lruMap_evicts_least_recently_used', 0, () => {
      const lru: LruMap<string, number> = new LruMap<string, number>(2);
      lru.put('a', 1);
      lru.put('b', 2);
      lru.get('a'); // a 变为最近使用
      lru.put('c', 3); // 淘汰 b
      expect(lru.get('b') === undefined).assertTrue();
      expect(lru.get('a')).assertEqual(1);
      expect(lru.get('c')).assertEqual(3);
      expect(lru.size()).assertEqual(2);
    });

    it('lruMap_put_overwrite_keeps_single_entry', 0, () => {
      const lru: LruMap<string, number> = new LruMap<string, number>(3);
      lru.put('a', 1);
      lru.put('a', 2);
      expect(lru.size()).assertEqual(1);
      expect(lru.get('a')).assertEqual(2);
    });
  });
}