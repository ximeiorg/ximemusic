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

import { Song } from '../model/LibraryEntities';
import { LibraryStore } from '../data/LibraryStore';
import { PlaybackService } from '../playback/PlaybackService';
import { CoverThumb } from '../ui/CoverThumb';
import { SongRow, tapSongRow } from '../ui/SongRow';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';
import { NavTitleBar } from '../ui/NavTitleBar';
import { EventBus, Events } from '../common/EventBus';

/** 歌曲集合页：最常播放 / 最近新增 / 聆听记录 */
@Component
export struct CollectionPage {
  /** most | recent | history | favorite */
  mode: string = 'most';
  @State private songs: Song[] = [];
  @State private loaded: boolean = false;
  private stack: NavPathStack | null = null;
  @StorageProp('insetTopPx') private insetTopPx: number = 0;
  /** P3-17 正在播放：当前曲目路径与播放态（列表高亮/指示条） */
  @State private currentPath: string = '';
  @State private isPlaying: boolean = false;

  private changedListener: (payload?: Object) => void = (): void => {
    this.load();
  };

  private playbackListener: (payload?: Object) => void = (payload?: Object): void => {
    const snap: PlaybackSnapshot = payload as PlaybackSnapshot;
    this.currentPath = snap.path;
    this.isPlaying = snap.playing;
  };

  aboutToAppear(): void {
    this.load();
    EventBus.on(Events.LIBRARY_CHANGED, this.changedListener);
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.changedListener);
    EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
  }

  private async load(): Promise<void> {
    if (this.mode === 'favorite') {
      this.songs = await this.loadFavorites();
    } else if (this.mode === 'recent') {
      this.songs = await LibraryStore.recentSongs(50);
    } else if (this.mode === 'history') {
      this.songs = await LibraryStore.recentPlayed(50);
    } else {
      this.songs = await LibraryStore.topPlayed(50);
    }
    this.loaded = true;
  }

  private async loadFavorites(): Promise<Song[]> {
    const paths: string[] = await LibraryStore.favoritePaths();
    if (paths.length === 0) {
      return [];
    }
    const songs: Song[] = await LibraryStore.querySongsByPaths(paths);
    const order: Map<string, number> = new Map();
    paths.forEach((p: string, i: number): void => {
      order.set(p, i);
    });
    return songs.sort((a: Song, b: Song): number =>
      (order.get(a.path) ?? 0) - (order.get(b.path) ?? 0));
  }

  private pageTitle(): string {
    if (this.mode === 'favorite') {
      return '我的最爱';
    }
    if (this.mode === 'recent') {
      return '最近新增';
    }
    return this.mode === 'history' ? '聆听记录' : '最常播放';
  }

  private emptyHint(): string {
    if (this.mode === 'favorite') {
      return '还没有收藏的歌曲，在歌曲行点 ❤ 收藏';
    }
    if (this.mode === 'recent') {
      return '还没有歌曲，先选择音乐目录并扫描';
    }
    return this.mode === 'history' ? '还没有播放记录' : '还没有播放统计，多听几首吧';
  }

  private playAt(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return;
    }
    service.playQueue(this.songs, index);
  }

  private durationText(ms: number | null): string {
    const total: number = Math.floor((ms ?? 0) / 1000);
    const min: number = Math.floor(total / 60);
    const sec: number = total % 60;
    return `${min}:${sec < 10 ? '0' : ''}${sec}`;
  }

  @Builder
  songRow(song: Song, index: number) {
    SongRow({
      song: song,
      compact: false,
      playing: this.isCurrent(song) && this.isPlaying,
      onPlay: (): void => {
        tapSongRow(this.songs, index, this.currentPath, this.isPlaying);
      }
    })
  }

  private isCurrent(song: Song): boolean {
    return this.currentPath.length > 0 && song.path === this.currentPath;
  }

  @Builder
  titleBar() {
    NavTitleBar({ title: this.pageTitle(), onBack: (): void => {
      if (this.stack !== null) {
        this.stack.pop();
      }
    } })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        if (!this.loaded) {
          Column()
            .width('100%')
            .height('100%')
        } else if (this.songs.length === 0) {
          Column() {
            Text(this.emptyHint())
              .fontSize(14)
              .fontColor($r('app.color.color_text_secondary'))
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else {
          List() {
            ListItem() {
              Column().height(NavTitleBar.contentClearance())
            }
            ForEach(this.songs, (song: Song, index: number) => {
              ListItem() {
                this.songRow(song, index)
              }
            }, (song: Song) => song.path)
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .padding({ bottom: 100 })
        }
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
export function collectionPageBuilder(name: string, param: ESObject): void {
  CollectionPage({ mode: param as string });
}
