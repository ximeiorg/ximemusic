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
 * LazyForEach 数据源（P3-04，LazyForEach 数据源）：
 * 全量替换与单点刷新分离，避免大列表全量重建。
 */
export class SongDataSource implements IDataSource {
  private songs: Song[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.songs.length;
  }

  getData(index: number): Song {
    return this.songs[index];
  }

  setData(songs: Song[]): void {
    this.songs = songs;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }

  /** 单点刷新（如正在播放标记） */
  replaceAt(index: number, song: Song): void {
    if (index < 0 || index >= this.songs.length) {
      return;
    }
    this.songs[index] = song;
    for (const listener of this.listeners) {
      listener.onDataChanged(index);
    }
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const at: number = this.listeners.indexOf(listener);
    if (at >= 0) {
      this.listeners.splice(at, 1);
    }
  }
}
