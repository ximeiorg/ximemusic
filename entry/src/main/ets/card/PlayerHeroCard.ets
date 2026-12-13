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
 * 服务卡片：英雄幅 4*4。
 * 满幅封面 + 底部渐变 scrim 压标题/艺术家 + 底行频谱条与强调色播放圆钮。
 * 无封面时 scrim 与文字色走亮色档（唱片占位可读）。
 */
@Entry
@Component
struct PlayerHeroCard {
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
    Column() {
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
          .padding(18)
        }

        Column()
          .width('100%')
          .height(72)
          .linearGradient({
            angle: 0,
            colors: this.cover.length > 0
              ? [['#8A000000', 0], ['#00000000', 1]]
              : [['#8AFFFFFF', 0], ['#00FFFFFF', 1]]
          })

        Column({ space: 2 }) {
          Text(this.title.length > 0 ? this.title : '未在播放')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.cover.length > 0 ? Color.White : $r('app.color.color_text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')

          Text(this.artist)
            .fontSize(12)
            .fontColor(this.cover.length > 0 ? '#CCFFFFFF' : $r('app.color.color_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .padding({ left: 12, right: 12, bottom: 8 })
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .layoutWeight(1)
      .borderRadius(18)
      .clip(true)
      .onClick((): void => this.open())

      Row() {
        SpectrumBars({ playing: this.playing, unit: 18 })
        Blank()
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
      .padding({ top: 8, left: 4, right: 4 })
      .onClick((): void => this.open())
    }
    .width('100%')
    .height('100%')
    .padding(10)
    .backgroundColor($r('app.color.color_surface'))
    .onClick((): void => this.open())
  }
}