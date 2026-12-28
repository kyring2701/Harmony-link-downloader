<div align="center">

# Harmony-link-downloader

**原版 link-downloader 的 HarmonyOS NEXT 原生移植 · 复用真实下载与媒体处理引擎**

[![HarmonyOS NEXT](https://img.shields.io/badge/HarmonyOS%20NEXT-Native-4D6BFE?style=flat-square)](https://developer.huawei.com/consumer/cn/harmonyos/)
[![ArkUI](https://img.shields.io/badge/UI-ArkUI%20%2B%20ArkTS-4D6BFE?style=flat-square)](https://developer.huawei.com/consumer/cn/arkui/)
[![Release](https://img.shields.io/github/v/release/kyring2701/Harmony-link-downloader?include_prereleases&style=flat-square&color=4D6BFE)](https://github.com/kyring2701/Harmony-link-downloader/releases)
[![License](https://img.shields.io/badge/License-GPL--3.0-4D6BFE?style=flat-square)](LICENSE)
[![FFmpeg](https://img.shields.io/badge/FFmpeg-7.1.1%20LGPL-4D6BFE?style=flat-square)](tools/ohos_ffmpeg/build.sh)
[![CPython](https://img.shields.io/badge/CPython-3.12.16-4D6BFE?style=flat-square)](entry/src/main/cpp/linkdown_napi.cpp)

**DeepSeek 蓝 `#4D6BFE`** · 原生 ArkUI · 进程内 CPython / yt-dlp · Go 网盘引擎 · 进程内 FFmpeg · 本地优先

</div>

---

## 1. 项目简介

Harmony-link-downloader 是 [link-downloader](https://github.com/kyring2701/Harmony-link-downloader) 面向 **HarmonyOS NEXT** 的原生移植开发版。它不把下载搬到远程服务器，也不在 ArkTS 里重写解析规则，而是把原版仍在工作的业务核心嵌入应用进程：

- **ArkUI / ArkTS** 实现原生界面与统一任务页，保持 DeepSeek 蓝 `#4D6BFE` 主题（浅色、深色、跟随系统）。
- **内嵌 CPython 3.12.16 + 原版 `android_bridge/app.core/yt-dlp`** 负责链接解析、格式选择、下载与部分后处理，通过 NAPI 与 ArkTS 桥接。
- **原版 Go 网盘引擎**以 C-shared 库形式在应用进程内加载，接入百度、夸克、123、Mega、PikPak 等网盘入口与统一任务模型。
- **原版 BT/磁力能力**与统一任务队列、暂停/继续、后台任务和通知能力协同工作。
- **进程内 FFmpeg 7.1.1（LGPL）** 通过 NAPI 提供媒体探测、无损封装转换、音视频分离/合并、音频提取、裁剪与元数据等媒体处理；原有 AVDemuxer/AVMuxer 无损合流能力保留。

> **项目状态：开发预览版（Pre-release）。** 当前版本是可安装、可运行的阶段性成果，不是对原版功能的完整替代。功能进度、模拟器证据与已知缺口以下方看板和 [docs/PARITY.md](docs/PARITY.md) 为准；“模拟器验证通过”不等于“真机验证通过”。

## 2. 预览截图

<p align="center">
  <img src="docs/home-light.png" width="45%" alt="浅色首页" />
  &nbsp;&nbsp;
  <img src="docs/settings-dark.png" width="45%" alt="深色设置页" />
</p>
<p align="center"><em>浅色首页 / 深色设置页（历史模拟器截图，界面细节以当前构建为准）</em></p>

<p align="center">
  <img src="docs/playback.jpg" width="72%" alt="播放与导出验证截图" />
</p>
<p align="center"><em>媒体播放与导出验证截图</em></p>

## 3. 当前进度看板

<p align="center">
  <img src="docs/assets/porting-progress.svg" alt="计划实现进度、原版全功能覆盖率与实际验证通过率" />
</p>

<p align="center">
  <img src="docs/assets/module-progress.svg" alt="12 个模块的加权实现进度与模拟器验证数量" />
</p>

<!-- STATS:START -->
| 指标 | 当前值 | 计算口径 |
| --- | ---: | --- |
| 计划实现进度 | **48.9%** | 计划内 89 项加权分 43.5 / 89；已排除 4 项主动暂缓（完整=1、部分=0.5、未实现=0） |
| 原版全功能覆盖率 | **47.8%** | 全部 93 项加权分 44.5 / 93；暂缓项按实际代码完成度计入分子，不虚增 |
| 实际验证通过率 | **32.3%** | 30 / 93；只有模拟器或真机端到端完整验证计入分子，部分验证与未验证不计入 |
| 模拟器完整验证 | **30 项** | 另有 21 项部分验证、42 项未验证（按功能数） |
| 真机完整验证 | **0 项** | 尚未进行真机签名安装与验收；模拟器通过不代表真机通过 |

**实现状态分布**：🟢 已实现 **31** 项 · 🟡 部分实现 **27** 项 · 🔴 未实现 **35** 项 · ⏸️ 主动暂缓 **4** 项 · 存在外部/账号条件阻塞 **3** 项。

> 口径说明：功能覆盖率按原版能力清单等权计分，不等同于工程工时完成率；状态与证据来自 `docs/porting_status.json`，运行 `python3 tools/update_progress.py` 生成。[完整对照与验证证据](docs/PARITY.md)
<!-- STATS:END -->

## 4. 版本与下载

- **最新预发布**：[v0.1.0-alpha.1](https://github.com/kyring2701/Harmony-link-downloader/releases/tag/v0.1.0-alpha.1)
- **HAP 下载**：[Harmony-link-downloader-v0.1.0-alpha.1-unsigned.hap](https://github.com/kyring2701/Harmony-link-downloader/releases/download/v0.1.0-alpha.1/Harmony-link-downloader-v0.1.0-alpha.1-unsigned.hap)
- **校验文件**：[SHA256SUMS.txt](https://github.com/kyring2701/Harmony-link-downloader/releases/download/v0.1.0-alpha.1/SHA256SUMS.txt)
- **本地构建产物**：`entry/build/default/outputs/default/entry-default-unsigned.hap`（未签名开发包，不提交到 Git）
- **应用包名**：`com.videodl.app.ohos`
- **版本信息**：`0.1.0-mini`（versionCode `1000000`），构建模式 debug，最低 API 12（`5.0.0(12)`）
- **HAP 体积**：`67,051,183` 字节（约 `63.9 MiB`）
- **SHA-256**：`517439464c10f748d22d35f4fd934204860718c58154009895f53417ab80b662`

> 该 HAP 在 DevEco Studio SDK API 26 环境构建，并在 HarmonyOS 模拟器上完成覆盖安装、启动与数据保留烟测。**它是未签名模拟器开发包，不包含真机签名，也未完成真机安装验收。** 本预发布资产由基线 `91617b0` 对应的业务代码构建；此后仅追加了文档、看板脚本与 README，不改变应用字节。

## 5. 功能总览

**已具备并经过不同程度验证的能力：**

- 视频/图文等链接解析与下载入口、批量链接提取、多清晰度/格式选择、任务暂停/继续/取消/重试、下载历史与搜索。
- 统一任务队列、后台下载任务与进度通知、完成后播放/导出/另存为（系统文件选择器与重名保护）。
- Go 网盘引擎：账号入口、目录列表、文件选择与统一下载任务；已实测百度网盘公开测试文件、Mega 公共链接，123 云盘目录/解析已通但下载受账号配额限制。
- BT/磁力与种子解析流程：种子文件选择、文件选择、任务接入、取消与清理（详见下方功能表与验证证据）。
- 媒体处理：原版无损合流保留；进程内 FFmpeg 7.1.1 + LAME 完成 **L1–L4**（OHOS ARM64 构建、HAP 进程内加载、NAPI 真实调用、媒体信息读取与真实音视频合并/转封装/音频提取），并通过桥接和界面完成 M4A 音频提取、播放与导出验证。输入输出格式、采样率和时长由 `docs/PARITY.md` 的 `MED-*` 证据约束。
- 主题：浅色 / 深色 / 跟随系统，保留 `base` 与 `dark` 的 `ds_*` 主题资源。

**已知重要缺口与限制：** 详见 [第 7 节](#7-与原版差异和已知问题) 与 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)。当前未达到“完整功能对齐”，请按开发预览版使用。

## 6. 完整功能清单

> 本节由 `tools/update_progress.py` 从 `docs/porting_status.json` 自动生成，请勿手工编辑本区块。状态符号：🟢 已实现；🟡 部分实现；🔴 未实现；⏸️ 主动暂缓。✅ 完整验证、🟡 部分验证、— 未验证。

<!-- FEATURES:START -->
下表覆盖全部约 90 项以上原版能力（当前 93 项，含本轮依上游源码补录的抖音与微信视频号两条），按 12 个模块分组。
“实现”与“模拟器验证 / 真机验证”分开标注；“暂缓”项仍保留在清单中，但不计入计划实现进度。

### 基础运行环境（Runtime）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| PAN-010 | Go 引擎本地集成（PanEngine） | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | Go/Python 双引擎并发完整限速矩阵待补 |
| SYS-003 | Python 运行时打包与自动资源版本 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 后续升级旧资源清理需随版本回归 |

### 视频链接解析（Link parsing）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| UI-001 | 首页/链接输入/解析结果/抽屉导航 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅基础卡片与抽屉；缺完整 ResultList/MenuItem |
| VID-004 | yt-dlp 其他站点解析 | 支持（yt-dlp） | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 未逐站核验，站点差异能力未补齐 |
| VID-019 | Pixiv 登录与解析 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无私密内容校验与登录 |
| VID-020 | 网页媒体嗅探/JS 引擎/ArkWeb | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 未实现网页嗅探与 JS 回调替代 |
| VID-027 | 微信视频号解析与下载（腾讯元宝登录） | 支持（需腾讯元宝登录） | 🔴 未实现 | — 未验证 | — 未验证 | **阻塞**：缺少腾讯元宝登录入口，视频号解析不可达；需先补齐应用内腾讯元宝登录与凭据桥接，再验证视频号解析/下载 |

### 视频下载（Video download）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| DL-001 | Telegram 账号/扫码/验证码登录 | 支持 | 🔴 未实现（⏸️ 暂缓） | — 未验证 | — 未验证 | 无 Telegram 引擎接入 |
| DL-002 | Telegram 对话/频道浏览与下载 | 支持 | 🔴 未实现（⏸️ 暂缓） | — 未验证 | — 未验证 | 无列表/选择/下载 UI |
| VID-001 | 普通直链解析下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 单活动 Python worker；解析可与下载并发；Go/系统下载器未接入 |
| VID-002 | B站解析/下载/合流/播放 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 登录态高清晰度未全验证 |
| VID-003 | B站分P/合集 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 登录后翻页与完整列表未验证 |
| VID-005 | TED 字幕下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅验证 TED；其他站点字幕策略未全接 |
| VID-007 | 清晰度选择/编码偏好 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 不移植 FFmpeg 转码后处理；各站点编码偏好行为未逐项验证 |
| VID-009 | 仅音频 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅音频流复用原版；已接入进程内 FFmpeg 提取 M4A/MP3/FLAC |
| VID-010 | 多站点字幕下载 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | B站及其他站点字幕未逐项验证 |
| VID-013 | 多来源列表/投稿分页 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 仅单层合集入口 |
| VID-014 | 直播录制 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无直播检测/录制流程 |
| VID-015 | 弹幕下载/渲染 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无弹幕桥接与渲染 |
| VID-018 | 小说/短剧/playlet 分支 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 未接 playlet/private_pick 参数与 UI |
| VID-024 | 播放列表/合集加载更多 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 有加载逻辑但未回归 |
| VID-026 | 抖音解析与下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅验证公开单视频链接；登录、合集/短剧分集与复杂分享文本待补 |

### 网盘下载（Cloud drives）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| PAN-001 | 百度网盘解析/下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 本次验证为已登录账号下载；扫码/验证码等路径未在本轮重测 |
| PAN-002 | 夸克网盘解析/下载 | 支持 | 🟡 部分实现 | — 未验证 | — 未验证 | 依赖真实授权账号与网络 |
| PAN-003 | 123 网盘解析/下载 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | **阻塞**：123 云盘自用下载流量不足（错误码 5113）；解析与目录列表已验证，实际下载待配额恢复后复验；等待 123 账号有可用下载流量后复验；分享过期/提取码/新域名链接兼容性样本失败 |
| PAN-004 | UC 网盘解析/下载 | 支持 | 🟡 部分实现（⏸️ 暂缓） | — 未验证 | — 未验证 | 用户要求暂缓 |
| PAN-005 | 迅雷网盘解析/下载 | 支持 | 🟡 部分实现（⏸️ 暂缓） | — 未验证 | — 未验证 | 用户要求暂缓 |
| PAN-006 | Mega 网盘解析/下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅公开分享；真机/大文件弱网待验 |
| PAN-007 | PikPak 网盘解析/下载 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | **阻塞**：依赖代理与真实授权账号；授权入口已接，真实下载待在用户环境验收；依赖代理与真实授权账号 |
| PAN-009 | 网盘目录树/批量任务/传输队列 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 依赖真实授权账号 |

### BT / 磁力（BitTorrent）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| DL-003 | BT 种子导入与下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 模拟器核心流程已验证；真机、异常与边界场景待验收 |
| DL-004 | 磁力链接识别与下载 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 模拟器核心流程已验证；真机、异常与边界场景待验收 |
| PAN-012 | 迅雷/BT/磁力任务入口 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 迅雷按用户要求暂缓；BT/磁力本轮未重复长时间大文件下载，Go 限速同步未做真实 BT 限速回归 |

### 账号与登录（Accounts）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| PAN-008 | 网盘账号/扫码/验证码/Captcha | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 真实账号重新扫码/刷新/失效/退出及真实网盘下载仍需用户与合法测试链接，本轮未做 |
| PAN-011 | 网盘网页登录与 Android 回调替代 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | PikPak 真实授权依赖代理与用户；网页凭证真实提交/刷新与下载需用户授权环境复验；真实 B 站扫码需用户参与；UC/迅雷暂缓 |
| SYS-013 | 安全凭据存储 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | Python 站点 Cookie 仍由原版运行目录保存；真实用户数据未做破坏性故障注入 |
| UI-016 | 二维码扫描相机界面 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 扫码登录替代流程待做 |
| VID-021 | 站点登录与 Cookie 管理 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 仅 B站扫码部分流程；其他站点导入导出缺失 |
| VID-023 | B站扫码登录完整流程 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 完整扫码、过期刷新与持久化待验证 |

### 下载任务管理（Task queue）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| SYS-002 | 任务列表持久化 tasks.json | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 上限100条终态；跨进程续传依赖重新解析原链接 |
| SYS-004 | 统一下载任务模型/服务分层 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 仅 Python 下载器接入；Go/系统下载器未接入；UI 仍保留状态镜像 |
| SYS-005 | 暂停/恢复/断点续传/取消 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 单 worker；跨进程走重新解析+tag/index 匹配+同 outDir 复用临时文件；链接失效/选项变化/受限站点未全验 |
| SYS-006 | 断网恢复/链接过期/重试 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 断网自动暂停恢复、链接过期自动换源、自动重试策略未实现 |
| UI-003 | 任务页/任务卡片/操作 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 缺重命名/移动/批量操作/完整任务操作菜单 |
| VID-011 | 批量下载/多任务并发 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 未实现原版批量勾选与真正并行；Go/系统下载器未接入 |

### 后台下载与恢复（Background & recovery）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| SYS-007 | 后台下载/长时任务/锁屏 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 锁屏/进程回收/真机未验收；依赖后台任务与通知授权 |
| SYS-008 | 下载通知/进度通知 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅基础进度/完成文本通知 |
| SYS-009 | 进程退出/重启后任务恢复 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 被杀瞬间下载停止；进程回收自动续跑/锁屏后台续跑待真机验证 |

### 文件管理与导出（Files & export）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| SYS-001 | 历史记录/设置持久化 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 文本 JSON；缺迁移与损坏恢复 |
| SYS-010 | 保存目录/默认保存位置设置 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 空间不足/目录中途被撤销仅做错误提示路径，未逐项注入故障；系统手动另存为重名确认由 DocumentSavePicker 负责 |
| SYS-011 | 文件导出（DocumentViewPicker）/已完成文件打开与分享 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅单文件导出；分享面板已打开但未实际发送 |
| SYS-012 | 系统分享接收 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅文本；无多文件/流式分享 |
| SYS-018 | 谷歌云盘备份上传 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无云盘队列/登录；不改变本地下载路线 |
| UI-004 | 历史页/搜索/筛选/删除 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 缺分组重命名移动、多选批量、SectionDialog |
| UI-005 | 历史分组/重命名/移动/多选 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | Python 侧接口已有，Harmony UI 未接 |
| VID-006 | 封面保存 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 需显式操作；设置开关未全接 |
| VID-012 | 收藏夹 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 桥接方法未接 UI |
| VID-017 | 图库/图片预览 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无图库页面与保存流程 |

### FFmpeg 与媒体处理（Media pipeline）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| MED-001 | 原生音视频合流（AVMuxer） | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅已验证常见 H.264/AAC 路径 |
| MED-002 | 原生解复用/媒体探测（AVDemuxer） | 支持 | 🟢 已实现 | — 未验证 | — 未验证 | 多编码/损坏文件覆盖不足 |
| MED-003 | 长视频/音画同步/多编码/异常中止 | 支持 | 🟡 部分实现 | — 未验证 | — 未验证 | 大文件、中断释放、异常输入未验收 |
| MED-004 | 音频提取 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 不依赖外部可执行文件；非 AAC 的 M4A 明确提示并保留原文件 |
| MED-005 | 视频剪辑/裁切 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无剪辑 UI 与处理 |
| MED-006 | GIF 制作 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无 GIF 面板与编码 |
| MED-007 | 字幕压制 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无字幕/弹幕烧录 |
| MED-008 | 复杂格式转换/转码 | 支持 | 🟡 部分实现 | — 未验证 | — 未验证 | 视频保持 stream copy，不默认重编码 |
| MED-009 | HDR/杜比视界处理 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | showHdr 仅传参，无 HDR 后处理 |
| MED-010 | 弹幕 GL 渲染 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无弹幕渲染器 |
| MED-011 | 封面/头像裁剪编辑 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无裁剪/缩放界面 |
| MED-012 | 输出临时文件清理与失败恢复 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 取消/失败清理已接入，系统化异常覆盖仍待补 |
| MED-013 | 视频后处理管线（VideoJobs） | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 剪辑/GIF/字幕压制/通用转码未接 |
| VID-022 | 原生视频播放 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 仅本地/已导出文件播放 |

### 设置与个性化（Settings）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| SYS-014 | 网络代理设置 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无代理配置 |
| SYS-015 | 流量节省/仅 Wi-Fi/电池优化 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无计费网络限制与电池提示 |
| SYS-016 | 内核更新/重置 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | Python 侧方法未接 UI |
| SYS-017 | 应用版本与更新 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无更新检查与下载 |
| UI-006 | 设置页基础项（连接数/编码/HDR/字幕） | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 限速分引擎协调已接入（Python 动态 ratelimit + Go 运行时预算），Python+Go/BT/多任务实测待补 |
| UI-007 | 外观主题（跟随系统/浅色/深色） | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | DeepSeek 蓝主题已适配；完整字号设置尚未实现 |
| UI-008 | 字体导入/字号/侧栏字号 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无导入字体与字号缩放 |
| UI-013 | 账号资料/头像/昵称/头像编辑 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无头像裁剪与资料设置 |
| VID-008 | 默认清晰度设置 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 其他站点分辨率命名与不存在档位回退未逐站实测 |

### UI 与交互动效（UI & motion）

| ID | 功能 | 原版 | 实现 | 模拟器验证 | 真机验证 | 说明与限制 |
| --- | --- | --- | --- | --- | --- | --- |
| SYS-019 | 原版 AI 助手等其他功能 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 未接原版 AI 助手入口 |
| SYS-020 | 崩溃日志/公告/反馈 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无崩溃日志与反馈 UI |
| UI-002 | 视频卡片/清晰度选择 | 支持 | 🟢 已实现 | ✅ 完整验证 | — 未验证 | 缺 DetailsSheet；标签与操作不完整 |
| UI-009 | 帮助页/引导/Tour | 支持 | 🟡 部分实现 | — 未验证 | — 未验证 | 仅静态文本；无 HelpScreen/TourDialog |
| UI-010 | 视频详情/选集/合集面板 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 无 DetailsSheet/完整选集分页 |
| UI-011 | 解析/下载操作菜单/重命名/移动/批量 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | ResultList/ParseMenu/文件夹移动均缺 |
| UI-012 | 底部面板与全局对话框 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 更新/通知/电池/Cookie/重命名/剪辑等弹窗均缺 |
| UI-014 | 全局视觉/图标/字体/动效对齐 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 仅完成主题 token 初版，未逐页视觉对齐 |
| UI-015 | 安全区域/键盘/返回手势/系统栏适配 | 支持 | 🟡 部分实现 | 🟡 部分验证 | — 未验证 | 主题已接入；交互适配待测 |
| UI-017 | 公告/反馈/崩溃日志入口 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无公告、反馈与崩溃日志 UI |
| VID-016 | 神评/评论抓取与查看 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 无评论查看器与抓取 |
| VID-025 | 视频详情/封面/字幕查看 | 支持 | 🔴 未实现 | — 未验证 | — 未验证 | 详情页与输出查看缺失 |

> 每项功能的完整测试证据、原版/鸿蒙源码位置、依赖与优先级见自动生成的 [docs/PARITY.md](docs/PARITY.md)。
<!-- FEATURES:END -->

## 7. 与原版差异和已知问题

- **功能尚未全覆盖**：UI 交互细节、字体/字号与个性化、部分对话框与列表、Pixiv 选集/小说、完整网盘异常与账号流程等仍有大量 🔴/🟡 项；以进度看板和完整清单为准。
- **主动暂缓范围**：按项目约束，Telegram、UC 网盘、迅雷与全面 UI 重构/动画暂缓，保留在清单中但不计入计划实现进度。
- **123 云盘下载受配额阻塞**：目录与解析流程可用，但自用下载流量返回错误码 `5113`，真实下载待账号配额恢复后复验；不得把目录验证当作下载通过。
- **微信视频号缺少登录入口**：原版依赖腾讯元宝登录。当前鸿蒙应用内没有元宝登录入口，视频号解析不可达；这是待补的能力缺口，不是网络偶发错误。
- **限速验收未全量完成**：Python 侧动态 `ratelimit` 与 Go 侧运行时预算已接入；已实测 Python 单任务在 256 KB/s、1 MB/s 下的 M4A 与部分视频/直播速度行为，但 Python + Go 并发、多任务、BT、动态变更全组合的完整矩阵尚未完成，不声称“全局限速已全面验证”。
- **FFmpeg 能力边界**：当前只覆盖已接入并验证的封装转换、音频提取/转换、裁剪与元数据子集；剪辑、GIF、字幕压制、封面处理等原版完整媒体流程仍有未完成项。取消、失败重试与临时文件清理的后处理端到端验收仍不完整，失败时需保护原始下载文件。
- **真机与后台增强未验收**：未进行真机签名安装、锁屏长时下载、进程回收后恢复与弱网切换验收；模拟器结果不能替代真机结论。
- **本发布整理轮未修改业务源码**：本轮仅新增/更新自动进度数据与脚本、README、AGENTS 规则、SVG 看板及 GitHub Pre-release 资产说明，因此没有重新跑完整设备回归；HAP 与已记录验证基线一致。

更细的已知问题、历史失败路线与工程约束见 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)、[docs/STATE.md](docs/STATE.md)。

## 8. 技术架构

```mermaid
flowchart LR
  UI["ArkUI / ArkTS<br/>Index.ets · DownloadService · MediaService"] -->|NAPI init / invoke| LD["liblinkdown.so"]
  UI -->|NAPI probe / process / progress / cancel| FW["libffmpegwrap.so → libffmpegcore.so<br/>FFmpeg 7.1.1 + LAME"]
  UI -->|NAPI PanBridge| PB["libpanbridge.so → libpanengine.so<br/>原版 Go 网盘引擎"]
  UI -->|AVMuxer / AVDemuxer| RM["原生无损合流"]
  LD --> PY["内嵌 CPython 3.12.16<br/>python312.zip → filesDir/python"]
  PY --> BR["python/bridge.py"]
  BR --> UP["原版 android_bridge / app.core / yt-dlp"]
  BR --> BT["BT / 磁力与解析下载流程"]
  UI --> STORE[("filesDir<br/>settings · tasks · history · cookies · downloads")]
  PB --> STORE
  BR --> STORE
```

- **运行层**：`entry/` 内是 ArkTS/ArkUI 页面、`DownloadService`、`PanService`、`MediaService` 与 C++ NAPI。嵌入的 Python 运行时只在版本标记变化时替换 `filesDir/python`，不删除根部的设置、账号、历史、任务和下载文件。
- **业务复用**：解析/下载继续走原版 Python 核心与 yt-dlp；网盘走原版 Go 引擎；没有用 ArkTS 重写解析器，也没有用 FFmpeg 取代已经稳定的无损合流。
- **媒体层**：FFmpeg 仅以进程内动态库形式通过 C API 调用，不依赖外部可执行文件；异步任务携带进度与取消，不一次性把大文件读入内存。
- **后台与持久化**：任务、设置、历史、Cookie 与下载目录在应用沙箱内持久化，覆盖安装保留；系统导出经文件选择器落盘。

## 9. 原版能力复用

| 能力 | 上游来源 | 鸿蒙侧实现 | 复用方式 |
| --- | --- | --- | --- |
| 解析与下载核心 | `android_bridge/`、`app/core/`、yt-dlp | 内嵌 CPython + `python/bridge.py` | 直接运行原版 Python 业务与 yt-dlp，桥接线程/事件队列 |
| 网盘引擎 | Go 网盘核心 | `libpanbridge.so` + `libpanengine.so` | 交叉编译为 OHOS AArch64 C-shared 并在进程内加载，复用运行时限速接口 |
| BT / 磁力 | 原版 BT/解析流程 | Python 桥接 + 统一任务模型 | 复用原版能力，接入暂停/取消/清理与任务状态 |
| 分离音视频无损合流 | 原版 FFmpeg 合并流程 | 原生 `AVDemuxer` / `AVMuxer` | 流复制，不重新编码 |
| 媒体处理 | 原版媒体/后处理工作流 | `ffmpegwrap_napi.cpp` → FFmpeg C API + LAME | 进程内动态库，stream copy 优先，仅在需要时编码 |
| 统一任务/下载服务 | 原版业务模型与界面语义 | ArkTS `DownloadService` / `TasksStore` 等 | 保持行为语义，原生重写 UI 与生命周期管理 |
| 主题与界面 | 原版布局与语义 | ArkUI + `base`/`dark` 的 `ds_*` 资源 | 保持 DeepSeek 蓝 `#4D6BFE`，不做无关重设计 |

## 10. 安装与首次使用

### 模拟器（推荐用于预览）

```bash
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
$HDC list targets
$HDC -t <在线设备序列号> install -r entry/build/default/outputs/default/entry-default-unsigned.hap
$HDC -t <在线设备序列号> shell aa start -b com.videodl.app.ohos -a EntryAbility
```

也可以直接运行 `tools/install_debug.sh`（自动筛选在线设备、覆盖安装并启动）。**请使用 `install -r` 覆盖安装，不要卸载或清理应用数据**，以保留已登录账号、设置、历史与任务。

### 真机

1. 使用 DevEco Studio 打开仓库根目录。
2. 在 `File → Project Structure → Signing Configs` 配置自己的签名证书并完成自动签名。
3. 构建并安装已签名的 HAP；签名凭据、证书和密钥不得提交到仓库。
4. 本仓库不提供真机签名包，也未声明真机验收通过。

### 基本使用

- 首页粘贴链接或通过系统分享进入，解析后选择清晰度/格式并加入下载；任务页查看进度、暂停、继续、取消或重试。
- 网盘在首页/设置中的入口登录并选择文件；BT 种子通过文件选择器导入后勾选文件。
- 完成任务可播放、分享、导出或另存为；媒体处理在后台执行，失败时保留原始下载文件。

首次启动会在应用沙箱内解压 Python 运行时，可能比后续启动略慢；当前未给出正式冷启动基准数据。

## 11. 构建与测试

### 环境

- macOS；DevEco Studio（默认路径 `/Applications/DevEco-Studio.app`）
- DevEco Studio SDK（本仓库验证环境为 API 26，`build-profile.json5` 兼容/目标为 API 12）
- 随 DevEco 提供的 Node.js、ohpm、hvigor 与 JBR（构建脚本会调用）

### 构建 HAP

```bash
tools/build_quiet.sh          # 只输出结果与关键错误，完整日志在 .build/logs/
# 或 tools/build_hap.sh 输出更详细日志
```

`build_hap.sh` 会在 `python/bridge.py` 等运行时文件变化时自动调用 `tools/repack_python_zip.sh`，重新打包 `python312.zip` 并生成 `PythonRev.ets`；随后完成依赖安装、hvigor 构建和 HAP 打包。FFmpeg 原生库的模块、来源与构建参数见 [tools/ohos_ffmpeg/build.sh](tools/ohos_ffmpeg/build.sh) 与 [docs/BUILD.md](docs/BUILD.md)。产物位于：

```text
entry/build/default/outputs/default/entry-default-unsigned.hap
```

### 自动检查

```bash
python3 tools/check_parity.py             # 校验功能对照表与源码路径
python3 tools/update_progress.py --check  # 校验 JSON 与生成的 README/PARITY/SVG 一致
python3 tools/test_bridge.py              # 离线 Python 桥接契约
python3 tools/test_link_extract.py        # 离线链接提取
node tools/test_store.mjs                 # 任务 store 自动测试（DevEco 内置 Node）
tools/check_diff.sh                       # 改动面、空白错误与产物告警
tools/smoke_test.sh                       # 离线检查；有在线模拟器时做进程烟测（exit 2 表示无在线设备）
```

涉及真实下载、播放与导出的验证必须在模拟器或真机上实际执行，不能以编译成功或离线单元测试替代；测试素材只使用合法公开或本地生成的小文件，不提交临时媒体与大日志。

## 12. 功能进度维护

仓库采用 **单一权威数据源** 管理进度：只维护 [`docs/porting_status.json`](docs/porting_status.json)，其余由脚本生成。不要直接手改生成的 README 区块、SVG 或 PARITY 表。

```bash
# 1. 修改 docs/porting_status.json（功能状态、证据、阻塞、计划范围）
# 2. 重新生成所有派生文档
python3 tools/update_progress.py
# 3. 校验一致性
python3 tools/update_progress.py --check
python3 tools/check_parity.py
```

| 数据源字段 | 取值 / 含义 |
| --- | --- |
| `implementation` | `complete` 完整实现（权重 1）、`partial` 部分实现（权重 0.5）、`none` 未实现（权重 0） |
| `simulator` / `device` | `verified` 完整端到端验证、`partial` 部分验证、`unverified` 未验证 |
| `plan_scope` / `deferred` | 是否纳入当前计划；暂缓项为 `false/true`，不进入计划分母 |
| `blocker` | 外部或账号条件阻塞说明；与实现状态分开标注 |

生成的派生文件：

- `docs/assets/porting-progress.svg`：计划实现进度、原版全功能覆盖率、实际验证通过率看板。
- `docs/assets/module-progress.svg`：12 个模块的加权实现进度与模拟器验证构成。
- `README.md` 中 `STATS` 与 `FEATURES` 标记区块内的看板与完整功能表。
- `docs/PARITY.md`：完整九列表格与验证证据，继续由 `tools/check_parity.py` 校验。

统计口径已在第 3 节与 `docs/porting_status.json` 的 `formulas` 字段中固定：**功能覆盖率不等于工程工时完成率**；部分实现即使有局部验证，也不计入“实际验证通过率”的分子；模拟器完整验证与真机完整验证分开列示。

## 13. 项目里程碑

以下均为仓库中真实提交（指向 GitHub commit 页面）：

| 日期 | 提交 | 里程碑 |
| --- | --- | --- |
| 2026-12-28 | [`5405fc6`](https://github.com/kyring2701/Harmony-link-downloader/commit/5405fc6) | HarmonyOS NEXT 移植起步：ArkUI 界面、内嵌 CPython 核心与 README |
| 2026-12-28 | [`a2caa25`](https://github.com/kyring2701/Harmony-link-downloader/commit/a2caa25) | 桥接解析/下载任务化，支持暂停与继续 |
| 2026-12-28 | [`d26d0ac`](https://github.com/kyring2701/Harmony-link-downloader/commit/d26d0ac) | 可复现 Python 打包与自动检查 |
| 2026-12-28 | [`9f710ab`](https://github.com/kyring2701/Harmony-link-downloader/commit/9f710ab) | DeepSeek 蓝主题、统一任务队列与恢复 |
| 2026-12-28 | [`13e79b9`](https://github.com/kyring2701/Harmony-link-downloader/commit/13e79b9) | 后台下载、任务加固、批量与链接提取 |
| 2026-12-28 | [`c05f458`](https://github.com/kyring2701/Harmony-link-downloader/commit/c05f458) | 原版 Go 网盘引擎接入 HarmonyOS 应用 |
| 2026-12-28 | [`0679c22`](https://github.com/kyring2701/Harmony-link-downloader/commit/0679c22) | 补齐网盘适配、BT/磁力流程与稳定性修复 |
| 2026-12-28 | [`b6f4637`](https://github.com/kyring2701/Harmony-link-downloader/commit/b6f4637) | 稳定网盘登录流程，暂缓 UC/迅雷界面 |
| 2026-12-29 | [`a9c0735`](https://github.com/kyring2701/Harmony-link-downloader/commit/a9c0735) | 加固异步登录、视频/导出流程并内嵌网盘设置 |
| 2026-12-29 | [`7f80bbd`](https://github.com/kyring2701/Harmony-link-downloader/commit/7f80bbd) | 全局下载限速与设置界面整理 |
| 2026-12-29 | [`91617b0`](https://github.com/kyring2701/Harmony-link-downloader/commit/91617b0) | 进程内 FFmpeg 媒体管线与实时限速调整（当前 HAP 构建基线） |
| 2026-12-29 | 本次提交（见仓库 HEAD） | 自动进度看板、单源状态数据、专业版 README 与 `v0.1.0-alpha.1` 预发布整理 |

## 14. Roadmap

| 阶段 | 主题 | 内容与验收重点 |
| --- | --- | --- |
| **P0 · 已完成基础** | 核心移植与媒体管线 | ArkUI/CPython/yt-dlp 解析下载、Go 网盘引擎进程内接入、统一任务、后台/导出、FFmpeg L1–L4 与桥接音频提取 |
| **P1 · 当前重点** | 证据补齐与阻塞解除 | 真机签名安装与回归；FFmpeg 后处理取消/失败重试/临时文件清理端到端；全局限速跨引擎与多任务矩阵；视频号腾讯元宝登录入口；123 云盘配额恢复后下载复验；真实账号登录/刷新流程 |
| **P2 · 能力补齐** | 原版功能对齐 | 完整媒体封装/裁剪/字幕/封面/元数据组合与常见音频格式；补全网盘错误处理与登录；Pixiv 选集、小说、图库与历史分组；更多站点差异修复 |
| **P3 · 体验与质量** | 界面与稳定性 | 补齐缺失对话框、任务操作、字号/字体与无障碍细节；弱网/锁屏/进程回收稳定性；只做有明确原版依据的交互完善 |
| **暂缓 / 非目标** | 按项目约束暂不推进 | Telegram、UC、迅雷、全面 UI 重写、动画重构、真机签名密钥入库、远程服务器下载方案 |

> Roadmap 不承诺具体发布日期；状态变更必须先进入 `docs/porting_status.json` 并附带可复核证据。

## 15. 目录结构

```text
.
├── AppScope/                  HarmonyOS 应用级配置与资源
├── entry/                     HarmonyOS 应用：ArkTS/ArkUI、NAPI C++、资源与运行库打包
│   └── src/main/
│       ├── ets/               页面、DownloadService、PanService、MediaService、任务/主题
│       ├── cpp/               linkdown / remux / ffmpegwrap / panbridge 等 NAPI 与 C++
│       └── resources/rawfile/ python312.zip 等运行时资源
├── python/bridge.py           ArkTS ↔ 原版 Python 核心桥接适配层
├── android/ app/ ...          原版 Android/桌面源码与业务核心（解析、网盘、后处理）
├── pan/                       原版 Go 网盘引擎
├── tools/                     构建、安装、打包、测试、FFmpeg 工具与进度生成脚本
│   └── ohos_ffmpeg/           OHOS FFmpeg 构建脚本与 C 包装层
├── docs/                      STATE、PARITY、契约、已知问题与截图、生成的 SVG 看板
├── notices/                   第三方许可与声明
└── LICENSE                    GPL-3.0 许可证
```

## 16. 贡献指南

1. 先读 [AGENTS.md](AGENTS.md)、[docs/STATE.md](docs/STATE.md) 与相关模块的契约/已知问题，避免重复已验证或已失败的路线。
2. 功能状态只在 `docs/porting_status.json` 中修改，并运行 `python3 tools/update_progress.py` 生成派生文档；提交前必须通过 `python3 tools/update_progress.py --check` 与 `python3 tools/check_parity.py`。
3. 保持“实现状态”和“验证状态”分离：没有真实设备证据不得标为“完整验证”；部分验证不能计入实际验证通过率分子。
4. 不重写或替换已验证的运行时/原生库，不用 FFmpeg 重做已稳定的无损合流，不把下载迁到远程服务器；UI 保持 DeepSeek 蓝主题资源。
5. 不提交密钥、Cookie、签名、个人文件、缓存、临时测试媒体、日志与 HAP；不重写历史，不强推；保留 `移植复盘.txt` 等用户未提交文件。
6. 改动后运行相关离线测试、构建与设备烟测；提 PR/Issue 时说明设备型号/OS、版本、复现步骤与日志摘要。只使用合法公开或本地生成的测试素材。

## 17. 许可证与第三方声明

本项目沿用上游 **GNU General Public License v3.0（GPL-3.0）**，见 [LICENSE](LICENSE) 与 [notices/](notices/)。

| 组件 | 版本 / 形式 | 许可证 | 说明 |
| --- | --- | --- | --- |
| link-downloader 上游 | 原版 Android/桌面源码与核心 | GPL-3.0 | 本移植的上游来源，保留其许可与声明 |
| CPython | 3.12.16 standalone | PSF-2.0 | 内嵌 Python 运行时与 SSL 支持 |
| yt-dlp / yt-dlp-ejs | 2026.12.12 / 0.9.0 | Unlicense | 原版解析与下载核心依赖 |
| FFmpeg | 7.1.1，裁剪模块 | LGPL-2.1-or-later | 进程内动态库 `libffmpegcore.so`，未启用 `--enable-gpl` / `--enable-nonfree` |
| LAME | 3.100 | LGPL-2.0-or-later | MP3 编码，动态链接进 FFmpeg 能力范围，保留许可 |
| OpenSSL | 随 CPython 运行时 | Apache-2.0 | TLS 支持 |
| certifi | CA 证书包 | MPL-2.0 | 运行时证书 |
| Go 运行时 | Go 1.27.5 交叉编译 | BSD-3-Clause | 网盘引擎 C-shared 库运行基础；原版业务代码遵循上游声明 |

**分发要求提示**：分发本项目或其衍生作品须遵守 GPL-3.0 及上述第三方许可，保留版权、许可证与 notices；FFmpeg/LAME 以 LGPL 动态库方式链接，需提供对应源码/构建参数与可替换链接说明，且不得在未审查的情况下引入 GPL/nonfree 组件。FFmpeg 的详细来源、版本、许可证与构建参数记录在 [tools/ohos_ffmpeg/build.sh](tools/ohos_ffmpeg/build.sh)、[tools/ohos_ffmpeg/ffmpegwrap.c](tools/ohos_ffmpeg/ffmpegwrap.c) 与 [docs/STATE.md](docs/STATE.md)。

## 18. 致谢与支持

- 感谢原版 link-downloader 及 yt-dlp、CPython、FFmpeg、LAME、Go 等开源项目。
- 问题反馈与功能建议请使用 [GitHub Issues](https://github.com/kyring2701/Harmony-link-downloader/issues)，附上设备/系统版本、应用版本、复现步骤与必要日志（请先移除账号与个人信息）。
- 本项目是社区移植开发版，与华为、DeepSeek 及其他第三方无隶属或背书关系；“DeepSeek 蓝”仅指本项目采用的配色 `#4D6BFE`。
- 请仅下载你有权保存的内容，遵守目标网站服务条款与当地法律；项目不提供绕过付费、DRM 或访问控制的能力。

<div align="center">

**Harmony-link-downloader · 让原版能力在 HarmonyOS NEXT 上继续工作**

[⬆ 回到顶部](#harmony-link-downloader)

</div>
