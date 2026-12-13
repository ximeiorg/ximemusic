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

import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { dominantColor, darkVariant, lightVariant } from '../data/CoverPalette';
import { PreferencesManager, PrefBoolKey } from '../data/PreferencesManager';
import { ThemeManager } from '../common/ThemeManager';

/** 封面路径 → 播放页配色（P3-30 缓存，避免重复解码） */
const CACHE: Map<string, string> = new Map();

/**
 * 加载封面主色并映射为播放页背景色：
 * color_accuracy 偏好决定采样尺寸（16/64），主题决定压暗/提亮变体。
 */
export async function loadSchemeColor(coverPath: string): Promise<string> {
  if (coverPath.length === 0) {
    return '';
  }
  const cached: string | undefined = CACHE.get(coverPath);
  if (cached !== undefined) {
    return cached;
  }
  let result: string = '';
  try {
    const side: number = PreferencesManager.getBoolean(PrefBoolKey.COLOR_ACCURACY) ? 64 : 16;
    const file: fileIo.File = fileIo.openSync(coverPath, fileIo.OpenMode.READ_ONLY);
    const source: image.ImageSource = image.createImageSource(file.fd);
    const pixelMap: image.PixelMap = await source.createPixelMap({
      desiredSize: { width: side, height: side }
    });
    const info: image.ImageInfo = await pixelMap.getImageInfo();
    const size: image.Size = info.size;
    const buf: ArrayBuffer = new ArrayBuffer(size.width * size.height * 4);
    pixelMap.readPixelsToBufferSync(buf);
    fileIo.closeSync(file);
    source.release();
    const color = dominantColor(new Uint8Array(buf), size.width, size.height);
    if (color !== null) {
      result = ThemeManager.resolvedDark ? darkVariant(color) : lightVariant(color);
    }
  } catch (err) {
    result = '';
  }
  CACHE.set(coverPath, result);
  return result;
}