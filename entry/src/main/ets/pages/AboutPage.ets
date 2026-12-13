/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
 *
 * This program is free software: you may redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import uiMaterial from '@ohos.arkui.uiMaterial';
import { MaterialKit } from '../ui/Material';
import { NavTitleBar } from '../ui/NavTitleBar';

/**
 * 关于页：图标徽记 + 版本/许可分组卡片。
 * 名称与文案一律中文（曦码音乐），不提移植源。
 */
@Component
export struct AboutPage {
  /** 分组卡片的光感材质 */
  private groupMaterial: uiMaterial.Material | undefined = MaterialKit.regular($r('app.color.color_material_tint'));
  private stack: NavPathStack = new NavPathStack();

  /** 信息行：左标签右值 */
  @Builder
  infoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(15)
        .fontColor($r('app.color.color_text_secondary'))
      Blank()
      Text(value)
        .fontSize(15)
        .fontColor($r('app.color.color_text_primary'))
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
  }

  @Builder
  body() {
    Scroll() {
      Column() {
        // 顶部让位：留出标题栏 + 状态栏高度
        Column().height(NavTitleBar.contentClearance())

        // 图标徽记 + 名称
        Stack() {
          Image($r('app.media.background'))
            .width(96)
            .height(96)
          Image($r('app.media.foreground'))
            .width(96)
            .height(96)
        }
        .width(96)
        .height(96)
        .borderRadius(24)
        .clip(true)
        .margin({ top: 28 })

        Text('曦码音乐')
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .margin({ top: 14 })

        Text('版本 1.0.0 · GPL-3.0-or-later')
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .margin({ top: 6 })

        // 信息分组
        this.caption('信息')
        Column() {
          this.infoRow('版本', '1.0.0')
          Divider()
            .strokeWidth(0.5)
            .color($r('app.color.color_divider'))
            .margin({ left: 16, right: 16 })
          this.infoRow('包名', 'com.kingzcheung.ximamusic')
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)

        // 许可分组
        this.caption('许可')
        Column() {
          Text('本应用遵循 GPL-3.0-or-later 许可证开源，\n保留版权与许可声明。')
            .fontSize(13)
            .fontColor($r('app.color.color_text_secondary'))
            .lineHeight(20)
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 60 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .backgroundColor($r('app.color.color_page_background'))
  }

  /** 分组标题 */
  @Builder
  caption(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor($r('app.color.color_text_secondary'))
      .width('100%')
      .padding({ left: 4, top: 20, bottom: 8 })
  }

  @Builder
  titleBar() {
    NavTitleBar({ title: '关于', onBack: (): void => {
      if (this.stack !== null) {
        this.stack.pop();
      }
    } })
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        Column() {
          this.body()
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
export function aboutPageBuilder(): void {
  AboutPage();
}