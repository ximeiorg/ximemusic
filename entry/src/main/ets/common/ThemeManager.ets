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

import { ConfigurationConstant, common } from '@kit.AbilityKit';
import resourceManager from '@ohos.resourceManager';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from './Logger';
import { PreferencesManager, PrefStrKey, PrefBoolKey } from '../data/PreferencesManager';

const LOG: Logger = new Logger('Theme');

/** theme_mode 偏好取值 */
export class ThemeModes {
  static readonly FOLLOW_SYSTEM: string = '0';
  static readonly DARK: string = '1';
  static readonly LIGHT: string = '2';
}

/**
 * 主题管理：把 theme_mode 偏好映射为窗口配色模式。
 * 颜色 token 由 resources/base 与 resources/dark 自动适配，
 * 切换配色模式后引用 $r('app.color.xxx') 的组件即时刷新。
 */
export class ThemeManager {
  /** 当前是否深色（apply 时从配置读取，P3-30 取色变体用） */
  static resolvedDark: boolean = false;
  /** 纯黑主题开关（P3-31）：开启时强制深色 + 背景置黑 */
  static pureBlack: boolean = false;
  /** 由入口注册的窗口底色回调（避免 common → entryability 反向依赖） */
  static windowHook: ((dark: boolean, pure: boolean) => void) | null = null;

  /** 主题生效后同步窗口底色 */
  private static notifyWindow(): void {
    if (ThemeManager.windowHook !== null) {
      ThemeManager.windowHook(ThemeManager.resolvedDark, ThemeManager.pureBlack);
    }
  }

  /** 应用启动时调用；重复调用无副作用（setColorMode 幂等） */
  static apply(context: common.Context): void {
    const mode: string = PreferencesManager.getString(PrefStrKey.THEME_MODE);
    ThemeManager.pureBlack = PreferencesManager.getBoolean(PrefBoolKey.PURE_DARK);
    AppStorage.setOrCreate('pureDarkOn', ThemeManager.pureBlack);
    let colorMode: ConfigurationConstant.ColorMode;
    if (ThemeManager.pureBlack || mode === ThemeModes.DARK) {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
    } else if (mode === ThemeModes.LIGHT) {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    } else {
      colorMode = ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
    }
    try {
      context.getApplicationContext().setColorMode(colorMode);
      context.resourceManager.getConfiguration().then((cfg: resourceManager.Configuration): void => {
        ThemeManager.resolvedDark = cfg.colorMode === resourceManager.ColorMode.DARK;
        ThemeManager.notifyWindow();
      }).catch((err: BusinessError): void => {
        LOG.error('getConfiguration failed: ' + err.message);
      });
    } catch (err) {
      LOG.error('setColorMode failed: ' + JSON.stringify(err as BusinessError));
    }
    ThemeManager.notifyWindow();
  }

  /** 下一个主题模式（用于循环切换） */
  static nextMode(current: string): string {
    if (current === ThemeModes.FOLLOW_SYSTEM) {
      return ThemeModes.DARK;
    }
    if (current === ThemeModes.DARK) {
      return ThemeModes.LIGHT;
    }
    return ThemeModes.FOLLOW_SYSTEM;
  }
}
