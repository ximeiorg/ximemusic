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
import { matchQuery } from '../model/SearchQuery';
import { SongRow, tapSongRow } from '../ui/SongRow';
import { PlaybackService } from '../playback/PlaybackService';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';
import { EventBus, Events } from '../common/EventBus';
import { SongDataSource } from '../ui/SongDataSource';
import { NavTitleBar } from '../ui/NavTitleBar';

/**
 * 搜索页（P3-14）：顶部输入框实时过滤，自动弹键盘。
 */
@Component
export struct SearchPage {
  @State private query: string = '';
  @State private results: Song[] = [];
  private all: Song[] = [];
  private source: SongDataSource = new SongDataSource();
  private stack: NavPathStack = new NavPathStack();
  @StorageProp('insetTopPx') private insetTopPx: number = 0;
  /** 当前播放曲目路径与播放中状态：用于结果行的"正在播放"高亮 */
  @State private currentPath: string = '';
  @State private playing: boolean = false;
  private playbackListener: (payload?: Object) => void = (payload?: Object): void => {
    const snap: PlaybackSnapshot = payload as PlaybackSnapshot;
    this.currentPath = snap.path;
    this.playing = snap.playing;
  };

  aboutToAppear(): void {
    LibraryStore.querySongs(0, 100000).then((songs: Song[]): void => {
      this.all = songs;
      this.applyFilter();
    });
    // 进入即同步当前播放曲目，之后跟随播放状态变化
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      const current: Song | null = service.queue.current;
      if (current !== null) {
        this.currentPath = current.path;
      }
    }
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  private applyFilter(): void {
    const matched: Song[] = this.all.filter(
      (song: Song): boolean => matchQuery(song, this.query));
    this.results = matched;
    this.source.setData(matched);
  }

  @Builder
  titleBar() {
    NavTitleBar({ title: '搜索', onBack: (): void => {
      this.stack.pop();
    } })
  }

  private playAt(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && this.results.length > 0) {
      service.playQueue(this.results, index);
    }
  }

  @Builder
  rowItem(song: Song, index: number): void {
    SongRow({
      song: song,
      compact: false,
      playing: this.currentPath.length > 0 && song.path === this.currentPath && this.playing,
      onPlay: (): void => {
        tapSongRow(this.results, index, this.currentPath, this.playing);
      },
      onLongPress: (): void => {}
    })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        List() {
          ListItem() {
            Column().height(NavTitleBar.contentClearance())
          }
          ListItem() {
            TextInput({ placeholder: '搜索标题 / 专辑 / 艺术家', text: this.query })
              .height(44)
              .margin({ left: 16, right: 16, top: 8 })
              .defaultFocus(true)
              .onChange((value: string): void => {
                this.query = value;
                this.applyFilter();
              })
          }
          ListItem() {
            Text(this.results.length > 0 ? `${this.results.length} 首结果` : '')
              .fontSize(12)
              .fontColor($r('app.color.color_text_secondary'))
              .width('100%')
              .padding({ left: 16, top: 4, bottom: 4 })
          }
          LazyForEach(this.source, (song: Song, index: number) => {
            ListItem() {
              this.rowItem(song, index)
            }
          }, (song: Song) => song.path)
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Auto)
      }
      .width('100%')
      .height('100%')
    }
    .title({ builder: (): void => {
      this.titleBar();
    }, height: NavTitleBar.barHeightVp() }, NavTitleBar.titleOptions())
    .hideBackButton(true)
    .onReady((ctx: NavDestinationContext): void => {
      this.stack = ctx.pathStack;
    })
  }
}

@Builder
export function searchPageBuilder(): void {
  SearchPage();
}
