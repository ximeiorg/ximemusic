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
 * 路由名常量表：与 resources/base/profile/router_map.json 的 name 一一对应。
 * 页面跳转统一引用此处常量，避免散落字符串。
 */
export class Routes {
  /** 路由框架验证页（P3 真实页面落地后移除） */
  static readonly SEARCH: string = 'SearchPage';
  /** 设置页（P7 起步骨架） */
  static readonly SETTINGS: string = 'SettingsPage';
  /** 播放列表页（曲库二级入口） */
  static readonly PLAYLISTS: string = 'PlaylistPage';
  /** 分类页（首页宫格进入：专辑/艺术家/流派/文件夹） */
  static readonly CATEGORY: string = 'CategoryPage';
  /** 歌曲集合页（最常播放 / 最近新增 / 聆听记录） */
  static readonly COLLECTION: string = 'CollectionPage';
  /** 关于页（设置 · 关于行进入） */
  static readonly ABOUT: string = 'AboutPage';
}
