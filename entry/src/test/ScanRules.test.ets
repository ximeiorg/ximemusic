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
import { hasNomedia, isHiddenName, isPathInList, relPathOf, shouldSkipByDuration,
  shouldSkipByFolderList } from '../main/ets/data/ScanRules';

export default function scanRulesTest() {
  describe('ScanRules', () => {
    it('hidden_dotPrefix', 0, () => {
      expect(isHiddenName('.nomedia')).assertTrue();
      expect(isHiddenName('.hidden')).assertTrue();
      expect(isHiddenName('song.mp3')).assertFalse();
      expect(isHiddenName('My Song.mp3')).assertFalse();
      expect(isHiddenName('')).assertFalse();
    });

    it('nomedia_presenceInListing', 0, () => {
      expect(hasNomedia(['.nomedia', 'song.mp3'])).assertTrue();
      expect(hasNomedia(['song.mp3', 'album.flac'])).assertFalse();
      expect(hasNomedia([])).assertFalse();
      expect(hasNomedia(['nomedia.txt'])).assertFalse();
    });

    it('durationFilter_branches', 0, () => {
      // 时长未知/为 0 不误杀
      expect(shouldSkipByDuration(null, 5)).assertFalse();
      expect(shouldSkipByDuration(0, 5)).assertFalse();
      // 低于阈值剔除；等于/高于保留
      expect(shouldSkipByDuration(4999, 5)).assertTrue();
      expect(shouldSkipByDuration(5000, 5)).assertFalse();
      expect(shouldSkipByDuration(60000, 5)).assertFalse();
      // 阈值 0 时全保留
      expect(shouldSkipByDuration(1, 0)).assertFalse();
    });

    it('folderList_segmentPrefixMatch', 0, () => {
      const black: string[] = ['Ringtones', 'Android/media'];
      expect(isPathInList('Ringtones/x.mp3', black)).assertTrue();
      expect(isPathInList('Android/media/sub/x.mp3', black)).assertTrue();
      expect(isPathInList('MyRingtones/x.mp3', black)).assertFalse();
      expect(isPathInList('Android/x.mp3', black)).assertFalse();
      expect(isPathInList('keep/x.mp3', [])).assertFalse();
    });

    it('folderList_whiteWins_blackFallback', 0, () => {
      const black: string[] = ['Ringtones'];
      // 白名单非空：仅保留命中
      expect(shouldSkipByFolderList('Ringtones/x.mp3', black, ['keep'])).assertTrue();
      expect(shouldSkipByFolderList('keep/x.mp3', black, ['keep'])).assertFalse();
      // 白名单空：黑名单命中跳过
      expect(shouldSkipByFolderList('Ringtones/x.mp3', black, [])).assertTrue();
      expect(shouldSkipByFolderList('keep/x.mp3', black, [])).assertFalse();
      // 皆空不过滤
      expect(shouldSkipByFolderList('anything/x.mp3', [], [])).assertFalse();
    });

    it('relPathOf_stripsRoot', 0, () => {
      expect(relPathOf('/r', '/r/a/b.mp3')).assertEqual('a/b.mp3');
      expect(relPathOf('/r', '/other/x.mp3')).assertEqual('/other/x.mp3');
    });
  });
}
