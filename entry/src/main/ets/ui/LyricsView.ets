/*
 * Copyright (C) 2024 Akane Foundation
 *
 * This file is part of Xime Music (ported from Gramophone 1.1.2, GPL-3.0).
 *
 * Xime Music is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Xime Music is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

/**
 * 歌词列表 v1（P4-13）：当前行高亮、点击行跳转。
 * 动画/居中滚动/触摸抑制在 P4-15 完善。
 */
import { LyricLine, PlainLine, SemanticLyrics } from '../data/lyrics/LyricModels';

@Component
export struct LyricsView {
  @Prop @Watch('recompute') lyrics: SemanticLyrics | null = null;
  @Prop @Watch('recompute') currentMs: number = 0;
  onSeek: (ms: number) => void = (): void => {};
  /** 列表空白处点击回调（播放页用于切回封面） */
  onBlankTap: () => void = (): void => {};
  @State private activeIdx: number = -1;
  private scroller: ListScroller = new ListScroller();

  aboutToAppear(): void {
    this.recompute();
  }

  /** 当前行 = 最后一个 start <= currentMs 的行 */
  private recompute(): void {
    const lines: LyricLine[] | null = this.lyrics !== null && this.lyrics.synced
      ? this.lyrics.lines : null;
    if (lines === null) {
      this.activeIdx = -1;
      return;
    }
    let idx = -1;
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].start <= this.currentMs) {
        idx = i;
      } else {
        break;
      }
    }
    if (idx !== this.activeIdx) {
      this.activeIdx = idx;
      if (idx >= 0) {
        this.scroller.scrollToIndex(idx, true);
      }
    }
  }

  build() {
    Column() {
      if (this.lyrics === null) {
        Column() {
          Text('暂无歌词')
            .fontSize(15)
            .fontColor($r('app.color.color_text_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.lyrics.synced) {
        List({ scroller: this.scroller }) {
          ForEach(this.lyrics.plain, (line: PlainLine, index: number) => {
            ListItem() {
              Text(line.text)
                .fontSize(15)
                .fontColor($r('app.color.color_text_secondary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 8, bottom: 8 })
            }
          }, (line: PlainLine, index: number) => index + '_' + line.text.length)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .onClick(() => {
          this.onBlankTap();
        })
      } else {
        List({ scroller: this.scroller }) {
          ForEach(this.lyrics.lines, (line: LyricLine, index: number) => {
            ListItem() {
              Text(line.text)
                .fontSize(index === this.activeIdx ? 18 : 15)
                .fontWeight(index === this.activeIdx ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(index === this.activeIdx
                  ? $r('app.color.color_accent') : $r('app.color.color_text_secondary'))
                // 86% 宽：左右留出空白点击区（切回封面），行内点击仍为 seek
                .width('86%')
                .textAlign(TextAlign.Center)
                .padding({ top: 10, bottom: 10 })
                .onClick(() => {
                  if (line.isClickable()) {
                    this.onSeek(line.start);
                  }
                })
            }
            .onClick(() => {
              // 行外空白区点击：切回封面
              this.onBlankTap();
            })
          }, (line: LyricLine, index: number) => index + '_' + line.start)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .onClick(() => {
          this.onBlankTap();
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}