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
import { stripExtension } from './TrackInfer';
import { fileIo } from '@kit.CoreFileKit';
import { Logger } from '../common/Logger';
import { AuthorizedDirs } from './AuthorizedDirs';
import { DirWalker, WalkHandle } from './DirWalker';
import { publicPathOf } from './UriPath';
import { isAudioExtension } from './AudioExtensions';
import { relPathOf, shouldSkipByDuration, shouldSkipByFolderList } from './ScanRules';
import { compareNatural } from '../model/NaturalSort';
import { MetadataReader } from './MetadataReader';
import { parseTags } from './TagParser';
import { extractCoverBytes } from './CoverExtract';
import { CachedMeta, ScanCache, ScanCacheEntry } from './ScanCache';
import { ScanProgress, ScanStep } from './ScanProgress';
import { LibraryStore } from './LibraryStore';
import { PreferencesManager, PrefIntKey, PrefStrSetKey } from './PreferencesManager';
import { Album, Artist, Genre, Song } from '../model/LibraryEntities';
import { aggregateAlbums, aggregateArtists, aggregateGenres } from '../model/Aggregation';
import { EventBus } from '../common/EventBus';
import { Events } from '../common/EventBus';

/** 库变更事件载荷（P1-29） */
export class LibraryChangedPayload {
  songCount: number = 0;
  fileCount: number = 0;
  deep: boolean = false;
}

const LOG: Logger = new Logger('ScanCtl');

/** 标签解析的头部读取上限（超大文件只读头部，避免整文件进内存） */
const TAG_READ_CAP: number = 16 * 1024 * 1024;

/** 一轮扫描的结果汇总 */
export class ScanResult {
  files: number = 0;
  audio: number = 0;
  cacheHits: number = 0;
  parseCount: number = 0;
  saved: number = 0;
  cancelled: boolean = false;
  elapsedMs: number = 0;
}

/**
 * 扫描管线（P1-04/05/07/08/09/10/11/14/16/17/29 串联）：
 * 目录遍历 → 元数据提取（快刷走缓存、深扫强制重解析）→ 过滤 → 聚合 → 入库 → 广播变更。
 */
export class ScanController {
  static async scan(context: common.UIAbilityContext, deep: boolean,
    handle: WalkHandle | null, roots: string[] | null = null): Promise<ScanResult> {
    const result: ScanResult = new ScanResult();
    const t0: number = Date.now();
    const walk: WalkHandle = handle !== null ? handle : new WalkHandle();
    const progress: ScanProgress = ScanProgress.getShared();
    progress.reset();
    progress.set(ScanStep.DIR_SCAN, null, null);
    const uris: string[] = roots !== null ? roots : AuthorizedDirs.list().map(publicPathOf);
    LOG.info('scan roots: ' + uris.join(' | '));
    const files: string[] = [];
    for (const root of uris) {
      const walked: string[] = await DirWalker.walk(root, walk);
      for (const f of walked) {
        if (isAudioExtension(f)) {
          files.push(f);
        }
      }
      if (walk.cancelled) {
        break;
      }
    }
    result.files = files.length;
    result.audio = files.length;
    if (walk.cancelled) {
      result.cancelled = true;
      result.elapsedMs = Date.now() - t0;
      LOG.info('scan cancelled after walk, files=' + files.length);
      return result;
    }
    progress.set(ScanStep.TAG_PARSE, null, null);
    const blackList: string[] = PreferencesManager.getStringSet(PrefStrSetKey.FOLDER_FILTER);
    const allowList: string[] = PreferencesManager.getStringSet(PrefStrSetKey.FOLDER_ALLOW);
    const minSeconds: number = PreferencesManager.getInt(PrefIntKey.MEDIASTORE_FILTER);
    const songs: Song[] = [];
    let processed: number = 0;
    for (const path of files) {
      if (walk.cancelled) {
        result.cancelled = true;
        break;
      }
      const stat = fileIo.statSync(path);
      // Stat 时间戳为秒，统一转毫秒
      const mtimeMs: number = stat.mtime * 1000;
      const size: number = stat.size;
      let cached: ScanCacheEntry | null = deep ? null : ScanCache.lookup(path, mtimeMs, size);
      let meta: CachedMeta;
      if (cached !== null) {
        result.cacheHits++;
        meta = cached.meta;
      } else {
        const extracted = await MetadataReader.extract(path);
        if (extracted === null) {
          LOG.info('skip unparseable: ' + path);
          continue;
        }
        const bytes: Uint8Array = readHeadBytes(path, size);
        const tags = parseTags(bytes);
        meta = new CachedMeta();
        meta.title = extracted.title;
        meta.artist = extracted.artist;
        meta.album = extracted.album;
        meta.albumArtist = extracted.albumArtist;
        meta.genre = extracted.genre;
        meta.composer = extracted.composer;
        meta.durationMs = extracted.durationMs;
        meta.mimeType = extracted.mimeType;
        meta.dateTime = extracted.dateTime;
        meta.trackNumber = tags.trackNumber;
        meta.discNumber = tags.discNumber;
        meta.year = tags.year;
        meta.releaseDate = tags.releaseDate;
        meta.hasCover = tags.hasCover;
        if (tags.hasCover) {
          meta.coverPath = writeCoverFile(context, path, size);
        }
        result.parseCount++;
        ScanCache.put(path, mtimeMs, size, meta);
      }
      processed++;
      if (shouldSkipByDuration(meta.durationMs, minSeconds)) {
        continue;
      }
      const rel = relPathOf(uris.length > 0 ? uris[0] : '', path);
      if (shouldSkipByFolderList(rel, blackList, allowList)) {
        continue;
      }
      const song: Song = new Song();
      song.path = path;
      song.size = size;
      song.title = meta.title !== null && meta.title.length > 0
        ? meta.title : fileNameOf(path);
      song.artist = meta.artist;
      song.album = meta.album;
      song.albumArtist = meta.albumArtist;
      song.genre = meta.genre;
      song.year = meta.year;
      song.trackNumber = meta.trackNumber;
      song.discNumber = meta.discNumber;
      song.durationMs = meta.durationMs;
      song.mimeType = meta.mimeType;
      song.composer = meta.composer;
      song.coverPath = meta.coverPath;
      song.dateModified = mtimeMs;
      // 无出生时间字段，用元数据变更时间近似加入时间
      song.dateAdded = stat.ctime > 0 ? stat.ctime * 1000 : mtimeMs;
      songs.push(song);
      progress.set(ScanStep.TAG_PARSE, path,
        files.length === 0 ? 100 : Math.floor(processed * 100 / files.length));
    }
    if (result.cancelled) {
      result.elapsedMs = Date.now() - t0;
      LOG.info('scan cancelled in tag parse, songs=' + songs.length);
      return result;
    }
    progress.set(ScanStep.DATABASE, null, null);
    const albums: Album[] = aggregateAlbums(songs);
    const artists: Artist[] = aggregateArtists(songs, albums);
    const genres: Genre[] = aggregateGenres(songs);
    // 自然序序号：按路径自然排序后赋号（P3-05 排序 NaturalOrder 用）
    songs.sort((a: Song, b: Song): number => compareNatural(a.path, b.path));
    for (let i: number = 0; i < songs.length; i++) {
      songs[i].naturalOrder = i;
    }
    await LibraryStore.saveSongs(songs);
    await LibraryStore.saveAlbums(albums);
    await LibraryStore.saveArtists(artists);
    await LibraryStore.saveGenres(genres);
    result.saved = songs.length;
    progress.set(ScanStep.DONE, null, 100);
    result.elapsedMs = Date.now() - t0;
    const payload: LibraryChangedPayload = new LibraryChangedPayload();
    payload.songCount = songs.length;
    payload.fileCount = result.files;
    payload.deep = deep;
    EventBus.emit(Events.LIBRARY_CHANGED, payload);
    LOG.info('scan done deep=' + deep + ' files=' + result.files + ' hits=' + result.cacheHits +
      ' parsed=' + result.parseCount + ' saved=' + result.saved +
      ' elapsed=' + result.elapsedMs + 'ms');
    return result;
  }
}

/** P3-22 封面读取上限（8MB） */
const COVER_READ_CAP: number = 8 * 1024 * 1024;

/** 简易路径哈希（封面文件名用） */
function pathHash(path: string): string {
  let h: number = 5381;
  for (let i = 0; i < path.length; i++) {
    h = ((h << 5) + h + path.charCodeAt(i)) >>> 0;
  }
  return h.toString(16);
}

/** P3-22 提取内嵌封面并落盘到 covers/ 目录 */
function writeCoverFile(context: common.UIAbilityContext, path: string,
  size: number): string | null {
  try {
    const f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    const len: number = Math.min(size, COVER_READ_CAP);
    const buf: ArrayBuffer = new ArrayBuffer(len);
    const read: number = fileIo.readSync(f.fd, buf);
    fileIo.closeSync(f);
    const blob = extractCoverBytes(path, new Uint8Array(buf, 0, read));
    if (blob === null || blob.bytes.length === 0) {
      return null;
    }
    const dir: string = context.filesDir + '/covers';
    if (!fileIo.accessSync(dir)) {
      fileIo.mkdirSync(dir, true);
    }
    // 扩展名按 mime 给（Image 组件按扩展名嗅探解码）
    const ext: string = blob.mime.includes('png') ? '.png' : '.jpg';
    const target: string = `${dir}/${pathHash(path)}${ext}`;
    const out = fileIo.openSync(target,
      fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC);
    // 按视图精确拷贝写入（子视图的 .buffer 会带前置多余字节，导致文件头损坏）
    fileIo.writeSync(out.fd, blob.bytes.slice().buffer as ArrayBuffer);
    fileIo.closeSync(out);
    return target;
  } catch (err) {
    LOG.error('cover write fail: ' + (err as BusinessError).code);
    return null;
  }
}

function readHeadBytes(path: string, size: number): Uint8Array {
  const f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
  const len: number = Math.min(size, TAG_READ_CAP);
  const buf: ArrayBuffer = new ArrayBuffer(len);
  const read: number = fileIo.readSync(f.fd, buf);
  fileIo.closeSync(f);
  return new Uint8Array(buf, 0, read);
}

function fileNameOf(path: string): string {
  const idx: number = path.lastIndexOf('/');
  const name: string = idx >= 0 ? path.substring(idx + 1) : path;
  // 标题不展示音频文件后缀
  return stripExtension(name);
}
