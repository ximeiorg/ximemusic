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
import { ScanProgress, ScanStep } from '../main/ets/data/ScanProgress';

export default function scanProgressTest() {
  describe('ScanProgress', () => {
    it('listenerNotified', 0, () => {
      const p: ScanProgress = new ScanProgress();
      let hits: number = 0;
      let lastStep: ScanStep = ScanStep.NOT_STARTED;
      let lastPct: number | null = null;
      const listener = (prog: ScanProgress): void => {
        hits++;
        lastStep = prog.step;
        lastPct = prog.percentage;
      };
      p.addListener(listener);
      p.set(ScanStep.DIR_SCAN, '/root', 40);
      p.set(ScanStep.TAG_PARSE, '/root/a.mp3', 70);
      p.set(ScanStep.DONE, null, null);
      expect(hits).assertEqual(3);
      expect(lastStep).assertEqual(ScanStep.DONE);
      expect(lastPct).assertNull();
    });

    it('removeListener', 0, () => {
      const p: ScanProgress = new ScanProgress();
      let hits: number = 0;
      const listener = (): void => {
        hits++;
      };
      p.addListener(listener);
      p.set(ScanStep.DIR_SCAN, null, 1);
      p.removeListener(listener);
      p.set(ScanStep.DONE, null, null);
      expect(hits).assertEqual(1);
    });

    it('resetAndCleanup', 0, () => {
      const p: ScanProgress = new ScanProgress();
      let hits: number = 0;
      const listener = (): void => {
        hits++;
      };
      p.addListener(listener);
      p.set(ScanStep.DATABASE, '/x', 90);
      p.reset();
      expect(p.step).assertEqual(ScanStep.NOT_STARTED);
      expect(p.path).assertNull();
      expect(p.percentage).assertNull();
      // reset 不通知
      expect(hits).assertEqual(1);
      p.cleanup();
      p.set(ScanStep.DONE, null, null);
      expect(hits).assertEqual(1);
    });
  });
}
