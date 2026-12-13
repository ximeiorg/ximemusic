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

import { Song, albumIdOf } from './LibraryEntities';

/**
 * 文件夹节点（对应安卓版 FileNode 语义）：
 * 子文件夹映射 + 直属歌曲列表 + 单一专辑 ID（混入多专辑时置 null）。
 */
export class FileNode {
  folderName: string = '';
  folderList: Map<string, FileNode> = new Map();
  songs: Song[] = [];
  albumId: string | null = null;

  addSong(song: Song, songAlbumId: string | null): void {
    if (this.albumId !== null && songAlbumId !== this.albumId) {
      this.albumId = null;
    } else if (this.albumId === null && this.songs.length === 0) {
      this.albumId = songAlbumId;
    }
    this.songs.push(song);
  }
}

/** 按相对路径（'a/b/c'）逐级确保节点存在，返回叶节点 */
export function ensureNode(root: FileNode, relPath: string): FileNode {
  const parts: string[] = relPath.split('/').filter((p: string): boolean => p.length > 0);
  let node: FileNode = root;
  for (const part of parts) {
    let child: FileNode | undefined = node.folderList.get(part);
    if (child === undefined) {
      child = new FileNode();
      child.folderName = part;
      node.folderList.set(part, child);
    }
    node = child;
  }
  return node;
}

/** 歌曲所在文件夹的相对路径（相对 root；歌曲直接在 root 下时为空串） */
export function folderRelPathOf(root: string, path: string): string {
  if (path.length <= root.length) {
    return '';
  }
  let rel: string = path.substring(root.length);
  while (rel.startsWith('/')) {
    rel = rel.substring(1);
  }
  const idx: number = rel.lastIndexOf('/');
  return idx >= 0 ? rel.substring(0, idx) : '';
}

/**
 * 构建完整文件夹树：每首歌挂到其所在目录节点；
 * 节点 albumId 遵循单专辑取该专辑 ID、混合置 null 的规则。
 */
export function buildFolderTree(songs: Song[], root: string): FileNode {
  const rootNode: FileNode = new FileNode();
  rootNode.folderName = 'root';
  for (const s of songs) {
    const node: FileNode = ensureNode(rootNode, folderRelPathOf(root, s.path));
    node.addSong(s, albumIdOf(s.album, s.albumArtist));
  }
  return rootNode;
}

/** 浅层目录表：按歌曲直接父目录名聚合（同名不同路径合并，对应安卓版 shallowFolder） */
export function buildShallowFolders(songs: Song[]): FileNode {
  const rootNode: FileNode = new FileNode();
  rootNode.folderName = 'shallow';
  for (const s of songs) {
    // 对应安卓版 parent.name：按歌曲直接父目录名聚合
    const idx: number = s.path.lastIndexOf('/');
    const parentEnd: number = idx;
    const parentStart: number = s.path.lastIndexOf('/', idx - 1);
    const name: string = parentStart >= 0 ? s.path.substring(parentStart + 1, parentEnd) : s.path;
    let node: FileNode | undefined = rootNode.folderList.get(name);
    if (node === undefined) {
      node = new FileNode();
      node.folderName = name;
      rootNode.folderList.set(name, node);
    }
    node.songs.push(s);
  }
  return rootNode;
}

/** 所有含歌目录的祖先路径集合（含自身），用于目录列表与白名单匹配 */
export function collectFolderPaths(songs: Song[], root: string): string[] {
  const set: Set<string> = new Set();
  set.add(root);
  for (const s of songs) {
    let rel: string = folderRelPathOf(root, s.path);
    const parts: string[] = rel.split('/').filter((p: string): boolean => p.length > 0);
    let acc: string = root;
    for (const part of parts) {
      acc = `${acc}/${part}`;
      set.add(acc);
    }
  }
  const result: string[] = [];
  set.forEach((v: string): void => {
    result.push(v);
  });
  result.sort();
  return result;
}
