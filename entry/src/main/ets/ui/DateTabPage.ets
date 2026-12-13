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

import { relationalStore } from '@kit.ArkData';
import { LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { EventBus, Events } from '../common/EventBus';
import { PlaybackService } from '../playback/PlaybackService';
import { SongDataSource } from './SongDataSource';

/** 未知年份组的哨兵键（ songs.year 为 null） */
const UNKNOWN_YEAR: number = -1;

/**
 * 日期标签页（P3-11）：按年份列表 → 详情曲目列表。
 * 无年份曲目归入「未知年份」组（对标 unknown_year）。
 */
@Component
export struct DateTabPage {
  @State private years: number[] = [];
  @State private hasUnknown: boolean = false;
  @State private detail: number | null = null;
  @State private songs: Song[] = [];
  private songSource: SongDataSource = new SongDataSource();
  private yearSource: YearSource = new YearSource([]);

  private libraryListener: (payload?: Object) => void = (): void => {
    this.loadYears();
    if (this.detail !== null) {
      this.openDetail(this.detail);
    }
  };

  aboutToAppear(): void {
    this.loadYears();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  private loadYears(): void {
    LibraryStore.queryYears().then((years: number[]): void => {
      this.years = years;
      this.yearSource.update(years);
    });
    LibraryStore.querySongsWhere('year', null, 0, 1).then((songs: Song[]): void => {
      this.hasUnknown = songs.length > 0;
    });
  }

  private openDetail(year: number): void {
    this.detail = year;
    const value: relationalStore.ValueType = year === UNKNOWN_YEAR ? null : year;
    LibraryStore.querySongsWhere('year', value, 0, 100000)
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
  yearRow(year: number): void {
    Row() {
      Text(year === UNKNOWN_YEAR ? '未知年份' : `${year}`)
        .fontSize(16)
        .fontColor($r('app.color.color_text_primary'))
        .maxLines(1)
        .layoutWeight(1)
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.openDetail(year);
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
      if (this.detail === null) {
        List() {
          LazyForEach(this.yearSource, (year: number, index: number) => {
            ListItem() {
              this.yearRow(year)
            }
          }, (year: number) => year.toString())
          if (this.hasUnknown) {
            ListItem() {
              this.yearRow(UNKNOWN_YEAR)
            }
          }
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
                this.detail = null;
              })
            Text(this.detail === UNKNOWN_YEAR ? '未知年份' : `${this.detail}`)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.color_text_primary'))
              .layoutWeight(1)
              .margin({ left: 8 })
            Text(`${this.songs.length} 首`)
              .fontSize(13)
              .fontColor($r('app.color.color_text_secondary'))
          }
          .width('100%')
          .padding({ left: 8, right: 16, top: 8 })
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

/** 年份 LazyForEach 数据源 */
class YearSource implements IDataSource {
  private years: number[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(years: number[]) {
    this.years = years;
  }

  totalCount(): number {
    return this.years.length;
  }

  getData(index: number): number {
    return this.years[index];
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

  update(years: number[]): void {
    this.years = years;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}
