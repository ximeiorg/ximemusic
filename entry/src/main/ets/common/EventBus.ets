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

/** 事件回调；payload 由事件约定类型，接收方自行断言 */
export type EventBusCallback = (payload: Object | undefined) => void;

/**
 * 进程内轻量事件总线（替代安卓跨进程 Binder/广播的场景）。
 * 仅用于同进程模块解耦通知；跨页面持久状态走 AppStorage。
 */
export class EventBus {
  private static listeners: Map<string, Set<EventBusCallback>> = new Map();

  static on(event: string, callback: EventBusCallback): void {
    let set: Set<EventBusCallback> | undefined = EventBus.listeners.get(event);
    if (set === undefined) {
      set = new Set<EventBusCallback>();
      EventBus.listeners.set(event, set);
    }
    set.add(callback);
  }

  static off(event: string, callback: EventBusCallback): void {
    const set: Set<EventBusCallback> | undefined = EventBus.listeners.get(event);
    if (set !== undefined) {
      set.delete(callback);
      if (set.size === 0) {
        EventBus.listeners.delete(event);
      }
    }
  }

  static emit(event: string, payload?: Object): void {
    const set: Set<EventBusCallback> | undefined = EventBus.listeners.get(event);
    if (set === undefined) {
      return;
    }
    // 复制一份再遍历，避免回调内 on/off 修改集合
    const snapshot: EventBusCallback[] = Array.from(set);
    for (const callback of snapshot) {
      callback(payload);
    }
  }

  /** 仅供单测：清空全部订阅 */
  static clear(): void {
    EventBus.listeners.clear();
  }
}

/** 事件名常量表 */
export class Events {
  /** 主题模式变更（theme_mode 偏好变化） */
  static readonly THEME_MODE_CHANGED: string = 'theme_mode_changed';
  /** 媒体库变更（扫描完成/库数据更新） */
  static readonly LIBRARY_CHANGED: string = 'library_changed';
  /** 跨标签跳转：专辑详情 / 艺术家详情（P3-15 更多菜单） */
  static readonly OPEN_ALBUM: string = 'open_album';
  static readonly OPEN_ARTIST: string = 'open_artist';
  /** 删除文件后触发重扫（P3-15） */
  static readonly FILE_DELETED: string = 'file_deleted';
  /** P3-22 封面点击进歌曲详情（payload 为 path） */
  static readonly OPEN_SONG_DETAIL: string = 'open_song_detail';
  /** 播放状态变更（播放/暂停/曲目切换） */
  static readonly PLAYBACK_STATE_CHANGED: string = 'playback_state_changed';
  /** 收藏变更（加入/移出收藏） */
  static readonly FAVORITE_CHANGED: string = 'favorite_changed';
  /** 歌词变更（切歌后歌词加载完成） */
  static readonly LYRICS_CHANGED: string = 'lyrics_changed';
  /** 播放页封面样式变更（payload 为是否旋转唱片，布尔） */
  static readonly COVER_STYLE_CHANGED: string = 'cover_style_changed';
  /** 主页标题栏菜单 → 音乐页动作（选择音乐目录） */
  static readonly MAIN_OPEN_DIR_SHEET: string = 'main_open_dir_sheet';
  /** 主页标题栏菜单 → 音乐页动作（随机播放全部） */
  static readonly MAIN_SHUFFLE_PLAY: string = 'main_shuffle_play';
  /** 主页标题栏菜单 → 音乐页动作（快速刷新） */
  static readonly MAIN_SCAN_QUICK: string = 'main_scan_quick';
  /** 主页标题栏菜单 → 音乐页动作（深度扫描） */
  static readonly MAIN_SCAN_DEEP: string = 'main_scan_deep';
  /** 主页标题栏菜单 → 音乐页动作（清理沙箱音乐副本） */
  static readonly MAIN_CLEAN_SANDBOX: string = 'main_clean_sandbox';
}
