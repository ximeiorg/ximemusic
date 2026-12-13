/*
 * Copyright (C) 2024 Akane Foundation
 *
 * This file is part of Xime Music (ported from Gramophone 1.1.2, GPL-3.0).
 *
 * Xime Music is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Xime Music is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

/**
 * 歌词渲染 v2（P4-14）：逐字渐变高亮（karaoke 扫过）。
 * 对应安卓 NewLyricsView 的渐变 span 着色，鸿蒙侧用逐字 Span 取色实现：
 * 活动行内，当前词之前的字为高亮色，当前词内按 20dp 渐变带位置混合，
 * 词后为默认色；组件自带 33ms 时钟插值播放位置（外部 tick 为 500ms 太粗）。
 * 行级缩放/波浪滚动/居中跟随在 P4-15 完善；多演唱者布局在 P4-17。
 */
import { LyricLine, PlainLine, SemanticLyrics, Word, speakerIsBackground }
  from '../data/lyrics/LyricModels';

/** P4-14 字号：主行/翻译/背景人声（安卓 34/20/14sp，按播放页歌词区高度折半） */
const V2_SIZE_MAIN: number = 17;
const V2_SIZE_TL: number = 12;
const V2_SIZE_BG: number = 10;
/** 活动行（唱到的行）比基础字号加大 vp */
const V2_SIZE_ACTIVE_BUMP: number = 5;
/** List 上下留白（vp，对称）：短内容居中时追加 extra，轴线性恒为盒中心 */
const V2_PAD_TOP: number = 36;
/** 渐变带半宽（字宽单位）：安卓 20dp 渐变带，28sp 中文单字宽约 28vp，半宽约半字 */
const V2_BAND_HALF: number = 0.5;

/** 解析 #RRGGBB / #AARRGGBB（alpha 在前）为 [r,g,b,a] */
function v2ParseHex(hex: string): number[] {
  const eight: boolean = hex.length === 9;
  const alpha: number = eight ? parseInt(hex.substring(1, 3), 16) : 255;
  const body: string = eight ? hex.substring(3) : hex.substring(1);
  const r: number = parseInt(body.substring(0, 2), 16);
  const g: number = parseInt(body.substring(2, 4), 16);
  const b: number = parseInt(body.substring(4, 6), 16);
  return [r, g, b, alpha];
}

function v2Hex2(v: number): string {
  const s: string = v.toString(16);
  return s.length === 1 ? '0' + s : s;
}

/** 两个 ARGB hex 逐通道混合，t=0 取 a、t=1 取 b，恒返回 8 位 */
export function v2HexMix(a: string, b: string, t: number): string {
  const ca: number[] = v2ParseHex(a);
  const cb: number[] = v2ParseHex(b);
  const k: number = Math.min(1, Math.max(0, t));
  const r: number = Math.round(ca[0] + (cb[0] - ca[0]) * k);
  const g: number = Math.round(ca[1] + (cb[1] - ca[1]) * k);
  const bl: number = Math.round(ca[2] + (cb[2] - ca[2]) * k);
  const al: number = Math.round(ca[3] + (cb[3] - ca[3]) * k);
  // ArkUI 8 位串为 ARGB（alpha 在前）
  return '#' + v2Hex2(al) + v2Hex2(r) + v2Hex2(g) + v2Hex2(bl);
}

/** P4-14 最后一个 begin <= nowMs 的词；非活动行或无词时序返回 null */
export function v2FindWord(words: Word[] | null, nowMs: number, isActive: boolean): Word | null {
  if (words === null || words.length === 0 || !isActive) {
    return null;
  }
  let w: Word | null = null;
  for (let i = 0; i < words.length; i++) {
    if (words[i].begin <= nowMs) {
      w = words[i];
    } else {
      break;
    }
  }
  return w;
}

/** 当前词进度 0..1；endInclusive 缺失时以行尾兜底 */
export function v2WordProgress(nowMs: number, w: Word, lineEnd: number): number {
  const end: number = w.endInclusive !== null ? w.endInclusive : lineEnd;
  const span: number = end - w.begin;
  if (span <= 0) {
    return 1;
  }
  return Math.min(1, Math.max(0, (nowMs - w.begin) / span));
}

/** 单字颜色：词前高亮、词内按渐变带混合、词后默认 */
export function v2CharColor(index: number, w: Word | null, nowMs: number, lineEnd: number,
  isActive: boolean, hl: string, def: string): string {
  if (!isActive) {
    return def;
  }
  if (w === null) {
    // 无词时序：整行高亮
    return hl;
  }
  if (index < w.charFirst) {
    return hl;
  }
  const count: number = w.charCount();
  const p: number = v2WordProgress(nowMs, w, lineEnd);
  const bandCenter: number = p * (count + 1) - 0.5;
  const charCenter: number = index - w.charFirst + 0.5;
  const t: number = (charCenter - bandCenter + V2_BAND_HALF) / (2 * V2_BAND_HALF);
  if (t <= 0) {
    return hl;
  }
  if (t >= 1) {
    return def;
  }
  return v2HexMix(hl, def, t);
}

/** P4-14 单行歌词：逐字 Span 取色（已唱高亮 / 当前词渐变带 / 未唱默认） */
@Component
struct LyricLineV2 {
  @Prop line: LyricLine;
  @Prop @Watch('onNow') nowMs: number;
  @Prop isActive: boolean;
  @Prop hlColor: string;
  @Prop defColor: string;

  /** 当前词缓存（随 nowMs 更新，避免逐字扫描） */
  private curWord: Word | null = null;

  aboutToAppear(): void {
    this.curWord = v2FindWord(this.line.words, this.nowMs, this.isActive);
  }

  private onNow(): void {
    this.curWord = v2FindWord(this.line.words, this.nowMs, this.isActive);
  }

  private fontSize(): number {
    let base: number;
    if (this.line.isTranslated) {
      base = V2_SIZE_TL;
    } else if (this.line.speaker !== null && speakerIsBackground(this.line.speaker)) {
      base = V2_SIZE_BG;
    } else {
      base = V2_SIZE_MAIN;
    }
    // 唱到的那行大一些
    return base + (this.isActive ? V2_SIZE_ACTIVE_BUMP : 0);
  }

  private colorAt(index: number, w: Word | null): string {
    return v2CharColor(index, w, this.nowMs, this.line.end, this.isActive,
      this.hlColor, this.defColor);
  }

  build() {
    Text() {
      ForEach(this.line.text.split(''), (ch: string, ci: number) => {
        Span(ch)
          .fontColor(this.colorAt(ci, this.curWord))
      }, (ch: string, ci: number): string => ci + '_' + ch)
    }
    .fontSize(this.fontSize())
    // 行上不放 onClick：点击落到 ListItem 空白回调（切回封面）；
    // 100% 宽 + 居中对齐（86% 宽会在 ListItem 内左对齐，病灶）
    .width('100%')
    .textAlign(TextAlign.Center)
    .padding({ top: 10, bottom: 10 })
  }
}

@Component
export struct LyricsViewV2 {
  @Prop @Watch('onDoc') lyrics: SemanticLyrics | null = null;
  @Prop @Watch('onTick') currentMs: number = 0;
  @Prop playing: boolean = false;
  @Prop bgDark: boolean = false;
  /** 轴线路标行提交回调（滚动停止时 seek 到候选行起点） */
  onSeek: (ms: number) => void = (): void => {};
  /** 列表空白处点击回调（播放页用于切回封面） */
  onBlankTap: () => void = (): void => {};

  @State private nowMs: number = 0;
  @State private activeIdx: number = -1;
  /** 横轴线路标行（用户拖动期间） */
  @State private candidateIdx: number = -1;
  /** 插值基线：currentMs prop 锚点 + 墙钟时刻 */
  private baseMs: number = 0;
  private baseWall: number = 0;
  private clockId: number = -1;
  private listW: number = 0;
  private listH: number = 0;
  private userScrolling: boolean = false;
  private followScrolling: boolean = false;
  private scroller: ListScroller = new ListScroller();
  /** 过滤空行后的可见行（渲染与活动行扫描共用，下标对齐） */
  private visLines: LyricLine[] = [];
  private visPlain: PlainLine[] = [];
  /** 各行实测高度（vp）：短内容居中用 */
  private heights: number[] = [];
  /** 短内容居中补白（vp）：内容高 < 视口时对称追加 */
  @State private centerExtra: number = 0;

  aboutToAppear(): void {
    this.rebase(this.currentMs);
    this.refreshLines();
    this.recomputeActive();
    this.clockId = setInterval((): void => {
      this.tickClock();
    }, 33);
  }

  aboutToDisappear(): void {
    if (this.clockId >= 0) {
      clearInterval(this.clockId);
      this.clockId = -1;
    }
  }

  private rebase(ms: number): void {
    this.baseMs = ms;
    this.baseWall = Date.now();
    this.nowMs = ms;
  }

  private onTick(): void {
    this.rebase(this.currentMs);
    this.recomputeActive();
  }

  private onDoc(): void {
    this.refreshLines();
    this.recomputeActive();
  }

  /** 剔除空文本行（源文件空行会留下死 ListItem，轴线路标行会落在其上） */
  private refreshLines(): void {
    this.heights = [];
    this.centerExtra = 0;
    const sem: SemanticLyrics | null = this.lyrics;
    if (sem === null) {
      this.visLines = [];
      this.visPlain = [];
    } else if (sem.synced) {
      this.visLines = sem.lines.filter((l: LyricLine): boolean => l.text.trim().length > 0);
      this.visPlain = [];
    } else {
      this.visLines = [];
      this.visPlain = sem.plain.filter((p: PlainLine): boolean => p.text.trim().length > 0);
    }
  }

  /** 33ms 时钟：播放中自基线外推，暂停冻结在当前角度 */
  private tickClock(): void {
    if (!this.playing) {
      return;
    }
    const now: number = this.baseMs + (Date.now() - this.baseWall);
    if (now !== this.nowMs) {
      this.nowMs = now;
      this.recomputeActive();
    }
  }

  /** 当前行 = 最后一个 start <= nowMs 的行；force 用于首布局后补一次跟随 */
  private recomputeActive(force: boolean = false): void {
    const lines: LyricLine[] = this.visLines;
    let idx: number = -1;
    if (lines.length > 0) {
      for (let i = 0; i < lines.length; i++) {
        if (lines[i].start <= this.nowMs) {
          idx = i;
        } else {
          break;
        }
      }
    }
    if (idx !== this.activeIdx || force) {
      this.activeIdx = idx;
      if (idx >= 0) {
        this.followScrolling = true;
        this.scroller.scrollToIndex(idx, true, ScrollAlign.CENTER);
      }
    }
  }

  /** 短内容居中：内容高 < 视口时对称补白，行块垂直落区中心 */
  private maybeCenter(): void {
    if (this.heights.length < this.visLines.length) {
      return;
    }
    let sum: number = 0;
    for (let i = 0; i < this.heights.length; i++) {
      sum += this.heights[i];
    }
    const region: number = this.listH - 2 * V2_PAD_TOP;
    const extra: number = region > 0 && sum < region ? (region - sum) / 2 : 0;
    if (extra !== this.centerExtra) {
      this.centerExtra = extra;
    }
  }

  /** 横轴线 y（vp）：对称留白下恒为盒中心，与 ScrollAlign.CENTER 落点一致 */
  private anchorY(): number {
    return this.listH / 2;
  }

  /** 轴线路标行更新：用户拖动期间取横轴命中的行 */
  private updateCandidate(): void {
    if (!this.userScrolling || this.listH <= 0) {
      return;
    }
    try {
      const idx: number = this.scroller.getItemIndex(this.listW / 2, this.anchorY());
      if (idx >= 0 && idx !== this.candidateIdx) {
        this.candidateIdx = idx;
      }
    } catch (e) {
      // 100004 scroller 未绑定，忽略
    }
  }

  /** 滚动停止（拖结束/惯性结束）：提交候选行为播放位置 */
  private commitCandidate(): void {
    if (this.followScrolling) {
      this.followScrolling = false;
      return;
    }
    this.userScrolling = false;
    const idx: number = this.candidateIdx;
    this.candidateIdx = -1;
    if (idx < 0 || idx >= this.visLines.length) {
      return;
    }
    this.onSeek(this.visLines[idx].start);
  }

  /** 高亮/默认色：对齐安卓 FullBottomSheet 的 78%/30% 两档（取移植侧调色板） */
  private hlColor(): string {
    return this.bgDark ? '#F2FFFFFF' : '#E6000000';
  }

  private defColor(): string {
    return this.bgDark ? '#4DFFFFFF' : '#4D000000';
  }

  build() {
    Column() {
      if (this.lyrics === null) {
        Column() {
          Text('暂无歌词')
            .fontSize(15)
            .fontColor($r('app.color.color_text_secondary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.lyrics.synced) {
        List({ scroller: this.scroller }) {
          ForEach(this.visPlain, (line: PlainLine, index: number) => {
            ListItem() {
              Text(line.text)
                .fontSize(V2_SIZE_MAIN)
                .fontColor(this.defColor())
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 8, bottom: 8 })
            }
          }, (line: PlainLine, index: number): string => index + '_' + line.text.length)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .onClick(() => {
          this.onBlankTap();
        })
      } else {
        Stack({ alignContent: Alignment.TopStart }) {
          List({ scroller: this.scroller }) {
            ForEach(this.visLines, (line: LyricLine, index: number) => {
              ListItem() {
                LyricLineV2({
                  line: line,
                  nowMs: this.nowMs,
                  isActive: index === this.activeIdx || index === this.candidateIdx,
                  hlColor: this.hlColor(),
                  defColor: this.defColor()
                })
              }
              .onClick(() => {
                // 行外空白区点击：切回封面
                this.onBlankTap();
              })
              .onAreaChange((_o: Area, n: Area) => {
                this.heights[index] = Number(n.height);
                this.maybeCenter();
              })
            }, (line: LyricLine, index: number): string => index + '_' + line.start)
          }
          .width('100%')
          .height('100%')
          .padding({
            top: V2_PAD_TOP + this.centerExtra,
            bottom: V2_PAD_TOP + this.centerExtra
          })
          .scrollBar(BarState.Off)
          .onAreaChange((_o: Area, n: Area) => {
            this.listW = Number(n.width);
            this.listH = Number(n.height);
            this.maybeCenter();
            this.recomputeActive(true);
          })
          .onScrollStart(() => {
            // 程序跟随滚动带 followScrolling 标记，否则视为用户拖动
            const follow: boolean = this.followScrolling;
            this.followScrolling = false;
            if (!follow) {
              this.userScrolling = true;
            }
          })
          .onScroll((_off: number, _state: ScrollState) => {
            this.updateCandidate();
          })
          .onScrollStop(() => {
            this.commitCandidate();
          })
          .onClick(() => {
            this.onBlankTap();
          })

          // 横轴线：拖动选进度的固定参照（锚点），不参与命中
          Row()
            .width('100%')
            .height(1)
            .backgroundColor(this.bgDark ? 'rgba(255,255,255,0.22)' : 'rgba(0,0,0,0.16)')
            .position({ x: 0, y: this.anchorY() - 0.5 })
            .hitTestBehavior(HitTestMode.None)
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
  }
}