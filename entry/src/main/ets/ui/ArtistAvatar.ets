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

/**
 * 艺术家默认头像：名字首字 + 按名字取色的渐变圆。
 *
 * 配色取自固定的柔和调色板（暗色下不刺眼），同一名字永远得到同一种颜色，
 * 不同艺术家之间自然区分；圆内叠一层左上角径向高光，避免纯色平板的廉价感。
 */
const AVATAR_PALETTE: string[][] = [
  ['#8FA3D6', '#4E5D8C'], // 蓝
  ['#D68FA8', '#8C4E62'], // 玫红
  ['#8FD6AC', '#4E8C66'], // 绿
  ['#D6B88F', '#8C724E'], // 暖沙
  ['#A98FD6', '#63508C'], // 紫
  ['#8FD0D6', '#4E818C'], // 青
  ['#D6988F', '#8C5E4E'], // 砖红
  ['#B4D68F', '#6E8C4E'], // 橄榄
  ['#8FB6D6', '#4E708C'], // 钢蓝
  ['#D68FCE', '#8C4E84']  // 洋红
];

@Component
export struct ArtistAvatar {
  name: string = '';
  /** 直径（vp）：用于换算字号与高光半径 */
  side: number = 96;

  /** 名字的稳定哈希：同一名字每次取到同一组配色 */
  private hashOf(text: string): number {
    let h: number = 7;
    for (let i: number = 0; i < text.length; i++) {
      h = (h * 31 + text.charCodeAt(i)) % 100003;
    }
    return h;
  }

  private palette(): string[] {
    return AVATAR_PALETTE[this.hashOf(this.name) % AVATAR_PALETTE.length];
  }

  /** 取名字的视觉首字：中文取首字，英文名取首字母大写 */
  private initial(): string {
    if (this.name.length === 0) {
      return '?';
    }
    const first: string = this.name.substring(0, 1);
    return first.toUpperCase();
  }

  /** 均衡器条高度比例（0.45~1.0）：按名字哈希生成，每个艺术家图案不同 */
  private barRatios(): number[] {
    const h: number = this.hashOf(this.name);
    const ratios: number[] = [];
    for (let i: number = 0; i < 4; i++) {
      const seed: number = (h >> (i * 3)) % 100;
      ratios.push(0.45 + (seed % 56) / 100);
    }
    return ratios;
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 渐变底色
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 135,
          colors: [[this.palette()[0], 0], [this.palette()[1], 1]]
        })
      // 首字：只做背景纹理，斜向铺开、低透明度
      Text(this.initial())
        .fontSize(this.side * 0.98)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1CFFFFFF')
        .textAlign(TextAlign.Center)
        .rotate({ angle: -14 })
      // 主体：均衡器条（高度随名字变化，底部对齐向上生长）
      Row({ space: this.side * 0.048 }) {
        ForEach(this.barRatios(), (ratio: number, index: number) => {
          Column()
            .width(this.side * 0.058)
            .height(this.side * 0.30 * ratio)
            .borderRadius(999)
            .backgroundColor('#F2FFFFFF')
        }, (ratio: number, index: number) => `${index}-${ratio}`)
      }
      .height(this.side * 0.30)
      .alignItems(VerticalAlign.Bottom)
      // 左上角高光
      Column()
        .width('100%')
        .height('100%')
        .radialGradient({
          center: ['30%', '26%'],
          radius: `${Math.max(40, this.side * 0.85)}vp`,
          colors: [['#1FFFFFFF', 0], ['#00FFFFFF', 1]]
        })
    }
    .width('100%')
    .aspectRatio(1)
    .borderRadius(999)
    .clip(true)
    // 纯展示组件：不参与命中测试，点击交给外层卡片
    .hitTestBehavior(HitTestMode.None)
  }
}
