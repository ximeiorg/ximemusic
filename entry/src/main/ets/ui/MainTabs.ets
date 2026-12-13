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

import uiMaterial from '@ohos.arkui.uiMaterial';
import { MaterialKit } from './Material';
import { common } from '@kit.AbilityKit';
import { Logger } from '../common/Logger';
import { EventBus, Events } from '../common/EventBus';
import { StateKeys } from '../common/StateKeys';
import { Routes } from '../common/Routes';
import { BusinessError } from '@kit.BasicServicesKit';
import { DirectoryPicker } from '../data/DirectoryPicker';
import { AuthorizedDirs } from '../data/AuthorizedDirs';
import { ScanController, ScanResult } from '../data/ScanController';
import { ScanProgress, ScanProgressListener, ScanStep } from '../data/ScanProgress';
import { WalkHandle } from '../data/DirWalker';
import { ArtistBrief, AlbumBrief, LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { PlaybackService } from '../playback/PlaybackService';
import { publicPathOf } from '../data/UriPath';
import { CoverThumb } from './CoverThumb';
import { ArtistAvatar } from './ArtistAvatar';
import { TopBar } from './TopBar';
import { fileIo as fs } from '@kit.CoreFileKit';

const LOG: Logger = new Logger('MainTabs');

/** 宫格卡片的按压反馈：按下去轻微变淡，松开复原（与列表项一致的触感） */
@Styles
function tilePressFeedback() {
  .opacity(0.65)
}

/** 宫格切分结果 */
class SplitResult<T> {
  rows: T[][] = [];
}

/** 按列数把条目切成行；超过显示上限时末尾补一个"更多" */
function splitRows<T>(items: T[]): SplitResult<T> {
  const result: SplitResult<T> = new SplitResult<T>();
  const count: number = items.length;
  if (count === 0) {
    return result;
  }
  const cols: number = columnsFor(count);
  // 超过 9 个只铺 8 个，留最后一格放"更多"
  const shown: T[] = items.slice(0, count > 9 ? 8 : count);
  const rows: T[][] = [];
  for (let i: number = 0; i < shown.length; i += cols) {
    rows.push(shown.slice(i, i + cols));
  }
  result.rows = rows;
  return result;
}

/** 末行剩余格数：用空白占位保持列宽一致 */
function holeCount(rowLength: number, count: number): number {
  return Math.max(0, columnsFor(count) - rowLength);
}

/** 首页宫格一行的列数：≤4 张一行铺满，其余三列 */
function columnsFor(count: number): number {
  if (count <= 0) {
    return 1;
  }
  return count <= 4 ? 4 : 3;
}

/**
 * 标签页容器（P3-02/03）：
 * Tabs + 顶部标题栏 + 溢出菜单；目录管理与标签拖拽排序收进底部面板。
 */
@Component
export struct MainTabs {
  stack: NavPathStack | null = null;
  /** 首页卡片的光感材质 */
  private tileMaterial: uiMaterial.Material | undefined = MaterialKit.regular($r('app.color.color_material_tint'));
  /** 首页宫格：各分类的条目数 */
  /** 首页专辑 / 艺术家数据 */
  @State private albums: AlbumBrief[] = [];
  @State private artists: ArtistBrief[] = [];
  /** 按行切分后的数据（保证不留空格：末行不足处用"更多"补齐） */
  @State private albumRows: AlbumBrief[][] = [];
  @State private artistRows: ArtistBrief[][] = [];
  /** 数据重试次数（数据库可能尚未打开） */
  private statRetry: number = 0;
  @State private dirs: string[] = [];
  /** P3-18 空状态引导：无授权目录时全屏引导 */
  @State private showGuide: boolean = false;
  /** P3-31 纯黑背景响应式 */
  @StorageProp('pureDarkOn') private pureDarkOn: boolean = false;
  @State private showDirSheet: boolean = false;
  /** 状态栏高度（px）：全屏布局下页面自己让位 */
  @StorageProp('insetTopPx') private insetTopPx: number = 0;
  private mainScroller: Scroller = new Scroller();
  /** 扫描进度（扫描期间顶部浮出进度卡） */
  @State private scanning: boolean = false;
  @State private scanStep: number = ScanStep.NOT_STARTED;
  @State private scanPercent: number = 0;
  @State private scanFile: string = '';
  private walkHandle: WalkHandle = new WalkHandle();
  private scanListener: ScanProgressListener = (progress: ScanProgress): void => {
    this.scanStep = progress.step;
    this.scanPercent = progress.percentage !== null ? progress.percentage : 0;
    this.scanFile = progress.path !== null ? progress.path : '';
  };
  @State private dirInfo: string = '';

  private libraryListener: (payload?: Object) => void = (): void => {
    this.refreshDirs();
    this.loadHome();
  };

  /** 主页标题栏菜单事件：动作仍在音乐页执行（标题栏由 Index 承载） */
  private dirSheetListener: (payload?: Object) => void = (): void => {
    this.showDirSheet = true;
  };
  private shuffleListener: (payload?: Object) => void = (): void => {
    this.shufflePlayAll();
  };
  private scanQuickListener: (payload?: Object) => void = (): void => {
    this.runScan(false);
  };
  private scanDeepListener: (payload?: Object) => void = (): void => {
    this.runScan(true);
  };
  private cleanListener: (payload?: Object) => void = (): void => {
    this.cleanSandboxMusic();
  };

  aboutToAppear(): void {
    this.refreshDirs();
    this.loadHome();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.on(Events.OPEN_ALBUM, this.openAlbumListener);
    EventBus.on(Events.OPEN_ARTIST, this.openArtistListener);
    EventBus.on(Events.FILE_DELETED, this.fileDeletedListener);
    EventBus.on(Events.MAIN_OPEN_DIR_SHEET, this.dirSheetListener);
    EventBus.on(Events.MAIN_SHUFFLE_PLAY, this.shuffleListener);
    EventBus.on(Events.MAIN_SCAN_QUICK, this.scanQuickListener);
    EventBus.on(Events.MAIN_SCAN_DEEP, this.scanDeepListener);
    EventBus.on(Events.MAIN_CLEAN_SANDBOX, this.cleanListener);
    ScanProgress.getShared().addListener(this.scanListener);
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.off(Events.OPEN_ALBUM, this.openAlbumListener);
    EventBus.off(Events.OPEN_ARTIST, this.openArtistListener);
    EventBus.off(Events.FILE_DELETED, this.fileDeletedListener);
    EventBus.off(Events.MAIN_OPEN_DIR_SHEET, this.dirSheetListener);
    EventBus.off(Events.MAIN_SHUFFLE_PLAY, this.shuffleListener);
    EventBus.off(Events.MAIN_SCAN_QUICK, this.scanQuickListener);
    EventBus.off(Events.MAIN_SCAN_DEEP, this.scanDeepListener);
    EventBus.off(Events.MAIN_CLEAN_SANDBOX, this.cleanListener);
    ScanProgress.getShared().removeListener(this.scanListener);
  }

  private refreshDirs(): void {
    this.dirs = AuthorizedDirs.list();
  }

  private hostContext(): common.UIAbilityContext | undefined {
    return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  /** 加载首页专辑/艺术家（数据库未就绪时短暂重试） */
  private async loadHome(): Promise<void> {
    const probe: number = await LibraryStore.count('songs');
    // 首页没有任何歌曲：显示首次使用引导（无论是否选过目录）
    this.showGuide = probe === 0;
    if (probe < 0 && this.statRetry < 5) {
      this.statRetry++;
      setTimeout((): void => {
        this.loadHome();
      }, 400);
      return;
    }
    this.statRetry = 0;
    const albums: AlbumBrief[] = await LibraryStore.homeAlbums(60);
    const artists: ArtistBrief[] = await LibraryStore.homeArtists(60);
    this.albums = albums;
    this.artists = artists;
    const albumSplit: SplitResult<AlbumBrief> = splitRows(albums);
    this.albumRows = albumSplit.rows;
    const artistSplit: SplitResult<ArtistBrief> = splitRows(artists);
    this.artistRows = artistSplit.rows;
  }

  private openCollection(mode: string): void {
    if (this.stack !== null) {
      this.stack.pushPathByName(Routes.COLLECTION, mode);
    }
  }

  /** 进入分类页；keepPending 为 true 时保留「直接打开某个条目」的待办（宫格卡片用） */
  private openCategory(name: string, keepPending: boolean = false): void {
    if (!keepPending) {
      AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ALBUM, '');
      AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ARTIST, '');
    }
    if (this.stack !== null) {
      this.stack.pushPathByName(Routes.CATEGORY, name);
    }
  }

  /** 随机播放全部歌曲（菜单项） */
  private async shufflePlayAll(): Promise<void> {
    const songs: Song[] = await LibraryStore.querySongs(0, 10000);
    if (songs.length === 0) {
      this.toast('媒体库为空，请先选择目录并扫描');
      return;
    }
    for (let i: number = songs.length - 1; i > 0; i--) {
      const j: number = Math.floor(Math.random() * (i + 1));
      const tmp: Song = songs[i];
      songs[i] = songs[j];
      songs[j] = tmp;
    }
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      await service.playQueue(songs, 0);
    }
  }

  /** 临时：删除沙箱内的 music.zip 与 musicImport 副本（用户存储就位后使用） */
  private cleanSandboxMusic(): void {
    const ctx: common.UIAbilityContext | undefined = this.hostContext();
    if (ctx === undefined) {
      return;
    }
    const zipPath: string = `${ctx.filesDir}/music.zip`;
    const dirPath: string = `${ctx.filesDir}/musicImport`;
    try {
      fs.unlinkSync(zipPath);
    } catch (err) {
      // 不存在则忽略
    }
    try {
      fs.rmdirSync(dirPath);
    } catch (err) {
      // 不存在则忽略
    }
    this.toast('沙箱副本已清理');
  }

  private openAlbumListener: (payload?: Object) => void = (payload?: Object): void => {
    AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ALBUM, payload as string);
    this.openCategory('专辑');
  };

  private openArtistListener: (payload?: Object) => void = (payload?: Object): void => {
    console.info('main tabs artist pending=' + String(payload));
    AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ARTIST, payload as string);
    this.openCategory('艺术家');
  };

  private fileDeletedListener: (payload?: Object) => void = (payload?: Object): void => {
    const path: string = payload as string;
    if (path.length === 0) {
      return;
    }
    try {
      fs.unlinkSync(path);
    } catch (err) {
      // 文件不存在忽略
    }
    this.runScan(false);
  };

  private runScan(deep: boolean): void {
    const ctx: common.UIAbilityContext | undefined = this.hostContext();
    if (ctx === undefined) {
      return;
    }
    if (this.scanning) {
      return;
    }
    this.walkHandle = new WalkHandle();
    this.scanning = true;
    this.scanStep = ScanStep.DIR_SCAN;
    this.scanPercent = 0;
    this.scanFile = '';
    ScanController.scan(ctx, deep, this.walkHandle).then((result: ScanResult): void => {
      this.scanning = false;
      this.toast(result.cancelled ? '扫描已取消' : `扫描完成：${result.saved} 首`);
      const svc: PlaybackService | null = PlaybackService.instance;
      if (svc !== null) {
        svc.refreshCurrentMeta();
      }
      this.loadHome();
    }).catch((err: BusinessError): void => {
      this.scanning = false;
      this.toast('扫描失败');
      LOG.error('scan fail: ' + JSON.stringify(err));
    });
  }

  /** 当前文件只显示文件名，避免整条路径撑满 */
  private scanFileName(): string {
    const index: number = this.scanFile.lastIndexOf('/');
    return index >= 0 ? this.scanFile.substring(index + 1) : this.scanFile;
  }

  /** 扫描阶段文案 */
  private scanTitle(): string {
    if (this.scanStep === ScanStep.DIR_SCAN) {
      return '正在查找音乐文件…';
    }
    if (this.scanStep === ScanStep.TAG_PARSE) {
      return '正在读取歌曲信息…';
    }
    if (this.scanStep === ScanStep.DATABASE) {
      return '正在写入媒体库…';
    }
    return '正在扫描音乐…';
  }

  /** 扫描进度卡：浮在顶部栏下方，扫描期间显示 */
  @Builder
  scanBanner() {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color($r('app.color.color_accent'))
        Text(this.scanTitle())
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
          .layoutWeight(1)
        Text('取消')
          .fontSize(13)
          .fontColor($r('app.color.color_accent'))
          .padding({ left: 8, top: 4, bottom: 4 })
          .onClick((): void => {
            this.walkHandle.cancelled = true;
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Progress({ value: this.scanPercent, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(4)
        .color($r('app.color.color_accent'))
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .visibility(this.scanStep === ScanStep.DIR_SCAN ? Visibility.Hidden : Visibility.Visible)

      if (this.scanFile.length > 0) {
        Text(this.scanFileName())
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.color_surface_elevated'))
    .borderRadius(16)
    .shadow({ radius: 20, color: '#22000000', offsetY: 6 })
  }

  private pickDirs(): void {
    const ctx: common.UIAbilityContext | undefined = this.hostContext();
    if (ctx === undefined) {
      return;
    }
    DirectoryPicker.pick(ctx).then((uris: string[]): void => {
      if (uris.length === 0) {
        this.dirInfo = '已取消';
        return;
      }
      AuthorizedDirs.persistAndSave(uris).then((ok: boolean): void => {
        this.dirInfo = ok ? '已添加目录' : '授权目录上限 500 个';
        this.refreshDirs();
        if (ok) {
          // 选完目录立刻扫描，用户不用再去菜单里手动刷新
          this.runScan(false);
        }
      });
    });
  }

  /** P3-18 首次启动引导覆盖层：曲库为空时引导选择音乐目录 */
  @Builder
  guideOverlay() {
    Column({ space: 16 }) {
      Text('♪')
        .fontSize(64)
        .fontColor($r('app.color.color_accent'))
      Text('还没有音乐库')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
      Text(this.dirs.length === 0
        ? '选择存放音乐的文件夹，应用会自动扫描其中的歌曲、专辑与艺术家'
        : `已授权 ${this.dirs.length} 个目录，但没有扫描到歌曲。可以重新扫描，或换一个目录`)
        .fontSize(14)
        .fontColor($r('app.color.color_text_secondary'))
        .textAlign(TextAlign.Center)
        .padding({ left: 32, right: 32 })
      Button('选择音乐目录')
        .backgroundColor($r('app.color.color_accent'))
        .height(40)
        .padding({ left: 24, right: 24 })
        .onClick(() => {
          this.pickDirs();
        })
      if (this.dirs.length > 0) {
        Button('重新扫描')
          .height(40)
          .padding({ left: 24, right: 24 })
          .backgroundColor($r('app.color.color_cover_placeholder'))
          .fontColor($r('app.color.color_text_primary'))
          .onClick(() => {
            this.runScan(false);
          })
      }
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor(this.pureDarkOn ? '#000000' : $r('app.color.color_page_background'))
    .layoutWeight(1)
  }

  /** 三个快捷入口（最常播放 / 最近新增 / 聆听记录） */
  @Builder
  quickEntry(label: string, icon: Resource, mode: string) {
    Column({ space: 8 }) {
      Row() {
        SymbolGlyph(icon)
          .fontSize(20)
          .fontColor([$r('app.color.color_accent')])
      }
      .width(40)
      .height(40)
      .borderRadius(20)
      .backgroundColor($r('app.color.color_cover_placeholder'))
      .justifyContent(FlexAlign.Center)

      Text(label)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.color_text_primary'))
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(96)
    .justifyContent(FlexAlign.Center)
    .backgroundColor($r('app.color.color_surface'))
    .borderRadius(16)
    .systemMaterial(this.tileMaterial)
    .onClick((): void => {
      this.openCollection(mode);
    })
  }

  /** 区块标题 + 全部入口 */
  @Builder
  sectionTitle(title: string, category: string) {
    Row() {
      Text(title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
      Blank()
      Row() {
        Text('全部 ›')
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .height(32)
      .padding({ left: 10, right: 2 })
      .alignItems(VerticalAlign.Center)
      .onClick((): void => {
        this.openCategory(category);
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16 })
  }

  @Builder
  albumTile(item: AlbumBrief) {
    Column({ space: 6 }) {
      CoverThumb({ path: item.coverPath, side: 96, radius: 12 })
      Text(item.title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .fontColor($r('app.color.color_text_primary'))
      Text(item.albumArtist.length > 0 ? item.albumArtist : '未知艺术家')
        .fontSize(11)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .fontColor($r('app.color.color_text_secondary'))
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .stateStyles({ pressed: tilePressFeedback })
    .onClick((): void => {
      AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ALBUM, item.title);
      this.openCategory('专辑', true);
    })
  }

  @Builder
  artistTile(item: ArtistBrief) {
    Column({ space: 6 }) {
      ArtistAvatar({ name: item.name, side: 108 })

      Text(item.name)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.color_text_primary'))
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .stateStyles({ pressed: tilePressFeedback })
    .onClick((): void => {
      AppStorage.setOrCreate(StateKeys.PENDING_OPEN_ARTIST, item.name);
      this.openCategory('艺术家', true);
    })
  }

  /** 末行的「查看全部」入口卡片：点进对应分类页 */
  @Builder
  moreTile(category: string, round: boolean) {
    Column({ space: 6 }) {
      Column() {
        SymbolGlyph($r('sys.symbol.chevron_forward'))
          .fontSize(24)
          .fontColor([$r('app.color.color_accent')])
      }
      .width('100%')
      .aspectRatio(1)
      .borderRadius(round ? 999 : 8)
      .backgroundColor($r('app.color.color_cover_placeholder'))
      .justifyContent(FlexAlign.Center)

      Text('查看全部')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.color_accent'))
        .maxLines(1)
        .width('100%')
        .textAlign(round ? TextAlign.Center : TextAlign.Start)
    }
    .layoutWeight(1)
    .alignItems(round ? HorizontalAlign.Center : HorizontalAlign.Start)
    .stateStyles({ pressed: tilePressFeedback })
    .onClick((): void => {
      this.openCategory(category);
    })
  }

  /** 补齐末行空位，保证卡片宽度与整行一致 */
  @Builder
  rowFillers(count: number) {
    if (count >= 1) {
      Blank().layoutWeight(1)
    }
    if (count >= 2) {
      Blank().layoutWeight(1)
    }
    if (count >= 3) {
      Blank().layoutWeight(1)
    }
  }

  @Builder
  dirSheet() {
    Column({ space: 12 }) {
      Text(`已授权目录（${this.dirs.length}/${AuthorizedDirs.MAX_DIRS}）`)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
      Text(this.dirInfo)
        .fontSize(12)
        .fontColor($r('app.color.color_text_secondary'))
      ForEach(this.dirs, (uri: string) => {
        Row({ space: 8 }) {
          Text(uri.length > 24 ? `…${uri.substring(uri.length - 24)}` : uri)
            .fontSize(12)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
          Button('移除')
            .onClick(() => {
              AuthorizedDirs.remove(uri);
              this.refreshDirs();
            })
        }
        .width('90%')
      }, (uri: string) => uri)
      Button('添加目录')
        .onClick(() => {
          this.pickDirs();
        })
    }
    .width('100%')
    .height('100%')
    .padding({ top: 16 })
    .alignItems(HorizontalAlign.Center)
  }

  /** P3-18 目录管理覆盖层（替代 bindSheet） */
  @Builder
  dirOverlay() {
    Column() {
      Column() {
        this.dirSheet()
      }
      .width('100%')
      .backgroundColor($r('app.color.color_surface'))
      .systemMaterial(this.tileMaterial)
      .borderRadius({ topLeft: 16, topRight: 16 })
      .padding({ bottom: 24 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.End)
    .alignItems(HorizontalAlign.Center)
    .position({ x: 0, y: 0 })
    .zIndex(20)
    .onClick(() => {
      this.showDirSheet = false;
    })
  }

  /** P3-18 标签顺序覆盖层（替代 bindSheet） */
  build() {
    // 顶部栏浮在内容之上，内容从它下方滚过
    Stack({ alignContent: Alignment.Top }) {
      Column() {
        // P3-18 目录管理：自绘覆盖层（bindSheet 在此容器不渲染）
        if (this.showDirSheet) {
          this.dirOverlay()
        }

      if (this.showGuide) {
        Column() {
          this.guideOverlay()
        }
        .width('100%')
        .layoutWeight(1)
      }

      Scroll(this.mainScroller) {
        Column({ space: 16 }) {
          // 一块：三个快捷入口
          Row({ space: 12 }) {
            this.quickEntry('最常播放', $r('sys.symbol.play_fill'), 'most')
            this.quickEntry('最近新增', $r('sys.symbol.plus'), 'recent')
            this.quickEntry('聆听记录', $r('sys.symbol.list_bullet'), 'history')
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          // 二块：专辑
          this.sectionTitle('专辑', '专辑')
          Column({ space: 12 }) {
            ForEach(this.albumRows, (row: AlbumBrief[], rowIndex: number) => {
              Row({ space: 12 }) {
                ForEach(row, (item: AlbumBrief) => {
                  this.albumTile(item)
                }, (item: AlbumBrief, index: number) => `${rowIndex}-${index}-${item.title}`)
                if (rowIndex === this.albumRows.length - 1 && this.albums.length > 9) {
                  this.moreTile('专辑', false)
                } else {
                  this.rowFillers(holeCount(row.length, this.albums.length))
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            }, (row: AlbumBrief[], rowIndex: number) => 'album-' + rowIndex)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          // 三块：艺术家
          this.sectionTitle('艺术家', '艺术家')
          Column({ space: 12 }) {
            ForEach(this.artistRows, (row: ArtistBrief[], rowIndex: number) => {
              Row({ space: 12 }) {
                ForEach(row, (item: ArtistBrief) => {
                  this.artistTile(item)
                }, (item: ArtistBrief, index: number) => `${rowIndex}-${index}-${item.name}`)
                if (rowIndex === this.artistRows.length - 1 && this.artists.length > 9) {
                  this.moreTile('艺术家', true)
                } else {
                  this.rowFillers(holeCount(row.length, this.artists.length))
                }
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)
            }, (row: ArtistBrief[], rowIndex: number) => 'artist-' + rowIndex)
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
        }
        .width('100%')
        .padding({ top: TopBar.HEIGHT + 10, bottom: 170 })
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .align(Alignment.Top)
      .visibility(this.showGuide ? Visibility.None : Visibility.Visible)
      }
      .width('100%')
      .height('100%')

      if (this.scanning) {
        Column() {
          this.scanBanner()
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: TopBar.HEIGHT + 8 })
      }
    }
    .width('100%')
    .height('100%')
    .padding({ top: px2vp(this.insetTopPx) })
  }
}
