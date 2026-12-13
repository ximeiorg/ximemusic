/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2023/2025 The Gramophone authors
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

import { describe, it, expect, beforeEach } from '@ohos/hypium';
import { CachedMeta, ScanCache } from '../main/ets/data/ScanCache';

export default function scanCacheTest() {
  describe('ScanCache', () => {
    beforeEach(() => {
      ScanCache.clear();
    });

    it('hitAndMiss', 0, () => {
      const meta: CachedMeta = new CachedMeta();
      meta.title = 'T';
      meta.durationMs = 1000;
      ScanCache.put('/m/a.mp3', 111, 222, meta);
      // 指纹一致命中
      const hit = ScanCache.lookup('/m/a.mp3', 111, 222);
      expect(hit !== null).assertTrue();
      expect(hit !== null ? hit.meta.title : '').assertEqual('T');
      // mtime 变化未命中
      expect(ScanCache.lookup('/m/a.mp3', 112, 222)).assertNull();
      // size 变化未命中
      expect(ScanCache.lookup('/m/a.mp3', 111, 223)).assertNull();
      // 未缓存路径未命中
      expect(ScanCache.lookup('/m/b.mp3', 111, 222)).assertNull();
    });

    it('countAndClear', 0, () => {
      const meta: CachedMeta = new CachedMeta();
      ScanCache.put('/m/a.mp3', 1, 1, meta);
      ScanCache.put('/m/b.mp3', 2, 2, meta);
      expect(ScanCache.count()).assertEqual(2);
      ScanCache.clear();
      expect(ScanCache.count()).assertEqual(0);
      expect(ScanCache.lookup('/m/a.mp3', 1, 1)).assertNull();
    });
  });
}
