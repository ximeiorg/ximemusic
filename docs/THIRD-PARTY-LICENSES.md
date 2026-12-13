# 第三方许可与致谢

Xime Music 是 Gramophone 的 HarmonyOS 移植衍生作品，整体以 **GNU General Public License v3.0**（或更高版本）发布，全文见项目根目录 [LICENSE](../LICENSE)。

## 上游项目

| 项目 | 许可 | 版权 | 说明 |
|---|---|---|---|
| [Gramophone](https://github.com/FoedusProgramme/Gramophone) 1.1.2 | GPL-3.0-or-later | Copyright (C) 2023/2025 The Gramophone authors；部分文件 Copyright (C) nift4 | 移植来源。功能行为与算法（媒体库聚合、队列、歌词解析、排序等）源自该项目 |
| libphonograph（内嵌于 Gramophone `app/src/main/java/uk/akane/libphonograph`） | GPL-3.0-or-later | Copyright (C) 2023/2025 The Gramophone authors；部分文件 Copyright (C) nift4 | 媒体库数据模型与读取逻辑的移植参考 |

## 鸿蒙第三方依赖（ohpm）

当前暂无第三方 ohpm 依赖；引入后在此登记名称、版本、许可与来源。

## 移植文件头约定

从 Gramophone 直译/移植的文件保留原版权头与 GPL-3.0 声明；新写的基础设施文件使用简版 GPL 通知头（见 `entry/src/main/ets/common/Logger.ets`）。
