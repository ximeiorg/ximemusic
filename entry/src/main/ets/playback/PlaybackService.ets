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

import { avSession as avsession } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { wantAgent, common, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { PreferencesManager, PrefBoolKey, PrefStrKey } from '../data/PreferencesManager';
import { FormBridge } from '../data/FormBridge';
import { Song } from '../model/LibraryEntities';
import { LibraryStore } from '../data/LibraryStore';
import { PlayState, PlayerController } from './PlayerController';
import { PlaybackCoordinator, RepeatMode } from './PlaybackCoordinator';
import { Queue } from './Queue';
import { MultiQueueBoard, SlotView, QueueSlot } from './MultiQueues';
import { LyricLoader } from '../data/lyrics/LyricLoader';
import { CoverCache } from '../data/CoverCache';
import image from '@ohos.multimedia.image';
import { SemanticLyrics } from '../data/lyrics/LyricModels';
import { SleepTimer } from './SleepTimer';
import { LastPlayed, LastPlayedState } from './LastPlayed';
import { AudioRoutes } from './AudioRoutes';
import { PlaybackSnapshot } from './PlaybackSnapshot';
import { TrackFormatInfo } from './AudioFormatInfo';
import { EventBus, Events } from '../common/EventBus';
import { parseReplayGainTags } from '../data/ReplayGainTags';
import { calculateGain, loudnessGainDb, RgMode, rgGainParam } from './ReplayGain';
import { fileIo as fs } from '@kit.CoreFileKit';

/** 头部读取上限：ID3v2/Vorbis 注释均位于文件头 */
const RG_HEAD_BYTES: number = 512 * 1024;

function readHeadBytes(path: string): Uint8Array | null {
  try {
    const fd: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
    const stat: fs.Stat = fs.statSync(fd.fd);
    const len: number = Math.min(RG_HEAD_BYTES, stat.size);
    const buf: ArrayBuffer = new ArrayBuffer(len);
    fs.readSync(fd.fd, buf);
    fs.closeSync(fd.fd);
    return new Uint8Array(buf);
  } catch (err) {
    return null;
  }
}

const LOG: Logger = new Logger('Playback');

/**
 * 播放总编排（P2-08~22）：播放器 + 队列协调 + AVSession + 后台长时任务 +
 * 睡眠定时器 + 变速 + 打断标记 + 错误跳曲 + 上次播放恢复 + 生命周期释放。
 * 鸿蒙侧无独立播放 Service，以应用进程内单例承担安卓版 GramophonePlaybackService 职责。
 */
export class PlaybackService {
  private static instanceRef: PlaybackService | null = null;
  private context: common.UIAbilityContext | null = null;
  private player: PlayerController | null = null;
  private coordinator: PlaybackCoordinator = new PlaybackCoordinator();
  private session: avsession.AVSession | null = null;
  private bgRunning: boolean = false;
  private timer: SleepTimer = new SleepTimer();
  private speed: number = 1;
  private userPaused: boolean = false;
  private interrupted: boolean = false;
  private disposed: boolean = false;

  static async start(context: common.UIAbilityContext): Promise<PlaybackService> {
    if (PlaybackService.instanceRef !== null) {
      return PlaybackService.instanceRef;
    }
    const service: PlaybackService = new PlaybackService();
    service.context = context;
    const player: PlayerController = await PlayerController.create();
    service.player = player;
    service.coordinator.attach(player);
    // P3-28：格式采集完成后重广播快照，UI 徽标随之刷新
    player.addFormatListener((): void => {
      service.emitPlaybackEvent();
    });
    // P2-08：曲终钩子（睡眠定时器 eos 模式优先于重复逻辑）
    service.coordinator.endedHook = (): boolean => {
      return service.timer.onEndOfTrack();
    };
    // P2-09/21：状态监听（打断标记 + 错误跳曲）
    player.onState((state: PlayState): void => {
      if (state === PlayState.Paused && !service.userPaused) {
        service.interrupted = true;
        LOG.info('interrupted by system, paused');
      }
      if (state === PlayState.Error) {
        LOG.error('playback error, skip to next');
        service.coordinator.playNext();
      }
      service.userPaused = false;
      service.syncSession();
    });
    player.onTime((): void => {
      // 进度同步由 UI/会话按需拉取，避免高频 setAVPlaybackState
    });
    await service.createSession();
    // P2-10：输出设备变化（拔出耳机等）暂停
    AudioRoutes.onDeviceChange((): void => {
      if (service.player !== null && service.player.state === PlayState.Playing) {
        LOG.info('output device changed, pause');
        service.pauseByUser();
      }
    });
    PlaybackService.instanceRef = service;
    // P2-06 启动恢复循环偏好（无上次播放记录时的兜底）
    service.coordinator.setRepeatModeFromOrdinal(
      parseInt(PreferencesManager.getString(PrefStrKey.REPEAT_MODE)) as RepeatMode);
    LOG.info('playback service started');
    return service;
  }

  static get instance(): PlaybackService | null {
    return PlaybackService.instanceRef;
  }

  get queue(): Queue {
    return this.coordinator.queueRef();
  }

  /** P3-37 多队列注册表（实验性，默认单队列） */
  private board: MultiQueueBoard = new MultiQueueBoard();
  /** 各队列曲目快照（切换时停放/载入） */
  private snapshots: Map<number, Song[]> = new Map<number, Song[]>();
  /** 当前已载入协调器的队列 id */
  private loadedId: number = 0;

  /** 面板展示项 */
  get queueSlots(): SlotView[] {
    this.board.sweepExpiredPins(Date.now());
    const views: SlotView[] = [];
    for (let i = 0; i < this.board.slots.length; i++) {
      const slot: QueueSlot = this.board.slots[i];
      const view: SlotView = new SlotView();
      view.id = slot.id;
      view.name = slot.name;
      view.active = slot.id === this.board.activeId;
      view.pinned = slot.pinnedAt !== 0;
      const snap: Song[] | undefined = this.snapshots.get(slot.id);
      view.empty = snap === undefined || snap.length === 0;
      views.push(view);
    }
    return views;
  }

  /** 初始化多队列（启动时调用，默认一个队列） */
  initMultiQueue(): void {
    const slot: QueueSlot = this.board.ensureDefault();
    this.loadedId = slot.id;
    this.snapshots.set(slot.id, []);
  }

  /** 停放当前队列快照 */
  private parkLoaded(): void {
    const q: Queue = this.coordinator.queueRef();
    const songs: Song[] = [];
    for (let i = 0; i < q.size; i++) {
      const item: Song | null = q.itemAt(i);
      if (item !== null) {
        songs.push(item);
      }
    }
    this.snapshots.set(this.loadedId, songs);
  }

  /** 载入指定队列快照到协调器 */
  private loadSlot(id: number): void {
    const snap: Song[] | undefined = this.snapshots.get(id);
    const songs: Song[] = snap === undefined ? [] : snap;
    this.coordinator.queueRef().setQueue(songs, songs.length > 0 ? 0 : -1);
    this.loadedId = id;
  }

  /** 新建空队列并切换 */
  async newQueue(): Promise<void> {
    this.parkLoaded();
    const slot: QueueSlot = this.board.create();
    this.snapshots.set(slot.id, []);
    this.loadSlot(slot.id);
  }

  /** 切换活动队列 */
  async switchQueue(id: number): Promise<void> {
    if (!this.board.switchTo(id)) {
      return;
    }
    if (id !== this.loadedId) {
      this.parkLoaded();
      this.loadSlot(id);
    }
  }

  /** 删除非活动非置顶队列 */
  removeQueue(id: number): boolean {
    const ok: boolean = this.board.remove(id);
    if (ok) {
      this.snapshots.delete(id);
    }
    return ok;
  }

  /** 清空队列但保留当前曲（P3-29） */
  clearQueueKeepCurrent(): void {
    const q: Queue = this.coordinator.queueRef();
    const cur: Song | null = q.current;
    q.clear();
    if (cur !== null) {
      q.setQueue([cur], 0);
    }
    this.emitPlaybackEvent();
  }

  /** 置顶/取消置顶 */
  toggleQueuePin(id: number): void {
    this.board.togglePin(id, Date.now());
  }

  get coordinatorRef(): PlaybackCoordinator {
    return this.coordinator;
  }

  get playerRef(): PlayerController | null {
    return this.player;
  }

  /** P3-23 当前曲目专辑名（播放页标题跳转用） */
  get currentAlbum(): string {
    const current: Song | null = this.coordinator.current;
    return current?.album ?? '';
  }

  /** P3-28 当前曲目格式信息 */
  get formatInfo(): TrackFormatInfo | null {
    return this.player !== null ? this.player.formatInfo : null;
  }

  get speedValue(): number {
    return this.speed;
  }

  get isInterrupted(): boolean {
    return this.interrupted;
  }

  /** P2-06 循环模式：关闭 → 全部 → 单曲 循环切换并持久化 */
  cycleRepeat(): RepeatMode {
    const mode: RepeatMode = this.coordinator.repeatMode;
    const next: RepeatMode = mode === RepeatMode.Off ? RepeatMode.All :
      (mode === RepeatMode.All ? RepeatMode.One : RepeatMode.Off);
    this.coordinator.repeatMode = next;
    PreferencesManager.setString(PrefStrKey.REPEAT_MODE, String(next as number));
    this.syncSession();
    return next;
  }

  /** 队列跳转播放 */
  async jumpTo(index: number): Promise<void> {
    await this.coordinator.jumpTo(index);
    this.applyReplayGain();
    this.saveLastPlayed();
    this.syncSession();
  }

  /** 队列删除单曲；删除当前曲则自动续播 */
  async removeQueueItem(index: number): Promise<void> {
    const removed: Song | null = this.coordinator.queueRef().removeAt(index);
    if (removed === null) {
      return;
    }
    const wasCurrent: boolean = index === this.coordinator.index;
    if (wasCurrent && this.coordinator.size > 0) {
      await this.coordinator.jumpTo(index < this.coordinator.size ? index : index - 1);
      this.applyReplayGain();
    } else if (this.coordinator.size === 0) {
      this.stop();
    } else {
      this.saveLastPlayed();
    }
    this.syncSession();
  }

  /** 队列快照（播放页队列面板用） */
  queueSongs(): Song[] {
    const queue: Queue = this.coordinator.queueRef();
    const songs: Song[] = [];
    for (let i: number = 0; i < queue.size; i++) {
      const item: Song | null = queue.itemAt(i);
      if (item !== null) {
        songs.push(item);
      }
    }
    return songs;
  }

  /** 设置队列并播放（P2-16 保存点） */
  async playQueue(songs: Song[], startIndex: number): Promise<void> {
    await this.ensureBackgroundTask();
    await this.coordinator.setQueue(songs, startIndex);
    this.snapshots.set(this.loadedId, songs.slice());
    this.applyReplayGain();
    if (this.speed !== 1) {
      this.applySpeed();
    }
    this.saveLastPlayed();
    this.syncSession();
  }

  async playPauseToggle(): Promise<void> {
    if (this.player !== null && this.player.state === PlayState.Playing) {
      this.pauseByUser();
    } else {
      this.resume();
    }
  }

  /** 下一首播放 / 加入队列（P3-15） */
  enqueueNext(song: Song): void {
    this.coordinator.queueRef().insertAfterCurrent(song);
  }

  enqueue(song: Song): void {
    this.coordinator.queueRef().add(song);
  }

  pauseByUser(): void {
    this.userPaused = true;
    this.interrupted = false;
    const coordinator: PlaybackCoordinator = this.coordinator;
    coordinator.pause();
    this.saveLastPlayed();
    this.syncSession();
  }

  async resume(): Promise<void> {
    await this.ensureBackgroundTask();
    this.userPaused = false;
    this.interrupted = false;
    await this.coordinator.resume();
    this.applyReplayGain();
    this.syncSession();
  }

  async stop(): Promise<void> {
    this.coordinator.stop();
    this.saveLastPlayed();
    this.syncSession();
  }

  async next(): Promise<void> {
    await this.coordinator.playNext();
    this.applyReplayGain();
    this.saveLastPlayed();
  }

  async previous(): Promise<void> {
    await this.coordinator.playPrevious();
    this.applyReplayGain();
    this.saveLastPlayed();
  }

  seekTo(timeMs: number): void {
    this.coordinator.seekTo(timeMs);
    this.syncSession();
  }

  /** P2-17 睡眠定时器 */
  startTimer(minutes: number, eos: boolean): void {
    this.timer.start(minutes, eos, (): void => {
      this.stop();
    });
  }

  get timerRef(): SleepTimer {
    return this.timer;
  }

  /** P2-18 播放速度 0.25–4.0 */
  setSpeed(rate: number): void {
    this.speed = Math.min(4, Math.max(0.25, rate));
    this.applySpeed();
    this.syncSession();
  }

  private applySpeed(): void {
    if (this.player !== null) {
      this.player.setSpeed(this.speed);
    }
  }

  /** P2-30 按当前曲目应用 ReplayGain（D3 选型 A） */
  private applyReplayGain(): void {
    const player: PlayerController | null = this.player;
    const current: Song | null = this.coordinator.current;
    if (player === null || current === null) {
      return;
    }
    const modeStr: string = PreferencesManager.getString(PrefStrKey.RG_MODE);
    const mode: RgMode = parseInt(modeStr) as RgMode;
    if (mode === RgMode.None || isNaN(parseInt(modeStr))) {
      player.setLoudnessGainDb(0);
      return;
    }
    const bytes: Uint8Array | null = readHeadBytes(current.path);
    if (bytes === null) {
      player.setLoudnessGainDb(0);
      return;
    }
    const info = parseReplayGainTags(bytes, '');
    if (info === null) {
      player.setLoudnessGainDb(0);
      return;
    }
    const res = calculateGain(info, mode, rgGainParam(), false, null);
    if (res === null) {
      player.setLoudnessGainDb(0);
      return;
    }
    const db: number | null = loudnessGainDb(res.gain, info.trackPeak ?? 1);
    if (db !== null) {
      player.setLoudnessGainDb(db);
    }
  }

  /** P2-16 保存上次播放 */
  saveLastPlayed(): void {
    const current: Song | null = this.coordinator.current;
    if (current === null) {
      return;
    }
    const state: LastPlayedState = new LastPlayedState();
    const paths: string[] = [];
    const queue: Queue = this.coordinator.queueRef();
    for (let i: number = 0; i < queue.size; i++) {
      const item: Song | null = queue.itemAt(i);
      if (item !== null) {
        paths.push(item.path);
      }
    }
    state.paths = paths;
    state.index = this.coordinator.index;
    state.positionMs = this.player !== null ? this.player.timeMs : 0;
    state.repeat = this.coordinator.repeatMode;
    state.speed = this.speed;
    state.ended = this.coordinator.isEnded;
    LastPlayed.save(state);
  }

  /** P2-16 恢复上次播放；autoplay 开启时直接续播 */
  async restoreLastPlayed(): Promise<boolean> {
    const state: LastPlayedState | null = LastPlayed.load();
    if (state === null || state.paths.length === 0 || state.index < 0) {
      return false;
    }
    const songs: Song[] = [];
    const dbSongs: Song[] = await LibraryStore.querySongsByPaths(state.paths);
    for (const path of state.paths) {
      let song: Song | null = null;
      for (const d of dbSongs) {
        if (d.path === path) {
          song = d;
          break;
        }
      }
      if (song === null) {
        // 库中无记录（文件被清理等）时回退文件名占位
        song = new Song();
        song.path = path;
        song.title = path.substring(path.lastIndexOf('/') + 1);
      }
      songs.push(song);
    }
    const queue: Queue = this.coordinator.queueRef();
    queue.setQueue(songs, state.index);
    this.coordinator.setRepeatModeFromOrdinal(state.repeat);
    // 播放速度不随会话恢复（对标安卓版：速度为会话内临时设置）
    this.speed = 1;
    const player: PlayerController | null = this.player;
    const current: Song | null = queue.current;
    if (player !== null && current !== null) {
      await player.load(current.path);
      if (state.positionMs > 0 && !state.ended) {
        player.seek(state.positionMs);
      }
      if (PreferencesManager.getBoolean(PrefBoolKey.AUTOPLAY) && !state.ended) {
        await this.ensureBackgroundTask();
        await player.play();
      }
    }
    LOG.info('last played restored: index=' + state.index + ' pos=' + state.positionMs);
    this.syncSession();
    return true;
  }

  /** P2-20 划掉任务停止播放 */
  handleTaskRemoved(): void {
    if (PreferencesManager.getBoolean(PrefBoolKey.STOP_WHEN_DISMISS_TASK)) {
      LOG.info('task removed, stop playing');
      this.stop();
    }
  }

  /** P2-22 生命周期：退后台保存；销毁释放 */
  onBackground(): void {
    this.saveLastPlayed();
  }

  async dispose(): Promise<void> {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.saveLastPlayed();
    this.timer.cancel();
    await this.stopBackgroundTask();
    if (this.session !== null) {
      try {
        await this.session.deactivate();
      } catch (err) {
        LOG.error('session release fail');
      }
      this.session = null;
    }
    if (this.player !== null) {
      await this.player.release();
      this.player = null;
    }
    PlaybackService.instanceRef = null;
    LOG.info('playback service disposed');
  }

  // ---------------- AVSession（P2-11/12/13/15） ----------------

  private async createSession(): Promise<void> {
    const context: common.UIAbilityContext | null = this.context;
    if (context === null) {
      return;
    }
    try {
      const session: avsession.AVSession =
        await avsession.createAVSession(context, 'ximamusic-audio', 'audio');
      this.session = session;
      session.on('play', (): void => {
        if (!PlaybackService.externalAllowed()) {
          return;
        }
        this.resume();
      });
      session.on('pause', (): void => {
        if (!PlaybackService.externalAllowed()) {
          return;
        }
        this.pauseByUser();
      });
      session.on('stop', (): void => {
        if (!PlaybackService.externalAllowed()) {
          return;
        }
        this.stop();
      });
      session.on('playNext', (): void => {
        if (!PlaybackService.externalAllowed()) {
          return;
        }
        this.next();
      });
      session.on('playPrevious', (): void => {
        if (!PlaybackService.externalAllowed()) {
          return;
        }
        this.previous();
      });
      session.on('seek', (time: number): void => {
        if (!PlaybackService.externalAllowed()) {
          return;
        }
        this.seekTo(time);
      });
      session.on('setSpeed', (rate: number): void => {
        this.setSpeed(rate);
      });
      session.on('setLoopMode', (mode: avsession.LoopMode): void => {
        if (mode === avsession.LoopMode.LOOP_MODE_SINGLE) {
          this.coordinator.repeatMode = RepeatMode.One;
        } else if (mode === avsession.LoopMode.LOOP_MODE_LIST) {
          this.coordinator.repeatMode = RepeatMode.All;
        } else {
          this.coordinator.repeatMode = RepeatMode.Off;
        }
      });
      session.on('fastForward', (time?: number): void => {
        const player: PlayerController | null = this.player;
        if (player !== null) {
          this.seekTo(player.timeMs + (time !== undefined ? time : 30000));
        }
      });
      session.on('rewind', (time?: number): void => {
        const player: PlayerController | null = this.player;
        if (player !== null) {
          this.seekTo(Math.max(0, player.timeMs - (time !== undefined ? time : 30000)));
        }
      });
      await session.activate();
      // 声明 url-cast 投播能力：系统投播框架据此放开可投播设备列表
      await session.setExtras({ requireAbilityList: ['url-cast'] });
      LOG.info('av session activated');
    } catch (err) {
      LOG.error('createAVSession fail code=' + (err as BusinessError).code);
    }
  }

  /** P3-01 向 UI 广播播放快照 */
  /** 库扫描更新元数据后，同步队列中当前曲的标题等字段 */
  async refreshCurrentMeta(): Promise<void> {
    const q: Queue = this.coordinator.queueRef();
    const cur: Song | null = q.current;
    if (cur === null) {
      return;
    }
    const songs: Song[] = await LibraryStore.querySongsByPaths([cur.path]);
    if (songs.length === 0) {
      return;
    }
    q.replace(q.index, songs[0]);
    this.emitPlaybackEvent();
  }

  /** 已计数的播放路径（暂停/恢复不重复计数） */
  private recordedPath: string = '';

  private emitPlaybackEvent(): void {
    const snapshot: PlaybackSnapshot = new PlaybackSnapshot();
    const current: Song | null = this.coordinator.current;
    if (current !== null) {
      snapshot.title = current.title;
      snapshot.artist = current.artist ?? '';
      snapshot.path = current.path;
      snapshot.coverPath = current.coverPath ?? '';
    }
    snapshot.size = this.coordinator.queueRef().size;
    snapshot.index = this.coordinator.index;
    const player: PlayerController | null = this.player;
    snapshot.playing = player !== null && player.state === PlayState.Playing;
    // 记录播放（最常播放 / 聆听记录数据源）
    if (current !== null && current.path !== this.recordedPath) {
      this.recordedPath = current.path;
      LibraryStore.recordPlay(current.path);
    }
    EventBus.emit(Events.PLAYBACK_STATE_CHANGED, snapshot);
    // 同步桌面卡片
    FormBridge.publish(snapshot.title, snapshot.artist, snapshot.playing, snapshot.coverPath);
    // P4-11 切歌后异步加载歌词（路径变化才加载）
    if (current !== null && current.path !== LyricLoader.getCurrentPath()) {
      LyricLoader.loadForPath(current.path).then((lyrics: SemanticLyrics | null) => {
        LOG.info('lyrics loaded path=' + current.path + ' synced='
          + (lyrics !== null && lyrics.synced) + ' lines='
          + (lyrics !== null ? (lyrics.synced ? lyrics.lines.length : lyrics.plain.length) : 0));
      });
    }
  }

  /** 外部设备（耳机按键/蓝牙/系统媒体控制）是否允许接管播放 */
  private static externalAllowed(): boolean {
    return PreferencesManager.getBoolean(PrefBoolKey.EXTERNAL_CONTROL);
  }

  private async syncSession(): Promise<void> {
    this.emitPlaybackEvent();
    const session: avsession.AVSession | null = this.session;
    const player: PlayerController | null = this.player;
    if (session === null || player === null) {
      return;
    }
    let avState: avsession.PlaybackState = avsession.PlaybackState.PLAYBACK_STATE_STOP;
    if (player.state === PlayState.Playing) {
      avState = avsession.PlaybackState.PLAYBACK_STATE_PLAY;
    } else if (player.state === PlayState.Paused) {
      avState = avsession.PlaybackState.PLAYBACK_STATE_PAUSE;
    } else if (player.state === PlayState.Completed) {
      avState = avsession.PlaybackState.PLAYBACK_STATE_COMPLETED;
    }
    const position: avsession.PlaybackPosition = {
      elapsedTime: player.timeMs,
      updateTime: Date.now()
    };
    const state: avsession.AVPlaybackState = {
      state: avState,
      speed: this.speed,
      position: position
    };
    try {
      await session.setAVPlaybackState(state);
    } catch (err) {
      LOG.error('setAVPlaybackState fail');
    }
    const current: Song | null = this.coordinator.current;
    if (current !== null) {
      const metadata: avsession.AVMetadata = {
        assetId: current.path,
        duration: player.durationMs,
        title: current.title,
        artist: current.artist ?? '',
        album: current.album ?? ''
      };
      // 投播内容行/播控中心封面：PixelMap 跨进程投递（沙箱路径渲染进程读不到）
      if (current.coverPath !== null && this.context !== null) {
        try {
          metadata.mediaImage = await CoverCache.loadExact(this.context, current.coverPath, 256);
        } catch (err) {
          LOG.warn('cover for metadata fail');
        }
      }
      try {
        await session.setAVMetadata(metadata);
      } catch (err) {
        LOG.error('setAVMetadata fail');
      }
    }
    // P2-13 队列项
    const queue: Queue = this.coordinator.queueRef();
    const items: avsession.AVQueueItem[] = [];
    for (let i: number = 0; i < queue.size && i < 50; i++) {
      const item: Song | null = queue.itemAt(i);
      if (item !== null) {
        const description: avsession.AVMediaDescription = {
          assetId: item.path,
          title: item.title,
          subtitle: item.artist ?? ''
        };
        const queueItem: avsession.AVQueueItem = {
          itemId: i,
          description: description
        };
        items.push(queueItem);
      }
    }
    try {
      await session.setAVQueueItems(items);
    } catch (err) {
      LOG.error('setAVQueueItems fail');
    }
  }

  // ---------------- 后台长时任务（P2-14） ----------------

  private async ensureBackgroundTask(): Promise<void> {
    const context: common.UIAbilityContext | null = this.context;
    if (context === null || this.bgRunning) {
      return;
    }
    try {
      const launchWant: Want = {
        bundleName: 'com.kingzcheung.ximamusic',
        abilityName: 'EntryAbility'
      };
      const agentInfo: wantAgent.WantAgentInfo = {
        wants: [launchWant],
        operationType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0
      };
      const agent = await wantAgent.getWantAgent(agentInfo);
      await backgroundTaskManager.startBackgroundRunning(context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK, agent);
      this.bgRunning = true;
      LOG.info('background task started');
    } catch (err) {
      LOG.error('startBackgroundRunning fail code=' + (err as BusinessError).code + ' msg=' + (err as BusinessError).message);
    }
  }

  private async stopBackgroundTask(): Promise<void> {
    const context: common.UIAbilityContext | null = this.context;
    if (context === null || !this.bgRunning) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(context);
      this.bgRunning = false;
      LOG.info('background task stopped');
    } catch (err) {
      LOG.error('stopBackgroundRunning fail');
    }
  }
}
