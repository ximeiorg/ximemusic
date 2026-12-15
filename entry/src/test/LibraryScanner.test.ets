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
import { LibraryScanner } from '../main/ets/data/LibraryScanner';
import { ScanStep, scanStepTitle, lastSegment } from '../main/ets/data/ScanProgress';
import { StateKeys } from '../main/ets/common/StateKeys';

export default function libraryScannerTest() {
  describe('LibraryScanner', () => {
    it('cancelWhenIdleIsNoop', 0, () => {
      AppStorage.setOrCreate(StateKeys.SCAN_RUNNING, false);
      AppStorage.setOrCreate(StateKeys.SCAN_CANCELLED, false);
      LibraryScanner.getShared().cancel();
      expect(AppStorage.get<boolean>(StateKeys.SCAN_CANCELLED)).assertEqual(false);
      expect(LibraryScanner.getShared().isScanning()).assertEqual(false);
    });

    it('scanStepTitle', 0, () => {
      expect(scanStepTitle(ScanStep.DIR_SCAN)).assertEqual('正在查找音乐文件…');
      expect(scanStepTitle(ScanStep.TAG_PARSE)).assertEqual('正在读取歌曲信息…');
      expect(scanStepTitle(ScanStep.DATABASE)).assertEqual('正在写入媒体库…');
      expect(scanStepTitle(ScanStep.DONE)).assertEqual('正在扫描音乐…');
      expect(scanStepTitle(ScanStep.NOT_STARTED)).assertEqual('正在扫描音乐…');
    });

    it('lastSegment', 0, () => {
      expect(lastSegment('/music/a/b/song.mp3')).assertEqual('song.mp3');
      expect(lastSegment('song.flac')).assertEqual('song.flac');
    });
  });
}