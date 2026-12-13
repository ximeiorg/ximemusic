import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { fileIo } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { Logger } from '../common/Logger';
import { EventBus, Events } from '../common/EventBus';
import { PreferencesManager } from '../data/PreferencesManager';
import { ThemeManager } from '../common/ThemeManager';
import { AuthorizedDirs } from '../data/AuthorizedDirs';
import { PlaybackService } from '../playback/PlaybackService';
import { LibraryStore } from '../data/LibraryStore';
import { PlaylistStore } from '../data/PlaylistStore';
import { ScanController } from '../data/ScanController';
import { WalkHandle } from '../data/DirWalker';

const LOG: Logger = new Logger('EntryAbility');

export default class EntryAbility extends UIAbility {
  /** 主窗口引用：播放页展开时临时切沉浸式布局用 */
  static mainWindow: window.Window | null = null;
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    PreferencesManager.init(this.context);
    // 冷启动恢复已授权目录（异步，内部自捕异常）
    AuthorizedDirs.restore();
    // 媒体库数据库启动即打开（查询/写入前置条件）
    LibraryStore.open(this.context).then((): void => {
      // 库就绪后广播：首屏标签页（早于 open 完成）重新加载
      EventBus.emit(Events.LIBRARY_CHANGED);
      // 播放服务在库就绪后启动：restoreLastPlayed 需按路径回库查标题/封面
      PlaybackService.start(this.context).then((service: PlaybackService): void => {
        service.initMultiQueue();
        service.restoreLastPlayed();
      }).catch((err: Error): void => {
        LOG.error('playback service start failed: ' + err.message);
      });
    }).catch((err: Error): void => {
      LOG.error('LibraryStore open failed: ' + err.message);
    });
    // 播放列表库启动即打开（P3-33）
    PlaylistStore.open(this.context).catch((err: Error): void => {
      LOG.error('PlaylistStore open failed: ' + err.message);
    });
    LOG.info('Ability onCreate');
    // 冷启动卡片点击：onNewWant 不走，这里同样落 latch（Index aboutToAppear 消费）
    this.consumeCardAction(want);
    this.debugImport(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    // 桌面播放卡片：open = 展开播放页（latch，Index 出现后消费）；toggle = 切换播放/暂停
    LOG.info('onNewWant cardAction=' + want.parameters?.['cardAction']);
    this.consumeCardAction(want);
    this.debugImport(want);
  }

  /** 卡片 postCardAction 落点：open 写 latch 由 Index 消费；toggle 直推播放服务 */
  private consumeCardAction(want: Want): void {
    const action: Object | undefined = want.parameters?.['cardAction'];
    if (typeof action !== 'string') {
      return;
    }
    if (action === 'open') {
      AppStorage.setOrCreate('cardOpenSheet', true);
    } else if (action === 'toggle') {
      const service: PlaybackService | null = PlaybackService.instance;
      if (service !== null) {
        service.playPauseToggle();
      }
    }
  }

  /**
   * 调试导入通道：hdc shell aa start --ps debugImport=<设备内源路径> 触发，
   * 把文件拷入沙箱 musicImport 后快速刷新扫描；无 UI 入口，仅自动化验证用。
   */
  private debugImport(want: Want): void {
    const raw: Object | undefined = want.parameters?.['debugImport'];
    if (typeof raw !== 'string') {
      return;
    }
    const src: string = raw as string;
    if (src.startsWith('http://') || src.startsWith('https://')) {
      this.debugDownload(src);
      return;
    }
    try {
      const name: string = src.substring(src.lastIndexOf('/') + 1);
      const destDir: string = this.context.filesDir + '/musicImport';
      if (!fileIo.accessSync(destDir)) {
        fileIo.mkdirSync(destDir, true);
      }
      const dest: string = destDir + '/' + name;
      const srcStat = fileIo.statSync(src);
      const buf: ArrayBuffer = new ArrayBuffer(srcStat.size);
      const sf = fileIo.openSync(src, fileIo.OpenMode.READ_ONLY);
      const df = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      fileIo.readSync(sf.fd, buf);
      fileIo.writeSync(df.fd, buf);
      fileIo.closeSync(sf);
      fileIo.closeSync(df);
      LOG.info('debugImport copied: ' + dest + ' size=' + srcStat.size);
      ScanController.scan(this.context, false, new WalkHandle()).then((result): void => {
        LOG.info('debugImport scan done: ' + result.saved);
      }).catch((err: Error): void => {
        LOG.error('debugImport scan failed: ' + err.message);
      });
    } catch (err) {
      const e: Error = err as Error;
      LOG.error('debugImport failed: ' + e.message);
    }
  }

  /** 调试下载：从开发机（hdc rport 映射的 localhost）拉取文件入沙箱后快速扫描 */
  private debugDownload(url: string): void {
    const name: string = url.substring(url.lastIndexOf('/') + 1);
    const req = http.createHttp();
    req.request(url, { method: http.RequestMethod.GET, expectDataType: http.HttpDataType.ARRAY_BUFFER })
      .then((res: http.HttpResponse): void => {
        if (res.responseCode !== 200) {
          LOG.error('debugDownload code=' + res.responseCode);
          return;
        }
        try {
          const destDir: string = this.context.filesDir + '/musicImport';
          if (!fileIo.accessSync(destDir)) {
            fileIo.mkdirSync(destDir, true);
          }
          const dest: string = destDir + '/' + name;
          const buf: ArrayBuffer = res.result as ArrayBuffer;
          const df = fileIo.openSync(dest, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
          fileIo.writeSync(df.fd, buf);
          fileIo.closeSync(df);
          LOG.info('debugDownload saved: ' + dest + ' size=' + buf.byteLength);
          ScanController.scan(this.context, false, new WalkHandle()).then((result): void => {
            LOG.info('debugDownload scan done: ' + result.saved);
          }).catch((err: Error): void => {
            LOG.error('debugDownload scan failed: ' + err.message);
          });
        } catch (err) {
          const e: Error = err as Error;
          LOG.error('debugDownload write failed: ' + e.message);
        }
      })
      .catch((err: Error): void => {
        LOG.error('debugDownload request failed: ' + err.message);
      })
      .finally((): void => {
        req.destroy();
      });
  }

  onDestroy(): void {
    LOG.info('Ability onDestroy');
    // P2-20 划掉任务停止 + P2-22 资源释放
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      service.handleTaskRemoved();
      service.dispose();
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    LOG.info('Ability onWindowStageCreate');
    EntryAbility.mainWindow = windowStage.getMainWindowSync();

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        LOG.error('Failed to load the content. Cause: ' + JSON.stringify(err));
        return;
      }
      LOG.info('Succeeded in loading the content.');
    });

    // 全屏布局：内容延伸到状态栏/导航条下方（底部衬边区不再是独立白条）
    EntryAbility.applyFullScreen();
    EntryAbility.publishInsets();

    // 主题：按 theme_mode 偏好设置窗口配色（跟随系统/深/浅）
    ThemeManager.windowHook = (dark: boolean, pure: boolean): void => {
      EntryAbility.applyWindowChrome(dark, pure);
    };
    ThemeManager.apply(this.context);
    EntryAbility.applyWindowChrome(ThemeManager.resolvedDark, ThemeManager.pureBlack);
  }

  /** 窗口铺满全屏：页面背景延伸进状态栏与底部导航条区域 */
  static applyFullScreen(): void {
    const win: window.Window | null = EntryAbility.mainWindow;
    if (win === null) {
      return;
    }
    win.setWindowLayoutFullScreen(true).catch((err: Error): void => {
      LOG.error('setWindowLayoutFullScreen fail: ' + err.message);
    });
  }

  /** 把状态栏/底部导航条高度（px）写进 AppStorage，页面据此留出内容边距 */
  static publishInsets(): void {
    const win: window.Window | null = EntryAbility.mainWindow;
    if (win === null) {
      return;
    }
    try {
      const sys: window.AvoidArea = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      const nav: window.AvoidArea =
        win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      AppStorage.setOrCreate('insetTopPx', sys.topRect.height);
      AppStorage.setOrCreate('insetBottomPx', nav.bottomRect.height);
    } catch (err) {
      LOG.warn('publishInsets failed');
    }
  }

  /** 窗口底色跟随页面背景（color_page_background），避免状态栏区域露出系统默认白 */
  static applyWindowChrome(dark: boolean, pure: boolean): void {
    const win: window.Window | null = EntryAbility.mainWindow;
    if (win === null) {
      return;
    }
    const color: string = pure ? '#000000' : (dark ? '#121417' : '#F7F8FA');
    const content: string = dark ? '#E5FFFFFF' : '#E5000000';
    try {
      // 状态栏/导航条背景透明（规范默认）：内容延伸到系统区域之下，避免状态栏区域被单独切割；
      // 图标内容色随深浅色切换保证可读性
      win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: content,
        navigationBarColor: '#00000000',
        navigationBarContentColor: content
      });
      win.setWindowBackgroundColor(color);
      LOG.info('window chrome bg=' + color);
    } catch (err) {
      LOG.warn('setWindowBackgroundColor failed: ' + JSON.stringify(err));
    }
  }

  onWindowStageDestroy(): void {
    LOG.info('Ability onWindowStageDestroy');
  }

  onForeground(): void {
    LOG.info('Ability onForeground');
  }

  onBackground(): void {
    LOG.info('Ability onBackground');
    // P2-22 退后台保存播放状态
    const service: PlaybackService | null = PlaybackService.instance;
    if (service !== null) {
      service.onBackground();
    }
  }
}