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

import { fileIo, fileShare } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { PreferencesManager, PrefStrSetKey } from './PreferencesManager';
import { publicPathOf } from './UriPath';

const LOG: Logger = new Logger('AuthDirs');

const PREF_KEY: PrefStrSetKey = PrefStrSetKey.AUTHORIZED_DIRS;

function readPolicy(uri: string): fileShare.PolicyInfo {
  const policy: fileShare.PolicyInfo = {
    uri: uri,
    operationMode: fileShare.OperationMode.READ_MODE
  };
  return policy;
}

/**
 * 已授权音乐目录管理（P1-02 持久化 / P1-03 多目录管理的基础）。
 * 选择器返回的 URI 仅临时权限，须 persistPermission 落策略、
 * 冷启动 activatePermission 恢复，否则杀进程后不可读。
 */
export class AuthorizedDirs {
  /** 授权目录上限（fileShare 策略上限） */
  static readonly MAX_DIRS: number = 500;

  /** 纯逻辑：去重追加合并；超上限返回 null（调用方提示） */
  static mergeUris(existing: string[], picked: string[]): string[] | null {
    const merged: string[] = existing.slice();
    for (const uri of picked) {
      if (merged.indexOf(uri) < 0) {
        merged.push(uri);
      }
    }
    return merged.length > AuthorizedDirs.MAX_DIRS ? null : merged;
  }

  /** 选择后调用：持久授权 + 记录到偏好（去重追加）；超上限返回 false */
  static async persistAndSave(uris: string[]): Promise<boolean> {
    if (uris.length === 0) {
      return true;
    }
    const existing: string[] = PreferencesManager.getStringSet(PREF_KEY);
    const merged: string[] | null = AuthorizedDirs.mergeUris(existing, uris);
    if (merged === null) {
      LOG.warn('authorized dirs over cap ' + AuthorizedDirs.MAX_DIRS);
      return false;
    }
    const policies: fileShare.PolicyInfo[] = uris.map(readPolicy);
    try {
      await fileShare.persistPermission(policies);
      PreferencesManager.setStringSet(PREF_KEY, merged);
      PreferencesManager.flush();
      LOG.info('persisted dirs, total=' + merged.length);
      return true;
    } catch (err) {
      LOG.error('persistPermission failed: ' + JSON.stringify(err as BusinessError));
      return false;
    }
  }

  /** 冷启动调用：恢复激活全部已授权目录并做可读性探测 */
  static async restore(): Promise<void> {
    const uris: string[] = PreferencesManager.getStringSet(PREF_KEY);
    if (uris.length === 0) {
      return;
    }
    // 仅 picker 授权路径走 fileShare 激活；沙箱本地路径无需授权策略
    const shareUris: string[] = uris.filter(
      (uri: string): boolean => uri.startsWith('file://docs'));
    const policies: fileShare.PolicyInfo[] = shareUris.map(readPolicy);
    try {
      await fileShare.activatePermission(policies);
      LOG.info('activated ' + shareUris.length + ' dirs');
    } catch (err) {
      LOG.error('activatePermission failed: ' + JSON.stringify(err as BusinessError));
    }
    for (const uri of uris) {
      AuthorizedDirs.probe(uri);
    }
  }

  /** 可读性探测：URI→公共路径后 stat + list（P1-04 遍历方案的存活检查） */
  static probe(uri: string): void {
    const path: string = publicPathOf(uri);
    try {
      const st: fileIo.Stat = fileIo.statSync(path);
      LOG.info('probe stat ok, isDir=' + st.isDirectory());
    } catch (err) {
      LOG.error('probe stat fail, code=' + (err as BusinessError).code);
    }
    try {
      const names: string[] = fileIo.listFileSync(path);
      LOG.info('probe list ok, entries=' + names.length);
    } catch (err) {
      LOG.error('probe list fail, code=' + (err as BusinessError).code);
    }
  }

  /**
   * 登记本地路径为扫描根（不走 fileShare 授权策略）。
   * 用于应用沙箱内的导入目录——沙箱路径无需持久授权。
   */
  static registerLocal(path: string): void {
    const current: string[] = PreferencesManager.getStringSet(PREF_KEY);
    if (current.indexOf(path) < 0) {
      current.push(path);
      PreferencesManager.setStringSet(PREF_KEY, current);
      PreferencesManager.flush();
      LOG.info('registered local scan root');
    }
  }

  /** 移除一个已授权目录（P1-03 使用） */
  static remove(uri: string): void {
    const current: string[] = PreferencesManager.getStringSet(PREF_KEY);
    const index: number = current.indexOf(uri);
    if (index >= 0) {
      current.splice(index, 1);
      PreferencesManager.setStringSet(PREF_KEY, current);
      PreferencesManager.flush();
    }
  }

  /** 当前已授权目录列表 */
  static list(): string[] {
    return PreferencesManager.getStringSet(PREF_KEY);
  }
}
