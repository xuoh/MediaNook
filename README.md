# MediaNook

[![Version](https://img.shields.io/badge/version-v5.1.0-2563EB.svg)](https://github.com/xuoh/MediaNook/releases)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011%20x64-0078D4.svg)](https://github.com/xuoh/MediaNook/releases)
[![License](https://img.shields.io/badge/license-MIT-16A34A.svg)](LICENSE)

MediaNook 是一款基于 **Flutter** 开发的 Windows 桌面端本地与自扩展媒体管理工具，用于在同一套轻量界面下整理、阅读与播放本地及用户自行接入的图书、漫画、视频与音频资源。

---

## 功能概览与界面预览

### 1. 四库统一管理、多维筛选与全应用 AI 助手

- 支持图书、漫画、视频、音频（自动区分为**音乐**与**有声书**，并支持当前分类一键全部播放）四大本地媒体库增量扫描与目录监听；提供书架状态（未读 / 在读 / 已读 / 搁置）、个人评分、彩色标签与合集整理。合集显示在左侧导航旁的主内容区。媒体库会区分尚无内容与搜索或筛选无结果，可一键清除搜索和筛选。
- 内置 OpenAI 兼容协议的**全应用 AI 助手**（支持全局快捷键 `Ctrl+Shift+A` 与各页面快捷入口），支持多模型方案、全量模型拉取与连通性测试、实时阅读/播放上下文感知、全应用工具调用（高风险与批量操作带人工确认卡），以及基于 Windows 原生麦克风录音的语音输入与流式语音回复。

![媒体库与右侧 AI 助手](docs/screenshots/library_ai_assistant.png)

### 2. 多标签阅读工作台与多窗口对照阅读

- 图书与漫画支持 EPUB / TXT / MOBI / AZW3 / PDF / CBZ / CBR / CB7 等主流格式，提供单页/双页/连续滚屏、自定义排版与纸张配色、目录与全文搜索、书签与读书笔记导出（Markdown / JSON）及离线/在线 TTS 听书。
- 支持浏览器式顶部多标签页，支持**拖拽标签页撕出为独立新窗口**以及**双窗口左右对照阅读**，便于文献研读与双语校译。
- 首页「继续」按最近使用时间展示本地与在线作品，直接打开上次的章节、页码或播放位置。也可从「最近阅读」或合集接着播放视频。等待自动连播时，手动选集、切换来源或拖动进度条会取消这次自动跳转。
- 按 `Ctrl+K` 可搜索书签标题和摘录正文。选择结果即可打开对应段落、PDF 页或漫画页。

![多标签图书阅读器](docs/screenshots/book_reader.png)

### 3. 年度阅读与媒体报告

- 自动汇总本地与在线作品在年度 / 近 30 天 / 全部时间的阅读、观影与收听时长、完成进度、连续打卡、26 周每日活跃热力图、高频作者/标签与 AI 年度评语，支持一键导出高分辨率 PNG 分享长图并自由选择保存位置。

![年度阅读与媒体报告](docs/screenshots/annual_report.png)

### 4. 更多实用能力

- **外观与设置**　点击侧栏设置旁的图标，在跟随系统、浅色和深色间循环切换。设置按视频播放、音频播放、在线来源与网络、影片元数据、存储与同步等用途归类。媒体源始终自动监听目录变动。扫描时又有文件更新，会按来源合并通知并在本轮结束后补扫。
- **系列作品**　视频媒体源中，同一系列目录的正篇集中按季展示，外传子目录和剧场版独立出现在片库与搜索结果中。每部详情页的「系列作品」可打开同系列的其他作品。存在编号季目录时，也能识别系列根目录下以「系列名＋标点＋独立副标题」命名的未编号影片。重新扫描时，分集断点和观看状态随作品迁移。同一目录由单集扩充为剧集时，也保留原视频的观看位置、状态和个人评分。
- **视频与音频播放**：内置 MediaKit 播放器，支持字幕/弹幕、画面截图、置顶画中画（PiP）、独立播放窗口、按剧集跳过片头片尾与 TMDB / Bangumi 元数据刮削；音频支持无损播放、同步 `.lrc` / 内嵌歌词、5 段均衡器（EQ）、ReplayGain 响度标准化、睡眠定时与 Windows 系统托盘后台控制。
- **自定义扩展与全媒体离线缓存**：支持用户自行导入 JSON / 脚本规则源并按需对图书、漫画、视频与音频进行自选章节/单集离线缓存。漫画会显示已缓存页数，重试时只补缺页。音视频缓存会核对文件和分片，播放列表未变化时可复用已校验的分片。重启后打开作品详情，仍可查看和重试当前目录中的失败条目。
- **跨设备同步与本地安全**：WebDAV 双向同步作品进度、视频分集断点、书签和收藏。续播时使用同一集最近更新的记录。多台设备同时写入时会重新拉取并合并，未匹配到本地作品的记录会保留在云端。第三方 API Key 和同步密码经 Windows DPAPI 加密，并在导出备份包时移除。

---

## 下载与安装

前往 [GitHub Releases](https://github.com/xuoh/MediaNook/releases) 下载对应版本的 Windows x64 发行包：

| 版本形态 | 文件名示例 | 适用场景 |
|---|---|---|
| **安装版（推荐）** | `MediaNook-5.1.0-windows-x64-setup.exe` | 标准 Windows 安装向导，单用户免管理员安装，支持可选右键「打开方式」文件关联与开始菜单快捷方式 |
| **便携版** | `MediaNook-5.1.0-windows-x64-portable.zip` | 解压即用，内含 `portable.mode` 标记，全部数据库与缓存保存在程序同级 `data/` 目录 |
| **校验清单** | `SHA256SUMS.txt` | 用于核对安装包与压缩包的 SHA-256 文件完整性 |

### 系统要求

- **操作系统**：Windows 10（19041 及以上）或 Windows 11（64 位 x64）
- 如系统未安装 Visual C++ 运行库，可按需安装 [Microsoft Visual C++ Redistributable (x64)](https://aka.ms/vs/17/release/vc_redist.x64.exe)

### Windows SmartScreen 首次运行说明

本项目为个人开源软件，发行包尚未购买商业 EV 代码签名证书，首次下载运行 `.exe` 安装程序时可能会触发 Windows Defender SmartScreen 安全提示。如需继续安装，可在确认文件校验值后点击 **「更多信息」→「仍要运行」**。

可在 PowerShell 中核对下载文件的 SHA-256 哈希值：

```powershell
Get-FileHash .\MediaNook-5.1.0-windows-x64-setup.exe -Algorithm SHA256
```

---

## 从源码构建

环境要求：Windows 10/11 x64、Visual Studio 2022（含「使用 C++ 的桌面开发」与 CMake）、Flutter `3.50+`（Dart `3.14+`），并开启 Windows 开发者模式（`start ms-settings:developers`）。

```powershell
# 1. 拉取依赖并生成多语言与数据库代码
flutter pub get
flutter gen-l10n
dart run build_runner build --delete-conflicting-outputs

# 2. 静态检查与自动化测试
dart analyze
flutter test

# 3. 编译 Windows Release 可执行文件
flutter build windows --release

# 4. 打包便携版 ZIP + Inno Setup 安装包（需安装 Inno Setup 6）+ SHA256SUMS.txt
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\package_release.ps1
```

---

## 免责声明

1. **纯本地工具定位**：MediaNook 仅作为个人本地媒体管理、阅读与播放工具及通用技术框架提供，**本软件本身不内置、不提供、不托管、不存储、亦不分发任何图书、漫画、影视、音频内容或任何第三方在线规则源、插件及服务地址**。
2. **用户内容与行为责任**：用户导入本软件的所有本地文件、自行配置或导入的第三方规则/脚本/插件、自建媒体服务、外部 AI / ASR / TTS 接口以及产生的全部网络请求与数据存储行为，均由用户自行发起并独立承担全部法律与版权责任。
3. **合规与版权声明**：本软件仅供个人学习交流、技术研究与合法拥有的个人媒体资料整理使用，**严禁用于任何违反所在国家/地区法律法规或侵犯他人知识产权、版权、隐私权的用途**。任何通过用户自行接入的第三方站点、插件或接口获取的内容，其真实性、合法性与版权归属均与本项目及作者无关；如存在版权争议或侵权内容，请直接联系对应内容提供方或站点处理。
4. **无担保声明**：本软件按「现状（AS IS）」开源提供，作者不对软件的适用性、持续可用性或因使用本软件（包括第三方接口费用、数据损坏或误操作等）引起的任何直接或间接损失承担责任，请定期自行备份重要数据。

下载、安装、编译或使用本软件即表示您已充分阅读、理解并同意上述全部免责条款。

---

## 开源协议与致谢

- 本项目源码基于 [**MIT License**](LICENSE) 开源，Copyright © 2026 [xuoh](https://github.com/xuoh/MediaNook)。
- 本项目使用并感谢 Flutter、libmpv、PDFium、QuickJS-ng、SQLite、Fluent UI 等优秀开源项目，完整第三方组件清单与许可声明请参阅 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
