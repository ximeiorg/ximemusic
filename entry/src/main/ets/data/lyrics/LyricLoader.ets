/*
 * Copyright (C) 2024 Akane Foundation
 *
 * This file is part of Xime Music (ported from Gramophone 1.1.2, GPL-3.0).
 *
 * Xime Music is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Xime Music is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../common/Logger';
import { Flags } from '../../common/Flags';
import { EventBus, Events } from '../../common/EventBus';
import { PreferencesManager, PrefBoolKey } from '../PreferencesManager';
import { SemanticLyrics } from './LyricModels';
import { decodeSylt, decodeUslt, SyltResult, syltToSyncedLyrics } from './EmbeddedLyrics';
import { EmbeddedTagInfo, readEmbeddedTags } from './EmbeddedTagReader';
import { LyricFormat, extensionOf, parseText, readSidecarText } from './LyricLocator';

const LOG: Logger = new Logger('LyricLoad');

/** 歌词文件查找优先级（P4-10） */
const SIDECAR_ORDER: LyricFormat[] = [LyricFormat.TTML, LyricFormat.SRT, LyricFormat.LRC];

/**
 * 歌词加载与缓存（P4-11）。
 * 查找顺序：同目录同名 .ttml → .srt → .lrc；其次容器内嵌标签。
 * 结果按路径缓存；加载完成后广播 LYRICS_CHANGED。
 */
export class LyricLoader {
  private static cache: Map<string, SemanticLyrics | null> = new Map<string, SemanticLyrics | null>();
  private static currentPath: string = '';

  static clear(): void {
    LyricLoader.cache.clear();
  }

  /** 同步读取缓存（UI 用） */
  static getCached(path: string): SemanticLyrics | null {
    const v = LyricLoader.cache.get(path);
    return v === undefined ? null : v;
  }

  static getCurrentPath(): string {
    return LyricLoader.currentPath;
  }

  /** 异步加载并解析（切歌后调用） */
  static async loadForPath(path: string): Promise<SemanticLyrics | null> {
    const trim = PreferencesManager.getBoolean(PrefBoolKey.TRIM_LYRICS);
    const result = LyricLoader.loadSync(path, trim);
    LyricLoader.cache.set(path, result);
    LyricLoader.currentPath = path;
    EventBus.emit(Events.LYRICS_CHANGED, path);
    return result;
  }

  /** 同步加载（单测/日志用）：不写缓存不广播 */
  static loadSync(path: string, trim: boolean): SemanticLyrics | null {
    // 1) 外部歌词文件
    const sidecar = LyricLoader.loadSidecar(path, trim);
    if (sidecar !== null) {
      return sidecar;
    }
    // 2) 容器内嵌标签
    return LyricLoader.loadEmbedded(path, trim);
  }

  private static loadSidecar(path: string, trim: boolean): SemanticLyrics | null {
    const slash = path.lastIndexOf('/');
    const base = slash === -1 ? path : path.substring(0, slash + 1);
    const name = slash === -1 ? path : path.substring(slash + 1);
    const dot = name.lastIndexOf('.');
    const stem = dot === -1 ? name : name.substring(0, dot);
    for (let i = 0; i < SIDECAR_ORDER.length; i++) {
      const ext = SIDECAR_ORDER[i];
      const candidate = base + stem + '.' + extensionOf(ext);
      const text = readSidecarText(candidate);
      if (text === null) {
        continue;
      }
      const parsed = parseText(text, ext, trim);
      if (parsed !== null) {
        return parsed;
      }
    }
    return null;
  }

  private static loadEmbedded(path: string, trim: boolean): SemanticLyrics | null {
    let info: EmbeddedTagInfo;
    try {
      info = readEmbeddedTags(path);
    } catch (err) {
      LOG.error('embedded read fail: ' + (err as BusinessError).code);
      return null;
    }
    const out: SemanticLyrics[] = [];
    info.tags.forEach((tag) => {
      if ((tag.id === 'SYLT' || tag.id === 'SLT') && tag.data !== null) {
        let sylt: SyltResult | null = null;
        try {
          sylt = decodeSylt(info.sampleRate, tag.data);
        } catch (err) {
          LOG.error('sylt decode fail');
        }
        if (sylt !== null && (sylt.contentType === 1 || sylt.contentType === 2)) {
          out.push(syltToSyncedLyrics(sylt, trim));
        }
        return;
      }
      let text = tag.text;
      if (text === null && tag.data !== null && (tag.id === 'USLT' || tag.id === 'ULT')) {
        const uslt = decodeUslt(tag.data);
        text = uslt !== null ? uslt.text : null;
      }
      if (text !== null) {
        const parsed = parseText(text, null, trim);
        if (parsed !== null) {
          out.push(parsed);
        }
      }
    });
    if (out.length === 0) {
      return null;
    }
    // 排序：逐字歌词 > 含翻译 > 其他
    out.sort((a: SemanticLyrics, b: SemanticLyrics) => score(b) - score(a));
    return out[0];
  }
}

function score(s: SemanticLyrics): number {
  if (!s.synced) {
    return -10;
  }
  let v = 0;
  s.lines.forEach((l) => {
    if (l.words !== null && v < 10) {
      v = 10;
    }
    if (l.isTranslated && v === 0) {
      v = 1;
    }
  });
  return v;
}