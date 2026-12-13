/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2023/2025 The Gramophone authors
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

/**
 * 扫描进度状态机（P1-15，对齐安卓 SdScanner.SimpleProgress）。
 * 阶段：未开始→遍历目录→解析标签→入库→完成；监听器通知 + reset/cleanup。
 * 取消由 WalkHandle 承担（本模块只负责状态与通知）。纯逻辑，便于单测。
 */

/** 扫描阶段（顺序与移植计划一致） */
export enum ScanStep {
  NOT_STARTED = 0,
  DIR_SCAN = 1,
  TAG_PARSE = 2,
  DATABASE = 3,
  DONE = 4
}

export type ScanProgressListener = (progress: ScanProgress) => void;

export class ScanProgress {
  step: ScanStep = ScanStep.NOT_STARTED;
  path: string | null = null;
  percentage: number | null = null;
  private listeners: ScanProgressListener[] = [];

  set(step: ScanStep, path: string | null, percentage: number | null): void {
    this.step = step;
    this.path = path;
    this.percentage = percentage;
    for (const listener of this.listeners) {
      listener(this);
    }
  }

  addListener(listener: ScanProgressListener): void {
    this.listeners.push(listener);
  }

  removeListener(listener: ScanProgressListener): void {
    const index: number = this.listeners.indexOf(listener);
    if (index >= 0) {
      this.listeners.splice(index, 1);
    }
  }

  reset(): void {
    this.step = ScanStep.NOT_STARTED;
    this.path = null;
    this.percentage = null;
  }

  cleanup(): void {
    this.listeners = [];
  }

  /** 全局单例：扫描管线与 UI 监听共用 */
  private static sharedInstance: ScanProgress = new ScanProgress();

  static getShared(): ScanProgress {
    return ScanProgress.sharedInstance;
  }
}
