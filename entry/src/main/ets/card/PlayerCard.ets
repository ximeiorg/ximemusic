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

import { VinylDisc } from './CardDecor';

/**
 * 服务卡片：方幅 2*2 满幅背景式。
 * 封面铺满整卡作背景 + 底部渐变 scrim 压标题/艺术家与播放圆钮；
 * 无封面时唱片占位居中、scrim 与文字走亮色档。
 * 点任意处 postCardAction router 回应用（cardAction=open），圆钮直推 toggle。
 */
@Entry
@Component
struct PlayerCard {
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
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.cover.length > 0) {
        Image(this.cover)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .alt($r('app.color.color_cover_placeholder'))
      } else {
        Column() {
          VinylDisc()
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .padding(16)
      }

      Column()
        .width('100%')
        .height(92)
        .linearGradient({
          angle: 0,
          colors: this.cover.length > 0
            ? [['#99000000', 0], ['#00000000', 1]]
            : [['#99FFFFFF', 0], ['#00FFFFFF', 1]]
        })

      Row({ space: 8 }) {
        Column({ space: 2 }) {
          Text(this.title.length > 0 ? this.title : '未在播放')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.cover.length > 0 ? Color.White : $r('app.color.color_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(this.artist)
            .fontSize(11)
            .fontColor(this.cover.length > 0 ? '#CCFFFFFF' : $r('app.color.color_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button() {
          SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') : $r('sys.symbol.play_fill'))
            .fontSize(14)
            .fontColor([Color.White])
        }
        .width(30)
        .height(30)
        .buttonStyle(ButtonStyleMode.NORMAL)
        .backgroundColor($r('app.color.color_accent'))
        .borderRadius(15)
        .padding(0)
        .onClick((): void => this.toggle())
      }
      .width('100%')
      .padding({ left: 10, right: 10, bottom: 10 })
      .alignItems(VerticalAlign.Bottom)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.color_surface'))
    .onClick((): void => this.open())
  }
}