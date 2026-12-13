import { describe, expect, it } from '@ohos/hypium';
import { dominantColor, darkVariant, lightVariant, rgbToHsv, hsvToRgb, glowVariant,
  withAlpha, PaletteColor } from '../main/ets/data/CoverPalette';

export default function coverPaletteTest() {
  describe('CoverPalette', () => {
    it('dominant_picks_majority_bucket', 0, () => {
      const buf: Uint8Array = new Uint8Array(4 * 4 * 4);
      // 3x3 红 + 1x1 蓝
      let i: number = 0;
      for (let k = 0; k < 9; k++) {
        buf[i] = 200; buf[i + 1] = 30; buf[i + 2] = 40; buf[i + 3] = 255;
        i += 4;
      }
      buf[i] = 10; buf[i + 1] = 20; buf[i + 2] = 250; buf[i + 3] = 255;
      const c: PaletteColor | null = dominantColor(buf, 4, 4);
      expect(c !== null).assertTrue();
      expect(c!.r).assertEqual(200);
      expect(c!.g).assertEqual(30);
    });

    it('skips_transparent_pixels', 0, () => {
      const buf: Uint8Array = new Uint8Array(4 * 4);
      // 全透明
      const c: PaletteColor | null = dominantColor(buf, 2, 2);
      expect(c === null).assertTrue();
    });

    it('variants_are_hex_strings', 0, () => {
      const c: PaletteColor = new PaletteColor();
      c.r = 100; c.g = 150; c.b = 200;
      const d: string = darkVariant(c);
      const l: string = lightVariant(c);
      expect(d.startsWith('#') && d.length === 7).assertTrue();
      expect(l.startsWith('#') && l.length === 7).assertTrue();
      // 深色变体应比原色暗：r 分量 100*0.22=22 → 0x16
      expect(d.substring(1, 3)).assertEqual('16');
    });

    it('hsv_round_trip', 0, () => {
      const c: PaletteColor = new PaletteColor();
      c.r = 200; c.g = 30; c.b = 40;
      const hsv: number[] = rgbToHsv(c.r, c.g, c.b);
      // 红 200,30,40 → h≈356.5, s=0.85, v≈0.784
      expect(Math.round(hsv[0])).assertEqual(356);
      const back: PaletteColor = hsvToRgb(hsv[0], hsv[1], hsv[2]);
      expect(Math.round(back.r)).assertEqual(200);
      expect(Math.round(back.g)).assertEqual(30);
      expect(Math.round(back.b)).assertEqual(40);
    });

    it('hsv_grey_has_hue_zero', 0, () => {
      const hsv: number[] = rgbToHsv(128, 128, 128);
      expect(hsv[0]).assertEqual(0);
      expect(hsv[1]).assertEqual(0);
    });

    it('glow_variant_clamps_value', 0, () => {
      const dark: PaletteColor = new PaletteColor();
      dark.r = 8; dark.g = 6; dark.b = 4;
      const out: string = glowVariant(dark, true);
      expect(out.startsWith('#') && out.length === 7).assertTrue();
      // 深色模式下亮度收敛到 ≥0.5：暗色(8,6,4) → h=30, v=0.5, s=0.5 → 输出 #806040
      expect(out).assertEqual('#806040');
    });

    it('with_alpha_prepends_channel', 0, () => {
      expect(withAlpha('#FF8800', 1)).assertEqual('#FFFF8800');
      expect(withAlpha('#FF8800', 0)).assertEqual('#00FF8800');
      expect(withAlpha('#FF8800', 0.5)).assertEqual('#80FF8800');
      expect(withAlpha('bad', 0.5)).assertEqual('bad');
    });
  });
}