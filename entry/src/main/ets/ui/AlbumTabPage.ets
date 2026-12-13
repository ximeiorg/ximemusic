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

import { AlbumCard } from '../data/LibraryStore';
import { LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { Sorter, SortType } from '../model/Sorter';
import { sortTypeLabelOf } from '../data/ListPrefs';
import { PreferencesManager } from '../data/PreferencesManager';
import { EventBus, Events } from '../common/EventBus';
import { CoverThumb } from './CoverThumb';
import { SongRow, tapSongRow } from './SongRow';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';
import { NavTitleBar } from './NavTitleBar';
import { StateKeys } from '../common/StateKeys';
import { PlaybackService } from '../playback/PlaybackService';
import { SongDataSource } from './SongDataSource';
import { SongSortSource, SONG_SORT_TYPES } from './SongTabPage';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('AlbumTab');

/**
 * 专辑标签页（P3-08）：
 * 网格卡片（标题/艺术家/曲目数）；点卡片进详情（头部信息 + 播放全部/随机/排序 + 曲目列表）。
 * 偏差：封面缩略图待封面落库后补（当前占位块）；详情页头部为静态而非折叠。
 */
@Component
export struct AlbumTabPage {
  @State private cards: AlbumCard[] = [];
  @State private detail: AlbumCard | null = null;
  @StorageProp(StateKeys.PENDING_OPEN_ALBUM) @Watch('onPendingChange') pendingAlbum: string = '';
  /** 顶层标题栏退回列表时清空标题，这里同步退出详情 */
  @StorageProp('categoryDetailTitle') @Watch('onDetailTitleChange') detailTitle: string = '';

  onDetailTitleChange(): void {
    if (this.detailTitle.length === 0 && this.detail !== null) {
      this.detail = null;
    }
  }
  @State private songs: Song[] = [];
  @State private sortType: SortType = SortType.NaturalOrder;
  /** 排序菜单开关：组件层 bindPopup（bindMenu 系统层会被 HDS 目的地渲染层压在下） */
  @State private sortMenuOpen: boolean = false;
  @State private count: number = 0;
  /** P3-17 正在播放：当前曲目路径与播放态（列表高亮/指示条） */
  @State private currentPath: string = '';
  @State private isPlaying: boolean = false;
  private source: SongDataSource = new SongDataSource();
  private sortSource: SongSortSource = new SongSortSource();
  private detailScroller: Scroller = new Scroller();
  private cardSource: AlbumCardSource = new AlbumCardSource([]);

  private libraryListener: (payload?: Object) => void = (): void => {
    this.loadCards();
    if (this.detail !== null) {
      this.openDetail(this.detail);
    }
  };

  private playbackListener: (payload?: Object) => void = (payload?: Object): void => {
    const snap: PlaybackSnapshot = payload as PlaybackSnapshot;
    this.currentPath = snap.path;
    this.isPlaying = snap.playing;
  };

  aboutToAppear(): void {
    this.loadCards();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
    // P3-15 跨页跳转待办：首次进入时 pending 已是初值，@Watch 不会触发，这里主动消费
    this.onPendingChange();
  }

  /** P3-15 待办跳转：AppStorage 变化即打开对应专辑详情 */
  onPendingChange(): void {
    const title: string = this.pendingAlbum;
    if (title.length > 0) {
      AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ALBUM, '');
      LibraryStore.queryAlbums(0, 100000).then((cards: AlbumCard[]): void => {
        const hit: AlbumCard | undefined = cards.find(
          (c: AlbumCard): boolean => c.title === title);
        if (hit !== undefined) {
          this.openDetail(hit);
        }
      });
    }
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  private loadCards(): void {
    LibraryStore.queryAlbums(0, 100000).then((cards: AlbumCard[]): void => {
      this.cards = cards;
      this.cardSource.update(cards);
    });
  }

  /** 进入详情：按专辑标题取曲目并排序 */
  private openDetail(card: AlbumCard): void {
    this.detail = card;
    NavTitleBar.setDetailTitle(card.title);
    LibraryStore.querySongsWhere('album', card.title, 0, 100000)
      .then((songs: Song[]): void => {
        this.songs = Sorter.sort(songs, this.sortType, this.sortSource);
        this.count = this.songs.length;
        this.source.setData(this.songs);
      });
  }

  private playAt(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && this.songs.length > 0) {
      service.playQueue(this.songs, index);
    }
  }

  private shufflePlay(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null || this.songs.length === 0) {
      return;
    }
    const shuffled: Song[] = this.songs.slice();
    for (let i: number = shuffled.length - 1; i > 0; i--) {
      const j: number = Math.floor(Math.random() * (i + 1));
      const tmp: Song = shuffled[i];
      shuffled[i] = shuffled[j];
      shuffled[j] = tmp;
    }
    service.playQueue(shuffled, 0);
  }

  private applySort(type: SortType): void {
    this.sortType = type;
    this.songs = Sorter.sort(this.songs, this.sortType, this.sortSource);
    this.source.setData(this.songs);
  }

  /** 专辑作用域下无意义的排序项（单专辑共享同一专辑艺术家） */
  private albumScopeHidden: SortType[] = [
    SortType.ByAlbumArtistDescending,
    SortType.ByAlbumArtistAscending,
    SortType.ByAlbumArtistYearDescending,
    SortType.ByAlbumArtistYearAscending
  ];

  /** 排序菜单选项：专辑作用域裁掉专辑艺术家四项 */
  private sortOptions(): SortType[] {
    const list: SortType[] = [];
    for (const type of SONG_SORT_TYPES) {
      if (this.albumScopeHidden.indexOf(type) < 0) {
        list.push(type);
      }
    }
    return list;
  }

  /** 排序菜单：组件层 bindPopup 弹层 */
  @Builder
  sortMenuPopup(): void {
    Scroll() {
      Column() {
        ForEach(this.sortOptions(), (type: SortType): void => {
          Text(sortTypeLabelOf(type))
            .fontSize(14)
            .fontColor(this.sortType === type ? $r('app.color.color_accent') :
              $r('app.color.color_text_primary'))
            .fontWeight(this.sortType === type ? FontWeight.Medium : FontWeight.Normal)
            .width('100%')
            .textAlign(TextAlign.Start)
            .padding({ left: 16, right: 16, top: 10, bottom: 10 })
            .onClick((): void => {
              this.applySort(type);
              this.sortMenuOpen = false;
            })
        }, (type: SortType): string => String(type))
      }
      .width(220)
    }
    .height(420)
    .align(Alignment.TopStart)
    .backgroundColor($r('app.color.color_surface'))
    .borderRadius(16)
    .scrollBar(BarState.Off)
  }
  /** 专辑艺术家为空时回退 */
  private artistName(name: string | undefined): string {
    return (name === undefined || name.length === 0) ? '未知艺术家' : name;
  }

  @Builder
  cardItem(card: AlbumCard): void {
    Column() {
      CoverThumb({ path: card.coverPath, side: 160, radius: 8 })
      Text(card.title)
        .fontSize(14)
        .fontColor($r('app.color.color_text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 6 })
      Text(`${this.artistName(card.albumArtist)} · ${card.songCount} 首`)
        .fontSize(12)
        .fontColor($r('app.color.color_text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding(6)
    .onClick(() => {
      this.openDetail(card);
    })
  }

  private isCurrent(song: Song): boolean {
    return this.currentPath.length > 0 && song.path === this.currentPath;
  }

  @Builder
  songRow(song: Song, index: number): void {
    SongRow({
      song: song,
      compact: false,
      playing: this.isCurrent(song) && this.isPlaying,
      onPlay: (): void => {
        tapSongRow(this.songs, index, this.currentPath, this.isPlaying);
      }
    })
  }

  build() {
    Column() {
      if (this.detail === null) {
        Grid() {
          GridItem() {
            Column().height(NavTitleBar.contentClearance())
          }
          .columnStart(0)
          .columnEnd(1)
          LazyForEach(this.cardSource, (card: AlbumCard, index: number) => {
            GridItem() {
              this.cardItem(card)
            }
          }, (card: AlbumCard) => card.id)
        }
        .columnsTemplate('1fr 1fr')
        .columnsGap(4)
        .rowsGap(4)
        .padding({ left: 8, right: 8, top: 8 })
        .width('100%')
        .height('100%')
      } else {
        Column() {
          Row() {
            Text(`${this.count} 首 · ${this.detail.albumArtist ?? '未知艺术家'}` +
              (this.detail.year !== null ? ` · ${this.detail.year}` : ''))
              .fontSize(13)
              .fontColor($r('app.color.color_text_secondary'))
              .layoutWeight(1)
            Button('播放全部')
              .fontSize(12)
              .height(32)
              .backgroundColor($r('app.color.color_accent'))
              .fontColor(Color.White)
              .onClick(() => {
                this.playAt(0);
              })
            Button('随机')
              .fontSize(12)
              .height(32)
              .backgroundColor($r('app.color.color_cover_placeholder'))
              .fontColor($r('app.color.color_text_primary'))
              .margin({ left: 6 })
              .onClick(() => {
                this.shufflePlay();
              })
            Button('排序')
              .fontSize(12)
              .height(32)
              .backgroundColor($r('app.color.color_cover_placeholder'))
              .fontColor($r('app.color.color_text_primary'))
              .margin({ left: 6 })
              .onClick((): void => {
                this.sortMenuOpen = !this.sortMenuOpen;
              })
              .bindPopup(this.sortMenuOpen, {
                builder: (): void => {
                  this.sortMenuPopup();
                },
                placement: Placement.Bottom
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 4, bottom: 4 })
          List({ space: 0, scroller: this.detailScroller }) {

            LazyForEach(this.source, (song: Song, index: number) => {
              ListItem() {
                this.songRow(song, index)
              }
            }, (song: Song) => song.path)
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
        }
        .width('100%')
        .height('100%')
        .padding({ top: NavTitleBar.contentClearance() })
      }
    }
    .width('100%')
    .height('100%')
  }

}

/** 专辑卡片 LazyForEach 数据源 */
class AlbumCardSource implements IDataSource {
  private cards: AlbumCard[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(cards: AlbumCard[]) {
    this.cards = cards;
  }

  totalCount(): number {
    return this.cards.length;
  }

  getData(index: number): AlbumCard {
    return this.cards[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    this.listeners.push(listener);
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  private notify(): void {
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }

  update(cards: AlbumCard[]): void {
    this.cards = cards;
    this.notify();
  }
}
