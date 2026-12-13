import { describe, expect, it } from '@ohos/hypium';
import { RepeatMode, computeNextIndex } from '../main/ets/playback/PlaybackCoordinator';

export default function repeatModeTest() {
  describe('computeNextIndex', () => {
    it('off_stops_at_tail', 0, () => {
      expect(computeNextIndex(RepeatMode.Off, 0, 3)).assertEqual(1);
      expect(computeNextIndex(RepeatMode.Off, 2, 3)).assertEqual(-1);
    });

    it('all_wraps', 0, () => {
      expect(computeNextIndex(RepeatMode.All, 0, 3)).assertEqual(1);
      expect(computeNextIndex(RepeatMode.All, 2, 3)).assertEqual(0);
    });

    it('one_replays_current', 0, () => {
      expect(computeNextIndex(RepeatMode.One, 1, 3)).assertEqual(1);
      expect(computeNextIndex(RepeatMode.One, 0, 1)).assertEqual(0);
    });

    it('empty_or_invalid_stops', 0, () => {
      expect(computeNextIndex(RepeatMode.All, 0, 0)).assertEqual(-1);
      expect(computeNextIndex(RepeatMode.All, -1, 3)).assertEqual(-1);
    });
  });
}
