import { describe, expect, it } from '@ohos/hypium';
import { TrackFormatInfo, determineQualityTier, AudioQuality, qualityNameOf,
  trackDescription, signalChainText } from '../main/ets/playback/AudioFormatInfo';

function info(mime: string | null, sampleRate: number | null, bitDepth: number | null):
  TrackFormatInfo {
  const i: TrackFormatInfo = new TrackFormatInfo();
  i.mimeType = mime;
  i.sampleRate = sampleRate;
  i.bitDepth = bitDepth;
  return i;
}

export default function audioFormatInfoTest() {
  describe('AudioFormatInfo', () => {
    it('tier_rules', 0, () => {
      expect(determineQualityTier(info('audio/mpeg', 44100, 16))).assertEqual(AudioQuality.LOSSY);
      expect(determineQualityTier(info('audio/flac', 96000, 24))).assertEqual(AudioQuality.HIRES);
      expect(determineQualityTier(info('audio/flac', 44100, 24))).assertEqual(AudioQuality.HD);
      expect(determineQualityTier(info('audio/flac', 96000, 16))).assertEqual(AudioQuality.HD);
      expect(determineQualityTier(info('audio/flac', 44100, 16))).assertEqual(AudioQuality.CD);
      expect(determineQualityTier(info('audio/flac', 48000, null))).assertEqual(AudioQuality.HQ);
    });

    it('description_and_chain', 0, () => {
      const i: TrackFormatInfo = info('audio/flac', 44100, 16);
      i.channels = 2;
      i.codec = 'flac';
      i.bitrate = 1411000;
      i.durationMs = 225000;
      const desc: string = trackDescription(i);
      expect(desc.includes('44.1 kHz')).assertTrue();
      expect(desc.includes('16 bit')).assertTrue();
      expect(desc.includes('3:45')).assertTrue();
      const chain: string = signalChainText(i, 'FLAC 44.1kHz', 'Speaker');
      expect(chain.includes('→')).assertTrue();
      expect(chain.includes('Speaker')).assertTrue();
      expect(qualityNameOf(AudioQuality.HIRES)).assertEqual('HI-RES');
    });
  });
}
