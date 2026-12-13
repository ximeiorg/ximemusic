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

/** 文件头解析结果（P3-28：采样率/声道/位深） */
export class AudioHeaderInfo {
  sampleRate: number = 0;
  channels: number = 0;
  bitDepth: number = 0;
}

function readU16(buf: Uint8Array, offset: number): number {
  if (offset + 2 > buf.length) {
    return 0;
  }
  return buf[offset] | (buf[offset + 1] << 8);
}

function readU32(buf: Uint8Array, offset: number): number {
  if (offset + 4 > buf.length) {
    return 0;
  }
  return (buf[offset] | (buf[offset + 1] << 8) |
    (buf[offset + 2] << 16)) + buf[offset + 3] * 16777216;
}

/**
 * WAV 头解析：RIFF/WAVE + fmt 块（PCM/IEEE float 均取声道/采样率/位深）。
 */
export function parseWavHeader(buf: Uint8Array): AudioHeaderInfo | null {
  if (buf.length < 12) {
    return null;
  }
  const riff: string = String.fromCharCode(buf[0], buf[1], buf[2], buf[3]);
  const wave: string = String.fromCharCode(buf[8], buf[9], buf[10], buf[11]);
  if (riff !== 'RIFF' || wave !== 'WAVE') {
    return null;
  }
  let pos: number = 12;
  while (pos + 8 <= buf.length) {
    const id: string = String.fromCharCode(buf[pos], buf[pos + 1], buf[pos + 2], buf[pos + 3]);
    const size: number = readU32(buf, pos + 4);
    if (id === 'fmt ') {
      if (size >= 16 && pos + 8 + 16 <= buf.length) {
        const info: AudioHeaderInfo = new AudioHeaderInfo();
        info.channels = readU16(buf, pos + 10);
        info.sampleRate = readU32(buf, pos + 12);
        info.bitDepth = readU16(buf, pos + 22);
        return info;
      }
      return null;
    }
    pos += 8 + size + (size % 2);
  }
  return null;
}

/** 从 buf[offset] 起读 count 位无符号整数（大端） */
function readBits(buf: Uint8Array, offsetBits: number, count: number): number {
  let value: number = 0;
  for (let i = 0; i < count; i++) {
    const bitPos: number = offsetBits + i;
    const byteIndex: number = (bitPos - (bitPos % 8)) / 8;
    if (byteIndex >= buf.length) {
      return 0;
    }
    const bit: number = (buf[byteIndex] >> (7 - (bitPos % 8))) & 1;
    value = value * 2 + bit;
  }
  return value;
}

/**
 * FLAC 头解析：fLaC 魔数 + 首个元数据块为 STREAMINFO（type 0）时取
 * 采样率/声道/位深（20/3/5 位打包字段）。
 */
export function parseFlacHeader(buf: Uint8Array): AudioHeaderInfo | null {
  if (buf.length < 8) {
    return null;
  }
  const magic: string = String.fromCharCode(buf[0], buf[1], buf[2], buf[3]);
  if (magic !== 'fLaC') {
    return null;
  }
  const blockType: number = buf[4] & 0x7f;
  if (blockType !== 0) {
    return null;
  }
  // STREAMINFO 数据自偏移 8 开始：minBlock(16) maxBlock(16) minFrame(24) maxFrame(24) 后接打包字段
  const dataBits: number = 8 * 8;
  const info: AudioHeaderInfo = new AudioHeaderInfo();
  info.sampleRate = readBits(buf, 4 * 8 + dataBits, 20);
  info.channels = readBits(buf, 4 * 8 + dataBits + 20, 3);
  info.bitDepth = readBits(buf, 4 * 8 + dataBits + 23, 5);
  return info;
}