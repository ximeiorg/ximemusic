import { describe, expect, it } from '@ohos/hypium';
import { RecentlyAdded, RECENT_WINDOW_MS } from '../main/ets/model/RecentlyAdded';
import { Song } from '../main/ets/model/LibraryEntities';

function song(path: string, dateAdded: number | null): Song {
  const s: Song = new Song();
  s.path = path;
  s.title = path;
  s.dateAdded = dateAdded;
  return s;
}

export default function recentlyAddedTest() {
  describe('RecentlyAdded', () => {
    it('descending_order_and_window_boundary', 0, () => {
      const songs: Song[] = [
        song('/a.mp3', 100),
        song('/b.mp3', 300),
        song('/c.mp3', 200)
      ];
      const ra: RecentlyAdded = new RecentlyAdded(songs, 150);
      const list: Song[] = ra.songList;
      expect(list.length).assertEqual(2);
      expect(list[0].path).assertEqual('/b.mp3');
      expect(list[1].path).assertEqual('/c.mp3');
      // 边界值等于 minAddDate 时包含
      const ra2: RecentlyAdded = new RecentlyAdded(songs, 200);
      expect(ra2.songList.length).assertEqual(2);
      expect(ra2.songList[1].path).assertEqual('/c.mp3');
    });

    it('null_date_excluded_and_empty_input', 0, () => {
      const songs: Song[] = [song('/a.mp3', null), song('/b.mp3', 50)];
      const ra: RecentlyAdded = new RecentlyAdded(songs, 0);
      // minAddDate=0 时 null(-1) 仍被排除
      expect(ra.songList.length).assertEqual(1);
      const empty: RecentlyAdded = new RecentlyAdded([], 0);
      expect(empty.songList.length).assertEqual(0);
    });

    it('setter_refilters_without_resort', 0, () => {
      const songs: Song[] = [
        song('/a.mp3', 100),
        song('/b.mp3', 300),
        song('/c.mp3', 200),
        song('/d.mp3', 400)
      ];
      const ra: RecentlyAdded = new RecentlyAdded(songs, 0);
      expect(ra.songList.length).assertEqual(4);
      ra.minAddDate = 250;
      expect(ra.songList.length).assertEqual(2);
      expect(ra.songList[0].path).assertEqual('/d.mp3');
      expect(ra.minAddDate).assertEqual(250);
    });

    it('window_constant_is_14_days', 0, () => {
      expect(RECENT_WINDOW_MS).assertEqual(14 * 24 * 60 * 60 * 1000);
    });
  });
}
