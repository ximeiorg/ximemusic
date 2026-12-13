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

import { SongTabPage } from './SongTabPage';

/**
 * 曲库（底部导航第二页）：
 * 本地音乐列表（全部歌曲）；顶部标题栏与"播放列表"入口由主页承载。
 */
@Component
export struct LibraryPage {
  stack: NavPathStack | null = null;
  /** 状态栏高度（px）：全屏布局下页面自己让位 */
  @StorageProp('insetTopPx') private insetTopPx: number = 0;

  build() {
    // 内容延伸到主页标题栏之下（STACK 标题栏），列表从栏下滚过
    Stack({ alignContent: Alignment.Top }) {
      SongTabPage()
        .width('100%')
        .height('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ top: px2vp(this.insetTopPx) })
  }
}
