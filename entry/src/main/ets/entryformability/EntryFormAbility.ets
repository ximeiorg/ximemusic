/*
 * Xime Music — HarmonyOS port of Gramophone (GPL-3.0-or-later).
 * Copyright (C) 2025 The Gramophone authors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 */

import { formBindingData, FormExtensionAbility, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../common/Logger';
import { FormBridge, FormCardState } from '../data/FormBridge';
import { PreferencesManager } from '../data/PreferencesManager';

const LOG: Logger = new Logger('FormAbility');

/** 桌面播放卡片：创建/刷新/移除 */
export default class EntryFormAbility extends FormExtensionAbility {
  onAddForm(want: Want): formBindingData.FormBindingData {
    // 卡片扩展是独立进程：PreferencesManager 的 store 需在本进程单独 init（幂等）
    PreferencesManager.init(this.context);
    const id: string = want.parameters?.[formInfo.FormParam.IDENTITY_KEY] as string;
    if (id !== undefined && id.length > 0) {
      FormBridge.add(id);
    }
    const st: FormCardState = FormBridge.state();
    LOG.info('card added ' + id);
    return FormBridge.bindingData(st.title, st.artist, st.playing, st.cover);
  }

  onUpdateForm(formId: string): void {
    PreferencesManager.init(this.context);
    const st: FormCardState = FormBridge.state();
    formProvider.updateForm(formId, FormBridge.bindingData(st.title, st.artist, st.playing, st.cover))
      .catch((err: BusinessError): void => {
        LOG.error('update fail code=' + err.code);
      });
  }

  onRemoveForm(formId: string): void {
    FormBridge.remove(formId);
  }
}
