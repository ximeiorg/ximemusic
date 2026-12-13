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

import { EventBus, Events, EventBusCallback } from '../common/EventBus';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';
import { CoverArt } from './CoverArt';
import { RotatingCover } from './PlayerSheet';
import { PlaybackService } from '../playback/PlaybackService';
import { PlayState } from '../playback/PlayerController';
import { loadGlowColors } from '../data/CoverGlow';
import { withAlpha } from '../data/CoverPalette';

/**
 * 底部播放条（P3-01，对标安卓 preview_player.xml）：
 * 封面占位 + 曲目标题/艺术家 + 播放暂停 + 下一首；
 * 显隐由父页面根据队列是否为空控制。
 */
@Component
export struct PlaybackBar {
  /** 紧凑模式：与底部导航并排时使用，隐藏文字、缩小封面与按钮 */
  @Prop compact: boolean = false;
  @State private title: string = '';
  @State private artist: string = '';
  @State private playing: boolean = false;
  /** P3-22 当前曲目封面 */
  @State private coverPath: string = '';
  /** 沉浸光感：封面主色微染 */
  @State private glowHex: string = '';
  /** P3-19 点击播放条回调（父页面展开播放详情） */
  onExpand: () => void = (): void => {};
  /** P3-20 上滑手势回调（展开全屏播放页） */
  onSwipeUp: () => void = (): void => {};
  private panStartY: number = 0;
  private snapshotCallback: EventBusCallback | null = null;

  aboutToAppear(): void {
    this.snapshotCallback = (payload: Object | undefined): void => {
      const snapshot: PlaybackSnapshot = payload as PlaybackSnapshot;
      this.title = snapshot.title;
      this.artist = snapshot.artist;
      this.playing = snapshot.playing;
      this.coverPath = snapshot.coverPath;
      loadGlowColors(snapshot.coverPath).then((glow): void => {
        this.glowHex = glow !== null ? glow.vivid : '';
      });
    };
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.snapshotCallback);
  }

  aboutToDisappear(): void {
    if (this.snapshotCallback !== null) {
      EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.snapshotCallback);
      this.snapshotCallback = null;
    }
  }

  private togglePlayPause(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return;
    }
    service.playPauseToggle();
  }

  private skipNext(): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null) {
      return;
    }
    service.next();
  }

  build() {
    Row({ space: this.compact ? 6 : 12 }) {
      if (this.compact) {
        // 紧凑模式：仅一个封面即播放/暂停键，播放中缓慢旋转，与导航胶囊等高对齐
        Stack({ alignContent: Alignment.Center }) {
          RotatingCover({ coverPath: this.coverPath, side: 56, playing: this.playing,
            cornerRadius: 28 })
          Column()
            .width(32)
            .height(32)
            .borderRadius(16)
            .backgroundColor('#4D000000')
          SymbolGlyph(this.playing ? $r('sys.symbol.pause_fill') :
            $r('sys.symbol.play_fill'))
            .fontSize(18)
            .fontColor(['#FFFFFF'])
        }
        .width(56)
        .height(56)
        // 圆角与投影都落在同一个圆形上，投影才是圆的（方形容器会投出方形光晕）
        .borderRadius(28)
        .shadow({ radius: 24, color: '#28000000', offsetY: 8 })
        .onClick(() => {
          this.togglePlayPause();
        })
        // 长按进入播放页
        .gesture(LongPressGesture({ repeat: false, duration: 400 })
          .onAction(() => {
            this.onExpand();
          }))
      } else {
        CoverArt({ coverPath: this.coverPath, side: 50, radius: 8 })
        Column({ space: 2 }) {
          if (this.title.length > 12) {
            // P3-19 长标题跑马灯
            Marquee({ start: true, loop: -1, src: this.title })
              .fontSize(16)
              .fontColor($r('app.color.color_text_primary'))
          } else {
            Text(this.title.length > 0 ? this.title : '未播放')
              .fontSize(16)
              .fontColor($r('app.color.color_text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          Text(this.artist)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      if (!this.compact) {
        Button() {
          SymbolGlyph($r('sys.symbol.chevron_forward'))
            .fontSize(22)
            .fontColor([$r('app.color.color_text_primary')])
        }
        .width(48)
        .height(48)
        .borderRadius(24)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          this.skipNext();
        })
      }
    }
    .width('100%')
    .padding(this.compact ? 0 : { left: 16, right: 8, top: 10, bottom: 10 })
    .backgroundColor(this.compact ? Color.Transparent : $r('app.color.color_surface'))
    // 悬浮胶囊形态（紧凑模式直接以圆形封面呈现，无底板无投影）
    .borderRadius(this.compact ? 24 : 16)
    // 紧凑模式的投影画在自己的圆形上，不能被根容器裁掉
    .clip(!this.compact)
    // 沉浸光感：封面主色淡染叠在表面色之上
    .linearGradient({
      angle: 90,
      colors: !this.compact && this.glowHex.length > 0 ?
        [[withAlpha(this.glowHex, 0.14), 0], [withAlpha(this.glowHex, 0.04), 1]] :
        [['#00000000', 0], ['#00000000', 1]]
    })
    .animation({ duration: 400, curve: Curve.EaseInOut })
    .onClick(() => {
      // P3-19 点击播放条展开详情（按钮自身已消费点击）
      this.onExpand();
    })
    .gesture(PanGesture({ direction: PanDirection.Vertical, distance: 24 })
      .onActionStart((event: GestureEvent): void => {
        this.panStartY = event.fingerList[0].globalY;
      })
      .onActionEnd((event: GestureEvent): void => {
        // P3-20 上滑展开
        if (this.panStartY - event.fingerList[0].globalY > 40) {
          this.onSwipeUp();
        }
      }))
  }
}
