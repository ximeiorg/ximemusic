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

import { describe, it, expect } from '@ohos/hypium';
import {
  Album,
  Artist,
  FolderNode,
  Genre,
  Playlist,
  Song,
  YearGroup,
  albumIdOf,
  nameIdOf,
  songIdOf
} from '../main/ets/model/LibraryEntities';

export default function libraryEntitiesTest() {
  describe('libraryEntities', () => {
    it('songDefaultsAreEmpty', 0, () => {
      const song: Song = new Song();
      expect(song.path).assertEqual('');
      expect(song.title).assertEqual('');
      expect(song.artist).assertNull();
      expect(song.durationMs).assertNull();
    });

    it('songIdIsPath', 0, () => {
      expect(songIdOf('/music/a.mp3')).assertEqual('/music/a.mp3');
    });

    it('albumIdDistinguishesArtistCombination', 0, () => {
      const a: string = albumIdOf('Greatest', 'Queen');
      const b: string = albumIdOf('Greatest', 'Other');
      const c: string = albumIdOf('Greatest', null);
      expect(a === b).assertFalse();
      expect(a === c).assertFalse();
      expect(b === c).assertFalse();
      expect(albumIdOf('Greatest', 'Queen') === a).assertTrue();
    });

    it('nameIdHandlesNull', 0, () => {
      expect(nameIdOf('Rock')).assertEqual('Rock');
      expect(nameIdOf(null)).assertEqual('');
    });

    it('collectionsHoldSongsByReference', 0, () => {
      const song: Song = new Song();
      song.path = '/music/x.flac';
      const album: Album = new Album();
      album.songs.push(song);
      const artist: Artist = new Artist();
      artist.albums.push(album);
      const genre: Genre = new Genre();
      genre.songs.push(song);
      const year: YearGroup = new YearGroup();
      year.songs.push(song);
      const folder: FolderNode = new FolderNode();
      folder.songs.push(song);
      const playlist: Playlist = new Playlist();
      playlist.songPaths.push(song.path);
      expect(album.songs.length).assertEqual(1);
      expect(artist.albums.length).assertEqual(1);
      expect(genre.songs.length).assertEqual(1);
      expect(year.songs.length).assertEqual(1);
      expect(folder.songs.length).assertEqual(1);
      expect(playlist.songPaths.length).assertEqual(1);
      expect(folder.albumId).assertNull();
    });
  });
}
