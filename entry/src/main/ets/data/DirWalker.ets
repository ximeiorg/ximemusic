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

import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { hasNomedia, isHiddenName } from './ScanRules';

const LOG: Logger = new Logger('DirWalker');

/** 每处理多少个目录让出一次事件循环（大目录不阻塞 UI 的关键） */
const BATCH: number = 32;

/** 遍历控制句柄：外部置 cancelled 即中断 */
export class WalkHandle {
  cancelled: boolean = false;
}

/** 遍历进度统计 */
export interface WalkStats {
  dirs: number;
  files: number;
  skippedDirs: number;
}

function yieldToUi(): Promise<void> {
  return new Promise<void>((resolve: () => void) => {
    setTimeout(resolve, 0);
  });
}

/**
 * 递归遍历目录树，返回全部文件路径（公共路径形式）。
 * 分块让出事件循环保证 UI 不阻塞；句柄取消即时生效。
 * 不做任何过滤（音频白名单/隐藏文件/黑名单在后续功能点叠加）。
 */
export class DirWalker {
  static async walk(rootPath: string, handle: WalkHandle,
    onStats?: (stats: WalkStats) => void): Promise<string[]> {
    const files: string[] = [];
    const stats: WalkStats = { dirs: 0, files: 0, skippedDirs: 0 };
    const stack: string[] = [rootPath];
    let opsSinceYield: number = 0;
    while (stack.length > 0) {
      if (handle.cancelled) {
        LOG.info('walk cancelled at dirs=' + stats.dirs + ', files=' + stats.files);
        return files;
      }
      const dir: string = stack.pop() as string;
      let names: string[];
      try {
        names = fileIo.listFileSync(dir);
      } catch (err) {
        LOG.error('list fail, path=' + dir + ', code=' + (err as BusinessError).code);
        continue;
      }
      stats.dirs++;
      if (hasNomedia(names)) {
        // .nomedia 目录整棵跳过：不计入文件也不递归
        stats.skippedDirs++;
        opsSinceYield++;
        continue;
      }
      let entryCount: number = 0;
      for (const name of names) {
        entryCount++;
        // 条目级取消检查：超大目录也能及时中断
        if (entryCount % 64 === 0 && handle.cancelled) {
          LOG.info('walk cancelled at dirs=' + stats.dirs + ', files=' + stats.files);
          return files;
        }
        if (isHiddenName(name)) {
          continue;
        }
        const full: string = `${dir}/${name}`;
        let isDir: boolean = false;
        try {
          isDir = fileIo.statSync(full).isDirectory();
        } catch (err) {
          // 条目不可 stat 时跳过（并发删除等场景）
          continue;
        }
        if (isDir) {
          stack.push(full);
        } else {
          files.push(full);
          stats.files++;
        }
      }
      opsSinceYield++;
      if (opsSinceYield >= BATCH) {
        opsSinceYield = 0;
        if (onStats) {
          onStats(stats);
        }
        await yieldToUi();
      }
    }
    if (onStats) {
      onStats(stats);
    }
    LOG.info('walk done, dirs=' + stats.dirs + ', files=' + stats.files);
    return files;
  }
}
