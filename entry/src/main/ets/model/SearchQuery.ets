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

import { Song } from './LibraryEntities';

/** 标题/专辑/艺术家任一包含关键字即命中（大小写不敏感，P3-14） */
export function matchQuery(song: Song, query: string): boolean {
  const q: string = query.trim().toLowerCase();
  if (q.length === 0) {
    return false;
  }
  const title: string = song.title ?? '';
  const album: string = song.album ?? '';
  const artist: string = song.artist ?? '';
  return title.toLowerCase().includes(q) ||
    album.toLowerCase().includes(q) ||
    artist.toLowerCase().includes(q);
}
