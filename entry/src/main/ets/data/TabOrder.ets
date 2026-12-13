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
 * 标签页顺序自定义（P3-03，对标 TabOrderPreference）：
 * 偏好存 JSON 数组；解析时缺失项按默认顺序补末尾、重复项去重。
 */
export class TabOrder {
  /** 偏好 JSON → 有序标签名；坏数据回退默认顺序 */
  static resolve(defaultNames: string[], raw: string): string[] {
    if (raw.length === 0) {
      return defaultNames.slice();
    }
    let parsed: string[] = [];
    try {
      parsed = JSON.parse(raw) as string[];
    } catch (err) {
      return defaultNames.slice();
    }
    const result: string[] = [];
    const seen: Set<string> = new Set<string>();
    for (const name of parsed) {
      if (typeof name === 'string' && !seen.has(name) &&
        defaultNames.indexOf(name) >= 0) {
        seen.add(name);
        result.push(name);
      }
    }
    for (const name of defaultNames) {
      if (!seen.has(name)) {
        result.push(name);
      }
    }
    return result;
  }

  static serialize(names: string[]): string {
    return JSON.stringify(names);
  }

  /** 上移/下移一项；越界返回原数组副本 */
  static move(names: string[], from: number, to: number): string[] {
    if (from < 0 || from >= names.length || to < 0 || to >= names.length) {
      return names.slice();
    }
    const result: string[] = names.slice();
    const moved: string = result.splice(from, 1)[0];
    result.splice(to, 0, moved);
    return result;
  }
}
