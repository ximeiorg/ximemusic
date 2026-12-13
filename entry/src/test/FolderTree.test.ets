import { describe, expect, it } from '@ohos/hypium';
import { FileNode, buildFolderTree, buildShallowFolders, collectFolderPaths,
  ensureNode, folderRelPathOf } from '../main/ets/model/FolderTree';
import { Song } from '../main/ets/model/LibraryEntities';

function song(path: string, album: string | null, albumArtist: string | null): Song {
  const s: Song = new Song();
  s.path = path;
  s.title = path;
  s.album = album;
  s.albumArtist = albumArtist;
  return s;
}

export default function folderTreeTest() {
  describe('FolderTree', () => {
    it('relPath_nested_and_root', 0, () => {
      expect(folderRelPathOf('/music', '/music/a/b/c.mp3')).assertEqual('a/b');
      expect(folderRelPathOf('/music', '/music/c.mp3')).assertEqual('');
      expect(folderRelPathOf('/music', '/other/c.mp3')).assertEqual('');
    });

    it('ensureNode_creates_chain', 0, () => {
      const root: FileNode = new FileNode();
      const leaf: FileNode = ensureNode(root, 'a/b/c');
      expect(root.folderList.get('a') !== undefined).assertTrue();
      expect(leaf.folderName).assertEqual('c');
      expect(leaf.songs.length).assertEqual(0);
    });

    it('tree_albumId_single_vs_mixed', 0, () => {
      const songs: Song[] = [
        song('/music/alb1/t1.mp3', 'Alb1', 'A'),
        song('/music/alb1/t2.mp3', 'Alb1', 'A'),
        song('/music/alb2/t3.mp3', 'Alb2', 'B'),
        song('/music/alb2/t4.mp3', 'Alb2', 'B'),
        song('/music/alb2/t5.mp3', 'Alb3', 'B')
      ];
      const root: FileNode = buildFolderTree(songs, '/music');
      const alb1: FileNode = root.folderList.get('alb1') as FileNode;
      const alb2: FileNode = root.folderList.get('alb2') as FileNode;
      expect(alb1.songs.length).assertEqual(2);
      expect(alb1.albumId !== null).assertTrue();
      expect(alb2.songs.length).assertEqual(3);
      // 混入第二张专辑后置 null
      expect(alb2.albumId === null).assertTrue();
      // 节点 songList 顺序保持插入顺序
      expect(alb2.songs[0].title).assertEqual('/music/alb2/t3.mp3');
    });

    it('shallow_groups_by_parent_name', 0, () => {
      const songs: Song[] = [
        song('/music/x/a.mp3', 'A1', 'A'),
        song('/music/y/a.mp3', 'A2', 'A'),
        song('/music/b.mp3', null, null)
      ];
      const shallow: FileNode = buildShallowFolders(songs);
      expect(shallow.folderList.size).assertEqual(3);
      const x: FileNode = shallow.folderList.get('x') as FileNode;
      expect(x.songs.length).assertEqual(1);
    });

    it('collectFolderPaths_ancestors_sorted', 0, () => {
      const songs: Song[] = [
        song('/music/a/b/c.mp3', 'A', 'B'),
        song('/music/d.mp3', 'D', 'B')
      ];
      const paths: string[] = collectFolderPaths(songs, '/music');
      expect(paths[0]).assertEqual('/music');
      expect(paths.includes('/music/a')).assertTrue();
      expect(paths.includes('/music/a/b')).assertTrue();
      expect(paths.includes('/music/d')).assertFalse();
      expect(paths.length).assertEqual(3);
    });
  });
}
