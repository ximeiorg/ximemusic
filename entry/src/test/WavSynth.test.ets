import { describe, expect, it } from '@ohos/hypium';
import { wavBytes } from '../main/ets/playback/WavSynth';

export default function wavSynthTest() {
  describe('WavSynth', () => {
    it('header_and_size', 0, () => {
      const buf: ArrayBuffer = wavBytes(1, 440, 8000);
      const view: DataView = new DataView(buf);
      const ascii = (off: number): string => {
        let s: string = '';
        for (let i: number = 0; i < 4; i++) {
          s += String.fromCharCode(view.getUint8(off + i));
        }
        return s;
      };
      expect(buf.byteLength).assertEqual(44 + 8000 * 2);
      expect(ascii(0)).assertEqual('RIFF');
      expect(ascii(8)).assertEqual('WAVE');
      expect(ascii(12)).assertEqual('fmt ');
      expect(ascii(36)).assertEqual('data');
      expect(view.getUint32(4, true)).assertEqual(36 + 8000 * 2);
      expect(view.getUint16(22, true)).assertEqual(1); // mono
      expect(view.getUint16(34, true)).assertEqual(16); // 16bit
    });
  });
}
