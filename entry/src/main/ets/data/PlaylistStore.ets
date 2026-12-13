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
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('PlaylistStore');

const DDL_PLAYLISTS: string = 'CREATE TABLE IF NOT EXISTS playlists (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL,' +
  ' created_at INTEGER, updated_at INTEGER)';
const DDL_ITEMS: string = 'CREATE TABLE IF NOT EXISTS playlist_items (' +
  'id INTEGER PRIMARY KEY AUTOINCREMENT, playlist_id INTEGER,' +
  ' path TEXT, position INTEGER)';

/** 播放列表摘要（列表页一行） */
export class PlaylistSummary {
  id: number = 0;
  name: string = '';
  count: number = 0;
  updatedAt: number = 0;
}

/**
 * 纯函数：把 list 中 from 位置的元素移动到 to 位置（P3-34 排序复用）。
 */
export function reorder<T>(list: T[], from: number, to: number): T[] {
  if (from < 0 || from >= list.length || to < 0 || to >= list.length) {
    return list.slice();
  }
  const result: T[] = list.slice();
  const moved: T = result.splice(from, 1)[0];
  result.splice(to, 0, moved);
  return result;
}

/**
 * 播放列表关系存储（P3-33）：独立库 playlists.db，
 * playlists + playlist_items 两表；与媒体库全量重建语义隔离，重扫描不受影响。
 */
export class PlaylistStore {
  private static store: relationalStore.RdbStore | null = null;

  static async open(context: common.UIAbilityContext): Promise<void> {
    if (PlaylistStore.store !== null) {
      return;
    }
    const config: relationalStore.StoreConfig = {
      name: 'playlists.db',
      securityLevel: relationalStore.SecurityLevel.S1
    };
    const store: relationalStore.RdbStore = await relationalStore.getRdbStore(context, config);
    await store.executeSql(DDL_PLAYLISTS);
    await store.executeSql(DDL_ITEMS);
    PlaylistStore.store = store;
  }

  /** 新建播放列表，返回 id */
  static async create(name: string): Promise<number> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return -1;
    }
    const now: number = Date.now();
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'created_at': now,
      'updated_at': now
    };
    const id: number = await store.insert('playlists', values);
    LOG.info(`created playlist ${id} ${name}`);
    return id;
  }

  static async rename(id: number, name: string): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const values: relationalStore.ValuesBucket = {
      'name': name,
      'updated_at': Date.now()
    };
    const predicates = new relationalStore.RdbPredicates('playlists');
    predicates.equalTo('id', id);
    await store.update(values, predicates);
  }

  /** 删除播放列表并级联删除条目 */
  static async remove(id: number): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const itemPredicates = new relationalStore.RdbPredicates('playlist_items');
    itemPredicates.equalTo('playlist_id', id);
    await store.delete(itemPredicates);
    const pred = new relationalStore.RdbPredicates('playlists');
    pred.equalTo('id', id);
    await store.delete(pred);
  }

  /** 列表页数据：按名称排序，附条目计数 */
  static async list(): Promise<PlaylistSummary[]> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    const result: PlaylistSummary[] = [];
    if (store === null) {
      return result;
    }
    const pred = new relationalStore.RdbPredicates('playlists');
    pred.orderByAsc('name');
    const rs = await store.query(pred, ['id', 'name', 'updated_at']);
    while (rs.goToNextRow()) {
      const item: PlaylistSummary = new PlaylistSummary();
      item.id = rs.getLong(rs.getColumnIndex('id'));
      item.name = rs.getString(rs.getColumnIndex('name'));
      item.updatedAt = rs.getLong(rs.getColumnIndex('updated_at'));
      const countPred = new relationalStore.RdbPredicates('playlist_items');
      countPred.equalTo('playlist_id', item.id);
      const countRs = await store.query(countPred, ['id']);
      item.count = countRs.rowCount;
      countRs.close();
      result.push(item);
    }
    rs.close();
    return result;
  }

  /** 追加歌曲路径，position 续接现有末尾 */
  static async addSongs(id: number, paths: string[]): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null || paths.length === 0) {
      return;
    }
    const start: number = await PlaylistStore.count(id);
    const values: relationalStore.ValuesBucket[] = [];
    for (let i = 0; i < paths.length; i++) {
      values.push({
        'playlist_id': id,
        'path': paths[i],
        'position': start + i
      });
    }
    await store.batchInsert('playlist_items', values);
    await PlaylistStore.touch(id);
  }

  /** 条目数 */
  static async count(id: number): Promise<number> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return 0;
    }
    const pred = new relationalStore.RdbPredicates('playlist_items');
    pred.equalTo('playlist_id', id);
    const rs = await store.query(pred, ['id']);
    const n: number = rs.rowCount;
    rs.close();
    return n;
  }

  /** 移除某首歌（全部条目） */
  static async removeSong(id: number, path: string): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const pred = new relationalStore.RdbPredicates('playlist_items');
    pred.equalTo('playlist_id', id);
    pred.and().equalTo('path', path);
    await store.delete(pred);
    await PlaylistStore.reposition(id);
    await PlaylistStore.touch(id);
  }

  static async clear(id: number): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const pred = new relationalStore.RdbPredicates('playlist_items');
    pred.equalTo('playlist_id', id);
    await store.delete(pred);
    await PlaylistStore.touch(id);
  }

  /** 按 position 排序的路径列表 */
  static async items(id: number): Promise<string[]> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    const result: string[] = [];
    if (store === null) {
      return result;
    }
    const pred = new relationalStore.RdbPredicates('playlist_items');
    pred.equalTo('playlist_id', id);
    pred.orderByAsc('position');
    const rs = await store.query(pred, ['path']);
    while (rs.goToNextRow()) {
      result.push(rs.getString(rs.getColumnIndex('path')));
    }
    rs.close();
    return result;
  }

  /** P3-36 从全部播放列表移除某路径（删除歌曲连带清理） */
  static async removePath(path: string): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const pred = new relationalStore.RdbPredicates('playlist_items');
    pred.equalTo('path', path);
    await store.delete(pred);
  }

  /** P3-34 应用编辑草稿：按给定路径顺序写 position（列表外的路径忽略） */
  static async applyOrder(id: number, paths: string[]): Promise<void> {
    LOG.info('applyOrder id=' + id + ' paths=' + paths.join('|'));
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    for (let i = 0; i < paths.length; i++) {
      const pred = new relationalStore.RdbPredicates('playlist_items');
      pred.equalTo('playlist_id', id);
      pred.equalTo('path', paths[i]);
      const values: relationalStore.ValuesBucket = { 'position': i };
      const n: number = await store.update(values, pred);
      LOG.info('applyOrder set pos=' + i + ' rows=' + n);
    }
    await PlaylistStore.touch(id);
  }

  /** 重排 position 为 0..n-1（排序/删除后调用） */
  static async reposition(id: number): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const pred = new relationalStore.RdbPredicates('playlist_items');
    pred.equalTo('playlist_id', id);
    pred.orderByAsc('position');
    const rs = await store.query(pred, ['id']);
    const ids: number[] = [];
    while (rs.goToNextRow()) {
      ids.push(rs.getLong(rs.getColumnIndex('id')));
    }
    rs.close();
    for (let i = 0; i < ids.length; i++) {
      const values: relationalStore.ValuesBucket = { 'position': i };
      const upd = new relationalStore.RdbPredicates('playlist_items');
      upd.equalTo('id', ids[i]);
      await store.update(values, upd);
    }
  }

  private static async touch(id: number): Promise<void> {
    const store: relationalStore.RdbStore | null = PlaylistStore.store;
    if (store === null) {
      return;
    }
    const values: relationalStore.ValuesBucket = { 'updated_at': Date.now() };
    const pred = new relationalStore.RdbPredicates('playlists');
    pred.equalTo('id', id);
    await store.update(values, pred);
  }
}