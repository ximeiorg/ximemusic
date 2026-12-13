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

import { describe, it, expect } from '@ohos/hypium';
import { inferTrackAndDisc, stripExtension } from '../main/ets/data/TrackInfer';

export default function trackInferTest() {
  describe('TrackInfer', () => {
    it('tagTrackKept', 0, () => {
      const r = inferTrackAndDisc(5, null, 'Song', '12.Song.mp3');
      expect(r.track).assertEqual(5);
      expect(r.disc).assertNull();
    
    it('stripExtension_removes_suffix', 0, () => {
      expect(stripExtension('01 杭州.mp3')).assertEqual('01 杭州');
      expect(stripExtension('cover.final.wav')).assertEqual('cover.final');
      expect(stripExtension('.hidden')).assertEqual('.hidden');
      expect(stripExtension('nofile')).assertEqual('nofile');
    });
  });

    it('fileNameInference', 0, () => {
      // 标签缺失 + 文件名「3.」前缀 + title 不以 3 开头 → 采用
      const r1 = inferTrackAndDisc(null, null, 'Song', '3.Song.mp3');
      expect(r1.track).assertEqual(3);
      // title 以数字开头 → 不采用
      const r2 = inferTrackAndDisc(null, null, '3 Lives', '3.Song.mp3');
      expect(r2.track).assertNull();
      // 数字后非点 → 不采用
      const r3 = inferTrackAndDisc(null, null, 'Song', '03 - Song.mp3');
      expect(r3.track).assertNull();
      // title 缺失 → 采用
      const r4 = inferTrackAndDisc(null, null, null, '12.Song.mp3');
      expect(r4.track).assertEqual(12);
    });

    it('discEncoding1000Plus', 0, () => {
      // 1003 且无碟目 → 拆 disc=1 track=3
      const r1 = inferTrackAndDisc(1003, null, 'Song', 'x.mp3');
      expect(r1.disc).assertEqual(1);
      expect(r1.track).assertEqual(3);
      // 碟目已等于 track/1000 → 仍归一化（结果不变）
      const r2 = inferTrackAndDisc(1003, 1, 'Song', 'x.mp3');
      expect(r2.disc).assertEqual(1);
      expect(r2.track).assertEqual(3);
      // 碟目冲突 → 不拆
      const r3 = inferTrackAndDisc(1003, 2, 'Song', 'x.mp3');
      expect(r3.track).assertEqual(1003);
      expect(r3.disc).assertEqual(2);
      // 碟目 0 视为缺失 → 拆
      const r4 = inferTrackAndDisc(2005, 0, 'Song', 'x.mp3');
      expect(r4.disc).assertEqual(2);
      expect(r4.track).assertEqual(5);
      // 小于 1000 不拆
      const r5 = inferTrackAndDisc(999, null, 'Song', 'x.mp3');
      expect(r5.track).assertEqual(999);
      expect(r5.disc).assertNull();
    });
  });
}