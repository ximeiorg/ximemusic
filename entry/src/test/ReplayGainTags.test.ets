import { describe, expect, it } from '@ohos/hypium';
import { parseReplayGainTags, ReplayGainInfo } from '../main/ets/data/ReplayGainTags';

function id3v3Frame(frameId: string, data: Uint8Array): Uint8Array {
  const frame: Uint8Array = new Uint8Array(10 + data.length);
  for (let i: number = 0; i < 4; i++) {
    frame[i] = frameId.charCodeAt(i);
  }
  const size: number = data.length;
  frame[4] = (size >> 24) & 0xff;
  frame[5] = (size >> 16) & 0xff;
  frame[6] = (size >> 8) & 0xff;
  frame[7] = size & 0xff;
  frame[8] = 0;
  frame[9] = 0;
  frame.set(data, 10);
  return frame;
}

function id3v2(frames: Uint8Array[]): Uint8Array {
  let total: number = 0;
  for (const f of frames) {
    total += f.length;
  }
  const head: Uint8Array = new Uint8Array(10 + total);
  head[0] = 0x49;
  head[1] = 0x44;
  head[2] = 0x33;
  head[3] = 3;
  head[6] = (total >> 24) & 0xff;
  head[7] = (total >> 16) & 0xff;
  head[8] = (total >> 8) & 0xff;
  head[9] = total & 0xff;
  let off: number = 10;
  for (const f of frames) {
    head.set(f, off);
    off += f.length;
  }
  return head;
}

export default function replayGainTagsTest() {
  describe('ReplayGainTags', () => {
    it('id3_txxx_gain_and_peak', 0, () => {
      const txxx: Uint8Array = new Uint8Array([
        0, // encoding ISO-8859-1
        ...'REPLAYGAIN_TRACK_GAIN'.split('').map((c: string): number => c.charCodeAt(0)),
        0,
        ...'-6.0'.split('').map((c: string): number => c.charCodeAt(0))
      ]);
      const peak: Uint8Array = new Uint8Array([
        0,
        ...'REPLAYGAIN_TRACK_PEAK'.split('').map((c: string): number => c.charCodeAt(0)),
        0,
        ...'0.99'.split('').map((c: string): number => c.charCodeAt(0))
      ]);
      const tag: Uint8Array = id3v2([
        id3v3Frame('TXXX', txxx),
        id3v3Frame('TXXX', peak)
      ]);
      const info: ReplayGainInfo | null = parseReplayGainTags(tag, 'audio/mpeg');
      expect(info !== null).assertTrue();
      expect(info !== null && info.trackGain !== null ? info.trackGain : 0).assertEqual(-6);
      expect(info !== null && info.trackPeak !== null ? info.trackPeak : 0).assertEqual(0.99);
    });

    it('id3_rva2_channel_gain_peak', 0, () => {
      // ident 'x' NUL + channel: type 0 + vol -3072(=-6dB) + peakBits 16 + peak 32768(=1.0)
      const data: Uint8Array = new Uint8Array([
        0x78, 0, 0, 0xF4, 0x00, 16, 0x80, 0x00
      ]);
      const tag: Uint8Array = id3v2([id3v3Frame('RVA2', data)]);
      const info: ReplayGainInfo | null = parseReplayGainTags(tag, 'audio/mpeg');
      expect(info !== null).assertTrue();
      expect(info !== null && info.trackGain !== null ? info.trackGain : 99).assertEqual(-6);
      expect(info !== null && info.trackPeak !== null ? info.trackPeak : 0).assertEqual(1);
    });

    it('flac_vorbis_comments', 0, () => {
      const comment: string = 'REPLAYGAIN_TRACK_GAIN=-3.5';
      const commentBytes: Uint8Array = new Uint8Array(comment.length);
      for (let i: number = 0; i < comment.length; i++) {
        commentBytes[i] = comment.charCodeAt(i);
      }
      const blockBody: Uint8Array = new Uint8Array(12 + commentBytes.length);
      // vendorLen 0 + count 1 + commentLen + comment
      blockBody[4] = 1;
      blockBody[5] = 0;
      blockBody[6] = 0;
      blockBody[7] = 0;
      blockBody[8] = commentBytes.length;
      blockBody[9] = 0;
      blockBody.set(commentBytes, 12);
      const block: Uint8Array = new Uint8Array(4 + blockBody.length);
      block[0] = 0x84; // 注释块 + last
      block[1] = (blockBody.length >> 16) & 0xff;
      block[2] = (blockBody.length >> 8) & 0xff;
      block[3] = blockBody.length & 0xff;
      block.set(blockBody, 4);
      const flac: Uint8Array = new Uint8Array(4 + block.length);
      flac[0] = 0x66;
      flac[1] = 0x6C;
      flac[2] = 0x61;
      flac[3] = 0x63;
      flac.set(block, 4);
      const info: ReplayGainInfo | null = parseReplayGainTags(flac, 'audio/flac');
      expect(info !== null).assertTrue();
      expect(info !== null && info.trackGain !== null ? info.trackGain : 0).assertEqual(-3.5);
    });

    it('no_tags_returns_null', 0, () => {
      const junk: Uint8Array = new Uint8Array([1, 2, 3, 4, 5]);
      expect(parseReplayGainTags(junk, 'audio/mpeg') === null).assertTrue();
    });
  });
}
