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

import { PlaylistTabPage } from '../ui/PlaylistTabPage';
import { NavTitleBar } from '../ui/NavTitleBar';

/** 播放列表页：从曲库进入，承载用户自建播放列表 */
@Component
export struct PlaylistPage {
  private stack: NavPathStack | null = null;
  @StorageProp('insetTopPx') private insetTopPx: number = 0;

  @Builder
  titleBar() {
    NavTitleBar({ title: '播放列表', onBack: (): void => {
      if (this.stack !== null) {
        this.stack.pop();
      }
    } })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          PlaylistTabPage()
        }
        .width('100%')
        .height('100%')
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
export function playlistPageBuilder(): void {
  PlaylistPage();
}
