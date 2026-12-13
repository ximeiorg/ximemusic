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

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('Preferences');

/** 偏好存储文件名 */
const PREF_NAME: string = 'xime_prefs';

/** 布尔偏好键（与移植计划附录 A 对应） */
export enum PrefBoolKey {
  PURE_DARK = 'pureDark',
  SHOW_FILE_NAMES = 'show_file_names',
  BOLD_TITLE = 'bold_title',
  CENTERED_TITLE = 'centered_title',
  CONTENT_BASED_COLOR = 'content_based_color',
  DEFAULT_PROGRESS_BAR = 'default_progress_bar',
  AUDIO_QUALITY_INFO = 'audio_quality_info',
  COOKIE_COVER = 'cookie_cover',
  LYRIC_BOLD = 'lyric_bold',
  LYRIC_CENTER = 'lyric_center',
  STATUS_BAR_LYRICS = 'status_bar_lyrics',
  TRIM_LYRICS = 'trim_lyrics',
  LYRIC_NO_ANIMATION = 'lyric_no_animation',
  TRANSLATION_AUTO_WORD = 'translation_auto_word',
  LYRIC_UI_V2 = 'lyric_ui_v2',
  AUTOPLAY = 'autoplay',
  STOP_WHEN_DISMISS_TASK = 'stopPlayingWhenDismissTask',
  ALBUM_COVERS = 'album_covers',
  RG_DRC = 'rg_drc',
  COLOR_ACCURACY = 'color_accuracy',
  MQ_PREVIEW = 'mq_preview',
  /** 播放页封面是否以旋转唱片样式显示（关闭则为静态圆角封面） */
  DISC_ROTATION = 'disc_rotation',
  MULTI_QUEUE = 'multi_queue',
  /** 允许耳机/蓝牙等外部设备按键与系统媒体控制接管播放 */
  EXTERNAL_CONTROL = 'external_control'
}

/** 整数偏好键 */
export enum PrefIntKey {
  ALBUM_ROUND_CORNER = 'album_round_corner',
  LYRIC_TEXT_SIZE = 'lyric_text_size',
  MEDIASTORE_FILTER = 'mediastore_filter',
  RG_RG_GAIN = 'rg_rg_gain',
  RG_NO_RG_GAIN = 'rg_no_rg_gain',
  RG_BOOST_GAIN = 'rg_boost_gain'
}

/** 字符串偏好键 */
export enum PrefStrKey {
  THEME_MODE = 'theme_mode',
  TABS = 'tabs',
  RG_MODE = 'rg_mode',
  /** 循环模式序号（P2-06，0 关 / 1 全部 / 2 单曲） */
  REPEAT_MODE = 'repeat_mode',
  /** 上次播放状态 JSON（P2-16） */
  LAST_PLAYED = 'lastPlayed',
  /** 已添加的服务卡片 formId，逗号分隔 */
  FORM_IDS = 'form_ids',
  /** 卡片展示用的最近播放快照（JSON） */
  FORM_STATE = 'form_state'
}

/** 字符串集合偏好键 */
export enum PrefStrSetKey {
  FOLDER_FILTER = 'folderFilter',
  FOLDER_ALLOW = 'folderAllow',
  /** 已持久授权的音乐目录 URI（P1-02） */
  AUTHORIZED_DIRS = 'authorizedDirs'
}

function buildBoolDefaults(): Map<PrefBoolKey, boolean> {
  const m = new Map<PrefBoolKey, boolean>();
  m.set(PrefBoolKey.PURE_DARK, false);
  m.set(PrefBoolKey.SHOW_FILE_NAMES, true);
  m.set(PrefBoolKey.BOLD_TITLE, true);
  m.set(PrefBoolKey.CENTERED_TITLE, false);
  m.set(PrefBoolKey.CONTENT_BASED_COLOR, true);
  m.set(PrefBoolKey.DEFAULT_PROGRESS_BAR, false);
  m.set(PrefBoolKey.AUDIO_QUALITY_INFO, false);
  m.set(PrefBoolKey.COOKIE_COVER, false);
  m.set(PrefBoolKey.LYRIC_BOLD, false);
  m.set(PrefBoolKey.LYRIC_CENTER, false);
  m.set(PrefBoolKey.STATUS_BAR_LYRICS, false);
  m.set(PrefBoolKey.TRIM_LYRICS, true);
  m.set(PrefBoolKey.LYRIC_NO_ANIMATION, false);
  m.set(PrefBoolKey.TRANSLATION_AUTO_WORD, false);
  m.set(PrefBoolKey.LYRIC_UI_V2, true);
  m.set(PrefBoolKey.AUTOPLAY, false);
  m.set(PrefBoolKey.STOP_WHEN_DISMISS_TASK, false);
  m.set(PrefBoolKey.ALBUM_COVERS, true);
  m.set(PrefBoolKey.RG_DRC, true);
  m.set(PrefBoolKey.COLOR_ACCURACY, false);
  m.set(PrefBoolKey.MQ_PREVIEW, false);
  m.set(PrefBoolKey.DISC_ROTATION, true);
    m.set(PrefBoolKey.MULTI_QUEUE, false);
  m.set(PrefBoolKey.EXTERNAL_CONTROL, true);
  return m;
}

function buildIntDefaults(): Map<PrefIntKey, number> {
  const m = new Map<PrefIntKey, number>();
  m.set(PrefIntKey.ALBUM_ROUND_CORNER, 14);
  m.set(PrefIntKey.LYRIC_TEXT_SIZE, 34);
  m.set(PrefIntKey.MEDIASTORE_FILTER, 5);
  m.set(PrefIntKey.RG_RG_GAIN, 19);
  m.set(PrefIntKey.RG_NO_RG_GAIN, 0);
  m.set(PrefIntKey.RG_BOOST_GAIN, 0);
  return m;
}

function buildStrDefaults(): Map<PrefStrKey, string> {
  const m = new Map<PrefStrKey, string>();
  m.set(PrefStrKey.THEME_MODE, '0');
  m.set(PrefStrKey.TABS, '');
  m.set(PrefStrKey.RG_MODE, '0');
  m.set(PrefStrKey.REPEAT_MODE, '0');
  m.set(PrefStrKey.FORM_IDS, '');
  m.set(PrefStrKey.FORM_STATE, '');
  return m;
}

function buildStrSetDefaults(): Map<PrefStrSetKey, string[]> {
  const m = new Map<PrefStrSetKey, string[]>();
  m.set(PrefStrSetKey.FOLDER_FILTER,
    ['Ringtones', 'Notifications', 'Alarms', 'Podcasts', 'Android/media', 'Audiobooks', 'Recordings']);
  m.set(PrefStrSetKey.FOLDER_ALLOW, []);
  m.set(PrefStrSetKey.AUTHORIZED_DIRS, []);
  return m;
}

/** 默认值表：纯数据，供单测与未初始化场景回退 */
export const PREF_BOOL_DEFAULTS: Map<PrefBoolKey, boolean> = buildBoolDefaults();
export const PREF_INT_DEFAULTS: Map<PrefIntKey, number> = buildIntDefaults();
export const PREF_STR_DEFAULTS: Map<PrefStrKey, string> = buildStrDefaults();
export const PREF_STRSET_DEFAULTS: Map<PrefStrSetKey, string[]> = buildStrSetDefaults();

/** 偏好存储实例；init 之前为 null，读取一律回退默认值 */
let store: preferences.Preferences | null = null;

/**
 * 类型安全偏好读写封装。
 * 键与默认值由枚举 + 默认值表约束，避免散落字符串 key。
 */
export class PreferencesManager {
  /** 应用启动时调用一次；重复调用无副作用 */
  static init(context: common.Context): void {
    if (store !== null) {
      return;
    }
    const options: preferences.Options = { name: PREF_NAME };
    try {
      store = preferences.getPreferencesSync(context, options);
    } catch (err) {
      // 初始化失败时 store 保持 null，读取全部回退默认值
      LOG.error('init preferences failed: ' + JSON.stringify(err as BusinessError));
    }
  }

  static getBoolean(key: PrefBoolKey): boolean {
    const def: boolean = PREF_BOOL_DEFAULTS.get(key) ?? false;
    if (store === null) {
      return def;
    }
    try {
      return store.getSync(key, def) as boolean;
    } catch (err) {
      LOG.warn('getBoolean failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
      return def;
    }
  }

  static getInt(key: PrefIntKey): number {
    const def: number = PREF_INT_DEFAULTS.get(key) ?? 0;
    if (store === null) {
      return def;
    }
    try {
      return store.getSync(key, def) as number;
    } catch (err) {
      LOG.warn('getInt failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
      return def;
    }
  }

  static getString(key: PrefStrKey): string {
    const def: string = PREF_STR_DEFAULTS.get(key) ?? '';
    if (store === null) {
      return def;
    }
    try {
      return store.getSync(key, def) as string;
    } catch (err) {
      LOG.warn('getString failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
      return def;
    }
  }

  /** 通用字符串键读写（S{列表}/L{列表} 等动态键，P1-28） */
  static getRaw(key: string, def: string): string {
    if (store === null) {
      return def;
    }
    try {
      return store.getSync(key, def) as string;
    } catch (err) {
      LOG.warn('getRaw failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
      return def;
    }
  }

  static setRaw(key: string, value: string): void {
    if (store === null) {
      return;
    }
    try {
      store.putSync(key, value);
      store.flush();
    } catch (err) {
      LOG.warn('setRaw failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
    }
  }

  static getStringSet(key: PrefStrSetKey): string[] {
    const def: string[] = PREF_STRSET_DEFAULTS.get(key) ?? [];
    if (store === null) {
      return def;
    }
    try {
      return store.getSync(key, def) as string[];
    } catch (err) {
      LOG.warn('getStringSet failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
      return def;
    }
  }

  static setBoolean(key: PrefBoolKey, value: boolean): void {
    PreferencesManager.put(key, value);
  }

  static setInt(key: PrefIntKey, value: number): void {
    PreferencesManager.put(key, value);
  }

  static setString(key: PrefStrKey, value: string): void {
    PreferencesManager.put(key, value);
  }

  static setStringSet(key: PrefStrSetKey, value: string[]): void {
    PreferencesManager.put(key, value);
  }

  private static put(key: string, value: preferences.ValueType): void {
    if (store === null) {
      return;
    }
    try {
      store.putSync(key, value);
      // 立即落盘：进程被系统结束后不会丢设置
      store.flush().catch((err: BusinessError): void => {
        LOG.warn('flush failed: ' + JSON.stringify(err));
      });
    } catch (err) {
      LOG.warn('put failed for ' + key + ': ' + JSON.stringify(err as BusinessError));
    }
  }

  /** 落盘；调用方自行处理异步结果 */
  static flush(): Promise<void> {
    if (store === null) {
      return Promise.resolve();
    }
    return store.flush().catch((err: BusinessError): void => {
      LOG.warn('flush failed: ' + JSON.stringify(err));
    });
  }
}
