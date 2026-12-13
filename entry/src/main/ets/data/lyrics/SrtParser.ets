/*
 * Copyright (C) 2024 Akane Foundation
 *
 * This file is part of Xime Music (ported from Gramophone 1.1.2, GPL-3.0).
 *
 * Xime Music is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Xime Music is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { LyricLine, SemanticLyrics } from './LyricModels';

const TIME_LINE = /^(\d{1,2}):(\d{1,2}):(\d{1,2})[.,](\d{1,3})\s*-->\s*(\d{1,2}):(\d{1,2}):(\d{1,2})[.,](\d{1,3})/;

function toMs(h: string, m: string, s: string, ms: string): number {
  return Number(h) * 3600000 + Number(m) * 60000 + Number(s) * 1000
    + Number(ms.padEnd(3, '0'));
}

/**
 * SRT 字幕解析（P4-06）。
 * 手写解析：序号行 + 时间行 + 文本行；同起点行视为翻译。
 * 非 SubRip 结构（不以 "1\n" 开头）返回 null。
 */
export function parseSrtSemantic(lyricText: string, trimEnabled: boolean): SemanticLyrics | null {
  if (!lyricText.startsWith('1\n') && !lyricText.startsWith('1\r')) {
    return null;
  }
  const lines = lyricText.split('\n');
  const cues: LyricLine[] = [];
  let lastTs: number | null = null;
  let i = 0;
  while (i < lines.length) {
    // 跳过空行
    while (i < lines.length && lines[i].trim().length === 0) {
      i++;
    }
    if (i >= lines.length) {
      break;
    }
    // 序号行
    if (!/^\d+$/.test(lines[i].trim())) {
      i++;
      continue;
    }
    i++;
    if (i >= lines.length) {
      break;
    }
    const tm = TIME_LINE.exec(lines[i].trim());
    if (tm === null) {
      continue;
    }
    i++;
    const start = toMs(tm[1], tm[2], tm[3], tm[4]);
    const end = toMs(tm[5], tm[6], tm[7], tm[8]);
    const textLines: string[] = [];
    while (i < lines.length && lines[i].trim().length > 0) {
      textLines.push(lines[i]);
      i++;
    }
    let text = textLines.join('\n');
    if (trimEnabled) {
      text = text.trim();
    }
    const isTranslated = lastTs !== null && lastTs === start;
    lastTs = start;
    cues.push(new LyricLine(text, start, end, false, null, null, isTranslated));
  }
  if (cues.length === 0) {
    return null;
  }
  return SemanticLyrics.syncedOf(cues);
}