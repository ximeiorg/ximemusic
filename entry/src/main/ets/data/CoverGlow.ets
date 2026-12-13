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
import { effectKit } from '@kit.ArkGraphics2D';
import { fileIo } from '@kit.CoreFileKit';
import { PaletteColor, dominantColor, glowVariant, rgbToHsv, hsvToRgb } from './CoverPalette';
import { ThemeManager } from '../common/ThemeManager';

/** 光晕色对：vivid 用于近端光晕，soft 用于远端过渡 */
export class GlowColors {
  vivid: string = '';
  soft: string = '';
}

const CACHE: Map<string, GlowColors> = new Map();
const CACHE_MAX: number = 8;
const SAMPLE_SIDE: number = 32;

function evictIfNeeded(): void {
  while (CACHE.size >= CACHE_MAX) {
    const first: IteratorResult<string> = CACHE.keys().next();
    if (first.done) {
      break;
    }
    CACHE.delete(first.value);
  }
}

/** 光晕外缘：同色相降饱和降亮度，避免晕染糊成一片 */
function softOf(vivid: string): string {
  if (vivid.length !== 7) {
    return vivid;
  }
  const r: number = parseInt(vivid.substring(1, 3), 16);
  const g: number = parseInt(vivid.substring(3, 5), 16);
  const b: number = parseInt(vivid.substring(5, 7), 16);
  const hsv: number[] = rgbToHsv(r, g, b);
  const out: PaletteColor = hsvToRgb(hsv[0], hsv[1] * 0.55, hsv[2] * 0.85);
  const hex2 = (n: number): string => {
    const v: number = Math.max(0, Math.min(255, Math.round(n)));
    const s: string = v.toString(16);
    return s.length === 1 ? `0${s}` : s;
  };
  return `#${hex2(out.r)}${hex2(out.g)}${hex2(out.b)}`;
}

/**
 * 沉浸光感取色：智能取色器读封面主色（取不到时退回像素分桶主色），
 * 生成跟随深浅色的光晕色对；按封面路径缓存，上限 8 首。
 */
export async function loadGlowColors(coverPath: string): Promise<GlowColors | null> {
  if (coverPath.length === 0) {
    return null;
  }
  const hit: GlowColors | undefined = CACHE.get(coverPath);
  if (hit !== undefined) {
    return hit;
  }
  let vivid: string = '';
  try {
    const file: fileIo.File = fileIo.openSync(coverPath, fileIo.OpenMode.READ_ONLY);
    const source: image.ImageSource = image.createImageSource(file.fd);
    const pixelMap: image.PixelMap = await source.createPixelMap({
      desiredSize: { width: SAMPLE_SIDE, height: SAMPLE_SIDE }
    });
    let r: number = 0;
    let g: number = 0;
    let b: number = 0;
    let got: boolean = false;
    try {
      const picker: effectKit.ColorPicker = await effectKit.createColorPicker(pixelMap);
      let main: effectKit.Color | null = picker.getMainColorSync();
      if (main === null) {
        main = picker.getLargestProportionColor();
      }
      if (main !== null) {
        r = main.red;
        g = main.green;
        b = main.blue;
        got = true;
      }
    } catch (err) {
      // 智能取色不可用时走像素分桶兜底
    }
    if (!got) {
      const info: image.ImageInfo = await pixelMap.getImageInfo();
      const size: image.Size = info.size;
      const buf: ArrayBuffer = new ArrayBuffer(size.width * size.height * 4);
      pixelMap.readPixelsToBufferSync(buf);
      const dc: PaletteColor | null = dominantColor(new Uint8Array(buf), size.width, size.height);
      if (dc !== null) {
        r = dc.r;
        g = dc.g;
        b = dc.b;
        got = true;
      }
    }
    fileIo.closeSync(file);
    source.release();
    if (got) {
      const base: PaletteColor = new PaletteColor();
      base.r = r;
      base.g = g;
      base.b = b;
      vivid = glowVariant(base, ThemeManager.resolvedDark);
    }
  } catch (err) {
    vivid = '';
  }
  if (vivid.length === 0) {
    return null;
  }
  const out: GlowColors = new GlowColors();
  out.vivid = vivid;
  out.soft = softOf(vivid);
  evictIfNeeded();
  CACHE.set(coverPath, out);
  return out;
}
