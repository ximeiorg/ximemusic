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

/** 主色（RGBA 桶均值） */
export class PaletteColor {
  r: number = 0;
  g: number = 0;
  b: number = 0;
}

function hex2(n: number): string {
  const v: number = Math.max(0, Math.min(255, Math.round(n)));
  const s: string = v.toString(16);
  return s.length === 1 ? `0${s}` : s;
}

/**
 * 主色提取（对标 DynamicColors 的 content-based 采样，P3-30）：
 * RGBA 像素按每通道 3 位分桶计数，取最多桶的均值色；跳过近透明像素。
 */
export function dominantColor(buf: Uint8Array, w: number, h: number): PaletteColor | null {
  const counts: number[] = new Array(512).fill(0);
  const sumR: number[] = new Array(512).fill(0);
  const sumG: number[] = new Array(512).fill(0);
  const sumB: number[] = new Array(512).fill(0);
  const total: number = w * h;
  for (let i = 0; i < total; i++) {
    const off: number = i * 4;
    if (off + 3 >= buf.length) {
      break;
    }
    const a: number = buf[off + 3];
    if (a < 128) {
      continue;
    }
    const r: number = buf[off];
    const g: number = buf[off + 1];
    const b: number = buf[off + 2];
    const bucket: number = ((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5);
    counts[bucket] += 1;
    sumR[bucket] += r;
    sumG[bucket] += g;
    sumB[bucket] += b;
  }
  let best: number = -1;
  let bestCount: number = 0;
  for (let k = 0; k < 512; k++) {
    if (counts[k] > bestCount) {
      bestCount = counts[k];
      best = k;
    }
  }
  if (best < 0) {
    return null;
  }
  const color: PaletteColor = new PaletteColor();
  color.r = sumR[best] / bestCount;
  color.g = sumG[best] / bestCount;
  color.b = sumB[best] / bestCount;
  return color;
}

/** 深色模式变体：压暗到 22%（对标 manipulateHsl 的 lightingDark） */
export function darkVariant(c: PaletteColor): string {
  return `#${hex2(c.r * 0.22)}${hex2(c.g * 0.22)}${hex2(c.b * 0.22)}`;
}

/** 浅色模式变体：向白色混合 55%（对标 lighting 提亮） */
export function lightVariant(c: PaletteColor): string {
  const mix: number = 0.55;
  const r: number = c.r * (1 - mix) + 255 * mix;
  const g: number = c.g * (1 - mix) + 255 * mix;
  const b: number = c.b * (1 - mix) + 255 * mix;
  return `#${hex2(r)}${hex2(g)}${hex2(b)}`;
}

/** RGB→HSV（h 0–360，s/v 0–1） */
export function rgbToHsv(r: number, g: number, b: number): number[] {
  const max: number = Math.max(r, g, b);
  const min: number = Math.min(r, g, b);
  const d: number = max - min;
  let h: number = 0;
  if (d > 0) {
    if (max === r) {
      h = 60 * (((g - b) / d) % 6);
    } else if (max === g) {
      h = 60 * ((b - r) / d + 2);
    } else {
      h = 60 * ((r - g) / d + 4);
    }
  }
  if (h < 0) {
    h += 360;
  }
  const s: number = max === 0 ? 0 : d / max;
  return [h, s, max / 255];
}

/** HSV→RGB */
export function hsvToRgb(h: number, s: number, v: number): PaletteColor {
  const c: number = v * s;
  const hh: number = h / 60;
  const x: number = c * (1 - Math.abs((hh % 2) - 1));
  let r: number = 0;
  let g: number = 0;
  let b: number = 0;
  if (hh < 1) {
    r = c;
    g = x;
  } else if (hh < 2) {
    r = x;
    g = c;
  } else if (hh < 3) {
    g = c;
    b = x;
  } else if (hh < 4) {
    g = x;
    b = c;
  } else if (hh < 5) {
    r = x;
    b = c;
  } else {
    r = c;
    b = x;
  }
  const m: number = v - c;
  const color: PaletteColor = new PaletteColor();
  color.r = (r + m) * 255;
  color.g = (g + m) * 255;
  color.b = (b + m) * 255;
  return color;
}

/** 光感变体：提饱和、亮度收敛进发光区间（深色 0.5–0.85，浅色降饱和提亮） */
export function glowVariant(c: PaletteColor, dark: boolean): string {
  const hsv: number[] = rgbToHsv(c.r, c.g, c.b);
  let s: number = Math.max(hsv[1], 0.45);
  let v: number = hsv[2];
  if (dark) {
    v = Math.min(0.85, Math.max(0.5, v));
  } else {
    s = Math.min(0.6, s);
    v = Math.min(0.9, Math.max(0.6, v));
  }
  const out: PaletteColor = hsvToRgb(hsv[0], s, v);
  return `#${hex2(out.r)}${hex2(out.g)}${hex2(out.b)}`;
}

/** #RRGGBB → #AARRGGBB（alpha 0–1），非法输入原样返回 */
export function withAlpha(hex: string, alpha01: number): string {
  if (hex.length !== 7 || hex.charAt(0) !== '#') {
    return hex;
  }
  const a: number = Math.max(0, Math.min(255, Math.round(alpha01 * 255)));
  return `#${hex2(a)}${hex.substring(1)}`;
}