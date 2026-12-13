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

/** 音质分级（对应安卓版 AudioQuality） */
export enum AudioQuality {
  LOSSY,
  CD,
  HQ,
  HD,
  HIRES
}

/** 有损 MIME（用于 isLossless 判定） */
export const LOSSY_MIMES: string[] = [
  'audio/mpeg', 'audio/aac', 'audio/ogg', 'audio/opus', 'audio/mp4', 'audio/amr'
];

/** 曲目格式信息（P2-23）：采样率/位深/声道/编码/码率/时长 */
export class TrackFormatInfo {
  sampleRate: number | null = null;
  bitDepth: number | null = null;
  channels: number | null = null;
  codec: string | null = null;
  bitrate: number | null = null;
  durationMs: number | null = null;
  mimeType: string | null = null;
}

/** 音质分级规则（逐行对标 determineQualityTier） */
export function determineQualityTier(info: TrackFormatInfo): AudioQuality {
  const isLossless: boolean = info.mimeType === null
    || LOSSY_MIMES.indexOf(info.mimeType) < 0;
  if (!isLossless) {
    return AudioQuality.LOSSY;
  }
  if (info.bitDepth !== null && info.sampleRate !== null &&
    info.bitDepth >= 24 && info.sampleRate >= 88200) {
    return AudioQuality.HIRES;
  }
  if (info.bitDepth !== null && info.sampleRate !== null &&
    (info.bitDepth > 16 || info.sampleRate > 48000)) {
    return AudioQuality.HD;
  }
  if (info.bitDepth !== null && info.sampleRate !== null &&
    info.bitDepth === 16 && info.sampleRate === 44100) {
    return AudioQuality.CD;
  }
  return AudioQuality.HQ;
}

export function qualityNameOf(quality: AudioQuality): string {
  switch (quality) {
    case AudioQuality.HIRES:
      return 'HI-RES';
    case AudioQuality.HD:
      return 'HD';
    case AudioQuality.CD:
      return 'CD';
    case AudioQuality.HQ:
      return 'HQ';
    default:
      return 'LOSSY';
  }
}

/** 曲目描述文本（P2-23 getTrackDescription 的鸿蒙化简版） */
export function trackDescription(info: TrackFormatInfo): string {
  const parts: string[] = [];
  if (info.sampleRate !== null) {
    parts.push(`${(info.sampleRate / 1000).toFixed(1)} kHz`);
  }
  if (info.bitDepth !== null) {
    parts.push(`${info.bitDepth} bit`);
  }
  if (info.channels !== null) {
    parts.push(`${info.channels} ch`);
  }
  if (info.codec !== null) {
    parts.push(info.codec);
  }
  if (info.bitrate !== null) {
    parts.push(`${Math.round(info.bitrate / 1000)} kbps`);
  }
  if (info.durationMs !== null) {
    const totalSec: number = Math.floor(info.durationMs / 1000);
    const min: number = Math.floor(totalSec / 60);
    const sec: number = totalSec % 60;
    parts.push(`${min}:${sec < 10 ? '0' : ''}${sec}`);
  }
  return parts.join(' / ');
}

/** 信号链三段文本（P2-25）：文件格式 → 渲染格式 → 输出设备 */
export function signalChainText(fileFormat: TrackFormatInfo, renderFormat: string,
  deviceName: string): string {
  return `${trackDescription(fileFormat)} → ${renderFormat} → ${deviceName}`;
}
