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
 * 自研标签解析（P1-10，D2-A 决策）：补齐平台提取器不给出的字段。
 * 覆盖 ID3v2.2/2.3/2.4（mp3）、FLAC Vorbis Comments、MP4 ilst/嵌套 data 原子；
 * wav 无标签字段，返回全 null。纯字节算法，不依赖平台 API。
 * 布局均经真机样本 hexdump 核对（ffmpeg 生成）。
 */

/** 自解析标签结果 */
export class ParsedTags {
  trackNumber: number | null = null;
  discNumber: number | null = null;
  year: number | null = null;
  releaseDate: string | null = null;
  hasCover: boolean = false;
}

function readU32be(b: Uint8Array, off: number): number {
  return b[off] * 16777216 + b[off + 1] * 65536 + b[off + 2] * 256 + b[off + 3];
}

function readU32le(b: Uint8Array, off: number): number {
  return b[off] + b[off + 1] * 256 + b[off + 2] * 65536 + b[off + 3] * 16777216;
}

function read24be(b: Uint8Array, off: number): number {
  return b[off] * 65536 + b[off + 1] * 256 + b[off + 2];
}

function read16be(b: Uint8Array, off: number): number {
  return b[off] * 256 + b[off + 1];
}

function readSynchsafe(b: Uint8Array, off: number): number {
  return (b[off] & 0x7f) * 2097152 + (b[off + 1] & 0x7f) * 16384
    + (b[off + 2] & 0x7f) * 128 + (b[off + 3] & 0x7f);
}

function readType(b: Uint8Array, off: number, len: number = 4): string {
  let s: string = '';
  for (let i: number = 0; i < len; i++) {
    s += String.fromCharCode(b[off + i]);
  }
  return s;
}

/** 去掉 0x00 字节后按 latin1 解码：对 UTF-8/UTF-16(LE/BE) 中的 ASCII 内容均有效 */
function asciiOf(b: Uint8Array): string {
  let s: string = '';
  for (let i: number = 0; i < b.length; i++) {
    if (b[i] !== 0) {
      s += String.fromCharCode(b[i]);
    }
  }
  return s;
}

/** 取字符串开头的整数（"3/12" → 3） */
function leadingInt(s: string): number | null {
  let i: number = 0;
  while (i < s.length && s[i] >= '0' && s[i] <= '9') {
    i++;
  }
  if (i === 0) {
    return null;
  }
  return Number(s.substring(0, i));
}

/** 从日期串取四位年份（"2021-05-06" → 2021） */
function yearOfDate(s: string): number | null {
  let digits: string = '';
  for (let i: number = 0; i < s.length && digits.length < 4; i++) {
    if (s[i] >= '0' && s[i] <= '9') {
      digits += s[i];
    } else if (digits.length > 0) {
      break;
    }
  }
  if (digits.length !== 4) {
    return null;
  }
  return Number(digits);
}

// ---------------- ID3v2 ----------------

function handleId3Frame(ver: number, id: string, payload: Uint8Array, out: ParsedTags): void {
  if (id === 'APIC') {
    out.hasCover = true;
    return;
  }
  if (ver === 2) {
    // v2.2 仅支持曲目的 TRK（其余帧布局差异大且罕见）
    if (id === 'TRK') {
      out.trackNumber = leadingInt(asciiOf(payload));
    }
    return;
  }
  if (ver === 3) {
    if (id === 'TRCK') {
      out.trackNumber = leadingInt(asciiOf(payload));
    } else if (id === 'TYER') {
      out.year = leadingInt(asciiOf(payload));
    } else if (id === 'TPOS') {
      out.discNumber = leadingInt(asciiOf(payload));
    } else if (id === 'TXXX') {
      // TXXX: [enc][desc]\0[value]；仅处理单字节编码（desc/value 为 ASCII）
      if (payload[0] === 0 || payload[0] === 3) {
        let i: number = 1;
        while (i < payload.length && payload[i] !== 0) {
          i++;
        }
        const desc: string = asciiOf(payload.subarray(1, i));
        if (desc === 'discnumber') {
          out.discNumber = leadingInt(asciiOf(payload.subarray(i + 1)));
        }
      }
    }
    return;
  }
  // v2.4
  if (id === 'TRCK') {
    out.trackNumber = leadingInt(asciiOf(payload));
  } else if (id === 'TPOS') {
    out.discNumber = leadingInt(asciiOf(payload));
  } else if (id === 'TDRC') {
    const s: string = asciiOf(payload);
    out.releaseDate = s;
    out.year = yearOfDate(s);
  } else if (id === 'TXXX') {
    if (payload[0] === 0 || payload[0] === 3) {
      let i: number = 1;
      while (i < payload.length && payload[i] !== 0) {
        i++;
      }
      const desc: string = asciiOf(payload.subarray(1, i));
      if (desc === 'discnumber') {
        out.discNumber = leadingInt(asciiOf(payload.subarray(i + 1)));
      }
    }
  }
}

function parseId3(b: Uint8Array): ParsedTags | null {
  const out: ParsedTags = new ParsedTags();
  if (b.length < 10 || readType(b, 0, 3) !== 'ID3') {
    return null;
  }
  const ver: number = b[3];
  if (ver !== 2 && ver !== 3 && ver !== 4) {
    return null;
  }
  const tagSize: number = readSynchsafe(b, 6);
  let off: number = 10;
  const end: number = Math.min(10 + tagSize, b.length);
  while (off < end) {
    const hdr: number = ver === 2 ? 6 : 10;
    if (off + hdr > end) {
      break;
    }
    const id: string = ver === 2 ? readType(b, off).substring(0, 3) : readType(b, off);
    if (id.charCodeAt(0) === 0) {
      break;
    }
    let size: number;
    if (ver === 2) {
      size = b[off + 3] * 65536 + b[off + 4] * 256 + b[off + 5];
    } else if (ver === 4) {
      size = readSynchsafe(b, off + 4);
    } else {
      size = readU32be(b, off + 4);
    }
    const payload: Uint8Array = b.subarray(off + hdr, Math.min(off + hdr + size, b.length));
    handleId3Frame(ver, id, payload, out);
    off += hdr + size;
  }
  return out;
}

// ---------------- FLAC ----------------

function parseVorbisComments(b: Uint8Array, out: ParsedTags): void {
  let bo: number = 0;
  if (b.length < 8) {
    return;
  }
  const vendorLen: number = readU32le(b, bo);
  bo += 4 + vendorLen;
  if (bo + 4 > b.length) {
    return;
  }
  const count: number = readU32le(b, bo);
  bo += 4;
  for (let i: number = 0; i < count; i++) {
    if (bo + 4 > b.length) {
      break;
    }
    const cl: number = readU32le(b, bo);
    bo += 4;
    const kv: string = asciiOf(b.subarray(bo, Math.min(bo + cl, b.length)));
    bo += cl;
    const eq: number = kv.indexOf('=');
    if (eq <= 0) {
      continue;
    }
    const key: string = kv.substring(0, eq).toUpperCase();
    const value: string = kv.substring(eq + 1);
    if (key === 'TRACKNUMBER') {
      out.trackNumber = leadingInt(value);
    } else if (key === 'DISCNUMBER') {
      out.discNumber = leadingInt(value);
    } else if (key === 'DATE') {
      out.releaseDate = value;
      out.year = yearOfDate(value);
    } else if (key === 'YEAR') {
      out.year = leadingInt(value);
    } else if (key === 'METADATA_BLOCK_PICTURE') {
      out.hasCover = true;
    }
  }
}

function parseFlac(b: Uint8Array): ParsedTags | null {
  const out: ParsedTags = new ParsedTags();
  if (b.length < 8 || readType(b, 0) !== 'fLaC') {
    return null;
  }
  let off: number = 4;
  while (off + 4 <= b.length) {
    const bt: number = b[off];
    const last: boolean = (bt & 0x80) !== 0;
    const type: number = bt & 0x7f;
    const len: number = read24be(b, off + 1);
    if (type === 4) {
      parseVorbisComments(b.subarray(off + 4, Math.min(off + 4 + len, b.length)), out);
    }
    off += 4 + len;
    if (last) {
      break;
    }
  }
  return out;
}

// ---------------- MP4 ----------------

/** 嵌套 data 原子体：[type][locale 4B][value...] */
function dataBodyOf(parent: Uint8Array): Uint8Array | null {
  if (parent.length < 8 || readType(parent, 4) !== 'data') {
    return null;
  }
  const sz: number = readU32be(parent, 0);
  if (sz < 8 || sz > parent.length) {
    return null;
  }
  return parent.subarray(8, sz);
}

/** trkn/disk：值区布局经真机样本核对（ffmpeg：body[10..11]/[12..13] 两字节 BE；
 *  QuickTime 风格回退 body[5]/[6] 单字节） */
function parseTrknDisk(body: Uint8Array, out: ParsedTags, isTrack: boolean): void {
  const data: Uint8Array | null = dataBodyOf(body);
  if (data === null || data.length < 7) {
    return;
  }
  let v1: number = read16be(data, 10);
  if (v1 === 0) {
    v1 = data[5];
  }
  if (isTrack) {
    out.trackNumber = v1;
  } else {
    out.discNumber = v1;
  }
}

function scanMp4(buf: Uint8Array, depth: number, out: ParsedTags): void {
  if (depth > 6) {
    return;
  }
  let off: number = 0;
  while (off + 8 <= buf.length) {
    const sz: number = readU32be(buf, off);
    if (sz < 8 || off + sz > buf.length) {
      return;
    }
    const ty: string = readType(buf, off + 4);
    const body: Uint8Array = buf.subarray(off + 8, off + sz);
    if (ty === 'trkn') {
      parseTrknDisk(body, out, true);
    } else if (ty === 'disk') {
      parseTrknDisk(body, out, false);
    } else if (ty === 'covr') {
      out.hasCover = true;
    } else if (ty === '©day') {
      const data: Uint8Array | null = dataBodyOf(body);
      // data 体布局（真机样本核对）：[type u32be][locale 4B][value]，type=1 为 UTF8
      if (data !== null && data.length > 8 && readU32be(data, 0) === 1) {
        const s: string = asciiOf(data.subarray(8));
        out.releaseDate = s;
        out.year = yearOfDate(s);
      }
    } else if (ty === 'moov' || ty === 'udta' || ty === 'ilst') {
      scanMp4(body, depth + 1, out);
    } else if (ty === 'meta') {
      // meta 原子头后带 4 字节 version/flags
      scanMp4(buf.subarray(off + 12, off + sz), depth + 1, out);
    }
    off += sz;
  }
}

function parseMp4(b: Uint8Array): ParsedTags {
  const out: ParsedTags = new ParsedTags();
  if (b.length < 16) {
    return out;
  }
  scanMp4(b, 0, out);
  return out;
}

/** 按文件魔数分派解析；不识别的格式返回全 null（wav 等） */
export function parseTags(b: Uint8Array): ParsedTags {
  if (b.length >= 3 && readType(b, 0, 3) === 'ID3') {
    const id3: ParsedTags | null = parseId3(b);
    if (id3 !== null) {
      return id3;
    }
  }
  if (b.length >= 4 && readType(b, 0) === 'fLaC') {
    const flac: ParsedTags | null = parseFlac(b);
    if (flac !== null) {
      return flac;
    }
  }
  if (b.length >= 12 && readType(b, 4) === 'ftyp') {
    return parseMp4(b);
  }
  return new ParsedTags();
}
