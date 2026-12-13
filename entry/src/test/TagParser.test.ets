/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2023/2025 The Gramophone authors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { describe, it, expect } from '@ohos/hypium';
import { parseTags } from '../main/ets/data/TagParser';

/** 字节序列写入助手 */
class W {
  bytes: number[] = [];

  u8(v: number): W {
    this.bytes.push(v);
    return this;
  }

  str(s: string): W {
    for (let i: number = 0; i < s.length; i++) {
      this.bytes.push(s.charCodeAt(i));
    }
    return this;
  }

  u32be(v: number): W {
    this.u8((v >>> 24) & 0xff).u8((v >>> 16) & 0xff).u8((v >>> 8) & 0xff).u8(v & 0xff);
    return this;
  }

  le32(v: number): W {
    this.u8(v & 0xff).u8((v >>> 8) & 0xff).u8((v >>> 16) & 0xff).u8((v >>> 24) & 0xff);
    return this;
  }

  u24be(v: number): W {
    this.u8((v >>> 16) & 0xff).u8((v >>> 8) & 0xff).u8(v & 0xff);
    return this;
  }

  synch(v: number): W {
    this.u8((v >>> 21) & 0x7f).u8((v >>> 14) & 0x7f).u8((v >>> 7) & 0x7f).u8(v & 0x7f);
    return this;
  }

  toU8(): Uint8Array {
    return Uint8Array.from(this.bytes);
  }
}

/** ID3 帧：[id][size][flags][payload] */
function id3Frame(id: string, payload: string): W {
  const w: W = new W();
  w.str(id);
  const body: W = new W();
  body.u8(0).str(payload).u8(0);
  w.u32be(body.bytes.length);
  w.u8(0).u8(0);
  for (const b of body.bytes) {
    w.u8(b);
  }
  return w;
}

/** TXXX 帧：[enc][desc]\0[value] */
function txxxFrame(desc: string, value: string): W {
  const w: W = new W();
  w.str('TXXX');
  const body: W = new W();
  body.u8(0).str(desc).u8(0).str(value).u8(0);
  w.u32be(body.bytes.length);
  w.u8(0).u8(0);
  for (const b of body.bytes) {
    w.u8(b);
  }
  return w;
}

/** MP4 嵌套 data 原子体 */
function mp4Data(fill: (w: W) => void): W {
  const body: W = new W();
  fill(body);
  const w: W = new W();
  w.u32be(8 + body.bytes.length);
  w.str('data');
  for (const b of body.bytes) {
    w.u8(b);
  }
  return w;
}

function mp4Atom(type: string, payload: W): W {
  const w: W = new W();
  w.u32be(8 + payload.bytes.length);
  w.str(type);
  for (const b of payload.bytes) {
    w.u8(b);
  }
  return w;
}

export default function tagParserTest() {
  describe('TagParser', () => {
    it('id3v23_trackYearDiscCover', 0, () => {
      const frames: W = new W();
      const f1: W = id3Frame('TRCK', '3/12');
      const f2: W = id3Frame('TYER', '2020');
      const f3: W = txxxFrame('discnumber', '2');
      const f4: W = id3Frame('APIC', 'cover-bytes');
      for (const f of [f1, f2, f3, f4]) {
        for (const b of f.bytes) {
          frames.u8(b);
        }
      }
      const file: W = new W();
      file.str('ID3').u8(3).u8(0).u8(0).synch(frames.bytes.length);
      for (const b of frames.bytes) {
        file.u8(b);
      }
      const tags = parseTags(file.toU8());
      expect(tags.trackNumber).assertEqual(3);
      expect(tags.year).assertEqual(2020);
      expect(tags.discNumber).assertEqual(2);
      expect(tags.hasCover).assertTrue();
    });

    it('id3v24_tdrcDate', 0, () => {
      const frames: W = new W();
      const w: W = new W();
      w.str('TDRC');
      const body: W = new W();
      body.u8(0).str('2021-05-06').u8(0);
      w.synch(body.bytes.length);
      w.u8(0).u8(0);
      for (const b of body.bytes) {
        w.u8(b);
      }
      for (const b of w.bytes) {
        frames.u8(b);
      }
      const file: W = new W();
      file.str('ID3').u8(4).u8(0).u8(0).synch(frames.bytes.length);
      for (const b of frames.bytes) {
        file.u8(b);
      }
      const tags = parseTags(file.toU8());
      expect(tags.year).assertEqual(2021);
      expect(tags.releaseDate).assertEqual('2021-05-06');
      expect(tags.trackNumber).assertNull();
    });

    it('flac_vorbisComments', 0, () => {
      const vc: W = new W();
      vc.le32(0); // vendor 空
      vc.le32(4); // 4 条注释
      const comments: string[] = ['TRACKNUMBER=3/12', 'DISCNUMBER=2', 'DATE=2021-05-06',
        'METADATA_BLOCK_PICTURE=AAAA'];
      for (const c of comments) {
        vc.le32(c.length).str(c);
      }
      const file: W = new W();
      file.str('fLaC');
      file.u8(0).u24be(34); // STREAMINFO 占位
      for (let i: number = 0; i < 34; i++) {
        file.u8(0);
      }
      file.u8(4).u24be(vc.bytes.length); // VORBIS_COMMENT
      for (const b of vc.bytes) {
        file.u8(b);
      }
      const tags = parseTags(file.toU8());
      expect(tags.trackNumber).assertEqual(3);
      expect(tags.discNumber).assertEqual(2);
      expect(tags.year).assertEqual(2021);
      expect(tags.releaseDate).assertEqual('2021-05-06');
      expect(tags.hasCover).assertTrue();
    });

    it('mp4_trknDiskCovrDay', 0, () => {
      const trkn: W = mp4Atom('trkn', mp4Data((w: W): void => {
        w.u8(0); // type
        for (let i: number = 0; i < 9; i++) {
          w.u8(0); // locale 等占位至 body[9]
        }
        w.u8(0).u8(3); // body[10..11] = 3
        w.u8(0).u8(12); // body[12..13] = 12
        w.u8(0).u8(0);
      }));
      const disk: W = mp4Atom('disk', mp4Data((w: W): void => {
        w.u8(0);
        for (let i: number = 0; i < 9; i++) {
          w.u8(0);
        }
        w.u8(0).u8(2);
        w.u8(0).u8(4);
        w.u8(0).u8(0);
      }));
      const covr: W = mp4Atom('covr', new W());
      const day: W = mp4Atom('©day', mp4Data((w: W): void => {
        w.u32be(1); // type = UTF8
        w.u32be(0); // locale
        w.str('2022-07');
      }));
      const ilstBody: W = new W();
      for (const a of [trkn, disk, covr, day]) {
        for (const b of a.bytes) {
          ilstBody.u8(b);
        }
      }
      const ilst: W = mp4Atom('ilst', ilstBody);
      const metaBody: W = new W();
      metaBody.u8(0).u8(0).u8(0).u8(0);
      for (const b of ilst.bytes) {
        metaBody.u8(b);
      }
      const meta: W = mp4Atom('meta', metaBody);
      const udta: W = mp4Atom('udta', meta);
      const moov: W = mp4Atom('moov', udta);
      const ftyp: W = new W();
      ftyp.u32be(8).str('ftyp');
      const file: W = new W();
      for (const b of ftyp.bytes) {
        file.u8(b);
      }
      for (const b of moov.bytes) {
        file.u8(b);
      }
      const tags = parseTags(file.toU8());
      expect(tags.trackNumber).assertEqual(3);
      expect(tags.discNumber).assertEqual(2);
      expect(tags.hasCover).assertTrue();
      expect(tags.releaseDate).assertEqual('2022-07');
      expect(tags.year).assertEqual(2022);
    });

    it('unknownFormat_allNull', 0, () => {
      const w: W = new W();
      w.str('RIFF').u32be(4).str('WAVE');
      const tags = parseTags(w.toU8());
      expect(tags.trackNumber).assertNull();
      expect(tags.year).assertNull();
      expect(tags.hasCover).assertFalse();
    });
  });
}
