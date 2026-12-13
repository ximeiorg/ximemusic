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

import { Logger } from '../common/Logger';
import { Song } from '../model/LibraryEntities';
import { PlayState, PlayerController } from './PlayerController';
import { Queue } from './Queue';

const LOG: Logger = new Logger('Coordinator');

/** 重复模式（P2-06）：OFF → ALL → ONE 循环 */
export enum RepeatMode {
  Off,
  All,
  One
}

/**
 * 纯决策：曲末后应跳转的索引；-1 表示停止。
 * Off：有下一首才续；All：回绕首位；One：重播当前。
 */
export function computeNextIndex(mode: RepeatMode, index: number, size: number): number {
  if (size <= 0 || index < 0) {
    return -1;
  }
  switch (mode) {
    case RepeatMode.One:
      return index;
    case RepeatMode.All:
      return (index + 1) % size;
    default:
      return index + 1 < size ? index + 1 : -1;
  }
}

/**
 * 播放协调器（P2-05 队列状态机）：
 * 队列 + 播放器联动；曲末自动切下一首，无下一首停止；
 * 上一首/下一首手动切换；空队列停止。
 * 重复/随机模式由 P2-06/07 在此叠加。
 */
export class PlaybackCoordinator {
  private queue: Queue = new Queue();
  private player: PlayerController | null = null;
  private switching: boolean = false;
  private _repeatMode: RepeatMode = RepeatMode.Off;
  private ended: boolean = false;
  private skipCount: number = 0;
  /** 曲终钩子：返回 true 表示已由钩子处理（如睡眠定时器 eos） */
  endedHook: (() => boolean) | null = null;

  attach(player: PlayerController): void {
    this.player = player;
    player.onState((state: PlayState): void => {
      if (state === PlayState.Completed) {
        this.ended = true;
        if (!this.switching) {
          this.onCompleted();
        }
        return;
      }
      if (state === PlayState.Playing) {
        this.ended = false;
      }
    });
  }

  get current(): Song | null {
    return this.queue.current;
  }

  get index(): number {
    return this.queue.index;
  }

  get size(): number {
    return this.queue.size;
  }

  queueRef(): Queue {
    return this.queue;
  }

  /** 从持久化序数恢复重复模式 */
  setRepeatModeFromOrdinal(ordinal: number): void {
    this._repeatMode = ordinal as RepeatMode;
  }

  get repeatMode(): RepeatMode {
    return this._repeatMode;
  }

  set repeatMode(mode: RepeatMode) {
    this._repeatMode = mode;
  }

  /** 是否处于播完状态（P2-08 ended 语义） */
  get isEnded(): boolean {
    return this.ended;
  }

  /** 暂停 */
  async pause(): Promise<void> {
    const player: PlayerController | null = this.player;
    if (player !== null) {
      await player.pause();
    }
  }

  /** 恢复：ended/末曲 stop 态重播当前曲，否则续播（不回绕） */
  async resume(): Promise<void> {
    const player: PlayerController | null = this.player;
    if (player === null) {
      return;
    }
    if (this.ended || player.state === PlayState.Stopped) {
      this.ended = false;
      await this.playCurrent();
      return;
    }
    await player.play();
  }

  /** seek 同时清除 ended 标记（对应 DISCONTINUITY_REASON_SEEK） */
  seekTo(timeMs: number): void {
    this.ended = false;
    const player: PlayerController | null = this.player;
    if (player !== null) {
      player.seek(timeMs);
    }
  }

  /** 设置队列并从 startIndex 播放 */
  async setQueue(songs: Song[], startIndex: number): Promise<void> {
    this.queue.setQueue(songs, startIndex);
    await this.playCurrent();
  }

  private async playCurrent(): Promise<void> {
    const player: PlayerController | null = this.player;
    const song: Song | null = this.queue.current;
    if (player === null || song === null) {
      return;
    }
    this.switching = true;
    try {
      await player.load(song.path);
      await player.play();
      this.skipCount = 0;
    } catch (err) {
      // P2-21 加载/解码失败：自动跳下一首（限一轮）
      this.switching = false;
      LOG.error('load fail, skip: ' + song.path);
      if (this.skipCount < this.queue.size - 1) {
        this.skipCount++;
        await this.playNext();
      } else {
        LOG.error('all tracks failed');
      }
      return;
    } finally {
      this.switching = false;
    }
  }

  /** 下一首；无下一首停止播放 */
  async playNext(): Promise<void> {
    const next: Song | null = this.queue.next();
    if (next === null) {
      await this.stop();
      return;
    }
    await this.playCurrent();
  }

  /** 上一首；越界忽略 */
  async playPrevious(): Promise<void> {
    const prev: Song | null = this.queue.previous();
    if (prev === null) {
      LOG.info('previous ignored at head');
      return;
    }
    await this.playCurrent();
  }

  /** 跳转播放 */
  async jumpTo(index: number): Promise<void> {
    const song: Song | null = this.queue.jumpTo(index);
    if (song === null) {
      return;
    }
    await this.playCurrent();
  }

  async stop(): Promise<void> {
    const player: PlayerController | null = this.player;
    if (player !== null) {
      await player.stop();
    }
  }

  private onCompleted(): void {
    if (this.endedHook !== null && this.endedHook()) {
      return;
    }
    const nextIndex: number = computeNextIndex(this._repeatMode, this.queue.index,
      this.queue.size);
    LOG.info('completed at index ' + this.queue.index + ' mode=' + this._repeatMode +
      ' next=' + nextIndex);
    if (nextIndex < 0) {
      this.stop();
    } else {
      this.jumpTo(nextIndex);
    }
  }
}
