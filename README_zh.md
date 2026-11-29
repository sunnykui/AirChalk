# AirChalk

<p align="center">
  <a href="https://github.com/sunnykui/AirChalk/actions/workflows/ci.yml"><img src="https://github.com/sunnykui/AirChalk/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="https://github.com/sunnykui/AirChalk/releases/latest"><img src="https://img.shields.io/github/v/release/sunnykui/AirChalk?label=release" alt="Latest Release"></a>
  <img src="https://img.shields.io/badge/macOS-13.0%2B-blue" alt="macOS 13.0+">
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white" alt="Swift 5.9+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-green.svg" alt="MIT License"></a>
</p>

<p align="center">
  <a href="README.md">English</a> · <b>简体中文</b>
</p>

**AirChalk** 是一款完全开源、零第三方依赖的原生 macOS 屏幕批注与光标演示特效工具箱，基于 **Swift**、**AppKit**、**SwiftUI**、**ScreenCaptureKit** 与 **Carbon** 原生构建。支持在任意窗口、桌面空间乃至全屏演示文稿之上丝滑手绘标注、开启光标高亮 / 聚光灯 / 实时放大镜，并一键保存高清批注截图。

![AirChalk 屏幕批注与光标特效展示](docs/assets/airchalk-hero.png)

---

## 核心特性

### 1. 全屏无感屏幕批注画布
- **跨空间全屏悬浮**：基于 `.nonactivatingPanel` + `.fullScreenAuxiliary` 覆盖任意窗口与全屏应用，退出标注时自动恢复原前台窗口焦点。
- **6 种内置标注工具**：
  - **手绘画笔 (`F`)** — 均匀三次 B 样条转三次贝塞尔增量平滑算法，自动过滤手部微抖动，支持数位板 / 触控笔压感线宽。
  - **箭头 (`A`)** — 随线宽自适应比例的锐利矢量箭头。
  - **圆角矩形 (`R`)** 与 **圆形 / 椭圆 (`C`)** — 精准几何框选标注。
  - **编号印章 (`N`)** — 点击自动递增生成 `1`、`2`、`3`… 步骤角标，撤销或删除末尾印章时自动回退计数不跳号。
  - **行内文字批注 (`T`)** — 支持半透明深色胶囊底框、系统字体家族选择、滚轮实时缩放字号以及**双击重编辑**已有文字。
- **修饰键增强**：
  - 按住 `⇧` — 手绘拉直线、矩形锁定正方形、椭圆锁定正圆。
  - 按住 `⌥` — 矩形与圆形启用半透明颜色填充。
  - 按住 `⌃` — 临时反转当前笔画的自动渐隐行为。
  - 按住 `⌘` — 点选或拉框多选任意笔迹、印章与文字；松开 `⌘` 后仍可直接**拖拽移动**、**方向键微调**（配合 `⇧` 步进 `10 pt`）、**`Delete` 删除**、**错位复制粘贴 (`⌘C` / `⌘V`)** 以及**逐笔撤销 / 重做 (`⌘Z` / `⇧⌘Z`)**。
- **4 档画布背景循环 (`W`)**：一键在 **透明悬浮画布** → **纯色白板** → **演示黑板** → **毛玻璃遮罩 (`NSVisualEffectView`)** 之间无缝切换。
- **荧光笔 (`H`)、随机渐变墨水 (`G`)、免按压触控绘图 (`D` — 移动鼠标即可连续绘画)、自动渐隐擦除、跨会话保留画作与多显示器独立画布协同**。
- **交互穿透模式**：按住 `Fn` 或 `Caps Lock` 即可直接穿透点击底层应用（也可在设置中反转为“默认操作底层应用，按住触发键绘图”）。

### 2. 实时光标演示特效
- **光标高亮 (`⌃⌥H`)**：支持圆形、圆角方形、菱形光环，可自由调节颜色、尺寸、不透明度、实线/虚线边框、发光、点击缩放/旋转动效、仅点击时闪烁与静置自动隐藏，并在设置页提供实时交互预览卡片。
- **全屏聚光灯 (`⌃⌥S`)**：全屏柔和暗幕遮罩，动态镂空聚焦鼠标所在位置。
- **实时放大镜 (`⌃⌥Z`)**：基于 `ScreenCaptureKit` (`SCStream`) 60fps 硬件加速实时取帧缩放（`1.25x`–`6.0x`），自动过滤自身镜框防递归，支持**窗口镜框**与**全屏缩放 (`⌃⌥F`)** 一键切换。

<p align="center">
  <img src="docs/assets/airchalk-settings.png" width="620" alt="AirChalk 偏好设置与光标实时预览">
</p>

### 3. 高清批注截图与原生体验
- **一键截图**：支持通过安全书签保存 PNG 截图至指定目录 (`⌘S`) 或直接复制至剪贴板 (`⇧⌘C`)，内置清脆双帘相机快门音效（可在通用设置中开关）。
- **双层可录制快捷键**：全局 Carbon 热键 + 批注画布内快捷键，内置双向冲突检测、分组清空与一键恢复默认。
- **完整中英双语**：内置**跟随系统** / **简体中文** / **English** 界面语言切换，菜单栏、提示横幅、速查表与设置页立即生效。
- **零依赖与隐私安全**：无任何第三方依赖、无统计埋点；仅在用户主动点击“检查更新…”时请求一次 GitHub Releases 公开接口。

---

## 安装指南

### 方式一：下载安装包（推荐）
1. 前往 [**GitHub Releases**](https://github.com/sunnykui/AirChalk/releases/latest) 下载最新的 **`AirChalk-<version>-macos.dmg`**（或 `.zip`）。
2. 双击挂载 DMG，将 **AirChalk.app** 拖入 `/Applications`（应用程序）文件夹。
3. **首次打开说明（macOS Gatekeeper）**：社区预编译包默认采用本地签名（Ad-hoc Signing）。若首次启动提示“无法验证开发者”或“已损坏”，请在终端执行一次以下命令即可正常打开：
   ```bash
   xattr -cr /Applications/AirChalk.app
   open /Applications/AirChalk.app
   ```
   *（或在访达中按住 `Control` 点击 `AirChalk.app` → 选择**打开**）。*
4. 若需使用**光标放大镜 (`⌃⌥Z`)** 或**保存截图 (`⌘S`)**，请在首次触发时于 **系统设置 → 隐私与安全性 → 录屏与系统录音** 中勾选授权 **AirChalk**。

### 方式二：从源码编译构建
环境要求：**macOS 13.0+** 与 **Xcode 15+ / Swift 5.9+**。

```bash
git clone https://github.com/sunnykui/AirChalk.git
cd AirChalk

# 运行全量单元与集成测试
make test

# 编译并打包签名 Release 版 AirChalk.app
make app

# 运行自动化包结构、签名与命名卫生烟雾测试
make smoke

# 启动应用
open build/AirChalk.app
```

生成用于发布的 `.dmg`、`.zip` 与 `SHA256SUMS.txt` 校验文件（输出至 `dist/`）：
```bash
make package
```

---

## 默认快捷键一览

### 全局快捷键（任意界面下生效）

| 功能 | 默认快捷键 |
| --- | --- |
| 开始 / 停止屏幕标注 | `⌃⌥A` |
| 静默标注（隐藏底部工具条） | *（默认留空，可在设置中录制）* |
| 开关光标高亮 | `⌃⌥H` |
| 开关全屏聚光灯 | `⌃⌥S` |
| 开关光标放大镜 | `⌃⌥Z` |
| 放大 / 缩小当前光标特效尺寸 | `⌃⌥=` / `⌃⌥-` |
| 增大 / 减小放大镜倍率 | `⌃⌥]` / `⌃⌥[` |
| 切换全屏缩放 / 窗口放大镜 | `⌃⌥F` |

### 批注画布快捷键（标注激活时生效）

| 功能 | 默认快捷键 |
| --- | --- |
| 手绘画笔 / 箭头 / 圆角矩形 / 圆形 | `F` / `A` / `R` / `C` |
| 编号印章 (`①②③`) / 文字批注 | `N` / `T` |
| 收藏颜色 1–5 | `1` – `5` |
| 随机渐变画笔 / 荧光笔 | `G` / `H` |
| 切换背景（透明 → 白板 → 黑板 → 毛玻璃） | `W` |
| 开关触控绘图（免按压移动绘画） | `D` |
| 加粗 / 减细线宽 | `]` / `[`（或 `⌥` + `1–9`） |
| 擦除选中标注 / 清空全屏画布 | `E`（`Delete` / `⌫` 仅删除选中项） |
| 撤销 / 重做 | `⌘Z` / `⇧⌘Z` |
| 复制 / 粘贴选中标注 | `⌘C` / `⌘V` |
| 保存截图 / 复制截图到剪贴板 | `⌘S` / `⇧⌘C` |
| 显示 / 隐藏底部毛玻璃工具条 | `K` |
| 显示 / 隐藏快捷键速查表 | `I` |
| 完成文字输入 → 取消选区 → 退出标注 | `Esc` |

---

## 参与贡献与安全披露

欢迎提交 Issue、建议或 Pull Request！在开始前请阅读 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [SECURITY.md](SECURITY.md)。

## 开源许可

本项目基于 [MIT License](LICENSE) 开源发布。Copyright (c) 2026 sunnykui。
