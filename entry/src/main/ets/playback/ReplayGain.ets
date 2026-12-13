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

import { ReplayGainInfo } from '../data/ReplayGainTags';
import { Song } from '../model/LibraryEntities';
import { PreferencesManager, PrefIntKey } from '../data/PreferencesManager';

/** 增益模式（对应安卓版 Mode） */
export enum RgMode {
  None,
  Track,
  Album,
  Smart
}

export interface RgGainResult {
  gain: number;
  kneeThresholdDb: number | null;
}

export function dbToAmpl(db: number): number {
  return Math.pow(10, db / 20);
}

export function amplToDb(ampl: number): number {
  return 20 * Math.log10(ampl);
}

/**
 * 增益计算（P2-29，逐行对标安卓版 calculateGain）：
 * Track/Album 标签互为回退；reduceGain（DRC）时 min(gain, 1/peak)；
 * 增益后峰值超 0dB 且带压缩比时计算 knee 阈值。
 */
export function calculateGain(info: ReplayGainInfo | null, mode: RgMode, rgGain: number,
  reduceGain: boolean, ratio: number | null): RgGainResult | null {
  let tagGainDb: number | null = null;
  if (mode === RgMode.None) {
    tagGainDb = 0;
  } else if (mode === RgMode.Album) {
    const base: number | null = info !== null && info.albumGain !== null
      ? info.albumGain
      : (info !== null ? info.trackGain : null);
    tagGainDb = base !== null ? base + rgGain : null;
  } else {
    const base: number | null = info !== null && info.trackGain !== null
      ? info.trackGain
      : (info !== null ? info.albumGain : null);
    tagGainDb = base !== null ? base + rgGain : null;
  }
  if (mode !== RgMode.None && tagGainDb === null) {
    return null;
  }
  const tagPeak: number = info !== null && mode !== RgMode.None
    ? (mode === RgMode.Track
      ? (info.trackPeak ?? info.albumPeak ?? 1)
      : (info.albumPeak ?? info.trackPeak ?? 1))
    : 1;
  const tagGain: number = dbToAmpl(tagGainDb as number);
  const gain: number = reduceGain
    ? Math.min(tagGain, tagPeak === 0 ? 1 : 1 / tagPeak)
    : tagGain;
  const postGainPeakDb: number = amplToDb(
    (tagPeak === 0 ? 1 : tagPeak) * (gain === 0 ? 0.001 : gain));
  let kneeThresholdDb: number | null = null;
  if (postGainPeakDb > 0 && ratio !== null && ratio !== 1) {
    kneeThresholdDb = postGainPeakDb - postGainPeakDb * ratio / (ratio - 1);
  }
  const result: RgGainResult = { gain: gain, kneeThresholdDb: kneeThresholdDb };
  return result;
}

/** Smart 模式：与前一曲同专辑用 Album，否则 Track */
export function smartModeAt(songs: Song[], index: number): RgMode {
  if (index <= 0 || index >= songs.length) {
    return RgMode.Track;
  }
  const cur: Song = songs[index];
  const prev: Song = songs[index - 1];
  const key = (s: Song): string => `${s.album ?? ''}|${s.albumArtist ?? ''}`;
  return key(cur) === key(prev) ? RgMode.Album : RgMode.Track;
}

/** 偏好换算：rg_rg_gain − 15 为实际叠加 dB（对标安卓版） */
export function rgGainParam(): number {
  return PreferencesManager.getInt(PrefIntKey.RG_RG_GAIN) - 15;
}

/**
 * P2-30 应用（D3 选型 A）：AVPlayer.setLoudnessGain 近似应用；
 * 返回 dB 值（增益后峰值超 0dB 时取负压缩量），null 表示无需调整。
 */
export function loudnessGainDb(gain: number, tagPeak: number): number | null {
  const postPeak: number = (tagPeak === 0 ? 1 : tagPeak) * gain;
  if (postPeak <= 1) {
    return amplToDb(gain) !== 0 ? amplToDb(gain) : null;
  }
  return -amplToDb(postPeak);
}
