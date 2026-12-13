import { describe, expect, it } from '@ohos/hypium';
import { parseLrcSemantic } from '../main/ets/data/lyrics/LrcParser';
import { parseSrtSemantic } from '../main/ets/data/lyrics/SrtParser';
import { parseTtml } from '../main/ets/data/lyrics/TtmlParser';
import { parseText, decodeText } from '../main/ets/data/lyrics/LyricLocator';
import { decodeSylt, decodeUslt, syltToSyncedLyrics } from '../main/ets/data/lyrics/EmbeddedLyrics';
import { SemanticLyrics, SpeakerEntity } from '../main/ets/data/lyrics/LyricModels';
import { findBidirectionalBarriers } from '../main/ets/data/lyrics/LyricBidi';

function lrc(text: string, trim: boolean = true, multi: boolean = true): SemanticLyrics | null {
  return parseLrcSemantic(text, trim, multi);
}

export default function lyricsTest() {
  describe('Lyrics', () => {
    it('lrc_basic', 0, () => {
      const r = lrc('[00:12.00]hello world\n[00:15.50]second line');
      expect(r !== null && r.synced).assertTrue();
      expect(r!.lines.length).assertEqual(2);
      expect(r!.lines[0].start).assertEqual(12000);
      expect(r!.lines[0].text).assertEqual('hello world');
      expect(r!.lines[1].start).assertEqual(15500);
    });

    it('lrc_compressed', 0, () => {
      const r = lrc('[00:01.00][00:03.00]hi');
      expect(r!.lines.length).assertEqual(2);
      expect(r!.lines[0].start).assertEqual(1000);
      expect(r!.lines[1].start).assertEqual(3000);
    });

    it('lrc_offset_negative_value_shifts_forward', 0, () => {
      // offset:-2000 表示歌词整体延后 2s
      const r = lrc('[offset:-2000]\n[00:05.00]a');
      expect(r!.lines[0].start).assertEqual(7000);
    });

    it('lrc_a2_duration_ext', 0, () => {
      const r = lrc('[00:01.00-00:03.00]hi');
      expect(r!.lines[0].start).assertEqual(1000);
      expect(r!.lines[0].end).assertEqual(3000);
      expect(r!.lines[0].endIsImplicit).assertFalse();
    });

    it('lrc_word_sync', 0, () => {
      const r = lrc('[00:01.00]<00:01.00>he<00:02.00>llo', false);
      expect(r!.lines[0].words !== null).assertTrue();
      expect(r!.lines[0].words!.length).assertEqual(2);
      expect(r!.lines[0].words![0].charFirst).assertEqual(0);
      expect(r!.lines[0].words![0].endInclusive).assertEqual(1999);
      expect(r!.lines[0].words![1].begin).assertEqual(2000);
    });

    it('lrc_speaker_v2_kept_v1_downgraded', 0, () => {
      const r1 = lrc('[00:01.00]v2:a');
      expect(r1!.lines[0].speaker).assertEqual(SpeakerEntity.VOICE2);
      const r2 = lrc('[00:01.00]v1:a');
      expect(r2!.lines[0].speaker).assertEqual(SpeakerEntity.VOICE);
    });

    it('lrc_bg_speaker', 0, () => {
      const r = lrc('[bg:[00:01.00]bye]');
      expect(r!.lines.length).assertEqual(1);
      expect(r!.lines[0].speaker).assertEqual(SpeakerEntity.VOICE_BACKGROUND);
      expect(r!.lines[0].text).assertEqual('bye');
    });

    it('lrc_empty_is_end_makes_previous_end_explicit', 0, () => {
      const r = lrc('[emptyIsEnd:1]\n[00:01.00]a\n[00:02.00]\n[00:03.00]b');
      expect(r!.lines[0].end).assertEqual(2000);
      expect(r!.lines[0].endIsImplicit).assertFalse();
    });

    it('lrc_multiline_merge', 0, () => {
      const r = lrc('[00:01.00]a\nmore text\n[00:02.00]b');
      expect(r!.lines[0].text).assertEqual('a\nmore text');
      expect(r!.lines.length).assertEqual(2);
    });

    it('lrc_unsynced_plain', 0, () => {
      const r = lrc('hello\nworld');
      expect(r !== null && !r.synced).assertTrue();
      expect(r!.plain.length).assertEqual(2);
      expect(r!.plain[0].text).assertEqual('hello');
    });

    it('lrc_all_zero_recovers_text', 0, () => {
      const r = lrc('[00:00.00]hi');
      expect(r !== null && !r.synced).assertTrue();
      expect(r!.plain[0].text).assertEqual('hi');
    });

    it('lrc_translation_same_start_marked', 0, () => {
      const r = lrc('[00:01.00]hello\n[00:01.00]你好');
      expect(r!.lines[1].isTranslated).assertTrue();
    });

    it('srt_basic', 0, () => {
      const srt = '1\n00:00:01,000 --> 00:00:03,000\nhello\n\n2\n00:00:03,000 --> 00:00:05,000\nworld\n';
      const r = parseSrtSemantic(srt, true);
      expect(r !== null && r.synced).assertTrue();
      expect(r!.lines[0].start).assertEqual(1000);
      expect(r!.lines[0].end).assertEqual(3000);
      expect(r!.lines[1].text).assertEqual('world');
      expect(r!.lines[0].endIsImplicit).assertFalse();
    });

    it('srt_invalid_returns_null', 0, () => {
      expect(parseSrtSemantic('not a subrip file', true)).assertNull();
    });

    it('ttml_basic_synced', 0, () => {
      const ttml = '<?xml version="1.0"?>'
        + '<tt xmlns="http://www.w3.org/ns/ttml" xmlns:t="http://www.w3.org/ns/ttml#metadata">'
        + '<body><div>'
        + '<p begin="00:00:01.00" end="00:00:03.00">hello</p>'
        + '<p begin="00:00:03.00" end="00:00:05.00">world</p>'
        + '</div></body></tt>';
      const r = parseTtml(null, ttml);
      expect(r !== null && r.synced).assertTrue();
      expect(r!.lines[0].start).assertEqual(1000);
      expect(r!.lines[0].end).assertEqual(3000);
      expect(r!.lines[1].text).assertEqual('world');
    });

    it('ttml_two_persons_voice2', 0, () => {
      const ttml = '<tt xmlns="http://www.w3.org/ns/ttml" xmlns:ttm="http://www.w3.org/ns/ttml#metadata">'
        + '<head><metadata>'
        + '<ttm:agent xml:id="p1" type="person"><ttm:name>x</ttm:name></ttm:agent>'
        + '<ttm:agent xml:id="p2" type="person"><ttm:name>y</ttm:name></ttm:agent>'
        + '</metadata></head><body><div>'
        + '<p begin="0s" end="1s" ttm:agent="p1">a</p>'
        + '<p begin="1s" end="2s" ttm:agent="p2">b</p>'
        + '</div></body></tt>';
      const r = parseTtml(null, ttml);
      expect(r!.lines[0].speaker).assertEqual(SpeakerEntity.VOICE1);
      expect(r!.lines[1].speaker).assertEqual(SpeakerEntity.VOICE2);
    });

    it('ttml_not_ttml_returns_null', 0, () => {
      expect(parseTtml(null, '[00:01.00]hello')).assertNull();
    });

    it('uslt_decode_latin', 0, () => {
      const bytes: number[] = [0, 0x65, 0x6e, 0x67, 0x64, 0x65, 0x73, 0x63, 0, 0x68, 0x69, 0];
      const r = decodeUslt(Uint8Array.from(bytes));
      expect(r !== null).assertTrue();
      expect(r!.language).assertEqual('eng');
      expect(r!.description).assertEqual('desc');
      expect(r!.text).assertEqual('hi');
    });

    it('sylt_decode_and_convert', 0, () => {
      // encoding=0 lang=eng tsFormat=2 contentType=1 desc='' 行: 'a'+0+ts(1000) 'b'+0+ts(2000)
      const bytes: number[] = [0, 0x65, 0x6e, 0x67, 2, 1, 0];
      const pushTs = (ts: number): void => {
        bytes.push((ts >> 24) & 0xff, (ts >> 16) & 0xff, (ts >> 8) & 0xff, ts & 0xff);
      };
      bytes.push(0x61, 0); pushTs(1000);
      bytes.push(0x62, 0); pushTs(2000);
      const r = decodeSylt(44100, Uint8Array.from(bytes));
      expect(r !== null).assertTrue();
      expect(r!.lines.length).assertEqual(2);
      expect(r!.lines[0].timestamp).assertEqual(1000);
      const synced = syltToSyncedLyrics(r!, true);
      expect(synced.lines[0].words !== null).assertTrue();
      expect(synced.lines[0].words![0].charFirst).assertEqual(0);
    });

    it('dedup_same_translation_hidden', 0, () => {
      const r = parseText('[00:01.00]hello\n[00:01.00]hello', null, true);
      expect(r!.lines.length).assertEqual(1);
    });

    it('bidi_barriers', 0, () => {
      const barriers = findBidirectionalBarriers('مرحبا hello');
      expect(barriers.length >= 2).assertTrue();
      expect(barriers[0].index).assertEqual(-1);
      expect(barriers[0].rtl).assertTrue();
    });

    it('decode_text_bom_utf8', 0, () => {
      const bytes = Uint8Array.from([0xef, 0xbb, 0xbf, 0x68, 0x69]);
      expect(decodeText(bytes)).assertEqual('hi');
    });
  });
}