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
 * 扫描缓存（P1-14，对齐安卓 SdScanner 的内存缓存语义）：
 * 以 path 为键、mtime+size 为指纹缓存解析结果；指纹不变则二次扫描跳过重解析。
 * 进程内存级缓存（与安卓服务内缓存一致）；跨进程持久化随 P1-17 关系库落地。
 */

/** 缓存的完整元数据（平台提取 + 自解析合并前的扁平快照） */
export class CachedMeta {
  title: string | null = null;
  artist: string | null = null;
  album: string | null = null;
  albumArtist: string | null = null;
  genre: string | null = null;
  composer: string | null = null;
  durationMs: number | null = null;
  mimeType: string | null = null;
  dateTime: string | null = null;
  trackNumber: number | null = null;
  discNumber: number | null = null;
  year: number | null = null;
  releaseDate: string | null = null;
  hasCover: boolean = false;
  /** P3-22 内嵌封面落盘路径 */
  coverPath: string | null = null;
}

/** 单文件缓存条目 */
export class ScanCacheEntry {
  mtimeMs: number = 0;
  size: number = 0;
  meta: CachedMeta = new CachedMeta();
}

export class ScanCache {
  private static map: Map<string, ScanCacheEntry> = new Map();

  /** 指纹一致才命中；文件变更（mtime/size 任一变化）返回 null 触发重解析 */
  static lookup(path: string, mtimeMs: number, size: number): ScanCacheEntry | null {
    const entry: ScanCacheEntry | undefined = ScanCache.map.get(path);
    if (entry === undefined) {
      return null;
    }
    if (entry.mtimeMs !== mtimeMs || entry.size !== size) {
      return null;
    }
    return entry;
  }

  static put(path: string, mtimeMs: number, size: number, meta: CachedMeta): void {
    const entry: ScanCacheEntry = new ScanCacheEntry();
    entry.mtimeMs = mtimeMs;
    entry.size = size;
    entry.meta = meta;
    ScanCache.map.set(path, entry);
  }

  static clear(): void {
    ScanCache.map.clear();
  }

  static count(): number {
    return ScanCache.map.size;
  }
}
