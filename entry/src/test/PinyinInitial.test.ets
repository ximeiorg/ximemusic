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
import { initialOf } from '../main/ets/model/PinyinInitial';

export default function pinyinInitialTest() {
  describe('PinyinInitial', () => {
    it('latinDigitsAndSymbol', 0, () => {
      expect(initialOf('Able')).assertEqual('A');
      expect(initialOf('zelda')).assertEqual('Z');
      expect(initialOf('1999')).assertEqual('#');
      expect(initialOf('《夜曲》')).assertEqual('#');
      expect(initialOf('')).assertEqual('#');
      expect(initialOf('   Hello')).assertEqual('H');
    });

    it('commonHanzi', 0, () => {
      expect(initialOf('阿坝')).assertEqual('A');
      expect(initialOf('张靓颖')).assertEqual('Z');
      expect(initialOf('李荣浩')).assertEqual('L');
      expect(initialOf('王力宏')).assertEqual('W');
      expect(initialOf('周杰伦')).assertEqual('Z');
      expect(initialOf('陈奕迅')).assertEqual('C');
      expect(initialOf('夜曲')).assertEqual('Y');
      expect(initialOf('稻香')).assertEqual('D');
      expect(initialOf('青花瓷')).assertEqual('Q');
    });

    it('hanziTableSpotCheck', 0, () => {
      // 表区间每 997 码位抽一个，均应返回单字母
      for (let cp: number = 0x4E00; cp <= 0x9FA5; cp += 997) {
        const letter: string = initialOf(String.fromCodePoint(cp));
        expect(letter.length).assertEqual(1);
      }
    });
  });
}