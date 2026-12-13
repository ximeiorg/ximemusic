import { describe, expect, it } from '@ohos/hypium';
import { SleepTimer, TIMER_PRESETS } from '../main/ets/playback/SleepTimer';

export default function sleepTimerTest() {
  describe('SleepTimer', () => {
    it('presets_content', 0, () => {
      expect(TIMER_PRESETS.length).assertEqual(11);
      expect(TIMER_PRESETS[0]).assertEqual(0);
      expect(TIMER_PRESETS[10]).assertEqual(90);
    });

    it('start_and_cancel', 0, () => {
      const timer: SleepTimer = new SleepTimer();
      let fired: boolean = false;
      timer.start(1, false, (): void => {
        fired = true;
      });
      expect(timer.isActive).assertTrue();
      expect(timer.remainingMs > 59000 && timer.remainingMs <= 60000).assertTrue();
      timer.cancel();
      expect(timer.isActive).assertFalse();
      expect(fired).assertFalse();
      expect(timer.remainingMs).assertEqual(-1);
    });

    it('eos_mode_track_end_stop', 0, () => {
      const timer: SleepTimer = new SleepTimer();
      let fired: boolean = false;
      timer.start(60, true, (): void => {
        fired = true;
      });
      expect(timer.isActive).assertTrue();
      expect(timer.remainingMs).assertEqual(-1);
      expect(timer.onEndOfTrack()).assertTrue();
      expect(fired).assertTrue();
      expect(timer.isActive).assertFalse();
      // 非 eos 模式曲终不触发
      const t2: SleepTimer = new SleepTimer();
      t2.start(60, false, (): void => {
        fired = false;
      });
      expect(t2.onEndOfTrack()).assertFalse();
    });

    it('zero_minutes_disables', 0, () => {
      const timer: SleepTimer = new SleepTimer();
      timer.start(0, false, (): void => {});
      expect(timer.isActive).assertFalse();
    });
  });
}
