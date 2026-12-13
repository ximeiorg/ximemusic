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
 * 目录封面图打分（P1-13，直译自 libphonograph MiscUtils.findBestCover）。
 * 仅单专辑目录启用的门槛由调用方判定（P1-23 文件夹树 albumId）。纯算法。
 */

/** 允许作为封面的扩展名（与安卓 ALLOWED_EXT 一致） */
export const COVER_EXTENSIONS: string[] = ['jpg', 'png', 'jpeg', 'bmp', 'tiff', 'tif', 'webp'];

/** 单个文件名打分；扩展名不在白名单返回 null */
export function coverScoreOf(fileName: string): number | null {
  const dot: number = fileName.lastIndexOf('.');
  if (dot <= 0 || dot === fileName.length - 1) {
    return null;
  }
  const ext: string = fileName.substring(dot + 1).toLowerCase();
  if (COVER_EXTENSIONS.indexOf(ext) < 0) {
    return null;
  }
  let score: number = 1;
  if (ext === 'jpg') {
    score += 3;
  } else if (ext === 'png') {
    score += 2;
  } else if (ext === 'jpeg') {
    score += 1;
  }
  const name: string = fileName.substring(0, dot).toLowerCase();
  if (name === 'albumart') {
    score += 24;
  } else if (name === 'cover') {
    score += 20;
  } else if (name.startsWith('albumart')) {
    score += 16;
  } else if (name.startsWith('cover')) {
    score += 12;
  } else if (name.indexOf('albumart') >= 0) {
    score += 8;
  } else if (name.indexOf('cover') >= 0) {
    score += 4;
  }
  return score;
}

/**
 * 从目录文件列表中选最佳封面；总分 < 3 视为无合格封面返回 null。
 * 同分取先出现者（与安卓 bestScore < score 严格大于一致）。
 */
export function pickBestCover(fileNames: string[]): string | null {
  let bestScore: number = 0;
  let best: string | null = null;
  for (const fileName of fileNames) {
    const score: number | null = coverScoreOf(fileName);
    if (score === null) {
      continue;
    }
    if (bestScore < score) {
      bestScore = score;
      best = fileName;
    }
  }
  return bestScore >= 3 ? best : null;
}
