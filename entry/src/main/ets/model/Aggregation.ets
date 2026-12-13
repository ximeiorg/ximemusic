/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2023/2025 The Gramophone authors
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

import { Album, Artist, Genre, Song, YearGroup, albumIdOf, nameIdOf } from './LibraryEntities';

/**
 * 媒体库聚合（直译自 libphonograph reader/Reader.kt 与 utils/MiscUtils.kt）。
 * 纯算法，不依赖平台 API。
 * 实体 ID 用名称/组合键而非数据库自增 ID（见 LibraryEntities）。
 */

function maxOfNullable(values: (number | null)[]): number | null {
  let best: number | null = null;
  for (const v of values) {
    if (v !== null && (best === null || v > best)) {
      best = v;
    }
  }
  return best;
}

function minOfNullable(values: (number | null)[]): number | null {
  let best: number | null = null;
  for (const v of values) {
    if (v !== null && (best === null || v < best)) {
      best = v;
    }
  }
  return best;
}

/**
 * 推断专辑艺术家（MiscUtils.findBestAlbumArtist）。
 * 规则：albumArtist 标签种类 > 2，或 = 2 且不含 null → 放弃；
 * 有标签时：有标签数量 ≥ 无标签数量 → 采用，否则放弃；
 * 全 null 时：按艺术家标签取众数，占比 < 60% → 放弃。
 * 返回名称；安卓另返回 artistId，本模型 ID 即名称故省略。
 */
export function findBestAlbumArtist(songs: Song[]): string | null {
  const albumArtistCounts: Map<string | null, number> = new Map();
  for (const s of songs) {
    const key: string | null = s.albumArtist ?? null;
    albumArtistCounts.set(key, (albumArtistCounts.get(key) ?? 0) + 1);
  }
  if (albumArtistCounts.size > 2
    || (albumArtistCounts.size === 2 && !albumArtistCounts.has(null))) {
    return null;
  }
  let tagged: string | null = null;
  for (const key of albumArtistCounts.keys()) {
    if (key !== null) {
      tagged = key;
      break;
    }
  }
  if (tagged !== null) {
    const countWithNull: number = albumArtistCounts.get(null) ?? 0;
    const countTagged: number = albumArtistCounts.get(tagged) ?? 0;
    if (countTagged < countWithNull) {
      return null;
    }
    return tagged;
  }
  // 全 null：按艺术家标签猜众数
  const artistCounts: Map<string | null, number> = new Map();
  for (const s of songs) {
    const key: string | null = s.artist ?? null;
    artistCounts.set(key, (artistCounts.get(key) ?? 0) + 1);
  }
  let bestKey: string | null = null;
  let bestCount: number = -1;
  for (const entry of artistCounts) {
    if (entry[1] > bestCount) {
      bestCount = entry[1];
      bestKey = entry[0];
    }
  }
  if (bestKey === null) {
    return null;
  }
  if (bestCount / songs.length < 0.6) {
    return null;
  }
  return bestKey;
}

/** 专辑聚合：艺术家推断 + year=max / addDate=min / modifiedDate=max + 碟曲目排序 */
export function aggregateAlbums(songs: Song[]): Album[] {
  const map: Map<string, Album> = new Map();
  for (const s of songs) {
    const id: string = albumIdOf(s.album, s.albumArtist);
    let album: Album | undefined = map.get(id);
    if (!album) {
      album = new Album();
      album.id = id;
      album.title = s.album ?? '';
      map.set(id, album);
    }
    album.songs.push(s);
  }
  const result: Album[] = [];
  for (const album of map.values()) {
    album.albumArtist = findBestAlbumArtist(album.songs);
    album.year = maxOfNullable(album.songs.map((s: Song): number | null => s.year));
    album.addDate = minOfNullable(album.songs.map((s: Song): number | null => s.dateAdded));
    album.modifiedDate = maxOfNullable(album.songs.map((s: Song): number | null => s.dateModified));
    // 封面 = 首曲封面（封面提取在 P1-10 回填 coverPath）
    album.songs.sort((a: Song, b: Song): number => {
      const ka: number = (a.discNumber ?? 0) * 1000 + (a.trackNumber ?? 0);
      const kb: number = (b.discNumber ?? 0) * 1000 + (b.trackNumber ?? 0);
      return ka - kb;
    });
    result.push(album);
  }
  return result;
}

/**
 * 艺术家聚合：按艺术家标签分组（不拆分同名不同 ID）；
 * 专辑按推断的专辑艺术家回填 albums 与 songs（按对象引用去重）。
 */
export function aggregateArtists(songs: Song[], albums: Album[]): Artist[] {
  const map: Map<string, Artist> = new Map();
  const getOrPut = (name: string): Artist => {
    let artist: Artist | undefined = map.get(name);
    if (!artist) {
      artist = new Artist();
      artist.id = nameIdOf(name);
      artist.name = name;
      map.set(name, artist);
    }
    return artist;
  };
  for (const s of songs) {
    if (s.artist === null || s.artist === '') {
      continue;
    }
    getOrPut(s.artist).songs.push(s);
  }
  for (const album of albums) {
    const name: string | null = album.albumArtist;
    if (name === null || name === '') {
      continue;
    }
    const artist: Artist = getOrPut(name);
    if (artist.albums.indexOf(album) < 0) {
      artist.albums.push(album);
    }
    for (const s of album.songs) {
      if (artist.songs.indexOf(s) < 0) {
        artist.songs.push(s);
      }
    }
  }
  const result: Artist[] = [];
  for (const artist of map.values()) {
    result.push(artist);
  }
  return result;
}

/** 流派聚合：按名称分组（忽略 ID），null 流派不参与 */
export function aggregateGenres(songs: Song[]): Genre[] {
  const map: Map<string, Genre> = new Map();
  for (const s of songs) {
    if (s.genre === null || s.genre === '') {
      continue;
    }
    let genre: Genre | undefined = map.get(s.genre);
    if (!genre) {
      genre = new Genre();
      genre.id = nameIdOf(s.genre);
      genre.name = s.genre;
      map.set(s.genre, genre);
    }
    genre.songs.push(s);
  }
  const result: Genre[] = [];
  for (const genre of map.values()) {
    result.push(genre);
  }
  return result;
}

/** 日期聚合：按年份分组（0 已在解析期置 null），null 年份单独成组 */
export function aggregateYears(songs: Song[]): YearGroup[] {
  const map: Map<string, YearGroup> = new Map();
  for (const s of songs) {
    const key: string = s.year === null ? 'null' : `${s.year}`;
    let group: YearGroup | undefined = map.get(key);
    if (!group) {
      group = new YearGroup();
      group.year = s.year;
      group.name = s.year === null ? '' : `${s.year}`;
      map.set(key, group);
    }
    group.songs.push(s);
  }
  const result: YearGroup[] = [];
  for (const group of map.values()) {
    result.push(group);
  }
  return result;
}
