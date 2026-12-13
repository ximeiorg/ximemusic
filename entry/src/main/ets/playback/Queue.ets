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

import { Song } from '../model/LibraryEntities';

/**
 * 单队列模型（P2-04，对应安卓版 MultiQueueObject 的单队列部分）：
 * 列表 + 当前索引 + 增/删/移/清空/跳转；
 * 重复/随机/ended 语义分别由 P2-06/07/08 叠加。
 */
export class Queue {
  private items: Song[] = [];
  private currentIndex: number = -1;

  /** 整体设置队列并定位当前曲 */
  setQueue(songs: Song[], startIndex: number): void {
    this.items = songs.slice();
    this.currentIndex = startIndex;
  }

  get size(): number {
    return this.items.length;
  }

  get index(): number {
    return this.currentIndex;
  }

  get isEmpty(): boolean {
    return this.items.length === 0;
  }

  get current(): Song | null {
    if (this.currentIndex < 0 || this.currentIndex >= this.items.length) {
      return null;
    }
    return this.items[this.currentIndex];
  }

  itemAt(index: number): Song | null {
    if (index < 0 || index >= this.items.length) {
      return null;
    }
    return this.items[index];
  }

  /** 原位替换（随机打乱剩余队列用）；越界忽略 */
  replace(index: number, song: Song): void {
    if (index < 0 || index >= this.items.length) {
      return;
    }
    this.items[index] = song;
  }

  /** 追加；首个入队且无当前曲时定位到 0 */
  /** 下一首播放：插到当前曲目之后（对标 play_next） */
  insertAfterCurrent(song: Song): void {
    const index: number = Math.min(this.items.length, this.currentIndex + 1);
    this.items.splice(index, 0, song);
  }

  add(song: Song): void {
    this.items.push(song);
    if (this.currentIndex < 0) {
      this.currentIndex = 0;
    }
  }

  addAll(songs: Song[]): void {
    for (const song of songs) {
      this.items.push(song);
    }
    if (this.currentIndex < 0 && this.items.length > 0) {
      this.currentIndex = 0;
    }
  }

  /** 下一首；越界返回 null（重复/随机逻辑由调用方处理） */
  next(): Song | null {
    if (this.currentIndex < 0 || this.currentIndex + 1 >= this.items.length) {
      return null;
    }
    this.currentIndex += 1;
    return this.items[this.currentIndex];
  }

  /** 上一首；越界返回 null */
  previous(): Song | null {
    if (this.currentIndex <= 0) {
      return null;
    }
    this.currentIndex -= 1;
    return this.items[this.currentIndex];
  }

  /** 跳转；越界忽略返回 null */
  jumpTo(index: number): Song | null {
    if (index < 0 || index >= this.items.length) {
      return null;
    }
    this.currentIndex = index;
    return this.items[index];
  }

  /** 删除；当前曲在删除点之前则回退，删当前曲则收敛到新位置 */
  removeAt(index: number): Song | null {
    if (index < 0 || index >= this.items.length) {
      return null;
    }
    const removed: Song = this.items.splice(index, 1)[0];
    if (this.items.length === 0) {
      this.currentIndex = -1;
    } else if (index < this.currentIndex) {
      this.currentIndex -= 1;
    } else if (index === this.currentIndex && this.currentIndex >= this.items.length) {
      this.currentIndex = this.items.length - 1;
    }
    return removed;
  }

  /** 移动；当前曲随元素位置同步映射 */
  move(from: number, to: number): void {
    if (from === to || from < 0 || from >= this.items.length || to < 0 || to >= this.items.length) {
      return;
    }
    const moved: Song = this.items.splice(from, 1)[0];
    this.items.splice(to, 0, moved);
    if (this.currentIndex === from) {
      this.currentIndex = to;
    } else if (from < this.currentIndex && to >= this.currentIndex) {
      this.currentIndex -= 1;
    } else if (from > this.currentIndex && to <= this.currentIndex) {
      this.currentIndex += 1;
    }
  }

  clear(): void {
    this.items = [];
    this.currentIndex = -1;
  }
}
