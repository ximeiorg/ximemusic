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

import { media } from '@kit.MediaKit';
import { fileIo } from '@kit.CoreFileKit';
import { TrackFormatInfo } from './AudioFormatInfo';
import { parseWavHeader, parseFlacHeader, AudioHeaderInfo } from '../data/AudioHeader';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('Player');

/** 统一播放状态（对应 AVPlayer 状态机 + 应用层语义） */
export enum PlayState {
  Idle,
  Initialized,
  Prepared,
  Playing,
  Paused,
  Completed,
  Stopped,
  Released,
  Error
}

export function playStateOf(avState: string): PlayState {
  switch (avState) {
    case 'initialized':
      return PlayState.Initialized;
    case 'prepared':
      return PlayState.Prepared;
    case 'playing':
      return PlayState.Playing;
    case 'paused':
      return PlayState.Paused;
    case 'completed':
      return PlayState.Completed;
    case 'stopped':
      return PlayState.Stopped;
    case 'released':
      return PlayState.Released;
    case 'error':
      return PlayState.Error;
    default:
      return PlayState.Idle;
  }
}

export type StateListener = (state: PlayState, path: string) => void;
export type TimeListener = (timeMs: number) => void;

/**
 * 播放控制器（P2-01/02/03）：单实例 AVPlayer 封装。
 * 源走 fdSrc（沙箱路径 fd）；状态/进度统一对外；
 * 属性设置按状态约束（play 仅 prepared/paused/completed）。
 */
export class PlayerController {
  private static instance: PlayerController | null = null;
  private player: media.AVPlayer | null = null;
  private fd: fileIo.File | null = null;
  private _state: PlayState = PlayState.Idle;
  private _path: string = '';
  private _timeMs: number = 0;
  private _durationMs: number = 0;
  private stateListeners: StateListener[] = [];
  private timeListeners: TimeListener[] = [];
  /** P3-28 当前曲目格式信息（prepared 后采集） */
  private _format: TrackFormatInfo | null = null;
  private formatListeners: Array<() => void> = [];

  static async create(): Promise<PlayerController> {
    if (PlayerController.instance !== null) {
      return PlayerController.instance;
    }
    const controller: PlayerController = new PlayerController();
    const player: media.AVPlayer = await media.createAVPlayer();
    controller.player = player;
    player.on('stateChange', (state: string): void => {
      controller.setState(playStateOf(state));
    });
    player.on('timeUpdate', (timeMs: number): void => {
      controller._timeMs = timeMs;
      for (const listener of controller.timeListeners) {
        listener(timeMs);
      }
    });
    player.on('endOfStream', (): void => {
      LOG.info('endOfStream at ' + controller._path);
    });
    player.on('error', (err: BusinessError): void => {
      LOG.error('player error code=' + err.code + ' msg=' + err.message);
      controller.setState(PlayState.Error);
    });
    PlayerController.instance = controller;
    return controller;
  }

  private setState(state: PlayState): void {
    if (this._state === state) {
      return;
    }
    this._state = state;
    this._durationMs = this.player !== null ? this.player.duration : 0;
    if (state === PlayState.Prepared) {
      this.collectFormat();
    }
    LOG.info('state ' + state + ' path=' + this._path);
    for (const listener of this.stateListeners) {
      listener(state, this._path);
    }
  }

  /** P3-28 格式信息读取 */
  get formatInfo(): TrackFormatInfo | null {
    return this._format;
  }

  /** P3-28 格式采集完成通知 */
  addFormatListener(listener: () => void): void {
    this.formatListeners.push(listener);
  }

  /** P3-28 prepared 后采集：轨道描述（编码/码率/声道/采样率）+ 文件头（位深） */
  private async collectFormat(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    const info: TrackFormatInfo = new TrackFormatInfo();
    try {
      const descs: Array<media.MediaDescription> = await player.getTrackDescription();
      for (const desc of descs) {
        const type: string = (desc[media.MediaDescriptionKey.MD_KEY_TRACK_TYPE] as string) ?? '';
        const codec: string = (desc[media.MediaDescriptionKey.MD_KEY_CODEC_MIME] as string) ?? '';
        if (type.length > 0 && type !== 'audio') {
          continue;
        }
        if (codec.length === 0) {
          continue;
        }
        info.codec = codec;
        info.mimeType = codec;
        info.bitrate = (desc[media.MediaDescriptionKey.MD_KEY_BITRATE] as number) ?? null;
        info.channels = (desc[media.MediaDescriptionKey.MD_KEY_AUD_CHANNEL_COUNT] as number) ?? null;
        info.sampleRate = (desc[media.MediaDescriptionKey.MD_KEY_AUD_SAMPLE_RATE] as number) ?? null;
        break;
      }
    } catch (err) {
      LOG.warn('getTrackDescription failed: ' + (err as BusinessError).message);
    }
    info.durationMs = this._durationMs;
    // 文件头补位深与精确采样率/声道（WAV/FLAC）
    try {
      const opened: fileIo.File = fileIo.openSync(this._path, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(opened.fd);
      const len: number = Math.min(64 * 1024, stat.size);
      const raw: ArrayBuffer = new ArrayBuffer(len);
      fileIo.readSync(opened.fd, raw);
      fileIo.closeSync(opened.fd);
      const buf: Uint8Array = new Uint8Array(raw);
      const head: AudioHeaderInfo | null = parseWavHeader(buf) ?? parseFlacHeader(buf);
      if (head !== null) {
        info.bitDepth = head.bitDepth;
        if (head.sampleRate > 0) {
          info.sampleRate = head.sampleRate;
        }
        if (head.channels > 0) {
          info.channels = head.channels;
        }
      }
    } catch (err) {
      LOG.warn('header parse skipped: ' + (err as BusinessError).message);
    }
    this._format = info;
    for (const listener of this.formatListeners) {
      listener();
    }
    LOG.info('format codec=' + info.codec + ' rate=' + info.sampleRate + ' depth=' + info.bitDepth);
  }

  get state(): PlayState {
    return this._state;
  }

  get path(): string {
    return this._path;
  }

  get timeMs(): number {
    return this._timeMs;
  }

  get durationMs(): number {
    return this._durationMs;
  }

  onState(listener: StateListener): void {
    this.stateListeners.push(listener);
  }

  onTime(listener: TimeListener): void {
    this.timeListeners.push(listener);
  }

  /** 装载新源：关旧 fd → openSync → fdSrc → prepare */
  async load(path: string): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    if (this.fd !== null) {
      try {
        fileIo.closeSync(this.fd);
      } catch (err) {
        // 已关闭忽略
      }
      this.fd = null;
    }
    this._timeMs = 0;
    this._path = path;
    this._format = null;
    // fdSrc 仅 idle 态合法：先 reset 收敛（任意态可 reset 到 idle）
    if (this._state !== PlayState.Idle) {
      try {
        await player.reset();
      } catch (err) {
        // 已在 idle 忽略
      }
    }
    const opened: fileIo.File = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    this.fd = opened;
    const fdDesc: media.AVFileDescriptor = { fd: opened.fd };
    player.fdSrc = fdDesc;
    // fdSrc 赋值后转 initialized 为异步，等待到位再 prepare（否则 idle 态报错）
    await PlayerController.waitUntil(player, 'initialized', 2000);
    await player.prepare();
  }

  private static async waitUntil(player: media.AVPlayer, target: string, timeoutMs: number):
    Promise<void> {
    const deadline: number = Date.now() + timeoutMs;
    while (player.state !== target && Date.now() < deadline) {
      await PlayerController.sleep(20);
    }
  }

  private static sleep(ms: number): Promise<void> {
    return new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, ms);
    });
  }

  async play(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    if (this._state !== PlayState.Prepared && this._state !== PlayState.Paused &&
      this._state !== PlayState.Completed) {
      LOG.warn('play ignored in state ' + this._state);
      return;
    }
    try {
      await player.play();
    } catch (err) {
      LOG.error('play fail code=' + (err as BusinessError).code);
    }
  }

  async pause(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null || this._state !== PlayState.Playing) {
      return;
    }
    try {
      await player.pause();
    } catch (err) {
      LOG.error('pause fail code=' + (err as BusinessError).code);
    }
  }

  seek(timeMs: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    if (this._state === PlayState.Playing || this._state === PlayState.Paused ||
      this._state === PlayState.Completed || this._state === PlayState.Prepared) {
      player.seek(timeMs, media.SeekMode.SEEK_CLOSEST);
      this._timeMs = timeMs;
    }
  }

  /** P2-30 响度增益 dB（D3 选型 A：setLoudnessGain 近似） */
  setLoudnessGainDb(db: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    try {
      player.setLoudnessGain(db);
    } catch (err) {
      LOG.error('setLoudnessGain fail code=' + (err as BusinessError).code);
    }
  }

  /** P2-18 播放速度（0.25–4.0，调用方约束） */
  setSpeed(rate: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    try {
      player.setPlaybackRate(rate);
    } catch (err) {
      LOG.error('setPlaybackRate fail code=' + (err as BusinessError).code);
    }
  }

  async stop(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    try {
      await player.stop();
    } catch (err) {
      LOG.error('stop fail code=' + (err as BusinessError).code);
    }
  }

  async release(): Promise<void> {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    if (this.fd !== null) {
      try {
        fileIo.closeSync(this.fd);
      } catch (err) {
        // 已关闭忽略
      }
      this.fd = null;
    }
    try {
      await player.release();
    } catch (err) {
      LOG.error('release fail code=' + (err as BusinessError).code);
    }
    this._state = PlayState.Released;
    this._path = '';
    PlayerController.instance = null;
  }
}
