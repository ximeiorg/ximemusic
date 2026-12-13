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

import { PreferencesManager, PrefStrKey } from '../data/PreferencesManager';
import { Logger } from '../common/Logger';
import { BusinessError } from '@kit.BasicServicesKit';

const LOG: Logger = new Logger('LastPlayed');

/** JSON 载体接口（ArkTS 禁对象字面量直转类，parse 后逐字段拷贝） */
interface LastPlayedJson {
  paths: string[];
  index: number;
  positionMs: number;
  repeat: number;
  shuffleEnabled: boolean;
  shuffleSeed: number;
  shuffleIndices: number[] | null;
  speed: number;
  ended: boolean;
}

/** 上次播放状态（P2-16） */
export class LastPlayedState {
  paths: string[] = [];
  index: number = -1;
  positionMs: number = 0;
  repeat: number = 0;
  shuffleEnabled: boolean = false;
  shuffleSeed: number = 0;
  shuffleIndices: number[] | null = null;
  speed: number = 1;
  ended: boolean = false;
}

/** 上次播放保存与恢复：JSON 入偏好；恢复前不覆盖（调用方保证先 load 后 save） */
export class LastPlayed {
  static save(state: LastPlayedState): void {
    try {
      const json: string = JSON.stringify(state);
      PreferencesManager.setString(PrefStrKey.LAST_PLAYED, json);
      PreferencesManager.flush();
      LOG.info('last played saved: index=' + state.index + ' paths=' + state.paths.length);
    } catch (err) {
      LOG.error('save last played failed: ' + JSON.stringify(err as BusinessError));
    }
  }

  static load(): LastPlayedState | null {
    const raw: string = PreferencesManager.getString(PrefStrKey.LAST_PLAYED);
    if (raw.length === 0) {
      return null;
    }
    try {
      const parsed: LastPlayedJson = JSON.parse(raw) as LastPlayedJson;
      const state: LastPlayedState = new LastPlayedState();
      state.paths = parsed.paths ?? [];
      state.index = parsed.index ?? -1;
      state.positionMs = parsed.positionMs ?? 0;
      state.repeat = parsed.repeat ?? 0;
      state.shuffleEnabled = parsed.shuffleEnabled ?? false;
      state.shuffleSeed = parsed.shuffleSeed ?? 0;
      state.shuffleIndices = parsed.shuffleIndices ?? null;
      state.speed = parsed.speed ?? 1;
      state.ended = parsed.ended ?? false;
      return state;
    } catch (err) {
      LOG.error('load last played failed: ' + JSON.stringify(err as BusinessError));
      return null;
    }
  }
}
