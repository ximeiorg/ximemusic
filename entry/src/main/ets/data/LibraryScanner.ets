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

import { common } from '@kit.AbilityKit';
import { Logger } from '../common/Logger';
import { ScanController, ScanResult } from './ScanController';
import { ScanProgress, ScanProgressListener, ScanStep } from './ScanProgress';
import { WalkHandle } from './DirWalker';
import { StateKeys } from '../common/StateKeys';

const LOG: Logger = new Logger('LibScanner');

/**
 * 扫描执行单例：首页与设置页共用一个执行入口。
 * ScanController 负责干活，本类负责三件事：
 * 互斥（同一时刻只跑一轮）、取消句柄、进度状态镜像到 AppStorage，
 * 让任意页面的进度 UI（首页浮条 / 设置页弹窗）响应式渲染。
 */
export class LibraryScanner {
  /** 是否有一轮扫描正在执行 */
  private busy: boolean = false;
  /** 当前轮次的取消句柄 */
  private walkHandle: WalkHandle = new WalkHandle();
  /** 进度镜像：ScanProgress 通知 → AppStorage */
  private progressListener: ScanProgressListener = (progress: ScanProgress): void => {
    AppStorage.setOrCreate(StateKeys.SCAN_STEP, progress.step);
    AppStorage.setOrCreate(StateKeys.SCAN_PERCENT,
      progress.percentage !== null ? progress.percentage : 0);
    AppStorage.setOrCreate(StateKeys.SCAN_FILE, progress.path !== null ? progress.path : '');
  };

  private static sharedInstance: LibraryScanner = new LibraryScanner();

  static getShared(): LibraryScanner {
    return LibraryScanner.sharedInstance;
  }

  /** 是否有扫描正在进行 */
  isScanning(): boolean {
    return this.busy;
  }

  /**
   * 启动一轮扫描；已在扫描中时直接返回 null（互斥）。
   * 成功入库后由 ScanController 内部广播 LIBRARY_CHANGED，
   * 这里只管执行状态与进度镜像。
   */
  async scan(context: common.UIAbilityContext, deep: boolean): Promise<ScanResult | null> {
    if (this.busy) {
      LOG.info('scan skipped: already running');
      return null;
    }
    this.busy = true;
    this.walkHandle = new WalkHandle();
    AppStorage.setOrCreate(StateKeys.SCAN_RUNNING, true);
    AppStorage.setOrCreate(StateKeys.SCAN_CANCELLED, false);
    AppStorage.setOrCreate(StateKeys.SCAN_STEP, ScanStep.DIR_SCAN);
    AppStorage.setOrCreate(StateKeys.SCAN_PERCENT, 0);
    AppStorage.setOrCreate(StateKeys.SCAN_FILE, '');
    ScanProgress.getShared().addListener(this.progressListener);
    try {
      return await ScanController.scan(context, deep, this.walkHandle);
    } finally {
      ScanProgress.getShared().removeListener(this.progressListener);
      this.busy = false;
      AppStorage.setOrCreate(StateKeys.SCAN_RUNNING, false);
    }
  }

  /** 取消当前扫描（WalkHandle 协作式中断；空闲时无操作） */
  cancel(): void {
    if (!this.busy) {
      return;
    }
    this.walkHandle.cancelled = true;
    AppStorage.setOrCreate(StateKeys.SCAN_CANCELLED, true);
  }
}