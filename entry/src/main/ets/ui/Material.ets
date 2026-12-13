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

import uiMaterial from '@ohos.arkui.uiMaterial';

/**
 * 沉浸光感材质。
 * 支持时返回系统材质，由 systemMaterial() 生效；不支持时返回 undefined，
 * 调用方保留原有的半透明/模糊样式作为降级。
 */
export class MaterialKit {
  private static supported: boolean | null = null;

  static isSupported(): boolean {
    if (MaterialKit.supported === null) {
      try {
        MaterialKit.supported = uiMaterial.isImmersiveMaterialSupported();
        const info: uiMaterial.MaterialInfo = uiMaterial.getMaterialInfo();
        const level: uiMaterial.MaterialLevel = uiMaterial.getGlobalMaterialLevel();
        console.info('MaterialKit supported=' + String(MaterialKit.supported) +
          ' state=' + String(info.state) + ' type=' + String(info.type) + ' level=' + String(level));
      } catch (err) {
        MaterialKit.supported = false;
      }
    }
    return MaterialKit.supported;
  }

  /** 浮层胶囊：通透一些 */
  static thin(tint?: ResourceColor): uiMaterial.Material | undefined {
    if (!MaterialKit.isSupported()) {
      return undefined;
    }
    try {
      return new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.THIN,
        materialColor: tint,
        applyShadow: true,
        interactive: true,
        lightEffect: { color: '#33FF5C7A' }
      });
    } catch (err) {
      return undefined;
    }
  }

  /** 常规卡片 */
  static regular(tint?: ResourceColor): uiMaterial.Material | undefined {
    if (!MaterialKit.isSupported()) {
      return undefined;
    }
    try {
      return new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.REGULAR,
        materialColor: tint,
        applyShadow: true,
        interactive: false
      });
    } catch (err) {
      return undefined;
    }
  }

  /** 强调色材质（播放控制区） */
  static accented(tint?: ResourceColor): uiMaterial.Material | undefined {
    if (!MaterialKit.isSupported()) {
      return undefined;
    }
    try {
      return new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        materialColor: tint,
        applyShadow: true,
        interactive: true,
        lightEffect: { color: '#66FF5C7A' }
      });
    } catch (err) {
      return undefined;
    }
  }

  /**
   * 顶部悬浮标题栏材质：按规范顶部悬浮取 ULTRA_THIN，关闭自带阴影。
   * 仅在 Navigation/NavDestination 标题栏区域内生效。
   */
  static topBar(): uiMaterial.Material | undefined {
    if (!MaterialKit.isSupported()) {
      return undefined;
    }
    try {
      return new uiMaterial.ImmersiveMaterial({
        style: uiMaterial.ImmersiveStyle.ULTRA_THIN,
        applyShadow: false
      });
    } catch (err) {
      return undefined;
    }
  }
}
