/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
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

/**
 * P3-37 多队列（实验性，对应安卓 MultiQueue 的可移植核心）：
 * 队列注册表纯逻辑 —— 新建/切换/删除/置顶（10 小时过期）。
 * 播放服务持有每个队列的曲目快照，切换队列时停放/载入。
 */

/** 置顶有效期：10 小时（对应安卓 MultiQueue 置顶过期） */
export const PIN_TTL_MS: number = 10 * 3600 * 1000;

/** 置顶是否已过期 */
export function pinExpired(pinnedAt: number, now: number): boolean {
  return pinnedAt !== 0 && now - pinnedAt >= PIN_TTL_MS;
}

/** 单个队列槽位 */
export class QueueSlot {
  id: number = 0;
  name: string = '';
  /** 置顶时间戳（0 = 未置顶） */
  pinnedAt: number = 0;
}

/** 队列面板展示项 */
export class SlotView {
  id: number = 0;
  name: string = '';
  active: boolean = false;
  pinned: boolean = false;
  empty: boolean = true;
}

/** 多队列注册表（纯逻辑，单测用） */
export class MultiQueueBoard {
  slots: QueueSlot[] = [];
  activeId: number = 0;
  private nextId: number = 1;

  /** 初始化默认队列 */
  ensureDefault(): QueueSlot {
    if (this.slots.length === 0) {
      return this.create();
    }
    return this.active();
  }

  active(): QueueSlot {
    for (let i = 0; i < this.slots.length; i++) {
      if (this.slots[i].id === this.activeId) {
        return this.slots[i];
      }
    }
    return this.slots[0];
  }

  /** 新建空队列并置为活动 */
  create(): QueueSlot {
    const slot: QueueSlot = new QueueSlot();
    slot.id = this.nextId;
    this.nextId++;
    slot.name = `队列 ${this.slots.length + 1}`;
    this.slots.push(slot);
    this.activeId = slot.id;
    return slot;
  }

  /** 切换到指定队列（不存在返回 false） */
  switchTo(id: number): boolean {
    for (let i = 0; i < this.slots.length; i++) {
      if (this.slots[i].id === id) {
        this.activeId = id;
        return true;
      }
    }
    return false;
  }

  /** 删除队列：活动队列与置顶队列不可删 */
  remove(id: number): boolean {
    if (id === this.activeId) {
      return false;
    }
    const slot: QueueSlot | undefined = this.find(id);
    if (slot === undefined || slot.pinnedAt !== 0) {
      return false;
    }
    for (let i = 0; i < this.slots.length; i++) {
      if (this.slots[i].id === id) {
        this.slots.splice(i, 1);
        return true;
      }
    }
    return false;
  }

  /** 置顶/取消置顶；置顶过期自动取消 */
  togglePin(id: number, now: number): boolean {
    const slot: QueueSlot | undefined = this.find(id);
    if (slot === undefined) {
      return false;
    }
    slot.pinnedAt = (slot.pinnedAt === 0 || pinExpired(slot.pinnedAt, now)) ? now : 0;
    return true;
  }

  /** 清理过期置顶（每次面板打开时调用） */
  sweepExpiredPins(now: number): void {
    for (let i = 0; i < this.slots.length; i++) {
      const slot: QueueSlot = this.slots[i];
      if (pinExpired(slot.pinnedAt, now)) {
        slot.pinnedAt = 0;
      }
    }
  }

  find(id: number): QueueSlot | undefined {
    for (let i = 0; i < this.slots.length; i++) {
      if (this.slots[i].id === id) {
        return this.slots[i];
      }
    }
    return undefined;
  }
}