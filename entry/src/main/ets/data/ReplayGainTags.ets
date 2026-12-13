/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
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

/** ReplayGain 标签信息（dB 增益 + 峰值比例） */
export class ReplayGainInfo {
  trackGain: number | null = null;
  trackPeak: number | null = null;
  albumGain: number | null = null;
  albumPeak: number | null = null;
}

const R128_OFFSET: number = 5;

/**
 * ReplayGain 标签解析（P2-28）：
 * ID3 TXXX/R128、RVA2/XRV/XRVA、RVAD/RVA、RGAD/RGA；FLAC Vorbis 注释 REPLAYGAIN_ 前缀与 R128_ 前缀。
 * LAME 与 iTunNORM 无鸿蒙侧消费路径，不移植（计划已记偏差）。
 */
export function parseReplayGainTags(bytes: Uint8Array, mime: string): ReplayGainInfo | null {
  if (bytes.length > 4 && bytes[0] === 0x66 && bytes[1] === 0x6C && bytes[2] === 0x61 &&
    bytes[3] === 0x63) {
    return parseVorbis(bytes);
  }
  if (mime === 'audio/flac' || (bytes.length > 4 && bytes[0] === 0x66 && bytes[1] === 0x6C)) {
    const vorbis: ReplayGainInfo | null = parseVorbis(bytes);
    if (vorbis !== null) {
      return vorbis;
    }
  }
  if (bytes.length > 10 && bytes[0] === 0x49 && bytes[1] === 0x44 && bytes[2] === 0x33) {
    return parseId3(bytes);
  }
  return null;
}

function parseId3(bytes: Uint8Array): ReplayGainInfo | null {
  const info: ReplayGainInfo = new ReplayGainInfo();
  const version: number = bytes[3];
  let tagSize: number = 0;
  tagSize = (bytes[6] << 21) | (bytes[7] << 14) | (bytes[8] << 7) | bytes[9];
  const end: number = Math.min(10 + tagSize, bytes.length);
  let pos: number = 10;
  let filled: number = 0;
  while (pos + 10 <= end) {
    const id: string = String.fromCharCode(bytes[pos], bytes[pos + 1], bytes[pos + 2], bytes[pos + 3]);
    if (id[0] === '\0' || id === '\0\0\0') {
      break;
    }
    let size: number = 0;
    if (version === 4) {
      size = (bytes[pos + 4] << 21) | (bytes[pos + 5] << 14) | (bytes[pos + 6] << 7) | bytes[pos + 7];
    } else if (version === 2) {
      size = (bytes[pos + 4] << 16) | (bytes[pos + 5] << 8) | bytes[pos + 6];
    } else {
      size = (bytes[pos + 4] << 24) | (bytes[pos + 5] << 16) | (bytes[pos + 6] << 8) | bytes[pos + 7];
    }
    const dataStart: number = pos + (version === 2 ? 7 : 10);
    const dataEnd: number = Math.min(dataStart + size, bytes.length);
    filled += applyFrame(info, id, bytes, dataStart, dataEnd);
    pos = dataStart + size + (version === 4 ? 0 : 0);
    pos = dataStart + size;
  }
  return filled > 0 ? info : null;
}

function applyFrame(info: ReplayGainInfo, id: string, bytes: Uint8Array,
  start: number, end: number): number {
  const data: Uint8Array = bytes.subarray(start, end);
  if (id === 'TXXX') {
    return applyTxxx(info, data);
  }
  if (id === 'RVA2' || id === 'XRV' || id === 'XRVA') {
    return applyRva2(info, data);
  }
  if (id === 'RVAD' || id === 'RVA') {
    return applyRvad(info, data);
  }
  if (id === 'RGAD' || id === 'RGA') {
    return applyRgad(info, data);
  }
  return 0;
}

function applyTxxx(info: ReplayGainInfo, data: Uint8Array): number {
  if (data.length < 2) {
    return 0;
  }
  const enc: number = data[0];
  let i: number = 1;
  const descEnd: number = findTextEnd(data, i, enc);
  if (descEnd < 0) {
    return 0;
  }
  const desc: string = decodeText(data, i, descEnd, enc);
  const valueStep: number = enc === 1 || enc === 2 ? 2 : 1;
  const value: string = decodeText(data, descEnd + valueStep, data.length, enc);
  const name: string = desc.toUpperCase();
  if (name === 'REPLAYGAIN_TRACK_GAIN') {
    info.trackGain = Number(value);
    return 1;
  }
  if (name === 'REPLAYGAIN_ALBUM_GAIN') {
    info.albumGain = Number(value);
    return 1;
  }
  if (name === 'REPLAYGAIN_TRACK_PEAK') {
    info.trackPeak = Number(value);
    return 1;
  }
  if (name === 'REPLAYGAIN_ALBUM_PEAK') {
    info.albumPeak = Number(value);
    return 1;
  }
  if (name === 'R128_TRACK_GAIN') {
    info.trackGain = Number(value) / 256 + R128_OFFSET;
    return 1;
  }
  if (name === 'R128_ALBUM_GAIN') {
    info.albumGain = Number(value) / 256 + R128_OFFSET;
    return 1;
  }
  return 0;
}

function applyRva2(info: ReplayGainInfo, data: Uint8Array): number {
  // 标识串 NUL 结束 → 每通道：类型字节 + 2B 音量(/512) + 1B 峰值位数 + 峰值字节(/32768)
  let pos: number = 0;
  while (pos < data.length && data[pos] !== 0) {
    pos++;
  }
  pos++;
  let filled: number = 0;
  while (pos + 4 <= data.length) {
    pos++; // 通道类型
    const vol: number = readShortBe(data, pos) / 512;
    pos += 2;
    const peakBits: number = data[pos];
    pos++;
    const peakBytes: number = Math.ceil(peakBits / 8);
    if (info.trackGain === null && info.trackPeak === null) {
      info.trackGain = vol;
      if (peakBytes > 0 && pos + peakBytes <= data.length) {
        const peak: number = readUnsignedBe(data, pos, peakBytes) / 32768;
        if (peak !== 0) {
          info.trackPeak = peak;
        }
      }
      filled = 1;
    }
    pos += peakBytes;
  }
  return filled;
}

function applyRvad(info: ReplayGainInfo, data: Uint8Array): number {
  if (data.length < 3) {
    return 0;
  }
  const signs: number = data[0];
  const signFR: boolean = (signs & 1) === 0;
  const bitLen: number = data[1];
  const len: number = Math.ceil(bitLen / 8);
  let pos: number = 2;
  const frVol: number = adjustVolume(data, pos, len, signFR);
  pos += len;
  if (pos + len > data.length) {
    return 0;
  }
  const flVol: number = adjustVolume(data, pos, len, ((signs >> 1) & 1) === 0);
  pos += len;
  info.trackGain = (frVol + flVol) / 2;
  if (pos + 2 * len <= data.length) {
    const peakFR: number = readUnsignedBe(data, pos, len) / 32768;
    if (peakFR !== 0) {
      info.trackPeak = peakFR;
    }
  }
  return 1;
}

function applyRgad(info: ReplayGainInfo, data: Uint8Array): number {
  if (data.length < 10) {
    return 0;
  }
  info.trackPeak = readFloatBe(data, 0);
  const field1: number = readShortBe(data, 4);
  const sign: number = (field1 & 0x200) !== 0 ? -1 : 1;
  info.trackGain = ((field1 & 0x1ff) * sign) / 10;
  return 1;
}

function adjustVolume(data: Uint8Array, pos: number, len: number, sign: boolean): number {
  // 二进制补码大端整数 → /256 → 20*log10((v+255)/255)；-255 特殊值 -96dB
  let value: number = 0;
  for (let i: number = 0; i < len; i++) {
    value = value * 256 + data[pos + i];
  }
  if (sign) {
    value = -value;
  }
  value = Math.trunc(value / 256);
  if (value === -255) {
    return -96;
  }
  return 20 * Math.log((value + 255) / 255) / Math.log(10);
}

function parseVorbis(bytes: Uint8Array): ReplayGainInfo | null {
  if (bytes.length < 8) {
    return null;
  }
  let pos: number = 4;
  const info: ReplayGainInfo = new ReplayGainInfo();
  let filled: number = 0;
  while (pos + 4 <= bytes.length) {
    const blockType: number = bytes[pos] & 0x7f;
    const isLast: boolean = (bytes[pos] & 0x80) !== 0;
    const blockLen: number =
      (bytes[pos + 1] << 16) | (bytes[pos + 2] << 8) | bytes[pos + 3];
    pos += 4;
    if (blockType === 4) {
      filled = parseCommentBlock(info, bytes, pos, blockLen) + filled;
    }
    pos += blockLen;
    if (isLast) {
      break;
    }
  }
  return filled > 0 ? info : null;
}

function parseCommentBlock(info: ReplayGainInfo, bytes: Uint8Array,
  pos: number, blockLen: number): number {
  const end: number = Math.min(pos + blockLen, bytes.length);
  let cursor: number = pos;
  const vendorLen: number = readIntLe(bytes, cursor);
  cursor += 4 + vendorLen;
  const count: number = readIntLe(bytes, cursor);
  cursor += 4;
  let filled: number = 0;
  for (let i: number = 0; i < count && cursor + 4 <= end; i++) {
    const len: number = readIntLe(bytes, cursor);
    cursor += 4;
    const text: string = decodeUtf8(bytes, cursor, cursor + len);
    cursor += len;
    const eq: number = text.indexOf('=');
    if (eq <= 0) {
      continue;
    }
    const name: string = text.substring(0, eq).toUpperCase();
    const value: string = text.substring(eq + 1);
    if (name === 'REPLAYGAIN_TRACK_GAIN') {
      info.trackGain = Number(value);
      filled++;
    } else if (name === 'REPLAYGAIN_ALBUM_GAIN') {
      info.albumGain = Number(value);
      filled++;
    } else if (name === 'REPLAYGAIN_TRACK_PEAK') {
      info.trackPeak = Number(value);
      filled++;
    } else if (name === 'REPLAYGAIN_ALBUM_PEAK') {
      info.albumPeak = Number(value);
      filled++;
    } else if (name === 'R128_TRACK_GAIN') {
      info.trackGain = Number(value) / 256 + R128_OFFSET;
      filled++;
    } else if (name === 'R128_ALBUM_GAIN') {
      info.albumGain = Number(value) / 256 + R128_OFFSET;
      filled++;
    }
  }
  return filled;
}

function findTextEnd(data: Uint8Array, start: number, enc: number): number {
  const step: number = enc === 1 || enc === 2 ? 2 : 1;
  for (let i: number = start; i + step <= data.length; i += step) {
    if (enc === 1 || enc === 2) {
      if (data[i] === 0 && data[i + 1] === 0) {
        return i;
      }
    } else if (data[i] === 0) {
      return i;
    }
  }
  return -1;
}

function decodeText(data: Uint8Array, start: number, end: number, enc: number): string {
  if (enc === 3) {
    return decodeUtf8(data, start, end);
  }
  if (enc === 1 || enc === 2) {
    let offset: number = start;
    if (enc === 1 && offset + 1 < end) {
      offset += 2; // 跳过 BOM
    }
    let text: string = '';
    for (let i: number = offset; i + 1 < end; i += 2) {
      const unit: number = enc === 1
        ? data[i] | (data[i + 1] << 8) : (data[i] << 8) | data[i + 1];
      text += String.fromCharCode(unit);
    }
    return text;
  }
  let text: string = '';
  for (let i: number = start; i < end; i++) {
    text += String.fromCharCode(data[i]);
  }
  return text;
}

function decodeUtf8(data: Uint8Array, start: number, end: number): string {
  let text: string = '';
  let i: number = start;
  while (i < end) {
    const b: number = data[i];
    if (b < 0x80) {
      text += String.fromCharCode(b);
      i++;
    } else if (b >= 0xC0) {
      const extra: number = b >= 0xF0 ? 3 : (b >= 0xE0 ? 2 : 1);
      let unit: number = b & (0xFF >> (extra + 1));
      for (let k: number = 1; k <= extra && i + k < end; k++) {
        unit = (unit << 6) | (data[i + k] & 0x3F);
      }
      text += String.fromCharCode(unit);
      i += extra + 1;
    } else {
      i++;
    }
  }
  return text;
}

function readShortBe(data: Uint8Array, pos: number): number {
  const raw: number = (data[pos] << 8) | data[pos + 1];
  return raw >= 0x8000 ? raw - 0x10000 : raw;
}

function readUnsignedBe(data: Uint8Array, pos: number, len: number): number {
  let value: number = 0;
  for (let i: number = 0; i < len; i++) {
    value = value * 256 + data[pos + i];
  }
  return value;
}

function readFloatBe(data: Uint8Array, pos: number): number {
  const view: DataView = new DataView(data.buffer, data.byteOffset + pos, 4);
  return view.getFloat32(0, false);
}

function readIntLe(data: Uint8Array, pos: number): number {
  return data[pos] | (data[pos + 1] << 8) | (data[pos + 2] << 16) | (data[pos + 3] << 24);
}
