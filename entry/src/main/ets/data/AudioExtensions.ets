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
 * 音频扩展名白名单（P1-05 扫描过滤复用）。
 * opus 待真机实测后决定是否纳入。
 */
export const AUDIO_EXTENSIONS: string[] = ['mp3', 'flac', 'wav', 'm4a', 'aac', 'ogg', 'ape'];

/** 取小写扩展名（不含点）；无扩展名返回空串 */
export function extensionOf(path: string): string {
  const dot: number = path.lastIndexOf('.');
  if (dot < 0 || dot === path.length - 1) {
    return '';
  }
  return path.substring(dot + 1).toLowerCase();
}

/** 是否音频扩展名 */
export function isAudioExtension(path: string): boolean {
  const ext: string = extensionOf(path);
  return ext !== '' && AUDIO_EXTENSIONS.indexOf(ext) >= 0;
}
