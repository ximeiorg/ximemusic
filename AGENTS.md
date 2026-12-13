# Xime Music 鸿蒙版本

## 项目简介
这是一个将开源音乐播放器 Gramophone 1.1.2（GPL-3.0，源码位于 `/Users/kingzcheung/Downloads/Gramophone-1.1.2`）移植到 HarmonyOS 的项目，采用 ArkTS + ArkUI 构建，包名 `com.kingzcheung.ximamusic`。

Gramophone 原项目要点（移植参考）：
- 播放核心：media3（ExoPlayer + MediaSessionService）
- 媒体库：MediaStore 扫描本机音乐（歌曲/专辑/艺术家/流派）
- 元数据解析：内嵌 libphonograph（`app/src/main/java/uk/akane/libphonograph`，纯 Kotlin 逻辑，可直译为 ArkTS）
- 歌词：LRC / TTML / SRT，支持逐字卡拉OK同步（`logic/utils/Lyrics*`、`ui/components/LyricsView.kt`）
- 播放队列：QueueBoard（`logic/QueueBoard.kt`）、播放服务：`logic/GramophonePlaybackService.kt`
- 其他：ReplayGain 2.0、文件夹黑名单、最短时长过滤、自然排序

## 快速开始
- 构建：`DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw assembleHap --mode module -p product=default`
- 设备安装：`/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc install <hap路径>`
- 日志：`hdc shell hilog`

## 硬性规则（必须遵守）
- 禁止自己提交代码；除非明确需要，否则不要自行安装 hap
- 修改必须遵循最小修改原则；修改功能时审查是否影响其他功能
- 必须使用中文回复
- UI 遵循 HarmonyOS 设计规范，使用 ArkUI 组件，视觉风格鸿蒙化；功能行为以安卓版为参考
- Gramophone 为 GPL-3.0，保留其版权与许可声明，不移植无关内容（如 OEM 音频修复 xiaomi、fastlane 等）
- 注释要简洁，不要带安卓相关内容（不要出现 MediaStore/Fragment/SharedPreferences 等安卓术语，写对应的鸿蒙概念）

## 工作规则
- 每次只做一个功能点，端到端验证通过后才开始下一个
- 不要在实现功能 A 时"顺便"重构功能 B
- 觉得有必要时，就添加单元测试（`entry/src/test/`）

## 平台要点（HarmonyOS 音乐播放器 → 安卓概念映射）
- 播放内核：media3 ExoPlayer → `@ohos.multimedia.media` AVPlayer；MediaSessionService → `@ohos.multimedia.avsession` AVSession + `audio.AudioRenderer`
- 后台播放：ContinuousTask（`ohos.permission.KEEP_BACKGROUND_RUNNING`，backgroundMode: audioPlayback），锁屏/控制中心控制走 AVSession
- 媒体库：MediaStore → 用户授权目录扫描（`@ohos.file.picker` DocumentViewPicker 选文件夹 + `@ohos.file.fs` 遍历），权限按需申请并优雅降级
- 元数据/歌词解析：libphonograph 与歌词逻辑为纯算法，优先直译到 ArkTS，不依赖平台 API
- 数据持久化：SharedPreferences → `@ohos.data.preferences`；播放列表 → `@ohos.data.relationalStore`
- 页面导航：Fragment/Activity → ArkUI `Navigation` + 自定义路由；设置页对应安卓 PreferenceFragment 体系
- 官方文档：https://developer.huawei.com/consumer/cn/doc/doccenter-references/（API 行为有疑问时查此文档，不要凭安卓经验臆测）
- 目标 SDK：compatibleSdkVersion 6.1.1(24)，targetSdk 26.0.0

## 每次会话开始时（上班打卡）
1. 确认移植目标功能点（本文件 + 与用户确认）
2. 阅读对应的 Gramophone 源码，理解行为后再动手

## 每次会话结束前（下班打卡）
1. 跑构建命令确认编译通过
2. 说明本次完成的移植点与验证情况
