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

import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { Album, Artist, Genre, Song } from '../model/LibraryEntities';

const LOG: Logger = new Logger('LibStore');

const DDL_SONGS: string = 'CREATE TABLE IF NOT EXISTS songs (' +
  'path TEXT PRIMARY KEY, title TEXT, artist TEXT, album TEXT, album_artist TEXT,' +
  ' genre TEXT, year INTEGER, track INTEGER, disc INTEGER, duration_ms INTEGER,' +
  ' mime TEXT, date_added INTEGER, date_modified INTEGER, composer TEXT,' +
  ' size INTEGER DEFAULT 0, natural_order INTEGER DEFAULT 0)';
const DDL_ALBUMS: string = 'CREATE TABLE IF NOT EXISTS albums (' +
  'id TEXT PRIMARY KEY, title TEXT, album_artist TEXT, year INTEGER,' +
  ' add_date INTEGER, modified_date INTEGER, song_count INTEGER)';
const DDL_ARTISTS: string =
  'CREATE TABLE IF NOT EXISTS artists (id TEXT PRIMARY KEY, name TEXT)';
const DDL_GENRES: string = 'CREATE TABLE IF NOT EXISTS genres (id TEXT PRIMARY KEY, name TEXT)';
const DDL_FOLDERS: string = 'CREATE TABLE IF NOT EXISTS folders (' +
  'path TEXT PRIMARY KEY, parent TEXT, name TEXT, album_id TEXT,' +
  ' add_date INTEGER, modified_date INTEGER)';
const DDL_FAVORITES: string = 'CREATE TABLE IF NOT EXISTS favorites (' +
  'path TEXT PRIMARY KEY, date_added INTEGER)';
const DDL_PLAY_STATS: string = 'CREATE TABLE IF NOT EXISTS play_stats (' +
  'path TEXT PRIMARY KEY, play_count INTEGER DEFAULT 0, last_played INTEGER DEFAULT 0)';
/** 逐次播放流水，用于活跃度热力图 */
const DDL_PLAY_EVENTS: string = 'CREATE TABLE IF NOT EXISTS play_events (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, path TEXT, day TEXT, played_at INTEGER)';

/**
 * 媒体库关系存储（P1-17）：songs/albums/artists/genres/folders 五表。
 * 写入走事务 + batchInsertWithConflictResolution(REPLACE)；
 * 播放列表表随 P5 播放列表功能落地。
 */
export class LibraryStore {
  private static store: relationalStore.RdbStore | null = null;

  static async open(context: common.UIAbilityContext): Promise<void> {
    if (LibraryStore.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'library.db',
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await store.executeSql(DDL_SONGS);
    await store.executeSql(DDL_ALBUMS);
    await store.executeSql(DDL_ARTISTS);
    await store.executeSql(DDL_GENRES);
    await store.executeSql(DDL_FOLDERS);
    await store.executeSql(DDL_FAVORITES);
    await store.executeSql(DDL_PLAY_STATS);
    await store.executeSql(DDL_PLAY_EVENTS);
    // 旧库升级：补 song_count 列（已存在时报错忽略）
    try {
      await store.executeSql('ALTER TABLE albums ADD COLUMN song_count INTEGER');
    } catch (err) {
      // 列已存在
    }
    try {
      await store.executeSql('ALTER TABLE songs ADD COLUMN size INTEGER DEFAULT 0');
    } catch (err) {
      // 列已存在
    }
    try {
      await store.executeSql('ALTER TABLE songs ADD COLUMN natural_order INTEGER DEFAULT 0');
    } catch (err) {
      // 列已存在
    }
    try {
      await store.executeSql('ALTER TABLE songs ADD COLUMN cover_path TEXT');
    } catch (err) {
      // 列已存在
    }
    LibraryStore.store = store;
    LOG.info('store opened');
  }

  private static async batch(table: string,
    rows: relationalStore.ValuesBucket[]): Promise<void> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null || rows.length === 0) {
      return;
    }
    // 实测：batchInsertWithConflictResolution 在本 SDK 报 14800000 不可用；
    // 改为「清空 + 普通批量写入」的全量重建语义（扫描管线每轮重写全表）
    try {
      await store.executeSql(`DELETE FROM ${table}`);
      await store.batchInsert(table, rows);
    } catch (err) {
      LOG.error('batch ' + table + ' fail, code=' + (err as BusinessError).code);
    }
  }

  static async saveSongs(songs: Song[]): Promise<void> {
    const rows: relationalStore.ValuesBucket[] = songs.map(songBucket);
    await LibraryStore.batch('songs', rows);
  }

  static async saveAlbums(albums: Album[]): Promise<void> {
    const rows: relationalStore.ValuesBucket[] = albums.map((a: Album) => {
      const b: relationalStore.ValuesBucket = {
        'id': a.id,
        'title': a.title,
        'album_artist': a.albumArtist ?? null,
        'year': a.year ?? null,
        'add_date': a.addDate ?? null,
        'modified_date': a.modifiedDate ?? null,
        'song_count': a.songs.length
      };
      return b;
    });
    await LibraryStore.batch('albums', rows);
  }

  static async saveArtists(artists: Artist[]): Promise<void> {
    const rows: relationalStore.ValuesBucket[] = artists.map((a: Artist) => {
      const b: relationalStore.ValuesBucket = {
        'id': a.id,
        'name': a.name
      };
      return b;
    });
    await LibraryStore.batch('artists', rows);
  }

  static async saveGenres(genres: Genre[]): Promise<void> {
    const rows: relationalStore.ValuesBucket[] = genres.map((g: Genre) => {
      const b: relationalStore.ValuesBucket = {
        'id': g.id,
        'name': g.name
      };
      return b;
    });
    await LibraryStore.batch('genres', rows);
  }

  static async count(table: string): Promise<number> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return -1;
    }
    const result: relationalStore.ResultSet =
      await store.querySql(`SELECT COUNT(*) AS c FROM ${table}`);
    let n: number = -1;
    if (result.goToFirstRow()) {
      n = result.getLong(0);
    }
    result.close();
    return n;
  }

  /** 库与收听统计 */
  static async stats(): Promise<LibraryStats> {
    const st: LibraryStats = new LibraryStats();
    st.songs = await LibraryStore.count('songs');
    st.albums = await LibraryStore.count('albums');
    st.artists = await LibraryStore.count('artists');
    st.favorites = await LibraryStore.count('favorites');
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return st;
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT IFNULL(SUM(p.play_count), 0),' +
      ' IFNULL(SUM(p.play_count * IFNULL(s.duration_ms, 0)), 0)' +
      ' FROM play_stats p LEFT JOIN songs s ON s.path = p.path');
    if (result.goToFirstRow()) {
      st.plays = result.getLong(0);
      st.listenedMs = result.getLong(1);
    }
    result.close();
    LOG.info(`stats songs=${st.songs} albums=${st.albums} artists=${st.artists} ` +
      `plays=${st.plays} fav=${st.favorites} ms=${st.listenedMs}`);
    return st;
  }

  // ---------------- P1-25 收藏 ----------------

  /** 收藏一首歌（重复收藏忽略） */
  static async addFavorite(path: string): Promise<void> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return;
    }
    const bucket: relationalStore.ValuesBucket = {
      'path': path,
      'date_added': Date.now()
    };
    try {
      await store.insert('favorites', bucket,
        relationalStore.ConflictResolution.ON_CONFLICT_IGNORE);
    } catch (err) {
      LOG.error('addFavorite fail, code=' + (err as BusinessError).code);
    }
  }

  /** 取消收藏 */
  static async removeFavorite(path: string): Promise<void> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return;
    }
    try {
      await store.executeSql('DELETE FROM favorites WHERE path = ?', [path]);
    } catch (err) {
      LOG.error('removeFavorite fail, code=' + (err as BusinessError).code);
    }
  }

  /** 收藏路径列表 */
  static async favoritePaths(): Promise<string[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet =
      await store.querySql('SELECT path FROM favorites ORDER BY date_added DESC');
    const paths: string[] = [];
    while (result.goToNextRow()) {
      paths.push(result.getString(0));
    }
    result.close();
    return paths;
  }

  /** 查询单曲是否已收藏 */
  static async isFavorite(path: string): Promise<boolean> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return false;
    }
    try {
      const result: relationalStore.ResultSet =
        await store.querySql('SELECT 1 FROM favorites WHERE path = ? LIMIT 1', [path]);
      const found: boolean = result.rowCount > 0;
      result.close();
      return found;
    } catch (err) {
      LOG.error('isFavorite fail, code=' + (err as BusinessError).code);
      return false;
    }
  }

  /** P3-33 按路径集合查询歌曲（播放列表详情） */
  static async querySongsByPaths(paths: string[]): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    const result: Song[] = [];
    if (store === null || paths.length === 0) {
      return result;
    }
    const holders: string[] = [];
    for (let i = 0; i < paths.length; i++) {
      holders.push('?');
    }
    const rs: relationalStore.ResultSet = await store.querySql(
      'SELECT path, title, artist, album, album_artist, genre, year, track, disc,' +
      ' duration_ms, mime, date_added, date_modified, composer, size, natural_order,' +
      ' cover_path' +
      ' FROM songs WHERE path IN (' + holders.join(',') + ')', paths);
    const byPath: Map<string, Song> = new Map<string, Song>();
    while (rs.goToNextRow()) {
      const song: Song = rowToSong(rs);
      byPath.set(song.path, song);
    }
    rs.close();
    // 按入参路径顺序返回（播放列表顺序由 position 决定，不能依赖行序）
    for (let i = 0; i < paths.length; i++) {
      const song: Song | undefined = byPath.get(paths[i]);
      if (song !== undefined) {
        result.push(song);
      }
    }
    return result;
  }

  /** P1-18 查询层 ---------------- */

  /** 歌曲分页查询 */
  static async querySongs(offset: number, limit: number): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT path, title, artist, album, album_artist, genre, year, track, disc,' +
      ' duration_ms, mime, date_added, date_modified, composer, size, natural_order,' +
      ' cover_path' +
      ' FROM songs' +
      ' ORDER BY path LIMIT ? OFFSET ?', [limit, offset]);
    const songs: Song[] = [];
    while (result.goToNextRow()) {
      songs.push(rowToSong(result));
    }
    result.close();
    return songs;
  }

  /** 歌曲搜索：标题/艺术家/专辑 模糊匹配 + 分页 */
  static async searchSongs(keyword: string, offset: number, limit: number): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const like: string = `%${keyword}%`;
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT path, title, artist, album, album_artist, genre, year, track, disc,' +
      ' duration_ms, mime, date_added, date_modified, composer, size, natural_order,' +
      ' cover_path' +
      ' FROM songs' +
      ' WHERE title LIKE ? OR artist LIKE ? OR album LIKE ?' +
      ' ORDER BY path LIMIT ? OFFSET ?', [like, like, like, limit, offset]);
    const songs: Song[] = [];
    while (result.goToNextRow()) {
      songs.push(rowToSong(result));
    }
    result.close();
    return songs;
  }

  /** 单曲详情 */
  static async songByPath(path: string): Promise<Song | null> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return null;
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT path, title, artist, album, album_artist, genre, year, track, disc,' +
      ' duration_ms, mime, date_added, date_modified, composer, size, natural_order FROM songs WHERE path = ?',
      [path]);
    let song: Song | null = null;
    if (result.goToFirstRow()) {
      song = rowToSong(result);
    }
    result.close();
    return song;
  }

  /** 按条件查歌（专辑/艺术家/流派/年份详情），orderKey 为排序列 */
  static async querySongsWhere(column: string, value: relationalStore.ValueType,
    offset: number, limit: number): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    // value 为 null 时匹配 IS NULL（日期页"未知年份"组等）
    const condition: string = value === null ? ` WHERE ${column} IS NULL` : ` WHERE ${column} = ?`;
    const args: relationalStore.ValueType[] =
      value === null ? [limit, offset] : [value, limit, offset];
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT path, title, artist, album, album_artist, genre, year, track, disc,' +
      ' duration_ms, mime, date_added, date_modified, composer, size, natural_order,' +
      ' cover_path' +
      ' FROM songs' +
      `${condition} ORDER BY path LIMIT ? OFFSET ?`, args);
    const songs: Song[] = [];
    while (result.goToNextRow()) {
      songs.push(rowToSong(result));
    }
    result.close();
    return songs;
  }

  /** 专辑分页（列表页卡片用） */
  static async queryAlbums(offset: number, limit: number): Promise<AlbumCard[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT id, title, album_artist, year, song_count,' +
      " IFNULL((SELECT s.cover_path FROM songs s WHERE s.album = albums.title AND s.cover_path IS NOT NULL LIMIT 1), '')" +
      ' FROM albums' +
      ' ORDER BY title LIMIT ? OFFSET ?', [limit, offset]);
    const cards: AlbumCard[] = [];
    while (result.goToNextRow()) {
      const card: AlbumCard = new AlbumCard();
      card.id = strOrEmpty(result, 0);
      card.title = strOrEmpty(result, 1);
      card.albumArtist = strOrNull(result, 2);
      card.year = longOrNull(result, 3);
      card.songCount = longOrZero(result, 4);
      card.coverPath = strOrEmpty(result, 5);
      cards.push(card);
    }
    result.close();
    return cards;
  }

  /** 年份去重列表（日期页用，降序） */
  static async queryYears(): Promise<number[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT DISTINCT year FROM songs WHERE year IS NOT NULL ORDER BY year DESC');
    const years: number[] = [];
    while (result.goToNextRow()) {
      years.push(result.getLong(0));
    }
    result.close();
    return years;
  }

  /** 专辑按指定列查询（详情页用，如 album_artist） */
  static async queryAlbumsWhere(column: string, value: relationalStore.ValueType,
    offset: number, limit: number): Promise<AlbumCard[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      `SELECT id, title, album_artist, year, song_count,` +
      ` IFNULL((SELECT s.cover_path FROM songs s WHERE s.album = albums.title AND s.cover_path IS NOT NULL LIMIT 1), '')` +
      ` FROM albums WHERE ${column} = ?` +
      ' ORDER BY title LIMIT ? OFFSET ?', [value, limit, offset]);
    const cards: AlbumCard[] = [];
    while (result.goToNextRow()) {
      const card: AlbumCard = new AlbumCard();
      card.id = strOrEmpty(result, 0);
      card.title = strOrEmpty(result, 1);
      card.albumArtist = strOrNull(result, 2);
      card.year = longOrNull(result, 3);
      card.songCount = longOrZero(result, 4);
      card.coverPath = strOrEmpty(result, 5);
      cards.push(card);
    }
    result.close();
    return cards;
  }

  /** 艺术家/流派分页（列表页用） */
  static async queryNames(table: string, offset: number, limit: number): Promise<string[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      `SELECT name FROM ${table} ORDER BY name LIMIT ? OFFSET ?`, [limit, offset]);
    const names: string[] = [];
    while (result.goToNextRow()) {
      names.push(result.getString(0));
    }
    result.close();
    return names;
  }

  /** 最近新增歌曲：按入库时间倒序 */
  static async recentSongs(limit: number): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT path, title, artist, album, album_artist, genre, year, track, disc,' +
      ' duration_ms, mime, date_added, date_modified, composer, size, natural_order,' +
      ' cover_path FROM songs ORDER BY IFNULL(date_added, 0) DESC, title LIMIT ?', [limit]);
    const songs: Song[] = [];
    while (result.goToNextRow()) {
      songs.push(rowToSong(result));
    }
    result.close();
    return songs;
  }

  /** 首页专辑卡：按标题排序，带封面路径（取专辑内任一首的封面） */
  static async homeAlbums(limit: number): Promise<AlbumBrief[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT a.title, IFNULL(a.album_artist, \'\'), IFNULL(a.song_count, 0),' +
      ' IFNULL((SELECT s.cover_path FROM songs s WHERE s.album = a.title LIMIT 1), \'\')' +
      ' FROM albums a ORDER BY a.title LIMIT ?', [limit]);
    const list: AlbumBrief[] = [];
    while (result.goToNextRow()) {
      const item: AlbumBrief = new AlbumBrief();
      item.title = strOrEmpty(result, 0);
      item.albumArtist = strOrEmpty(result, 1);
      item.songCount = longOrZero(result, 2);
      item.coverPath = strOrEmpty(result, 3);
      list.push(item);
    }
    result.close();
    return list;
  }

  /** 最近新增专辑：按入库时间倒序 */
  static async recentAlbums(limit: number): Promise<AlbumBrief[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT a.title, IFNULL(a.album_artist, \'\'), IFNULL(a.song_count, 0),' +
      ' IFNULL((SELECT s.cover_path FROM songs s WHERE s.album = a.title LIMIT 1), \'\')' +
      ' FROM albums a ORDER BY IFNULL(a.add_date, 0) DESC, a.title LIMIT ?', [limit]);
    const list: AlbumBrief[] = [];
    while (result.goToNextRow()) {
      const item: AlbumBrief = new AlbumBrief();
      item.title = strOrEmpty(result, 0);
      item.albumArtist = strOrEmpty(result, 1);
      item.songCount = longOrZero(result, 2);
      item.coverPath = strOrEmpty(result, 3);
      list.push(item);
    }
    result.close();
    return list;
  }

  /** 首页艺术家卡：按名称排序，带曲目数 */
  static async homeArtists(limit: number): Promise<ArtistBrief[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT a.name, IFNULL((SELECT COUNT(*) FROM songs s WHERE s.artist = a.name), 0)' +
      ' FROM artists a ORDER BY a.name LIMIT ?', [limit]);
    const list: ArtistBrief[] = [];
    while (result.goToNextRow()) {
      const item: ArtistBrief = new ArtistBrief();
      item.name = strOrEmpty(result, 0);
      item.songCount = longOrZero(result, 1);
      list.push(item);
    }
    result.close();
    return list;
  }

  /** 记录一次播放（播放次数 +1、更新最近播放时间） */
  static async recordPlay(path: string): Promise<void> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null || path.length === 0) {
      return;
    }
    const now: number = Date.now();
    try {
      const probe: relationalStore.ResultSet = await store.querySql(
        'SELECT COUNT(*) FROM play_stats WHERE path = ?', [path]);
      let exists: boolean = false;
      if (probe.goToFirstRow()) {
        exists = probe.getLong(0) > 0;
      }
      probe.close();
      if (exists) {
        await store.executeSql(
          'UPDATE play_stats SET play_count = play_count + 1, last_played = ? WHERE path = ?',
          [now, path]);
      } else {
        await store.executeSql(
          'INSERT INTO play_stats(path, play_count, last_played) VALUES(?, 1, ?)', [path, now]);
      }
      await store.executeSql(
        'INSERT INTO play_events(path, day, played_at) VALUES(?, ?, ?)',
        [path, LibraryStore.dayKey(new Date(now)), now]);
    } catch (err) {
      LOG.error('recordPlay fail, code=' + (err as BusinessError).code);
    }
  }

  /** 本地日期 → YYYY-MM-DD */
  static dayKey(date: Date): string {
    const month: string = `${date.getMonth() + 1}`.padStart(2, '0');
    const day: string = `${date.getDate()}`.padStart(2, '0');
    return `${date.getFullYear()}-${month}-${day}`;
  }

  /** 每日播放次数（从 startDay 起），键为 YYYY-MM-DD */
  static async activity(startDay: string): Promise<Map<string, number>> {
    const counts: Map<string, number> = new Map();
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return counts;
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT day, COUNT(*) FROM play_events WHERE day >= ? GROUP BY day', [startDay]);
    while (result.goToNextRow()) {
      counts.set(result.getString(0), result.getLong(1));
    }
    result.close();
    return counts;
  }

  /** 某天播放过的歌曲（同曲去重，按最近播放时间倒序） */
  static async songsOn(day: string): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT s.path, s.title, s.artist, s.album, s.album_artist, s.genre, s.year, s.track,' +
      ' s.disc, s.duration_ms, s.mime, s.date_added, s.date_modified, s.composer, s.size,' +
      ' s.natural_order, s.cover_path' +
      ' FROM play_events e JOIN songs s ON s.path = e.path WHERE e.day = ?' +
      ' GROUP BY s.path ORDER BY MAX(e.played_at) DESC', [day]);
    const songs: Song[] = [];
    while (result.goToNextRow()) {
      songs.push(rowToSong(result));
    }
    result.close();
    return songs;
  }

  /** 最常播放：按播放次数倒序 */
  static async topPlayed(limit: number): Promise<Song[]> {
    return LibraryStore.queryPlayed('ORDER BY p.play_count DESC, p.last_played DESC', limit);
  }

  /** 聆听记录：按最近播放时间倒序 */
  static async recentPlayed(limit: number): Promise<Song[]> {
    return LibraryStore.queryPlayed('ORDER BY p.last_played DESC', limit);
  }

  private static async queryPlayed(order: string, limit: number): Promise<Song[]> {
    const store: relationalStore.RdbStore | null = LibraryStore.store;
    if (store === null) {
      return [];
    }
    const result: relationalStore.ResultSet = await store.querySql(
      'SELECT s.path, s.title, s.artist, s.album, s.album_artist, s.genre, s.year, s.track,' +
      ' s.disc, s.duration_ms, s.mime, s.date_added, s.date_modified, s.composer, s.size,' +
      ' s.natural_order, s.cover_path' +
      ' FROM play_stats p JOIN songs s ON s.path = p.path ' + order + ' LIMIT ?', [limit]);
    const songs: Song[] = [];
    while (result.goToNextRow()) {
      songs.push(rowToSong(result));
    }
    result.close();
    return songs;
  }
}

/** 首页专辑卡（带封面路径） */
export class AlbumBrief {
  title: string = '';
  albumArtist: string = '';
  songCount: number = 0;
  coverPath: string = '';
}

/** 首页艺术家卡 */
export class ArtistBrief {
  name: string = '';
  songCount: number = 0;
}

/** 专辑列表卡片（列表页不携带全曲目） */
/** 我的页统计 */
export class LibraryStats {
  songs: number = 0;
  albums: number = 0;
  artists: number = 0;
  favorites: number = 0;
  plays: number = 0;
  listenedMs: number = 0;
}

export class AlbumCard {
  id: string = '';
  title: string = '';
  albumArtist: string | null = null;
  year: number | null = null;
  songCount: number = 0;
  /** 专辑封面路径（取专辑内任一首带封面的歌曲） */
  coverPath: string = '';
}

function strOrEmpty(result: relationalStore.ResultSet, index: number): string {
  return result.isColumnNull(index) ? '' : result.getString(index);
}

function strOrNull(result: relationalStore.ResultSet, index: number): string | null {
  return result.isColumnNull(index) ? null : result.getString(index);
}

function longOrNull(result: relationalStore.ResultSet, index: number): number | null {
  return result.isColumnNull(index) ? null : result.getLong(index);
}

function longOrZero(result: relationalStore.ResultSet, index: number): number {
  return result.isColumnNull(index) ? 0 : result.getLong(index);
}

function rowToSong(result: relationalStore.ResultSet): Song {
  const s: Song = new Song();
  s.path = strOrEmpty(result, 0);
  s.title = strOrEmpty(result, 1);
  s.artist = strOrNull(result, 2);
  s.album = strOrNull(result, 3);
  s.albumArtist = strOrNull(result, 4);
  s.genre = strOrNull(result, 5);
  s.year = longOrNull(result, 6);
  s.trackNumber = longOrNull(result, 7);
  s.discNumber = longOrNull(result, 8);
  s.durationMs = longOrNull(result, 9);
  s.mimeType = strOrNull(result, 10);
  s.dateAdded = longOrNull(result, 11);
  s.dateModified = longOrNull(result, 12);
  s.composer = strOrNull(result, 13);
  s.size = longOrNull(result, 14) ?? 0;
  s.naturalOrder = longOrNull(result, 15) ?? 0;
  s.coverPath = strOrNull(result, 16);
  return s;
}

function songBucket(s: Song): relationalStore.ValuesBucket {
  const b: relationalStore.ValuesBucket = {
    'path': s.path,
    'title': s.title,
    'artist': s.artist ?? null,
    'album': s.album ?? null,
    'album_artist': s.albumArtist ?? null,
    'genre': s.genre ?? null,
    'year': s.year ?? null,
    'track': s.trackNumber ?? null,
    'size': s.size,
    'natural_order': s.naturalOrder,
    'disc': s.discNumber ?? null,
    'duration_ms': s.durationMs ?? null,
    'mime': s.mimeType ?? null,
    'date_added': s.dateAdded ?? null,
    'date_modified': s.dateModified ?? null,
    'composer': s.composer ?? null,
    'cover_path': s.coverPath ?? null
  };
  return b;
}
