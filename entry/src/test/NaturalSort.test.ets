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
import { compareNatural } from '../main/ets/model/NaturalSort';

export default function naturalSortTest() {
  describe('naturalSort', () => {
    it('numericSegmentsCompareByValue', 0, () => {
      const input: string[] = ['file-03.doc', 'file-2.doc', 'file-01.doc'];
      const sorted: string[] = input.sort((x: string, y: string): number => compareNatural(x, y));
      expect(sorted[0]).assertEqual('file-01.doc');
      expect(sorted[1]).assertEqual('file-2.doc');
      expect(sorted[2]).assertEqual('file-03.doc');
    });

    it('trackNumbersOrderByValue', 0, () => {
      expect(compareNatural('track 2', 'track 10')).assertEqual(-1);
      expect(compareNatural('track 10', 'track 2')).assertEqual(1);
      expect(compareNatural('disc 1 - 09', 'disc 1 - 10')).assertEqual(-1);
    });

    it('emptyAndNullSortLast', 0, () => {
      expect(compareNatural('a', null)).assertEqual(-1);
      expect(compareNatural(null, 'a')).assertEqual(1);
      expect(compareNatural(undefined, 'a')).assertEqual(1);
      expect(compareNatural(null, null)).assertEqual(0);
      expect(compareNatural('', '   ')).assertEqual(0);
      expect(compareNatural('', 'a')).assertEqual(1);
    });

    it('leadingZeroDigitsAreNumericallyEqual', 0, () => {
      // 数值相等（01 == 1），按规则以长度差定序
      expect(compareNatural('file-01', 'file-1')).assertEqual(1);
      expect(compareNatural('file-1', 'file-01')).assertEqual(-1);
      expect(compareNatural('007', '7')).assertEqual(1);
    });

    it('caseInsensitiveByCollatorAccent', 0, () => {
      // sensitivity=accent：区分重音不区分大小写
      expect(compareNatural('AB', 'ab')).assertEqual(0);
      expect(compareNatural('abc', 'abd')).assertEqual(-1);
    });

    it('prefixShorterFirstWhenAllSegmentsEqual', 0, () => {
      expect(compareNatural('song', 'song 2')).assertEqual(-1);
      expect(compareNatural('song 2', 'song')).assertEqual(1);
    });
  });
}
