/**
 * P3-22 前置：内嵌封面提取（纯解析，不依赖平台 API）。
 * 支持 ID3v2 APIC（mp3）、FLAC METADATA_BLOCK_PICTURE、MP4/M4A covr atom。
 */
export class CoverBlob {
  mime: string = '';
  bytes: Uint8Array = new Uint8Array(0);
}

/** ID3 synchsafe 整数 */
export function synchsafe(buf: Uint8Array, off: number): number {
  return (buf[off] << 21) | (buf[off + 1] << 14) | (buf[off + 2] << 7) | buf[off + 3];
}

function readUint32(buf: Uint8Array, off: number): number {
  return ((buf[off] << 24) | (buf[off + 1] << 16) | (buf[off + 2] << 8) | buf[off + 3]) >>> 0;
}

/** ID3v2 头里的标签大小（synchsafe） */
function id3TagSize(buf: Uint8Array): number {
  if (buf.length < 10) {
    return 0;
  }
  if (buf[0] !== 0x49 || buf[1] !== 0x44 || buf[2] !== 0x33) {
    return -1;
  }
  return synchsafe(buf, 6);
}

/** 从 ID3v2 标签中找 APIC 帧并返回图片数据 */
export function findApic(buf: Uint8Array): CoverBlob | null {
  const tagSize: number = id3TagSize(buf);
  if (tagSize < 0) {
    return null;
  }
  const version: number = buf[3];
  const limit: number = Math.min(buf.length, 10 + tagSize);
  let off: number = 10;
  while (off + 10 <= limit) {
    const frameId: string =
      String.fromCharCode(buf[off], buf[off + 1], buf[off + 2], buf[off + 3]);
    let size: number = 0;
    if (version >= 4) {
      size = synchsafe(buf, off + 4);
    } else {
      size = readUint32(buf, off + 4);
    }
    if (size <= 0 || off + 10 + size > limit) {
      break;
    }
    if (frameId === 'APIC') {
      // encoding(1) + mime(nul) + picType(1) + desc(nul) + 图片数据
      const encoding: number = buf[off + 10];
      let p: number = off + 11;
      while (p < off + 10 + size && buf[p] !== 0) {
        p++;
      }
      let mime = '';
      for (let i = off + 11; i < p; i++) {
        mime += String.fromCharCode(buf[i]);
      }
      p++; // mime 的 0
      p++; // picType
      // encoding 1/2 均为 UTF-16（描述字段按双字节跳过终止符）
      if (encoding === 1 || encoding === 2) {
        while (p < off + 10 + size && !(buf[p] === 0 && buf[p + 1] === 0)) {
          p += 2;
        }
        p += 2;
      } else {
        while (p < off + 10 + size && buf[p] !== 0) {
          p++;
        }
        p++;
      }
      if (p < off + 10 + size) {
        const blob: CoverBlob = new CoverBlob();
        blob.mime = mime.length > 0 ? mime : 'image/jpeg';
        blob.bytes = buf.slice(p, off + 10 + size);
        return blob;
      }
    }
    off += 10 + size;
  }
  return null;
}

/** FLAC：遍历元数据块找 PICTURE（vorbis comment 内二进制长度前缀字段） */
export function findFlacPicture(buf: Uint8Array): CoverBlob | null {
  if (buf.length < 8 || buf[0] !== 0x66 || buf[1] !== 0x4C || buf[2] !== 0x61 || buf[3] !== 0x43) {
    return null;
  }
  let off: number = 4;
  while (off + 4 <= buf.length) {
    const last: boolean = (buf[off] & 0x80) !== 0;
    const type: number = buf[off] & 0x7F;
    const size: number = (buf[off + 1] << 16) | (buf[off + 2] << 8) | buf[off + 3];
    const bodyStart: number = off + 4;
    if (type === 4) {
      const blob: CoverBlob | null = findPictureInVorbis(buf, bodyStart, size);
      if (blob !== null) {
        return blob;
      }
    }
    off = bodyStart + size;
    if (last) {
      break;
    }
  }
  return null;
}

function findPictureInVorbis(buf: Uint8Array, start: number, size: number): CoverBlob | null {
  const limit: number = Math.min(buf.length, start + size);
  let off: number = start;
  if (off + 4 > limit) {
    return null;
  }
  const vendorLen: number = readUint32(buf, off);
  off += 4 + vendorLen;
  if (off + 4 > limit) {
    return null;
  }
  const count: number = readUint32(buf, off);
  off += 4;
  for (let ci = 0; ci < count && off < limit; ci++) {
    const len: number = readUint32(buf, off);
    off += 4;
    if (len <= 0 || off + len > limit) {
      break;
    }
    let comment = '';
    for (let i = off; i < off + len; i++) {
      comment += String.fromCharCode(buf[i]);
    }
    const marker: string = 'METADATA_BLOCK_PICTURE=';
    if (comment.startsWith(marker)) {
      // 跳过 key 后是二进制：picType(4) mimeLen(4) mime descLen(4) desc w h depth colors 然后数据
      let p: number = off + marker.length;
      const end: number = off + len;
      if (p + 4 > end) {
        break;
      }
      p += 4; // picType
      const mimeLen: number = readUint32(buf, p);
      p += 4;
      let mime = '';
      for (let i = p; i < p + mimeLen; i++) {
        mime += String.fromCharCode(buf[i]);
      }
      p += mimeLen;
      const descLen: number = readUint32(buf, p);
      p += 4 + descLen; // descLen 字段自身 4 字节 + 描述内容
      p += 16; // width height depth colors
      if (p <= end) {
        const blob: CoverBlob = new CoverBlob();
        blob.mime = mime.length > 0 ? mime : 'image/jpeg';
        blob.bytes = buf.slice(p, end);
        return blob;
      }
    }
    off += len;
  }
  return null;
}

/** MP4/M4A：在 moov.udta.meta.ilst 里找 covr → data 载荷 */
export function findMp4Covr(buf: Uint8Array): CoverBlob | null {
  return walkMp4(buf, 0, buf.length, 0);
}

function walkMp4(buf: Uint8Array, start: number, end: number, depth: number): CoverBlob | null {
  if (depth > 6) {
    return null;
  }
  let off: number = start;
  while (off + 8 <= end) {
    const size: number = readUint32(buf, off);
    const type: string = String.fromCharCode(buf[off + 4], buf[off + 5], buf[off + 6], buf[off + 7]);
    if (size < 8 || off + size > end) {
      break;
    }
    if (type === 'covr') {
      // covr 容器内是 data atom
      const inner: number = off + 8;
      if (inner + 16 <= end && readUint32(buf, inner) >= 16) {
        const dataStart: number = inner + 16; // data 头 8 + version/flags 4 + reserved 4
        const blob: CoverBlob = new CoverBlob();
        blob.mime = 'image/jpeg';
        blob.bytes = buf.slice(dataStart, off + size);
        return blob;
      }
    }
    if (type === 'moov' || type === 'udta' || type === 'ilst') {
      const hit: CoverBlob | null = walkMp4(buf, off + 8, off + size, depth + 1);
      if (hit !== null) {
        return hit;
      }
    } else if (type === 'meta') {
      // meta 是 full atom：头后 4 字节 version/flags
      const hit: CoverBlob | null = walkMp4(buf, off + 12, off + size, depth + 1);
      if (hit !== null) {
        return hit;
      }
    }
    off += size;
  }
  return null;
}

/** 按扩展名分派封面提取 */
export function extractCoverBytes(path: string, buf: Uint8Array): CoverBlob | null {
  const lower: string = path.toLowerCase();
  if (lower.endsWith('.mp3')) {
    return findApic(buf);
  }
  if (lower.endsWith('.flac')) {
    return findFlacPicture(buf);
  }
  if (lower.endsWith('.m4a') || lower.endsWith('.mp4')) {
    return findMp4Covr(buf);
  }
  return null;
}