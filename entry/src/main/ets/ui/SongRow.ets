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
import { CoverArt } from './CoverArt';
import { NowPlayingBars } from './NowPlayingBars';
import { PlaybackService } from '../playback/PlaybackService';

/** 时长格式化 m:ss */
export function durationText(ms: number | null): string {
  if (ms === null || ms <= 0) {
    return '0:00';
  }
  const total: number = Math.floor(ms / 1000);
  const m: number = Math.floor(total / 60);
  const s: number = total % 60;
  return `${m}:${s < 10 ? '0' : ''}${s}`;
}

/** 行点击统一约定：当前曲切换播放/暂停，否则从该行起播 */
export function tapSongRow(songs: Song[], index: number, currentPath: string,
  playing: boolean): void {
  const service: PlaybackService | null = PlaybackService.instance;
  if (service === null || index < 0 || index >= songs.length) {
    return;
  }
  if (currentPath.length > 0 && songs[index].path === currentPath) {
    if (playing) {
      service.pauseByUser();
    } else {
      service.resume();
    }
    return;
  }
  service.playQueue(songs, index);
}

/**
 * 统一歌曲行样式（P3 用户约定：歌曲列表与搜索列表共用）：
 * 封面缩略图 + 标题 + 艺术家·时长；当前曲目高亮并显示跳动指示条。
 */
@Component
export struct SongRow {
  @Prop song: Song;
  @Prop compact: boolean;
  @Prop playing: boolean;
  onPlay: () => void = (): void => {};
  onLongPress: () => void = (): void => {};

  build() {
    Row({ space: 12 }) {
      CoverArt({ coverPath: this.song.coverPath ?? '', side: this.compact ? 40 : 50, radius: 8 })
      Column({ space: 2 }) {
        Text(this.song.title)
          .fontSize(15)
          .fontColor(this.playing ?
            $r('app.color.color_accent') : $r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${this.song.artist ?? '未知艺术家'} · ${durationText(this.song.durationMs)}`)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      if (this.playing) {
        NowPlayingBars({ playing: true })
      }
    }
    .width('100%')
    .height(this.compact ? 56 : 68)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.onPlay();
    })
    .gesture(LongPressGesture({ repeat: false })
      .onAction(() => {
        this.onLongPress();
      }))
  }
}