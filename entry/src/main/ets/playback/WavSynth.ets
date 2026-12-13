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

/**
 * 纯算法：合成 16bit 单声道 PCM WAV 字节（测试/自测用真音频源）。
 * 布局：RIFF/WAVE 头 + fmt(16) + data；样本为 440Hz 正弦。
 */
export function wavBytes(seconds: number, freqHz: number, sampleRate: number): ArrayBuffer {
  const sampleCount: number = Math.floor(seconds * sampleRate);
  const dataSize: number = sampleCount * 2;
  const buffer: ArrayBuffer = new ArrayBuffer(44 + dataSize);
  const view: DataView = new DataView(buffer);
  const writeAscii = (offset: number, text: string): void => {
    for (let i: number = 0; i < text.length; i++) {
      view.setUint8(offset + i, text.charCodeAt(i));
    }
  };
  writeAscii(0, 'RIFF');
  view.setUint32(4, 36 + dataSize, true);
  writeAscii(8, 'WAVE');
  writeAscii(12, 'fmt ');
  view.setUint32(16, 16, true);
  view.setUint16(20, 1, true); // PCM
  view.setUint16(22, 1, true); // mono
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 2, true);
  view.setUint16(32, 2, true);
  view.setUint16(34, 16, true);
  writeAscii(36, 'data');
  view.setUint32(40, dataSize, true);
  for (let i: number = 0; i < sampleCount; i++) {
    const value: number = Math.round(Math.sin(2 * Math.PI * freqHz * i / sampleRate) * 12000);
    view.setInt16(44 + i * 2, value, true);
  }
  return buffer;
}
