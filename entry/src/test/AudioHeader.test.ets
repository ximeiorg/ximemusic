import { describe, expect, it } from '@ohos/hypium';
import { parseWavHeader, parseFlacHeader } from '../main/ets/data/AudioHeader';

/** 大端写入 count 位无符号整数 */
function putBits(buf: Uint8Array, bitOffset: number, value: number, count: number): void {
  for (let i = 0; i < count; i++) {
    const bit: number = (value >> (count - 1 - i)) & 1;
    const bitPos: number = bitOffset + i;
    const byteIndex: number = (bitPos - (bitPos % 8)) / 8;
    buf[byteIndex] = buf[byteIndex] | (bit << (7 - (bitPos % 8)));
  }
}

function wavBuffer(): Uint8Array {
  const buf: Uint8Array = new Uint8Array(40);
  const head: number[] = [
    0x52, 0x49, 0x46, 0x46, // RIFF
    0x24, 0x00, 0x00, 0x00, // size
    0x57, 0x41, 0x56, 0x45, // WAVE
    0x66, 0x6d, 0x74, 0x20, // fmt␠
    0x10, 0x00, 0x00, 0x00, // fmt size 16
    0x01, 0x00, // PCM
    0x02, 0x00, // channels 2
    0x44, 0xac, 0x00, 0x00, // 44100
    0x88, 0x58, 0x01, 0x00, // byteRate
    0x04, 0x00, // blockAlign
    0x10, 0x00 // bits 16
  ];
  for (let i = 0; i < head.length; i++) {
    buf[i] = head[i];
  }
  return buf;
}

function flacBuffer(): Uint8Array {
  const buf: Uint8Array = new Uint8Array(42);
  buf[0] = 0x66; buf[1] = 0x4c; buf[2] = 0x61; buf[3] = 0x43; // fLaC
  buf[4] = 0x00; // block type STREAMINFO
  buf[5] = 0x00; buf[6] = 0x00; buf[7] = 0x22; // length 34
  putBits(buf, 4 * 8 + 64, 48000, 20); // sampleRate
  putBits(buf, 4 * 8 + 84, 2, 3); // channels
  putBits(buf, 4 * 8 + 87, 16, 5); // bitDepth
  return buf;
}

export default function audioHeaderTest() {
  describe('AudioHeader', () => {
    it('wav_fmt_parsed', 0, () => {
      const info = parseWavHeader(wavBuffer());
      expect(info !== null).assertTrue();
      expect(info!.sampleRate).assertEqual(44100);
      expect(info!.channels).assertEqual(2);
      expect(info!.bitDepth).assertEqual(16);
    });

    it('wav_bad_magic_null', 0, () => {
      const buf: Uint8Array = new Uint8Array(40);
      expect(parseWavHeader(buf) === null).assertTrue();
    });

    it('flac_streaminfo_parsed', 0, () => {
      const info = parseFlacHeader(flacBuffer());
      expect(info !== null).assertTrue();
      expect(info!.sampleRate).assertEqual(48000);
      expect(info!.channels).assertEqual(2);
      expect(info!.bitDepth).assertEqual(16);
    });

    it('flac_bad_magic_null', 0, () => {
      const buf: Uint8Array = new Uint8Array(42);
      expect(parseFlacHeader(buf) === null).assertTrue();
    });
  });
}