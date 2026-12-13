/*
 * Copyright (C) 2024 Akane Foundation
 *
 * This file is part of Xime Music (ported from Gramophone 1.1.2, GPL-3.0).
 *
 * Xime Music is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Xime Music is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { LyricLine, Word } from './LyricModels';

/**
 * 双向文本边界（P4-01 附属）。
 * 简化版字符方向判定：常见 RTL 区块（希伯来/阿拉伯及其呈现形式）记为 r，
 * 其余记为 l；用于逐字词的方向标记与混排切分。
 */
export class BidiBarrier {
  index: number;
  rtl: boolean;

  constructor(index: number, rtl: boolean) {
    this.index = index;
    this.rtl = rtl;
  }
}

function isRtlChar(cp: number): boolean {
  // 希伯来、阿拉伯、THAANA、罗兴亚、呈现形式区块
  return (cp >= 0x0590 && cp <= 0x05FF) || (cp >= 0x0600 && cp <= 0x06FF)
    || (cp >= 0x0700 && cp <= 0x074F) || (cp >= 0x0750 && cp <= 0x077F)
    || (cp >= 0x08A0 && cp <= 0x08FF) || (cp >= 0xFB50 && cp <= 0xFDFF)
    || (cp >= 0xFE70 && cp <= 0xFEFF);
}

/** 是否参与方向判定的字符（l 或 r） */
function isDirectional(cp: number): boolean {
  if (isRtlChar(cp)) {
    return true;
  }
  // 中性/强 LTR 字符都视为 l：这里只区分 r 与非 r，与上游 ltr/rtl 集合语义等价简化
  return true;
}

/** 找出文本中方向切换边界（码点下标） */
export function findBidirectionalBarriers(text: string): BidiBarrier[] {
  const barriers: BidiBarrier[] = [];
  if (text.length === 0) {
    return barriers;
  }
  const cps: number[] = [];
  for (let i = 0; i < text.length; i++) {
    cps.push(text.charCodeAt(i));
  }
  // 简化：按 UTF-16 码元遍历（RTL 区块均在 BMP 内）
  let previousDirection = isRtlChar(cps[0]);
  barriers.push(new BidiBarrier(-1, previousDirection));
  for (let i = 0; i < cps.length; i++) {
    const isRtl = isRtlChar(cps[i]);
    if (previousDirection !== isRtl) {
      barriers.push(new BidiBarrier(i, isRtl));
    }
    previousDirection = isRtl;
  }
  return barriers;
}

/**
 * 按双向边界切分逐字词：边界落在某词中间时，把该词按字符比例时间估算拆成两词，
 * 分别标记方向。与上游 splitBidirectionalWords 行为一致。
 */
export function splitBidirectionalWords(lines: LyricLine[]): void {
  lines.forEach((line: LyricLine) => {
    const words: Word[] | null = line.words;
    if (words === null || words.length === 0) {
      return;
    }
    const barriers = findBidirectionalBarriers(line.text);
    let lastWasRtl = false;
    barriers.forEach((barrier: BidiBarrier) => {
      let evilWordIndex = -1;
      if (barrier.index !== -1) {
        // 边界落在某词字符范围中间（不含词首）才需要拆词
        evilWordIndex = words.findIndex((w: Word) =>
          w.charLast >= barrier.index && w.charFirst !== barrier.index
          && w.charFirst <= barrier.index);
      }
      if (evilWordIndex === -1) {
        let wordIndex = 0;
        if (barrier.index !== -1) {
          wordIndex = words.findIndex((w: Word) => w.charFirst === barrier.index);
          if (wordIndex === -1) {
            wordIndex = 0;
          }
        }
        for (let i = wordIndex; i < words.length; i++) {
          words[i].isRtl = barrier.rtl;
        }
        lastWasRtl = barrier.rtl;
        return;
      }
      const evilWord = words[evilWordIndex];
      // 按字符/时间比例估算边界时刻
      let ratioSum = 0;
      words.forEach((w: Word) => ratioSum += w.charCount() === 0 ? 0 : w.timeCount() / w.charCount());
      const average = words.length === 0 ? 100 : ratioSum / words.length;
      const ratio = Number.isNaN(average) ? 100 : average;
      const barrierTime = Math.min(
        evilWord.begin + Math.floor(ratio * (barrier.index - evilWord.charFirst)),
        (evilWord.endInclusive ?? evilWord.begin) - 1);
      const firstPart = new Word(evilWord.begin, barrierTime, evilWord.charFirst,
        barrier.index - 1, lastWasRtl);
      const secondPart = new Word(barrierTime, evilWord.endInclusive, barrier.index,
        evilWord.charLast, barrier.rtl);
      words[evilWordIndex] = firstPart;
      words.splice(evilWordIndex + 1, 0, secondPart);
      lastWasRtl = barrier.rtl;
    });
  });
}