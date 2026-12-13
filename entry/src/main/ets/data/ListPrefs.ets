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

import { SortType } from '../model/Sorter';
import { PreferencesManager } from './PreferencesManager';

/** 布局类型（对应安卓版 LayoutType） */
export enum LayoutType {
  None,
  List,
  CompactList,
  Grid,
  CompactGrid
}

/** 排序类型名 ↔ 枚举（存储用名字字符串，跨版本兼容；枚举值连续故用数组映射） */
const SORT_NAMES: string[] = [
  'ByTitleDescending', 'ByTitleAscending',
  'ByArtistDescending', 'ByArtistAscending',
  'ByArtistYearDescending', 'ByArtistYearAscending',
  'ByAlbumTitleDescending', 'ByAlbumTitleAscending',
  'ByAlbumArtistDescending', 'ByAlbumArtistAscending',
  'ByAlbumArtistYearDescending', 'ByAlbumArtistYearAscending',
  'ByAlbumYearDescending', 'ByAlbumYearAscending',
  'BySizeDescending', 'BySizeAscending',
  'ByAlbumSizeDescending', 'ByAlbumSizeAscending',
  'NaturalOrder', 'ByAddDateDescending', 'ByAddDateAscending',
  'ByReleaseDateDescending', 'ByReleaseDateAscending',
  'ByModifiedDateDescending', 'ByModifiedDateAscending',
  'ByFilePathDescending', 'ByFilePathAscending',
  'ByDiscAndTrack', 'None'
];

/** 排序类型的中文展示名（与 SORT_NAMES 一一对应，仅用于界面展示，不参与存储） */
const SORT_LABELS: string[] = [
  '标题 ↓', '标题 ↑',
  '艺术家 ↓', '艺术家 ↑',
  '艺术家年份 ↓', '艺术家年份 ↑',
  '专辑 ↓', '专辑 ↑',
  '专辑艺术家 ↓', '专辑艺术家 ↑',
  '专辑艺术家年份 ↓', '专辑艺术家年份 ↑',
  '专辑年份 ↓', '专辑年份 ↑',
  '文件大小 ↓', '文件大小 ↑',
  '专辑大小 ↓', '专辑大小 ↑',
  '默认顺序',
  '添加时间（新→旧）', '添加时间（旧→新）',
  '发行年份（新→旧）', '发行年份（旧→新）',
  '修改时间（新→旧）', '修改时间（旧→新）',
  '文件路径 ↓', '文件路径 ↑',
  '碟号与音轨', '无'
];

const LAYOUT_NAMES: string[] = ['None', 'List', 'CompactList', 'Grid', 'CompactGrid'];

export function sortTypeNameOf(type: SortType): string {
  return SORT_NAMES[type];
}

/** 界面展示用的中文排序名 */
export function sortTypeLabelOf(type: SortType): string {
  const label: string = SORT_LABELS[type];
  return label === undefined ? '默认顺序' : label;
}

export function sortTypeFromName(name: string): SortType | null {
  const idx: number = SORT_NAMES.indexOf(name);
  return idx >= 0 ? idx as SortType : null;
}

export function layoutNameOf(type: LayoutType): string {
  return LAYOUT_NAMES[type];
}

export function layoutTypeFromName(name: string): LayoutType | null {
  const idx: number = LAYOUT_NAMES.indexOf(name);
  return idx >= 0 ? idx as LayoutType : null;
}

/**
 * 排序偏好回退规则（对应移植计划 P1-24 的回退规则）：
 * 非法名或不受支持 → initial；None → initial。
 */
export function resolveSortType(stored: string, supported: SortType[],
  initial: SortType): SortType {
  const parsed: SortType | null = sortTypeFromName(stored);
  if (parsed === null || parsed === SortType.None) {
    return initial;
  }
  return supported.includes(parsed) ? parsed : initial;
}

export function resolveLayoutType(stored: string, defaultLayout: LayoutType): LayoutType {
  const parsed: LayoutType | null = layoutTypeFromName(stored);
  if (parsed === null || parsed === LayoutType.None) {
    return defaultLayout;
  }
  return parsed;
}

/** 列表键：S{列表名}/L{列表名} */
export function sortKeyOf(list: string): string {
  return `S${list}`;
}

export function layoutKeyOf(list: string): string {
  return `L${list}`;
}

export function getSortType(list: string, supported: SortType[], initial: SortType): SortType {
  return resolveSortType(PreferencesManager.getRaw(sortKeyOf(list), SORT_NAMES[SortType.None]),
    supported, initial);
}

export function setSortType(list: string, type: SortType): void {
  PreferencesManager.setRaw(sortKeyOf(list), sortTypeNameOf(type));
}

export function getLayoutType(list: string, defaultLayout: LayoutType): LayoutType {
  return resolveLayoutType(PreferencesManager.getRaw(layoutKeyOf(list), LAYOUT_NAMES[LayoutType.List]),
    defaultLayout);
}

export function setLayoutType(list: string, type: LayoutType): void {
  PreferencesManager.setRaw(layoutKeyOf(list), layoutNameOf(type));
}
