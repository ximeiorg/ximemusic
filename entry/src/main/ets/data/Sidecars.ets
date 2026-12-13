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

/** 歌词/字幕附属扩展名（对标 ItemManipulator 的 ttml/lrc/srt 集合） */
export const SIDECAR_EXTENSIONS: string[] = ['ttml', 'lrc', 'srt'];

/**
 * 同名附属文件候选路径（P3-36）：把音频扩展名换成 ttml/lrc/srt。
 * 无扩展名（路径含目录但无点）返回空列表。
 */
export function sidecarPaths(path: string): string[] {
  const slash: number = path.lastIndexOf('/');
  const dot: number = path.lastIndexOf('.');
  if (dot <= slash || dot < 0) {
    return [];
  }
  const base: string = path.substring(0, dot);
  const result: string[] = [];
  for (const ext of SIDECAR_EXTENSIONS) {
    result.push(`${base}.${ext}`);
  }
  return result;
}