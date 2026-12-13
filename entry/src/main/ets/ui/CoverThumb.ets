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

import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { CoverCache } from '../data/CoverCache';

/**
 * 方形封面缩略图：异步解码；没有封面或解码未就绪时，显示默认黑胶唱片封面。
 *
 * 默认封面完全由 ArkUI 绘制（无图片资源）：
 * 唱片本体用对角线性渐变做立体感，三圈同心细线做纹路，
 * 中心是强调色标签 + 中心孔，右上到左下叠一层弱高光。
 */
@Component
export struct CoverThumb {
  path: string = '';
  /** 展示边长（vp），用于选择缩略图档位 */
  side: number = 96;
  radius: number = 8;
  @State private pm: image.PixelMap | undefined = undefined;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    if (this.path.length === 0) {
      return;
    }
    const ctx: common.UIAbilityContext =
      this.getUIContext().getHostContext() as common.UIAbilityContext;
    try {
      this.pm = await CoverCache.load(ctx, this.path, this.side);
    } catch (err) {
      this.pm = undefined;
    }
  }

  build() {
    Column() {
      if (this.pm !== undefined) {
        Image(this.pm)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .borderRadius(this.radius)
      } else {
        this.defaultCover()
      }
    }
    .width('100%')
    .aspectRatio(1)
    .borderRadius(this.radius)
    .backgroundColor($r('app.color.color_cover_placeholder'))
    .clip(true)
  }

  /** 默认封面：黑胶唱片 */
  @Builder
  defaultCover() {
    Stack({ alignContent: Alignment.Center }) {
      // 唱片本体：对角渐变让圆盘有受光感
      Column()
        .width('82%')
        .aspectRatio(1)
        .borderRadius(999)
        .linearGradient({
          angle: 135,
          colors: [
            [$r('app.color.color_disc_light'), 0],
            [$r('app.color.color_disc_dark'), 0.55],
            [$r('app.color.color_disc_light'), 1]
          ]
        })

      // 内圈纹路（由外到内逐圈变淡）
      Column()
        .width('68%')
        .aspectRatio(1)
        .borderRadius(999)
        .border({ width: 0.5, color: $r('app.color.color_disc_groove') })
        .opacity(0.7)
      Column()
        .width('55%')
        .aspectRatio(1)
        .borderRadius(999)
        .border({ width: 0.5, color: $r('app.color.color_disc_groove') })
        .opacity(0.55)
      Column()
        .width('42%')
        .aspectRatio(1)
        .borderRadius(999)
        .border({ width: 0.5, color: $r('app.color.color_disc_groove') })
        .opacity(0.4)

      // 中心标签
      Column()
        .width('29%')
        .aspectRatio(1)
        .borderRadius(999)
        .backgroundColor($r('app.color.color_disc_label'))
      // 中心孔
      Column()
        .width('7%')
        .aspectRatio(1)
        .borderRadius(999)
        .backgroundColor($r('app.color.color_cover_placeholder'))

      // 高光：左上到右下的斜向反光，增强材质感
      Column()
        .width('82%')
        .aspectRatio(1)
        .borderRadius(999)
        .linearGradient({
          angle: 135,
          colors: [
            ['#33FFFFFF', 0],
            ['#00FFFFFF', 0.42],
            ['#14FFFFFF', 1]
          ]
        })
    }
    .width('100%')
    .aspectRatio(1)
  }
}
