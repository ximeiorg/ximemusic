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

import { LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { TopBar } from './TopBar';
import { SongDataSource } from './SongDataSource';
import { LayoutType, resolveLayoutType, layoutKeyOf, sortKeyOf, sortTypeNameOf, sortTypeLabelOf, sortTypeFromName, layoutNameOf } from '../data/ListPrefs';
import { PreferencesManager } from '../data/PreferencesManager';
import { PlaybackService } from '../playback/PlaybackService';
import { Sorter, SortType, SortSource } from '../model/Sorter';
import { Logger } from '../common/Logger';
import { fileIo } from '@kit.CoreFileKit';
import { EventBus, Events } from '../common/EventBus';
import { initialOf } from '../model/PinyinInitial';
import { NowPlayingBars } from './NowPlayingBars';
import { CoverArt } from './CoverArt';
import { SongRow, tapSongRow } from './SongRow';
import { PlaylistStore, PlaylistSummary } from '../data/PlaylistStore';
import { sidecarPaths } from '../data/Sidecars';
import { StateKeys } from '../common/StateKeys';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';

const LOG: Logger = new Logger('SongTab');

/** 更多菜单动作项 */
class MenuAction {
  label: string = '';
  action: () => void = (): void => {};

  constructor(label: string, action: () => void) {
    this.label = label;
    this.action = action;
  }
}

/** 歌曲排序字段来源（对应移植计划 P3-05 的排序来源） */
export class SongSortSource implements SortSource<Song> {
  getTitle(item: Song): string | null {
    return item.title;
  }

  getArtist(item: Song): string | null {
    return item.artist;
  }

  getAlbumTitle(item: Song): string | null {
    return item.album;
  }

  getAlbumArtist(item: Song): string | null {
    return item.albumArtist;
  }

  getAlbumYear(item: Song): number | null {
    return item.year;
  }

  getSize(item: Song): number {
    return item.size;
  }


  getAlbumSize(item: Song): number {
    return item.size;
  }

  getAddDate(item: Song): number {
    return item.dateAdded ?? 0;
  }

  getReleaseDate(item: Song): number {
    return item.year ?? 0;
  }

  getModifiedDate(item: Song): number {
    return item.dateModified ?? 0;
  }

  getFilePath(item: Song): string {
    return item.path;
  }

  getDiscAndTrack(item: Song): number {
    return (item.discNumber ?? 0) * 1000 + (item.trackNumber ?? 0);
  }

  getNaturalOrder(item: Song): number {
    return item.naturalOrder;
  }

}

/** 时长 mm:ss */
function durationText(ms: number | null): string {
  if (ms === null) {
    return '0:00';
  }
  const totalSec: number = Math.floor(ms / 1000);
  const min: number = Math.floor(totalSec / 60);
  const sec: number = totalSec % 60;
  return `${min}:${sec < 10 ? '0' : ''}${sec}`;
}

/** 索引栏槽位：A-Z 后接 #（通讯录惯例） */
const INDEX_LABELS: string[] = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L',
  'M', 'N', 'O', 'P', 'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', '#'
];

/** 歌曲页支持的 13 种排序（对应安卓 sort_menu 可见项） */
export const SONG_SORT_TYPES: SortType[] = [
  SortType.NaturalOrder,
  SortType.ByTitleAscending,
  SortType.ByArtistAscending,
  SortType.ByArtistYearAscending,
  SortType.ByAlbumTitleAscending,
  SortType.ByAlbumArtistAscending,
  SortType.ByAlbumArtistYearAscending,
  SortType.ByAlbumYearDescending,
  SortType.BySizeDescending,
  SortType.ByAddDateDescending,
  SortType.ByReleaseDateDescending,
  SortType.ByModifiedDateDescending,
  SortType.ByFilePathAscending
];

/**
 * 歌曲列表页（P3-04/05）：
 * LazyForEach 四布局 + 列表头（计数/播放全部/随机/排序与布局菜单/跳上下一首）。
 */
@Component
export struct SongTabPage {
  @State private layoutType: LayoutType = LayoutType.List;
  @State private sortType: SortType = SortType.NaturalOrder;
  @State private count: number = 0;
  private source: SongDataSource = new SongDataSource();
  private sortSource: SongSortSource = new SongSortSource();
  private songs: Song[] = [];
  /** 滚动控制器：曲库页需要把它交给系统标题栏做滚动联动 */
  scroller: Scroller = new Scroller();
  /** 顶部栏高度：页面头部浮在列表之上时，列表首个内容从这里开始 */
  @Prop topInset: number = TopBar.HEIGHT;
  /** 列表滚动偏移回调，供页面驱动顶部栏渐变 */
  onScrollY: (offset: number) => void = (offset: number): void => {};
  /** 索引栏轨道高度（vp，手指→槽位映射用） */
  @State private trackHeight: number = 0;
  /** 索引栏当前按下槽位（-1 无） */
  @State private indexActive: number = -1;
  /** 索引栏中央气泡字母 */
  @State private indexBubble: string = '';
  /** 字母 → 当前排序下首个下标（@State Map：重建后驱动置灰刷新） */
  @State private indexFirst: Map<string, number> = new Map();
  @State private detailSong: Song | null = null;
  @State private renameSong: Song | null = null;
  /** P3-35 加入播放列表对话框 */
  @State private addPlSong: Song | null = null;
  @State private addPlList: PlaylistSummary[] = [];
  @State private addPlCreating: boolean = false;
  @State private addPlName: string = '';
  @State private renameText: string = '';
  @State private menuSong: Song | null = null;
  @State private menuSheetShow: boolean = false;
  /** P3-17 正在播放：当前曲目路径与播放态 */
  @State private currentPath: string = '';
  @State private isPlaying: boolean = false;

  private libraryListener: (payload?: Object) => void = (): void => {
    this.reload();
  };

  private playbackListener: (payload?: Object) => void = (payload?: Object): void => {
    const snap: PlaybackSnapshot = payload as PlaybackSnapshot;
    this.currentPath = snap.path;
    this.isPlaying = snap.playing;
  };

  /** P3-22 封面点击 → 打开歌曲详情（事件 + AppStorage 待办双通道） */
  @StorageProp(StateKeys.PENDING_SONG_DETAIL) @Watch('onPendingDetail') pendingDetail: string = '';
  private pendingDetailPath: string = '';

  private onPendingDetail(): void {
    const p: string = this.pendingDetail;
    if (p.length > 0) {
      AppStorage.setOrCreate(StateKeys.PENDING_SONG_DETAIL, '');
      this.openDetailForPath(p);
    }
  }

  private openDetailForPath(path: string): void {
    const hit: Song | undefined = this.songs.find((s: Song): boolean => s.path === path);
    if (hit !== undefined) {
      this.detailSong = hit;
    } else {
      this.pendingDetailPath = path;
    }
  }

  private songDetailListener: (payload?: Object) => void = (payload?: Object): void => {
    this.openDetailForPath(payload as string);
  };

  aboutToAppear(): void {
    // 用户约定：歌曲列表固定列表布局（不提供三列宫格）
    this.layoutType = LayoutType.List;
    const storedSort: string =
      PreferencesManager.getRaw(sortKeyOf('songs'), '') as string;
    const resolved: SortType | null = sortTypeFromName(storedSort);
    this.sortType = resolved !== null ? resolved : SortType.NaturalOrder;
    this.reload();
    EventBus.on(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
    EventBus.on(Events.OPEN_SONG_DETAIL, this.songDetailListener);
    if (this.pendingDetail.length > 0) {
      this.onPendingDetail();
    }
  }

  aboutToDisappear(): void {
    EventBus.off(Events.LIBRARY_CHANGED, this.libraryListener);
    EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.playbackListener);
    EventBus.off(Events.OPEN_SONG_DETAIL, this.songDetailListener);
  }

  /** P3-17 是否当前曲目 */
  private isCurrent(song: Song): boolean {
    return this.currentPath.length > 0 && song.path === this.currentPath;
  }

  /** 重新加载当前排序下的曲目 */
  private reload(): void {
    LibraryStore.querySongs(0, 100000).then((songs: Song[]): void => {
      this.songs = Sorter.sort(songs, this.sortType, this.sortSource);
      this.count = this.songs.length;
      this.source.setData(this.songs);
      this.rebuildIndex();
      if (this.pendingDetailPath.length > 0) {
        const p: string = this.pendingDetailPath;
        this.pendingDetailPath = '';
        this.openDetailForPath(p);
      }
    });
  }

  private isGrid(): boolean {
    return this.layoutType === LayoutType.Grid || this.layoutType === LayoutType.CompactGrid;
  }

  private isCompact(): boolean {
    return this.layoutType === LayoutType.CompactList ||
      this.layoutType === LayoutType.CompactGrid;
  }

  private playingIndex(): number {
    const service: PlaybackService | null = PlaybackService.instance;
    const current: Song | null = service !== null ? service.coordinatorRef.current : null;
    if (current === null) {
      return -1;
    }
    return this.songs.findIndex((song: Song): boolean => song.path === current.path);
  }

  private toast(message: string): void {
    this.getUIContext().getPromptAction().showToast({ message: message });
  }

  private playAt(index: number): void {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && this.songs.length > 0) {
      service.playQueue(this.songs, index);
    }
  }

  private shufflePlay(): void {
    const shuffled: Song[] = this.songs.slice();
    for (let i: number = shuffled.length - 1; i > 0; i--) {
      const j: number = Math.floor(Math.random() * (i + 1));
      const tmp: Song = shuffled[i];
      shuffled[i] = shuffled[j];
      shuffled[j] = tmp;
    }
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null && shuffled.length > 0) {
      service.playQueue(shuffled, 0);
    }
  }

  private applySort(type: SortType): void {
    this.sortType = type;
    this.songs = Sorter.sort(this.songs, type, this.sortSource);
    this.source.setData(this.songs);
    this.rebuildIndex();
    PreferencesManager.setRaw(sortKeyOf('songs'), sortTypeNameOf(type));
    PreferencesManager.flush();
  }

  private applyLayout(type: LayoutType): void {
    this.layoutType = type;
    PreferencesManager.setRaw(layoutKeyOf('songs'), layoutNameOf(this.layoutType));
    PreferencesManager.flush();
  }

  private scrollToIndex(index: number): void {
    if (index >= 0 && index < this.songs.length) {
      this.scroller.scrollToIndex(index, true);
    }
  }

  private jumpUp(): void {
    const at: number = this.playingIndex();
    if (at > 0) {
      this.scrollToIndex(at - 1);
    }
  }

  private jumpDown(): void {
    const at: number = this.playingIndex();
    if (at >= 0 && at < this.songs.length - 1) {
      this.scrollToIndex(at + 1);
    }
  }

  private sortMenu(): MenuElement[] {
    const items: MenuElement[] = [];
    for (const type of SONG_SORT_TYPES) {
      const label: string = (type === this.sortType ? '✓ ' : '') + sortTypeLabelOf(type);
      items.push({
        value: label,
        action: (): void => {
          this.applySort(type);
        }
      });
    }
    items.push({ value: '布局', enabled: false, action: (): void => {} });
    const layouts: LayoutType[] = [LayoutType.List, LayoutType.CompactList];
    for (const layout of layouts) {
      const label: string = (layout === this.layoutType ? '✓ ' : '') +
        (layout === LayoutType.List ? '列表' : '紧凑列表');
      items.push({
        value: label,
        action: (): void => {
          this.applyLayout(layout);
        }
      });
    }
    return items;
  }

  @Builder
  header() {
    Row({ space: 4 }) {
      Text(`${this.count} 首`)
        .fontSize(14)
        .maxLines(1)
        .fontColor($r('app.color.color_text_secondary'))
        .layoutWeight(1)
        .onClick(() => {
          this.scrollToIndex(this.playingIndex());
        })
      Button('播放全部')
        .fontSize(12)
        .height(30)
        .padding({ left: 10, right: 10 })
        .backgroundColor($r('app.color.color_accent'))
        .fontColor(Color.White)
        .onClick(() => {
          this.playAt(0);
        })
      Button('随机')
        .fontSize(12)
        .height(30)
        .padding({ left: 10, right: 10 })
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .fontColor($r('app.color.color_text_primary'))
        .onClick(() => {
          this.shufflePlay();
        })
      Button('排序')
        .fontSize(12)
        .height(30)
        .padding({ left: 10, right: 10 })
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .fontColor($r('app.color.color_text_primary'))
        .bindMenu(this.sortMenu())
      Button() {
        SymbolGlyph($r('sys.symbol.plus')).fontSize(14)
          .fontColor([$r('app.color.color_accent')])
      }
        .height(30)
        .width(30)
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .onClick(() => {
          this.getUIContext().getPromptAction().showToast({ message: '播放列表将在 P5 实现' });
        })
      Button() {
        SymbolGlyph($r('sys.symbol.chevron_up')).fontSize(14)
          .fontColor([$r('app.color.color_accent')])
      }
        .height(30)
        .width(30)
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .onClick(() => {
          this.jumpUp();
        })
      Button() {
        SymbolGlyph($r('sys.symbol.chevron_down')).fontSize(14)
          .fontColor([$r('app.color.color_accent')])
      }
        .height(30)
        .width(30)
        .backgroundColor($r('app.color.color_cover_placeholder'))
        .onClick(() => {
          this.jumpDown();
        })
    }
    .width('100%')
    .padding({ left: 16, right: 12, top: 6, bottom: 6 })
  }

  /** P3-15 更多菜单（对标 more_menu.xml；加入播放列表归 P5） */
  private songMenu(song: Song): MenuElement[] {
    return [
      {
        value: '下一首播放',
        action: (): void => {
          PlaybackService.instance?.enqueueNext(song);
          this.toast('已加入下一首');
        }
      },
      {
        value: '加入队列',
        action: (): void => {
          PlaybackService.instance?.enqueue(song);
          this.toast('已加入队列');
        }
      },
      {
        value: '去专辑',
        action: (): void => {
          EventBus.emit(Events.OPEN_ALBUM, song.album ?? '');
        }
      },
      {
        value: '去艺术家',
        action: (): void => {
          EventBus.emit(Events.OPEN_ARTIST, song.artist ?? '');
        }
      },
      {
        value: '详情',
        action: (): void => {
          this.detailSong = song;
        }
      },
      {
        value: '重命名',
        action: (): void => {
          this.renameSong = song;
          this.renameText = song.title;
        }
      },
      {
        value: '删除',
        action: (): void => {
          EventBus.emit(Events.FILE_DELETED, song.path);
          this.toast('已删除并重新扫描');
        }
      },
      {
        value: '加入播放列表',
        action: (): void => {
          this.openAddPlaylist(song);
        }
      },
      {
        value: '分享',
        action: (): void => {
          this.toast('分享将在 P4 接入');
        }
      }
    ];
  }

  /** P3-15 更多动作面板（对标 more_menu.xml） */
  @Builder
  menuSheetBuilder(): void {
    List() {
      ForEach(this.menuActions(), (item: MenuAction) => {
        ListItem() {
          Text(item.label)
            .fontSize(15)
            .fontColor($r('app.color.color_text_primary'))
            .width('100%')
            .height(52)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.menuSheetShow = false;
              item.action();
            })
        }
      }, (item: MenuAction) => item.label)
    }
    .width('100%')
    .height('100%')
  }

  private closeMenu(): void {
    this.menuSheetShow = false;
    this.menuSong = null;
  }

  /** 动作定义（P3-16 详情/重命名走覆盖层；删除走重扫） */
  private menuActions(): MenuAction[] {
    const song: Song | null = this.menuSong;
    if (song === null) {
      return [];
    }
    return [
      new MenuAction('下一首播放', (): void => {
        PlaybackService.instance?.enqueueNext(song);
        this.toast('已加入下一首');
        this.closeMenu();
      }),
      new MenuAction('加入队列', (): void => {
        PlaybackService.instance?.enqueue(song);
        this.toast('已加入队列');
        this.closeMenu();
      }),
      new MenuAction('去专辑', (): void => {
        EventBus.emit(Events.OPEN_ALBUM, song.album ?? '');
        this.closeMenu();
      }),
      new MenuAction('去艺术家', (): void => {
        EventBus.emit(Events.OPEN_ARTIST, song.artist ?? '');
        this.closeMenu();
      }),
      new MenuAction('详情', (): void => {
        this.detailSong = song;
        this.closeMenu();
      }),
      new MenuAction('重命名', (): void => {
        this.renameSong = song;
        this.renameText = song.title;
        this.closeMenu();
      }),
      new MenuAction('删除', (): void => {
        this.deleteSong(song);
        this.closeMenu();
      }),
      new MenuAction('加入播放列表', (): void => {
        this.openAddPlaylist(song);
        this.closeMenu();
      }),
      new MenuAction('分享', (): void => {
        this.toast('分享将在 P4 接入');
        this.closeMenu();
      })
    ];
  }

  /** P3-16 歌曲详情覆盖层 */
  @Builder
  detailOverlay(song: Song): void {
    Column() {
      Column() {
        Text('歌曲详情')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .width('100%')
          .margin({ bottom: 8 })
        Text(`标题：${song.title}`)
        Text(`艺术家：${song.artist}`)
        Text(`专辑：${song.album}`)
        Text(`专辑艺术家：${song.albumArtist ?? '未知'}`)
        Text(`碟号：${song.discNumber ?? 0} · 轨号：${song.trackNumber ?? 0}`)
        Text(`流派：${song.genre ?? '未知'}`)
        Text(`年份：${song.year ?? '未知'}`)
        Text(`时长：${(song.durationMs ?? 0) / 1000} 秒`)
        Text(`大小：${((song.size ?? 0) / 1024 / 1024).toFixed(1)} MB`)
        Text(`MIME：${song.mimeType ?? '未知'}`)
        Text(`路径：${song.path}`)
          .fontSize(11)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Button('关闭')
          .fontSize(12)
          .height(32)
          .margin({ top: 8 })
          .onClick(() => {
            this.detailSong = null;
          })
      }
      .width('86%')
      .padding(16)
      .borderRadius(32)
      .backgroundColor($r('app.color.color_surface_elevated'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
    .onClick(() => {
      this.detailSong = null;
    })
  }

  /** P3-15 重命名覆盖层 */
  @Builder
  renameOverlay(): void {
    Column() {
      Column() {
        Text('重命名')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
        TextInput({ text: this.renameText })
          .height(40)
          .margin({ top: 8 })
          .onChange((value: string): void => {
            this.renameText = value;
          })
        Row() {
          Button('取消')
            .fontSize(12)
            .height(32)
            .onClick(() => {
              this.renameSong = null;
            })
          Button('确定')
            .fontSize(12)
            .height(32)
            .margin({ left: 8 })
            .onClick(() => {
              this.doRename();
            })
        }
        .margin({ top: 8 })
      }
      .width('86%')
      .padding(16)
      .borderRadius(32)
      .backgroundColor($r('app.color.color_surface_elevated'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  /** P3-35 打开加入播放列表对话框 */
  private async openAddPlaylist(song: Song): Promise<void> {
    LOG.info('openAddPlaylist: ' + song.path);
    this.addPlSong = song;
    this.addPlCreating = false;
    this.addPlName = '';
    this.addPlList = await PlaylistStore.list();
  }

  /** P3-35 加入已有播放列表 */
  private async addToPlaylist(item: PlaylistSummary): Promise<void> {
    const song: Song | null = this.addPlSong;
    if (song === null) {
      return;
    }
    await PlaylistStore.addSongs(item.id, [song.path]);
    this.toast(`已加入「${item.name}」`);
    this.addPlSong = null;
  }

  /** P3-35 新建并加入 */
  private async createAndAdd(): Promise<void> {
    const song: Song | null = this.addPlSong;
    const name: string = this.addPlName.trim();
    if (song === null || name.length === 0) {
      return;
    }
    const id: number = await PlaylistStore.create(name);
    if (id >= 0) {
      await PlaylistStore.addSongs(id, [song.path]);
      this.toast(`已加入「${name}」`);
    }
    this.addPlSong = null;
  }

  @Builder
  addPlaylistOverlay(): void {
    Column() {
      Column({ space: 8 }) {
        Text('加入播放列表')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
        Text(this.addPlSong !== null ? this.addPlSong.title : '')
          .fontSize(13)
          .fontColor($r('app.color.color_text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        List({ space: 0 }) {
          ForEach(this.addPlList, (item: PlaylistSummary) => {
            ListItem() {
              Row() {
                Text(item.name)
                  .fontSize(15)
                  .fontColor($r('app.color.color_text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Text(`${item.count} 首`)
                  .fontSize(12)
                  .fontColor($r('app.color.color_text_secondary'))
              }
              .width('100%')
              .padding({ top: 12, bottom: 12 })
              .onClick(() => {
                this.addToPlaylist(item);
              })
            }
          }, (item: PlaylistSummary) => `${item.id}`)
        }
        .width('100%')
        .height(220)
        .scrollBar(BarState.Off)
        if (this.addPlCreating) {
          TextInput({ text: this.addPlName, placeholder: '新播放列表名称' })
            .height(40)
            .onChange((value: string): void => {
              this.addPlName = value;
            })
          Row({ space: 12 }) {
            Button('取消')
              .layoutWeight(1)
              .backgroundColor($r('app.color.color_surface_elevated'))
              .fontColor($r('app.color.color_text_primary'))
              .onClick(() => {
                this.addPlCreating = false;
              })
            Button('创建并加入')
              .layoutWeight(1)
              .backgroundColor($r('app.color.color_accent'))
              .fontColor(Color.White)
              .onClick(() => {
                this.createAndAdd();
              })
          }
          .width('100%')
        } else {
          Button('新建播放列表')
            .width('100%')
            .backgroundColor($r('app.color.color_surface_elevated'))
            .fontColor($r('app.color.color_text_primary'))
            .onClick(() => {
              this.addPlCreating = true;
            })
        }
      }
      .width('84%')
      .padding(16)
      .borderRadius(32)
      .backgroundColor($r('app.color.color_surface'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  /** P3-36 删除歌曲：音频+附属字幕+收藏+播放列表引用，再重扫描同步库 */
  private async deleteSong(song: Song): Promise<void> {
    let removed: boolean = false;
    try {
      fileIo.unlinkSync(song.path);
      removed = true;
    } catch (err) {
      this.toast('删除失败（目录只读）');
    }
    if (removed) {
      for (const candidate of sidecarPaths(song.path)) {
        try {
          if (fileIo.accessSync(candidate)) {
            fileIo.unlinkSync(candidate);
          }
        } catch (err) {
          // 附属文件失败忽略
        }
      }
      await LibraryStore.removeFavorite(song.path);
      await PlaylistStore.removePath(song.path);
    }
    EventBus.emit(Events.FILE_DELETED, song.path);
    this.toast(removed ? '已删除并重新扫描' : '未删除');
  }

  private doRename(): void {
    const song: Song | null = this.renameSong;
    if (song === null || this.renameText.trim().length === 0) {
      return;
    }
    const slash: number = song.path.lastIndexOf('/');
    const newPath: string = `${song.path.substring(0, slash + 1)}${this.renameText.trim()}`;
    try {
      fileIo.renameSync(song.path, newPath);
      // P3-36 同名歌词/字幕连带重命名
      const oldSidecars: string[] = sidecarPaths(song.path);
      const newSlash: number = newPath.lastIndexOf('/');
      for (const candidate of oldSidecars) {
        try {
          if (fileIo.accessSync(candidate)) {
            const ext: string = candidate.substring(candidate.lastIndexOf('.') + 1);
            fileIo.renameSync(candidate, `${newPath.substring(0, newSlash + 1)}.${ext}`);
          }
        } catch (err) {
          // 附属文件失败忽略
        }
      }
      this.toast('重命名成功');
      EventBus.emit(Events.FILE_DELETED, song.path);
    } catch (err) {
      this.toast('重命名失败（目录只读或文件名非法）');
    }
    this.renameSong = null;
  }

  /** P3-15 上下文菜单 builder（bindContextMenu 需 CustomBuilder） */
  @Builder
  songContext(song: Song): void {
    Menu() {
      MenuItem({ content: '下一首播放' })
        .onClick(() => {
          PlaybackService.instance?.enqueueNext(song);
          this.toast('已加入下一首');
        })
      MenuItem({ content: '加入队列' })
        .onClick(() => {
          PlaybackService.instance?.enqueue(song);
          this.toast('已加入队列');
        })
      MenuItem({ content: '去专辑' })
        .onClick(() => {
          EventBus.emit(Events.OPEN_ALBUM, song.album ?? '');
        })
      MenuItem({ content: '去艺术家' })
        .onClick(() => {
          EventBus.emit(Events.OPEN_ARTIST, song.artist ?? '');
        })
      MenuItem({ content: '详情' })
        .onClick(() => {
          this.detailSong = song;
        })
      MenuItem({ content: '重命名' })
        .onClick(() => {
          this.renameSong = song;
          this.renameText = song.title;
        })
      MenuItem({ content: '删除' })
        .onClick(() => {
          EventBus.emit(Events.FILE_DELETED, song.path);
          this.toast('已删除并重新扫描');
        })
      MenuItem({ content: '加入播放列表' })
        .onClick(() => {
          this.openAddPlaylist(song);
        })
      MenuItem({ content: '分享' })
        .onClick(() => {
          this.toast('分享将在 P4 接入');
        })
    }
  }

  @Builder
  rowItem(song: Song, index: number) {
    SongRow({
      song: song,
      compact: this.isCompact(),
      playing: this.isCurrent(song) && this.isPlaying,
      onPlay: (): void => {
        tapSongRow(this.songs, index, this.currentPath, this.isPlaying);
      },
      onLongPress: (): void => {
        this.menuSong = song;
        this.menuSheetShow = true;
      }
    })
  }

  @Builder
  gridItem(song: Song, index: number) {
    Column({ space: 6 }) {
      CoverArt({ coverPath: song.coverPath ?? '', side: this.isCompact() ? 96 : 128, radius: 8 })
        .width('100%')
      Row({ space: 6 }) {
        Text(song.title)
          .fontSize(13)
          .fontColor(this.isCurrent(song) ?
            $r('app.color.color_accent') : $r('app.color.color_text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (this.isCurrent(song)) {
          NowPlayingBars({ playing: this.isPlaying })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)
      Text(song.artist ?? '未知艺术家')
        .fontSize(11)
        .fontColor($r('app.color.color_text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding(6)
    .onClick(() => {
      this.playAt(index);
    })
    .gesture(LongPressGesture({ repeat: false })
      .onAction(() => {
        this.menuSong = song;
        this.menuSheetShow = true;
      }))
  }

  /** 重建索引：每个字母记住当前排序下的首个下标 */
  private rebuildIndex(): void {
    this.indexFirst.clear();
    for (let i: number = 0; i < this.songs.length; i++) {
      const letter: string = initialOf(this.songs[i].title);
      if (!this.indexFirst.has(letter)) {
        this.indexFirst.set(letter, i);
      }
    }
  }

  /** 字母→下标：本字母无曲时向后、再向前找最近的存在字母 */
  private nearestIndexOf(letter: string): number {
    const direct: number | undefined = this.indexFirst.get(letter);
    if (direct !== undefined) {
      return direct;
    }
    const pos: number = INDEX_LABELS.indexOf(letter);
    for (let i: number = pos + 1; i < INDEX_LABELS.length; i++) {
      const hit: number | undefined = this.indexFirst.get(INDEX_LABELS[i]);
      if (hit !== undefined) {
        return hit;
      }
    }
    for (let i: number = pos - 1; i >= 0; i--) {
      const hit: number | undefined = this.indexFirst.get(INDEX_LABELS[i]);
      if (hit !== undefined) {
        return hit;
      }
    }
    return -1;
  }

  /** 索引栏拖动：手指 Y → 槽位 → 该字母首个下标；气泡显按下字母 */
  private onIndexDragUpdate(event: GestureEvent): void {
    if (this.trackHeight <= 0) {
      return;
    }
    const slotCount: number = INDEX_LABELS.length;
    const slotH: number = this.trackHeight / slotCount;
    let slot: number = Math.floor(event.fingerList[0].localY / slotH);
    slot = Math.min(slotCount - 1, Math.max(0, slot));
    this.indexActive = slot;
    const label: string = INDEX_LABELS[slot];
    this.indexBubble = label;
    const target: number = this.nearestIndexOf(label);
    if (target >= 0) {
      this.scroller.scrollToIndex(target, false);
    }
  }

  build() {
    Column() {
      Stack() {
        if (this.isGrid()) {
          Grid(this.scroller) {
            GridItem() {
              Column().height(this.topInset)
            }
            .columnStart(0)
            .columnEnd(2)
            GridItem() {
              this.header()
            }
            .columnStart(0)
            .columnEnd(2)
            LazyForEach(this.source, (song: Song, index: number) => {
              GridItem() {
                this.gridItem(song, index)
              }
            }, (song: Song) => song.path)
          }
          .columnsTemplate('1fr 1fr 1fr')
          .columnsGap(4)
          .rowsGap(4)
          .padding({ left: 8, right: 8, bottom: 170 })
          .width('100%')
          .height('100%')
          .onDidScroll((): void => {
            this.onScrollY(this.scroller.currentOffset().yOffset);
          })
        } else {
          List({ space: 0, scroller: this.scroller }) {
            ListItem() {
              this.header()
            }
            LazyForEach(this.source, (song: Song, index: number) => {
              ListItem() {
                this.rowItem(song, index)
              }
            }, (song: Song) => song.path)
          }
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Auto)
          // 顶部头部浮在列表之上，首项从这里开始；底部为悬浮导航条留白
          .contentStartOffset(this.topInset)
          .contentEndOffset(170)
          .onDidScroll((): void => {
            this.onScrollY(this.scroller.currentOffset().yOffset);
          })
        }
        // 通讯录式字母索引栏：点按/拖动跳到该字母第一首（无曲字母置灰）
        if (this.count > 0) {
          Column() {
            ForEach(INDEX_LABELS, (label: string, slot: number) => {
              Text(label)
                .fontSize(9)
                .fontWeight(this.indexActive === slot ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.indexActive === slot ?
                  $r('app.color.color_accent') : $r('app.color.color_text_secondary'))
                .opacity(this.indexActive === slot || this.indexFirst.has(label) ? 1 : 0.3)
                .width('100%')
                .layoutWeight(1)
                .textAlign(TextAlign.Center)
            }, (label: string) => label)
          }
          .width(22)
          .height('100%')
          .position({ right: 0, top: 0 })
          .onAreaChange((oldValue: Area, newValue: Area): void => {
            this.trackHeight = Number(newValue.height);
          })
          .gesture(PanGesture({ fingers: 1, distance: 2 })
            .onActionUpdate((event: GestureEvent): void => {
              this.onIndexDragUpdate(event);
            })
            .onActionEnd((event: GestureEvent): void => {
              this.indexActive = -1;
              this.indexBubble = '';
            }))
        }
        if (this.detailSong !== null) {
          this.detailOverlay(this.detailSong)
        }
        if (this.renameSong !== null) {
          this.renameOverlay()
        }
        if (this.addPlSong !== null) {
          this.addPlaylistOverlay()
        }
        // 中央大字母气泡（通讯录式）：拖索引栏时显示按下字母
        if (this.indexBubble.length > 0) {
          Column() {
            Text(this.indexBubble)
              .fontSize(32)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.color_text_primary'))
          }
          .width(96)
          .height(96)
          .justifyContent(FlexAlign.Center)
          .borderRadius(20)
          .backgroundColor($r('app.color.color_surface_elevated'))
          .shadow({ radius: 24, color: '#33000000', offsetY: 6 })
          .hitTestBehavior(HitTestMode.None)
        }
      }
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.menuSheetShow, this.menuSheetBuilder(), {
      height: SheetSize.MEDIUM
    })
  }
}
