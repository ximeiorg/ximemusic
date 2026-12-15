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

import { EventBus, Events } from '../common/EventBus';
import { PreferencesManager, PrefBoolKey, PrefStrKey } from '../data/PreferencesManager';
import { ThemeManager, ThemeModes } from '../common/ThemeManager';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import uiMaterial from '@ohos.arkui.uiMaterial';
import { MaterialKit } from '../ui/Material';
import { NavTitleBar } from '../ui/NavTitleBar';
import { Routes } from '../common/Routes';
import { StateKeys } from '../common/StateKeys';
import { LibraryScanner } from '../data/LibraryScanner';
import { ScanResult } from '../data/ScanController';
import { ScanStep, scanStepTitle, lastSegment } from '../data/ScanProgress';
import { DirectoryPicker } from '../data/DirectoryPicker';
import { AuthorizedDirs } from '../data/AuthorizedDirs';

/**
 * 设置页：分组卡片 + 行内开关，遵循鸿蒙设置类页面的分组与留白节奏。
 */
@Component
export struct SettingsPage {
  @State private discRotation: boolean = true;
  /** 纯黑主题（AppStorage 响应式） */
  @StorageProp('pureDarkOn') private pureDarkOn: boolean = false;
  /** 多队列实验开关 */
  @State private multiQueue: boolean = false;
  /** 播放页标题样式 */
  @State private boldTitle: boolean = true;
  @State private centeredTitle: boolean = false;
  /** 分组卡片的光感材质 */
  private groupMaterial: uiMaterial.Material | undefined = MaterialKit.regular($r('app.color.color_material_tint'));
  /** 配色模式：0 跟随系统 / 1 深色 / 2 浅色 */
  @State private themeMode: string = ThemeModes.FOLLOW_SYSTEM;
  /** 外部设备（耳机/蓝牙/系统媒体控制）接管播放 */
  @State private externalControl: boolean = true;
  /** 作为页内视图内嵌时不再自带 NavDestination 外壳 */
  embedded: boolean = false;
  /** 内嵌宿主（我的页）传入的主栈：关于页推入用 */
  ownerStack: NavPathStack | null = null;
  /** 内嵌时是否显示自带标题（外层已有标题栏时关闭） */
  showTitle: boolean = true;
  /** 扫描状态（AppStorage 镜像，与首页进度条共用） */
  @StorageProp(StateKeys.SCAN_RUNNING) @Watch('onScanRunningChange') private scanRunning: boolean = false;
  @StorageProp(StateKeys.SCAN_STEP) private scanStep: number = ScanStep.NOT_STARTED;
  @StorageProp(StateKeys.SCAN_PERCENT) private scanPercent: number = 0;
  @StorageProp(StateKeys.SCAN_FILE) private scanFile: string = '';
  /** 深度扫描确认弹窗 */
  @State private showDeepConfirm: boolean = false;
  /** 扫描进度/结果弹窗 */
  @State private showScanPanel: boolean = false;
  /** 扫描结果文案（结束后展示） */
  @State private scanResultText: string = '';
  /** 授权目录管理弹窗 */
  @State private showDirSheet: boolean = false;
  /** 已授权目录列表 */
  @State private dirs: string[] = [];
  /** 目录操作提示文案 */
  @State private dirInfo: string = '';
  private stack: NavPathStack = new NavPathStack();
  /** 状态栏高度（px）：独立页面时标题栏自行让位 */
  @StorageProp('insetTopPx') private insetTopPx: number = 0;

  aboutToAppear(): void {
    this.discRotation = PreferencesManager.getBoolean(PrefBoolKey.DISC_ROTATION);
    this.multiQueue = PreferencesManager.getBoolean(PrefBoolKey.MULTI_QUEUE);
    this.boldTitle = PreferencesManager.getBoolean(PrefBoolKey.BOLD_TITLE);
    this.centeredTitle = PreferencesManager.getBoolean(PrefBoolKey.CENTERED_TITLE);
    this.themeMode = PreferencesManager.getString(PrefStrKey.THEME_MODE);
    this.externalControl = PreferencesManager.getBoolean(PrefBoolKey.EXTERNAL_CONTROL);
    this.dirs = AuthorizedDirs.list();
  }

  /** 切换配色模式并立即生效 */
  private pickThemeMode(mode: string): void {
    if (this.themeMode === mode) {
      return;
    }
    this.themeMode = mode;
    PreferencesManager.setString(PrefStrKey.THEME_MODE, mode);
    const ctx: common.Context | undefined = this.getUIContext().getHostContext();
    if (ctx !== undefined) {
      ThemeManager.apply(ctx);
    }
    EventBus.emit(Events.THEME_MODE_CHANGED);
  }

  private modeName(): string {
    if (this.themeMode === ThemeModes.DARK) {
      return '深色';
    }
    if (this.themeMode === ThemeModes.LIGHT) {
      return '浅色';
    }
    return '跟随系统';
  }

  /** 关于行：推入关于页（内嵌时用宿主主栈） */
  private about(): void {
    const stack: NavPathStack | null = this.ownerStack !== null ? this.ownerStack : this.stack;
    stack.pushPathByName(Routes.ABOUT, new Object());
  }

  /** 别处发起的扫描结束：弹窗里补上通用结果文案 */
  private onScanRunningChange(): void {
    if (!this.scanRunning && this.showScanPanel && this.scanResultText.length === 0) {
      const cancelled: boolean = AppStorage.get<boolean>(StateKeys.SCAN_CANCELLED) === true;
      this.scanResultText = cancelled ? '扫描已取消' : '扫描完成';
    }
  }

  /** 快速刷新：直接开扫；已在扫描中则只打开进度弹窗 */
  private quickRefresh(): void {
    if (this.scanRunning) {
      this.showScanPanel = true;
      return;
    }
    this.startScan(false);
  }

  /** 深度扫描：先弹确认（重读全部标签，耗时较长） */
  private deepScan(): void {
    if (this.scanRunning) {
      this.showScanPanel = true;
      return;
    }
    this.showDeepConfirm = true;
  }

  /** 目录管理入口：刷新列表后打开弹窗 */
  private openDirSheet(): void {
    this.dirs = AuthorizedDirs.list();
    this.dirInfo = '';
    this.showDirSheet = true;
  }

  /** 移除一个授权目录 */
  private removeDir(uri: string): void {
    AuthorizedDirs.remove(uri);
    this.dirs = AuthorizedDirs.list();
  }

  /** 选择目录：授权成功后就地快速刷新并展示扫描弹窗 */
  private pickDirs(): void {
    const ctx: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (ctx === undefined) {
      return;
    }
    DirectoryPicker.pick(ctx).then((uris: string[]): void => {
      if (uris.length === 0) {
        this.dirInfo = '已取消';
        return;
      }
      AuthorizedDirs.persistAndSave(uris).then((ok: boolean): void => {
        this.dirInfo = ok ? '已添加目录' : `授权目录上限 ${AuthorizedDirs.MAX_DIRS} 个`;
        this.dirs = AuthorizedDirs.list();
        if (ok) {
          // 选完目录立刻扫描，用户不用再去菜单里手动刷新
          this.startScan(false);
        }
      });
    });
  }

  /** 启动扫描并在本页展示进度弹窗 */
  private startScan(deep: boolean): void {
    const ctx: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (ctx === undefined) {
      return;
    }
    this.showDeepConfirm = false;
    this.showDirSheet = false;
    this.showScanPanel = true;
    this.scanResultText = '';
    LibraryScanner.getShared().scan(ctx, deep).then((result: ScanResult | null): void => {
      if (result === null) {
        return;
      }
      this.scanResultText = result.cancelled ? '扫描已取消' : `扫描完成：${result.saved} 首`;
    }).catch((err: BusinessError): void => {
      this.scanResultText = '扫描失败';
    });
  }

  /** 分组标题 */
  @Builder
  caption(title: string) {
    Text(title)
      .fontSize(13)
      .fontColor($r('app.color.color_text_secondary'))
      .width('100%')
      .padding({ left: 4, top: 20, bottom: 8 })
  }

  /** 行分隔线（左侧留出图标/文字的缩进） */
  @Builder
  separator() {
    Divider()
      .strokeWidth(0.5)
      .color($r('app.color.color_divider'))
      .margin({ left: 16, right: 16 })
  }

  /** 开关行 */
  @Builder
  switchRow(title: string, subtitle: string, value: boolean, onToggle: (on: boolean) => void) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(16)
          .fontColor($r('app.color.color_text_primary'))
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Toggle({ type: ToggleType.Switch, isOn: value })
        .selectedColor($r('app.color.color_accent'))
        .onChange((on: boolean): void => {
          onToggle(on);
        })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
  }

  /** 可点击动作行（右侧箭头） */
  @Builder
  actionRow(title: string, subtitle: string, onTap: () => void) {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text(title)
          .fontSize(16)
          .fontColor($r('app.color.color_text_primary'))
        if (subtitle.length > 0) {
          Text(subtitle)
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(14)
        .fontColor([$r('app.color.color_text_secondary')])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .onClick((): void => {
      onTap();
    })
  }

  /** 配色模式：一行三段的分段控件 */
  @Builder
  themePicker() {
    Column({ space: 12 }) {
      Row() {
        Text('深色模式')
          .fontSize(16)
          .fontColor($r('app.color.color_text_primary'))
        Blank()
        Text(this.modeName())
          .fontSize(14)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .width('100%')

      Row() {
        this.modeSegment('跟随系统', ThemeModes.FOLLOW_SYSTEM)
        this.modeSegment('浅色', ThemeModes.LIGHT)
        this.modeSegment('深色', ThemeModes.DARK)
      }
      .width('100%')
      .padding(4)
      .borderRadius(20)
      .backgroundColor($r('app.color.color_segment_track'))
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 14 })
  }

  @Builder
  modeSegment(label: string, mode: string) {
    Text(label)
      .fontSize(13)
      .fontWeight(this.themeMode === mode ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.themeMode === mode ? Color.White : $r('app.color.color_text_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(32)
      .borderRadius(16)
      .backgroundColor(this.themeMode === mode ? $r('app.color.color_accent') : Color.Transparent)
      .onClick((): void => {
        this.pickThemeMode(mode);
      })
  }

  /** 关于行 */
  @Builder
  aboutRow() {
    Row({ space: 12 }) {
      Column({ space: 2 }) {
        Text('关于 曦码音乐')
          .fontSize(16)
          .fontColor($r('app.color.color_text_primary'))
        Text('版本 1.0.0 · GPL-3.0 开源')
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      SymbolGlyph($r('sys.symbol.chevron_forward'))
        .fontSize(14)
        .fontColor([$r('app.color.color_text_secondary')])
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 14, bottom: 14 })
    .onClick((): void => {
      this.about();
    })
  }

  @Builder
  body() {
    Scroll() {
      Column() {
        // 顶部让位（内嵌与独立页都要）：留出标题栏 + 状态栏高度，内容从栏下开始
        Column().height(NavTitleBar.contentClearance())
        if (this.showTitle) {
          Text('设置')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.color_text_primary'))
            .width('100%')
            .padding({ left: 4, top: 8 })
        }

        // 外观
        this.caption('外观')
        Column() {
          this.themePicker()
          this.separator()
          this.switchRow('纯黑主题', '深色模式下把背景置为纯黑', this.pureDarkOn, (on: boolean): void => {
            PreferencesManager.setBoolean(PrefBoolKey.PURE_DARK, on);
            AppStorage.setOrCreate('pureDarkOn', on);
            const ctx: common.Context | undefined = this.getUIContext().getHostContext();
            if (ctx !== undefined) {
              ThemeManager.apply(ctx);
            }
            EventBus.emit(Events.THEME_MODE_CHANGED);
          })
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)

        // 媒体库
        this.caption('媒体库')
        Column() {
          this.actionRow('选择音乐目录', '授权存放音乐的文件夹，授权后自动扫描', (): void => {
            this.openDirSheet();
          })
          this.separator()
          this.actionRow('快速刷新', '重新扫描已授权目录中新增与变更的文件', (): void => {
            this.quickRefresh();
          })
          this.separator()
          this.actionRow('深度扫描', '忽略缓存，重新读取全部文件的标签信息', (): void => {
            this.deepScan();
          })
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)

        // 播放
        this.caption('播放')
        Column() {
          this.switchRow('旋转唱片封面', '封面以圆形唱片旋转；关闭后为静态圆角封面', this.discRotation,
            (on: boolean): void => {
              this.discRotation = on;
              PreferencesManager.setBoolean(PrefBoolKey.DISC_ROTATION, on);
              EventBus.emit(Events.COVER_STYLE_CHANGED, on);
            })
          this.separator()
          this.switchRow('标题加粗', '播放页曲名使用粗体', this.boldTitle, (on: boolean): void => {
            this.boldTitle = on;
            PreferencesManager.setBoolean(PrefBoolKey.BOLD_TITLE, on);
          })
          this.separator()
          this.switchRow('标题居中', '曲名与艺术家居中；关闭后左对齐', this.centeredTitle, (on: boolean): void => {
            this.centeredTitle = on;
            PreferencesManager.setBoolean(PrefBoolKey.CENTERED_TITLE, on);
          })
          this.separator()
          this.switchRow('外部设备控制', '耳机、蓝牙按键与系统媒体控制可控制播放', this.externalControl,
            (on: boolean): void => {
              this.externalControl = on;
              PreferencesManager.setBoolean(PrefBoolKey.EXTERNAL_CONTROL, on);
            })
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)

        // 队列
        this.caption('播放队列')
        Column() {
          this.switchRow('多队列（实验性）', '队列面板可新建、切换、删除多个队列', this.multiQueue,
            (on: boolean): void => {
              this.multiQueue = on;
              PreferencesManager.setBoolean(PrefBoolKey.MULTI_QUEUE, on);
            })
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)

        // 关于
        this.caption('关于')
        Column() {
          this.aboutRow()
        }
        .width('100%')
        .backgroundColor($r('app.color.color_surface'))
        .borderRadius(16)
        .systemMaterial(this.groupMaterial)
        .clip(true)

        Text('曦码音乐 1.0.0 · GPL-3.0-or-later')
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 24, bottom: 8 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 140 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .align(Alignment.Top)
    .backgroundColor(this.pureDarkOn ? '#000000' : $r('app.color.color_page_background'))
  }

  /** 授权目录管理弹窗卡片 */
  @Builder
  dirCard() {
    Column({ space: 12 }) {
      Text(`已授权目录（${this.dirs.length}/${AuthorizedDirs.MAX_DIRS}）`)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
        .width('100%')
      if (this.dirInfo.length > 0) {
        Text(this.dirInfo)
          .fontSize(12)
          .fontColor($r('app.color.color_text_secondary'))
          .width('100%')
      }
      if (this.dirs.length === 0) {
        Text('还没有授权目录，点击下方添加')
          .fontSize(13)
          .fontColor($r('app.color.color_text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 8, bottom: 8 })
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.dirs, (uri: string) => {
              Row({ space: 8 }) {
                Text(uri.length > 24 ? `…${uri.substring(uri.length - 24)}` : uri)
                  .fontSize(12)
                  .fontColor($r('app.color.color_text_primary'))
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                Button('移除')
                  .height(28)
                  .fontSize(12)
                  .padding({ left: 12, right: 12 })
                  .backgroundColor($r('app.color.color_cover_placeholder'))
                  .fontColor($r('app.color.color_text_primary'))
                  .borderRadius(14)
                  .onClick((): void => {
                    this.removeDir(uri);
                  })
              }
              .width('100%')
            }, (uri: string) => uri)
          }
          .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 260 })
        .scrollBar(BarState.Auto)
        .align(Alignment.Top)
      }
      Button('添加目录')
        .width('100%')
        .height(40)
        .backgroundColor($r('app.color.color_accent'))
        .fontColor(Color.White)
        .onClick((): void => {
          this.pickDirs();
        })
    }
    .width(300)
    .padding(24)
    .backgroundColor($r('app.color.color_surface_elevated'))
    .borderRadius(24)
    .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
    .onClick((): void => {
      // 卡片本体吃掉点击，避免冒泡到遮罩把弹窗关掉
    })
  }

  /** 授权目录管理遮罩层 */
  @Builder
  dirOverlay() {
    Column() {
      this.dirCard()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .position({ x: 0, y: 0 })
    .zIndex(30)
    .onClick((): void => {
      this.showDirSheet = false;
    })
  }

  /** 深度扫描确认弹窗卡片 */
  @Builder
  deepConfirmCard() {
    Column({ space: 16 }) {
      Text('深度扫描')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.color_text_primary'))
      Text('忽略缓存，重新读取全部文件的标签信息。曲库越大耗时越长。')
        .fontSize(14)
        .fontColor($r('app.color.color_text_secondary'))
        .textAlign(TextAlign.Center)
      Row({ space: 12 }) {
        Button('取消')
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.color_cover_placeholder'))
          .fontColor($r('app.color.color_text_primary'))
          .onClick((): void => {
            this.showDeepConfirm = false;
          })
        Button('开始扫描')
          .layoutWeight(1)
          .height(40)
          .backgroundColor($r('app.color.color_accent'))
          .fontColor(Color.White)
          .onClick((): void => {
            this.startScan(true);
          })
      }
      .width('100%')
    }
    .width(300)
    .padding(24)
    .backgroundColor($r('app.color.color_surface_elevated'))
    .borderRadius(24)
    .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
    .onClick((): void => {
      // 卡片本体吃掉点击，避免冒泡到遮罩把弹窗关掉
    })
  }

  /** 深度扫描确认遮罩层 */
  @Builder
  deepConfirmOverlay() {
    Column() {
      this.deepConfirmCard()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .position({ x: 0, y: 0 })
    .zIndex(30)
    .onClick((): void => {
      this.showDeepConfirm = false;
    })
  }

  /** 扫描进度/结果弹窗卡片 */
  @Builder
  scanPanelCard() {
    Column({ space: 12 }) {
      if (this.scanResultText.length === 0) {
        // 进行中：阶段 + 进度 + 当前文件 + 取消
        Row({ space: 10 }) {
          LoadingProgress()
            .width(20)
            .height(20)
            .color($r('app.color.color_accent'))
          Text(scanStepTitle(this.scanStep))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.color_text_primary'))
            .layoutWeight(1)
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
          Text(lastSegment(this.scanFile))
            .fontSize(12)
            .fontColor($r('app.color.color_text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }

        Button('取消扫描')
          .width('100%')
          .height(40)
          .backgroundColor($r('app.color.color_cover_placeholder'))
          .fontColor($r('app.color.color_text_primary'))
          .onClick((): void => {
            LibraryScanner.getShared().cancel();
          })
      } else {
        // 已结束：结果文案 + 完成
        Text(this.scanResultText)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.color_text_primary'))
          .textAlign(TextAlign.Center)
          .width('100%')
        Button('完成')
          .width('100%')
          .height(40)
          .backgroundColor($r('app.color.color_accent'))
          .fontColor(Color.White)
          .onClick((): void => {
            this.showScanPanel = false;
          })
      }
    }
    .width(300)
    .padding(24)
    .backgroundColor($r('app.color.color_surface_elevated'))
    .borderRadius(24)
    .shadow({ radius: 24, color: '#33000000', offsetY: 8 })
    .onClick((): void => {
      // 卡片本体吃掉点击，避免冒泡到遮罩把弹窗关掉
    })
  }

  /** 扫描遮罩层：结束后点遮罩也可关闭，进行中只允许取消 */
  @Builder
  scanOverlay() {
    Column() {
      this.scanPanelCard()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#66000000')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .position({ x: 0, y: 0 })
    .zIndex(30)
    .onClick((): void => {
      if (this.scanResultText.length > 0) {
        this.showScanPanel = false;
      }
    })
  }

  @Builder
  titleBar() {
    NavTitleBar({ title: '设置', onBack: (): void => {
      if (this.stack !== null) {
        this.stack.pop();
      }
    } })
  }

  build() {
    if (this.embedded) {
      Column() {
        this.body()
        if (this.showDirSheet) {
          this.dirOverlay()
        }
        if (this.showDeepConfirm) {
          this.deepConfirmOverlay()
        }
        if (this.showScanPanel) {
          this.scanOverlay()
        }
      }
      .width('100%')
      .height('100%')
    } else {
      NavDestination() {
        Stack({ alignContent: Alignment.Top }) {
          Column() {
            SettingsPage({ embedded: true, showTitle: false })
          }
          .width('100%')
          .height('100%')
        }
        .width('100%')
        .height('100%')
      }
      .title({ builder: (): void => {
        this.titleBar();
      }, height: NavTitleBar.barHeightVp() }, NavTitleBar.titleOptions())
      .hideBackButton(true)
      .onReady((ctx: NavDestinationContext): void => {
        this.stack = ctx.pathStack;
      })
    }
  }
}

@Builder
export function settingsPageBuilder(): void {
  SettingsPage();
}
