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

import { Flags } from '../../common/Flags';
import { LyricLine, PlainLine, SemanticLyrics, SpeakerEntity, Word } from './LyricModels';
import { splitBidirectionalWords } from './LyricBidi';
import { XmlAttr, XmlEvent, XmlKind, parseXmlEvents } from './TtmlXml';

const NS_TT = 'http://www.w3.org/ns/ttml';
const NS_TTM = 'http://www.w3.org/ns/ttml#metadata';
const NS_TTP = 'http://www.w3.org/ns/ttml#parameter';
const NS_ITUNES = 'http://itunes.apple.com/lyric-ttml-extensions';
const NS_ITUNES_INT = 'http://music.apple.com/lyric-ttml-internal';
const NS_XML = 'http://www.w3.org/XML/1998/namespace';

class TtmlError extends Error {
}

/** 事件游标：next/nextTag/skipElement */
class TtmlCursor {
  events: XmlEvent[];
  i: number = 0;

  constructor(events: XmlEvent[]) {
    this.events = events;
  }

  next(): XmlEvent | null {
    return this.i < this.events.length ? this.events[this.i++] : null;
  }

  /** 跳过纯空白文本，返回下一个标签事件 */
  nextTag(): XmlEvent | null {
    for (;;) {
      const e = this.next();
      if (e === null) {
        return null;
      }
      if (e.kind === XmlKind.TEXT && e.text.trim().length === 0) {
        continue;
      }
      return e;
    }
  }

  /** 跳过当前元素的剩余子树（调用时已消费起始标签） */
  skipElement(): void {
    let depth = 1;
    while (depth > 0) {
      const e = this.next();
      if (e === null) {
        throw new TtmlError('unexpected end of xml');
      }
      if (e.kind === XmlKind.START) {
        depth++;
      } else if (e.kind === XmlKind.END) {
        depth--;
      }
    }
  }
}

function attrOf(e: XmlEvent, ns: string | null, local: string): string | null {
  for (let i = 0; i < e.attrs.length; i++) {
    if (e.attrs[i].ns === ns && e.attrs[i].local === local) {
      return e.attrs[i].value;
    }
  }
  return null;
}

/** TTML 时间追踪器（P4-07）：frameRate/subFrameRate/tickRate/clock/offset/Apple 时间 */
class TtmlTimeTracker {
  private effectiveFrameRate: number;
  private subFrameRate: number;
  private tickRate: number;
  audioOffset: number | null = null;
  private isApple: boolean;
  private stack: TtmlLevel[] = [];

  constructor(tt: XmlEvent, isApple: boolean) {
    this.isApple = isApple;
    const frameRate = Number(attrOf(tt, NS_TTP, 'frameRate') ?? '30');
    const multiplierStr = attrOf(tt, NS_TTP, 'frameRateMultiplier');
    let multiplier = 1;
    if (multiplierStr !== null) {
      const parts = multiplierStr.split(' ');
      multiplier = Number(parts[0]) / Number(parts[1]);
    }
    this.effectiveFrameRate = frameRate * multiplier;
    this.subFrameRate = Number(attrOf(tt, NS_TTP, 'subFrameRate') ?? '1');
    this.tickRate = Number(attrOf(tt, NS_TTP, 'tickRate') ?? '1');
  }

  parseTimestampMs(input: string | null, offset: number, negative: boolean): number | null {
    if (input === null || input.length === 0) {
      return null;
    }
    const multiplier = negative && input.startsWith('-') ? -1 : 1;
    const value = multiplier === -1 ? input.substring(1) : input;
    if (this.isApple) {
      const appleMatch = /^(?:([0-9]+):)?(?:([0-9]+):)?([0-9]+(?:\.[0-9]+)?)?$/.exec(value);
      if (appleMatch !== null) {
        const hours = appleMatch[2] !== undefined && appleMatch[2].length > 0
          ? Number(appleMatch[1]) : 0;
        const minutes = appleMatch[2] !== undefined && appleMatch[2].length > 0
          ? Number(appleMatch[2]) : Number(appleMatch[1] ?? 0);
        const seconds = Number(appleMatch[3] ?? 0);
        // Apple 文件忽略帧偏移
        return ((hours * 3600000 + minutes * 60000 + seconds * 1000) + (this.audioOffset ?? 0))
          * multiplier;
      }
    } else {
      const clockMatch =
        /^([0-9]{2,}):([0-9]{2}):([0-9]{2})(?:(\.[0-9]+)|:([0-9]{2})(?:\.([0-9]+))?)?$/.exec(value);
      if (clockMatch !== null) {
        const hours = Number(clockMatch[1]);
        const minutes = Number(clockMatch[2]);
        const seconds = Number(clockMatch[3] + (clockMatch[4] ?? ''));
        const frameSecs = clockMatch[5] !== undefined ? Number(clockMatch[5]) / this.effectiveFrameRate
          : 0;
        const subFrameSecs = clockMatch[6] !== undefined
          ? Number(clockMatch[6]) / this.subFrameRate / this.effectiveFrameRate : 0;
        return ((hours * 3600000 + minutes * 60000
          + (seconds + frameSecs + subFrameSecs) * 1000) + offset + (this.audioOffset ?? 0))
          * multiplier;
      }
    }
    const offsetMatch = /^([0-9]+(?:\.[0-9]+)?)(h|m|s|ms|f|t)$/.exec(value);
    if (offsetMatch !== null) {
      let time = Number(offsetMatch[1]);
      const unit = offsetMatch[2];
      if (unit === 'h') {
        time *= 3600000;
      } else if (unit === 'm') {
        time *= 60000;
      } else if (unit === 's') {
        time *= 1000;
      } else if (unit === 'f') {
        time /= this.effectiveFrameRate / 1000;
      } else if (unit === 't') {
        time /= this.tickRate / 1000;
      }
      if (this.isApple) {
        return (Math.round(time) + (this.audioOffset ?? 0)) * multiplier;
      }
      return (Math.round(time) + offset + (this.audioOffset ?? 0)) * multiplier;
    }
    throw new TtmlError('can not understand ttml timestamp: ' + value);
  }

  private parseRange(cur: XmlEvent, offset: number): [number, number] | null {
    let begin = this.parseTimestampMs(attrOf(cur, null, 'begin'), offset, false);
    const dur = this.parseTimestampMs(attrOf(cur, null, 'dur'), 0, false);
    let end = this.parseTimestampMs(attrOf(cur, null, 'end'), offset, false);
    if ((begin === null && end === null) || (end === null && dur === null)
      || (begin === null && dur === null)) {
      return null;
    }
    if (begin === null && dur !== null) {
      begin = (end ?? 0) - dur;
    } else if (end === null && dur !== null && begin !== null) {
      end = begin + dur;
    }
    if (begin === null || end === null) {
      return null;
    }
    return [begin, end];
  }

  beginBlock(cur: XmlEvent): void {
    const tc = attrOf(cur, null, 'timeContainer');
    let isSeq = false;
    if (tc === 'par' || tc === null) {
      isSeq = false;
    } else if (tc === 'seq') {
      isSeq = true;
    } else {
      throw new TtmlError('unknown timeContainer value ' + tc);
    }
    const last = this.stack.length > 0 ? this.stack[this.stack.length - 1] : null;
    const range = this.parseRange(cur, last !== null ? last.seq ?? last.timeFirst ?? 0 : 0);
    const frange = range ?? (last !== null ? last.time : null);
    this.stack.push(new TtmlLevel(frange,
      (last !== null ? last.level : 0) + (range !== null ? 1 : 0),
      isSeq ? (frange !== null ? frange[0] : null) : null));
  }

  getTime(): [number, number] | null {
    return this.stack.length > 0 ? this.stack[this.stack.length - 1].time : null;
  }

  getLevel(): number {
    return this.stack.length > 0 ? this.stack[this.stack.length - 1].level : 0;
  }

  endBlock(): void {
    const removed = this.stack.pop();
    if (this.stack.length > 0) {
      const top = this.stack[this.stack.length - 1];
      top.seq = top.seq !== null
        ? (removed !== undefined && removed.time !== null ? removed.time[1] : null) : null;
    }
  }
}

class TtmlLevel {
  time: [number, number] | null;
  level: number;
  seq: number | null;

  constructor(time: [number, number] | null, level: number, seq: number | null) {
    this.time = time;
    this.level = level;
    this.seq = seq;
  }

  get timeFirst(): number | null {
    return this.time !== null ? this.time[0] : null;
  }
}

class TtmlText {
  text: string;
  time: [number, number] | null;
  role: string | null;

  constructor(text: string, time: [number, number] | null, role: string | null) {
    this.text = text;
    this.time = time;
    this.role = role;
  }
}

class TtmlP {
  texts: TtmlText[];
  time: [number, number] | null;
  agent: string | null;
  songPart: string | null;
  key: string | null;
  role: string | null;
  translated: boolean;

  constructor(texts: TtmlText[], time: [number, number] | null, agent: string | null,
    songPart: string | null, key: string | null, role: string | null, translated: boolean) {
    this.texts = texts;
    this.time = time;
    this.agent = agent;
    this.songPart = songPart;
    this.key = key;
    this.role = role;
    this.translated = translated;
  }
}

/** TTML 语义解析状态机（P4-08） */
class TtmlParserState {
  cursor: TtmlCursor;
  timer: TtmlTimeTracker;
  texts: TtmlText[] | null = null;
  paragraphs: TtmlP[] = [];

  constructor(cursor: TtmlCursor, timer: TtmlTimeTracker) {
    this.cursor = cursor;
    this.timer = timer;
  }

  parseEvent(cur: XmlEvent, time: [number, number] | null, level: number, plevel: number,
    agent: string | null, songPart: string | null, key: string | null,
    role: string | null): void {
    if (cur.kind === XmlKind.TEXT) {
      if (cur.text.trim().length === 0 && cur.text.includes('\n')) {
        return;
      }
      if (this.texts === null) {
        if (cur.text.trim().length > 0) {
          throw new TtmlError('text not allowed here (forgot <p>?)');
        }
        return;
      }
      if (level <= plevel) {
        time = null;
      }
      this.texts.push(new TtmlText(cur.text, time, role));
      return;
    }
    if (cur.kind !== XmlKind.START) {
      throw new TtmlError('expected start tag or text');
    }
    if (cur.local !== 'span') {
      const a = attrOf(cur, NS_TTM, 'agent');
      if (a !== null) {
        agent = a;
      }
    }
    const r = attrOf(cur, NS_TTM, 'role');
    if (r !== null) {
      role = r;
    }
    this.timer.beginBlock(cur);
    time = this.timer.getTime();
    level = this.timer.getLevel();
    let isP = false;
    if (cur.local === 'div') {
      const sp = attrOf(cur, NS_ITUNES, 'song-part') ?? attrOf(cur, NS_ITUNES_INT, 'songPart');
      if (sp !== null) {
        songPart = sp;
      }
    } else if (cur.local === 'p') {
      const k = attrOf(cur, NS_ITUNES_INT, 'key');
      if (k !== null) {
        key = k;
      }
      this.texts = [];
      isP = true;
      plevel = level;
    } else if (cur.local !== 'body' && cur.local !== 'span') {
      throw new TtmlError('unknown tag ' + cur.local);
    }
    for (;;) {
      const e = this.cursor.next();
      if (e === null) {
        throw new TtmlError('unexpected end of xml');
      }
      if (e.kind === XmlKind.END) {
        break;
      }
      if (e.kind === XmlKind.START) {
        plevel = level;
      }
      this.parseEvent(e, time, level, plevel, agent, songPart, key, role);
    }
    this.timer.endBlock();
    if (isP) {
      while (this.texts !== null && this.texts.length > 0 && this.texts[0].text.trim().length === 0) {
        this.texts.shift();
      }
      while (this.texts !== null && this.texts.length > 0
        && this.texts[this.texts.length - 1].text.trim().length === 0) {
        this.texts.pop();
      }
      if (this.texts !== null) {
        this.paragraphs.push(new TtmlP(this.texts, time, agent, songPart, key, role, false));
        this.texts = null;
      }
    }
  }
}

const SPATIAL_MIMES = ['audio/ac3', 'audio/e-ac3', 'audio/ac4'];

/** 翻译回填条目：语言 + 按行分组内容 */
class TtmlMergeEntry {
  lang: string;
  byLine: Map<string, [string | null, string][]>;

  constructor(lang: string, byLine: Map<string, [string | null, string][]>) {
    this.lang = lang;
    this.byLine = byLine;
  }
}

/**
 * TTML 解析入口（P4-07/08）。
 * 非 TTML 结构返回 null；audioMimeType 影响 spatial 音频偏移判定。
 */
export function parseTtml(audioMimeType: string | null, lyricText: string): SemanticLyrics | null {
  const formatted = lyricText.replace(/&(?!#?[a-zA-Z0-9]+;)/g, '&amp;');
  let events: XmlEvent[];
  try {
    events = parseXmlEvents(formatted);
  } catch (err) {
    return null;
  }
  const cursor = new TtmlCursor(events);
  const people = new Map<string, string[]>();
  const peopleToType = new Map<string, string>();
  const itunesTransliterations = new Map<string, Map<string, [string | null, string][]>>();
  const itunesTranslations = new Map<string, Map<string, [string | null, string][]>>();
  let tt: XmlEvent;
  try {
    const first = cursor.nextTag();
    if (first === null || first.kind !== XmlKind.START || first.local !== 'tt' || first.ns !== NS_TT) {
      return null;
    }
    tt = first;
  } catch (err) {
    return null;
  }
  const timing = attrOf(tt, NS_ITUNES_INT, 'timing');
  let hasItunes = timing !== null;
  if (!hasItunes) {
    tt.nsDeclared.forEach((uri: string) => {
      if (uri === NS_ITUNES || uri === NS_ITUNES_INT || uri === 'http://music.apple.com/lyrics') {
        hasItunes = true;
      }
    });
  }
  const timer = new TtmlTimeTracker(tt, hasItunes);
  try {
    const second = cursor.nextTag();
    if (second === null) {
      return null;
    }
    if (second.kind === XmlKind.END && second.ns === NS_TT && second.local === 'tt') {
      return null;
    }
    if (second.kind !== XmlKind.START || second.ns !== NS_TT) {
      return null;
    }
    if (second.local !== 'body') {
      // 可选的 <head>
      if (second.local !== 'head') {
        return null;
      }
      for (;;) {
        const e = cursor.nextTag();
        if (e === null || (e.kind === XmlKind.END && e.local === 'head')) {
          break;
        }
        if (e.local === 'metadata') {
          for (;;) {
            const m = cursor.nextTag();
            if (m === null || (m.kind === XmlKind.END && m.local === 'metadata')) {
              break;
            }
            if (m.ns === NS_TTM && m.local === 'agent') {
              const id = attrOf(m, NS_XML, 'id');
              const type = attrOf(m, null, 'type');
              const list = people.get(type ?? '');
              if (list === undefined) {
                people.set(type ?? '', []);
              }
              people.get(type ?? '')!.push(id ?? '');
              if (id !== null) {
                peopleToType.set(id, type ?? '');
              }
              for (;;) {
                const a = cursor.nextTag();
                if (a === null || (a.kind === XmlKind.END && a.local === 'agent')) {
                  break;
                }
                if (!(a.ns === NS_TTM && a.local === 'name')) {
                  throw new TtmlError('expected ttm:name in agent');
                }
                const t = cursor.next();
                if (t === null || t.kind !== XmlKind.TEXT) {
                  throw new TtmlError('expected text in ttm:name');
                }
                const tEnd = cursor.next();
                if (tEnd === null || tEnd.kind !== XmlKind.END) {
                  throw new TtmlError('expected end in ttm:name');
                }
              }
            } else if (m.local === 'iTunesMetadata') {
              for (;;) {
                const it = cursor.nextTag();
                if (it === null || (it.kind === XmlKind.END && it.local === 'iTunesMetadata')) {
                  break;
                }
                if (it.local === 'songwriters') {
                  for (;;) {
                    const s = cursor.nextTag();
                    if (s === null || (s.kind === XmlKind.END && s.local === 'songwriters')) {
                      break;
                    }
                    if (s.local === 'songwriter') {
                      const st = cursor.next();
                      if (st === null || st.kind !== XmlKind.TEXT) {
                        throw new TtmlError('expected text in songwriter');
                      }
                      const se = cursor.next();
                      if (se === null || se.kind !== XmlKind.END) {
                        throw new TtmlError('expected end in songwriter');
                      }
                    } else {
                      cursor.skipElement();
                    }
                  }
                } else if (it.local === 'audio') {
                  const role = attrOf(it, null, 'role');
                  const isSpatial = SPATIAL_MIMES.indexOf(audioMimeType ?? '') >= 0;
                  const apply = role === 'spatial' ? isSpatial
                    : role === 'ext-not-spatial' ? !isSpatial : role === 'ext-always' ? true : false;
                  if (role !== 'spatial' && role !== 'ext-not-spatial' && role !== 'ext-always') {
                    throw new TtmlError('unsupported offset role ' + role);
                  }
                  if (apply) {
                    const parsed = timer.parseTimestampMs(attrOf(it, null, 'lyricOffset'), 0, true);
                    timer.audioOffset = (timer.audioOffset ?? 0) + (parsed ?? 0);
                  }
                  cursor.skipElement();
                } else if (it.local === 'translations' || it.local === 'transliterations') {
                  for (;;) {
                    const tr = cursor.nextTag();
                    if (tr === null
                      || (tr.kind === XmlKind.END
                        && (tr.local === 'translations' || tr.local === 'transliterations'))) {
                      break;
                    }
                    if (tr.local !== 'translation' && tr.local !== 'transliteration') {
                      throw new TtmlError('expected translation');
                    }
                    if (tr.local === 'translation') {
                      const type = attrOf(tr, null, 'type');
                      if (type !== 'subtitle') {
                        throw new TtmlError('unsupported translation type ' + type);
                      }
                    }
                    const lang = attrOf(tr, NS_XML, 'lang');
                    const translationsOut = new Map<string, [string | null, string][]>();
                    for (;;) {
                      const x = cursor.nextTag();
                      if (x === null || (x.kind === XmlKind.END && (x.local === 'translation'
                        || x.local === 'transliteration'))) {
                        break;
                      }
                      if (x.local !== 'text') {
                        throw new TtmlError('expected text');
                      }
                      const forAttr = attrOf(x, null, 'for');
                      if (forAttr === null) {
                        throw new TtmlError('missing for attribute');
                      }
                      const roleStack: string[] = [];
                      // text 内部：span 角色栈 + 文本
                      let depth = 1;
                      while (depth > 0) {
                        const inner = cursor.next();
                        if (inner === null) {
                          throw new TtmlError('unexpected end in text');
                        }
                        if (inner.kind === XmlKind.TEXT) {
                          const list = translationsOut.get(forAttr);
                          if (list === undefined) {
                            translationsOut.set(forAttr, []);
                          }
                          translationsOut.get(forAttr)!
                            .push([roleStack.length > 0 ? roleStack[roleStack.length - 1] : null,
                              inner.text]);
                        } else if (inner.kind === XmlKind.START && inner.local === 'span') {
                          const role = attrOf(inner, NS_TTM, 'role');
                          roleStack.push(role ?? '');
                          depth++;
                        } else if (inner.kind === XmlKind.END && inner.local === 'span'
                          && roleStack.length > 0) {
                          roleStack.pop();
                          depth--;
                        } else if (inner.kind === XmlKind.END && inner.local === 'text'
                          && roleStack.length === 0) {
                          depth--;
                        } else {
                          throw new TtmlError('wrong event in text');
                        }
                      }
                    }
                    if (tr.local === 'translation') {
                      itunesTranslations.set(lang ?? '', translationsOut);
                    } else {
                      itunesTransliterations.set(lang ?? '', translationsOut);
                    }
                  }
                } else {
                  cursor.skipElement();
                }
              }
            } else {
              cursor.skipElement();
            }
          }
        } else {
          cursor.skipElement();
        }
      }
    }
    // body（second 即 body 时不再前进游标）
    const body: XmlEvent | null = second.local === 'body' ? second : cursor.nextTag();
    if (body === null || body.kind !== XmlKind.START || body.local !== 'body'
      || body.ns !== NS_TT) {
      return null;
    }
    const state = new TtmlParserState(cursor, timer);
    state.parseEvent(body, null, 0, 0, null, null, null, null);
    // x-bg 拆行
    const paragraphs = state.paragraphs.flatMap((p: TtmlP): TtmlP[] => {
      if (p.texts.length === 0) {
        return [p];
      }
      const out: TtmlP[] = [];
      let idx = p.texts.findIndex((t: TtmlText) => t.role !== p.texts[0].role);
      let cur = 0;
      do {
        if (cur === 0 && idx === -1
          && !(p.texts[0].text.startsWith('(') && p.texts[p.texts.length - 1].text.endsWith(')')
            && (p.texts[0].role ?? p.role) === 'x-bg')) {
          out.push(new TtmlP(p.texts, p.time, p.agent, p.songPart, p.key,
            p.texts[0].role ?? p.role, p.translated));
        } else {
          while ((cur < idx || (idx === -1 && cur < p.texts.length))
            && p.texts[cur].text.trim().length === 0) {
            cur++;
          }
          let iIdx = idx;
          while (cur < iIdx && iIdx > 0 && p.texts[iIdx - 1].text.trim().length === 0) {
            iIdx--;
          }
          const end = iIdx === -1 ? p.texts.length : iIdx;
          if (cur < end) {
            const t = p.texts.slice(cur, end);
            if (t[0].text.startsWith('(') && t[t.length - 1].text.endsWith(')')
              && (t[0].role ?? p.role) === 'x-bg') {
              t[0] = new TtmlText(t[0].text.substring(1), t[0].time, t[0].role);
              const last = t[t.length - 1];
              t[t.length - 1] = new TtmlText(last.text.substring(0, last.text.length - 1),
                last.time, last.role);
            }
            const lastTime = t[t.length - 1].time;
            const firstTime = t[0].time;
            out.push(new TtmlP(t,
              lastTime !== null && firstTime !== null ? [firstTime[0], lastTime[1]] : p.time,
              p.agent, p.songPart, p.key, t[0].role ?? p.role, p.translated));
          }
        }
        cur = idx;
        if (cur !== -1) {
          idx = p.texts.slice(cur).findIndex((t: TtmlText) => t.role !== p.texts[cur].role);
          if (idx !== -1) {
            idx += cur;
          }
        }
      } while (cur !== -1);
      return out;
    });
    // 翻译/转写回填
    const mergeMaps: TtmlMergeEntry[] = [];
    itunesTransliterations.forEach((v: Map<string, [string | null, string][]>, k: string) =>
      mergeMaps.push(new TtmlMergeEntry(k, v)));
    itunesTranslations.forEach((v: Map<string, [string | null, string][]>, k: string) =>
      mergeMaps.push(new TtmlMergeEntry(k, v)));
    mergeMaps.forEach((entry: TtmlMergeEntry) => {
      entry.byLine.forEach((list: [string | null, string][], key: string) => {
        const indices: number[] = [];
        paragraphs.forEach((p: TtmlP, i: number) => {
          if (p.key === key) {
            indices.push(i);
          }
        });
        if (indices.length === list.length) {
          let offset = 0;
          list.forEach((roleAndText: [string | null, string], occurrenceIndex: number) => {
            const untranslated = paragraphs[indices[occurrenceIndex] + offset];
            if (untranslated.role !== roleAndText[0]) {
              throw new TtmlError('translation role is different');
            }
            const text = roleAndText[0] === 'x-bg' && roleAndText[1].startsWith('(')
              && roleAndText[1].endsWith(')')
              ? roleAndText[1].substring(1, roleAndText[1].length - 1) : roleAndText[1];
            paragraphs.splice(indices[occurrenceIndex] + ++offset, 0,
              new TtmlP([new TtmlText(text, null, null)], untranslated.time, untranslated.agent,
                untranslated.songPart, untranslated.key, null, true));
          });
        } else if (indices.length > 1 && list.length === 1 && list[0][0] === null) {
          let idx = indices[indices.length - 1];
          for (let i = indices.length - 1; i >= 0; i--) {
            if (paragraphs[indices[i]].role === null) {
              idx = indices[i];
              break;
            }
          }
          paragraphs.splice(idx + 1, 0,
            new TtmlP([new TtmlText(list[0][1], null, null)], paragraphs[idx].time,
              paragraphs[idx].agent, paragraphs[idx].songPart, paragraphs[idx].key, null, true));
        } else {
          throw new TtmlError('translation count is different');
        }
      });
    });
    // 智能左右侧（Flags.TTML_AGENT_SMART_SIDES）
    let pToSide: Map<number, boolean> | null = null;
    if (Flags.TTML_AGENT_SMART_SIDES) {
      pToSide = new Map<number, boolean>();
      let agent: string | null = paragraphs.length > 0 ? paragraphs[0].agent : null;
      let side = paragraphs.length > 0
        && paragraphs[0].agent !== null && peopleToType.get(paragraphs[0].agent) === 'other';
      paragraphs.forEach((p: TtmlP, i: number) => {
        if (peopleToType.get(p.agent ?? '') !== 'group') {
          if (agent !== p.agent) {
            agent = p.agent;
            side = !side;
          }
          pToSide!.set(i, side);
        }
      });
      let countLeft = 0;
      let countRight = 0;
      pToSide.forEach((v: boolean) => {
        if (v) {
          countRight++;
        } else {
          countLeft++;
        }
      });
      if (countRight * 100 >= (countLeft + countRight) * 85) {
        const keys: number[] = [];
        pToSide.forEach((_: boolean, k: number) => keys.push(k));
        keys.forEach((k: number) => pToSide!.set(k, !pToSide!.get(k)!));
      }
    }
    const hasAtLeastTwoPeople = (people.get('person') ?? []).length > 1;
    const computeVoice2 = (p: TtmlP, j: number): boolean => {
      if (pToSide !== null) {
        return peopleToType.get(p.agent ?? '') !== 'group' && (pToSide.get(j) ?? false);
      }
      if (p.agent === null) {
        return false;
      }
      const type = peopleToType.get(p.agent);
      const list = people.get(type ?? '');
      if (list === undefined) {
        throw new TtmlError('expected to find agent ' + p.agent);
      }
      const isOther = type === 'other';
      return list.indexOf(p.agent) % 2 === (isOther ? 0 : 1);
    };
    const speakerOf = (p: TtmlP, voice2: boolean, synced: boolean): SpeakerEntity => {
      const isBg = p.role === 'x-bg';
      const isGroup = peopleToType.get(p.agent ?? '') === 'group';
      const isOther = peopleToType.get(p.agent ?? '') === 'other';
      // 同步歌词只认双人规则；非同步另计 other 角色
      const multi = synced ? hasAtLeastTwoPeople : (hasAtLeastTwoPeople || isOther);
      if (isGroup && isBg) {
        return SpeakerEntity.GROUP_BACKGROUND;
      }
      if (isGroup) {
        return SpeakerEntity.GROUP;
      }
      if (voice2 && isBg) {
        return SpeakerEntity.VOICE2_BACKGROUND;
      }
      if (voice2) {
        return SpeakerEntity.VOICE2;
      }
      if (multi && isBg) {
        return SpeakerEntity.VOICE1_BACKGROUND;
      }
      if (multi) {
        return SpeakerEntity.VOICE1;
      }
      if (isBg) {
        return SpeakerEntity.VOICE_BACKGROUND;
      }
      return SpeakerEntity.VOICE;
    };
    const anyTime = paragraphs.find((p: TtmlP) => p.time !== null);
    if (anyTime === undefined) {
      const plain = paragraphs.map((p: TtmlP, j: number): PlainLine => {
        let text = '';
        p.texts.forEach((t: TtmlText) => text += t.text);
        return new PlainLine(text, speakerOf(p, computeVoice2(p, j), false));
      });
      return SemanticLyrics.unsyncedOf(plain);
    }
    const lines = paragraphs.map((p: TtmlP, j: number): LyricLine => {
      let text = '';
      const ranges: [number, number][] = [];
      p.texts.forEach((t: TtmlText) => {
        const start = text.length;
        text += t.text;
        ranges.push([start, text.length - 1]);
      });
      // timing="Line" 时不使用词级时间
      let theWords: Word[] | null = null;
      if (timing !== 'Line') {
        const w: Word[] = [];
        p.texts.forEach((t: TtmlText, i: number) => {
          if (t.time !== null) {
            w.push(new Word(t.time[0], t.time[1], ranges[i][0], ranges[i][1], false));
          }
        });
        if (w.length > 0) {
          theWords = w;
        }
      }
      const voice2 = computeVoice2(p, j);
      if (p.time === null) {
        throw new TtmlError('paragraph time is null');
      }
      const next = paragraphs[j + 1] !== undefined ? paragraphs[j + 1].time : null;
      const endIsImplicit = theWords === null && next !== null
        && (p.time[1] === next[0] || p.time[1] === next[0] - 1);
      return new LyricLine(text, p.time[0], p.time[1], endIsImplicit, theWords,
        speakerOf(p, voice2, true), p.translated);
    });
    const result = SemanticLyrics.syncedOf(lines);
    splitBidirectionalWords(result.lines);
    return result;
  } catch (err) {
    return null;
  }
}