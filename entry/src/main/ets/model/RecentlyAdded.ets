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

import { Song } from './LibraryEntities';

/** 默认最近添加窗口：14 天（毫秒） */
export const RECENT_WINDOW_MS: number = 14 * 24 * 60 * 60 * 1000;

/**
 * 最近添加动态列表（对应安卓版 RecentlyAdded）：
 * 按加入时间降序缓存，二分求「加入时间 >= minAddDate」的边界子列表；
 * 修改 minAddDate 时重新二分，不重排序。
 */
export class RecentlyAdded {
  private rawList: Song[];
  private filteredList: Song[];
  private minAddDateMs: number;

  constructor(songs: Song[], minAddDateMs: number) {
    this.minAddDateMs = minAddDateMs;
    this.rawList = songs.slice().sort((a: Song, b: Song): number => {
      const da: number = a.dateAdded !== null ? a.dateAdded : -1;
      const db: number = b.dateAdded !== null ? b.dateAdded : -1;
      return db - da;
    });
    this.filteredList = this.refilter();
  }

  get songList(): Song[] {
    return this.filteredList;
  }

  get minAddDate(): number {
    return this.minAddDateMs;
  }

  set minAddDate(value: number) {
    if (this.minAddDateMs !== value) {
      this.minAddDateMs = value;
      this.filteredList = this.refilter();
    }
  }

  /** 降序数组上二分：首个 dateAdded < minAddDate 的下标即边界 */
  private refilter(): Song[] {
    if (this.rawList.length === 0) {
      return [];
    }
    let lo: number = 0;
    let hi: number = this.rawList.length;
    while (lo < hi) {
      const mid: number = (lo + hi) >>> 1;
      const song: Song = this.rawList[mid];
      const date: number = song.dateAdded !== null ? song.dateAdded : -1;
      if (date >= this.minAddDateMs) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo > 0 ? this.rawList.slice(0, lo) : [];
  }
}
