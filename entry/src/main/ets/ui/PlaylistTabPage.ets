/**
 * 播放列表标签页（P3-33）
 *
 * 列表页：名称 + 条目数，长按出动作面板（下一首播放/加入队列/重命名/删除）；
 * 详情页：播放全部 + 曲目列表（共用 SongRow 行样式）；
 * 创建/重命名/删除确认走自绘浮层（TabContent 内 bindSheet 仅用于动作面板）。
 */
import { PlaylistStore, PlaylistSummary } from '../data/PlaylistStore';
import { LibraryStore } from '../data/LibraryStore';
import { Song } from '../model/LibraryEntities';
import { PlaybackService } from '../playback/PlaybackService';
import { Events, EventBus } from '../common/EventBus';
import { SongRow, tapSongRow } from './SongRow';
import { PlaylistEditPage } from './PlaylistEditPage';
import { NavTitleBar } from './NavTitleBar';
import { PlaybackSnapshot } from '../playback/PlaybackSnapshot';

@Component
export struct PlaylistTabPage {
  @State private playlists: PlaylistSummary[] = [];
  @State private detailId: number = -1;
  @State private detailName: string = '';
  @State private detailSongs: Song[] = [];
  /** P3-34 编辑页开关 */
  @State private editOpen: boolean = false;
  @State private playingPath: string = '';
  @State private isPlaying: boolean = false;
  /** none | create | rename | delete */
  @State private dialog: string = 'none';
  @State private inputText: string = '';
  @State private targetId: number = -1;
  @State private actionShow: boolean = false;
  @State private actionId: number = -1;
  @State private actionName: string = '';

  private stateListener: (payload?: Object) => void = (payload?: Object): void => {
    const snap: PlaybackSnapshot | undefined = payload as PlaybackSnapshot | undefined;
    if (snap !== undefined) {
      this.playingPath = snap.path;
      this.isPlaying = snap.playing;
    }
  };

  aboutToAppear(): void {
    EventBus.on(Events.PLAYBACK_STATE_CHANGED, this.stateListener);
    this.reload();
  }

  aboutToDisappear(): void {
    EventBus.off(Events.PLAYBACK_STATE_CHANGED, this.stateListener);
  }

  private async reload(): Promise<void> {
    this.playlists = await PlaylistStore.list();
    if (this.detailId >= 0) {
      await this.loadDetail(this.detailId);
    }
  }

  private async loadDetail(id: number): Promise<void> {
    const paths: string[] = await PlaylistStore.items(id);
    this.detailSongs = await LibraryStore.querySongsByPaths(paths);
  }

  private openDetail(item: PlaylistSummary): void {
    this.detailId = item.id;
    this.detailName = item.name;
    this.loadDetail(item.id);
  }

  private async songsOf(id: number): Promise<Song[]> {
    const paths: string[] = await PlaylistStore.items(id);
    return await LibraryStore.querySongsByPaths(paths);
  }

  private async playNext(): Promise<void> {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null || this.actionId < 0) {
      return;
    }
    const songs: Song[] = await this.songsOf(this.actionId);
    for (const song of songs) {
      service.enqueueNext(song);
    }
  }

  private async addToQueue(): Promise<void> {
    const service: PlaybackService | null = PlaybackService.instance;
    if (service === null || this.actionId < 0) {
      return;
    }
    const songs: Song[] = await this.songsOf(this.actionId);
    for (const song of songs) {
      service.enqueue(song);
    }
  }

  private async submitOverlay(): Promise<void> {
    const name: string = this.inputText.trim();
    if (this.dialog === 'create') {
      if (name.length > 0) {
        await PlaylistStore.create(name);
      }
    } else if (this.dialog === 'rename') {
      if (name.length > 0 && this.targetId >= 0) {
        await PlaylistStore.rename(this.targetId, name);
      }
    } else if (this.dialog === 'delete') {
      if (this.targetId >= 0) {
        await PlaylistStore.remove(this.targetId);
        if (this.detailId === this.targetId) {
          this.detailId = -1;
        }
      }
    }
    this.dialog = 'none';
    this.targetId = -1;
    this.inputText = '';
    await this.reload();
  }

  build() {
    Column() {
      if (this.detailId >= 0) {
        this.detailView()
      } else {
        List({ space: 0 }) {
          ListItem() {
            Column().height(NavTitleBar.contentClearance())
          }
          ListItem() {
            this.listHead()
          }
          ForEach(this.playlists, (item: PlaylistSummary) => {
            ListItem() {
              this.playlistRow(item)
            }
          }, (item: PlaylistSummary) => `${item.id}`)
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      if (this.editOpen && this.detailId >= 0) {
        Column() {
          PlaylistEditPage({
            playlistName: this.detailName,
            initialSongs: this.detailSongs,
            onApply: async (paths: string[]): Promise<void> => {
              this.editOpen = false;
              console.info('edit apply paths=' + paths.join('|'));
              await PlaylistStore.applyOrder(this.detailId, paths);
              await this.reload();
            },
            onClose: (): void => {
              this.editOpen = false;
            }
          })
        }
        .width('100%')
        .height('100%')
        .position({ x: 0, y: 0 })
        .zIndex(40)
      }
      if (this.dialog !== 'none') {
        Column() {
          this.dialogView()
        }
        .width('100%')
        .height('100%')
        .position({ x: 0, y: 0 })
        .zIndex(30)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#66000000')
      }
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.actionShow, this.actionPanel(), {
      height: SheetSize.MEDIUM,
      dragBar: true
    })
  }

  @Builder
  listHead() {
    Row() {
      Text(`播放列表（${this.playlists.length}）`)
        .fontSize(15)
        .fontColor($r('app.color.color_text_secondary'))
        .layoutWeight(1)
      Button('新建')
        .fontSize(13)
        .height(32)
        .borderRadius(16)
        .backgroundColor($r('app.color.color_surface_elevated'))
        .fontColor($r('app.color.color_text_primary'))
        .onClick(() => {
          this.inputText = '';
          this.dialog = 'create';
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
  }

  @Builder
  playlistRow(item: PlaylistSummary) {
    Row({ space: 12 }) {
      Column({ space: 4 }) {
        Text(item.name)
          .fontSize(16)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${item.count} 首`)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(16)
        .fontColor([$r('app.color.color_text_secondary')])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .onClick(() => {
      this.openDetail(item);
    })
    .gesture(LongPressGesture()
      .onAction((): void => {
        this.actionId = item.id;
        this.actionName = item.name;
        this.actionShow = true;
      }))
  }

  @Builder
  detailView() {
    Column() {
      Row({ space: 8 }) {
        Button('←')
          .fontSize(16)
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor(Color.Transparent)
          .fontColor($r('app.color.color_text_primary'))
          .onClick(() => {
          this.detailId = -1;
          this.reload();
        })
        Text(this.detailName)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.color_text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Button('编辑')
          .fontSize(13)
          .height(32)
          .borderRadius(16)
          .backgroundColor($r('app.color.color_surface_elevated'))
          .fontColor($r('app.color.color_text_primary'))
          .margin({ right: 6 })
          .onClick(() => {
            this.editOpen = true;
          })
        Button('播放全部')
          .fontSize(13)
          .height(32)
          .borderRadius(16)
          .backgroundColor($r('app.color.color_accent'))
          .fontColor(Color.White)
          .onClick(() => {
            const service: PlaybackService | null = PlaybackService.instance;
            if (service !== null && this.detailSongs.length > 0) {
              service.playQueue(this.detailSongs, 0);
            }
          })
      }
      .width('100%')
      .padding({ left: 8, right: 16, top: NavTitleBar.contentClearance(), bottom: 4 })

      List({ space: 0 }) {
        ForEach(this.detailSongs, (song: Song, index: number) => {
          ListItem() {
            SongRow({
              song: song,
              compact: false,
              playing: song.path === this.playingPath && this.isPlaying,
              onPlay: (): void => {
                tapSongRow(this.detailSongs, index, this.playingPath, this.isPlaying);
              },
              onLongPress: (): void => {}
            })
          }
        }, (song: Song) => song.path)
      }
      .width('100%')
      .layoutWeight(1)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  actionPanel() {
    Column() {
      Text(this.actionName)
        .fontSize(15)
        .fontColor($r('app.color.color_text_secondary'))
        .padding({ bottom: 8 })
      this.actionItem('下一首播放', (): void => {
        this.actionShow = false;
        this.playNext();
      })
      this.actionItem('加入队列', (): void => {
        this.actionShow = false;
        this.addToQueue();
      })
      this.actionItem('重命名', (): void => {
        this.actionShow = false;
        this.inputText = this.actionName;
        this.targetId = this.actionId;
        this.dialog = 'rename';
      })
      this.actionItem('删除', (): void => {
        this.actionShow = false;
        this.targetId = this.actionId;
        this.dialog = 'delete';
      })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  actionItem(label: string, action: () => void) {
    Text(label)
      .fontSize(16)
      .fontColor($r('app.color.color_text_primary'))
      .width('100%')
      .padding({ top: 14, bottom: 14 })
      .onClick(() => {
        action();
      })
  }

  @Builder
  dialogView() {
    Column({ space: 12 }) {
      Text(this.dialog === 'delete' ? `删除播放列表「${this.actionName}」？` :
        (this.dialog === 'create' ? '新建播放列表' : '重命名播放列表'))
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
      if (this.dialog !== 'delete') {
        TextInput({ text: this.inputText, placeholder: '播放列表名称' })
          .fontSize(14)
          .onChange((value: string) => {
            this.inputText = value;
          })
      }
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .backgroundColor($r('app.color.color_surface_elevated'))
          .fontColor($r('app.color.color_text_primary'))
          .onClick(() => {
            this.dialog = 'none';
          })
        Button('确定')
          .layoutWeight(1)
          .backgroundColor($r('app.color.color_accent'))
          .fontColor(Color.White)
          .onClick(() => {
            this.submitOverlay();
          })
      }
      .width('100%')
    }
    .width('80%')
    .padding(16)
    .borderRadius(32)
    .backgroundColor($r('app.color.color_surface'))
  }
}