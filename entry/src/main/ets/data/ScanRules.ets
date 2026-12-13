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
 * 扫描过滤规则（纯算法，不依赖平台 API，便于单测）。
 * P1-06：隐藏文件与 .nomedia；P1-08 黑/白名单后续在此扩展。
 */

/** 隐藏条目判定：以 . 开头（隐藏文件/目录不入库、不递归） */
export function isHiddenName(name: string): boolean {
  return name.startsWith('.');
}

/** 目录列表中出现 .nomedia 则整棵子树跳过 */
export function hasNomedia(names: string[]): boolean {
  return names.indexOf('.nomedia') >= 0;
}

/**
 * 最短时长过滤（P1-07）：时长未知或为 0 不误杀；
 * 与安卓 Reader.kt 的 skip 判定一致（duration != 0 && duration < min * 1000）。
 */
export function shouldSkipByDuration(durationMs: number | null, minSeconds: number): boolean {
  if (durationMs === null || durationMs === 0) {
    return false;
  }
  return durationMs < minSeconds * 1000;
}

/** 去掉授权根前缀得相对路径 */
export function relPathOf(root: string, path: string): string {
  const prefix: string = `${root}/`;
  if (path.startsWith(prefix)) {
    return path.substring(prefix.length);
  }
  return path;
}

/**
 * 列表项与相对路径的匹配：列表项作为祖先目录链的某一段前缀即命中
 * （与安卓“向上遍历父目录链查表”等价，按段匹配避免 MyRingtones 误中 Ringtones）。
 */
export function isPathInList(relPath: string, list: string[]): boolean {
  if (list.length === 0) {
    return false;
  }
  const segs: string[] = relPath.split('/');
  for (let k: number = 1; k <= segs.length; k++) {
    const prefix: string = segs.slice(0, k).join('/');
    if (list.indexOf(prefix) >= 0) {
      return true;
    }
  }
  return false;
}

/**
 * 黑/白名单过滤（P1-08）：白名单非空时仅保留命中项；
 * 否则黑名单命中即跳过；两者皆空不过滤。
 */
export function shouldSkipByFolderList(relPath: string, blackList: string[],
  whiteList: string[]): boolean {
  if (whiteList.length > 0) {
    return !isPathInList(relPath, whiteList);
  }
  if (blackList.length > 0) {
    return isPathInList(relPath, blackList);
  }
  return false;
}
