import { describe, expect, it } from '@ohos/hypium';
import { Word } from '../main/ets/data/lyrics/LyricModels';
import { v2CharColor, v2FindWord, v2HexMix, v2WordProgress } from '../main/ets/ui/LyricsViewV2';

const HL: string = '#e6000000';
const DEF: string = '#4d000000';

/** 10 字行三词时序：0-3 / 4-7 / 8-9，各 1s */
function mkWords(): Word[] {
  return [
    new Word(0, 999, 0, 3, false),
    new Word(1000, 1999, 4, 7, false),
    new Word(2000, 2999, 8, 9, false)
  ];
}

export default function lyricsV2Test() {
  describe('LyricsV2', () => {
    it('v2_find_word_boundaries', 0, () => {
      const ws: Word[] = mkWords();
      expect(v2FindWord(ws, 0, true)!.charFirst).assertEqual(0);
      expect(v2FindWord(ws, 999, true)!.charFirst).assertEqual(0);
      expect(v2FindWord(ws, 1000, true)!.charFirst).assertEqual(4);
      expect(v2FindWord(ws, 2500, true)!.charFirst).assertEqual(8);
      expect(v2FindWord(ws, 99999, true)!.charFirst).assertEqual(8);
      expect(v2FindWord(ws, 500, false)).assertNull();
      expect(v2FindWord(null, 500, true)).assertNull();
    });

    it('v2_word_progress', 0, () => {
      const w: Word = new Word(1000, 3000, 0, 3, false);
      expect(v2WordProgress(1000, w, 9000)).assertEqual(0);
      expect(v2WordProgress(2000, w, 9000)).assertEqual(0.5);
      expect(v2WordProgress(3000, w, 9000)).assertEqual(1);
      expect(v2WordProgress(5000, w, 9000)).assertEqual(1);
      // endInclusive 缺失：以行尾兜底
      const w2: Word = new Word(1000, null, 0, 3, false);
      expect(v2WordProgress(3000, w2, 5000)).assertEqual(0.5);
      // 零跨度直接完成
      const w3: Word = new Word(1000, 1000, 0, 3, false);
      expect(v2WordProgress(1000, w3, 5000)).assertEqual(1);
    });

    it('v2_char_color_before_word_highlight', 0, () => {
      const ws: Word[] = mkWords();
      const w: Word = v2FindWord(ws, 1500, true)!;
      expect(v2CharColor(0, w, 1500, 9000, true, HL, DEF)).assertEqual(HL);
      expect(v2CharColor(3, w, 1500, 9000, true, HL, DEF)).assertEqual(HL);
    });

    it('v2_char_color_band_walks_within_word', 0, () => {
      const ws: Word[] = mkWords();
      // p=0.5：渐变带落在词内第 2、3 字之间
      const w: Word = v2FindWord(ws, 1500, true)!;
      expect(v2CharColor(4, w, 1500, 9000, true, HL, DEF)).assertEqual(HL);
      expect(v2CharColor(5, w, 1500, 9000, true, HL, DEF)).assertEqual(HL);
      expect(v2CharColor(6, w, 1500, 9000, true, HL, DEF)).assertEqual(DEF);
      expect(v2CharColor(7, w, 1500, 9000, true, HL, DEF)).assertEqual(DEF);
      // 词起点 p=0：整词默认
      const w0: Word = v2FindWord(ws, 1000, true)!;
      expect(v2CharColor(4, w0, 1000, 9000, true, HL, DEF)).assertEqual(DEF);
      // 词终点 p=1：整词高亮
      const w1: Word = v2FindWord(ws, 1999, true)!;
      expect(v2CharColor(7, w1, 1999, 9000, true, HL, DEF)).assertEqual(HL);
    });

    it('v2_char_color_blend_mid_band', 0, () => {
      const ws: Word[] = mkWords();
      // p≈0.6：带心落在 char2 中心，t≈0.5 → 混合色
      expect(v2CharColor(2, v2FindWord(ws, 600, true)!, 600, 9000, true, HL, DEF))
        .assertEqual(v2HexMix(HL, DEF, 0.5));
    });

    it('v2_char_color_inactive_and_no_words', 0, () => {
      const ws: Word[] = mkWords();
      expect(v2CharColor(5, v2FindWord(ws, 1500, true), 1500, 9000, false, HL, DEF))
        .assertEqual(DEF);
      expect(v2CharColor(5, null, 1500, 9000, true, HL, DEF)).assertEqual(HL);
    });

    it('v2_hex_mix_endpoints', 0, () => {
      expect(v2HexMix(HL, DEF, 0)).assertEqual(HL);
      expect(v2HexMix(HL, DEF, 1)).assertEqual(DEF);
      // 6 位输入补 alpha=ff；输出小写（ARGB 序）
      expect(v2HexMix('#ff3b30', '#000000', 0.5)).assertEqual('#ff801e18');
    });
  });
}