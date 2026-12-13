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

import { picker } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('DirPicker');

/** 目录选择系统能力：低版本设备 canIUse 为 false，降级为文件多选（D1） */
const FOLDER_SELECTION_CAPABILITY: string = 'SystemCapability.FileManagement.UserFileService.FolderSelection';

/** 降级文件多选的张数上限（与系统选择器一致） */
const FILE_MAX_SELECT: number = 500;

/**
 * 音乐目录选择（P1-01）。
 * D1 决策：优先 DocumentViewPicker FOLDER 模式（保留目录层级）；
 * 设备不支持目录选择能力时降级为 FILE 模式多选音频文件。
 * 文件类型过滤在扫描层（P1-05）做，选择器不限制后缀。
 */
export class DirectoryPicker {
  /**
   * 拉起选择器。返回用户选中的 URI 数组；取消时返回空数组。
   * @param context UIAbility 上下文（选择器页面需要）
   */
  static async pick(context: common.UIAbilityContext): Promise<string[]> {
    const folderMode: boolean = canIUse(FOLDER_SELECTION_CAPABILITY);
    LOG.info('folder selection capability: ' + folderMode);
    const options: picker.DocumentSelectOptions = {
      selectMode: folderMode ? picker.DocumentSelectMode.FOLDER : picker.DocumentSelectMode.FILE,
      maxSelectNumber: folderMode ? 1 : FILE_MAX_SELECT
    };
    try {
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await documentPicker.select(options);
      LOG.info('picked uris: ' + uris.length);
      return uris;
    } catch (err) {
      const e: BusinessError = err as BusinessError;
      // 用户取消或选择器异常均按取消处理，由调用方提示
      LOG.warn('select failed/cancelled, code=' + e.code + ', msg=' + e.message);
      return [];
    }
  }
}
