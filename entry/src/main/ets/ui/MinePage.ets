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

import { EventBus, Events } from '../common/EventBus';
import { Routes } from '../common/Routes';
import uiMaterial from '@ohos.arkui.uiMaterial';
import { LibraryStats, LibraryStore } from '../data/LibraryStore';
import { MaterialKit } from './Material';
import { Song } from '../model/LibraryEntities';
import { PlaybackService } from '../playback/PlaybackService';
import { CoverThumb } from './CoverThumb';
import { SettingsPage } from '../pages/SettingsPage';
import { SongRow } from './SongRow';
import { TopBar } from './TopBar';

/** 最近聆听在页面上展示的条数 */
const RECENT_PREVIEW: number = 5;
/** 热力图月份刻度 */
class MonthTick {
  week: number = 0;
  label: string = '';
}

/** 活跃度热力图展示的周数 */
const HEAT_WEEKS: number = 52;
/** 格子边长与间距 */
const HEAT_SIZE: number = 10;
const HEAT_GAP: number = 2.5;

/**
 * 我的：库统计 + 收藏/播放统计入口 + 最近聆听 + 设置/关于
 */
@Component
export struct MinePage {
  stack: NavPathStack | null = null;
  @State private statSongs: number = 0;
  @State private statAlbums: number = 0;
  @State private statArtists: number = 0;
  @State private statPlays: number = 0;
  @State private statFavorites: number = 0;
  @State private statListenedMs: number = 0;
  @State private recent: Song[] = [];
  /** 0 概览 1 设置：标题栏分段（Index 承载）经全局键双向同步 */
  @StorageLink('mineSegment') private segment: number = 0;
  /** 热力图每格播放次数，-1 表示未来日期 */
  @State private activityDays: number[] = [];
  @State private activityTotal: number = 0;
  // 热力图卡片区域：它自己横向滚动，避免同时触发分段切换
  private heatTopVp: number = 0;
  private heatBottomVp: number = 0;
  private panStartY: number = 0;
  // 卡片的光感材质（不支持时为 undefined，回退到纯色）
  private cardMaterial: uiMaterial.Material | undefined = MaterialKit.regular($r('app.color.color_material_tint'));
  @State private monthTicks: MonthTick[] = [];
  /** 点格子查看当天播放 */
  @State private daySheet: boolean = false;
  @State private dayTitle: string = '';
  @State private daySongs: Song[] = [];
  @StorageProp('pureDarkOn') private pureDarkOn: boolean = false;
  private weekIndexes: number[] = [];
  private heatScroller: Scroller = new Scroller();
  private overviewScroller: Scroller = new Scroller();
  /** 状态栏高度（px）：全屏布局下页面自己让位 */
  @StorageProp('insetTopPx') private insetTopPx: number = 0;
  private dayIndexes: number[] = [0, 1, 2, 3, 4, 5, 6];
  private levelIndexes: number[] = [0, 1, 2, 3, 4];
  private libraryListener: (payload?: Object) => void = (): void => {
    this.reload();
  };
  private playbackListener: (payload?: Object) => void = (): void => {
    this.reload();
  };

  aboutToAppear(): void {
    for (let i: number = 0; i < HEAT_WEEKS; i++) {
      this.weekIndexes.push(i);
    }
    this.reload();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  private async reload(): Promise<void> {
    const st: LibraryStats = await LibraryStore.stats();
    this.statSongs = st.songs;
    this.statAlbums = st.albums;
    this.statArtists = st.artists;
    this.statPlays = st.plays;
    this.statFavorites = st.favorites;
    this.statListenedMs = st.listenedMs;
    console.info(`mine stats ${this.statSongs}/${this.statAlbums}/${this.statPlays}/${this.statListenedMs}`);
    this.recent = await LibraryStore.recentPlayed(RECENT_PREVIEW);
    await this.loadActivity();
  }

  /** 最近 20 周（周一为列首）逐日播放次数 */
  private async loadActivity(): Promise<void> {
    const today: Date = new Date();
    const dow: number = (today.getDay() + 6) % 7;
    const start: Date = new Date(today.getFullYear(), today.getMonth(),
      today.getDate() - dow - (HEAT_WEEKS - 1) * 7);
    const map: Map<string, number> = await LibraryStore.activity(LibraryStore.dayKey(start));
    const days: number[] = [];
    const ticks: MonthTick[] = [];
    let total: number = 0;
    for (let i: number = 0; i < HEAT_WEEKS * 7; i++) {
      const d: Date = new Date(start.getFullYear(), start.getMonth(), start.getDate() + i);
      if (d.getTime() > today.getTime()) {
        days.push(-1);
        continue;
      }
      const n: number = map.get(LibraryStore.dayKey(d)) ?? 0;
      total += n;
      days.push(n);
      // 每月 1 号所在列标出月份
      if (d.getDate() === 1) {
        const tick: MonthTick = new MonthTick();
        tick.week = Math.floor(i / 7);
        tick.label = `${d.getMonth() + 1}月`;
        ticks.push(tick);
      }
    }
    this.activityDays = days;
    this.monthTicks = ticks;
    this.activityTotal = total;
    console.info(`mine activity days=${days.length} total=${total}`);
    // 一年格子超出屏幕宽度：默认停在最近的一周
    this.heatScroller.scrollEdge(Edge.End);
  }

  private heatColor(count: number): ResourceColor {
    if (count <= 0) {
      return this.pureDarkOn ? '#1FFFFFFF' : '#1F000000';
    }
    if (count === 1) {
      return '#59F43F5E';
    }
    if (count === 2) {
      return '#8CF43F5E';
    }
    if (count === 3) {
      return '#BFF43F5E';
    }
    return '#F43F5E';
  }

  /** 格子序号 → 日期（相对当前周回溯） */
  private dateOfIndex(index: number): Date {
    const today: Date = new Date();
    const dow: number = (today.getDay() + 6) % 7;
    return new Date(today.getFullYear(), today.getMonth(),
      today.getDate() - dow - (HEAT_WEEKS - 1) * 7 + index);
  }

  private openDay(index: number): void {
    if (index < 0 || index >= this.activityDays.length || (this.activityDays[index] ?? -1) < 0) {
      return;
    }
    const d: Date = this.dateOfIndex(index);
    const weekday: string = ['一', '二', '三', '四', '五', '六', '日'][(d.getDay() + 6) % 7];
    this.dayTitle = `${d.getMonth() + 1} 月 ${d.getDate()} 日 · 周${weekday}`;
    this.daySongs = [];
    this.daySheet = true;
    LibraryStore.songsOn(LibraryStore.dayKey(d)).then((list: Song[]) => {
      this.daySongs = list;
    });
  }

  private openList(mode: string): void {
    if (this.stack !== null) {
      this.stack.pushPathByName(Routes.COLLECTION, mode);
    }
  }

  private playRecent(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && this.recent.length > 0) {
      service.playQueue(this.recent, index);
    }
  }

  private listenedText(): string {
    const minutes: number = Math.floor(this.statListenedMs / 60000);
    if (minutes <= 0) {
      return '0 分钟';
    }
    if (minutes < 60) {
      return `${minutes} 分钟`;
    }
    const hours: number = Math.floor(minutes / 60);
    const rest: number = minutes % 60;
    return rest === 0 ? `${hours} 时` : `${hours} 时 ${rest} 分`;
  }

  @Builder
  heatmap() {
    Column({ space: 12 }) {
      Row() {
        Text('聆听活跃度')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
        Blank()
        Text(`近 ${HEAT_WEEKS} 周 · ${this.activityTotal} 次`)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .width('100%')

      // 一年 52 周 × 7 天，宽度超出卡片时可横向滑动
      Scroll(this.heatScroller) {
        Column({ space: 4 }) {
          // 月份刻度：跟随列位置滚动
          Stack({ alignContent: Alignment.TopStart }) {
            ForEach(this.monthTicks, (t: MonthTick) => {
              Text(t.label)
                .fontSize(9)
                .fontColor($r('app.color.color_text_secondary'))
                .position({ x: t.week * (HEAT_SIZE + HEAT_GAP), y: 0 })
            }, (t: MonthTick) => `mt-${t.week}`)
          }
          .width(HEAT_WEEKS * (HEAT_SIZE + HEAT_GAP) - HEAT_GAP)
          .height(12)

          Row({ space: HEAT_GAP }) {
            ForEach(this.weekIndexes, (w: number) => {
              Column({ space: HEAT_GAP }) {
                ForEach(this.dayIndexes, (r: number) => {
                  HeatCell({
                    level: this.activityDays[w * 7 + r] ?? -1,
                    dark: this.pureDarkOn,
                    onSelect: (): void => {
                      this.openDay(w * 7 + r);
                    }
                  })
                }, (r: number) => `d-${w}-${r}`)
              }
            }, (w: number) => `w-${w}`)
          }
          .width(HEAT_WEEKS * (HEAT_SIZE + HEAT_GAP) - HEAT_GAP)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)

      Row({ space: 4 }) {
        Text('少')
          .fontSize(10)
          .fontColor($r('app.color.color_text_secondary'))
        ForEach(this.levelIndexes, (lv: number) => {
          HeatCell({ level: lv, dark: this.pureDarkOn })
        }, (lv: number) => `lv-${lv}`)
        Text('多')
          .fontSize(10)
          .fontColor($r('app.color.color_text_secondary'))
        Blank()
        Text('周一在上')
          .fontSize(10)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding(16)
    .backgroundColor($r('app.color.color_surface'))
    .borderRadius(16)
    .systemMaterial(this.cardMaterial)
    .onAreaChange((oldArea: Area, newArea: Area): void => {
      this.heatTopVp = newArea.globalPosition.y as number;
      this.heatBottomVp = this.heatTopVp + (newArea.height as number);
    })
  }

  @Builder
  sectionHeader(title: string, actionText: string, onAction: () => void) {
    Row() {
      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
      Blank()
      if (actionText.length > 0) {
        Text(actionText)
          .fontSize(13)
          .fontColor($r('app.color.color_text_secondary'))
          .onClick((): void => {
            onAction();
          })
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 16, bottom: 10 })
  }

  @Builder
  recentRow(song: Song, index: number) {
    Row({ space: 12 }) {
      CoverThumb({ path: song.coverPath ?? '', side: 44, radius: 8 })
        .width(44)
        .height(44)
      Column({ space: 2 }) {
        Text(song.title)
          .fontSize(15)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('app.color.color_text_primary'))
        Text(song.artist ?? '未知艺术家')
          .fontSize(12)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .fontColor($r('app.color.color_text_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height(60)
    .padding({ left: 16, right: 16 })
    .onClick((): void => {
      this.playRecent(index);
    })
  }

  @Builder
  daySheetBuilder() {
    Column() {
      Row() {
        Text(this.dayTitle)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
        Blank()
        Text(`${this.daySongs.length} 首`)
          .fontSize(13)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 12 })

      if (this.daySongs.length === 0) {
        Text('当天没有播放记录')
          .fontSize(13)
          .fontColor($r('app.color.color_text_secondary'))
          .padding({ left: 20, top: 8 })
          .width('100%')
      } else {
        List({ space: 0 }) {
          ForEach(this.daySongs, (song: Song, index: number) => {
            ListItem() {
              Row({ space: 12 }) {
                CoverThumb({ path: song.coverPath ?? '', side: 44, radius: 8 })
                  .width(44)
                  .height(44)
                Column({ space: 2 }) {
                  Text(song.title)
                    .fontSize(15)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .fontColor($r('app.color.color_text_primary'))
                  Text(song.artist ?? '未知艺术家')
                    .fontSize(12)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .fontColor($r('app.color.color_text_secondary'))
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
              }
              .width('100%')
              .height(64)
              .padding({ left: 16, right: 16 })
              .onClick((): void => {
                this.daySheet = false;
                PlaybackService.instance?.playQueue(this.daySongs, index);
              })
            }
          }, (song: Song) => song.path)
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  statsCard() {
    Column() {
      Row() {
        MetricCell({ label: '歌曲', value: `${this.statSongs}` })
        MetricCell({ label: '专辑', value: `${this.statAlbums}` })
        MetricCell({ label: '艺术家', value: `${this.statArtists}` })
      }
      .width('100%')
      .padding({ top: 16, bottom: 12 })

      Divider()
        .color($r('app.color.color_divider'))
        .margin({ left: 12, right: 12 })

      Row() {
        MetricCell({ label: '播放次数', value: `${this.statPlays}` })
        MetricCell({ label: '累计收听', value: this.listenedText() })
        MetricCell({ label: '收藏', value: `${this.statFavorites}` })
      }
      .width('100%')
      .padding({ top: 12, bottom: 16 })
    }
    .width('100%')
    .backgroundColor($r('app.color.color_surface'))
    .borderRadius(16)
    .systemMaterial(this.cardMaterial)
    .clip(true)
  }

  build() {
    // 顶部栏浮在内容之上，内容从它下方滚过，形成半透明渐变效果
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        if (this.segment === 0) {
          Scroll(this.overviewScroller) {
            Column({ space: 12 }) {
              this.statsCard()
              this.heatmap()

              // 收藏与统计入口
              Column() {
                EntryRow({
                  icon: $r('sys.symbol.heart_fill'),
                  label: '我的最爱',
                  detail: `${this.statFavorites} 首`,
                  onOpen: (): void => {
                    this.openList('favorite');
                  }
                })
                EntryRow({
                  icon: $r('sys.symbol.play_fill'),
                  label: '最常播放',
                  detail: '',
                  onOpen: (): void => {
                    this.openList('most');
                  }
                })
                EntryRow({
                  icon: $r('sys.symbol.list_bullet'),
                  label: '聆听记录',
                  detail: '',
                  onOpen: (): void => {
                    this.openList('history');
                  }
                })
              }
              .width('100%')
              .backgroundColor($r('app.color.color_surface'))
              .borderRadius(16)
              .systemMaterial(this.cardMaterial)
              .clip(true)

              // 最近聆听
              this.sectionHeader('最近聆听', this.recent.length > 0 ? '全部 ›' : '', (): void => {
                this.openList('history');
              })
              if (this.recent.length === 0) {
                Text('还没有播放记录')
                  .fontSize(13)
                  .fontColor($r('app.color.color_text_secondary'))
                  .width('100%')
                  .padding({ left: 16, right: 16, bottom: 8 })
              } else {
                ForEach(this.recent, (song: Song, index: number) => {
                  this.recentRow(song, index)
                }, (song: Song) => song.path)
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: TopBar.HEIGHT + 10, bottom: 170 })
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .align(Alignment.Top)
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ x: -16 }))
            .animation({ duration: 200, curve: Curve.EaseOut }))
      } else {
        Column() {
          SettingsPage({ embedded: true, showTitle: false, ownerStack: this.stack })
        }
          .width('100%')
          .height('100%')
          .transition(TransitionEffect.OPACITY
            .combine(TransitionEffect.translate({ x: 16 }))
            .animation({ duration: 200, curve: Curve.EaseOut }))
        }
      }
      .width('100%')
      .height('100%')
      .gesture(PanGesture({ direction: PanDirection.Horizontal, distance: 40 })
        .onActionStart((event: GestureEvent): void => {
          this.panStartY = event.fingerList.length > 0 ? event.fingerList[0].globalY : 0;
        })
        .onActionEnd((event: GestureEvent): void => {
          // 起点在热力图卡片内时交给热力图自己横向滚动
          if (this.panStartY >= this.heatTopVp && this.panStartY <= this.heatBottomVp) {
            return;
          }
          if (event.offsetX <= -40 && this.segment === 0) {
            this.segment = 1;
          } else if (event.offsetX >= 40 && this.segment === 1) {
            this.segment = 0;
          }
        }))
    }
    .width('100%')
    .height('100%')
    // 内容延伸到主页标题栏之下，状态栏让位由页面自己处理
    .padding({ top: px2vp(this.insetTopPx) })
    .bindSheet(this.daySheet, this.daySheetBuilder(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      showClose: false,
      backgroundColor: $r('app.color.color_page_background'),
      onDisappear: (): void => {
        this.daySheet = false;
      }
    })
  }
}

/** 统计卡单格：数值随状态更新 */
@Component
struct MetricCell {
  @Prop label: string = '';
  @Prop value: string = '';

  build() {
    Column({ space: 6 }) {
      Text(this.value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
      Text(this.label)
        .fontSize(12)
        .fontColor($r('app.color.color_text_secondary'))
    }
    .layoutWeight(1)
  }
}

/** 热力图单格 */
@Component
struct HeatCell {
  @Prop level: number = -1;
  @Prop dark: boolean = false;
  onSelect: () => void = (): void => {};

  private fill(): ResourceColor {
    if (this.level <= 0) {
      return this.dark ? '#1FFFFFFF' : '#1F000000';
    }
    if (this.level === 1) {
      return '#59F43F5E';
    }
    if (this.level === 2) {
      return '#8CF43F5E';
    }
    if (this.level === 3) {
      return '#BFF43F5E';
    }
    return '#F43F5E';
  }

  build() {
    Column()
      .width(HEAT_SIZE)
      .height(HEAT_SIZE)
      .borderRadius(2)
      .backgroundColor(this.level < 0 ? Color.Transparent : this.fill())
      .onClick((): void => {
        this.onSelect();
      })
  }
}

/** 概览入口行 */
@Component
struct EntryRow {
  @Prop icon: Resource = $r('app.media.startIcon');
  @Prop label: string = '';
  @Prop detail: string = '';
  onOpen: () => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      SymbolGlyph(this.icon)
        .fontSize(20)
        .fontColor([$r('app.color.color_accent')])
      Text(this.label)
        .fontSize(15)
        .fontColor($r('app.color.color_text_primary'))
      Blank()
      Text(this.detail)
        .fontSize(13)
        .fontColor($r('app.color.color_text_secondary'))
      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(14)
        .fontColor([$r('app.color.color_text_secondary')])
    }
    .width('100%')
    .height(52)
    .padding({ left: 16, right: 16 })
    .onClick((): void => {
      this.onOpen();
    })
  }
}
