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
 * AppStorage 全局状态 key 集中定义。
 * 组件用 @StorageLink(StateKeys.XXX) 绑定实现跨页面状态同步；
 * 一次性通知用 EventBus，持久状态用 AppStorage，二者职责不混。
 */
export class StateKeys {
  /** 跨页跳转待办（P3-15：专辑/艺术家详情） */
  static readonly PENDING_OPEN_ALBUM: string = 'pending_open_album';
  static readonly PENDING_OPEN_ARTIST: string = 'pending_open_artist';
  static readonly PENDING_SONG_DETAIL: string = 'pending_song_detail';
  /** 路由框架跨页面同步演示计数（P3 移除） */
  static readonly SYNC_DEMO: string = 'syncDemoCounter';
  /** 扫描进行中（首页进度条与设置页扫描弹窗共用） */
  static readonly SCAN_RUNNING: string = 'scan_running';
  /** 扫描阶段（ScanStep 枚举值） */
  static readonly SCAN_STEP: string = 'scan_step';
  /** 扫描进度百分比（0-100） */
  static readonly SCAN_PERCENT: string = 'scan_percent';
  /** 扫描正在处理的文件路径 */
  static readonly SCAN_FILE: string = 'scan_file';
  /** 本轮扫描是否被用户取消 */
  static readonly SCAN_CANCELLED: string = 'scan_cancelled';
}
