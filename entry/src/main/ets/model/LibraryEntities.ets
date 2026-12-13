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

/**
 * 媒体库实体模型（直译自 libphonograph items/*）。
 * 纯数据类，不含平台 API，便于单测与关系库映射。
 * ID 约定：歌曲用路径；专辑用 albumArtist+album 组合键；艺术家/流派用名称。
 */

/** 歌曲。path 为唯一键 */
export class Song {
  path: string = '';
  title: string = '';
  artist: string | null = null;
  album: string | null = null;
  albumArtist: string | null = null;
  genre: string | null = null;
  year: number | null = null;
  trackNumber: number | null = null;
  discNumber: number | null = null;
  durationMs: number | null = null;
  mimeType: string | null = null;
  composer: string | null = null;
  dateAdded: number | null = null;
  dateModified: number | null = null;
  /** 文件大小（字节），排序 BySize* 用 */
  size: number = 0;
  /** 自然序序号（扫描时按路径自然序赋值） */
  naturalOrder: number = 0;
  /** 内嵌封面落盘路径（P3-22，null 表示无封面走默认占位） */
  coverPath: string | null = null;
}

/** 专辑。year/addDate/modifiedDate 由曲目聚合回填（P1-20） */
export class Album {
  id: string = '';
  title: string = '';
  albumArtist: string | null = null;
  year: number | null = null;
  addDate: number | null = null;
  modifiedDate: number | null = null;
  coverPath: string | null = null;
  songs: Song[] = [];
}

/** 艺术家。albums 含其作为专辑艺术家的专辑（P1-21） */
export class Artist {
  id: string = '';
  name: string = '';
  songs: Song[] = [];
  albums: Album[] = [];
}

/** 流派 */
export class Genre {
  id: string = '';
  name: string = '';
  songs: Song[] = [];
}

/** 年份分组（对应 libphonograph 的 Date；Date 与全局类型重名故改名） */
export class YearGroup {
  year: number | null = null;
  name: string = '';
  songs: Song[] = [];
}

/** 文件夹树节点（P1-23）：出现第二张专辑时 albumId 置 null */
export class FolderNode {
  name: string = '';
  path: string = '';
  folders: FolderNode[] = [];
  songs: Song[] = [];
  albumId: string | null = null;
  addDate: number | null = null;
  modifiedDate: number | null = null;
}

/** 播放列表（成员以路径引用，P5 读写 m3u 等格式） */
export class Playlist {
  id: string = '';
  name: string = '';
  songPaths: string[] = [];
}

/** 组合键分隔符（不可见字符，避免与名称内容混淆） */
const KEY_SEP: string = '\u0000';

/** 歌曲 ID = 路径 */
export function songIdOf(path: string): string {
  return path;
}

/** 专辑 ID = albumArtist + album 组合键 */
export function albumIdOf(album: string | null, albumArtist: string | null): string {
  return `${albumArtist ?? ''}${KEY_SEP}${album ?? ''}`;
}

/** 艺术家/流派 ID = 名称 */
export function nameIdOf(name: string | null): string {
  return name ?? '';
}
