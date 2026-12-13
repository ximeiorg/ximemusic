/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2016 Farbod Safaei；2024 Akane Foundation
 * （移植自 Gramophone AlphaNumericComparator，GPL-3.0-or-later）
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

/**
 * 自然排序（字母数字混合）比较器。
 * 规则（与安卓版一致）：
 * - 两侧 trim 后比较；空/null 排最后
 * - 数字段按数值比较（file-2 < file-03，且 file-01 == file-1 数值相等）
 * - 非数字段用 Intl.Collator 按语言习惯比较（sensitivity=accent，
 *   对应 Java Collator 默认 strength SECONDARY：区分重音不区分大小写）
 * - 全部段相等时按字符串长度差定序
 */
const DIGIT_PATTERN: RegExp = /[0-9]/;

let collator: Intl.Collator | null = null;

function getCollator(): Intl.Collator {
  if (collator === null) {
    collator = new Intl.Collator(undefined, { sensitivity: 'accent' });
  }
  return collator;
}

function isDigit(ch: string): boolean {
  return DIGIT_PATTERN.test(ch);
}

/** 数字段比较：去前导零后按长度+字典序，等价于 BigInteger 比较 */
function compareDigitRuns(a: string, b: string): number {
  const aTrim: string = a.replace(/^0+/, '');
  const bTrim: string = b.replace(/^0+/, '');
  if (aTrim.length !== bTrim.length) {
    return aTrim.length < bTrim.length ? -1 : 1;
  }
  if (aTrim === bTrim) {
    return 0;
  }
  return aTrim < bTrim ? -1 : 1;
}

/** 取一个切片：数字取连续数字段，否则取单字符 */
function sliceAt(s: string, index: number): string {
  if (isDigit(s.charAt(index))) {
    let end: number = index;
    while (end < s.length && isDigit(s.charAt(end))) {
      end++;
    }
    return s.substring(index, end);
  }
  return s.charAt(index);
}

/** 自然排序比较器，返回负/零/正；可直接用于 Array.sort */
export function compareNatural(a: string | null | undefined, b: string | null | undefined): number {
  const t1: string = (a ?? '').trim();
  const t2: string = (b ?? '').trim();
  if (t1.length === 0 && t2.length === 0) {
    return 0;
  }
  if (t1.length === 0) {
    return 1;
  }
  if (t2.length === 0) {
    return -1;
  }
  let i: number = 0;
  let j: number = 0;
  while (i < t1.length && j < t2.length) {
    const slice1: string = sliceAt(t1, i);
    const slice2: string = sliceAt(t2, j);
    i += slice1.length;
    j += slice2.length;
    let result: number;
    if (isDigit(slice1.charAt(0)) && isDigit(slice2.charAt(0))) {
      result = compareDigitRuns(slice1, slice2);
    } else {
      result = getCollator().compare(slice1, slice2);
    }
    if (result !== 0) {
      return result;
    }
  }
  return Math.sign(t1.length - t2.length);
}
