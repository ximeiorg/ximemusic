import { describe, expect, it } from '@ohos/hypium';
import { matchQuery } from '../main/ets/model/SearchQuery';
import { Song } from '../main/ets/model/LibraryEntities';

function song(title: string, artist: string, album: string): Song {
  const s: Song = new Song();
  s.title = title;
  s.artist = artist;
  s.album = album;
  return s;
}

export default function searchQueryTest() {
  describe('SearchQuery', () => {
    it('matches_title_artist_album_case_insensitive', 0, () => {
      const s: Song = song('杭州', 'Li Zhi', 'iO');
      expect(matchQuery(s, '杭')).assertTrue();
      expect(matchQuery(s, 'LI')).assertTrue();
      expect(matchQuery(s, 'io')).assertTrue();
      expect(matchQuery(s, '无')).assertFalse();
    });

    it('empty_query_no_match', 0, () => {
      expect(matchQuery(song('a', 'b', 'c'), '')).assertFalse();
      expect(matchQuery(song('a', 'b', 'c'), '   ')).assertFalse();
    });
  });
}
