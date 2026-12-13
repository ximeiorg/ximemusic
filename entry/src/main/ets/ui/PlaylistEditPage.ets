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

import { Song } from '../model/LibraryEntities';
import { reorder } from '../data/PlaylistStore';

/** 编辑页行高（拖拽位移换算用） */
const EDIT_ROW_HEIGHT: number = 64;

/**
 * P3-34 播放列表编辑页（P3-34）：
 * 草稿列表 + 长按拖拽排序 + 行删除 + 「应用」提交 / 返回时丢弃询问。
 */
@Component
export struct PlaylistEditPage {
  @Prop playlistName: string;
  @Prop initialSongs: Song[];
  /** 提交回调：参数为草稿顺序的路径列表 */
  onApply: (paths: string[]) => void = () => {};
  onClose: () => void = () => {};

  @State private draft: Song[] = [];
  @State private dragIdx: number = -1;
  @State private dragDy: number = 0;
  /** 触摸起点与拖拽起点（onTouch 位移换算用） */
  private downY: number = 0;
  private dragStartY: number = 0;
  @State private hoverIdx: number = -1;
  @State private confirmQuit: boolean = false;

  aboutToAppear(): void {
    this.draft = this.initialSongs.slice();
  }

  /** 是否相对初始草稿有改动 */
  private isDirty(): boolean {
    if (this.draft.length !== this.initialSongs.length) {
      return true;
    }
    for (let i = 0; i < this.draft.length; i++) {
      if (this.draft[i].path !== this.initialSongs[i].path) {
        return true;
      }
    }
    return false;
  }

  private requestQuit(): void {
    if (this.isDirty()) {
      this.confirmQuit = true;
    } else {
      this.onClose();
    }
  }

  build() {
    Column() {
      // 顶栏：返回（丢弃询问）+ 标题 + 应用
      Row() {
        Button() {
          SymbolGlyph($r('sys.symbol.chevron_forward')).fontSize(16)
            .fontColor([$r('app.color.color_text_primary')])
            .rotate({ angle: 180 })
        }
        .height(32)
        .width(32)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.requestQuit();
        })
        Text(`编辑 · ${this.playlistName}`)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Button('应用')
          .fontSize(13)
          .height(32)
          .borderRadius(16)
          .backgroundColor($r('app.color.color_accent'))
          .fontColor(Color.White)
          .onClick(() => {
            const paths: string[] = this.draft.map((s: Song): string => s.path);
            this.onApply(paths);
          })
      }
      .width('100%')
      .padding({ left: 8, right: 16, top: 4, bottom: 4 })

      List({ space: 0 }) {
        ForEach(this.draft, (song: Song, index: number) => {
          ListItem() {
            this.editRow(song, index)
          }
        }, (song: Song) => song.path)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Auto)

      if (this.confirmQuit) {
        Column({ space: 12 }) {
          Text('放弃未应用的修改？')
            .fontSize(16)
            .fontColor($r('app.color.color_text_primary'))
          Row({ space: 12 }) {
            Button('继续编辑')
              .fontSize(13)
              .height(32)
              .borderRadius(16)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_primary'))
              .onClick(() => {
                this.confirmQuit = false;
              })
            Button('放弃')
              .fontSize(13)
              .height(32)
              .borderRadius(16)
              .backgroundColor($r('app.color.color_accent'))
              .fontColor(Color.White)
              .onClick(() => {
                this.confirmQuit = false;
                this.onClose();
              })
          }
        }
        .padding(24)
        .borderRadius(16)
        .backgroundColor($r('app.color.color_surface'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.color_page_background'))
  }

  @Builder
  editRow(song: Song, index: number) {
    Row({ space: 12 }) {
      Text(`${index + 1}`)
        .fontSize(13)
        .fontColor($r('app.color.color_text_secondary'))
        .width(24)
      Column({ space: 2 }) {
        Text(song.title)
          .fontSize(15)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(song.artist)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      // 删除行（对应安卓滑动删除的按钮替代）
      Button('−')
        .fontSize(14)
        .height(28)
        .width(28)
        .borderRadius(14)
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .fontColor($r('app.color.color_text_secondary'))
        .onClick(() => {
          const next: Song[] = this.draft.slice();
          next.splice(index, 1);
          this.draft = next;
        })

      // 拖拽手柄：长按后上下拖动排序
      Text('≡')
        .fontSize(18)
        .fontColor($r('app.color.color_text_secondary'))
    }
    .width('100%')
    .height(EDIT_ROW_HEIGHT)
    .padding({ left: 16, right: 16 })
    .backgroundColor(this.hoverIdx === index && this.dragIdx >= 0 ?
      $r('app.color.color_surface_elevated') : Color.Transparent)
    .offset({ y: this.dragIdx === index ? this.dragDy : 0 })
    .zIndex(this.dragIdx === index ? 10 : 0)
    .gesture(LongPressGesture({ repeat: false }).onAction(() => {
      this.dragIdx = index;
      this.hoverIdx = index;
      this.dragStartY = this.downY;
      this.dragDy = 0;
    }))
    // 拖拽位移用 onTouch 跟踪（避免长按与 Pan 手势互斥）
    .onTouch((event: TouchEvent): void => {
      const touch: TouchObject = event.touches[0];
      if (event.type === TouchType.Down) {
        this.downY = touch.y;
      } else if (event.type === TouchType.Move && this.dragIdx === index) {
        this.dragDy = touch.y - this.dragStartY;
        const target: number = Math.max(0,
          Math.min(this.draft.length - 1,
            index + Math.round(this.dragDy / EDIT_ROW_HEIGHT)));
        this.hoverIdx = target;
      } else if ((event.type === TouchType.Up || event.type === TouchType.Cancel) &&
        this.dragIdx === index) {
        if (this.hoverIdx !== index) {
          this.draft = reorder(this.draft, index, this.hoverIdx);
        }
        this.dragIdx = -1;
        this.dragDy = 0;
        this.hoverIdx = -1;
      }
    })
  }
}