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

import image from '@ohos.multimedia.image';
import { common } from '@kit.AbilityKit';
import { CoverCache } from '../data/CoverCache';
import { Logger } from '../common/Logger';
import { BusinessError } from '@kit.BasicServicesKit';

const LOG: Logger = new Logger('CoverArt');

/**
 * P3-22 封面位：有内嵌封面显示圆角图；无封面显示默认占位效果
 * （深色圆角块 + 音符glyph），保证列表/网格视觉统一。
 * P3-32：经 CoverCache 取图（内存 LRU + 磁盘缩略图 + 按档位降采样）。
 */
@Component
export struct CoverArt {
  @Prop @Watch('onCoverChanged') coverPath: string;
  @Prop side: number;
  @Prop radius: number;
  /** 当前请求路径（异步回调防串） */
  private requested: string = '';
  @State private pm: image.PixelMap | undefined = undefined;

  aboutToAppear(): void {
    this.onCoverChanged();
  }

  onCoverChanged(): void {
    this.requested = this.coverPath;
    if (this.coverPath.length === 0) {
      this.pm = undefined;
      return;
    }
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx === undefined) {
      return;
    }
    CoverCache.load(ctx, this.coverPath, this.side).then((pm: image.PixelMap): void => {
      if (this.requested === this.coverPath) {
        this.pm = pm;
      }
    }).catch((err: Object): void => {
      LOG.warn('cover load fail code=' + (err as BusinessError).code + ' path=' + this.coverPath);
    });
  }

  build() {
    if (this.coverPath.length > 0 && this.pm !== undefined) {
      Image(this.pm)
        .width(this.side)
        .height(this.side)
        .borderRadius(this.radius)
        .objectFit(ImageFit.Cover)
        .backgroundColor($r('app.color.color_surface_elevated'))
    } else if (this.coverPath.length > 0) {
      // 解码中：占位底色，避免列表跳动
      Column()
        .width(this.side)
        .height(this.side)
        .borderRadius(this.radius)
        .backgroundColor($r('app.color.color_surface_elevated'))
    } else {
      Column() {
        Text('♪')
          .fontSize(this.side * 0.45)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .width(this.side)
      .height(this.side)
      .borderRadius(this.radius)
      .backgroundColor($r('app.color.color_cover_placeholder'))
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
    }
  }
}