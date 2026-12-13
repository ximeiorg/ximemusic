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
import { coverScoreOf, pickBestCover } from '../main/ets/data/CoverPick';

export default function coverPickTest() {
  describe('CoverPick', () => {
    it('score_table', 0, () => {
      expect(coverScoreOf('albumart.jpg')).assertEqual(28); // 1+3+24
      expect(coverScoreOf('cover.png')).assertEqual(23); // 1+2+20
      expect(coverScoreOf('albumartfront.png')).assertEqual(19); // 1+2+16
      expect(coverScoreOf('coverfront.jpg')).assertEqual(16); // 1+3+12
      expect(coverScoreOf('my albumart.jpg')).assertEqual(12); // 1+3+8
      expect(coverScoreOf('my cover.jpg')).assertEqual(8); // 1+3+4
      expect(coverScoreOf('front.jpg')).assertEqual(4);
      expect(coverScoreOf('front.png')).assertEqual(3);
      expect(coverScoreOf('photo.jpeg')).assertEqual(2);
      expect(coverScoreOf('x.bmp')).assertEqual(1);
    });

    it('disallowedExt_null', 0, () => {
      expect(coverScoreOf('song.mp3')).assertNull();
      expect(coverScoreOf('cover.gif')).assertNull();
      expect(coverScoreOf('noext')).assertNull();
      expect(coverScoreOf('.jpg')).assertNull(); // 点开头无主名
    });

    it('pick_thresholdAndTie', 0, () => {
      // 仅 jpeg（2 分）→ 不合格
      expect(pickBestCover(['photo.jpeg'])).assertNull();
      // 仅 bmp（1 分）→ 不合格
      expect(pickBestCover(['x.bmp'])).assertNull();
      // jpg 任一名（4 分）→ 合格
      expect(pickBestCover(['front.jpg'])).assertEqual('front.jpg');
      // 同分取先出现者
      expect(pickBestCover(['a.jpg', 'b.jpg'])).assertEqual('a.jpg');
      // 高分优先
      expect(pickBestCover(['front.jpg', 'albumart.jpg'])).assertEqual('albumart.jpg');
      // 非图片被忽略
      expect(pickBestCover(['song.mp3', 'cover.png'])).assertEqual('cover.png');
      expect(pickBestCover([])).assertNull();
    });
  });
}
