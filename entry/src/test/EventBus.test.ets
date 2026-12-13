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
import { EventBus, EventBusCallback, Events } from '../main/ets/common/EventBus';

interface DemoPayload {
  count: number;
}

export default function eventBusTest() {
  describe('eventBus', () => {
    it('emitDeliversToSubscriberAndOffStopsIt', 0, () => {
      let received: number = -1;
      const cb: EventBusCallback = (payload: Object | undefined): void => {
        const p: DemoPayload | undefined = payload as DemoPayload | undefined;
        received = p?.count ?? -2;
      };
      EventBus.on(Events.THEME_MODE_CHANGED, cb);
      const p: DemoPayload = { count: 42 };
      EventBus.emit(Events.THEME_MODE_CHANGED, p);
      expect(received).assertEqual(42);
      EventBus.off(Events.THEME_MODE_CHANGED, cb);
      received = -1;
      EventBus.emit(Events.THEME_MODE_CHANGED, p);
      expect(received).assertEqual(-1);
    });

    it('multipleSubscribersAllReceive', 0, () => {
      let countA: number = 0;
      let countB: number = 0;
      const cbA: EventBusCallback = (): void => {
        countA += 1;
      };
      const cbB: EventBusCallback = (): void => {
        countB += 1;
      };
      EventBus.on(Events.LIBRARY_CHANGED, cbA);
      EventBus.on(Events.LIBRARY_CHANGED, cbB);
      EventBus.emit(Events.LIBRARY_CHANGED);
      expect(countA).assertEqual(1);
      expect(countB).assertEqual(1);
      EventBus.off(Events.LIBRARY_CHANGED, cbA);
      EventBus.off(Events.LIBRARY_CHANGED, cbB);
    });

    it('emitWithoutPayloadPassesUndefined', 0, () => {
      let gotUndefined: boolean = false;
      const cb: EventBusCallback = (payload: Object | undefined): void => {
        gotUndefined = payload === undefined;
      };
      EventBus.on(Events.PLAYBACK_STATE_CHANGED, cb);
      EventBus.emit(Events.PLAYBACK_STATE_CHANGED);
      expect(gotUndefined).assertTrue();
      EventBus.off(Events.PLAYBACK_STATE_CHANGED, cb);
    });

    it('subscribeInsideCallbackDoesNotBreakIteration', 0, () => {
      let secondCalled: boolean = false;
      const cbSecond: EventBusCallback = (): void => {
        secondCalled = true;
      };
      const cbFirst: EventBusCallback = (): void => {
        EventBus.on(Events.LYRICS_CHANGED, cbSecond);
      };
      EventBus.on(Events.LYRICS_CHANGED, cbFirst);
      EventBus.emit(Events.LYRICS_CHANGED);
      // 同一 emit 内新增的订阅不应被本次遍历调用；下一次 emit 才生效
      expect(secondCalled).assertFalse();
      EventBus.emit(Events.LYRICS_CHANGED);
      expect(secondCalled).assertTrue();
      EventBus.off(Events.LYRICS_CHANGED, cbFirst);
      EventBus.off(Events.LYRICS_CHANGED, cbSecond);
    });
  });
}
