import { describe, expect, it } from '@ohos/hypium';
import { groupByParent, FlatRow } from '../main/ets/ui/FileSystemTabPage';
import { Song } from '../main/ets/model/LibraryEntities';

function song(path: string, title: string): Song {
  const s: Song = new Song();
  s.path = path;
  s.title = title;
  return s;
}

export default function fileSystemTest() {
  describe('FileSystemGroup', () => {
    it('groups_by_parent_dir_sorted', 0, () => {
      const rows: FlatRow[] = groupByParent([
        song('/b/2.mp3', '2'),
        song('/a/1.mp3', '1'),
        song('/b/1.mp3', '1b')
      ]);
      // 头 + 曲交替：/a 组在前
      expect(rows[0].isHeader).assertTrue();
      expect(rows[0].text).assertEqual('/a');
      expect(rows[1].isHeader).assertFalse();
      expect(rows[2].isHeader).assertTrue();
      expect(rows[2].text).assertEqual('/b');
      expect(rows.length).assertEqual(5);
    });

    it('root_level_dir_marker', 0, () => {
      const rows: FlatRow[] = groupByParent([song('x.mp3', 'x')]);
      expect(rows[0].isHeader).assertTrue();
      expect(rows[0].text).assertEqual('/');
    });

    it('songs_sorted_within_dir', 0, () => {
      const rows: FlatRow[] = groupByParent([
        song('/d/b.mp3', 'b'),
        song('/d/a.mp3', 'a')
      ]);
      expect(rows[1].text).assertEqual('a');
      expect(rows[2].text).assertEqual('b');
    });
  });
}
