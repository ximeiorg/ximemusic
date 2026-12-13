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

/** picker 目录 URI 的 docs 前缀 */
const DOCS_PREFIX: string = 'file://docs';

/**
 * picker 目录 URI → 公共路径。
 * 实测（P1-02）：授权激活后 `file://docs/storage/...` 去前缀得 `/storage/...`，
 * fs API 可直接 stat/list；picker 返回的 URI 中特殊字符为百分号编码，需解码。
 */
export function publicPathOf(uri: string): string {
  let path: string = uri;
  if (path.startsWith(DOCS_PREFIX)) {
    path = path.substring(DOCS_PREFIX.length);
  }
  try {
    path = decodeURIComponent(path);
  } catch (err) {
    // 解码失败时保留原串（极端情况下路径本身含非法转义）
  }
  return path;
}
