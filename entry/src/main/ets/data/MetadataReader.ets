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
import { media } from '@kit.MediaKit';
import { image } from '@kit.ImageKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('MetaRead');

/**
 * 元数据提取结果（P1-09）。
 * 平台提取器提供的字段；year/trackNumber/discNumber 平台不给出，
 * 由 P1-10 自解析标签补充。
 */
export class ExtractedMeta {
  title: string | null = null;
  artist: string | null = null;
  album: string | null = null;
  albumArtist: string | null = null;
  genre: string | null = null;
  composer: string | null = null;
  durationMs: number | null = null;
  mimeType: string | null = null;
  dateTime: string | null = null;
}

/** 单文件元数据提取：fdSrc → fetchMetadata → 映射 */
export class MetadataReader {
  static async extract(path: string): Promise<ExtractedMeta | null> {
    let file: fileIo.File;
    try {
      file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    } catch (err) {
      LOG.error('open fail, code=' + (err as BusinessError).code);
      return null;
    }
    try {
      const extractor: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
      extractor.fdSrc = { fd: file.fd };
      const meta: media.AVMetadata = await extractor.fetchMetadata();
      await extractor.release();
      const out: ExtractedMeta = new ExtractedMeta();
      out.title = meta.title ?? null;
      out.artist = meta.artist ?? null;
      out.album = meta.album ?? null;
      out.albumArtist = meta.albumArtist ?? null;
      out.genre = meta.genre ?? null;
      out.composer = meta.composer ?? null;
      out.mimeType = meta.mimeType ?? null;
      out.dateTime = meta.dateTime ?? null;
      if (meta.duration !== undefined) {
        const d: number = Number(meta.duration);
        out.durationMs = Number.isNaN(d) ? null : d;
      }
      LOG.info('extract ok, mime=' + out.mimeType + ', dur=' + out.durationMs);
      return out;
    } catch (err) {
      LOG.error('fetchMetadata fail, code=' + (err as BusinessError).code);
      return null;
    } finally {
      fileIo.closeSync(file);
    }
  }

  /** 内嵌封面提取（P1-12）：失败返回 null，UI 侧回退默认图 */
  static async extractCover(path: string): Promise<image.PixelMap | null> {
    let file: fileIo.File;
    try {
      file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    } catch (err) {
      LOG.error('cover open fail, code=' + (err as BusinessError).code);
      return null;
    }
    try {
      const extractor: media.AVMetadataExtractor = await media.createAVMetadataExtractor();
      extractor.fdSrc = { fd: file.fd };
      const pm: image.PixelMap = await extractor.fetchAlbumCover();
      const info: image.ImageInfo = await pm.getImageInfo();
      LOG.info('cover ok, ' + info.size.width + 'x' + info.size.height);
      await extractor.release();
      return pm;
    } catch (err) {
      LOG.error('cover fail, code=' + (err as BusinessError).code);
      return null;
    } finally {
      fileIo.closeSync(file);
    }
  }
}
