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
 * 编译期行为开关表（移植自 Gramophone Flags.kt）。
 * 与用户偏好（PreferencesManager）不同：这些开关在代码里固定，
 * 用于控制实验性/平台相关的行为分支，改动需重新构建。
 */
export class Flags {
  /** TTML 歌词 agent 智能取侧边翻译（P4-08） */
  static readonly TTML_AGENT_SMART_SIDES: boolean = true;
  /** 隐藏与原文相同的翻译行（P4-05） */
  static readonly HIDE_SAME_TRANSLATIONS: boolean = true;
  /** 忽略行尾时间gap过小的歌词行间隔（P4-02） */
  static readonly IGNORE_SMALL_ENDTIME_GAPS: boolean = true;
  /** 音频格式信息弹窗（P3-28） */
  static readonly FORMAT_INFO_DIALOG: boolean = true;
  /** 多队列实验功能（P3-37，默认关闭） */
  static readonly MQ_PREVIEW: boolean = false;
  /** 硬件卸载播放：鸿蒙无对应能力，固定关闭（P6-09 不移植） */
  static readonly OFFLOAD: boolean = false;
}
