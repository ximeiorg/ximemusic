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

/** 播放条/播控 UI 的只读快照（事件载荷） */
export class PlaybackSnapshot {
  title: string = '';
  artist: string = '';
  playing: boolean = false;
  index: number = -1;
  /** P3-17 当前曲目路径（列表高亮用） */
  path: string = '';
  /** P3-22 当前曲目封面路径 */
  coverPath: string = '';
  size: number = 0;
}
