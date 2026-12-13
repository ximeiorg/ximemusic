import { describe, it, expect } from '@ohos/hypium';
import { findApic, findFlacPicture, findMp4Covr, synchsafe } from '../main/ets/data/CoverExtract';

/** 组装 ID3v2.3 标签 + APIC 帧 */
function makeId3(image: number[]): Uint8Array {
  const mime = 'image/jpeg';
  const frame = new Uint8Array(10 + 1 + mime.length + 1 + 1 + 1 + image.length);
  frame[0] = 0x41; // A
  frame[1] = 0x50; // P
  frame[2] = 0x49; // I
  frame[3] = 0x43; // C
  const frameSize = 1 + mime.length + 1 + 1 + 1 + image.length;
  frame[4] = (frameSize >> 24) & 0xFF;
  frame[5] = (frameSize >> 16) & 0xFF;
  frame[6] = (frameSize >> 8) & 0xFF;
  frame[7] = frameSize & 0xFF;
  let p = 10;
  frame[p++] = 0; // encoding
  for (let i = 0; i < mime.length; i++) {
    frame[p++] = mime.charCodeAt(i);
  }
  frame[p++] = 0; // mime 结束
  frame[p++] = 3; // picType
  frame[p++] = 0; // desc 结束
  for (let i = 0; i < image.length; i++) {
    frame[p++] = image[i];
  }
  const tagSize = frame.length;
  const out = new Uint8Array(10 + tagSize);
  out[0] = 0x49; // I
  out[1] = 0x44; // D
  out[2] = 0x33; // 3
  out[3] = 3; // version
  out[6] = (tagSize >> 21) & 0x7F;
  out[7] = (tagSize >> 14) & 0x7F;
  out[8] = (tagSize >> 7) & 0x7F;
  out[9] = tagSize & 0x7F;
  out.set(frame, 10);
  return out;
}

/** 组装 FLAC：fLaC + vorbis comment（含 PICTURE 二进制字段） */
function makeFlac(image: number[]): Uint8Array {
  const mime = 'image/png';
  const pic = new Uint8Array(4 + 4 + mime.length + 4 + 16 + image.length);
  let p = 0;
  pic[p++] = 0; pic[p++] = 0; pic[p++] = 0; pic[p++] = 3; // picType
  pic[p++] = (mime.length >> 24) & 0xFF; pic[p++] = (mime.length >> 16) & 0xFF;
  pic[p++] = (mime.length >> 8) & 0xFF; pic[p++] = mime.length & 0xFF;
  for (let i = 0; i < mime.length; i++) {
    pic[p++] = mime.charCodeAt(i);
  }
  pic[p++] = 0; pic[p++] = 0; pic[p++] = 0; pic[p++] = 0; // descLen = 0
  p += 16; // w h depth colors = 0
  for (let i = 0; i < image.length; i++) {
    pic[p++] = image[i];
  }
  const comment = 'METADATA_BLOCK_PICTURE=';
  const commentBody = new Uint8Array(4 + comment.length + pic.length);
  // 长度字段在下方写入
  let q = 0;
  const valueLen: number = comment.length + pic.length;
  commentBody[q++] = (valueLen >> 24) & 0xFF;
  commentBody[q++] = (valueLen >> 16) & 0xFF;
  commentBody[q++] = (valueLen >> 8) & 0xFF;
  commentBody[q++] = valueLen & 0xFF;
  for (let i = 0; i < comment.length; i++) {
    commentBody[q++] = comment.charCodeAt(i);
  }
  commentBody.set(pic, q);
  // vorbis comment 块：vendorLen 0 + commentCount 1 + comment
  const vc = new Uint8Array(4 + 4 + commentBody.length);
  let v = 0;
  vc[v++] = 0; vc[v++] = 0; vc[v++] = 0; vc[v++] = 0; // vendor len 0
  vc[v++] = 0; vc[v++] = 0; vc[v++] = 0; vc[v++] = 1; // comment count 1
  vc.set(commentBody, v);
  const block = new Uint8Array(4 + vc.length);
  block[0] = 4; // type vorbis comment（非末块）
  block[1] = (vc.length >> 16) & 0xFF; block[2] = (vc.length >> 8) & 0xFF; block[3] = vc.length & 0xFF;
  block.set(vc, 4);
  const out = new Uint8Array(4 + block.length);
  out[0] = 0x66; out[1] = 0x4C; out[2] = 0x61; out[3] = 0x43;
  out.set(block, 4);
  return out;
}

/** 组装 MP4：ftyp + moov > udta > meta > ilst > covr > data */
function makeMp4(image: number[]): Uint8Array {
  const payload = new Uint8Array(8 + image.length);
  payload[0] = 1; payload[1] = 1; // jpeg
  for (let i = 0; i < image.length; i++) {
    payload[8 + i] = image[i];
  }
  const data = new Uint8Array(8 + payload.length);
  const dataLen = data.length;
  data[0] = (dataLen >> 24) & 0xFF; data[1] = (dataLen >> 16) & 0xFF;
  data[2] = (dataLen >> 8) & 0xFF; data[3] = dataLen & 0xFF;
  data[4] = 0x64; data[5] = 0x61; data[6] = 0x74; data[7] = 0x61; // data
  data.set(payload, 8);
  const covr = new Uint8Array(8 + data.length);
  const covrLen = covr.length;
  covr[0] = (covrLen >> 24) & 0xFF; covr[1] = (covrLen >> 16) & 0xFF;
  covr[2] = (covrLen >> 8) & 0xFF; covr[3] = covrLen & 0xFF;
  covr[4] = 0x63; covr[5] = 0x6F; covr[6] = 0x76; covr[7] = 0x72; // covr
  covr.set(data, 8);
  const ilst = new Uint8Array(8 + covr.length);
  ilst[0] = (ilst.length >> 24) & 0xFF; ilst[1] = (ilst.length >> 16) & 0xFF;
  ilst[2] = (ilst.length >> 8) & 0xFF; ilst[3] = ilst.length & 0xFF;
  ilst[4] = 0x69; ilst[5] = 0x6C; ilst[6] = 0x73; ilst[7] = 0x74; // ilst
  ilst.set(covr, 8);
  const meta = new Uint8Array(12 + ilst.length);
  meta[0] = (meta.length >> 24) & 0xFF; meta[1] = (meta.length >> 16) & 0xFF;
  meta[2] = (meta.length >> 8) & 0xFF; meta[3] = meta.length & 0xFF;
  meta[4] = 0x6D; meta[5] = 0x65; meta[6] = 0x74; meta[7] = 0x61; // meta
  meta.set(ilst, 12);
  const udta = new Uint8Array(8 + meta.length);
  udta[0] = (udta.length >> 24) & 0xFF; udta[1] = (udta.length >> 16) & 0xFF;
  udta[2] = (udta.length >> 8) & 0xFF; udta[3] = udta.length & 0xFF;
  udta[4] = 0x75; udta[5] = 0x64; udta[6] = 0x74; udta[7] = 0x61; // udta
  udta.set(meta, 8);
  const moov = new Uint8Array(8 + udta.length);
  moov[0] = (moov.length >> 24) & 0xFF; moov[1] = (moov.length >> 16) & 0xFF;
  moov[2] = (moov.length >> 8) & 0xFF; moov[3] = moov.length & 0xFF;
  moov[4] = 0x6D; moov[5] = 0x6F; moov[6] = 0x6F; moov[7] = 0x76; // moov
  moov.set(udta, 8);
  const ftyp = new Uint8Array(16);
  ftyp[0] = 0; ftyp[1] = 0; ftyp[2] = 0; ftyp[3] = 16;
  ftyp[4] = 0x66; ftyp[5] = 0x74; ftyp[6] = 0x79; ftyp[7] = 0x70; // ftyp
  const out = new Uint8Array(ftyp.length + moov.length);
  out.set(ftyp, 0);
  out.set(moov, ftyp.length);
  return out;
}

export default function coverExtractTest(): void {
  describe('CoverExtract', () => {
    it('synchsafe_decodes', 0, () => {
      const buf = new Uint8Array([0x00, 0x00, 0x02, 0x01]);
      expect(synchsafe(buf, 0)).assertEqual(257);
    });

    it('id3_apic_found', 0, () => {
      const buf = makeId3([0xFF, 0xD8, 0x01, 0x02]);
      console.info('id3 buf len=' + buf.length + ' head=' + Array.from(buf.slice(0, 12)).join(','));
      const blob = findApic(buf);
      console.info('id3 blob=' + (blob === null ? 'null' : blob.bytes.length));
      expect(blob !== null).assertTrue();
      if (blob !== null) {
        expect(blob.mime).assertEqual('image/jpeg');
        expect(blob.bytes.length).assertEqual(4);
        expect(blob.bytes[0]).assertEqual(0xFF);
      }
    });

    it('flac_picture_found', 0, () => {
      const buf = makeFlac([0x89, 0x50, 0x01]);
      const blob = findFlacPicture(buf);
      expect(blob !== null).assertTrue();
      if (blob !== null) {
        expect(blob.mime).assertEqual('image/png');
        expect(blob.bytes.length).assertEqual(3);
      }
    });

    it('mp4_covr_found', 0, () => {
      const buf = makeMp4([0xAA, 0xBB]);
      const blob = findMp4Covr(buf);
      expect(blob !== null).assertTrue();
      if (blob !== null) {
        expect(blob.bytes.length).assertEqual(2);
        expect(blob.bytes[1]).assertEqual(0xBB);
      }
    });

    it('no_cover_returns_null', 0, () => {
      expect(findApic(new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]))).assertNull();
      expect(findFlacPicture(new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]))).assertNull();
      expect(findMp4Covr(new Uint8Array([1, 2, 3, 4, 5, 6, 7, 8]))).assertNull();
    });
  });
}