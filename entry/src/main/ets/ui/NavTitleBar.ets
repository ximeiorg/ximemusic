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

import { LengthMetrics, display } from '@kit.ArkUI';
import { deviceInfo } from '@kit.BasicServicesKit';
import { TopBar } from './TopBar';

/** 全局状态栏高度（px）：由窗口在启动时上报 */
const INSET_TOP_KEY: string = 'insetTopPx';

/** 全局当前详情标题（专辑/艺术家名）：为空时二级页显示分类名 */
const DETAIL_TITLE_KEY: string = 'categoryDetailTitle';

/** px → vp：静态方法内没有组件上下文，用屏幕密度换算 */
function pxToVpSafe(px: number): number {
  try {
    const density: number = display.getDefaultDisplaySync().densityPixels;
    return density > 0 ? px / density : px;
  } catch (err) {
    return px;
  }
}

/**
 * 二级页标题栏内容层：返回 + 标题。
 *
 * 与主页标题栏同一套机制：
 * - 标题栏总高 = 栏高 + 状态栏高度，并在内部先用 Blank 让出状态栏；
 * - 栏面不画任何背景，渐变模糊由系统标题栏承担（titleOptions 配 STACK + GRADUAL_BLUR）。
 * 自绘背景层会盖住系统模糊，务必保持本组件透明。
 */
@Component
export struct NavTitleBar {
  @Prop title: string = '';
  /** 返回动作（通常为页面栈 pop） */
  onBack: () => void = () => {
  };
  /** 状态栏高度（px） */
  @StorageProp('insetTopPx') private insetTopPx: number = 0;

  /** 标题栏总高（vp）：栏高 + 状态栏，与主页一致 */
  static barHeightVp(): number {
    const inset: number = AppStorage.get<number>(INSET_TOP_KEY) ?? 0;
    return TopBar.HEIGHT + pxToVpSafe(inset);
  }

  /** 内容区顶部让位（vp）：内容从标题栏下方开始 */
  static contentClearance(): number {
    const inset: number = AppStorage.get<number>(INSET_TOP_KEY) ?? 0;
    return TopBar.HEIGHT + pxToVpSafe(inset);
  }

  /** 打开某条目的详情时调用：标题栏显示该条目名 */
  static setDetailTitle(title: string): void {
    AppStorage.setOrCreate(DETAIL_TITLE_KEY, title);
  }

  /** 标题栏选项：STACK 堆叠 + 滚动渐变模糊（56vp 内由透明渐变到全模糊） */
  static titleOptions(): NavigationTitleOptions {
    const options: NavigationTitleOptions = { barStyle: BarStyle.STACK };
    if (deviceInfo.sdkApiVersion >= 26) {
      const effect: ScrollEffectOptions = {
        scrollEffectType: ScrollEffectType.GRADUAL_BLUR,
        blurEffectiveStartOffset: LengthMetrics.vp(0),
        blurEffectiveEndOffset: LengthMetrics.vp(TopBar.HEIGHT)
      };
      options.scrollEffectOptions = effect;
    }
    return options;
  }

  build() {
    Column() {
      // 先在内部让出状态栏，再画返回键与标题（与主页标题栏一致）
      Blank().height(px2vp(this.insetTopPx))
      Row() {
        Button() {
          // 鸿蒙系统默认返回样式：纯左尖括号（无箭尾）
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(26)
            .fontColor([$r('app.color.color_text_primary')])
            .draggable(false)
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor(Color.Transparent)
        .margin({ left: 8 })
        .onClick((): void => {
          this.onBack();
        })
        Text(this.title)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .margin({ left: 8 })
        Blank()
      }
      .width('100%')
      .height(TopBar.HEIGHT)
      .padding({ right: 16 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(TopBar.HEIGHT + px2vp(this.insetTopPx))
  }
}
