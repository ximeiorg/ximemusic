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
 * 面向 TTML 的迷你 XML 事件流解析器（P4-07/08 基建）。
 * 只产出 start/end/text 三类事件；命名空间在 start 事件上按前缀解析。
 */
export enum XmlKind {
  START,
  END,
  TEXT
}

export class XmlAttr {
  ns: string | null;
  local: string;
  value: string;

  constructor(ns: string | null, local: string, value: string) {
    this.ns = ns;
    this.local = local;
    this.value = value;
  }
}

export class XmlEvent {
  kind: XmlKind;
  prefix: string;
  local: string;
  ns: string | null;
  attrs: XmlAttr[];
  text: string;
  /** 该标签上声明的命名空间（前缀→URI） */
  nsDeclared: Map<string, string>;

  constructor(kind: XmlKind) {
    this.kind = kind;
    this.prefix = '';
    this.local = '';
    this.ns = null;
    this.attrs = [];
    this.text = '';
    this.nsDeclared = new Map<string, string>();
  }
}

function decodeEntities(s: string): string {
  return s.replace(/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos);/g,
    (whole: string, ent: string) => {
      if (ent === 'amp') {
        return '&';
      }
      if (ent === 'lt') {
        return '<';
      }
      if (ent === 'gt') {
        return '>';
      }
      if (ent === 'quot') {
        return '"';
      }
      if (ent === 'apos') {
        return "'";
      }
      if (ent.startsWith('#x') || ent.startsWith('#X')) {
        return String.fromCodePoint(parseInt(ent.substring(2), 16));
      }
      if (ent.startsWith('#')) {
        return String.fromCodePoint(parseInt(ent.substring(1), 10));
      }
      return whole;
    });
}

export class QName {
  prefix: string;
  local: string;

  constructor(prefix: string, local: string) {
    this.prefix = prefix;
    this.local = local;
  }
}

function splitQName(name: string): QName {
  const idx = name.indexOf(':');
  if (idx === -1) {
    return new QName('', name);
  }
  return new QName(name.substring(0, idx), name.substring(idx + 1));
}

/**
 * 解析 XML 文本为事件列表。结构不合法时抛错（由调用方捕获判定非 TTML）。
 */
export function parseXmlEvents(xml: string): XmlEvent[] {
  const events: XmlEvent[] = [];
  // 命名空间栈：每项为 前缀→URI 映射
  const nsStack: Map<string, string>[] = [];
  let i = 0;
  while (i < xml.length) {
    const lt = xml.indexOf('<', i);
    if (lt === -1) {
      const text = decodeEntities(xml.substring(i));
      if (text.length > 0) {
        const e = new XmlEvent(XmlKind.TEXT);
        e.text = text;
        events.push(e);
      }
      break;
    }
    if (lt > i) {
      const text = decodeEntities(xml.substring(i, lt));
      if (text.length > 0) {
        const e = new XmlEvent(XmlKind.TEXT);
        e.text = text;
        events.push(e);
      }
    }
    if (xml.startsWith('<!--', lt)) {
      const close = xml.indexOf('-->', lt);
      i = close === -1 ? xml.length : close + 3;
      continue;
    }
    if (xml.startsWith('<?', lt)) {
      const close = xml.indexOf('?>', lt);
      i = close === -1 ? xml.length : close + 2;
      continue;
    }
    if (xml.startsWith('<![CDATA[', lt)) {
      const close = xml.indexOf(']]>', lt);
      const end = close === -1 ? xml.length : close;
      const e = new XmlEvent(XmlKind.TEXT);
      e.text = xml.substring(lt + 9, end);
      events.push(e);
      i = close === -1 ? xml.length : close + 3;
      continue;
    }
    // 标签
    let j = lt + 1;
    const isEnd = xml[j] === '/';
    if (isEnd) {
      j++;
    }
    // 读名称
    let nameEnd = j;
    while (nameEnd < xml.length && !/[\s/>]/.test(xml[nameEnd])) {
      nameEnd++;
    }
    const rawName = xml.substring(j, nameEnd);
    // 读属性
    const attrs: XmlAttr[] = [];
    const nsDeclared = new Map<string, string>();
    let k = nameEnd;
    while (k < xml.length) {
      // 跳空白
      while (k < xml.length && /\s/.test(xml[k])) {
        k++;
      }
      if (k >= xml.length) {
        break;
      }
      if (xml[k] === '>' || (xml[k] === '/' && xml[k + 1] === '>')) {
        break;
      }
      // 属性名
      let aEnd = k;
      while (aEnd < xml.length && !/[=\s/>]/.test(xml[aEnd])) {
        aEnd++;
      }
      const aName = xml.substring(k, aEnd);
      k = aEnd;
      while (k < xml.length && /\s/.test(xml[k])) {
        k++;
      }
      let value = '';
      if (xml[k] === '=') {
        k++;
        while (k < xml.length && /\s/.test(xml[k])) {
          k++;
        }
        const quote = xml[k];
        if (quote === '"' || quote === "'") {
          const close = xml.indexOf(quote, k + 1);
          value = decodeEntities(xml.substring(k + 1, close));
          k = close + 1;
        } else {
          let vEnd = k;
          while (vEnd < xml.length && !/[\s>]/.test(xml[vEnd])) {
            vEnd++;
          }
          value = decodeEntities(xml.substring(k, vEnd));
          k = vEnd;
        }
      }
      const qname = splitQName(aName);
      const aPrefix = qname.prefix;
      const aLocal = qname.local;
      if (aName === 'xmlns') {
        nsDeclared.set('', value); // 默认命名空间声明
      } else if (aPrefix === 'xmlns') {
        nsDeclared.set(aLocal, value);
      } else {
        // 无前缀属性不继承默认命名空间（XML 规范：默认 ns 只作用于元素）
        const ns = aPrefix === '' ? null : resolveNs(aPrefix, nsStack, nsDeclared);
        attrs.push(new XmlAttr(ns, aLocal, value));
      }
    }
    // 闭合 '>' 或 '/>'
    while (k < xml.length && xml[k] !== '>') {
      k++;
    }
    const selfClose = xml[k - 1] === '/';
    i = k + 1;
    const qn = splitQName(rawName);
    const prefix = qn.prefix;
    const local = qn.local;
    const e = new XmlEvent(isEnd ? XmlKind.END : XmlKind.START);
    e.prefix = prefix;
    e.local = local;
    e.attrs = attrs;
    e.nsDeclared = nsDeclared;
    if (isEnd) {
      const top = nsStack.length > 0 ? nsStack[nsStack.length - 1] : null;
      e.ns = top !== null ? top.get(prefix) ?? null : null;
      if (nsStack.length > 0) {
        nsStack.pop();
      }
    } else {
      // 元素命名空间：前缀映射（含本标签声明与继承）
      const ns = resolveNs(prefix, nsStack, nsDeclared);
      e.ns = ns;
      nsStack.push(nsDeclared);
      if (selfClose) {
        // 自闭合标签补一个 end 事件
        const endEv = new XmlEvent(XmlKind.END);
        endEv.prefix = prefix;
        endEv.local = local;
        endEv.ns = ns;
        endEv.attrs = attrs;
        endEv.nsDeclared = nsDeclared;
        events.push(e);
        events.push(endEv);
        nsStack.pop();
        continue;
      }
    }
    events.push(e);
  }
  return events;
}

function resolveNs(prefix: string, stack: Map<string, string>[],
  declared: Map<string, string>): string | null {
  if (declared.has(prefix)) {
    return declared.get(prefix)!;
  }
  for (let i = stack.length - 1; i >= 0; i--) {
    if (stack[i].has(prefix)) {
      return stack[i].get(prefix)!;
    }
  }
  return null;
}