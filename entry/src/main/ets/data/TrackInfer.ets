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
 * 曲目号推断（P1-11，直译自 libphonograph Reader.kt:384-401）。
 * 标签无曲目号时用文件名前导数字（^([0-9]+)\. 且 title 不以该数字开头才采用）；
 * track ≥ 1000 视为「碟号*1000+曲目」编码并拆分。纯算法，便于单测。
 */

/** 推断结果 */
export class TrackDisc {
  track: number | null = null;
  disc: number | null = null;
}

/** 文件名开头「数字+点」的数字串；不匹配返回 null */
function digitsBeforeDot(fileName: string): string | null {
  let i: number = 0;
  while (i < fileName.length && fileName[i] >= '0' && fileName[i] <= '9') {
    i++;
  }
  if (i > 0 && i < fileName.length && fileName[i] === '.') {
    return fileName.substring(0, i);
  }
  return null;
}

/** 文件名去扩展名（点须在首字符之后，隐藏文件保留全名） */
export function stripExtension(fileName: string): string {
  const dot: number = fileName.lastIndexOf('.');
  return dot > 0 ? fileName.substring(0, dot) : fileName;
}

/** 标签曲目录缺失时按文件名推断，并处理 1000+ 碟目编码 */
export function inferTrackAndDisc(tagTrack: number | null, tagDisc: number | null,
  title: string | null, fileName: string): TrackDisc {
  let track: number | null = tagTrack;
  let disc: number | null = tagDisc;
  if (track === null) {
    const digits: string | null = digitsBeforeDot(fileName);
    // title 以该数字开头时说明数字是标题的一部分，不采用
    if (digits !== null && (title === null || !title.startsWith(digits))) {
      track = Number(digits);
    }
  }
  if (track !== null && track >= 1000
    && (disc === null || disc === 0 || disc === Math.floor(track / 1000))) {
    disc = Math.floor(track / 1000);
    track = track % 1000;
  }
  const out: TrackDisc = new TrackDisc();
  out.track = track;
  out.disc = disc;
  return out;
}
