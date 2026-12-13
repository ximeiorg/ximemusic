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

import { hilog } from '@kit.PerformanceAnalysisKit';

/** 统一日志域（XIME 缩写变体），全应用共用 */
const DOMAIN: number = 0x0566;

/** 日志级别，与 hilog 级别一一对应 */
export enum LogLevel {
  DEBUG = 0,
  INFO = 1,
  WARN = 2,
  ERROR = 3
}

/** 全局最低输出级别，release 构建可调高以减少噪声 */
let minLevel: LogLevel = LogLevel.DEBUG;

export function setMinLogLevel(level: LogLevel): void {
  minLevel = level;
}

/**
 * 按模块输出的日志器。每个模块持有一个实例，tag 即模块名，
 * 便于 `hilog -T <模块名>` 过滤。
 */
export class Logger {
  private readonly moduleTag: string;

  constructor(moduleTag: string) {
    this.moduleTag = moduleTag;
  }

  private emit(level: LogLevel, message: string): void {
    if (level < minLevel) {
      return;
    }
    if (level === LogLevel.DEBUG) {
      hilog.debug(DOMAIN, this.moduleTag, '%{public}s', message);
    } else if (level === LogLevel.INFO) {
      hilog.info(DOMAIN, this.moduleTag, '%{public}s', message);
    } else if (level === LogLevel.WARN) {
      hilog.warn(DOMAIN, this.moduleTag, '%{public}s', message);
    } else {
      hilog.error(DOMAIN, this.moduleTag, '%{public}s', message);
    }
  }

  debug(message: string): void {
    this.emit(LogLevel.DEBUG, message);
  }

  info(message: string): void {
    this.emit(LogLevel.INFO, message);
  }

  warn(message: string): void {
    this.emit(LogLevel.WARN, message);
  }

  error(message: string): void {
    this.emit(LogLevel.ERROR, message);
  }
}
