/*
 * Copyright (C) 2024 Akane Foundation
 *
 * This file is part of Xime Music (ported from Gramophone 1.1.2, GPL-3.0).
 *
 * Xime Music is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * Xime Music is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

import { SpeakerEntity, speakerIsBackground, speakerIsGroup, speakerIsVoice2 } from './LyricModels';

/**
 * LRC 语法节点（P4-02/03/04）。
 * 第一遍把文本切成带时间戳/说话人/元数据的节点序列，第二遍（LrcParser）组装成语句。
 */
export enum SyntacticKind {
  SYNC_POINT,
  LINE_END_SYNC_POINT,
  SPEAKER_TAG,
  WORD_SYNC_POINT,
  METADATA,
  LYRIC_TEXT,
  INVALID_TEXT,
  NEW_LINE
}

export class SyntacticNode {
  kind: SyntacticKind;
  timestamp: number;
  speaker: SpeakerEntity | null;
  name: string;
  value: string;
  text: string;
  synthetic: boolean;

  constructor(kind: SyntacticKind, timestamp: number = 0, speaker: SpeakerEntity | null = null,
    name: string = '', value: string = '', text: string = '', synthetic: boolean = false) {
    this.kind = kind;
    this.timestamp = timestamp;
    this.speaker = speaker;
    this.name = name;
    this.value = value;
    this.text = text;
    this.synthetic = synthetic;
  }
}

// [mm:ss] [mm:ss.xx] [mm:ss:xx] [mm:ss.xxx] 及 [a-b] 时长扩展
const TIME_MARKS = /[(\[](\d+)[.:](\d+)([.:]\d+)?(?:-(\d+)[.:](\d+)([.:]\d+)?)?[\]]/y;
// 压缩 LRC 同步点之间的空白
const TIME_MARKS_AFTER_WS = /([ \t]+)\[\d+[.:]\d+(?:[.:]\d+)?(?:-\d+[.:]\d+(?:[.:]\d+)?)?\]/y;
// 逐字时间标签 <mm:ss.xx>
const TIME_WORD_MARKS = /<(\d+)[.:](\d+)([.:]\d+)?>/y;
// 头部元数据 [name:value]
const METADATA = /\[([a-zA-Z#]+):([^\]]*)\]/y;

function parseTimeGroups(groups: string[], second: boolean): number {
  const offset = second ? 3 : 0;
  const minute = Number(groups[offset + 1]);
  const frac = (groups[offset + 2] + (groups[offset + 3] ?? '').replace(':', '.'));
  const milliseconds = Math.round(Number(frac) * 1000);
  return minute * 60 * 1000 + milliseconds;
}

function matchAt(re: RegExp, text: string, pos: number): RegExpExecArray | null {
  re.lastIndex = pos;
  return re.exec(text);
}

/**
 * LRC 语法解析（P4-02/03/04）。
 * 空文本返回 null；多行合并由 multiLineEnabled 控制。
 */
export function parseSyntacticLrc(text: string, multiLineEnabled: boolean): SyntacticNode[] | null {
  if (text.trim().length === 0) {
    return null;
  }
  let pos = 0;
  const out: SyntacticNode[] = [];
  let isBgSpeaker = false;
  while (pos < text.length) {
    let pendingBgNewLine = false;
    if (isBgSpeaker && text[pos] === ']') {
      pos++;
      isBgSpeaker = false;
      pendingBgNewLine = true;
    }
    if (pos < text.length && pos + 1 < text.length && text.startsWith('\r\n', pos)) {
      out.push(new SyntacticNode(SyntacticKind.NEW_LINE));
      pos += 2;
      continue;
    }
    if (pos < text.length && (text[pos] === '\n' || text[pos] === '\r')) {
      out.push(new SyntacticNode(SyntacticKind.NEW_LINE));
      pos++;
      continue;
    }
    if (pendingBgNewLine) {
      out.push(new SyntacticNode(SyntacticKind.NEW_LINE, 0, null, '', '', '', true));
      continue;
    }
    const tmMatch = matchAt(TIME_MARKS, text, pos);
    if (tmMatch !== null) {
      // 在期望换行的位置补一个合成换行，保证行结构
      const last = out.length > 0 ? out[out.length - 1] : null;
      if (!(last !== null && (last.kind === SyntacticKind.NEW_LINE
        || last.kind === SyntacticKind.SYNC_POINT
        || last.kind === SyntacticKind.LINE_END_SYNC_POINT
        || (last.kind === SyntacticKind.SPEAKER_TAG && last.speaker !== null
          && speakerIsBackground(last.speaker))))) {
        out.push(new SyntacticNode(SyntacticKind.NEW_LINE, 0, null, '', '', '', true));
      }
      out.push(new SyntacticNode(SyntacticKind.SYNC_POINT,
        parseTimeGroups(tmMatch, false)));
      if ((tmMatch[4] ?? '').length > 0) { // [00:01.02-00:03.03] 时长扩展
        out.push(new SyntacticNode(SyntacticKind.LINE_END_SYNC_POINT,
          parseTimeGroups(tmMatch, true)));
      }
      pos += tmMatch[0].length;
      continue;
    }
    // 压缩同步点之间的空格丢弃
    const tmwMatch = matchAt(TIME_MARKS_AFTER_WS, text, pos);
    if (out.length > 0 && out[out.length - 1].kind === SyntacticKind.SYNC_POINT
      && pos + 7 < text.length && tmwMatch !== null) {
      pos += tmwMatch[1].length;
      continue;
    }
    // 说话人标签只能紧跟同步点
    if (out.length > 0 && (out[out.length - 1].kind === SyntacticKind.SYNC_POINT
      || out[out.length - 1].kind === SyntacticKind.LINE_END_SYNC_POINT)) {
      if (pos + 2 < text.length && text.startsWith('v1:', pos)) {
        out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, SpeakerEntity.VOICE1));
        pos += 3;
        continue;
      }
      if (pos + 2 < text.length && text.startsWith('v2:', pos)) {
        out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, SpeakerEntity.VOICE2));
        pos += 3;
        continue;
      }
      if (pos + 2 < text.length && text.startsWith('v3:', pos)) {
        out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, SpeakerEntity.GROUP));
        pos += 3;
        continue;
      }
      if (pos + 3 < text.length && text.startsWith(' v1:', pos)) {
        out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, SpeakerEntity.VOICE1));
        pos += 4;
        continue;
      }
      if (pos + 3 < text.length && text.startsWith(' v2:', pos)) {
        out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, SpeakerEntity.VOICE2));
        pos += 4;
        continue;
      }
      if (pos + 3 < text.length && text.startsWith(' v3:', pos)) {
        out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, SpeakerEntity.GROUP));
        pos += 4;
        continue;
      }
    }
    // 背景人声标签（形似元数据），只能出现在文件头或换行后
    if (pos + 3 < text.length && text.startsWith('[bg:', pos)) {
      if (out.length > 0 && !(out[out.length - 1].kind === SyntacticKind.NEW_LINE)) {
        out.push(new SyntacticNode(SyntacticKind.NEW_LINE, 0, null, '', '', '', true));
      }
      let lastSpeaker: SpeakerEntity | null = null;
      if (out.length > 0) {
        for (let i = out.length - 1; i >= 0; i--) {
          if (out[i].kind === SyntacticKind.SPEAKER_TAG && out[i].speaker !== null) {
            lastSpeaker = out[i].speaker;
            break;
          }
          if (out[i].kind === SyntacticKind.NEW_LINE) {
            break;
          }
        }
      }
      let bg: SpeakerEntity = SpeakerEntity.VOICE1_BACKGROUND;
      if (lastSpeaker !== null && speakerIsGroup(lastSpeaker)) {
        bg = SpeakerEntity.GROUP_BACKGROUND;
      } else if (lastSpeaker !== null && speakerIsVoice2(lastSpeaker)) {
        bg = SpeakerEntity.VOICE2_BACKGROUND;
      }
      out.push(new SyntacticNode(SyntacticKind.SPEAKER_TAG, 0, bg));
      pos += 4;
      isBgSpeaker = true;
      continue;
    }
    if (out.length === 0 || out[out.length - 1].kind === SyntacticKind.NEW_LINE) {
      const mmMatch = matchAt(METADATA, text, pos);
      if (mmMatch !== null) {
        out.push(new SyntacticNode(SyntacticKind.METADATA, 0, null, mmMatch[1], mmMatch[2]));
        pos += mmMatch[0].length;
        continue;
      }
    }
    // 逐字时间标签可出现在任意歌词文本中
    const wmMatch = matchAt(TIME_WORD_MARKS, text, pos);
    if (wmMatch !== null) {
      out.push(new SyntacticNode(SyntacticKind.WORD_SYNC_POINT,
        parseTimeGroups(wmMatch, false)));
      pos += wmMatch[0].length;
      continue;
    }
    // 累积到下一个不安全字符为止的歌词文本
    let firstUnsafeCharPos = pos;
    while (firstUnsafeCharPos < text.length) {
      const ch = text[firstUnsafeCharPos];
      if (ch === '[' || ch === '<' || ch === '\r' || ch === '\n'
        || (isBgSpeaker && ch === ']')) {
        break;
      }
      firstUnsafeCharPos++;
    }
    if (firstUnsafeCharPos === pos) {
      firstUnsafeCharPos = pos + 1;
    }
    const subText = text.substring(pos, firstUnsafeCharPos);
    const last = out.length > 0 ? out[out.length - 1] : null;
    // 只有存在时间戳关联的文本才算歌词文本，否则记为无效文本
    let lastNewLineIdx = -1;
    let lastSyncIdx = -1;
    for (let i = out.length - 1; i >= 0; i--) {
      if (lastNewLineIdx === -1 && out[i].kind === SyntacticKind.NEW_LINE) {
        lastNewLineIdx = i;
      }
      if (lastSyncIdx === -1 && (out[i].kind === SyntacticKind.SYNC_POINT
        || out[i].kind === SyntacticKind.WORD_SYNC_POINT)) {
        lastSyncIdx = i;
        break;
      }
    }
    if (lastNewLineIdx < lastSyncIdx) {
      if (last !== null && last.kind === SyntacticKind.LYRIC_TEXT) {
        out[out.length - 1] = new SyntacticNode(SyntacticKind.LYRIC_TEXT, 0, null, '', '',
          last.text + subText);
      } else {
        out.push(new SyntacticNode(SyntacticKind.LYRIC_TEXT, 0, null, '', '', subText));
      }
    } else {
      if (last !== null && last.kind === SyntacticKind.INVALID_TEXT) {
        out[out.length - 1] = new SyntacticNode(SyntacticKind.INVALID_TEXT, 0, null, '', '',
          last.text + subText);
      } else {
        out.push(new SyntacticNode(SyntacticKind.INVALID_TEXT, 0, null, '', '', subText));
      }
    }
    pos = firstUnsafeCharPos;
  }
  if (out.length > 0 && (out[out.length - 1].kind === SyntacticKind.SYNC_POINT
    || out[out.length - 1].kind === SyntacticKind.LINE_END_SYNC_POINT)) {
    out.push(new SyntacticNode(SyntacticKind.INVALID_TEXT));
  }
  if (out.length > 0 && !(out[out.length - 1].kind === SyntacticKind.NEW_LINE)) {
    out.push(new SyntacticNode(SyntacticKind.NEW_LINE, 0, null, '', '', '', true));
  }
  // 全零时间戳视为损坏文件，只恢复文本信息
  let hasPositive = false;
  for (let i = 0; i < out.length; i++) {
    const n = out[i];
    if (n.kind === SyntacticKind.SYNC_POINT && n.timestamp > 0) {
      hasPositive = true;
      break;
    }
    if (n.kind === SyntacticKind.WORD_SYNC_POINT && n.timestamp > 0) {
      hasPositive = true;
      break;
    }
    if (n.kind === SyntacticKind.LINE_END_SYNC_POINT && n.timestamp > 0) {
      hasPositive = true;
      break;
    }
  }
  if (!hasPositive) {
    const recovered: SyntacticNode[] = [];
    out.forEach((n: SyntacticNode) => {
      if (n.kind === SyntacticKind.INVALID_TEXT || n.kind === SyntacticKind.NEW_LINE
        || n.kind === SyntacticKind.SPEAKER_TAG) {
        recovered.push(n);
      } else if (n.kind === SyntacticKind.LYRIC_TEXT) {
        recovered.push(new SyntacticNode(SyntacticKind.INVALID_TEXT, 0, null, '', '', n.text));
      }
    });
    return recovered;
  }
  if (!multiLineEnabled) {
    return out;
  }
  // 多行合并：同步点之间的连续文本行合并为一行（保留换行符再裁掉尾部）
  const merged: SyntacticNode[] = [];
  let pending: string | null = null;
  const flushPending = (src: string): void => {
    let aaa = src;
    let i = 0;
    while (aaa.length > 0 && aaa.charAt(aaa.length - 1) === '\n') {
      i++;
      aaa = aaa.substring(0, aaa.length - 1);
    }
    merged.push(new SyntacticNode(SyntacticKind.LYRIC_TEXT, 0, null, '', '', aaa));
    for (let k = 0; k < i; k++) {
      merged.push(new SyntacticNode(SyntacticKind.NEW_LINE));
    }
    pending = null;
  };
  for (let oi = 0; oi < out.length; oi++) {
    const n = out[oi];
    if (n.kind === SyntacticKind.LYRIC_TEXT) {
      pending = (pending ?? '') + n.text;
      continue;
    }
    if (n.kind === SyntacticKind.INVALID_TEXT && pending !== null) {
      pending = pending + n.text;
      continue;
    }
    if (n.kind === SyntacticKind.NEW_LINE && pending !== null) {
      pending = pending + '\n';
      continue;
    }
    if (pending !== null) {
      flushPending(pending);
      merged.push(n);
      continue;
    }
    merged.push(n);
  }
  const tail = pending;
  if (tail !== null) {
    if (tail.charAt(tail.length - 1) === '\n') {
      merged.push(new SyntacticNode(SyntacticKind.LYRIC_TEXT, 0, null, '', '',
        tail.substring(0, tail.length - 1)));
      merged.push(new SyntacticNode(SyntacticKind.NEW_LINE));
    } else {
      merged.push(new SyntacticNode(SyntacticKind.LYRIC_TEXT, 0, null, '', '', tail));
    }
  }
  return merged;
}