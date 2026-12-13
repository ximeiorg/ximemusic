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

import { AlbumCard, LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { EventBus, Events } from '../common/EventBus';
import { StateKeys } from '../common/StateKeys';
import { PlaybackService } from '../playback/PlaybackService';
import { SongDataSource } from './SongDataSource';
import { NavTitleBar } from './NavTitleBar';
import { CoverThumb } from './CoverThumb';

/**
 * 艺术家标签页（P3-09）：
 * 列表 → 详情分「专辑 + 歌曲」两段；菜单勾选「专辑艺术家」切换匹配维度
 * （对标 isDisplayingAlbumArtist：勾选后按专辑艺术家匹配专辑与歌曲）。
 */
@Component
export struct ArtistTabPage {
  @State private names: string[] = [];
  @State private detail: string = '';
  @StorageProp(StateKeys.PENDING_OPEN_ARTIST) @Watch('onPendingChange') pendingArtist: string = '';
  /** 顶层标题栏退回列表时清空标题，这里同步退出详情 */
  @StorageProp('categoryDetailTitle') @Watch('onDetailTitleChange') detailTitle: string = '';

  onDetailTitleChange(): void {
    if (this.detailTitle.length === 0 && this.detail.length > 0) {
      this.detail = '';
    }
  }
  @State private albums: AlbumCard[] = [];
  @State private songs: Song[] = [];
  @State private displayAlbumArtist: boolean = false;
  private songSource: SongDataSource = new SongDataSource();
  private nameSource: NameSource = new NameSource([]);

  private libraryListener: (payload?: Object) => void = (): void => {
    this.loadNames();
    if (this.detail.length > 0) {
      this.openDetail(this.detail);
    }
  };

  aboutToAppear(): void {
    this.loadNames();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
    // P3-15 跨页跳转待办：首次进入时 pending 已是初值，@Watch 不会触发，这里主动消费
    this.onPendingChange();
  }

  /** P3-15 待办跳转：AppStorage 变化即打开详情 */
  onPendingChange(): void {
    const name: string = this.pendingArtist;
    console.info('artist watch pending=' + name);
    if (name.length > 0) {
      AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ARTIST, '');
      this.openDetail(name);
    }
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  private loadNames(): void {
    LibraryStore.queryNames('artists', 0, 100000).then((names: string[]): void => {
      this.names = names;
      this.nameSource.update(names);
    });
  }

  /** 进入详情：专辑段 + 歌曲段（匹配维度由 displayAlbumArtist 决定） */
  private openDetail(name: string): void {
    this.detail = name;
    NavTitleBar.setDetailTitle(name);
    const column: string = this.displayAlbumArtist ? 'album_artist' : 'artist';
    LibraryStore.queryAlbumsWhere('album_artist', name, 0, 100000)
      .then((albums: AlbumCard[]): void => {
        this.albums = albums;
      });
    LibraryStore.querySongsWhere(column, name, 0, 100000)
      .then((songs: Song[]): void => {
        this.songs = songs;
        this.songSource.setData(songs);
      });
  }

  private playAt(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && this.songs.length > 0) {
      service.playQueue(this.songs, index);
    }
  }

  private toggleAlbumArtist(): void {
    this.displayAlbumArtist = !this.displayAlbumArtist;
    if (this.detail.length > 0) {
      this.openDetail(this.detail);
    }
  }

  @Builder
  nameRow(name: string): void {
    Row() {
      Text(name)
        .fontSize(16)
        .fontColor($r('app.color.color_text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.openDetail(name);
    })
  }

  @Builder
  albumRow(card: AlbumCard): void {
    Row() {
      CoverThumb({ path: card.coverPath, side: 44, radius: 8 })
        .width(44)
        .height(44)
      Column() {
        Text(card.title)
          .fontSize(15)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${card.songCount} 首`)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })
    }
    .width('100%')
    .height(60)
    .padding({ left: 16, right: 16 })
  }

  @Builder
  songRow(song: Song, index: number): void {
    Row() {
      Column() {
        Text(song.title)
          .fontSize(15)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(song.artist)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height(60)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.playAt(index);
    })
  }

  @Builder
  sectionTitle(text: string): void {
    Text(text)
      .fontSize(13)
      .fontColor($r('app.color.color_text_secondary'))
      .width('100%')
      .padding({ left: 16, top: 10, bottom: 4 })
  }

  build() {
    Column() {
      if (this.detail.length === 0) {
        List() {
          ListItem() {
            Column().height(NavTitleBar.contentClearance())
          }
          LazyForEach(this.nameSource, (name: string, index: number) => {
            ListItem() {
              this.nameRow(name)
            }
          }, (name: string) => name)
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Auto)
      } else {
        Column() {
          Row() {
            Blank()
            Button(this.displayAlbumArtist ? '✓ 专辑艺术家' : '专辑艺术家')
              .fontSize(12)
              .height(32)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_primary'))
              .bindMenu([{
                value: this.displayAlbumArtist ? '✓ 按专辑艺术家匹配' : '按专辑艺术家匹配',
                action: (): void => {
                  this.toggleAlbumArtist();
                }
              }])
          }
          .width('100%')
          .padding({ left: 8, right: 16, top: NavTitleBar.contentClearance() + 8 })
          List() {
            this.sectionTitle(`专辑（${this.albums.length}）`)
            ForEach(this.albums, (card: AlbumCard) => {
              ListItem() {
                this.albumRow(card)
              }
            }, (card: AlbumCard) => card.id)
            this.sectionTitle(`歌曲（${this.songs.length}）`)
            LazyForEach(this.songSource, (song: Song, index: number) => {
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
      }
    }
    .width('100%')
    .height('100%')
  }

}

/** 艺术家名字 LazyForEach 数据源 */
class NameSource implements IDataSource {
  private names: string[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(names: string[]) {
    this.names = names;
  }

  totalCount(): number {
    return this.names.length;
  }

  getData(index: number): string {
    return this.names[index];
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

  update(names: string[]): void {
    this.names = names;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}
