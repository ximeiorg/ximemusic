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

import { LyricLine, SemanticLyrics, Word } from './LyricModels';
import { splitBidirectionalWords } from './LyricBidi';
import { util } from '@kit.ArkTS';

const ENC_LATIN = 0;
const ENC_UTF16 = 1;
const ENC_UTF16BE = 2;
const ENC_UTF8 = 3;

/** 内嵌歌词解码结果（P4-09） */
export class UsltResult {
  language: string;
  description: string;
  text: string;

  constructor(language: string, description: string, text: string) {
    this.language = language;
    this.description = description;
    this.text = text;
  }
}

export class SyltLine {
  timestamp: number;
  text: string;

  constructor(timestamp: number, text: string) {
    this.timestamp = timestamp;
    this.text = text;
  }
}

export class SyltResult {
  language: string;
  contentType: number;
  description: string;
  lines: SyltLine[];

  constructor(language: string, contentType: number, description: string, lines: SyltLine[]) {
    this.language = language;
    this.contentType = contentType;
    this.description = description;
    this.lines = lines;
  }
}

function delimiterLength(encoding: number): number {
  return encoding === ENC_LATIN || encoding === ENC_UTF8 ? 1 : 2;
}

function indexOfZeroByte(data: Uint8Array, fromIndex: number): number {
  for (let i = fromIndex; i < data.length; i++) {
    if (data[i] === 0) {
      return i;
    }
  }
  return data.length;
}

/** 查找字符串结束符（多字节编码需偶数对齐的双零） */
function indexOfEos(data: Uint8Array, fromIndex: number, encoding: number): number {
  let pos = indexOfZeroByte(data, fromIndex);
  if (encoding === ENC_LATIN || encoding === ENC_UTF8) {
    return pos;
  }
  while (pos < data.length - 1) {
    if (pos % 2 === 0 && data[pos + 1] === 0) {
      return pos;
    }
    pos = indexOfZeroByte(data, pos + 1);
  }
  return data.length;
}

function decodeBytes(data: Uint8Array, from: number, to: number, encoding: number): string {
  if (to <= from || to > data.length) {
    return '';
  }
  const slice = data.subarray(from, to);
  if (encoding === ENC_UTF8) {
    return util.TextDecoder.create('utf-8').decodeToString(slice);
  }
  if (encoding === ENC_UTF16BE) {
    return util.TextDecoder.create('utf-16be').decodeToString(slice);
  }
  if (encoding === ENC_UTF16) {
    return util.TextDecoder.create('utf-16le').decodeToString(slice);
  }
  // ISO-8859-1：逐字节映射
  let s = '';
  for (let i = 0; i < slice.length; i++) {
    s += String.fromCharCode(slice[i]);
  }
  return s;
}

/** 解码 USLT 帧（P4-09） */
export function decodeUslt(data: Uint8Array): UsltResult | null {
  if (data.length < 4) {
    return null;
  }
  let pos = 0;
  const encoding = data[pos++];
  const langBytes = data.subarray(pos, pos + 3);
  pos += 3;
  let language = '';
  for (let i = 0; i < langBytes.length; i++) {
    language += String.fromCharCode(langBytes[i]);
  }
  if (delimiterLength(encoding) === 1
    && (data[pos] === 1 || data[pos] === 2)) {
    return null; // 实为 SYLT
  }
  const rest = data.subarray(4);
  const descEnd = indexOfEos(rest, 0, encoding);
  const description = decodeBytes(rest, 0, descEnd, encoding);
  const textStart = descEnd + delimiterLength(encoding);
  const textEnd = indexOfEos(rest, textStart, encoding);
  const text = decodeBytes(rest, textStart, textEnd, encoding);
  return new UsltResult(language, description, text);
}

function mpegFrameToMs(sampleRate: number, framePos: number): number {
  let samplesPerFrame: number;
  if (sampleRate === 32000 || sampleRate === 44100 || sampleRate === 48000) {
    samplesPerFrame = 1152;
  } else if (sampleRate === 16000 || sampleRate === 22050 || sampleRate === 24000) {
    samplesPerFrame = 576;
  } else if (sampleRate === 8000 || sampleRate === 11025 || sampleRate === 12000) {
    samplesPerFrame = 576;
  } else {
    throw new Error('bad mpeg sample rate');
  }
  return Math.floor(framePos * samplesPerFrame * 1000 / sampleRate);
}

function decodeSyltTimestamp(data: Uint8Array, pos: number, format: number,
  sampleRate: number): number {
  const dec = (data[pos] << 24) | (data[pos + 1] << 16) | (data[pos + 2] << 8) | data[pos + 3];
  if (format === 1) {
    return mpegFrameToMs(sampleRate, dec);
  }
  if (format === 2) {
    return dec >>> 0;
  }
  throw new Error('bad id3 timestamp format');
}

/** 解码 SYLT 帧（P4-09） */
export function decodeSylt(sampleRate: number, data: Uint8Array): SyltResult | null {
  if (data.length < 1) {
    return null;
  }
  let pos = 0;
  const encoding = data[pos++];
  if (data.length < 8 + 2 * delimiterLength(encoding)) {
    return null;
  }
  let language = '';
  for (let i = 0; i < 3; i++) {
    language += String.fromCharCode(data[pos + i]);
  }
  pos += 3;
  const timestampFormat = data[pos++];
  const contentType = data[pos++];
  const rest = data.subarray(6);
  const descEnd = indexOfEos(rest, 0, encoding);
  const description = decodeBytes(rest, 0, descEnd, encoding);
  let processed = descEnd + delimiterLength(encoding);
  const lines: SyltLine[] = [];
  while (rest.length - processed > 1) {
    const textEnd = indexOfEos(rest, processed, encoding);
    const text = decodeBytes(rest, processed, textEnd, encoding);
    processed = textEnd + delimiterLength(encoding) + 4;
    if (processed > rest.length) {
      return null;
    }
    const timestamp = decodeSyltTimestamp(rest, processed - 4, timestampFormat, sampleRate);
    lines.push(new SyltLine(timestamp, text));
  }
  return new SyltResult(language, contentType, description, lines);
}

/** SYLT 转同步歌词（P4-09）：空白归入下一元素，逐词时间片 */
export function syltToSyncedLyrics(sylt: SyltResult, trimEnabled: boolean): SemanticLyrics {
  const text = sylt.lines;
  const out: LyricLine[] = [];
  let i = 0;
  while (i < text.length) {
    let j = i + 1;
    // 换行符在下一元素开头：找到本行段的末尾
    while (j < text.length && !text[j].text.replace(/^[\t \r]+/, '').startsWith('\n')) {
      j++;
    }
    let idx = 0;
    const wout: Word[] = [];
    for (let k = i; k < j; k++) {
      const it = text[k];
      const next = k + 1 < j ? text[k + 1] : null;
      const oIdx = idx;
      idx += it.text.length;
      const withoutStart = it.text.replace(/^\s+/, '');
      const startWs = it.text.length - withoutStart.length;
      const withoutWs = withoutStart.replace(/\s+$/, '');
      const endWs = withoutStart.length - withoutWs.length;
      const startIndex = oIdx + startWs;
      const endIndex = idx - endWs;
      if (startIndex === endIndex) {
        continue;
      }
      let endInclusive: number | null = null;
      if (next !== null && next.timestamp > 0) {
        endInclusive = next.timestamp - 1;
      }
      if (endInclusive === null || endInclusive > it.timestamp) {
        wout.push(new Word(it.timestamp, endInclusive, startIndex, endIndex - 1, false));
      }
    }
    let str = '';
    for (let k = i; k < j; k++) {
      str += text[k].text;
    }
    const nli1 = str.indexOf('\n');
    if (nli1 !== -1 && str.substring(0, nli1).replace(/^[\t \r]+/, '').length === 0) {
      str = str.substring(nli1 + 1);
    }
    if (j < text.length) {
      // 从下一行取本行的尾部空白（不含换行）
      let nli = text[j].text.indexOf('\n');
      if (nli > 0 && text[j].text[nli - 1] === '\r') {
        nli--;
      }
      str += text[j].text.substring(0, nli);
    }
    let words: Word[] | null = wout;
    if (trimEnabled) {
      const orig = str;
      str = str.replace(/^\s+/, '').replace(/\s+$/, '');
      const startDiff = orig.length - str.length;
      if (words !== null) {
        const shifted: Word[] = [];
        words.forEach((w: Word) => {
          if (w.charLast - startDiff < 0 || w.charFirst - startDiff >= str.length) {
            return;
          }
          shifted.push(new Word(w.begin, w.endInclusive,
            Math.max(w.charFirst - startDiff, 0), Math.min(w.charLast - startDiff, str.length - 1),
            w.isRtl));
        });
        words = shifted;
      }
    }
    const explicitEnd = i < j - 1 && text[j - 1].text.trim().length === 0
      ? text[j - 1].timestamp - 1
      : (wout.length > 1 && wout[wout.length - 1].endInclusive !== null
        ? wout[wout.length - 1].endInclusive! : null);
    out.push(new LyricLine(str, text[i].timestamp, explicitEnd ?? 0, explicitEnd === null,
      wout.length > 1 ? wout : null, null, false));
    i = j;
  }
  out.sort((a: LyricLine, b: LyricLine) => a.start - b.start);
  // 收尾：补词尾与翻译标记
  let previousTimestamp = Number.MAX_SAFE_INTEGER;
  out.forEach((lyric: LyricLine) => {
    let mainEnd: number | null = null;
    if (lyric.start === previousTimestamp) {
      const first = out.find((l: LyricLine) => l.start === lyric.start && !l.endIsImplicit);
      mainEnd = first !== undefined ? first.end : null;
    }
    const wordWithoutEnd = lyric.words !== null && lyric.words.length > 0
      ? lyric.words[lyric.words.length - 1] : null;
    if (wordWithoutEnd !== null && wordWithoutEnd.endInclusive === null) {
      let filled: number | null = null;
      if (mainEnd !== null && mainEnd > wordWithoutEnd.begin) {
        filled = mainEnd;
      } else {
        const nextLine = out.find((l: LyricLine) => l.start > lyric.start);
        if (nextLine !== undefined && nextLine.start - 1 > wordWithoutEnd.begin) {
          filled = nextLine.start - 1;
        }
      }
      if (filled === null) {
        filled = wordWithoutEnd.begin + 100;
      }
      wordWithoutEnd.endInclusive = filled;
    }
    if (lyric.endIsImplicit) {
      if (mainEnd !== null) {
        lyric.end = mainEnd;
        lyric.endIsImplicit = false;
      } else {
        const nextLine = out.find((l: LyricLine) => l.start > lyric.start);
        lyric.end = wordWithoutEnd !== null && wordWithoutEnd.endInclusive !== null
          ? wordWithoutEnd.endInclusive : (nextLine !== undefined ? nextLine.start - 1
            : Number.MAX_SAFE_INTEGER);
        lyric.endIsImplicit = wordWithoutEnd === null;
      }
    }
    lyric.isTranslated = lyric.start === previousTimestamp;
    previousTimestamp = lyric.start;
  });
  let firstIdx = 0;
  while (firstIdx < out.length && out[firstIdx].text.trim().length === 0) {
    firstIdx++;
  }
  const result = SemanticLyrics.syncedOf(out.slice(firstIdx));
  splitBidirectionalWords(result.lines);
  return result;
}