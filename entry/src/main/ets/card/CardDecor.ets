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

/**
 * 卡片共享装饰：黑胶唱片占位 + 频谱条母题。
 * 与 CoverThumb.defaultCover 同套绘制；卡片页同模块导入使用。
 */

/** 黑胶唱片占位：对角渐变盘体 + 三圈渐淡纹路 + 强调色标签 + 中心孔 + 斜向高光 */
@Component
export struct VinylDisc {
  build() {
    Stack({ alignContent: Alignment.Center }) {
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
      Column()
        .width('29%')
        .aspectRatio(1)
        .borderRadius(999)
        .backgroundColor($r('app.color.color_disc_label'))
      Column()
        .width('7%')
        .aspectRatio(1)
        .borderRadius(999)
        .backgroundColor($r('app.color.color_cover_placeholder'))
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
    .height('100%')
  }
}

/** 频谱条母题：五根圆角柱，播放态强调色、暂停态次级色（静态高度排布） */
@Component
export struct SpectrumBars {
  @Prop playing: boolean = false;
  /** 柱高基准（vp），其余柱按 [0.45, 0.75, 1, 0.75, 0.45] 缩放 */
  unit: number = 16;

  private heights(): number[] {
    return [this.unit * 0.45, this.unit * 0.75, this.unit, this.unit * 0.75, this.unit * 0.45];
  }

  build() {
    Row({ space: 3 }) {
      ForEach(this.heights(), (h: number, idx: number): void => {
        Column()
          .width(3)
          .height(h)
          .borderRadius(2)
          .backgroundColor(this.playing ? $r('app.color.color_accent') : $r('app.color.color_text_secondary'))
          .opacity(this.playing ? 1 : 0.55)
      }, (h: number, idx: number): string => idx.toString())
    }
    .alignItems(VerticalAlign.Center)
  }
}