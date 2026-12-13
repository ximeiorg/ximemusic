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

import { audio } from '@kit.AudioKit';
import { Logger } from '../common/Logger';

const LOG: Logger = new Logger('Routes');

export type DeviceChangeListener = (deviceName: string) => void;

/**
 * 输出设备信息（P2-26/27）：
 * 设备名/类型/采样率/声道来自 AudioRoutingManager；
 * 蓝牙编码无公开 API，降级为仅显示设备名（计划偏差）；查询输出设备不需要额外权限。
 */
export class AudioRoutes {
  private static manager: audio.AudioRoutingManager | null = null;
  private static changeListener: DeviceChangeListener | null = null;
  private static registered: boolean = false;

  private static getManager(): audio.AudioRoutingManager | null {
    if (AudioRoutes.manager === null) {
      AudioRoutes.manager = audio.getAudioManager().getRoutingManager();
    }
    return AudioRoutes.manager;
  }

  /** 当前输出设备描述（名字/类型/采样率/声道） */
  static async currentDevices(): Promise<audio.AudioDeviceDescriptor[]> {
    const manager: audio.AudioRoutingManager | null = AudioRoutes.getManager();
    if (manager === null) {
      return [];
    }
    try {
      const descriptors: audio.AudioDeviceDescriptors =
        await manager.getDevices(audio.DeviceFlag.OUTPUT_DEVICES_FLAG);
      return descriptors as audio.AudioDeviceDescriptor[];
    } catch (err) {
      LOG.error('getDevices failed');
      return [];
    }
  }

  static async currentDeviceName(): Promise<string> {
    const devices: audio.AudioDeviceDescriptor[] = await AudioRoutes.currentDevices();
    return devices.length > 0 ? devices[0].name : '';
  }

  /** 设备变化监听（拔出耳机等）；回调携带当前输出设备名 */
  static onDeviceChange(listener: DeviceChangeListener): void {
    const manager: audio.AudioRoutingManager | null = AudioRoutes.getManager();
    if (manager === null) {
      return;
    }
    AudioRoutes.changeListener = listener;
    if (!AudioRoutes.registered) {
      manager.on('deviceChange', audio.DeviceFlag.OUTPUT_DEVICES_FLAG,
        (): void => {
          AudioRoutes.currentDeviceName().then((name: string): void => {
            if (AudioRoutes.changeListener !== null) {
              AudioRoutes.changeListener(name);
            }
          });
        });
      AudioRoutes.registered = true;
    }
  }

  /** 蓝牙编码信息：无公开 API，降级为设备名（P2-27） */
  static codecInfoOf(device: audio.AudioDeviceDescriptor): string {
    return device.name;
  }
}
