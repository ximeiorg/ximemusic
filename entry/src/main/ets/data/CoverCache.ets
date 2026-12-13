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
 * GNU GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { fileIo } from '@kit.CoreFileKit';
import image from '@ohos.multimedia.image';
import { common } from '@kit.AbilityKit';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('CoverCache');

/**
 * P3-32 封面加载与缓存（对应安卓 Coil 管线的可移植部分）：
 * - 内存 LRU：同尺寸 PixelMap 复用，避免重复解码
 * - 磁盘缩略图：首次按目标档位降采样写盘，后续直接读小图
 * - 档位按显示边长分档（小图 96 / 中 256 / 大 512 / 原图不缩）
 */

/** FNV-1a 32 位哈希（纯函数，单测用） */
export function fnvHash(s: string): number {
  let h = 0x811c9dc5;
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return h >>> 0;
}

/** 显示边长 → 缩略图档位像素（纯函数，单测用） */
export function thumbSizeFor(side: number): number {
  if (side <= 64) {
    return 96;
  }
  if (side <= 160) {
    return 256;
  }
  if (side <= 400) {
    return 512;
  }
  return 0; // 0 = 不缩放，用原图
}

/** 通用 LRU（纯类，单测用）：超容量时淘汰最久未用 */
export class LruMap<K, V> {
  private cap: number;
  private map: Map<K, V> = new Map<K, V>();

  constructor(cap: number) {
    this.cap = cap;
  }

  get(key: K): V | undefined {
    if (!this.map.has(key)) {
      return undefined;
    }
    const value: V = this.map.get(key) as V;
    this.map.delete(key);
    this.map.set(key, value);
    return value;
  }

  put(key: K, value: V): V | undefined {
    if (this.map.has(key)) {
      this.map.delete(key);
    }
    this.map.set(key, value);
    let evicted: V | undefined = undefined;
    while (this.map.size > this.cap) {
      const oldest: K = this.map.keys().next().value as K;
      evicted = this.map.get(oldest);
      this.map.delete(oldest);
    }
    return evicted;
  }

  size(): number {
    return this.map.size;
  }
}

/** 封面缓存：内存 LRU + 磁盘缩略图 */
export class CoverCache {
  /** 内存缓存（60 张 PixelMap 足够覆盖一屏网格 + 播放页） */
  private static mem: LruMap<string, image.PixelMap> = new LruMap<string, image.PixelMap>(60);

  /** 缩略图目录（files/covers/thumb_） */
  private static thumbDir(ctx: common.Context): string {
    const dir: string = `${ctx.filesDir}/covers/thumb`;
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    return dir;
  }

  /** 取封面 PixelMap：内存命中直接返回；否则磁盘缩略图；否则原图降采样并写盘 */
  static async load(ctx: common.Context, path: string, side: number): Promise<image.PixelMap> {
    const tier: number = thumbSizeFor(side);
    const key: string = `${path}@${tier}`;
    const hit: image.PixelMap | undefined = CoverCache.mem.get(key);
    if (hit !== undefined) {
      return hit;
    }
    const thumbPath: string = tier > 0 ?
      `${CoverCache.thumbDir(ctx)}/t_${fnvHash(path)}_${tier}.jpg` : '';
    if (thumbPath.length > 0 && fileIo.accessSync(thumbPath)) {
      LOG.info('stage=thumb-decode ' + thumbPath);
      const pm: image.PixelMap = await CoverCache.decodeFile(thumbPath, tier);
      CoverCache.mem.put(key, pm);
      return pm;
    }
    LOG.info('stage=src-decode ' + path + ' tier=' + tier);
    const pm: image.PixelMap = await CoverCache.decodeScaled(path, tier);
    if (thumbPath.length > 0) {
      CoverCache.packJpeg(pm, thumbPath);
    }
    CoverCache.mem.put(key, pm);
    return pm;
  }

  /** 精确边长解码（背景模糊等特殊用途），独立缓存键，不影响缩略图档位 */
  static async loadExact(ctx: common.Context, path: string, size: number): Promise<image.PixelMap> {
    const key: string = `${path}@exact${size}`;
    const hit: image.PixelMap | undefined = CoverCache.mem.get(key);
    if (hit !== undefined) {
      return hit;
    }
    const pm: image.PixelMap = await CoverCache.decodeFile(path, size);
    CoverCache.mem.put(key, pm);
    return pm;
  }

  /** 整文件解码（可指定目标边长，等比缩放） */
  private static async decodeFile(path: string, target: number): Promise<image.PixelMap> {
    const file: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const src: image.ImageSource = image.createImageSource(file.fd);
      const info: image.ImageInfo = await src.getImageInfo();
      LOG.info('decode info ' + info.size.width + 'x' + info.size.height + ' target=' + target);
      const opts: image.DecodingOptions = target > 0 ?
        CoverCache.scaledOptions(info, target) : {};
      const pm: image.PixelMap = await src.createPixelMap(opts);
      src.release();
      return pm;
    } finally {
      fileIo.closeSync(file);
    }
  }

  /** 原图按档位等比降采样 */
  private static async decodeScaled(path: string, tier: number): Promise<image.PixelMap> {
    return CoverCache.decodeFile(path, tier);
  }

  /** 等比目标尺寸 */
  private static scaledOptions(info: image.ImageInfo, target: number): image.DecodingOptions {
    const long: number = Math.max(info.size.width, info.size.height);
    const scale: number = long > 0 ? target / long : 1;
    return {
      desiredSize: {
        width: Math.max(1, Math.round(info.size.width * scale)),
        height: Math.max(1, Math.round(info.size.height * scale))
      }
    };
  }

  /** 写磁盘缩略图（失败忽略，不影响展示） */
  private static async packJpeg(pm: image.PixelMap, dest: string): Promise<void> {
    try {
      const packer: image.ImagePacker = image.createImagePacker();
      const data: ArrayBuffer = await packer.packToData(pm, { format: 'image/jpeg', quality: 88 });
      packer.release();
      const file: fileIo.File = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      fileIo.writeSync(file.fd, data);
      fileIo.closeSync(file);
    } catch (err) {
      LOG.warn('thumb pack skipped: ' + JSON.stringify(err));
    }
  }

  /** 清空内存缓存（设置变更等场景） */
  static clearMemory(): void {
    CoverCache.mem = new LruMap<string, image.PixelMap>(60);
  }
}