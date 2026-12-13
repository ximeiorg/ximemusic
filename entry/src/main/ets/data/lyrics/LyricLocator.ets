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

import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../common/Logger';
import { util } from '@kit.ArkTS';
import { Flags } from '../../common/Flags';
import { LyricLine, SemanticLyrics } from './LyricModels';
import { parseLrcSemantic } from './LrcParser';
import { parseSrtSemantic } from './SrtParser';
import { parseTtml } from './TtmlParser';

const LOG: Logger = new Logger('LyricLoc');

/** 歌词格式（P4-10） */
export enum LyricFormat {
  LRC = 'lrc',
  TTML = 'ttml',
  SRT = 'srt'
}

export function extensionOf(format: LyricFormat): string {
  return format;
}

/**
 * 字节解码（P4-10）：BOM 优先，否则 UTF-8，出现替换符再退 GBK。
 */
function utf8Decode(bytes: Uint8Array): string {
  let s = '';
  let i = 0;
  while (i < bytes.length) {
    const b = bytes[i];
    let cp: number;
    let len: number;
    if (b < 0x80) {
      cp = b;
      len = 1;
    } else if ((b & 0xe0) === 0xc0) {
      cp = b & 0x1f;
      len = 2;
    } else if ((b & 0xf0) === 0xe0) {
      cp = b & 0x0f;
      len = 3;
    } else if ((b & 0xf8) === 0xf0) {
      cp = b & 0x07;
      len = 4;
    } else {
      cp = 0xfffd;
      len = 1;
    }
    for (let k = 1; k < len && i + k < bytes.length; k++) {
      cp = (cp << 6) | (bytes[i + k] & 0x3f);
    }
    s += String.fromCodePoint(cp);
    i += len;
  }
  return s;
}

function utf16Decode(bytes: Uint8Array, bigEndian: boolean): string {
  let s = '';
  for (let i = 0; i + 1 < bytes.length; i += 2) {
    const hi = bigEndian ? (bytes[i] << 8) | bytes[i + 1] : (bytes[i + 1] << 8) | bytes[i];
    s += String.fromCharCode(hi);
  }
  return s;
}

/**
 * 字节解码（P4-10）：BOM 优先，否则 UTF-8；出现替换符再退 GBK。
 * UTF-8/UTF-16 用纯码点解码，避免依赖运行时解码器差异。
 */
export function decodeText(bytes: Uint8Array): string {
  if (bytes.length >= 3 && bytes[0] === 0xef && bytes[1] === 0xbb && bytes[2] === 0xbf) {
    return utf8Decode(bytes.subarray(3));
  }
  if (bytes.length >= 2 && bytes[0] === 0xff && bytes[1] === 0xfe) {
    return utf16Decode(bytes.subarray(2), false);
  }
  if (bytes.length >= 2 && bytes[0] === 0xfe && bytes[1] === 0xff) {
    return utf16Decode(bytes.subarray(2), true);
  }
  const utf8 = utf8Decode(bytes);
  if (!utf8.includes('\uFFFD')) {
    return utf8;
  }
  try {
    return util.TextDecoder.create('gbk').decodeToString(bytes);
  } catch (err) {
    return utf8;
  }
}

/** 读取歌词文件并解码；不存在返回 null */
export function readSidecarText(path: string): string | null {
  let fd: number;
  try {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    fd = file.fd;
  } catch (err) {
    LOG.error('sidecar open fail: ' + (err as BusinessError).code);
    return null;
  }
  try {
    const stat = fileIo.statSync(fd);
    const ab = new ArrayBuffer(stat.size);
    fileIo.readSync(fd, ab, { offset: 0, length: stat.size });
    return decodeText(new Uint8Array(ab));
  } catch (err) {
    LOG.error('sidecar read fail');
    return null;
  } finally {
    fileIo.closeSync(fd);
  }
}

/** 解析入口：按格式或自动探测；同起点重复翻译按开关去重（P4-05） */
export function parseText(text: string, format: LyricFormat | null, trim: boolean,
  multiLine: boolean = true, audioMimeType: string | null = null): SemanticLyrics | null {
  const attempts: LyricFormat[] = format === null
    ? [LyricFormat.TTML, LyricFormat.SRT, LyricFormat.LRC] : [format];
  for (let i = 0; i < attempts.length; i++) {
    let parsed: SemanticLyrics | null = null;
    try {
      if (attempts[i] === LyricFormat.TTML) {
        parsed = parseTtml(audioMimeType, text);
      } else if (attempts[i] === LyricFormat.SRT) {
        parsed = parseSrtSemantic(text, trim);
      } else {
        parsed = parseLrcSemantic(text, trim, multiLine);
      }
    } catch (err) {
      LOG.error('parse fail for ' + attempts[i]);
      continue;
    }
    if (parsed === null) {
      continue;
    }
    if (parsed.synced && Flags.HIDE_SAME_TRANSLATIONS) {
      return SemanticLyrics.syncedOf(dedupTranslations(parsed.lines));
    }
    return parsed;
  }
  return null;
}

/** 同起点行只保留非翻译版本（P4-05） */
function dedupTranslations(lines: LyricLine[]): LyricLine[] {
  const out: LyricLine[] = [];
  lines.forEach((line: LyricLine, i: number) => {
    if (line.isTranslated) {
      // 找前面最近的一条非翻译行，文本相同则隐藏
      for (let j = i - 1; j >= 0; j--) {
        if (!lines[j].isTranslated) {
          if (lines[j].text === line.text) {
            return;
          }
          break;
        }
      }
    }
    out.push(line);
  });
  return out;
}