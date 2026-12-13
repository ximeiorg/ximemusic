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

import { LyricLine, PlainLine, SemanticLyrics, SpeakerEntity, Word,
  speakerIsBackground, speakerIsVoice2 } from './LyricModels';
import { SyntacticKind, SyntacticNode, parseSyntacticLrc } from './SyntacticLrcParser';
import { splitBidirectionalWords } from './LyricBidi';

/** 当前行累积单元：(时间戳, 文本? null 表示占位词) */
class LinePart {
  ts: number;
  text: string | null;

  constructor(ts: number, text: string | null) {
    this.ts = ts;
    this.text = text;
  }
}

/** 裁掉行首空白并平移词字符区间（P4-04 trim） */
function trimLine(text: string, words: Word[] | null): Word[] | null {
  const orig = text;
  let t = text;
  t = t.replace(/^\s+/, '');
  const startDiff = orig.length - t.length;
  t = t.replace(/\s+$/, '');
  if (words === null) {
    return null;
  }
  const out: Word[] = [];
  words.forEach((w: Word) => {
    if (w.charLast - startDiff < 0 || w.charFirst - startDiff >= t.length) {
      return;
    }
    const first = Math.max(w.charFirst - startDiff, 0);
    const last = Math.min(w.charLast - startDiff, t.length - 1);
    out.push(new Word(w.begin, w.endInclusive, first, last, w.isRtl));
  });
  return out;
}

/** 按字符/时间比例估算单词时长（无逐字标签时的兜底） */
function estimateWordDuration(words: Word[], text: string, fromChar: number): number {
  if (words.length <= 1) {
    return 100;
  }
  let sum = 0;
  let count = 0;
  for (let i = 0; i < words.length - 1; i++) {
    const w = words[i];
    if (w.charCount() === 0) {
      continue;
    }
    sum += w.timeCount() / w.charCount();
    count++;
  }
  const average = count === 0 ? 100 : sum / count;
  const restChars = text.substring(fromChar).length;
  return Math.round(average * restChars);
}

/**
 * LRC 语义解析（P4-02/03/04/05）。
 * trimEnabled 裁空白；multiLineEnabled 多行合并；同起点行标记为翻译。
 */
export function parseLrcSemantic(lyricText: string, trimEnabled: boolean,
  multiLineEnabled: boolean): SemanticLyrics | null {
  const syntax = parseSyntacticLrc(lyricText, multiLineEnabled);
  if (syntax === null) {
    return null;
  }
  let hasSync = false;
  syntax.forEach((n: SyntacticNode) => {
    if (n.kind === SyntacticKind.SYNC_POINT || n.kind === SyntacticKind.WORD_SYNC_POINT) {
      hasSync = true;
    }
  });
  if (!hasSync) {
    // 非同步歌词：纯文本 + 说话人
    const out: PlainLine[] = [];
    let emptyIsEnd = false;
    let shouldStartNewLine = false;
    syntax.forEach((element: SyntacticNode) => {
      if (element.kind === SyntacticKind.METADATA && element.name === 'emptyIsEnd') {
        emptyIsEnd = element.value === '1';
        return;
      }
      if (element.kind === SyntacticKind.SPEAKER_TAG) {
        const last = out.length > 0 ? out[out.length - 1] : null;
        if (last !== null && last.text.length === 0 && !shouldStartNewLine) {
          out[out.length - 1] = new PlainLine('', element.speaker);
        } else {
          out.push(new PlainLine('', element.speaker));
        }
        shouldStartNewLine = false;
        return;
      }
      if (element.kind === SyntacticKind.NEW_LINE && element.synthetic) {
        shouldStartNewLine = true;
        return;
      }
      if (element.kind === SyntacticKind.NEW_LINE) {
        if (!emptyIsEnd || !(out.length > 0 && out[out.length - 1].text.length === 0)) {
          out.push(new PlainLine('', null));
        } else {
          out[out.length - 1] = new PlainLine('', null);
        }
        shouldStartNewLine = false;
        return;
      }
      if (element.kind === SyntacticKind.INVALID_TEXT) {
        if (out.length === 0 || shouldStartNewLine) {
          out.push(new PlainLine('', null));
        }
        shouldStartNewLine = false;
        const last = out[out.length - 1];
        out[out.length - 1] = new PlainLine((last.text.length > 0 ? last.text : '') + element.text,
          last.speaker);
        return;
      }
    });
    const out2: PlainLine[] = out.filter((l: PlainLine) => l.text.length > 0);
    // 去掉开头的空行
    let firstIdx = 0;
    while (firstIdx < out2.length && out2[firstIdx].text.trim().length === 0) {
      firstIdx++;
    }
    return SemanticLyrics.unsyncedOf(out2.slice(firstIdx));
  }
  // ---- 同步歌词状态机 ----
  const out: LyricLine[] = [];
  let offset = 0;
  let lastSyncPoint: number | null = null;
  let lastWordSyncPoint: number | null = null;
  let pendingLineEndSyncPoint: number | null = null;
  let speaker: SpeakerEntity | null = null;
  let hadVoice2 = false;
  let hadLyricSinceWordSync = true;
  let hadWordSyncSinceNewLine = false;
  let emptyIsEnd = false;
  let currentLine: LinePart[] = [];
  let syncPointStreak = 0;
  const compressed: number[] = [];
  const compressedEnds: number[] = [];
  syntax.forEach((element: SyntacticNode) => {
    if (syncPointStreak > 1 && element.kind !== SyntacticKind.LINE_END_SYNC_POINT
      && compressedEnds.length > 0 && compressed.length === compressedEnds.length + 1) {
      compressedEnds.push(compressed[compressed.length - 1]
        + compressed[compressed.length - 2] - compressedEnds[compressedEnds.length - 1]);
    }
    if (element.kind === SyntacticKind.SYNC_POINT) {
      syncPointStreak++;
    } else if (element.kind !== SyntacticKind.LINE_END_SYNC_POINT) {
      syncPointStreak = 0;
    }
    if (element.kind === SyntacticKind.METADATA && element.name === 'offset') {
      // 正偏移表示歌词提前，取反
      offset = -Number(element.value);
      return;
    }
    if (element.kind === SyntacticKind.METADATA && element.name === 'emptyIsEnd') {
      emptyIsEnd = element.value === '1';
      return;
    }
    if (element.kind === SyntacticKind.SYNC_POINT) {
      const ts = Math.max(element.timestamp + offset, 0);
      if (syncPointStreak > 1) {
        compressed.push(ts);
      } else {
        lastSyncPoint = ts;
      }
      return;
    }
    if (element.kind === SyntacticKind.LINE_END_SYNC_POINT) {
      const ts = Math.max(element.timestamp + offset, 0);
      if (syncPointStreak > 1) {
        compressedEnds.push(ts);
      } else {
        pendingLineEndSyncPoint = ts;
      }
      return;
    }
    if (element.kind === SyntacticKind.SPEAKER_TAG) {
      speaker = element.speaker;
      if (element.speaker !== null && speakerIsVoice2(element.speaker)) {
        hadVoice2 = true;
      }
      return;
    }
    if (element.kind === SyntacticKind.WORD_SYNC_POINT) {
      if (!hadLyricSinceWordSync && lastWordSyncPoint !== null) {
        currentLine.push(new LinePart(lastWordSyncPoint, null));
      }
      lastWordSyncPoint = Math.max(element.timestamp + offset, 0);
      if (lastSyncPoint === null) {
        lastSyncPoint = lastWordSyncPoint;
      }
      hadLyricSinceWordSync = false;
      hadWordSyncSinceNewLine = true;
      return;
    }
    if (element.kind === SyntacticKind.LYRIC_TEXT) {
      hadLyricSinceWordSync = true;
      currentLine.push(new LinePart(lastWordSyncPoint ?? lastSyncPoint ?? 0, element.text));
      return;
    }
    if (element.kind === SyntacticKind.NEW_LINE) {
      // 组装逐字词
      let words: Word[] | null = null;
      if (currentLine.length > 1 || hadWordSyncSinceNewLine) {
        const wout: Word[] = [];
        let idx = 0;
        for (let i = 0; i < currentLine.length; i++) {
          const current = currentLine[i];
          if (current.text === null) {
            continue; // 仅为提供时间的占位词
          }
          const oIdx = idx;
          idx += current.text.length;
          // 词不含首尾空白：双向边界与渐变缩放都依赖这一点
          const withoutStart = current.text.replace(/^\s+/, '');
          const startWs = current.text.length - withoutStart.length;
          const withoutWs = withoutStart.replace(/\s+$/, '');
          const endWs = withoutStart.length - withoutWs.length;
          const startIndex = oIdx + startWs;
          const endIndex = idx - endWs;
          if (startIndex === endIndex) {
            continue;
          }
          let endInclusive: number | null = null;
          if (i + 1 < currentLine.length) {
            endInclusive = currentLine[i + 1].ts - 1;
          } else if (lastWordSyncPoint !== null && lastWordSyncPoint > current.ts) {
            endInclusive = lastWordSyncPoint - 1;
          } else if (pendingLineEndSyncPoint !== null && pendingLineEndSyncPoint > current.ts) {
            endInclusive = pendingLineEndSyncPoint - 1;
          }
          if (endInclusive === null || endInclusive > current.ts) {
            wout.push(new Word(current.ts, endInclusive, startIndex, endIndex - 1, false));
          }
        }
        words = wout;
      }
      let text = '';
      currentLine.forEach((p: LinePart) => text += p.text ?? '');
      if (text.trim().length > 0 || (!emptyIsEnd
        && (lastWordSyncPoint !== null || lastSyncPoint !== null))) {
        let finalWords = words;
        if (trimEnabled) {
          finalWords = trimLine(text, words);
          text = text.replace(/^\s+/, '').replace(/\s+$/, '');
        }
        let start: number;
        if (currentLine.length > 0) {
          start = lastSyncPoint ?? currentLine[0].ts;
        } else {
          start = lastWordSyncPoint ?? lastSyncPoint ?? 0;
        }
        const lastWordSyncForEnd = lastWordSyncPoint !== null ? lastWordSyncPoint - 1 : null;
        const lastWordBegin = finalWords !== null && finalWords.length > 0
          ? finalWords[finalWords.length - 1].begin : null;
        let end: number | null = null;
        if (pendingLineEndSyncPoint !== null) {
          end = pendingLineEndSyncPoint;
          pendingLineEndSyncPoint = null;
        } else if (lastWordSyncForEnd !== null && lastWordBegin !== null
          && lastWordBegin < lastWordSyncForEnd) {
          end = lastWordSyncForEnd;
        }
        out.push(new LyricLine(text, start, end ?? 0, end === null, finalWords, speaker, false));
        compressed.forEach((it: number, i: number) => {
          const diff = it - start;
          const copyWords: Word[] | null = finalWords === null ? null : finalWords.map((w: Word) =>
            new Word(w.begin + diff,
              compressedEnds.length > 0 ? compressedEnds[i] : (w.endInclusive ?? 0) + diff,
              w.charFirst, w.charLast, w.isRtl));
          out.push(new LyricLine(text, it, end === null ? 0 : end + diff, end === null,
            copyWords, speaker, false));
        });
      } else if (lastWordSyncPoint !== null || lastSyncPoint !== null) {
        // 空行：把上一行的结束时间补成显式
        if (out.length > 0) {
          const last = out[out.length - 1];
          last.end = lastWordSyncPoint ?? lastSyncPoint ?? 0;
          last.endIsImplicit = false;
          if (last.words !== null && last.words.length > 0
            && last.words[last.words.length - 1].endInclusive === null) {
            last.words[last.words.length - 1].endInclusive = lastWordSyncPoint ?? lastSyncPoint ?? 0;
          }
        }
      }
      compressed.length = 0;
      compressedEnds.length = 0;
      currentLine = [];
      lastSyncPoint = null;
      lastWordSyncPoint = null;
      hadWordSyncSinceNewLine = false;
      speaker = null;
      hadLyricSinceWordSync = true;
      return;
    }
  });
  out.sort((a: LyricLine, b: LyricLine) => a.start - b.start);
  // 收尾：补末词结束、隐式行尾、翻译标记
  let previousLyric: LyricLine | null = null;
  out.forEach((lyric: LyricLine) => {
    if (!hadVoice2) {
      if (lyric.speaker === SpeakerEntity.VOICE1) {
        lyric.speaker = SpeakerEntity.VOICE;
      } else if (lyric.speaker === SpeakerEntity.VOICE1_BACKGROUND) {
        lyric.speaker = SpeakerEntity.VOICE_BACKGROUND;
      }
    }
    let mainEnd: number | null = null;
    if (previousLyric !== null && lyric.start === previousLyric.start) {
      const first = out.find((l: LyricLine) => l.start === lyric.start && !l.endIsImplicit);
      mainEnd = first !== undefined ? first.end : null;
    }
    const wordWithoutEnd = lyric.words !== null && lyric.words.length > 0
      ? lyric.words[lyric.words.length - 1] : null;
    if (wordWithoutEnd !== null && wordWithoutEnd.endInclusive === null) {
      let filled: number | null = null;
      if (mainEnd !== null && mainEnd > wordWithoutEnd.begin) {
        filled = mainEnd;
      } else {
        const nextLine = out.find((l: LyricLine) => l.start > lyric.start);
        if (nextLine !== undefined && nextLine.start - 1 > wordWithoutEnd.begin) {
          filled = nextLine.start - 1;
        }
      }
      if (filled === null) {
        filled = wordWithoutEnd.begin
          + estimateWordDuration(lyric.words ?? [], lyric.text, wordWithoutEnd.charFirst);
      }
      wordWithoutEnd.endInclusive = filled;
    }
    if (lyric.endIsImplicit) {
      if (mainEnd !== null) {
        lyric.end = mainEnd;
        lyric.endIsImplicit = false;
      } else {
        const nextLine = out.find((l: LyricLine) => l.start > lyric.start);
        lyric.end = wordWithoutEnd !== null ? wordWithoutEnd.endInclusive!
          : (nextLine !== undefined ? nextLine.start - 1 : Number.MAX_SAFE_INTEGER);
        lyric.endIsImplicit = wordWithoutEnd === null;
      }
    }
    lyric.isTranslated = previousLyric !== null && lyric.start === previousLyric.start
      && (previousLyric.text.trim().length > 0 || lyric.text.trim().length === 0);
    previousLyric = lyric;
  });
  let firstIdx = 0;
  while (firstIdx < out.length && out[firstIdx].text.trim().length === 0) {
    firstIdx++;
  }
  const result = SemanticLyrics.syncedOf(out.slice(firstIdx));
  splitBidirectionalWords(result.lines);
  return result;
}