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
import { PlaybackBar } from '../ui/PlaybackBar';
import { PlayerSheet } from '../ui/PlayerSheet';
import { MainTabs } from '../ui/MainTabs';
import { LibraryPage } from '../ui/LibraryPage';
import { MinePage } from '../ui/MinePage';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';
import { PlaybackService } from '../playback/PlaybackService';
import { TrackFormatInfo, determineQualityTier, qualityNameOf } from '../playback/AudioFormatInfo';
import { window } from '@kit.ArkUI';
import { SymbolGlyphModifier, LengthMetrics } from '@kit.ArkUI';
import { HdsTabs, HdsTabsController, HdsTabsFloatingStyle, HdsTabsMiniBar, HdsBarWidthRangeOptions, hdsMaterial } from '@kit.UIDesignKit';
import { Routes } from '../common/Routes';
import { deviceInfo } from '@kit.BasicServicesKit';
import uiMaterial from '@ohos.arkui.uiMaterial';
import { MaterialKit } from '../ui/Material';
import { TopBar } from '../ui/TopBar';
import EntryAbility from '../entryability/EntryAbility';
import { SearchPage } from './SearchPage';
import { PlaylistPage } from './PlaylistPage';
import { CategoryPage } from './CategoryPage';
import { CollectionPage } from './CollectionPage';
import { SettingsPage } from './SettingsPage';
import { AboutPage } from './AboutPage';

/** P3-28 音质徽标文案：分级 · 位深/采样率 */
function formatBadge(info: TrackFormatInfo | null): string {
  if (info === null) {
    return '';
  }
  const parts: string[] = [qualityNameOf(determineQualityTier(info))];
  if (info.bitDepth !== null && info.bitDepth > 0) {
    parts.push(`${info.bitDepth}bit`);
  }
  if (info.sampleRate !== null && info.sampleRate > 0) {
    parts.push(`${(info.sampleRate / 1000).toFixed(1)}kHz`);
  }
  return parts.join(' · ');
}

/** 主页：系统悬浮页签栏 + 沉浸标题栏 + 悬浮播放条 + 播放详情展开层 */
@Entry
@Component
struct Index {
  private pathStack: NavPathStack = new NavPathStack();
  private bottomController: HdsTabsController = new HdsTabsController();
  @State private bottomIndex: number = 0;
  /** 顶部标题栏材质（规范：顶部悬浮取 ULTRA_THIN） */
  private topBarMaterial: uiMaterial.Material | undefined = MaterialKit.topBar();
  /** 我的页分段（0 概览 1 设置）：标题栏分段与页面双向同步 */
  @StorageLink('mineSegment') private mineSegment: number = 0;
  /** P3-31 纯黑背景响应式 */
  @StorageProp('pureDarkOn') private pureDarkOn: boolean = false;
  /** 状态栏 / 底部导航条高度（px）：全屏布局下标题栏与页签栏按此让位 */
  @StorageProp('insetTopPx') private insetTopPx: number = 0;
  @StorageProp('insetBottomPx') private insetBottomPx: number = 0;
  @State private playBarVisible: boolean = false;
  /** P3-19 播放详情展开层；展开时窗口临时沉浸式布局 */
  @State @Watch('onSheetShowChange') private playerSheetShow: boolean = false;
  /** 桌面卡片 open 门栓：热启动由 onNewWant 写键、这里 Watch 消费；冷启动由 aboutToAppear 消费 */
  @StorageProp('cardOpenSheet') @Watch('onCardOpen') private cardOpenSheet: boolean = false;
  @State private sheetTitle: string = '';
  @State private sheetArtist: string = '';
  @State private sheetPlaying: boolean = false;
  @State private sheetCover: string = '';
  @State private sheetPath: string = '';
  @State private sheetFormatText: string = '';
  private playbackCallback: EventBusCallback | null = null;

  /** 窗口常驻全屏布局；播放页自己按避让区留白，这里不再切换 */
  /** 热启动：onNewWant 写 cardOpenSheet 键 → 消费并展开播放页 */
  onCardOpen(): void {
    if (this.cardOpenSheet) {
      AppStorage.setOrCreate('cardOpenSheet', false);
      this.playerSheetShow = true;
    }
  }

  onSheetShowChange(): void {
  }

  aboutToAppear(): void {
    // 冷启动：onNewWant 先于 Index 出现写键，这里消费一次
    if (this.cardOpenSheet) {
      AppStorage.setOrCreate('cardOpenSheet', false);
      this.playerSheetShow = true;
    }
    this.playbackCallback = (payload: Object | undefined): void => {
      const snapshot: PlaybackSnapshot = payload as PlaybackSnapshot;
      this.playBarVisible = snapshot.size > 0;
      this.sheetTitle = snapshot.title;
      this.sheetArtist = snapshot.artist;
      this.sheetPlaying = snapshot.playing;
      this.sheetCover = snapshot.coverPath;
      this.sheetPath = snapshot.path;
      this.sheetFormatText = formatBadge(PlaybackService.instance !== null ?
        PlaybackService.instance?.formatInfo ?? null : null);
    };
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.playbackCallback);
  }

  aboutToDisappear(): void {
    if (this.playbackCallback !== null) {
      EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.playbackCallback);
      this.playbackCallback = null;
    }
  }

  /** 标题栏总高：栏高 + 状态栏避让 */
  private titleBarHeightVp(): number {
    return TopBar.HEIGHT + px2vp(this.insetTopPx);
  }

  /** 当前页签标题 */
  private tabTitle(): string {
    if (this.bottomIndex === 0) {
      return '音乐';
    }
    if (this.bottomIndex === 1) {
      return '曲库';
    }
    return '我的';
  }

  /** 页签图标：常规/选中两态 SymbolGlyph */
  private tabSymbol(normal: Resource, selected: Resource): TabBarSymbol {
    const symbol: TabBarSymbol = {
      normal: new SymbolGlyphModifier(normal).fontColor([$r('app.color.color_text_secondary')]),
      selected: new SymbolGlyphModifier(selected).fontColor([$r('app.color.color_accent')])
    };
    return symbol;
  }

  /** 页签文字颜色：选中为强调色，未选中为次级文字色 */
  private tabLabelStyle(): LabelStyle {
    const style: LabelStyle = {
      selectedColor: $r('app.color.color_accent'),
      unselectedColor: $r('app.color.color_text_secondary')
    };
    return style;
  }

  /** 底部悬浮样式：沉浸材质；页签栏宽度保持默认观感；有播放内容时挂迷你栏（同行右侧） */
  private floatingStyle(): HdsTabsFloatingStyle {
    const style: HdsTabsFloatingStyle = {
      barBottomMargin: px2vp(this.insetBottomPx),
      adaptToHandedness: true,
      systemMaterialEffect: {
        materialType: hdsMaterial.MaterialType.IMMERSIVE,
        materialLevel: hdsMaterial.MaterialLevel.ADAPTIVE
      }
    };
    // 页签栏宽度保持与无迷你栏时一致（默认居中悬浮栏约 247vp）
    const width: HdsBarWidthRangeOptions = { smallWidth: 247 };
    style.barWidth = width;
    if (this.playBarVisible) {
      const mini: HdsTabsMiniBar = {
        miniBarBuilder: (): void => {
          this.miniBarBuilder();
        }
      };
      style.miniBar = mini;
    }
    return style;
  }

  /** 迷你播放栏：紧凑播放胶囊，共享页签栏材质背板 */
  @Builder
  miniBarBuilder() {
    Row() {
      PlaybackBar({
        compact: true,
        onExpand: (): void => {
          this.playerSheetShow = true;
        },
        onSwipeUp: (): void => {
          this.playerSheetShow = true;
        }
      })
      .width(56)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  /** 标题栏选项：STACK 堆叠 + 滚动渐变模糊（56vp 内由透明渐变到全模糊） */
  private titleBarOptions(): NavigationTitleOptions {
    const options: NavigationTitleOptions = { barStyle: BarStyle.STACK };
    if (deviceInfo.sdkApiVersion >= 26) {
      const effect: ScrollEffectOptions = {
        scrollEffectType: ScrollEffectType.GRADUAL_BLUR,
        blurEffectiveStartOffset: LengthMetrics.vp(0),
        blurEffectiveEndOffset: LengthMetrics.vp(TopBar.HEIGHT)
      };
      options.scrollEffectOptions = effect;
      // 沉浸光感：系统沉浸材质承载标题栏（背景/描边/阴影系统渲染，随内容滚动透出）
      options.systemMaterial = this.topBarMaterial;
    }
    return options;
  }

  /** 标题栏图标按钮 */
  @Builder
  titleIcon(icon: Resource, onTap: () => void) {
    Button() {
      SymbolGlyph(icon)
        .fontSize(20)
        .fontColor([$r('app.color.color_text_primary')])
    }
    .width(40)
    .height(40)
    .borderRadius(20)
    .backgroundColor(Color.Transparent)
    .onClick((): void => {
      onTap();
    })
  }

  /** 我的页分段项：写全局键，页面经 StorageLink 跟随 */
  @Builder
  segmentChip(index: number, label: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.mineSegment === index ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.mineSegment === index ? $r('app.color.color_text_primary') :
        $r('app.color.color_text_secondary'))
      .padding({ left: 16, right: 16, top: 6, bottom: 6 })
      .backgroundColor(this.mineSegment === index ? $r('app.color.color_surface') : Color.Transparent)
      .borderRadius(16)
      .animation({ duration: 200, curve: Curve.EaseOut })
      .onClick((): void => {
        AppStorage.setOrCreate('mineSegment', index);
      })
  }

  /**
   * 顶部沉浸标题栏：STACK 样式下内容区延伸到栏下。
   * 栏面材质由 NavigationTitleOptions.systemMaterial 承载（系统渲染，覆盖状态栏）。
   */
  @Builder
  mainTitleBar() {
    Column() {
      Blank().height(px2vp(this.insetTopPx))
      Row() {
        Text(this.tabTitle())
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.color_text_primary'))
            .maxLines(1)
          Blank()
          if (this.bottomIndex === 0) {
            this.titleIcon($r('sys.symbol.magnifyingglass'), (): void => {
              this.pathStack.pushPathByName(Routes.SEARCH, new Object());
            })
          } else if (this.bottomIndex === 1) {
            Row({ space: 4 }) {
              Text('播放列表')
                .fontSize(13)
                .fontColor($r('app.color.color_text_secondary'))
              SymbolGlyph($r('sys.symbol.chevron_forward'))
                .fontSize(12)
                .fontColor([$r('app.color.color_text_secondary')])
            }
            .padding({ left: 12, top: 6, bottom: 6 })
            .onClick((): void => {
              this.pathStack.pushPathByName(Routes.PLAYLISTS, new Object());
            })
          } else {
            Row({ space: 2 }) {
              this.segmentChip(0, '概览')
              this.segmentChip(1, '设置')
            }
            .height(34)
            .padding(2)
            .backgroundColor($r('app.color.color_cover_placeholder'))
            .borderRadius(17)
          }
        }
        .width('100%')
        .height(TopBar.HEIGHT)
        .padding({ left: 16, right: 16, bottom: 4 })
        .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .height(this.titleBarHeightVp())
  }

  /** 路由表：名称 → 目的地页（pushPathByName 的解析依据） */
  @Builder
  routeMap(name: string, param: ESObject): void {
    if (name === Routes.SEARCH) {
      SearchPage()
    } else if (name === Routes.PLAYLISTS) {
      PlaylistPage()
    } else if (name === Routes.CATEGORY) {
      CategoryPage({ category: param as string })
    } else if (name === Routes.COLLECTION) {
      CollectionPage({ mode: param as string })
    } else if (name === Routes.SETTINGS) {
      SettingsPage()
    } else if (name === Routes.ABOUT) {
      AboutPage()
    } else {
      // 路由判别标记：未命中任何分支时露出 name
      Text('ROUTE MISS ' + name)
        .fontSize(20)
        .fontColor(Color.Red)
        .margin({ top: 200 })
    }
  }

  build() {
    Navigation(this.pathStack) {
      Stack() {
        HdsTabs({
          barPosition: BarPosition.End,
          controller: this.bottomController
        }) {
          TabContent() {
            MainTabs({ stack: this.pathStack })
          }
          .tabBar(new BottomTabBarStyle(this.tabSymbol(
            $r('sys.symbol.music_note_list'), $r('sys.symbol.music_note_list_fill')), '音乐')
            .labelStyle(this.tabLabelStyle()))

          TabContent() {
            LibraryPage({ stack: this.pathStack })
          }
          .tabBar(new BottomTabBarStyle(this.tabSymbol(
            $r('sys.symbol.list_bullet'), $r('sys.symbol.list_bullet')), '曲库')
            .labelStyle(this.tabLabelStyle()))

          TabContent() {
            MinePage({ stack: this.pathStack })
          }
          .tabBar(new BottomTabBarStyle(this.tabSymbol(
            $r('sys.symbol.person'), $r('sys.symbol.person_fill')), '我的')
            .labelStyle(this.tabLabelStyle()))
        }
        // 悬浮页签栏：内容从栏下滚过，背板为沉浸材质；迷你栏承载播放胶囊
        .barOverlap(true)
        .barFloatingStyle(this.floatingStyle())
        .vertical(false)
        .scrollable(false)
        .onChange((index: number): void => {
          this.bottomIndex = index;
        })
        .width('100%')
        .height('100%')

        if (this.playerSheetShow) {
          PlayerSheet({
            title: this.sheetTitle,
            formatText: this.sheetFormatText,
            artist: this.sheetArtist,
            playing: this.sheetPlaying,
            cover: this.sheetCover,
            path: this.sheetPath,
            onClose: (): void => {
              this.playerSheetShow = false;
            }
          })
          .position({ x: 0, y: 0 })
          .zIndex(40)
          .transition(TransitionEffect.OPACITY
            .animation({ duration: 250, curve: Curve.EaseOut }))
        }
      }
      .width('100%')
      .height('100%')
    }
    .mode(NavigationMode.Stack)
    // 全屏沉浸：标题栏延伸进状态栏区域，材质覆盖到顶部
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    // STACK 标题栏：内容区延伸到标题栏下方，材质随滚动透出内容
    .title({ builder: (): void => {
      this.mainTitleBar();
    }, height: this.titleBarHeightVp() }, this.titleBarOptions())
    // 播放详情展开时收起标题栏：系统标题栏层级高于内容浮层，否则会盖在播放页上
    .hideTitleBar(this.playerSheetShow)
    .navBarWidth('100%')
    // 路由表：直接方法引用（lambda 包裹形式不生效，姊妹项目同范式）
    .navDestination(this.routeMap)
  }
}
