import { describe, expect, it } from '@ohos/hypium';
import { sidecarPaths } from '../main/ets/data/Sidecars';

export default function sidecarsTest() {
  describe('Sidecars', () => {
    it('replaces_extension', 0, () => {
      const res: string[] = sidecarPaths('/data/music/a.mp3');
      expect(res.join(',')).assertEqual('/data/music/a.ttml,/data/music/a.lrc,/data/music/a.srt');
    });

    it('no_extension_returns_empty', 0, () => {
      const res: string[] = sidecarPaths('/data/music/noext');
      expect(res.length).assertEqual(0);
    });

    it('dot_in_dir_name_only_ignored', 0, () => {
      const res: string[] = sidecarPaths('/data/v1.0/song');
      expect(res.length).assertEqual(0);
    });
  });
}