import { describe, expect, it } from '@ohos/hypium';
import { calculateGain, dbToAmpl, amplToDb, RgMode, smartModeAt, loudnessGainDb } from
  '../main/ets/playback/ReplayGain';
import { ReplayGainInfo } from '../main/ets/data/ReplayGainTags';
import { Song } from '../main/ets/model/LibraryEntities';

function info(trackGain: number | null, trackPeak: number | null,
  albumGain: number | null): ReplayGainInfo {
  const i: ReplayGainInfo = new ReplayGainInfo();
  i.trackGain = trackGain;
  i.trackPeak = trackPeak;
  i.albumGain = albumGain;
  return i;
}

export default function replayGainTest() {
  describe('ReplayGain', () => {
    it('db_amp_roundtrip', 0, () => {
      expect(Math.abs(amplToDb(dbToAmpl(-6)) + 6) < 1e-6).assertTrue();
    });

    it('track_mode_gain_and_knee', 0, () => {
      const res = calculateGain(info(-6, 0.5, null), RgMode.Track, 0, false, null);
      expect(res !== null).assertTrue();
      expect(res !== null ? Math.abs(res.gain - dbToAmpl(-6)) < 1e-6 : false).assertTrue();
      expect(res !== null ? res.kneeThresholdDb === null : true).assertTrue();
      // 峰值超 0dB + 压缩比 → knee 阈值
      const res2 = calculateGain(info(-6, 3, null), RgMode.Track, 0, false, 2);
      const post: number = amplToDb(3 * dbToAmpl(-6));
      expect(res2 !== null && res2.kneeThresholdDb !== null
        ? Math.abs(res2.kneeThresholdDb - (post - post * 2)) < 1e-6 : false).assertTrue();
    });

    it('reduce_gain_clips_peak', 0, () => {
      const res = calculateGain(info(0, 2, null), RgMode.Track, 0, true, null);
      expect(res !== null ? Math.abs(res.gain - 0.5) < 1e-6 : false).assertTrue();
    });

    it('album_fallback_and_none', 0, () => {
      const albumOnly = calculateGain(info(null, null, -3), RgMode.Album, 0, false, null);
      expect(albumOnly !== null ? Math.abs(albumOnly.gain - dbToAmpl(-3)) < 1e-6 : false)
        .assertTrue();
      const none = calculateGain(info(-6, 0.5, null), RgMode.None, 0, false, null);
      expect(none !== null ? Math.abs(none.gain - 1) < 1e-6 : false).assertTrue();
      // Track 模式无标签 → null
      expect(calculateGain(info(null, null, null), RgMode.Track, 0, false, null) === null)
        .assertTrue();
    });

    it('rg_offset_applies', 0, () => {
      const res = calculateGain(info(0, 1, null), RgMode.Track, -15, false, null);
      expect(res !== null ? Math.abs(res.gain - dbToAmpl(-15)) < 1e-6 : false).assertTrue();
    });

    it('smart_mode_adjacent_album', 0, () => {
      const a: Song = new Song();
      a.path = 'a';
      a.album = 'X';
      a.albumArtist = 'Y';
      const b: Song = new Song();
      b.path = 'b';
      b.album = 'X';
      b.albumArtist = 'Y';
      const c: Song = new Song();
      c.path = 'c';
      c.album = 'Z';
      c.albumArtist = 'Y';
      const songs: Song[] = [a, b, c];
      expect(smartModeAt(songs, 1)).assertEqual(RgMode.Album);
      expect(smartModeAt(songs, 2)).assertEqual(RgMode.Track);
      expect(smartModeAt(songs, 0)).assertEqual(RgMode.Track);
    });

    it('loudness_gain_db', 0, () => {
      // 峰值不超 → 返回增益 dB
      expect(loudnessGainDb(dbToAmpl(-6), 0.5) !== null).assertTrue();
      // 超 0dB → 负压缩量
      const db: number | null = loudnessGainDb(1.5, 2);
      expect(db !== null ? db < 0 : false).assertTrue();
    });
  });
}
