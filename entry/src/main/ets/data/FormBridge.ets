/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import { formBindingData, formProvider } from '@kit.FormKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { PreferencesManager, PrefStrKey } from './PreferencesManager';

const LOG: Logger = new Logger('FormBridge');

/** 卡片快照：主应用与卡片之间的桥 */
export class FormCardState {
  title: string = '';
  artist: string = '';
  cover: string = '';
  playing: boolean = false;
}

export class FormBridge {
  /** 已添加卡片的 formId 列表 */
  static ids(): string[] {
    const raw: string = PreferencesManager.getString(PrefStrKey.FORM_IDS);
    if (raw.length === 0) {
      return [];
    }
    return raw.split(',').filter((id: string) => id.length > 0);
  }

  static add(id: string): void {
    const ids: string[] = FormBridge.ids();
    if (ids.indexOf(id) < 0) {
      ids.push(id);
      PreferencesManager.setString(PrefStrKey.FORM_IDS, ids.join(','));
    }
  }

  static remove(id: string): void {
    const ids: string[] = FormBridge.ids().filter((it: string) => it !== id);
    PreferencesManager.setString(PrefStrKey.FORM_IDS, ids.join(','));
  }

  /** 读取最近一次快照（卡片创建时用） */
  static state(): FormCardState {
    const raw: string = PreferencesManager.getString(PrefStrKey.FORM_STATE);
    const st: FormCardState = new FormCardState();
    if (raw.length === 0) {
      return st;
    }
    try {
      const obj = JSON.parse(raw) as FormCardState;
      st.title = obj.title ?? '';
      st.artist = obj.artist ?? '';
      st.cover = obj.cover ?? '';
      st.playing = obj.playing ?? false;
    } catch (err) {
      LOG.error('parse form state fail');
    }
    return st;
  }

  /** 播放状态变化时刷新所有已添加的卡片 */
  static publish(title: string, artist: string, playing: boolean, cover: string): void {
    const st: FormCardState = new FormCardState();
    st.title = title;
    st.artist = artist;
    st.cover = cover;
    st.playing = playing;
    PreferencesManager.setString(PrefStrKey.FORM_STATE, JSON.stringify(st));
    const ids: string[] = FormBridge.ids();
    if (ids.length === 0) {
      return;
    }
    const data: formBindingData.FormBindingData = FormBridge.bindingData(title, artist, playing, cover);
    for (let i: number = 0; i < ids.length; i++) {
      formProvider.updateForm(ids[i], data).catch((err: BusinessError): void => {
        LOG.error('updateForm fail code=' + err.code);
      });
    }
  }

  /**
   * 绑定数据：封面走 memory:// 共享内存通道。
   * 渲染进程读不到应用沙箱路径（GetAsset failed），故开 fd 随 formImages 投递；
   * fd 交给 Form Kit 管理，不手动 close，每次刷新重开。
   * 无封面/开失败时 cover 置空，卡片回退唱片占位。
   */
  static bindingData(title: string, artist: string, playing: boolean, cover: string):
    formBindingData.FormBindingData {
    const images: Record<string, number> = {};
    let coverName: string = '';
    if (cover.length > 0) {
      const base: string = cover.substring(cover.lastIndexOf('/') + 1);
      try {
        const file: fileIo.File = fileIo.openSync(cover);
        images[base] = file.fd;
        coverName = 'memory://' + base;
      } catch (err) {
        LOG.error('cover open fail ' + cover);
      }
    }
    return formBindingData.createFormBindingData({
      title: title,
      artist: artist,
      playing: playing,
      cover: coverName,
      formImages: images
    });
  }
}
