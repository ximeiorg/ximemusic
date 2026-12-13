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
 * 页面顶部标题栏：内容滚动时才浮现的半透明渐变玻璃。
 *
 * 用法：放在 Stack 顶端覆盖内容，页面滚动区自己在顶部留出 `TopBar.HEIGHT`
 * 的空白（并让内容从这个空白下方滚过），滚动回调里把 0~1 的进度喂给 `progress`。
 * progress 为 0 时只有文字浮在内容上，栏面完全透明；滚动到内容穿过栏底后栏面糊满。
 */
@Component
export struct TopBar {
  /** 栏高（vp），页面滚动区顶部留白应与此一致 */
  static readonly HEIGHT: number = 56;
  /** [占栏高比例, 模糊半径 vp]：越矮的层越糊，叠加出从顶到底的渐变模糊 */
  static readonly BLUR_RAMP: number[][] = [
    [1.0, 6],
    [0.72, 16],
    [0.46, 34],
    [0.24, 60]
  ];
  @Prop title: string = '';
  /** 0 = 未滚动，1 = 内容已滚到栏下 */
  @Prop progress: number = 0;
  /** 右侧操作区 */
  @BuilderParam trailing: () => void = this.emptyTrailing;

  @Builder
  emptyTrailing() {
  }

  /**
   * 栏面：毛玻璃 + 竖向渐隐。
   * `backgroundEffect` 会把同层后绘制的标题一起糊掉（实测标题被糊成一条），
   * 因此这里用 `backgroundBlurStyle` 做背景模糊（只糊后面的内容，不动标题），
   * 再叠一层"页底色 70% → 40% → 全透明"的竖向渐变，让底边没有硬边界。
   */
  @Builder
  scrim() {
    Column()
      .width('100%')
      .height(TopBar.HEIGHT + 16)
      .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THIN)
      .linearGradient({
        angle: 180,
        colors: [
          [$r('app.color.color_topbar_tint_strong'), 0],
          [$r('app.color.color_topbar_tint_weak'), 0.5],
          [$r('app.color.color_page_background_fade'), 1]
        ]
      })
      .opacity(this.progress)
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      this.scrim()
      Row() {
        Text(this.title)
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
        Blank()
        this.trailing()
      }
      .width('100%')
      .height(TopBar.HEIGHT)
      .padding({ left: 16, right: 16, top: 10, bottom: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(TopBar.HEIGHT)
  }
}
