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

/** 预设分钟档（对应安卓版 SERVICE_SET_TIMER 预设） */
export const TIMER_PRESETS: number[] = [0, 1, 3, 5, 10, 15, 20, 30, 45, 60, 90];

export type TimerEndListener = () => void;

/**
 * 睡眠定时器（P2-17）：预设档 + 自定义分钟；
 * eos 模式改为「曲终停止」（由播放完成回调触发）；剩余时间查询。
 */
export class SleepTimer {
  private endAtMs: number = 0;
  private eosMode: boolean = false;
  private active: boolean = false;
  private tickerId: number = -1;
  private listener: TimerEndListener | null = null;

  /** 启动定时器；minutes <= 0 视为关闭 */
  start(minutes: number, eos: boolean, listener: TimerEndListener): void {
    this.cancel();
    this.listener = listener;
    this.eosMode = eos;
    if (minutes <= 0) {
      this.active = false;
      return;
    }
    this.active = true;
    if (!eos) {
      this.endAtMs = Date.now() + minutes * 60000;
      this.tickerId = setInterval((): void => {
        if (Date.now() >= this.endAtMs) {
          this.cancel();
          this.active = false;
          if (this.listener !== null) {
            this.listener();
          }
        }
      }, 1000);
    }
  }

  cancel(): void {
    if (this.tickerId >= 0) {
      clearInterval(this.tickerId);
      this.tickerId = -1;
    }
    this.endAtMs = 0;
    this.active = false;
  }

  get isActive(): boolean {
    return this.active;
  }

  get isEosMode(): boolean {
    return this.eosMode;
  }

  get remainingMs(): number {
    if (!this.active || this.eosMode) {
      return -1;
    }
    return Math.max(0, this.endAtMs - Date.now());
  }

  /** 曲终回调：eos 模式触发停止（返回 true 表示应停止播放） */
  onEndOfTrack(): boolean {
    if (this.active && this.eosMode) {
      this.cancel();
      if (this.listener !== null) {
        this.listener();
      }
      return true;
    }
    return false;
  }

  setListener(listener: TimerEndListener | null): void {
    this.listener = listener;
  }
}
