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

/**
 * 演唱者实体（P4-01）。
 * 决定渲染时的对齐/字号：Voice 不限宽；Voice1 多人限宽；Voice2 靠右；
 * Group 居中；Background 小字。
 */
export enum SpeakerEntity {
  VOICE = 'voice',
  VOICE_BACKGROUND = 'voiceBackground',
  VOICE1 = 'voice1',
  VOICE1_BACKGROUND = 'voice1Background',
  VOICE2 = 'voice2',
  VOICE2_BACKGROUND = 'voice2Background',
  GROUP = 'group',
  GROUP_BACKGROUND = 'groupBackground'
}

export function speakerIsVoice2(s: SpeakerEntity): boolean {
  return s === SpeakerEntity.VOICE2 || s === SpeakerEntity.VOICE2_BACKGROUND;
}

export function speakerIsGroup(s: SpeakerEntity): boolean {
  return s === SpeakerEntity.GROUP || s === SpeakerEntity.GROUP_BACKGROUND;
}

export function speakerIsBackground(s: SpeakerEntity): boolean {
  return s === SpeakerEntity.VOICE_BACKGROUND || s === SpeakerEntity.VOICE1_BACKGROUND
    || s === SpeakerEntity.VOICE2_BACKGROUND || s === SpeakerEntity.GROUP_BACKGROUND;
}

export function speakerIsWidthLimited(s: SpeakerEntity): boolean {
  return s !== SpeakerEntity.VOICE && s !== SpeakerEntity.VOICE_BACKGROUND;
}

/**
 * 逐字时间片（P4-01）。
 * begin/endInclusive 毫秒；charFirst..charLast 为整行文本的闭区间下标。
 */
export class Word {
  begin: number;
  endInclusive: number | null;
  charFirst: number;
  charLast: number;
  isRtl: boolean;

  constructor(begin: number, endInclusive: number | null, charFirst: number, charLast: number,
    isRtl: boolean) {
    this.begin = begin;
    this.endInclusive = endInclusive;
    this.charFirst = charFirst;
    this.charLast = charLast;
    this.isRtl = isRtl;
  }

  charCount(): number {
    return this.charLast - this.charFirst + 1;
  }

  timeCount(): number {
    return this.endInclusive === null ? 0 : this.endInclusive - this.begin + 1;
  }

  copyFrom(o: Word): void {
    this.begin = o.begin;
    this.endInclusive = o.endInclusive;
    this.charFirst = o.charFirst;
    this.charLast = o.charLast;
    this.isRtl = o.isRtl;
  }
}

/** 歌词行（P4-01） */
export class LyricLine {
  text: string;
  start: number;
  end: number;
  endIsImplicit: boolean;
  words: Word[] | null;
  speaker: SpeakerEntity | null;
  isTranslated: boolean;

  constructor(text: string, start: number, end: number, endIsImplicit: boolean,
    words: Word[] | null, speaker: SpeakerEntity | null, isTranslated: boolean) {
    this.text = text;
    this.start = start;
    this.end = end;
    this.endIsImplicit = endIsImplicit;
    this.words = words;
    this.speaker = speaker;
    this.isTranslated = isTranslated;
  }

  isClickable(): boolean {
    return this.text.trim().length > 0;
  }
}

/** 非同步文本行（P4-01） */
export class PlainLine {
  text: string;
  speaker: SpeakerEntity | null;

  constructor(text: string, speaker: SpeakerEntity | null) {
    this.text = text;
    this.speaker = speaker;
  }
}

/** 解析结果联合：同步歌词 或 非同步歌词（P4-01） */
export class SemanticLyrics {
  synced: boolean;
  lines: LyricLine[];
  plain: PlainLine[];

  private constructor(synced: boolean, lines: LyricLine[], plain: PlainLine[]) {
    this.synced = synced;
    this.lines = lines;
    this.plain = plain;
  }

  static syncedOf(lines: LyricLine[]): SemanticLyrics {
    return new SemanticLyrics(true, lines, []);
  }

  static unsyncedOf(plain: PlainLine[]): SemanticLyrics {
    return new SemanticLyrics(false, [], plain);
  }

  /** 统一视图：同步歌词映射为文本+演唱者 */
  asPlain(): PlainLine[] {
    if (!this.synced) {
      return this.plain;
    }
    const out: PlainLine[] = [];
    this.lines.forEach((l: LyricLine) => out.push(new PlainLine(l.text, l.speaker)));
    return out;
  }
}