# Harmony Link Downloader

在 HarmonyOS NEXT 上解析分享链接，下载视频、网盘文件和 BT 资源。使用 ArkUI 原生界面，复用 [原项目](https://github.com/MoyerZhang-Claude/link-downloader) 的 Python 和 Go 引擎。

**[下载测试版](https://github.com/kyring2701/Harmony-link-downloader/releases)**　·　[安装与构建](docs/BUILD.md)　·　[更新日志](docs/CHANGELOG.md)　·　[已知问题](docs/BUGS.md)

> [!WARNING]
> R8.2 的网盘和 BT 任务菜单中，“移除记录”可能同时删除应用内的已完成文件。请先另存并打开副本确认，暂时避开这项操作。

## 移植进度

<!-- STATS:START -->
**计划内实现 60.1%**　`████████████░░░░░░░░`

已完整实现 **31** 项，部分实现 **47** 项，未实现 **15** 项。全部 93 项中有 4 项暂缓。

| 统计范围 | 结果 | 比例 |
| --- | ---: | ---: |
| 计划内加权实现 | 53.5 / 89 | **60.1%** |
| 全部加权实现 | 54.5 / 93 | 58.6% |
| 累计完整验证 | 30 / 93 | 32.3% |
| 真机逐项验证 | 0 / 93 | 0.0% |

[台账](docs/porting_status.json)更新于 2026-12-30。完整实现计 1，部分计 0.5，未实现计 0。验证按历次模拟器或真机完整通过的功能去重，当前版本的回归范围见更新日志。

<details>
<summary>展开查看各模块的实现与验证情况</summary>

| 模块 | 完整 | 部分 | 未实现 | 加权实现 | 模拟器通过 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 基础运行环境 | 2 | 0 | 0 | 100.0% | 2 / 2 |
| 视频链接解析 | 1 | 3 | 1 | 50.0% | 1 / 5 |
| 视频下载 | 5 | 6 | 4 | 53.3% | 5 / 15 |
| 网盘下载 | 2 | 6 | 0 | 62.5% | 2 / 8 |
| BT / 磁力 | 3 | 0 | 0 | 100.0% | 3 / 3 |
| 账号与登录 | 0 | 5 | 1 | 41.7% | 0 / 6 |
| 下载任务管理 | 2 | 4 | 0 | 66.7% | 2 / 6 |
| 后台下载与恢复 | 2 | 1 | 0 | 83.3% | 2 / 3 |
| 文件管理与导出 | 5 | 4 | 1 | 70.0% | 5 / 10 |
| FFmpeg 与媒体处理 | 5 | 4 | 5 | 50.0% | 4 / 14 |
| 设置与个性化 | 3 | 5 | 1 | 61.1% | 3 / 9 |
| UI 与交互动效 | 1 | 9 | 2 | 45.8% | 1 / 12 |

</details>
<!-- STATS:END -->

## 三步上手

1. 在 [Releases](https://github.com/kyring2701/Harmony-link-downloader/releases) 选择版本，下载 ARM64 的 `.hap` 和校验清单。R8.2 提供未签名开发包，真机安装请参阅[构建说明](docs/BUILD.md)。
2. 在“下载”页粘贴分享内容，或从其他应用分享至本应用。选择画质、音频或文件后加入队列。
3. 在“任务”查看进度，在“文件”打开或另存成品。全局限速位于 **我的 → 下载设置**，也可从任务页的更多菜单进入。

## 当前版本

[**R8.2 预发布**](https://github.com/kyring2701/Harmony-link-downloader/releases/tag/v0.8.0-r8.2) · 2026-12-31 · ARM64 · 66.9 MiB

此包在系统中仍显示为 `0.1.0-mini`，反馈时请附 Release 标签。

修复直链断流反复重试、切页后下载误报失败和视频任务进度停滞，新增 8 种强调色。模拟器已验证本地 HTTP 断点续传。网盘、BT、站点登录和图集仍需在本版完整回归。[查看本版验证范围](docs/R8.2-Full-Review.md)

| 功能 | 使用提示 |
| --- | --- |
| 视频与音频 | 支持清晰度选择、音视频合并、M4A 提取和 MP3 转换。多图下载仍有风险。 |
| 网盘与 BT | 支持部分网盘分享、磁力和种子。部分链接会误跳到设置页，123 云盘受配额限制。 |
| 账号与网络 | Pixiv 验证码、抖音网页登录及 Wi-Fi 识别存在问题。使用移动网络时请留意实际流量。 |

<!-- FEATURES:START -->
[完整功能清单](docs/FEATURES.md) · [逐项验证与源码对照](docs/PARITY.md)
<!-- FEATURES:END -->

## 参与项目

[提交问题](https://github.com/kyring2701/Harmony-link-downloader/issues/new/choose) · [开发记录](docs/STATE.md) · [上游同步](docs/UPSTREAM.md) · [发布规范](docs/RELEASING.md)

独立社区移植，与华为、DeepSeek 无官方隶属关系。遵循 [GPL-3.0](LICENSE) 及[第三方许可](notices/)。

<details>
<summary>原版文档与许可</summary>

## 社区移植

本仓库独立维护 HarmonyOS NEXT 版本。[其他社区版本](https://github.com/MoyerZhang-Claude/link-downloader#社区移植)由各自项目维护。

## 图标与致谢

感谢 [link-downloader](https://github.com/MoyerZhang-Claude/link-downloader#图标与致谢) 及相关开源项目。鸿蒙构建的依赖声明见 [notices](notices/)。

## 使用条款与免责声明

请仅处理自己有权保存的内容，遵守相应平台的使用约定。[查看原版说明](https://github.com/MoyerZhang-Claude/link-downloader#使用条款与免责声明)。

## 权利人联系

鸿蒙版问题可在[本项目反馈](https://github.com/kyring2701/Harmony-link-downloader/issues)。涉及个人资料时请勿公开原件。[原版联系方式](https://github.com/MoyerZhang-Claude/link-downloader#权利人联系)。

## 许可证

本项目遵循 [GPL-3.0](LICENSE)，第三方组件见[许可清单](notices/)。

</details>
