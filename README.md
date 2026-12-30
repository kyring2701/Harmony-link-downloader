<div align="center">

# Harmony Link Downloader

**HarmonyOS NEXT 原生链接下载器**

基于 [link-downloader](https://github.com/MoyerZhang-Claude/link-downloader) 移植，支持视频、网盘、磁力下载与音视频处理。

[![HarmonyOS NEXT](https://img.shields.io/badge/HarmonyOS-NEXT-4D6BFE?style=flat-square)](https://developer.huawei.com/consumer/cn/harmonyos/)
[![Release](https://img.shields.io/github/v/release/kyring2701/Harmony-link-downloader?include_prereleases&style=flat-square&color=4D6BFE)](https://github.com/kyring2701/Harmony-link-downloader/releases)
[![License](https://img.shields.io/badge/License-GPL--3.0-4D6BFE?style=flat-square)](LICENSE)

**[下载最新版本](https://github.com/kyring2701/Harmony-link-downloader/releases)** · [完整功能清单](docs/FEATURES.md) · [更新日志](docs/CHANGELOG.md) · [开发记录](docs/PROJECT_DETAILS.md)

> **R8.2（2026-12-31）**：修复下载中断无限重试、下载中切页误标失败、失败/暂停任务无法移除、进度不实时刷新、直链重复扩展名；新增 8 个主题强调色、真实纯黑 OLED、主题色线性图标与外观实时预览。ARM64 未签名 HAP 见最新 Release，实测范围与未完成项见 [R8.2 审查报告](docs/R8.2-Full-Review.md)。

<p>
  <img src="docs/home-light.png" width="34%" alt="浅色首页" />
  &nbsp;
  <img src="docs/settings-dark.png" width="34%" alt="深色设置页" />
</p>

<sub>历史界面截图 · DeepSeek 蓝主题</sub>

</div>

## 移植进度

<!-- STATS:START -->
![当前计划实现进度 60.1%](docs/assets/porting-progress-compact.svg)

| 完整实现 | 部分实现 | 待实现 |
| :---: | :---: | :---: |
| **31** | **47** | **15** |

原版共 93 项，覆盖率 58.6%；模拟器完整验证 30 项，真机逐项证据 0 项。暂缓 4 项包含在总数中。

> 2026-12-29 · 项目维护者实测反馈：本次测试范围内结果与模拟器一致。尚未提供逐项用例、机型及日志，因此逐项真机验证数量仍按已有证据统计。

进度按计划内 89 项加权计算（完整=1、部分=0.5、未实现=0），并非工时完成率。
<!-- STATS:END -->

## 功能一览

| 功能 | 当前支持 |
| --- | --- |
| 视频下载 | B站、抖音等，清晰度选择、批量链接 |
| 网盘下载 | 百度、Mega 已实测；夸克、123、PikPak 逐步完善 |
| BT / 磁力 | 磁力解析、种子导入、文件多选、完整性校验 |
| 音视频处理 | 音视频合并、M4A 提取、MP3 转换；剪辑服务契约已接入（UI/MediaKit 待补） |
| 下载管理 | 暂停恢复、后台下载、通知、限速；token 续传/重解析回退链与任务边界已接入（真实中断续传验证待补） |
| 登录与能力 | 运行时站点元数据（模拟器实测 14 站点）；真实授权、Cookie 导入导出 UI 待补 |
| 文件与外观 | 播放、分享、导出、浅色与深色主题 |

<!-- FEATURES:START -->
[完整功能清单](docs/FEATURES.md) · [逐项验证与源码对照](docs/PARITY.md) · [模块进度图](docs/assets/module-progress.svg)
<!-- FEATURES:END -->

## 安装与使用

- [下载 HAP 与校验文件](https://github.com/kyring2701/Harmony-link-downloader/releases/tag/v0.1.0-alpha.1)（ARM64，未签名开发包，约 64 MiB）。
- 模拟器可使用 DevEco Studio / hdc 安装；真机需使用自己的签名证书重新构建，详见[安装与构建](docs/BUILD.md)。
- 粘贴链接或从其他应用分享至本应用，解析后加入下载任务。

## 下一步

| 计划 | 状态 |
| --- | --- |
| Python、Go、FFmpeg 核心集成 | ✅ 已完成 |
| 真机基础测试 | ✅ 维护者确认与模拟器一致 |
| 网盘登录及跨引擎限速回归 | 进行中（R5 已补批量任务服务方法与任务归一化，实网回归待补） |
| 微信视频号登录与高级媒体处理 | 进行中（R5 已接登录元数据、private_pick/playlet 透传与剪辑桥接，真实授权/裁切 UI 待补） |
| 上游同步与版本兼容 | 进行中（隔离副本同步/补丁冲突测试通过；R5 补打上游 `site_login.py` 并登记上游清单缺口） |
| 沉浸光感 UI、转场动效和正式发布 | 计划中 |

123 云盘下载受配额限制；Telegram、UC 和迅雷暂缓。[已知问题](docs/KNOWN_ISSUES.md) · [详细路线图及开发历程](docs/PROJECT_DETAILS.md#14-roadmap)

R5 已完成服务层共享能力：受控参数透传、续传 token→reparse→fresh 回退、Pan 批量方法、运行时能力/站点元数据发现、任务事件归一化与 `python_pack` 补打上游 `site_login.py`。自动化与隔离副本测试全部通过，模拟器覆盖安装启动并实测 14 个站点元数据；真实续传、真实站点授权、真机专项及媒体裁切仍有缺口，详见[最新状态](docs/STATE.md)与 [R5 复审报告](R5-review.md)。

## 开源与致谢

复用原版 Python、Go 下载核心与 FFmpeg，采用 ArkUI 原生界面。感谢 [原项目](https://github.com/MoyerZhang-Claude/link-downloader) 及所有开源依赖。

本项目为独立社区移植，遵循 [GPL-3.0](LICENSE) 及[第三方许可](notices/)，与华为、DeepSeek 无官方隶属关系。请仅下载有权保存的内容。

[更新日志](docs/CHANGELOG.md) · [开发文档](docs/STATE.md) · [构建指南](docs/BUILD.md) · [反馈问题](https://github.com/kyring2701/Harmony-link-downloader/issues)
