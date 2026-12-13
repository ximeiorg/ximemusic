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

import { SpectrumBars, VinylDisc } from './CardDecor';

/**
 * 服务卡片：横幅 2*4 通栏式。
 * 整卡内边距包裹：封面正方形吃满内高圆角落左，右侧文字与频谱条垂直居中，
 * 右端强调色播放圆钮；点任意处回应用，圆钮直推 toggle。
 */
@Entry
@Component
struct PlayerWideCard {
  @LocalStorageProp('title') title: string = '';
  @LocalStorageProp('artist') artist: string = '';
  @LocalStorageProp('cover') cover: string = '';
  @LocalStorageProp('playing') playing: boolean = false;

  private open(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { cardAction: 'open' }
    });
  }

  private toggle(): void {
    postCardAction(this, {
      action: 'router',
      abilityName: 'EntryAbility',
      params: { cardAction: 'toggle' }
    });
  }

  build() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        if (this.cover.length > 0) {
          Image(this.cover)
            .height('100%')
            .aspectRatio(1)
            .objectFit(ImageFit.Cover)
            .alt($r('app.color.color_cover_placeholder'))
        } else {
          VinylDisc()
        }
      }
      .height('100%')
      .aspectRatio(1)
      .borderRadius(12)
      .clip(true)

      Column({ space: 5 }) {
        Text(this.title.length > 0 ? this.title : '未在播放')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Text(this.artist)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        SpectrumBars({ playing: this.playing, unit: 14 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 12, right: 10 })

      Button() {
        SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
          .fontSize(18)
          .fontColor([Color.White])
      }
      .width(44)
      .height(44)
      .buttonStyle(ButtonStyleMode.NORMAL)
      .backgroundColor($r('app.color.color_accent'))
      .borderRadius(22)
      .padding(0)
      .onClick((): void => this.toggle())
    }
    .width('100%')
    .height('100%')
    .padding(10)
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.color_surface'))
    .onClick((): void => this.open())
  }
}