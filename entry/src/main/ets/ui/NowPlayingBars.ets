/**
 * P3-17 正在播放指示：三根跳动竖条（对应安卓 NowPlayingDrawable 动画）。
 * 播放中每 300ms 换一组高度 pattern，高度变化走隐式动画。
 */
const BAR_PATTERNS: number[][] = [
  [5, 11, 7],
  [11, 5, 11],
  [7, 11, 5]
];

@Component
export struct NowPlayingBars {
  @Prop @Watch('onPlayingChange') playing: boolean;
  @State private tick: number = 0;
  private timer: number = -1;

  aboutToAppear(): void {
    this.sync();
  }

  aboutToDisappear(): void {
    this.stop();
  }

  private onPlayingChange(): void {
    this.sync();
  }

  private sync(): void {
    if (this.playing) {
      this.start();
    } else {
      this.stop();
    }
  }

  private start(): void {
    if (this.timer >= 0) {
      return;
    }
    this.timer = setInterval((): void => {
      this.tick++;
    }, 300);
  }

  private stop(): void {
    if (this.timer >= 0) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  build() {
    Row({ space: 2 }) {
      ForEach([0, 1, 2], (i: number) => {
        Column()
          .width(3)
          .borderRadius(2)
          .height(BAR_PATTERNS[this.tick % 3][i])
          .backgroundColor($r('app.color.color_accent'))
          .animation({ duration: 250, curve: Curve.EaseInOut })
      }, (i: number) => i.toString())
    }
    .height(14)
    .alignItems(VerticalAlign.Bottom)
  }
}