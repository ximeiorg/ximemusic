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

import { AlbumTabPage } from '../ui/AlbumTabPage';
import { ArtistTabPage } from '../ui/ArtistTabPage';
import { GenreTabPage } from '../ui/GenreTabPage';
import { FolderTabPage } from '../ui/FolderTabPage';
import { NavTitleBar } from '../ui/NavTitleBar';
import { HdsNavDestination, hdsMaterial, ScrollEffectType, HdsNavigationTitleBarStyle } from '@kit.UIDesignKit';

/** 分类页：首页宫格进入，按分类渲染对应列表 */
@Component
export struct CategoryPage {
  category: string = '专辑';
  private stack: NavPathStack | null = null;
  @StorageProp('insetTopPx') private insetTopPx: number = 0;
  /** 详情态标题（专辑/艺术家名）：为空时显示分类名 */
  @StorageProp('categoryDetailTitle') private detailTitle: string = '';

  /** 标题栏取色：主色文字 + 白底圆形返回键（HDS 沉浸光感路径） */
  private titleBarStyle(): HdsNavigationTitleBarStyle {
    const style: HdsNavigationTitleBarStyle = {
      contentStyle: {
        titleStyle: {
          mainTitleColor: $r('app.color.color_text_primary')
        },
        backIconStyle: {
          iconColor: $r('app.color.color_text_primary'),
          backgroundColor: $r('app.color.color_titlebar_icon_bg')
        }
      }
    };
    return style;
  }

  build() {
    HdsNavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          if (this.category === '艺术家') {
            ArtistTabPage()
          } else if (this.category === '流派') {
            GenreTabPage()
          } else if (this.category === '文件夹') {
            FolderTabPage()
          } else {
            AlbumTabPage()
          }
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
    }
    .titleBar({
      content: {
        title: {
          mainTitle: this.detailTitle.length > 0 ? this.detailTitle : this.category
        }
      },
      style: {
        scrollEffectOpts: {
          enableScrollEffect: true,
          scrollEffectType: ScrollEffectType.IMMERSIVE_GRADIENT_BLUR
        },
        originalStyle: this.titleBarStyle(),
        scrollEffectStyle: this.titleBarStyle(),
        systemMaterialEffect: {
          materialType: hdsMaterial.MaterialType.ADAPTIVE,
          materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
        }
      },
      // 标题栏让位状态栏：不顶进状态栏区域
      avoidLayoutSafeArea: true
    })
    .onBackPressed((): boolean => {
      // 实时读全局值：详情态先退回列表，列表态交给默认 pop
      const title: string = AppStorage.get<string>('categoryDetailTitle') ?? '';
      if (title.length > 0) {
        NavTitleBar.setDetailTitle('');
        return true;
      }
      return false;
    })
    .onReady((ctx: NavDestinationContext): void => {
      this.stack = ctx.pathStack;
    })
  }
}

@Builder
export function categoryPageBuilder(name: string, param: ESObject): void {
  CategoryPage({ category: param as string });
}
