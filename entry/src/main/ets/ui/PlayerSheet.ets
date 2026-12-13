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
 * 全屏播放页（P3-19/20/21/24/25/26/27/29）。
 *
 * 布局：顶栏（收起/睡眠定时器/倍速）→ 大封面（播放时旋转）→ 标题/艺术家
 * → 进度条（可拖动定位）→ 播放控制排（上一首/播放暂停/下一首，长按快退快进）
 * → 底栏（歌词/循环/收藏/随机/队列）。
 * 队列面板为半模态；睡眠定时器为居中浮层。
 */
import { EventBus, Events, EventBusCallback } from '../common/EventBus';
import { PlaybackService } from '../playback/PlaybackService';
import { SlotView } from '../playback/MultiQueues';
import { RepeatMode } from '../playback/PlaybackCoordinator';
import { TIMER_PRESETS, SleepTimer } from '../playback/SleepTimer';
import { LibraryStore } from '../data/LibraryStore';
import { PreferencesManager, PrefBoolKey, PrefIntKey } from '../data/PreferencesManager';
import { Song } from '../model/LibraryEntities';
import { window } from '@kit.ArkUI';
import { AVCastPicker, AVCastPickerState } from '@kit.AVSessionKit';
import { Logger } from '../common/Logger';
import EntryAbility from '../entryability/EntryAbility';
import { StateKeys } from '../common/StateKeys';
import { CoverArt } from './CoverArt';
import { loadSchemeColor } from './SchemeLoader';
import uiMaterial from '@ohos.arkui.uiMaterial';
import { MaterialKit } from './Material';
import { CoverCache } from '../data/CoverCache';
import image from '@ohos.multimedia.image';
import { common } from '@kit.AbilityKit';
import { loadGlowColors, GlowColors } from '../data/CoverGlow';
import { withAlpha } from '../data/CoverPalette';
import { ThemeManager } from '../common/ThemeManager';
import { TrackFormatInfo, determineQualityTier, qualityNameOf } from '../playback/AudioFormatInfo';
import { LyricsViewV2 } from './LyricsViewV2';
import { LyricLoader } from '../data/lyrics/LyricLoader';
import { SemanticLyrics } from '../data/lyrics/LyricModels';

const PLOG: Logger = new Logger('SheetDbg');

/** ms → m:ss */
function fmtTime(ms: number): string {
  if (ms < 0 || isNaN(ms)) {
    return '0:00';
  }
  const totalSec: number = Math.floor(ms / 1000);
  const m: number = Math.floor(totalSec / 60);
  const s: number = totalSec % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}

/**
 * P3-22 播放页封面：旋转唱片样式时独立子组件持有旋转角度，
 * 定时器只刷新这一小块，避免整页随高频状态更新重建导致掉帧；
 * 旋转以固定尺寸方形中心为轴。关闭旋转则为静态圆角封面。
 */
@Component
export struct RotatingCover {
  @Prop coverPath: string;
  @Prop side: number;
  @Prop playing: boolean;
  @Prop @Watch('onStyleChanged') rotating: boolean = true;
  @Prop cornerRadius: number = 16;
  onTap: () => void = (): void => {};

  @State private angle: number = 0;
  private rotateId: number = -1;
  private lastAngleTime: number = 0;

  aboutToAppear(): void {
    this.syncRotateTimer();
  }

  aboutToDisappear(): void {
    this.stopRotateTimer();
  }

  /** 设置切换样式时启停旋转定时器 */
  private onStyleChanged(): void {
    this.syncRotateTimer();
  }

  private syncRotateTimer(): void {
    if (this.rotating && this.rotateId < 0) {
      this.lastAngleTime = Date.now();
      this.rotateId = setInterval((): void => {
        this.rotateStep();
      }, 16);
    } else if (!this.rotating && this.rotateId >= 0) {
      this.stopRotateTimer();
    }
  }

  private stopRotateTimer(): void {
    if (this.rotateId >= 0) {
      clearInterval(this.rotateId);
      this.rotateId = -1;
    }
  }

  /** 播放中缓慢旋转（24s 一圈），暂停即停在当前角度 */
  private rotateStep(): void {
    if (!this.playing) {
      this.lastAngleTime = Date.now();
      return;
    }
    const now: number = Date.now();
    const dt: number = Math.min(now - this.lastAngleTime, 100);
    this.lastAngleTime = now;
    this.angle = (this.angle + dt * 0.015) % 360;
  }

  build() {
    Stack() {
      CoverArt({ coverPath: this.coverPath, side: this.side,
        radius: this.rotating ? this.side / 2 : this.cornerRadius })
    }
    .width(this.side)
    .height(this.side)
    .borderRadius(this.rotating ? this.side / 2 : this.cornerRadius)
    // 必须裁切：子级封面的底色是方块，不裁会露出四角
    .clip(true)
    .shadow({ radius: 30, color: '#1F000000', offsetY: 12 })
    .rotate(this.rotating ? { angle: this.angle, centerX: '50%', centerY: '50%' } :
      { angle: 0, centerX: '50%', centerY: '50%' })
    .onClick(() => {
      this.onTap();
    })
  }
}

/**
 * P3-38 播放页唱片封面：黑胶盘体 + 纹槽 + 中心圆形封面。
 * 播放中整盘缓慢旋转（暂停停在当前角度）；光泽层固定不转，
 * 高光不随盘旋转，更接近真实反光；纹槽用 Canvas 一次性绘制。
 */
@Component
export struct VinylCover {
  @Prop coverPath: string;
  @Prop side: number = 272;
  @Prop playing: boolean;
  @Prop @Watch('onStyleChanged') rotating: boolean;
  @Prop bgDark: boolean;
  onTap: () => void = (): void => {};

  @State private angle: number = 0;
  private rotateId: number = -1;
  private lastAngleTime: number = 0;
  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  aboutToAppear(): void {
    this.syncRotateTimer();
  }

  aboutToDisappear(): void {
    this.stopRotateTimer();
  }

  /** 旋转设置切换时启停旋转定时器 */
  private onStyleChanged(): void {
    this.syncRotateTimer();
  }

  private syncRotateTimer(): void {
    if (this.rotating && this.rotateId < 0) {
      this.lastAngleTime = Date.now();
      this.rotateId = setInterval((): void => {
        this.rotateStep();
      }, 16);
    } else if (!this.rotating && this.rotateId >= 0) {
      this.stopRotateTimer();
    }
  }

  private stopRotateTimer(): void {
    if (this.rotateId >= 0) {
      clearInterval(this.rotateId);
      this.rotateId = -1;
    }
  }

  /** 播放中缓慢旋转（24s 一圈），暂停即停在当前角度 */
  private rotateStep(): void {
    if (!this.playing) {
      this.lastAngleTime = Date.now();
      return;
    }
    const now: number = Date.now();
    const dt: number = Math.min(now - this.lastAngleTime, 100);
    this.lastAngleTime = now;
    this.angle = (this.angle + dt * 0.015) % 360;
  }

  /** 中心标签边长：盘面的 46% */
  private labelSide(): number {
    return Math.round(this.side * 0.46);
  }

  /** 纹槽：标签外缘到盘边逐环描边，每 7 环加亮一道作曲目分隔带，最外为盘缘高光环 */
  private drawGrooves(): void {
    const c: CanvasRenderingContext2D = this.ctx;
    const s: number = this.side;
    const cx: number = s / 2;
    const r0: number = this.labelSide() / 2 + 8;
    const r1: number = s / 2 - 5;
    let ring: number = 0;
    for (let r = r0; r <= r1; r += 3) {
      ring++;
      const sep: boolean = ring % 7 === 0;
      c.beginPath();
      c.arc(cx, cx, r, 0, Math.PI * 2);
      c.lineWidth = sep ? 1.6 : 1;
      c.strokeStyle = sep ? 'rgba(255,255,255,0.10)' : 'rgba(255,255,255,0.055)';
      c.stroke();
    }
    c.beginPath();
    c.arc(cx, cx, s / 2 - 1, 0, Math.PI * 2);
    c.lineWidth = 1.5;
    c.strokeStyle = 'rgba(255,255,255,0.12)';
    c.stroke();
  }

  build() {
    Stack() {
      // 旋转层：盘体 + 纹槽 + 中心封面
      Stack() {
        Column()
          .width(this.side)
          .height(this.side)
          .borderRadius(this.side / 2)
          .backgroundColor(this.bgDark ? '#232326' : '#1A1A1D')
          // 投影落在盘体自身：外层 Stack 的 shadow 会把 rotate/clip
          // 渲染组的方形轮廓喂进去，投出一圈方形光带
          .shadow({ radius: 30, color: '#26000000', offsetY: 12 })
        Canvas(this.ctx)
          .width(this.side)
          .height(this.side)
          .onReady(() => {
            this.drawGrooves();
          })
        CoverArt({ coverPath: this.coverPath, side: this.labelSide(),
          radius: this.labelSide() / 2 })
      }
      .width(this.side)
      .height(this.side)
      .rotate({ angle: this.rotating ? this.angle : 0, centerX: '50%', centerY: '50%' })
      // 光泽：固定斜向高光带，不随盘旋转；
      // linearGradient 不受 borderRadius 裁切，外套圆形 clip，
      // 否则高光漏成方形还会喂给外层 shadow 的轮廓
      Column() {
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 135,
            colors: [['rgba(255,255,255,0.12)', 0], ['rgba(255,255,255,0.02)', 0.32],
              ['rgba(255,255,255,0.09)', 0.52], ['rgba(255,255,255,0.01)', 0.78],
              ['rgba(255,255,255,0.06)', 1]]
          })
      }
      .width(this.side)
      .height(this.side)
      .borderRadius(this.side / 2)
      .clip(true)
      // 中心轴孔
      Column()
        .width(5)
        .height(5)
        .borderRadius(2.5)
        .backgroundColor('#0A0A0C')
    }
    .width(this.side)
    .height(this.side)
    .onClick(() => {
      this.onTap();
    })
  }
}

@Component
export struct PlayerSheet {
  @Prop @Watch('refreshFavorite') title: string;
  @Prop artist: string;
  @Prop formatText: string;
  @Prop playing: boolean;
  @Prop @Watch('onCoverChanged') cover: string;
  @Prop @Watch('onTrackChanged') path: string;
  /** 弹层的光感材质 */
  private panelMaterial: uiMaterial.Material | undefined = MaterialKit.regular($r('app.color.color_material_tint'));
  onClose: () => void = (): void => {};

  @State private dragY: number = 0;
  @State private sliderValue: number = 0;
  @State private sliderMax: number = 1;
  @State private dragging: boolean = false;
  @State private isFavorite: boolean = false;
  @State private repeatMode: RepeatMode = RepeatMode.Off;
  @State private queueSheetShow: boolean = false;
  /** P3-37 多队列面板项 */
  @State private slots: SlotView[] = [];
  @State private queueItems: Song[] = [];
  @State private queueIndex: number = -1;
  @State private timerPanelShow: boolean = false;
  /** P3-29 队列列表滚动与拖拽 */
  private queueScroller: Scroller = new Scroller();
  /** P3-29 长按动作条目标行 */
  @State private qMenuIdx: number = -1;
  @State private timerActive: boolean = false;
  /** 随机播放开关（开启时图标高亮） */
  @State private shuffleOn: boolean = false;
  /** 开启随机前的队列快照，关闭时按原顺序恢复 */
  private shuffleBackup: Song[] = [];
  @State private timerEos: boolean = false;
  @State private timerRemainingMs: number = -1;
  /** P3-27 自定义分钟输入 */
  @State private timerCustom: string = '';
  /** P3-23 居中标题 */
  @State private centeredTitle: boolean = false;
  @State private boldTitle: boolean = true;
  @State private discRotation: boolean = true;
  @State private coverRadius: number = 0;
  @State private formatShow: boolean = false;
  /** P3-30 封面取色背景 */
  @State private schemeColor: string = '';
  /** 沉浸光感：封面主色晕染层 */
  @State private glow: GlowColors | null = null;
  @State private glowShow: boolean = false;
  /** 背景用封面位图（经封面缓存解码，模糊铺底） */
  @State private bgPm: image.PixelMap | undefined = undefined;
  // 背景明暗：决定页面前景用浅色还是深色
  @State private bgDark: boolean = ThemeManager.resolvedDark;
  // 封面平均色：作为背景打底，抹平上下明暗差
  @State private bgAvg: string = '#888888';
  /** P3-31 纯黑背景响应式 */
  @StorageProp('pureDarkOn') private pureDarkOn: boolean = false;

  private static readonly SKIP_MS: number = 30000;
  private panStartY: number = 0;
  private tickId: number = -1;
  private coverStyleCallback: EventBusCallback | null = null;
  private lyricsCallback: EventBusCallback | null = null;
  /** P4-13 歌词层开关（封面点击/底栏歌词钮切换） */
  @State private showLyrics: boolean = false;
  @State private lyrics: SemanticLyrics | null = null;
  @State private currentMs: number = 0;
  /** 沉浸式布局下的状态栏/导航条避让（vp） */
  @State private immTop: number = 0;
  @State private immBottom: number = 0;

  aboutToAppear(): void {
    this.queryImmersiveInsets();
    // 播放页整屏沉浸：状态栏/导航条透出模糊背景
    this.setSystemBarsImmersion(true);
    this.boldTitle = PreferencesManager.getBoolean(PrefBoolKey.BOLD_TITLE);
    this.centeredTitle = PreferencesManager.getBoolean(PrefBoolKey.CENTERED_TITLE);
    this.discRotation = PreferencesManager.getBoolean(PrefBoolKey.DISC_ROTATION);
    this.coverRadius = this.readCoverRadius();
    this.coverStyleCallback = (payload: Object | undefined): void => {
      this.discRotation = payload === true;
      this.coverRadius = this.readCoverRadius();
    };
    EventBus.on(Events.COVER_STYLE_CHANGED, this.coverStyleCallback);
    this.lyricsCallback = (payload: Object | undefined): void => {
      if (typeof payload === 'string' && payload === this.path) {
        this.lyrics = LyricLoader.getCached(payload);
      }
    };
    EventBus.on(Events.LYRICS_CHANGED, this.lyricsCallback);
    this.lyrics = LyricLoader.getCached(this.path);
    this.refreshScheme();
    this.loadBgCover();
    this.refreshFavorite();
    this.refreshTimerState();
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      this.repeatMode = service.coordinatorRef.repeatMode;
    }
    this.tick();
    this.tickId = setInterval((): void => {
      this.tick();
    }, 500);
  }

  aboutToDisappear(): void {
    // 退出时恢复全局状态栏配色
    this.setSystemBarsImmersion(false);
    if (this.tickId >= 0) {
      clearInterval(this.tickId);
      this.tickId = -1;
    }
    if (this.coverStyleCallback !== null) {
      EventBus.off(Events.COVER_STYLE_CHANGED, this.coverStyleCallback);
      this.coverStyleCallback = null;
    }
    if (this.lyricsCallback !== null) {
      EventBus.off(Events.LYRICS_CHANGED, this.lyricsCallback);
      this.lyricsCallback = null;
    }
  }

  /** 静态封面圆角：album_round_corner（0–28）；cookie_cover 开启时不裁圆角 */
  private readCoverRadius(): number {
    if (PreferencesManager.getBoolean(PrefBoolKey.COOKIE_COVER)) {
      return 0;
    }
    return Math.min(28, Math.max(0, PreferencesManager.getInt(PrefIntKey.ALBUM_ROUND_CORNER)));
  }

  /** 曲目切换后刷新收藏状态与时长 */
  private onTrackChanged(): void {
    this.refreshFavorite();
    this.sliderValue = 0;
    this.currentMs = 0;
    this.lyrics = LyricLoader.getCached(this.path);
    this.tick();
  }

  /** 当前曲目路径：@Prop 未及时同步时回落到播放队列的当前项 */
  private currentPath(): string {
    if (this.path.length > 0) {
      return this.path;
    }
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      const song: Song | null = service.queue.current;
      if (song !== null) {
        return song.path;
      }
    }
    return '';
  }

  private refreshFavorite(): void {
    const path: string = this.currentPath();
    if (path.length === 0) {
      this.isFavorite = false;
      return;
    }
    LibraryStore.isFavorite(path).then((fav: boolean): void => {
      this.isFavorite = fav;
    });
  }

  private refreshTimerState(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      this.timerActive = false;
      this.timerRemainingMs = -1;
      this.timerEos = false;
      return;
    }
    const timer: SleepTimer = service.timerRef;
    this.timerActive = timer.isActive;
    this.timerEos = timer.isEosMode;
    this.timerRemainingMs = timer.remainingMs;
  }

  /** 500ms 节拍：进度跟随 + 定时器剩余时间刷新 */
  private tick(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    const player = service?.playerRef ?? null;
    if (player !== null) {
      const duration: number = Math.max(1, player.durationMs);
      this.sliderMax = duration;
      if (!this.dragging) {
        this.sliderValue = Math.min(player.timeMs, duration);
      }
      this.currentMs = Math.min(player.timeMs, duration);
    }
    if (this.timerPanelShow && this.timerActive) {
      this.refreshTimerState();
    }
  }

  /** P3-23 标题点击进专辑详情 */
  private openAlbumDetail(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && service.currentAlbum.length > 0) {
      EventBus.emit(Events.OPEN_ALBUM, service.currentAlbum);
      this.onClose();
    }
  }

  /** P3-23 艺术家点击进艺术家详情 */
  private openArtistDetail(): void {
    if (this.artist.length > 0) {
      EventBus.emit(Events.OPEN_ARTIST, this.artist);
      this.onClose();
    }
  }

  /** P3-25 长按快退/快进 30 秒 */
  private skipBackward(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    const player = service?.playerRef ?? null;
    if (player !== null) {
      service?.seekTo(Math.max(0, player.timeMs - PlayerSheet.SKIP_MS));
    }
  }

  private skipForward(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    const player = service?.playerRef ?? null;
    if (player !== null) {
      service?.seekTo(player.timeMs + PlayerSheet.SKIP_MS);
    }
  }

  /** P3-26 收藏切换 */
  private toggleFavorite(): void {
    const path: string = this.currentPath();
    if (path.length === 0) {
      return;
    }
    const next: boolean = !this.isFavorite;
    const work = next ? LibraryStore.addFavorite(path) : LibraryStore.removeFavorite(path);
    work.then((): void => {
      this.isFavorite = next;
      EventBus.emit(Events.FAVORITE_CHANGED, path);
      this.getUIContext().getPromptAction().showToast({
        message: next ? '已加入我的最爱' : '已从我的最爱移除'
      });
    }).catch((err: Error): void => {
      console.error('favorite save failed: ' + err.message);
    });
  }

  /** 队列快照：用于关闭随机时按原顺序恢复 */
  private snapshotQueue(): Song[] {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return [];
    }
    const queue = service.queue;
    const songs: Song[] = [];
    for (let i: number = 0; i < queue.size; i++) {
      const song: Song | null = queue.itemAt(i);
      if (song !== null) {
        songs.push(song);
      }
    }
    return songs;
  }

  /** 随机播放开关：开启时打乱后续曲目，关闭时恢复原顺序 */
  private toggleShuffle(): void {
    if (this.shuffleOn) {
      this.restoreShuffledOrder();
      return;
    }
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return;
    }
    // 开启：先备份原顺序，再打乱后续曲目
    const backup: Song[] = this.snapshotQueue();
    if (!this.shuffleRemaining()) {
      return;
    }
    this.shuffleBackup = backup;
    this.shuffleOn = true;
  }

  /** 按开启前的顺序恢复队列（不打断当前播放） */
  private restoreShuffledOrder(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return;
    }
    const current: Song | null = service.queue.current;
    const backup: Song[] = this.shuffleBackup;
    if (backup.length > 0 && current !== null) {
      let index: number = 0;
      for (let i: number = 0; i < backup.length; i++) {
        if (backup[i].path === current.path) {
          index = i;
          break;
        }
      }
      service.queue.setQueue(backup, index);
      this.refreshQueue();
    }
    this.shuffleBackup = [];
    this.shuffleOn = false;
  }

  /** 打乱当前曲之后的队列；返回是否实际打乱 */
  private shuffleRemaining(): boolean {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return false;
    }
    const queue = service.queue;
    const start: number = queue.index + 1;
    if (start >= queue.size - 1) {
      this.getUIContext().getPromptAction()
        .showToast({ message: '没有可随机播放的后续曲目' });
      return false;
    }
    for (let i: number = queue.size - 1; i > start; i--) {
      const j: number = start + Math.floor(Math.random() * (i - start + 1));
      const a: Song | null = queue.itemAt(i);
      const b: Song | null = queue.itemAt(j);
      if (a !== null && b !== null) {
        queue.replace(i, b);
        queue.replace(j, a);
      }
    }
    service.saveLastPlayed();
    this.refreshQueue();
    return true;
  }

  /** 队列剩余时长（当前曲之后所有曲目总时长） */
  private queueRemainingText(): string {
    let ms: number = 0;
    for (let i = this.queueIndex + 1; i < this.queueItems.length; i++) {
      const d: number | null = this.queueItems[i].durationMs;
      if (d !== null) {
        ms += d;
      }
    }
    return ms > 0 ? `剩余 ${fmtTime(ms)}` : '';
  }

  /** 队列面板数据刷新 */
  private refreshQueue(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      this.queueItems = [];
      this.queueIndex = -1;
      return;
    }
    this.queueItems = service.queueSongs();
    this.queueIndex = service.coordinatorRef.index;
    this.remapTitles();
  }

  /** 队列快照里的标题可能是旧元数据，按库内最新标题回填 */
  private async remapTitles(): Promise<void> {
    const paths: string[] = this.queueItems.map((s: Song): string => s.path);
    if (paths.length === 0) {
      return;
    }
    const songs: Song[] = await LibraryStore.querySongsByPaths(paths);
    const byPath: Map<string, Song> = new Map<string, Song>();
    for (let i = 0; i < songs.length; i++) {
      byPath.set(songs[i].path, songs[i]);
    }
    let changed: boolean = false;
    const next: Song[] = this.queueItems.map((s: Song): Song => {
      const fresh: Song | undefined = byPath.get(s.path);
      if (fresh !== undefined && fresh.title !== s.title) {
        changed = true;
        return fresh;
      }
      return s;
    });
    if (changed) {
      this.queueItems = next;
    }
  }

  private queueClick(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      service.jumpTo(index);
      this.refreshQueue();
    }
  }

  private queueRemove(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      service.removeQueueItem(index);
      this.refreshQueue();
    }
  }

  /** P3-27 启动睡眠定时器（minutes=0 关闭） */
  private applyTimer(minutes: number, eos: boolean): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return;
    }
    service.startTimer(minutes, eos);
    this.refreshTimerState();
    if (minutes <= 0) {
      this.getUIContext().getPromptAction().showToast({ message: '已关闭睡眠定时器' });
    } else if (eos) {
      this.getUIContext().getPromptAction().showToast({ message: '将在当前曲目结束后停止播放' });
    } else {
      this.getUIContext().getPromptAction()
        .showToast({ message: `将在 ${minutes} 分钟后停止播放` });
    }
    this.timerPanelShow = false;
  }

  /** P3-30 封面变化重新取色 */
  private onCoverChanged(): void {
    this.refreshScheme();
    this.loadBgCover();
  }

  /** 解码低分辨率封面用于背景模糊（与封面位共用缓存） */
  private loadBgCover(): void {
    if (this.cover.length === 0) {
      this.bgPm = undefined;
      this.bgDark = ThemeManager.resolvedDark;
      return;
    }
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx === undefined) {
      return;
    }
    CoverCache.loadExact(ctx, this.cover, 32).then((pm: image.PixelMap): void => {
      this.bgPm = pm;
      this.refreshBgTone();
    }).catch((err: Object): void => {
      PLOG.warn('bg cover load fail ' + JSON.stringify(err));
    });
  }

  private async refreshScheme(): Promise<void> {
    const hex: string = await loadSchemeColor(this.cover);
    this.schemeColor = hex;
    // 沉浸光感：光晕随曲目切换淡入，避免颜色跳变
    this.glowShow = false;
    const glow: GlowColors | null = await loadGlowColors(this.cover);
    this.glow = glow;
    this.glowShow = glow !== null;
  }

  /** P3-28 当前曲目格式 */
  private currentFormat(): TrackFormatInfo | null {
    const service: PlaybackService | null = PlaybackService.instance;
    return service !== null ? service.formatInfo : null;
  }

  private fmtQuality(): string {
    const info: TrackFormatInfo | null = this.currentFormat();
    return info !== null ? qualityNameOf(determineQualityTier(info)) : '';
  }

  private fmtSample(): string {
    const info: TrackFormatInfo | null = this.currentFormat();
    if (info === null || info.sampleRate === null || info.sampleRate <= 0) {
      return '—';
    }
    return `${(info.sampleRate / 1000).toFixed(1)}kHz`;
  }

  private fmtDepth(): string {
    const info: TrackFormatInfo | null = this.currentFormat();
    if (info === null || info.bitDepth === null || info.bitDepth <= 0) {
      return '—';
    }
    return `${info.bitDepth}bit`;
  }

  private fmtChannels(): string {
    const info: TrackFormatInfo | null = this.currentFormat();
    if (info === null || info.channels === null || info.channels <= 0) {
      return '—';
    }
    return `${info.channels} 声道`;
  }

  private fmtBitrate(): string {
    const info: TrackFormatInfo | null = this.currentFormat();
    if (info === null || info.bitrate === null || info.bitrate <= 0) {
      return '—';
    }
    return `${Math.round(info.bitrate / 1000)}kbps`;
  }

  private fmtCodec(): string {
    const info: TrackFormatInfo | null = this.currentFormat();
    return info !== null && info.codec !== null ? info.codec : '—';
  }

  @Builder
  formatRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor($r('app.color.color_text_secondary'))
        .layoutWeight(1)
      Text(value)
        .fontSize(13)
        .fontColor($r('app.color.color_text_primary'))
    }
    .width('100%')
  }

  @Builder
  formatDialog() {
    Column() {
      Column({ space: 10 }) {
        Text('音频格式')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
        Column({ space: 6 }) {
          this.formatRow('音质', this.fmtQuality())
          this.formatRow('编码', this.fmtCodec())
          this.formatRow('采样率', this.fmtSample())
          this.formatRow('位深', this.fmtDepth())
          this.formatRow('声道', this.fmtChannels())
          this.formatRow('码率', this.fmtBitrate())
        }
        .width('100%')
        Text('信号链')
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .width('100%')
        Column({ space: 4 }) {
          Text(`文件 · ${this.path}`)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text('↓')
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
          Text(`解码 · ${this.fmtCodec()}`)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
          Text('↓')
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
          Text(`输出 · ${this.fmtChannels()} · ${this.fmtSample()}`)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
        }
        .width('100%')
        Button('关闭')
          .width('100%')
          .backgroundColor($r('app.color.color_surface_elevated'))
          .fontColor($r('app.color.color_text_primary'))
          .onClick(() => {
            this.formatShow = false;
          })
      }
      .width('84%')
      .padding(16)
      .borderRadius(32)
      .backgroundColor(this.pureDarkOn ? '#C21A1C22' : '#C2FFFFFF')
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  /** 圆形图标钮：symbol/color 以取值函数传入，状态读取落在更新闭包内，图标才能随状态刷新 */
  @Builder
  buildIcon(symbol: () => Resource, size: number, color: () => ResourceColor,
    onClick: () => void, id?: string) {
    Button() {
      SymbolGlyph(symbol())
        .fontSize(size)
        .fontColor([color()])
    }
    .width(size + 22)
    .height(size + 22)
    .borderRadius((size + 22) / 2)
    .backgroundColor(Color.Transparent)
    .id(id ?? '')
    .onClick(() => {
      onClick();
    })
  }

  @Builder
  private timerPanel() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.moon'))
          .fontSize(20)
          .fontColor([$r('app.color.color_text_primary')])
        Text('睡眠定时器')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
      }
      .width('100%')
      .justifyContent(FlexAlign.Start)

      if (this.timerActive) {
        Text(this.timerEos ? '当前曲目结束后停止播放' :
          `剩余 ${fmtTime(this.timerRemainingMs)}`)
          .fontSize(13)
          .fontColor($r('app.color.color_accent'))
      }

      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
        ForEach(TIMER_PRESETS.filter((m: number): boolean => m > 0),
          (minutes: number) => {
            Button(`${minutes} 分钟`)
              .fontSize(13)
              .height(34)
              .padding({ left: 12, right: 12 })
              .borderRadius(17)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_primary'))
              .margin({ bottom: 8 })
              .onClick(() => {
                this.applyTimer(minutes, false);
              })
          }, (minutes: number): string => `preset_${minutes}`)
      }
      .width('100%')

      Row({ space: 8 }) {
        TextInput({ placeholder: '自定义分钟', text: this.timerCustom })
          .type(InputType.Number)
          .fontSize(13)
          .height(36)
          .layoutWeight(1)
          .borderRadius(18)
          .backgroundColor($r('app.color.color_surface_elevated'))
          .fontColor($r('app.color.color_text_primary'))
          .onChange((value: string): void => {
            this.timerCustom = value;
          })
        Button('确定')
          .fontSize(13)
          .height(36)
          .padding({ left: 14, right: 14 })
          .borderRadius(18)
          .backgroundColor($r('app.color.color_accent'))
          .fontColor(Color.White)
          .onClick(() => {
            const minutes: number = parseInt(this.timerCustom);
            if (!isNaN(minutes) && minutes > 0) {
              this.applyTimer(minutes, false);
              this.timerCustom = '';
            }
          })
      }
      .width('100%')

      Row({ space: 10 }) {
        Button('曲终停止')
          .fontSize(13)
          .height(36)
          .layoutWeight(1)
          .borderRadius(18)
          .backgroundColor($r('app.color.color_surface_elevated'))
          .fontColor($r('app.color.color_text_primary'))
          .onClick(() => {
            this.applyTimer(0, true);
          })
        Button('关闭定时')
          .fontSize(13)
          .height(36)
          .layoutWeight(1)
          .borderRadius(18)
          .backgroundColor($r('app.color.color_surface_elevated'))
          .fontColor($r('app.color.color_text_secondary'))
          .onClick(() => {
            this.applyTimer(0, false);
          })
      }
      .width('100%')
    }
    .padding(18)
    .width('86%')
    .borderRadius(32)
    .backgroundColor(this.pureDarkOn ? '#C21A1C22' : '#C2FFFFFF')
    .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
    .shadow({ radius: 24, color: '#40000000', offsetY: 6 })
  }

  /** 刷新多队列面板项 */
  private refreshSlots(): void {
    const svc: PlaybackService | null = PlaybackService.instance;
    this.slots = svc === null ? [] : svc.queueSlots;
  }

  @Builder
  private queuePanel() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.list_bullet'))
          .fontSize(18)
          .fontColor([$r('app.color.color_text_primary')])
        Text(this.queueItems.length > 0 ? `播放队列 · ${this.queueIndex + 1}/${this.queueItems.length}` :
          '播放队列')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
        Blank()
        Text(this.queueRemainingText())
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .margin({ right: 8 })
        Text('清空')
          .fontSize(13)
          .fontColor($r('app.color.color_accent'))
          .margin({ right: 8 })
          .onClick(() => {
            const svc: PlaybackService | null = PlaybackService.instance;
            if (svc !== null) {
              svc.clearQueueKeepCurrent();
              this.refreshQueue();
            }
          })
        this.buildIcon(() => $r('sys.symbol.xmark'), 16,
          () => $r('app.color.color_text_secondary'),
          (): void => {
            this.queueSheetShow = false;
          })
      }
      .width('100%')
      .padding({ left: 16, right: 8, top: 4, bottom: 8 })

      // P3-37 多队列切换行（实验性开关开启时显示）
      if (PreferencesManager.getBoolean(PrefBoolKey.MULTI_QUEUE)) {
        Row({ space: 6 }) {
          ForEach(this.slots, (slot: SlotView) => {
            Text(`${slot.name}${slot.pinned ? ' ★' : ''}`)
              .fontSize(12)
              .height(26)
              .padding({ left: 10, right: 10 })
              .borderRadius(8)
              .backgroundColor(slot.active ?
                $r('app.color.color_accent') : $r('app.color.color_cover_placeholder'))
              .fontColor(slot.active ? Color.White : $r('app.color.color_text_primary'))
              .onClick(() => {
                const svc: PlaybackService | null = PlaybackService.instance;
                if (svc !== null) {
                  svc.switchQueue(slot.id);
                  this.refreshSlots();
                  this.refreshQueue();
                }
              })
              .gesture(LongPressGesture({ repeat: false }).onAction(() => {
                const svc: PlaybackService | null = PlaybackService.instance;
                if (svc === null) {
                  return;
                }
                // 长按：活动队列置顶/取消；非活动队列删除（置顶中不可删）
                if (slot.active) {
                  svc.toggleQueuePin(slot.id);
                } else if (!svc.removeQueue(slot.id)) {
                  svc.toggleQueuePin(slot.id);
                }
                this.refreshSlots();
                this.refreshQueue();
              }))
          }, (slot: SlotView) => `${slot.id}`)
          SymbolGlyph($r('sys.symbol.plus'))
            .fontSize(16)
            .fontColor([$r('app.color.color_accent')])
            .onClick(() => {
              const svc: PlaybackService | null = PlaybackService.instance;
              if (svc !== null) {
                svc.newQueue();
                this.refreshSlots();
                this.refreshQueue();
              }
            })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 6 })
      }

      if (this.queueItems.length === 0) {
        Column() {
          Text('队列为空')
            .fontSize(14)
            .fontColor($r('app.color.color_text_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        List({ space: 2, scroller: this.queueScroller }) {
          ForEach(this.queueItems, (song: Song, index: number) => {
            ListItem() {
              Row({ space: 10 }) {
                if (index === this.queueIndex) {
                  SymbolGlyph($r('sys.symbol.music_note_radiowaves_left_and_right'))
                    .fontSize(16)
                    .fontColor([$r('app.color.color_accent')])
                } else {
                  Text(`${index + 1}`)
                    .fontSize(12)
                    .fontColor($r('app.color.color_text_secondary'))
                    .width(20)
                    .textAlign(TextAlign.Center)
                }
                Column({ space: 2 }) {
                  Text(song.title)
                    .fontSize(15)
                    .fontWeight(index === this.queueIndex ? FontWeight.Bold : FontWeight.Normal)
                    .fontColor(index === this.queueIndex ?
                      $r('app.color.color_accent') : $r('app.color.color_text_primary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(song.artist ?? '')
                    .fontSize(12)
                    .fontColor($r('app.color.color_text_secondary'))
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)

                this.buildIcon(() => $r('sys.symbol.xmark'), 14,
                  () => $r('app.color.color_text_secondary'), (): void => {
                    this.queueRemove(index);
                  })
              }
              .width('100%')
              .height(56)
              .padding({ left: 12, right: 8 })
              .borderRadius(16)
              .backgroundColor(index === this.queueIndex || this.qMenuIdx === index ?
                $r('app.color.color_surface_elevated') : Color.Transparent)
              // 长按弹排序/删除动作条（sheet 层内拖拽手势不可靠）
              .gesture(LongPressGesture({ repeat: false }).onAction(() => {
                console.info('qmenu open idx=' + index);
                this.qMenuIdx = index;
              }))
              .onClick(() => {
                this.queueClick(index);
              })
            }
          }, (song: Song): string => song.path + '_' + song.title)
        }
        .layoutWeight(1)
        .padding({ left: 8, right: 8 })
        .scrollBar(BarState.Auto)
      }
      if (this.qMenuIdx >= 0) {
        Column({ space: 10 }) {
          Text(this.qMenuIdx >= 0 && this.qMenuIdx < this.queueItems.length ?
            this.queueItems[this.qMenuIdx].title : '')
            .fontSize(14)
            .fontColor($r('app.color.color_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Row({ space: 10 }) {
            Button('上移')
              .fontSize(13)
              .height(34)
              .borderRadius(17)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_primary'))
              .onClick(() => {
                this.queueMoveBy(-1);
              })
            Button('下移')
              .fontSize(13)
              .height(34)
              .borderRadius(17)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_primary'))
              .onClick(() => {
                this.queueMoveBy(1);
              })
            Button('删除')
              .fontSize(13)
              .height(34)
              .borderRadius(17)
              .backgroundColor($r('app.color.color_accent'))
              .fontColor(Color.White)
              .onClick(() => {
                this.queueRemove(this.qMenuIdx);
                this.qMenuIdx = -1;
              })
            Button('取消')
              .fontSize(13)
              .height(34)
              .borderRadius(17)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_secondary'))
              .onClick(() => {
                this.qMenuIdx = -1;
              })
          }
        }
        .padding(18)
        .width('86%')
        .borderRadius(32)
        .backgroundColor(this.pureDarkOn ? '#C21A1C22' : '#C2FFFFFF')
        .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.color_page_background'))
  }

  /** 队列行相对移动 */
  private queueMoveBy(delta: number): void {
    const idx: number = this.qMenuIdx;
    console.info('queueMoveBy idx=' + idx + ' delta=' + delta);
    const target: number = idx + delta;
    if (idx < 0 || target < 0 || target >= this.queueItems.length) {
      return;
    }
    const svc: PlaybackService | null = PlaybackService.instance;
    if (svc !== null) {
      svc.coordinatorRef.queueRef().move(idx, target);
    }
    this.refreshQueue();
    this.qMenuIdx = -1;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 背景层：封面大幅模糊铺底（纯黑模式下退回纯色）
      if (this.cover.length > 0 && !this.pureDarkOn) {
        // 封面铺满后整体模糊，作为页面底色
        // 平均色打底：封面上下明暗差异大，先铺一层同色背景再叠模糊图
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(this.bgAvg)
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .hitTestBehavior(HitTestMode.None)
        if (this.bgPm !== undefined) {
          // 低分辨率缩略图放大铺底，天然得到均匀模糊，且不依赖缩放/位移修饰
          Image(this.bgPm)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .interpolation(ImageInterpolation.High)
            // 32px 源图放大后已接近纯色块，轻模糊抹掉插值条带
            .blur(60)
            // 压低不透明度，让底色成为主调，明暗差收窄后前景色才稳定可读
            .opacity(0.42)
            .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
            .hitTestBehavior(HitTestMode.None)
        }
        // 蒙层：沿前景方向再压一层，进一步收窄明暗差
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: this.bgDark ?
              [['#1F000000', 0], ['#0F000000', 0.5], ['#24000000', 1]] :
              [['#1FFFFFFF', 0], ['#0FFFFFFF', 0.5], ['#24FFFFFF', 1]]
          })
          .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
          .hitTestBehavior(HitTestMode.None)
      }
      Column() {
        // 沉浸光感：封面主色晕染层（封面后光晕 + 底部升腾），随曲目切换淡入
        if (this.glow !== null) {
          Column() {
            Column()
              .width('100%')
              .height('100%')
              .radialGradient({
                center: ['50%', '14%'],
                radius: '55%',
                colors: [[withAlpha(this.glow.vivid, ThemeManager.resolvedDark ? 0.14 : 0.10), 0],
                  ['#00000000', 1]]
              })
            Column()
              .width('100%')
              .height('100%')
              .linearGradient({
                angle: 270,
                colors: [[withAlpha(this.glow.soft, ThemeManager.resolvedDark ? 0.16 : 0.12), 0],
                  ['#00000000', 0.62]]
              })
          }
          .width('100%')
          .height('100%')
          .position({ x: 0, y: 0 })
          .hitTestBehavior(HitTestMode.None)
          .opacity(this.glowShow ? 1 : 0)
          .animation({ duration: 500, curve: Curve.EaseInOut })
        }
        // 顶栏：收起 + 睡眠定时器 + 播放设备
        Row() {
          this.buildIcon(() => $r('sys.symbol.chevron_down'), 22, () => this.fg1(),
            (): void => {
              this.onClose();
            }, 'player_collapse')
          Blank()
          this.buildIcon(() => $r('sys.symbol.moon_z'), 20,
            () => this.timerActive ? this.accentFg() : this.fg1(),
            (): void => {
              this.timerPanelShow = true;
            }, 'player_timer')
          // 播放设备入口：系统投播选择器（扬声器/蓝牙/智能音箱等）
          AVCastPicker({
            customPicker: (): void => this.devicePickerBuilder(),
            onStateChange: (state: AVCastPickerState): void => {
              PLOG.info('device picker state=' + state);
            }
          })
            .width(42)
            .height(42)
            .margin({ left: 8 })
        }
        .width('100%')
        .padding({ left: 12, right: 16, top: 8 })

        // 封面 + 标题 + 艺术家；歌词层开启时该区域改为歌词列表，下方布局不变
        if (this.showLyrics) {
          Column() {
            LyricsViewV2({
              lyrics: this.lyrics,
              currentMs: this.currentMs,
              playing: this.playing,
              bgDark: this.bgDark,
              onSeek: (ms: number): void => {
                PlaybackService.instance?.seekTo(ms);
              },
              onBlankTap: (): void => {
                PLOG.info('blank tap -> back to cover');
                this.showLyrics = false;
              }
            })
              .width('100%')
              .layoutWeight(1)
          }
          .width('100%')
          .layoutWeight(1)
          .onClick(() => {
            // 歌词区空白处点击切回封面（歌词行自身点击消费，仅 seek）
            PLOG.info('blank tap -> back to cover');
            this.showLyrics = false;
          })
        } else {
          Column({ space: 18 }) {
          VinylCover({ coverPath: this.cover, side: 272, playing: this.playing,
            rotating: this.discRotation, bgDark: this.bgDark,
            onTap: (): void => {
              // 封面点击切换歌词层（歌曲详情改由其他入口进入）
              this.showLyrics = !this.showLyrics;
            } })
          Column({ space: 6 }) {
            if (this.title.length > 16) {
              Marquee({ start: true, loop: -1, src: this.title })
                .fontSize(20)
                .fontWeight(this.boldTitle ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.fg1())
                .width('86%')
                .height(28)
                .onClick(() => {
                  this.openAlbumDetail();
                })
            } else {
              Text(this.title)
                .fontSize(20)
                .fontWeight(this.boldTitle ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.fg1())
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .textAlign(this.centeredTitle ? TextAlign.Center : TextAlign.Start)
                .width('86%')
                .height(28)
                .onClick(() => {
                  this.openAlbumDetail();
                })
            }
            // 固定行高：艺术家为空时占位，避免切歌时布局上下跳动
            Text(this.artist)
              .fontSize(15)
              .fontColor(this.fg2())
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .textAlign(this.centeredTitle ? TextAlign.Center : TextAlign.Start)
              .width('86%')
              .height(20)
              .onClick(() => {
                this.openArtistDetail();
              })
            // P3-28 音质徽标：点击看格式详情与信号链；恒渲染固定高度，无信息时透明占位，避免切歌时布局上下跳动
            Text(this.formatText)
              .fontSize(12)
              .fontColor(this.accentFg())
              .padding({ left: 10, right: 10, top: 4, bottom: 4 })
              .borderRadius(8)
              .backgroundColor(this.pillBg())
              .height(24)
              .opacity(this.formatText.length > 0 ? 1 : 0)
              .margin({ top: 4 })
              .onClick(() => {
                if (this.formatText.length > 0) {
                  this.formatShow = true;
                }
              })
          }
          .alignItems(HorizontalAlign.Center)
        }
        }
        Column() {

          // P3-24 进度条：拖动预览，松手定位
          Row({ space: 10 }) {
            Text(fmtTime(this.sliderValue))
              .fontSize(11)
              .fontColor(this.fg2())
              .width(40)
              .textAlign(TextAlign.Start)
            Slider({ value: this.sliderValue, min: 0, max: this.sliderMax,
              style: SliderStyle.OutSet })
              .layoutWeight(1)
              .selectedColor(this.accentFg())
              .trackColor(this.trackFg())
              .blockSize({ width: 16, height: 16 })
              .onChange((value: number, mode: SliderChangeMode): void => {
                if (mode === SliderChangeMode.Begin) {
                  this.dragging = true;
                }
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.dragging = false;
                  PlaybackService.instance?.seekTo(value);
                  this.sliderValue = value;
                } else if (this.dragging) {
                  this.sliderValue = value;
                }
              })
            Text(fmtTime(this.sliderMax))
              .fontSize(11)
              .fontColor(this.fg2())
              .width(40)
              .textAlign(TextAlign.End)
          }
          .width('92%')
          .padding({ top: 6 })

          // P3-25 播放控制排：长按快退/快进
          Row({ space: 44 }) {
            Stack() {
              this.buildIcon(() => $r('sys.symbol.backward_end_fill'), 28,
                () => this.fg1(), (): void => {
                  PlaybackService.instance?.previous();
                }, 'player_prev')
            }
            .gesture(LongPressGesture({ repeat: false })
              .onAction(() => {
                this.skipBackward();
              }))

            Button() {
              SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') :
                $r('sys.symbol.play_fill'))
                .fontSize(32)
                .fontColor([this.bgDark ? '#E6000000' : '#F2FFFFFF'])
            }
            .width(76)
            .height(76)
            .borderRadius(38)
            .backgroundColor(this.bgDark ? '#F2FFFFFF' : '#E6000000')
            .shadow({ radius: 12, color: '#22000000', offsetY: 3 })
            .id('player_toggle')
            .onClick(() => {
              PlaybackService.instance?.playPauseToggle();
            })

            Stack() {
              this.buildIcon(() => $r('sys.symbol.forward_end_fill'), 28,
                () => this.fg1(), (): void => {
                  PlaybackService.instance?.next();
                }, 'player_next')
            }
            .gesture(LongPressGesture({ repeat: false })
              .onAction(() => {
                this.skipForward();
              }))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 10 })

          // P3-26 底栏：歌词 / 播放模式 / 收藏 / 队列
          Row() {
            this.buildIcon(() => $r('sys.symbol.lyrics_square'), 20,
              () => this.showLyrics ? this.accentFg()
                : this.fg2(), (): void => {
                this.showLyrics = !this.showLyrics;
              })
            Blank()
            this.buildIcon(() => this.modeGlyph(), 20,
              () => this.shuffleOn || this.repeatMode !== RepeatMode.Off ?
                this.accentFg() : this.fg2(), (): void => {
                this.cyclePlayMode();
              }, 'player_mode')
            Blank()
            this.buildIcon(() => this.isFavorite ? $r('sys.symbol.heart_fill') :
              $r('sys.symbol.heart'), 20,
              () => this.isFavorite ? this.heartFg() : this.fg2(),
              (): void => {
                this.toggleFavorite();
              }, 'player_favorite')
            Blank()
            this.buildIcon(() => $r('sys.symbol.list_bullet'), 20,
              () => this.fg2(), (): void => {
                this.refreshQueue();
                this.queueSheetShow = true;
                this.refreshSlots();
                setTimeout(() => {
                  if (this.queueIndex >= 0) {
                    this.queueScroller.scrollToIndex(this.queueIndex);
                  }
                }, 80);
              }, 'player_queue')
          }
          .width('92%')
          .height(54)
          .padding({ left: 18, right: 18 })
          // 不铺底：控件直接压在封面模糊背景上

          .margin({ top: 8, bottom: 26 })
        }
        .layoutWeight(this.showLyrics ? 0 : 1)
        .width('100%')
        .justifyContent(FlexAlign.End)
        .padding({ bottom: 6 })
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.immTop, bottom: this.immBottom })
      .backgroundColor((this.cover.length > 0 && !this.pureDarkOn) ? Color.Transparent :
        (this.schemeColor.length > 0 ? this.schemeColor :
          (this.pureDarkOn ? '#000000' : $r('app.color.color_page_background'))))
      .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 24 })
        .onActionStart((event: GestureEvent): void => {
          this.panStartY = event.fingerList[0].globalY;
        })
        .onActionUpdate((event: GestureEvent): void => {
          this.dragY = Math.max(0, event.fingerList[0].globalY - this.panStartY);
        })
        .onActionEnd((_event: GestureEvent): void => {
          if (this.dragY > 100) {
            this.dragY = 0;
            this.onClose();
          } else {
            this.dragY = 0;
          }
        }))

      if (this.timerPanelShow) {
        // 遮罩：点击空白关闭定时器浮层（位于浮层之下、主内容之上）
        Column()
          .width('100%')
          .height('100%')
          .onClick(() => {
            this.timerPanelShow = false;
          })
        this.timerPanel()
      }
      if (this.formatShow) {
        this.formatDialog()
      }
    }
    .width('100%')
    .height('100%')
    // 下拉整体位移：背景与内容一起走，不再只剩背景留在原地
    .offset({ y: this.dragY })
    .animation({ duration: 300, curve: Curve.EaseOut })
    // 铺满状态栏/导航条区域，避免底层页面从边缘透出
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .bindSheet(this.queueSheetShow, this.queuePanel(), {
      height: 560,
      showClose: false,
      onDisappear: (): void => {
        this.queueSheetShow = false;
      }
    })
  }

  /** 采样背景图平均亮度，决定前景用浅色还是深色 */
  private async refreshBgTone(): Promise<void> {
    if (this.pureDarkOn) {
      this.bgDark = true;
      return;
    }
    const pm: image.PixelMap | undefined = this.bgPm;
    if (pm === undefined) {
      this.bgDark = ThemeManager.resolvedDark;
      return;
    }
    try {
      const info: image.ImageInfo = await pm.getImageInfo();
      const bytes: number = info.size.width * info.size.height * 4;
      const buf: ArrayBuffer = new ArrayBuffer(bytes);
      await pm.readPixelsToBuffer(buf);
      const data: Uint8Array = new Uint8Array(buf);
      const px: number = bytes / 4;
      let r: number = 0;
      let g: number = 0;
      let b: number = 0;
      for (let i = 0; i < bytes; i += 4) {
        r += data[i];
        g += data[i + 1];
        b += data[i + 2];
      }
      r = Math.round(r / px);
      g = Math.round(g / px);
      b = Math.round(b / px);
      this.bgAvg = '#' + this.toHex(r) + this.toHex(g) + this.toHex(b);
      const lum: number = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
      this.bgDark = lum < 0.5;
    } catch (err) {
      this.bgDark = ThemeManager.resolvedDark;
    }
  }

  private toHex(v: number): string {
    const h: string = v.toString(16);
    return h.length < 2 ? '0' + h : h;
  }

  /** 主前景色：暗背景取浅色，亮背景取深色 */
  private fg1(): ResourceColor {
    return this.bgDark ? '#F2FFFFFF' : '#E6000000';
  }

  /** 次前景色 */
  private fg2(): ResourceColor {
    return this.bgDark ? '#B8FFFFFF' : '#8C000000';
  }

  /** 半透明胶囊底色 */
  private pillBg(): ResourceColor {
    return this.bgDark ? '#29FFFFFF' : '#17000000';
  }

  /** 强调色：暗背景用更亮的粉，亮背景沿用主题色 */
  private accentFg(): ResourceColor {
    return this.bgDark ? '#FF8C9F' : '#F43F5E';
  }

  /** 收藏红心色：暗底用亮红、亮底用正红，两种封面背景下都醒目 */
  private heartFg(): ResourceColor {
    return this.bgDark ? '#FF453A' : '#FF3B30';
  }

  /** 进度条轨道 */
  private trackFg(): ResourceColor {
    return this.bgDark ? '#38FFFFFF' : '#29000000';
  }

  /** 切换系统栏配色：沉浸 = 全透明，退出 = 回到全局页面底色 */
  private setSystemBarsImmersion(immersive: boolean): void {
    if (!immersive) {
      EntryAbility.applyWindowChrome(ThemeManager.resolvedDark, ThemeManager.pureBlack);
      return;
    }
    const win: window.Window | null = EntryAbility.mainWindow;
    if (win === null) {
      return;
    }
    const content: string = (ThemeManager.resolvedDark || ThemeManager.pureBlack) ?
      '#E5FFFFFF' : '#E5000000';
    try {
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: content,
        navigationBarColor: '#00000000',
        navigationBarContentColor: content
      });
    } catch (err) {
      // 系统栏设置失败不影响页面展示
    }
  }

  /** 查询状态栏/导航条避让区（px→vp），沉浸式播放页上下留白用 */
  private queryImmersiveInsets(): void {
    const win: window.Window | null = EntryAbility.mainWindow;
    if (win === null) {
      return;
    }
    try {
      const sys: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav: window.AvoidArea =
        win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      const ui: UIContext = this.getUIContext();
      this.immTop = ui.px2vp(sys.topRect.height);
      this.immBottom = ui.px2vp(nav.bottomRect.height);
    } catch (err) {
      // 避让区查询失败时按 0 处理，布局退化为非沉浸
    }
  }

  /** 播放设备入口自定义外观 */
  @Builder
  devicePickerBuilder() {
    Column() {
      SymbolGlyph($r('sys.symbol.statusbar_cast'))
        .fontSize(20)
        .fontColor([this.fg1()])
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 播放模式槽字形：随机 / 单曲循环 / 列表循环 / 顺序 */
  private modeGlyph(): Resource {
    if (this.shuffleOn) {
      return $r('sys.symbol.shuffle');
    }
    if (this.repeatMode === RepeatMode.One) {
      return $r('sys.symbol.repeat_1');
    }
    if (this.repeatMode === RepeatMode.All) {
      return $r('sys.symbol.repeat');
    }
    return $r('sys.symbol.order_play');
  }

  /** 播放模式单槽循环：顺序 → 随机 → 列表循环 → 单曲循环 → 顺序 */
  private cyclePlayMode(): void {
    if (this.shuffleOn) {
      // 随机 → 列表循环：恢复原顺序并进入循环
      this.restoreShuffledOrder();
      const service: PlaybackService | null = PlaybackService.instance;
      this.repeatMode = service?.cycleRepeat() ?? this.repeatMode;
      return;
    }
    if (this.repeatMode === RepeatMode.Off) {
      // 顺序 → 随机
      this.toggleShuffle();
      return;
    }
    // 列表循环 → 单曲循环 → 顺序
    const service: PlaybackService | null = PlaybackService.instance;
    this.repeatMode = service?.cycleRepeat() ?? this.repeatMode;
  }

}
