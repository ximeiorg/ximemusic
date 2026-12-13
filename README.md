# 曦码音乐

HarmonyOS 原生音乐播放器，ArkTS + ArkUI 构建，包名 `com.kingzcheung.ximamusic`。

扫描本机音乐目录建立媒体库，解析标签元数据与封面，播放歌曲与歌词（LRC / TTML / SRT，支持逐字卡拉OK同步），提供播放队列、播放列表、搜索与聆听统计，并以桌面服务卡片和 HDS 系统材质界面融入系统体验。后台播放与锁屏控制走 AVSession。

## 功能

- **播放**：AVPlayer 内核，播放 / 暂停 / 切歌 / seek / 恢复上次播放；ContinuousTask 后台播放；AVSession 对接锁屏与控制中心；顺序 / 随机 / 单曲循环与多队列
- **媒体库**：用户授权目录扫描建库；标签元数据与封面解析；歌曲 / 专辑 / 艺术家 / 流派 / 文件夹 / 播放列表 / 搜索 / 聆听记录
- **歌词**：LRC / TTML / SRT 三种格式；逐字卡拉OK扫色；上下拖动浏览 seek
- **播放页**：唱片封面、歌词页、队列面板、格式徽标（码率分级 · 位深 / 采样率）
- **桌面卡片**：方幅 2*2 / 横幅 2*4 / 英雄 4*4 三幅；点主体唤起播放页，点圆钮播放 / 暂停
- **界面**：沉浸标题栏 + 悬浮页签栏（HDS 系统材质）；浅色 / 深色 / 跟随系统 + 纯黑主题；列表正在播放指示

## 界面

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/01_home.png" width="170"><br><b>首页</b></td>
    <td align="center"><img src="docs/screenshots/02_library.png" width="170"><br><b>曲库</b></td>
    <td align="center"><img src="docs/screenshots/03_mine.png" width="170"><br><b>我的</b></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/04_settings.png" width="170"><br><b>设置</b></td>
    <td align="center"><img src="docs/screenshots/05_about.png" width="170"><br><b>关于</b></td>
    <td align="center"><img src="docs/screenshots/06_category.png" width="170"><br><b>专辑分类</b></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/07_player.png" width="170"><br><b>播放页</b></td>
    <td align="center"><img src="docs/screenshots/08_card.png" width="170"><br><b>桌面卡片</b></td>
  </tr>
</table>

## 打包构建

**DevEco Studio**：打开工程 → 菜单 Build → Build Hap(s)/APP → Build Hap(s) → 产物在 `entry/build/default/outputs/default/entry-default-signed.hap`（或 Run 直接装到连接的设备）。

**命令行**：

```bash
# 构建 HAP（SDK 路径按本机 DevEco Studio 安装位置调整）
DEVECO_SDK_HOME=/Applications/DevEco-Studio.app/Contents/sdk \
  /Applications/DevEco-Studio.app/Contents/tools/hvigor/bin/hvigorw \
  assembleHap --mode module -p product=default

# 安装到已连接设备
hdc install entry/build/default/outputs/default/entry-default-signed.hap
```

首次构建前在 DevEco Studio 中完成签名配置（File → Project Structure → Signing Configs，自动签名即可），产物即为签名 HAP。

## 许可

GPL-3.0-or-later，第三方声明见 `docs/THIRD-PARTY-LICENSES.md`。