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

/** 种子随机源（mulberry32）：同种子可复现随机序 */
class SeededRandom {
  private state: number;

  constructor(seed: number) {
    this.state = seed >>> 0;
  }

  nextInt(bound: number): number {
    this.state = (this.state + 0x6D2B79F5) >>> 0;
    let t: number = this.state;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    const ratio: number = ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    return Math.floor(ratio * bound);
  }

  nextSeed(): number {
    return this.nextInt(2147483646);
  }
}

/** 索引越界哨兵 */
export const INDEX_UNSET: number = -1;

/** 持久化载体：种子 + 可选 shuffled 序列 */
export class ShufflePersist {
  seed: number = 0;
  indices: number[] | null = null;
}

/**
 * 循环随机序（对应安卓版 CircularShuffleOrder）：
 * 以 firstIndex 为首曲做全排列随机；克隆式增删移保持纯函数风格；
 * Persistent 序列化 seed+data 供杀进程恢复。
 */
export class CircularShuffleOrder {
  private shuffled: number[];
  private indexInShuffled: number[];
  private seed: number;

  private constructor(shuffled: number[], seed: number) {
    this.shuffled = shuffled;
    this.seed = seed;
    this.indexInShuffled = new Array<number>(shuffled.length);
    for (let i: number = 0; i < shuffled.length; i++) {
      this.indexInShuffled[shuffled[i]] = i;
    }
  }

  /** 以 firstIndex 为首曲、length 长度、seed 可复现地生成随机序 */
  static fromSeed(firstIndex: number, length: number, seed: number): CircularShuffleOrder {
    const random: SeededRandom = new SeededRandom(seed);
    const shuffled: number[] = CircularShuffleOrder
      .withFirstIndex(CircularShuffleOrder.shuffleList(0, length, random), firstIndex);
    return new CircularShuffleOrder(shuffled, seed);
  }

  /** 从已有 shuffled 序列恢复（data 非空路径） */
  static fromIndices(shuffled: number[], seed: number): CircularShuffleOrder {
    return new CircularShuffleOrder(shuffled.slice(), seed);
  }

  get length(): number {
    return this.shuffled.length;
  }

  get firstIndex(): number {
    return this.shuffled.length > 0 ? this.shuffled[0] : INDEX_UNSET;
  }

  get lastIndex(): number {
    return this.shuffled.length > 0 ? this.shuffled[this.shuffled.length - 1] : INDEX_UNSET;
  }

  getNextIndex(index: number): number {
    const pos: number = this.indexInShuffled[index] + 1;
    return pos < this.shuffled.length ? this.shuffled[pos] : INDEX_UNSET;
  }

  getPreviousIndex(index: number): number {
    const pos: number = this.indexInShuffled[index] - 1;
    return pos >= 0 ? this.shuffled[pos] : INDEX_UNSET;
  }

  /** 插入 insertionCount 项（自身随机排列后插在 insertionIndex 之后） */
  cloneAndInsert(insertionIndex: number, insertionCount: number): CircularShuffleOrder {
    if (insertionCount <= 0) {
      return new CircularShuffleOrder(this.shuffled.slice(), this.seed);
    }
    const childSeed: number = this.seed + 1;
    const childRandom: SeededRandom = new SeededRandom(this.seed ^ 0x9E3779B9);
    const insertionPoint: number = insertionIndex > 0
      ? this.indexInShuffled[insertionIndex - 1] + 1 : 0;
    const insertionValues: number[] =
      CircularShuffleOrder.shuffleList(insertionIndex, insertionCount, childRandom);
    const merged: number[] = new Array<number>(this.shuffled.length + insertionCount);
    let inInsert: number = 0;
    let inOld: number = 0;
    for (let i: number = 0; i < merged.length; i++) {
      if (inInsert < insertionCount && inOld === insertionPoint) {
        merged[i] = insertionValues[inInsert++];
      } else {
        merged[i] = this.shuffled[inOld++];
        if (merged[i] >= insertionIndex) {
          merged[i] += insertionCount;
        }
      }
    }
    return new CircularShuffleOrder(merged, childSeed);
  }

  /** 删除 [from, toExclusive) 区间 */
  cloneAndRemove(from: number, toExclusive: number): CircularShuffleOrder {
    const removeCount: number = toExclusive - from;
    if (removeCount <= 0) {
      return new CircularShuffleOrder(this.shuffled.slice(), this.seed);
    }
    if (removeCount >= this.shuffled.length) {
      return new CircularShuffleOrder([], this.seed + 1);
    }
    const remaining: number[] = [];
    for (let i: number = 0; i < this.shuffled.length; i++) {
      const value: number = this.shuffled[i];
      if (value >= from && value < toExclusive) {
        // 区间内剔除
      } else {
        remaining.push(value >= from ? value - removeCount : value);
      }
    }
    return new CircularShuffleOrder(remaining, this.seed + 1);
  }

  /** 移动 [from, toExclusive) 到 newIndexFrom（删后插语义） */
  cloneAndMove(from: number, toExclusive: number, newIndexFrom: number): CircularShuffleOrder {
    return this.cloneAndRemove(from, toExclusive)
      .cloneAndInsert(newIndexFrom, toExclusive - from);
  }

  cloneAndClear(): CircularShuffleOrder {
    return new CircularShuffleOrder([], this.seed + 1);
  }

  /** 序列化：seed;data 或 seed 单独 */
  serialize(): string {
    return this.shuffled.length > 0 ? `${this.seed};${this.shuffled.join(',')}` : `${this.seed}`;
  }

  getShuffled(): number[] {
    return this.shuffled.slice();
  }

  /** 反序列化：坏数据回退随机种子空序 */
  static deserialize(data: string | null): ShufflePersist {
    const fallback: ShufflePersist = new ShufflePersist();
    fallback.seed = Date.now() % 2147483647;
    fallback.indices = null;
    if (data === null || data.length < 1) {
      return fallback;
    }
    const split: string[] = data.split(';');
    const seed: number = Number(split[0]);
    if (isNaN(seed)) {
      return fallback;
    }
    if (split.length < 2 || split[1].length === 0) {
      const seedOnly: ShufflePersist = new ShufflePersist();
      seedOnly.seed = seed;
      seedOnly.indices = null;
      return seedOnly;
    }
    const indices: number[] = [];
    for (const part of split[1].split(',')) {
      const value: number = Number(part);
      if (isNaN(value)) {
        return fallback;
      }
      indices.push(value);
    }
    const restored: ShufflePersist = new ShufflePersist();
    restored.seed = seed;
    restored.indices = indices;
    return restored;
  }

  private static shuffleList(offset: number, length: number,
    random: SeededRandom): number[] {
    // 零填充对齐 IntArray 语义：未赋值槽位为 0
    const shuffled: number[] = new Array<number>(length).fill(0);
    for (let i: number = 0; i < length; i++) {
      const swap: number = random.nextInt(i + 1);
      shuffled[i] = shuffled[swap];
      shuffled[swap] = offset + i;
    }
    return shuffled;
  }

  private static withFirstIndex(shuffled: number[], firstIndex: number): number[] {
    if (shuffled.length === 0 && firstIndex === 0) {
      return shuffled;
    }
    const fi: number = shuffled.indexOf(firstIndex);
    if (fi < 0) {
      return shuffled;
    }
    return shuffled.slice(fi).concat(shuffled.slice(0, fi));
  }
}
