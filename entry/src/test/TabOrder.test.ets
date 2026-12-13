import { describe, expect, it } from '@ohos/hypium';
import { TabOrder } from '../main/ets/data/TabOrder';

const DEFAULTS: string[] = ['歌曲', '专辑', '艺术家'];

export default function tabOrderTest() {
  describe('TabOrder', () => {
    it('empty_pref_returns_default', 0, () => {
      const res: string[] = TabOrder.resolve(DEFAULTS, '');
      expect(res.join(',')).assertEqual('歌曲,专辑,艺术家');
    });

    it('custom_order_applied_and_missing_appended', 0, () => {
      const res: string[] = TabOrder.resolve(DEFAULTS, '["艺术家","歌曲"]');
      expect(res.join(',')).assertEqual('艺术家,歌曲,专辑');
    });

    it('bad_pref_falls_back', 0, () => {
      const res: string[] = TabOrder.resolve(DEFAULTS, '{oops');
      expect(res.join(',')).assertEqual('歌曲,专辑,艺术家');
    });

    it('unknown_and_duplicate_names_filtered', 0, () => {
      const res: string[] = TabOrder.resolve(DEFAULTS, '["歌曲","歌曲","幽灵"]');
      expect(res.join(',')).assertEqual('歌曲,专辑,艺术家');
    });

    it('move_up_down_and_bounds', 0, () => {
      expect(TabOrder.move(DEFAULTS, 2, 0).join(',')).assertEqual('艺术家,歌曲,专辑');
      expect(TabOrder.move(DEFAULTS, 0, 2).join(',')).assertEqual('专辑,艺术家,歌曲');
      expect(TabOrder.move(DEFAULTS, 0, 9).join(',')).assertEqual('歌曲,专辑,艺术家');
      expect(TabOrder.move(DEFAULTS, -1, 0).join(',')).assertEqual('歌曲,专辑,艺术家');
    });
  });
}
