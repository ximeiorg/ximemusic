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

const LOG: Logger = new Logger('EmbLyric');

/** 内嵌歌词原始标签（P4-09）：SYLT/SLT 为二进制帧，其余为纯文本 */
export class EmbeddedTag {
  id: string;
  data: Uint8Array | null;
  text: string | null;

  constructor(id: string, data: Uint8Array | null, text: string | null) {
    this.id = id;
    this.data = data;
    this.text = text;
  }
}

const LYRIC_IDS = ['SYLT', 'SLT', 'USLT', 'ULT'];

function synchsafe(b0: number, b1: number, b2: number, b3: number): number {
  return ((b0 & 0x7f) << 21) | ((b1 & 0x7f) << 14) | ((b2 & 0x7f) << 7) | (b3 & 0x7f);
}

function be32(buf: Uint8Array, pos: number): number {
  return (buf[pos] << 24) | (buf[pos + 1] << 16) | (buf[pos + 2] << 8) | buf[pos + 3];
}

function fourcc(buf: Uint8Array, pos: number): string {
  let s = '';
  for (let i = 0; i < 4; i++) {
    s += String.fromCharCode(buf[pos + i]);
  }
  return s;
}

/** ID3v2 标签遍历：收集歌词帧原始数据 */
function readId3Tags(buf: Uint8Array): EmbeddedTag[] {
  const out: EmbeddedTag[] = [];
  if (buf.length < 10 || buf[0] !== 0x49 || buf[1] !== 0x44 || buf[2] !== 0x33) {
    return out;
  }
  const version = buf[3];
  const size = synchsafe(buf[6], buf[7], buf[8], buf[9]);
  let pos = 10;
  const end = Math.min(10 + size, buf.length);
  // v2.2 帧头 6 字节（3 ID + 3 尺寸）；v2.3/v2.4 帧头 10 字节（4 ID + 4 尺寸 + 2 标志）
  const isV2 = version <= 2;
  const headerLen = isV2 ? 6 : 10;
  const idLen = isV2 ? 3 : 4;
  while (pos + headerLen <= end) {
    let id = '';
    for (let i = 0; i < idLen; i++) {
      id += String.fromCharCode(buf[pos + i]);
    }
    if (id[0] === '\u0000') {
      break;
    }
    let frameSize: number;
    if (version >= 4) {
      frameSize = synchsafe(buf[pos + 4], buf[pos + 5], buf[pos + 6], buf[pos + 7]);
    } else if (isV2) {
      frameSize = (buf[pos + 4] << 16) | (buf[pos + 5] << 8) | buf[pos + 6];
    } else {
      frameSize = be32(buf, pos + 4);
    }
    const dataStart = pos + headerLen;
    if (dataStart + frameSize > buf.length) {
      break;
    }
    if (LYRIC_IDS.indexOf(id) >= 0) {
      out.push(new EmbeddedTag(id, buf.subarray(dataStart, dataStart + frameSize), null));
    }
    pos = dataStart + frameSize;
  }
  return out;
}

/** FLAC Vorbis 注释：取 LYRICS 字段 */
function readFlacTags(buf: Uint8Array): EmbeddedTag[] {
  const out: EmbeddedTag[] = [];
  if (buf.length < 4 || fourcc(buf, 0) !== 'fLaC') {
    return out;
  }
  let pos = 4;
  while (pos + 4 <= buf.length) {
    const header = buf[pos];
    const last = (header & 0x80) !== 0;
    const type = header & 0x7f;
    const length = (buf[pos + 1] << 16) | (buf[pos + 2] << 8) | buf[pos + 3];
    pos += 4;
    if (pos + length > buf.length) {
      break;
    }
    if (type === 4) {
      // Vorbis 注释块：vendor + 注释列表
      let p = pos;
      const vendorLen = be32(buf, p);
      p += 4 + vendorLen;
      const count = be32(buf, p);
      p += 4;
      for (let i = 0; i < count; i++) {
        const cl = be32(buf, p);
        p += 4;
        if (p + cl > buf.length) {
          break;
        }
        const comment = util.TextDecoder.create('utf-8').decodeToString(buf.subarray(p, p + cl));
        p += cl;
        const eq = comment.indexOf('=');
        if (eq > 0 && comment.substring(0, eq).toUpperCase() === 'LYRICS') {
          out.push(new EmbeddedTag('LYRICS', null, comment.substring(eq + 1)));
        }
      }
    }
    pos += length;
    if (last) {
      break;
    }
  }
  return out;
}

/** MP4 ilst ©lyr 文本帧 */
function readMp4Tags(buf: Uint8Array): EmbeddedTag[] {
  const out: EmbeddedTag[] = [];
  scanBoxes(buf, 0, buf.length, false, out);
  return out;
}

function scanBoxes(buf: Uint8Array, start: number, end: number, inIlst: boolean,
  out: EmbeddedTag[]): void {
  let pos = start;
  let guard = 0;
  while (pos + 8 <= end && guard < 512) {
    guard++;
    let size = be32(buf, pos);
    const type = fourcc(buf, pos);
    if (size === 1) {
      // 64 位大小：本移植不涉及超大框
      break;
    }
    if (size < 8) {
      break;
    }
    let contentStart = pos + 8;
    if (type === 'meta') {
      contentStart += 4; // full box 版本/标志
    }
    if (type === '©lyr' && inIlst) {
      const text = decodeIlstData(buf, contentStart, pos + size);
      if (text !== null) {
        out.push(new EmbeddedTag('USLT', null, text));
      }
    } else if (type === 'ilst' || type === 'udta' || type === 'meta') {
      scanBoxes(buf, contentStart, pos + size, inIlst || type === 'ilst', out);
    }
    pos += size;
  }
}

function decodeIlstData(buf: Uint8Array, start: number, end: number): string | null {
  let pos = start;
  while (pos + 8 <= end) {
    const size = be32(buf, pos);
    const type = fourcc(buf, pos);
    if (size < 8) {
      return null;
    }
    if (type === 'data') {
      const encoding = buf[pos + 8 + 1] << 8 | buf[pos + 8 + 2];
      const payload = buf.subarray(pos + 8 + 8, pos + size);
      if (encoding === 1) {
        return util.TextDecoder.create('utf-16le').decodeToString(payload);
      }
      return util.TextDecoder.create('utf-8').decodeToString(payload);
    }
    pos += size;
  }
  return null;
}

/** MP3 采样率（SYLT 帧格式 1 需要）；非 MP3 返回 0 */
export function mp3SampleRate(buf: Uint8Array): number {
  let pos = 0;
  if (buf.length > 10 && fourcc(buf, 0) === 'ID3') {
    pos = 10 + synchsafe(buf[6], buf[7], buf[8], buf[9]);
  }
  if (pos + 4 > buf.length) {
    return 0;
  }
  if (buf[pos] !== 0xff || (buf[pos + 1] & 0xe0) !== 0xe0) {
    return 0;
  }
  const rates = [44100, 48000, 32000, 0];
  const idx = (buf[pos + 2] >> 3) & 0x03;
  if (idx === 3 || idx >= rates.length) {
    return 0;
  }
  return rates[idx];
}

/**
 * 读取文件并提取内嵌歌词标签（P4-09）。
 * 返回顺序：SYLT/SLT 优先由调用方处理；文本标签原样返回。
 */
export class EmbeddedTagInfo {
  tags: EmbeddedTag[];
  sampleRate: number;

  constructor(tags: EmbeddedTag[], sampleRate: number) {
    this.tags = tags;
    this.sampleRate = sampleRate;
  }
}

export function readEmbeddedTags(path: string): EmbeddedTagInfo {
  const empty = new EmbeddedTagInfo([], 0);
  let file: fileIo.File;
  try {
    file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
  } catch (err) {
    LOG.error('open fail: ' + (err as BusinessError).code);
    return empty;
  }
  try {
    const stat = fileIo.statSync(file.fd);
    // 标签在文件头部，截断读取前 16MB 足够；readSync 只收 ArrayBuffer
    const len = Math.min(stat.size, 16777216);
    const ab = new ArrayBuffer(len);
    const n = fileIo.readSync(file.fd, ab);
    const view = new Uint8Array(ab, 0, Math.min(n, len));
    return new EmbeddedTagInfo(readAllTags(view), mp3SampleRate(view));
  } catch (err) {
    const e: BusinessError = err as BusinessError;
    LOG.error('read fail: ' + e.code + ' ' + e.message);
    return empty;
  } finally {
    fileIo.closeSync(file);
  }
}

function readAllTags(buf: Uint8Array): EmbeddedTag[] {
  const out: EmbeddedTag[] = [];
  out.push(...readId3Tags(buf));
  out.push(...readFlacTags(buf));
  out.push(...readMp4Tags(buf));
  return out;
}