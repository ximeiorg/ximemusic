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

import { LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { EventBus, Events } from '../common/EventBus';
import { PlaybackService } from '../playback/PlaybackService';
import { SongDataSource } from './SongDataSource';
import { NavTitleBar } from './NavTitleBar';

/**
 * 流派标签页（P3-10）：列表 → 详情曲目列表，可播放。
 */
@Component
export struct GenreTabPage {
  @State private names: string[] = [];
  @State private detail: string = '';
  @State private songs: Song[] = [];
  private songSource: SongDataSource = new SongDataSource();
  private nameSource: GenreNameSource = new GenreNameSource([]);

  private libraryListener: (payload?: Object) => void = (): void => {
    this.loadNames();
    if (this.detail.length > 0) {
      this.openDetail(this.detail);
    }
  };

  aboutToAppear(): void {
    this.loadNames();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  private loadNames(): void {
    LibraryStore.queryNames('genres', 0, 100000).then((names: string[]): void => {
      this.names = names;
      this.nameSource.update(names);
    });
  }

  private openDetail(name: string): void {
    this.detail = name;
    LibraryStore.querySongsWhere('genre', name, 0, 100000)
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
            Button() {
              SymbolGlyph($r('sys.symbol.chevron_forward')).fontSize(14)
                .fontColor([$r('app.color.color_accent')])
                .rotate({ angle: 180 })
            }
              .height(32)
              .width(32)
              .backgroundColor($r('app.color.color_cover_placeholder'))
              .width(32)
              .onClick(() => {
                this.detail = '';
              })
            Text(this.detail)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.color_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .margin({ left: 8 })
            Text(`${this.songs.length} 首`)
              .fontSize(13)
              .fontColor($r('app.color.color_text_secondary'))
          }
          .width('100%')
          .padding({ left: 8, right: 16, top: NavTitleBar.contentClearance() })
          List() {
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

/** 流派名字 LazyForEach 数据源 */
class GenreNameSource implements IDataSource {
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
