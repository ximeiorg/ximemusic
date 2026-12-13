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

/**
 * 快速滚动（P3-06，对标 ScrollingView2 的拖动条）：
 * 拖动比例 → 列表索引；比例夹取到 [0,1]，索引夹取到 [0,count-1]。
 */
export function fastScrollIndex(ratio: number, count: number): number {
  if (count <= 0) {
    return 0;
  }
  const clamped: number = Math.min(1, Math.max(0, ratio));
  return Math.round(clamped * (count - 1));
}
