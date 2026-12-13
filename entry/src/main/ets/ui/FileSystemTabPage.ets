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
import { compareNatural } from '../model/NaturalSort';
import { PlaybackService } from '../playback/PlaybackService';
import { EventBus, Events } from '../common/EventBus';

/** 扁平分组行：目录头或曲目 */
class FlatRow {
  isHeader: boolean = false;
  text: string = '';
  song: Song | null = null;
}

/** 父目录分组（对标 LP Reader shallowRoot：与文件夹页的层级导航区分） */
function groupByParent(songs: Song[]): FlatRow[] {
  const byDir: Map<string, Song[]> = new Map();
  for (const song of songs) {
    const slash: number = song.path.lastIndexOf('/');
    const dir: string = slash > 0 ? song.path.substring(0, slash) : '/';
    const list: Song[] | undefined = byDir.get(dir);
    if (list === undefined) {
      byDir.set(dir, [song]);
    } else {
      list.push(song);
    }
  }
  const dirs: string[] = Array.from(byDir.keys());
  dirs.sort(compareNatural);
  const rows: FlatRow[] = [];
  for (const dir of dirs) {
    const header: FlatRow = new FlatRow();
    header.isHeader = true;
    header.text = dir;
    rows.push(header);
    const songsInDir: Song[] = byDir.get(dir) ?? [];
    songsInDir.sort((a: Song, b: Song): number => compareNatural(a.title, b.title));
    for (const song of songsInDir) {
      const row: FlatRow = new FlatRow();
      row.song = song;
      row.text = song.title;
      rows.push(row);
    }
  }
  return rows;
}

/**
 * 文件系统标签页（P3-13）：库内曲目按父目录扁平分组浏览，点曲目播放。
 */
@Component
export struct FileSystemTabPage {
  @State private rows: FlatRow[] = [];
  private dataSource: FlatRowSource = new FlatRowSource([]);

  private libraryListener: (payload?: Object) => void = (): void => {
    this.load();
  };

  aboutToAppear(): void {
    this.load();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
  }

  private load(): void {
    LibraryStore.querySongs(0, 100000).then((songs: Song[]): void => {
      const rows: FlatRow[] = groupByParent(songs);
      this.rows = rows;
      this.dataSource.update(rows);
    });
  }

  @Builder
  headerRow(row: FlatRow): void {
    Text(row.text)
      .fontSize(13)
      .fontColor($r('app.color.color_text_secondary'))
      .width('100%')
      .padding({ left: 16, top: 10, bottom: 4 })
      .maxLines(1)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
  }

  @Builder
  songRow(row: FlatRow, index: number): void {
    Row() {
      Column() {
        Text(row.text)
          .fontSize(15)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(row.song !== null ? row.song.artist : '')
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
      const service: PlaybackService | null = PlaybackService.instance;
      const song: Song | null = row.song;
      if (service !== null && song !== null) {
        // 播放该目录下的曲目：重建以该曲为起点的队列
        const dirSongs: Song[] = this.rows
          .filter((r: FlatRow): boolean => !r.isHeader)
          .map((r: FlatRow): Song => r.song as Song);
        const idx: number = dirSongs.findIndex(
          (s: Song): boolean => s.path === song.path);
        service.playQueue(dirSongs, idx >= 0 ? idx : 0);
      }
    })
  }

  build() {
    Column() {
      List() {
        LazyForEach(this.dataSource, (row: FlatRow, index: number) => {
          ListItem() {
            if (row.isHeader) {
              this.headerRow(row)
            } else {
              this.songRow(row, index)
            }
          }
        }, (row: FlatRow, index: number) => `${index}_${row.text}`)
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
  }
}

/** 扁平行 LazyForEach 数据源 */
class FlatRowSource implements IDataSource {
  private rows: FlatRow[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(rows: FlatRow[]) {
    this.rows = rows;
  }

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): FlatRow {
    return this.rows[index];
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

  update(rows: FlatRow[]): void {
    this.rows = rows;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}

/** 导出分组逻辑供单测 */
export { groupByParent, FlatRow };
