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

import { compareNatural } from './NaturalSort';

/** 排序类型（对应安卓版 Sorter.Type，28 种 + None） */
export enum SortType {
  ByTitleDescending,
  ByTitleAscending,
  ByArtistDescending,
  ByArtistAscending,
  ByArtistYearDescending,
  ByArtistYearAscending,
  ByAlbumTitleDescending,
  ByAlbumTitleAscending,
  ByAlbumArtistDescending,
  ByAlbumArtistAscending,
  ByAlbumArtistYearDescending,
  ByAlbumArtistYearAscending,
  ByAlbumYearDescending,
  ByAlbumYearAscending,
  BySizeDescending,
  BySizeAscending,
  ByAlbumSizeDescending,
  ByAlbumSizeAscending,
  NaturalOrder,
  ByAddDateDescending,
  ByAddDateAscending,
  ByReleaseDateDescending,
  ByReleaseDateAscending,
  ByModifiedDateDescending,
  ByModifiedDateAscending,
  ByFilePathDescending,
  ByFilePathAscending,
  ByDiscAndTrack,
  None
}

/** 反序类型映射 */
export function inverseSortType(type: SortType): SortType | null {
  switch (type) {
    case SortType.ByTitleDescending:
      return SortType.ByTitleAscending;
    case SortType.ByTitleAscending:
      return SortType.ByTitleDescending;
    case SortType.ByArtistDescending:
      return SortType.ByArtistAscending;
    case SortType.ByArtistAscending:
      return SortType.ByArtistDescending;
    case SortType.ByArtistYearDescending:
      return SortType.ByArtistYearAscending;
    case SortType.ByArtistYearAscending:
      return SortType.ByArtistYearDescending;
    case SortType.ByAlbumTitleDescending:
      return SortType.ByAlbumTitleAscending;
    case SortType.ByAlbumTitleAscending:
      return SortType.ByAlbumTitleDescending;
    case SortType.ByAlbumArtistDescending:
      return SortType.ByAlbumArtistAscending;
    case SortType.ByAlbumArtistAscending:
      return SortType.ByAlbumArtistDescending;
    case SortType.ByAlbumArtistYearDescending:
      return SortType.ByAlbumArtistYearAscending;
    case SortType.ByAlbumArtistYearAscending:
      return SortType.ByAlbumArtistYearDescending;
    case SortType.ByAlbumYearDescending:
      return SortType.ByAlbumYearAscending;
    case SortType.ByAlbumYearAscending:
      return SortType.ByAlbumYearDescending;
    case SortType.BySizeDescending:
      return SortType.BySizeAscending;
    case SortType.BySizeAscending:
      return SortType.BySizeDescending;
    case SortType.ByAlbumSizeDescending:
      return SortType.ByAlbumSizeAscending;
    case SortType.ByAlbumSizeAscending:
      return SortType.ByAlbumSizeDescending;
    case SortType.ByAddDateDescending:
      return SortType.ByAddDateAscending;
    case SortType.ByAddDateAscending:
      return SortType.ByAddDateDescending;
    case SortType.ByReleaseDateDescending:
      return SortType.ByReleaseDateAscending;
    case SortType.ByReleaseDateAscending:
      return SortType.ByReleaseDateDescending;
    case SortType.ByModifiedDateDescending:
      return SortType.ByModifiedDateAscending;
    case SortType.ByModifiedDateAscending:
      return SortType.ByModifiedDateDescending;
    case SortType.ByFilePathDescending:
      return SortType.ByFilePathAscending;
    case SortType.ByFilePathAscending:
      return SortType.ByFilePathDescending;
    default:
      return null;
  }
}

/** 列表项字段来源（歌曲/专辑/艺术家等各自实现） */
export interface SortSource<T> {
  getTitle(item: T): string | null;

  getArtist(item: T): string | null;

  getAlbumTitle(item: T): string | null;

  getAlbumArtist(item: T): string | null;

  getAlbumYear(item: T): number | null;

  getSize(item: T): number;

  getAlbumSize(item: T): number;

  getAddDate(item: T): number;

  getReleaseDate(item: T): number;

  getModifiedDate(item: T): number;

  getFilePath(item: T): string;

  getDiscAndTrack(item: T): number;

  getNaturalOrder(item: T): number;
}

type Cmp<T> = (a: T, b: T) => number;

/**
 * 排序器（对应安卓版 Sorter + SupportComparator 语义）：
 * 主键比较为 0 时级联回退比较器；Descending 变体取反主键。
 * 文本主键走自然排序比较（对应 AlphaNumericComparator 的角色）。
 */
export class Sorter {
  static compare<T>(a: T, b: T, type: SortType, source: SortSource<T>): number {
    const titleGetter = (t: T): string | null => source.getTitle(t);
    const artistGetter = (t: T): string | null => source.getArtist(t);
    const albumTitleGetter = (t: T): string | null => source.getAlbumTitle(t);
    const albumArtistGetter = (t: T): string | null => source.getAlbumArtist(t);
    const yearGetter = (t: T): number => (source.getAlbumYear(t) !== null
      ? source.getAlbumYear(t) as number : Number.MIN_SAFE_INTEGER);
    const sizeGetter = (t: T): number => source.getSize(t);
    const albumSizeGetter = (t: T): number => source.getAlbumSize(t);
    const addDateGetter = (t: T): number => source.getAddDate(t);
    const releaseGetter = (t: T): number => source.getReleaseDate(t);
    const modifiedGetter = (t: T): number => source.getModifiedDate(t);
    const pathGetter = (t: T): string => source.getFilePath(t);
    const discTrackGetter = (t: T): number => source.getDiscAndTrack(t);
    const naturalGetter = (t: T): number => source.getNaturalOrder(t);
    const titleDesc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByTitleDescending, source);
    const titleAsc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByTitleAscending, source);
    const albumTitleAsc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByAlbumTitleAscending, source);
    const albumTitleDesc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByAlbumTitleDescending, source);
    const discTrackAsc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByDiscAndTrack, source);
    const releaseAsc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByReleaseDateAscending, source);
    const releaseDesc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByReleaseDateDescending, source);
    const albumYearAsc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByAlbumYearAscending, source);
    const albumYearDesc: Cmp<T> = (x: T, y: T): number =>
      Sorter.compare(x, y, SortType.ByAlbumYearDescending, source);

    switch (type) {
      case SortType.ByTitleDescending:
        return Sorter.alphanumeric(a, b, true, titleGetter, null);
      case SortType.ByTitleAscending:
        return Sorter.alphanumeric(a, b, false, titleGetter, null);
      case SortType.ByArtistDescending:
        return Sorter.alphanumeric(a, b, true, artistGetter, titleDesc);
      case SortType.ByArtistAscending:
        return Sorter.alphanumeric(a, b, false, artistGetter, titleAsc);
      case SortType.ByArtistYearDescending:
        return Sorter.alphanumeric(a, b, true, artistGetter, releaseAsc);
      case SortType.ByArtistYearAscending:
        return Sorter.alphanumeric(a, b, false, artistGetter, releaseDesc);
      case SortType.ByAlbumTitleDescending:
        return Sorter.alphanumeric(a, b, true, albumTitleGetter, discTrackAsc);
      case SortType.ByAlbumTitleAscending:
        return Sorter.alphanumeric(a, b, false, albumTitleGetter, discTrackAsc);
      case SortType.ByAlbumArtistDescending:
        return Sorter.alphanumeric(a, b, true, albumArtistGetter, albumTitleDesc);
      case SortType.ByAlbumArtistAscending:
        return Sorter.alphanumeric(a, b, false, albumArtistGetter, albumTitleAsc);
      case SortType.ByAlbumArtistYearDescending:
        return Sorter.alphanumeric(a, b, true, albumArtistGetter, albumYearDesc);
      case SortType.ByAlbumArtistYearAscending:
        return Sorter.alphanumeric(a, b, false, albumArtistGetter, albumYearAsc);
      case SortType.ByAlbumYearDescending:
        return Sorter.numeric(a, b, true, yearGetter, albumTitleAsc);
      case SortType.ByAlbumYearAscending:
        return Sorter.numeric(a, b, false, yearGetter, albumTitleDesc);
      case SortType.BySizeDescending:
        return Sorter.numeric(a, b, true, sizeGetter, null);
      case SortType.BySizeAscending:
        return Sorter.numeric(a, b, false, sizeGetter, null);
      case SortType.ByAlbumSizeDescending:
        return Sorter.numeric(a, b, true, albumSizeGetter, null);
      case SortType.ByAlbumSizeAscending:
        return Sorter.numeric(a, b, false, albumSizeGetter, null);
      case SortType.ByAddDateDescending:
        return Sorter.numeric(a, b, true, addDateGetter, null);
      case SortType.ByAddDateAscending:
        return Sorter.numeric(a, b, false, addDateGetter, null);
      case SortType.ByReleaseDateDescending:
        return Sorter.numeric(a, b, true, releaseGetter, discTrackAsc);
      case SortType.ByReleaseDateAscending:
        return Sorter.numeric(a, b, false, releaseGetter, discTrackAsc);
      case SortType.ByModifiedDateDescending:
        return Sorter.numeric(a, b, true, modifiedGetter, null);
      case SortType.ByModifiedDateAscending:
        return Sorter.numeric(a, b, false, modifiedGetter, null);
      case SortType.ByFilePathDescending:
        return Sorter.alphanumeric(a, b, true, pathGetter, null);
      case SortType.ByFilePathAscending:
        return Sorter.alphanumeric(a, b, false, pathGetter, null);
      case SortType.ByDiscAndTrack:
        return Sorter.numeric(a, b, false, discTrackGetter, null);
      case SortType.NaturalOrder:
        return Sorter.numeric(a, b, false, naturalGetter, null);
      default:
        return 0;
    }
  }

  /** 排序：返回新数组；None 保持原序 */
  static sort<T>(items: T[], type: SortType, source: SortSource<T>): T[] {
    if (type === SortType.None) {
      return items.slice();
    }
    const copy: T[] = items.slice();
    copy.sort((a: T, b: T): number => Sorter.compare(a, b, type, source));
    return copy;
  }

  private static alphanumeric<T>(a: T, b: T, invert: boolean,
    getter: (item: T) => string | null, fallback: Cmp<T> | null): number {
    const base: number = compareNatural(getter(a), getter(b));
    const scaled: number = invert ? -base : base;
    if (scaled !== 0) {
      return scaled;
    }
    return fallback !== null ? fallback(a, b) : 0;
  }

  private static numeric<T>(a: T, b: T, invert: boolean,
    getter: (item: T) => number, fallback: Cmp<T> | null): number {
    const va: number = getter(a);
    const vb: number = getter(b);
    const base: number = va === vb ? 0 : (va < vb ? -1 : 1);
    const scaled: number = invert ? -base : base;
    if (scaled !== 0) {
      return scaled;
    }
    return fallback !== null ? fallback(a, b) : 0;
  }
}
