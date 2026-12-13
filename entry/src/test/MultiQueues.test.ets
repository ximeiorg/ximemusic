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
import { MultiQueueBoard, pinExpired, PIN_TTL_MS } from '../main/ets/playback/MultiQueues';

export default function multiQueuesTest(): void {
  describe('MultiQueues', () => {
    it('pinExpired_ttl_boundary', 0, () => {
      expect(pinExpired(0, 100)).assertFalse();
      expect(pinExpired(1000, 1000 + PIN_TTL_MS - 1)).assertFalse();
      expect(pinExpired(1000, 1000 + PIN_TTL_MS)).assertTrue();
    });

    it('board_create_switch_remove_rules', 0, () => {
      const board: MultiQueueBoard = new MultiQueueBoard();
      const a = board.ensureDefault();
      expect(board.slots.length).assertEqual(1);
      const b = board.create();
      expect(board.activeId).assertEqual(b.id);
      expect(board.switchTo(a.id)).assertTrue();
      // 活动队列不可删
      expect(board.remove(a.id)).assertFalse();
      // 非活动队列可删
      expect(board.remove(b.id)).assertTrue();
      expect(board.slots.length).assertEqual(1);
      // 不存在 id 切换失败
      expect(board.switchTo(999)).assertFalse();
    });

    it('board_pin_blocks_remove_and_sweep_expires', 0, () => {
      const board: MultiQueueBoard = new MultiQueueBoard();
      const a = board.ensureDefault();
      const b = board.create();
      board.switchTo(a.id);
      board.togglePin(b.id, 1000);
      // 置顶队列不可删
      expect(board.remove(b.id)).assertFalse();
      // 过期后取消置顶并可删
      board.sweepExpiredPins(1000 + PIN_TTL_MS);
      const slot = board.find(b.id);
      expect(slot !== undefined && slot.pinnedAt === 0).assertTrue();
      expect(board.remove(b.id)).assertTrue();
    });
  });
}