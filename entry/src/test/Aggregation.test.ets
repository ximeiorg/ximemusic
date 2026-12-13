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

import { describe, it, expect } from '@ohos/hypium';
import { Song } from '../main/ets/model/LibraryEntities';
import { aggregateAlbums, aggregateArtists, aggregateGenres, aggregateYears,
  findBestAlbumArtist } from '../main/ets/model/Aggregation';

function mkSong(path: string): Song {
  const s: Song = new Song();
  s.path = path;
  s.title = path;
  return s;
}

export default function aggregationTest() {
  describe('Aggregation', () => {
    it('bestAlbumArtist_tooManyKinds_null', 0, () => {
      const songs: Song[] = [mkSong('a'), mkSong('b'), mkSong('c')];
      songs[0].albumArtist = 'X';
      songs[1].albumArtist = 'Y';
      songs[2].albumArtist = 'Z';
      expect(findBestAlbumArtist(songs)).assertNull();
    });

    it('bestAlbumArtist_twoWithoutNull_null', 0, () => {
      const songs: Song[] = [mkSong('a'), mkSong('b')];
      songs[0].albumArtist = 'X';
      songs[1].albumArtist = 'Y';
      expect(findBestAlbumArtist(songs)).assertNull();
    });

    it('bestAlbumArtist_twoWithNull_taggedWins', 0, () => {
      const songs: Song[] = [mkSong('a'), mkSong('b')];
      songs[0].albumArtist = 'X';
      // songs[1].albumArtist 为 null
      expect(findBestAlbumArtist(songs)).assertEqual('X');
    });

    it('bestAlbumArtist_twoWithNull_nullWins_reject', 0, () => {
      const songs: Song[] = [mkSong('a'), mkSong('b'), mkSong('c')];
      songs[0].albumArtist = 'X';
      songs[1].albumArtist = 'X';
      // 3 首：X 两首、null 一首 → 有标签 >= 无标签 → 采用
      expect(findBestAlbumArtist(songs)).assertEqual('X');
      const songs2: Song[] = [mkSong('d'), mkSong('e'), mkSong('f')];
      songs2[0].albumArtist = 'X';
      songs2[1].albumArtist = null;
      songs2[2].albumArtist = null;
      // X 一首 < null 两首 → 放弃
      expect(findBestAlbumArtist(songs2)).assertNull();
    });

    it('bestAlbumArtist_allNull_artistMajority', 0, () => {
      const songs: Song[] = [mkSong('a'), mkSong('b'), mkSong('c'), mkSong('d'), mkSong('e')];
      songs[0].artist = 'A';
      songs[1].artist = 'A';
      songs[2].artist = 'A'; // 3/5 = 60% → 采用
      expect(findBestAlbumArtist(songs)).assertEqual('A');
      const songs2: Song[] = [mkSong('a'), mkSong('b'), mkSong('c')];
      songs2[0].artist = 'A'; // 1/3 < 60% → 放弃
      expect(findBestAlbumArtist(songs2)).assertNull();
    });

    it('bestAlbumArtist_empty_null', 0, () => {
      expect(findBestAlbumArtist([])).assertNull();
    });

    it('albums_aggregateFields', 0, () => {
      const s1: Song = mkSong('/m/1.mp3');
      s1.album = 'Alb';
      s1.albumArtist = 'AA';
      s1.year = 2001;
      s1.dateAdded = 300;
      s1.dateModified = 400;
      s1.discNumber = 1;
      s1.trackNumber = 2;
      const s2: Song = mkSong('/m/2.mp3');
      s2.album = 'Alb';
      s2.albumArtist = 'AA';
      s2.year = 2003;
      s2.dateAdded = 100;
      s2.dateModified = 900;
      s2.discNumber = 1;
      s2.trackNumber = 1;
      const albums = aggregateAlbums([s1, s2]);
      expect(albums.length).assertEqual(1);
      expect(albums[0].year).assertEqual(2003);
      expect(albums[0].addDate).assertEqual(100);
      expect(albums[0].modifiedDate).assertEqual(900);
      expect(albums[0].albumArtist).assertEqual('AA');
      // 碟曲目排序：track 1 在前
      expect(albums[0].songs[0].path).assertEqual('/m/2.mp3');
    });

    it('artists_backfillAlbumsAndDedup', 0, () => {
      const s1: Song = mkSong('/m/1.mp3');
      s1.album = 'Alb';
      s1.albumArtist = 'AA';
      s1.artist = 'AA';
      const s2: Song = mkSong('/m/2.mp3');
      s2.album = 'Alb';
      s2.albumArtist = 'AA';
      s2.artist = 'BB'; // 标签艺术家不同
      const s3: Song = mkSong('/m/3.mp3');
      s3.artist = 'CC'; // 无专辑
      const albums = aggregateAlbums([s1, s2]);
      const artists = aggregateArtists([s1, s2, s3], albums);
      const names: string[] = artists.map((a): string => a.name);
      expect(names.indexOf('AA')).assertLarger(-1);
      expect(names.indexOf('BB')).assertLarger(-1);
      expect(names.indexOf('CC')).assertLarger(-1);
      const aa = artists[names.indexOf('AA')];
      expect(aa.albums.length).assertEqual(1);
      // AA 同时有标签曲目与专辑曲目，去重后 = s1 + s2
      expect(aa.songs.length).assertEqual(2);
    });

    it('genres_skipNull', 0, () => {
      const s1: Song = mkSong('/m/1.mp3');
      s1.genre = 'Rock';
      const s2: Song = mkSong('/m/2.mp3');
      s2.genre = 'Rock';
      const s3: Song = mkSong('/m/3.mp3');
      // s3.genre 为 null
      const genres = aggregateGenres([s1, s2, s3]);
      expect(genres.length).assertEqual(1);
      expect(genres[0].songs.length).assertEqual(2);
    });

    it('years_nullGroup', 0, () => {
      const s1: Song = mkSong('/m/1.mp3');
      s1.year = 2020;
      const s2: Song = mkSong('/m/2.mp3');
      const groups = aggregateYears([s1, s2]);
      expect(groups.length).assertEqual(2);
      const nullGroup = groups[1];
      expect(nullGroup.year).assertNull();
      expect(nullGroup.name).assertEqual('');
    });
  });
}
