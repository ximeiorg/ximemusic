import { describe, expect, it } from '@ohos/hypium';
import { Sorter, SortType, SortSource, inverseSortType } from '../main/ets/model/Sorter';

class Item {
  name: string;
  title: string | null;
  artist: string | null;
  albumTitle: string | null;
  albumArtist: string | null;
  albumYear: number | null;
  size: number;
  albumSize: number;
  addDate: number;
  releaseDate: number;
  modifiedDate: number;
  filePath: string;
  discTrack: number;
  natural: number;

  constructor(name: string) {
    this.name = name;
    this.title = null;
    this.artist = null;
    this.albumTitle = null;
    this.albumArtist = null;
    this.albumYear = null;
    this.size = 0;
    this.albumSize = 0;
    this.addDate = 0;
    this.releaseDate = 0;
    this.modifiedDate = 0;
    this.filePath = name;
    this.discTrack = 0;
    this.natural = 0;
  }
}

class TestSource implements SortSource<Item> {
  getTitle(i: Item): string | null {
    return i.title;
  }

  getArtist(i: Item): string | null {
    return i.artist;
  }

  getAlbumTitle(i: Item): string | null {
    return i.albumTitle;
  }

  getAlbumArtist(i: Item): string | null {
    return i.albumArtist;
  }

  getAlbumYear(i: Item): number | null {
    return i.albumYear;
  }

  getSize(i: Item): number {
    return i.size;
  }

  getAlbumSize(i: Item): number {
    return i.albumSize;
  }

  getAddDate(i: Item): number {
    return i.addDate;
  }

  getReleaseDate(i: Item): number {
    return i.releaseDate;
  }

  getModifiedDate(i: Item): number {
    return i.modifiedDate;
  }

  getFilePath(i: Item): string {
    return i.filePath;
  }

  getDiscAndTrack(i: Item): number {
    return i.discTrack;
  }

  getNaturalOrder(i: Item): number {
    return i.natural;
  }
}

const source: TestSource = new TestSource();
export default function sorterTest() {
  describe('Sorter', () => {
    it('title_natural_order', 0, () => {
      const a: Item = new Item('a');
      a.title = 'track 10';
      const b: Item = new Item('b');
      b.title = 'track 2';
      const asc: Item[] = Sorter.sort([a, b], SortType.ByTitleAscending, source);
      expect(asc[0].name).assertEqual('b');
      const desc: Item[] = Sorter.sort([a, b], SortType.ByTitleDescending, source);
      expect(desc[0].name).assertEqual('a');
    });

    it('artist_tie_falls_back_to_title', 0, () => {
      const a: Item = new Item('a');
      a.artist = 'Same';
      a.title = 'z';
      const b: Item = new Item('b');
      b.artist = 'Same';
      b.title = 'a';
      const asc: Item[] = Sorter.sort([a, b], SortType.ByArtistAscending, source);
      expect(asc[0].name).assertEqual('b');
      const desc: Item[] = Sorter.sort([a, b], SortType.ByArtistDescending, source);
      expect(desc[0].name).assertEqual('a');
    });

    it('album_title_tie_falls_back_to_disc_track', 0, () => {
      const a: Item = new Item('a');
      a.albumTitle = 'Alb';
      a.discTrack = 20;
      const b: Item = new Item('b');
      b.albumTitle = 'Alb';
      b.discTrack = 10;
      const sorted: Item[] = Sorter.sort([a, b], SortType.ByAlbumTitleAscending, source);
      expect(sorted[0].name).assertEqual('b');
    });

    it('album_year_null_last_desc_and_tie_title', 0, () => {
      const a: Item = new Item('a');
      a.albumYear = null;
      a.title = 'm';
      const b: Item = new Item('b');
      b.albumYear = 2020;
      b.title = 'n';
      const desc: Item[] = Sorter.sort([a, b], SortType.ByAlbumYearDescending, source);
      expect(desc[0].name).assertEqual('b');
      expect(desc[1].name).assertEqual('a');
      const c: Item = new Item('c');
      c.albumYear = 2020;
      c.title = 'x';
      const d: Item = new Item('d');
      d.albumYear = 2020;
      d.title = 'y';
      // 安卓语义：年份升序的级联回退为标题降序
      const asc: Item[] = Sorter.sort([d, c], SortType.ByAlbumYearAscending, source);
      expect(asc[0].name).assertEqual('d');
    });

    it('none_keeps_order_and_inverse_roundtrip', 0, () => {
      const a: Item = new Item('a');
      const b: Item = new Item('b');
      const none: Item[] = Sorter.sort([b, a], SortType.None, source);
      expect(none[0].name).assertEqual('b');
      expect(inverseSortType(SortType.ByTitleAscending)).assertEqual(SortType.ByTitleDescending);
      expect(inverseSortType(SortType.ByTitleDescending)).assertEqual(SortType.ByTitleAscending);
      expect(inverseSortType(SortType.None) === null).assertTrue();
    });
  });
}
