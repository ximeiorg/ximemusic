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

import { fileIo as fs } from '@kit.CoreFileKit';
import { NavTitleBar } from './NavTitleBar';
import { LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { compareNatural } from '../model/NaturalSort';
import { AuthorizedDirs } from '../data/AuthorizedDirs';
import { publicPathOf } from '../data/UriPath';
import { PreferencesManager, PrefBoolKey } from '../data/PreferencesManager';
import { PlaybackService } from '../playback/PlaybackService';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('FolderTab');

/** 目录项（真实文件系统读取） */
class DirEntry {
  name: string = '';
  path: string = '';
  isDir: boolean = false;
  size: number = 0;
  mtime: number = 0;
  ctime: number = 0;
}

/** 排序维度（对应移植计划 P3-12 的 4 种排序） */
enum FolderSort {
  ByPath,
  BySize,
  ByDateAdded,
  ByDateModified
}

/**
 * 文件夹标签页（P3-12）：
 * 真实目录层级浏览：上级目录、进入子目录、4 种排序、显示/隐藏文件（show_file_names）。
 * 偏差：进入子目录无共享元素动画（状态切换即时渲染）。
 */
@Component
export struct FolderTabPage {
  @State private stack: string[] = [];
  @State private entries: DirEntry[] = [];
  @State private sortType: FolderSort = FolderSort.ByPath;
  @State private showFiles: boolean = true;
  private root: string = '';
  private entryData: EntrySource = new EntrySource([]);

  aboutToAppear(): void {
    const dirs: string[] = AuthorizedDirs.list();
    if (dirs.length === 0) {
      LOG.warn('no authorized dir for folder tab');
      return;
    }
    this.root = publicPathOf(dirs[0]);
    this.showFiles = PreferencesManager.getBoolean(PrefBoolKey.SHOW_FILE_NAMES);
    this.loadDir(this.root);
  }

  private currentPath(): string {
    return this.stack.length > 0 ? this.stack[this.stack.length - 1] : this.root;
  }

  private loadDir(path: string): void {
    const raw: DirEntry[] = [];
    try {
      const names: string[] = fs.listFileSync(path);
      for (const name of names) {
        try {
          const st: fs.Stat = fs.statSync(`${path}/${name}`);
          const entry: DirEntry = new DirEntry();
          entry.name = name;
          entry.path = `${path}/${name}`;
          entry.isDir = st.isDirectory();
          entry.size = st.size;
          entry.mtime = st.mtime * 1000;
          entry.ctime = st.ctime * 1000;
          raw.push(entry);
        } catch (err) {
          // 单条目失败跳过
        }
      }
    } catch (err) {
      LOG.error('list dir fail: ' + path);
    }
    this.applySort(raw);
  }

  private applySort(raw: DirEntry[]): void {
    const filtered: DirEntry[] =
      this.showFiles ? raw : raw.filter((e: DirEntry): boolean => e.isDir);
    const sorted: DirEntry[] = filtered.slice();
    if (this.sortType === FolderSort.ByPath) {
      sorted.sort((a: DirEntry, b: DirEntry): number => {
        // 目录优先，其次自然序
        if (a.isDir !== b.isDir) {
          return a.isDir ? -1 : 1;
        }
        return compareNatural(a.name, b.name);
      });
    } else if (this.sortType === FolderSort.BySize) {
      sorted.sort((a: DirEntry, b: DirEntry): number => b.size - a.size);
    } else if (this.sortType === FolderSort.ByDateAdded) {
      sorted.sort((a: DirEntry, b: DirEntry): number => b.ctime - a.ctime);
    } else {
      sorted.sort((a: DirEntry, b: DirEntry): number => b.mtime - a.mtime);
    }
    this.entries = sorted;
    this.entryData.update(sorted);
  }

  private enterFolder(entry: DirEntry): void {
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, (): void => {
      this.stack.push(entry.path);
      this.loadDir(entry.path);
    });
  }

  private goUp(): void {
    this.getUIContext().animateTo({ duration: 200, curve: Curve.EaseOut }, (): void => {
      if (this.stack.length > 0) {
        const parent: string = this.stack[this.stack.length - 1];
        this.stack.pop();
        this.loadDir(parent);
      }
    });
  }

  private playFile(entry: DirEntry): void {
    LibraryStore.querySongsWhere('path', entry.path, 0, 1)
      .then((songs: Song[]): void => {
        const service: PlaybackService | null = PlaybackService.instance;
        if (service === null) {
          return;
        }
        if (songs.length > 0) {
          service.playQueue(songs, 0);
          return;
        }
        // 库外文件：构造最小歌曲对象直接播放
        const song: Song = new Song();
        song.path = entry.path;
        song.title = entry.name;
        service.playQueue([song], 0);
      });
  }

  private sortMenu(): MenuElement[] {
    const labelOf = (type: FolderSort): string => {
      const name: string = type === FolderSort.ByPath ? '路径' :
        type === FolderSort.BySize ? '大小' :
          type === FolderSort.ByDateAdded ? '添加日期' : '修改日期';
      return (this.sortType === type ? '✓ ' : '') + name;
    };
    const fileLabel: string = (this.showFiles ? '✓ ' : '') + '显示文件名';
    return [
      {
        value: labelOf(FolderSort.ByPath),
        action: (): void => {
          this.sortType = FolderSort.ByPath;
          this.loadDir(this.currentPath());
        }
      },
      {
        value: labelOf(FolderSort.BySize),
        action: (): void => {
          this.sortType = FolderSort.BySize;
          this.loadDir(this.currentPath());
        }
      },
      {
        value: labelOf(FolderSort.ByDateAdded),
        action: (): void => {
          this.sortType = FolderSort.ByDateAdded;
          this.loadDir(this.currentPath());
        }
      },
      {
        value: labelOf(FolderSort.ByDateModified),
        action: (): void => {
          this.sortType = FolderSort.ByDateModified;
          this.loadDir(this.currentPath());
        }
      },
      {
        value: fileLabel,
        action: (): void => {
          this.showFiles = !this.showFiles;
          PreferencesManager.setBoolean(PrefBoolKey.SHOW_FILE_NAMES, this.showFiles);
          PreferencesManager.flush();
          this.loadDir(this.currentPath());
        }
      }
    ];
  }

  @Builder
  entryRow(entry: DirEntry): void {
    Row() {
      if (entry.isDir) {
        SymbolGlyph($r('sys.symbol.folder'))
          .fontSize(20)
          .fontColor([$r('app.color.color_text_secondary')])
      } else {
        Text('♪')
          .fontSize(18)
          .fontColor($r('app.color.color_text_primary'))
      }
      Column() {
        Text(entry.name)
          .fontSize(15)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (!entry.isDir) {
          Text(`${(entry.size / 1024 / 1024).toFixed(1)} MB`)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .margin({ left: 10 })
    }
    .width('100%')
    .height(56)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      if (entry.isDir) {
        this.enterFolder(entry);
      } else {
        this.playFile(entry);
      }
    })
  }

  build() {
    Column() {
      Row() {
        Button() {
          SymbolGlyph($r('sys.symbol.chevron_up')).fontSize(14)
            .fontColor([$r('app.color.color_accent')])
        }
          .height(32)
          .width(32)
          .backgroundColor($r('app.color.color_cover_placeholder'))
          .width(32)
          .onClick(() => {
            this.goUp();
          })
        Text(this.currentPath().substring(this.currentPath().lastIndexOf('/') + 1))
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .margin({ left: 8 })
        Button('排序')
          .fontSize(12)
          .height(32)
          .backgroundColor($r('app.color.color_cover_placeholder'))
          .fontColor($r('app.color.color_text_primary'))
          .bindMenu(this.sortMenu())
      }
      .width('100%')
      .padding({ left: 8, right: 16, top: NavTitleBar.contentClearance() })
      List() {
        LazyForEach(this.entryData, (entry: DirEntry, index: number) => {
          ListItem() {
            this.entryRow(entry)
          }
        }, (entry: DirEntry) => entry.path)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)
    }
    .width('100%')
    .height('100%')
  }

}

/** 目录项 LazyForEach 数据源 */
class EntrySource implements IDataSource {
  private entries: DirEntry[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(entries: DirEntry[]) {
    this.entries = entries;
  }

  totalCount(): number {
    return this.entries.length;
  }

  getData(index: number): DirEntry {
    return this.entries[index];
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

  update(entries: DirEntry[]): void {
    this.entries = entries;
    for (const listener of this.listeners) {
      listener.onDataReloaded();
    }
  }
}
