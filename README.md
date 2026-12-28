# HarmonyOS 链接解析下载器

这是 [MoyerZhang-Claude/link-downloader](https://github.com/MoyerZhang-Claude/link-downloader) 的 **HarmonyOS NEXT 原生移植开发版**。当前工程使用：

- **ArkTS / ArkUI** — 原生界面与交互
- **NAPI + C++** — 调用内嵌 Python 与系统媒体能力
- **内嵌 CPython 3.12.16** — 直接复用上游 Python 解析/下载核心和 `android_bridge`
- **yt-dlp 2026.12.12 + yt-dlp-ejs 0.9.0** — 站点解析
- **HarmonyOS AVMuxer / AVDemuxer** — 原生的音视频无损合流

移植目标是尽量复用上游核心、逐步对齐原版的界面与功能，而不是重写站点解析器。当前是**开发版**，尚未达到与原版完全一致。

> 本仓库是上游的 fork，沿用 **GPL-3.0** 许可证。许可证与第三方声明见 [LICENSE](LICENSE) 和 [notices](notices)。

## 当前进度

已在 DevEco Studio（SDK API 26）的 arm64-v8a 模拟器（HarmonyOS 7.0.0 / 26.0.0）上验证以下能力：

### 解析、下载与合流

- 解析 B 站视频，列出清晰度、编码与音频选项；解析卡片提供清晰度下拉选择。
- 下载完成后，对分离的视频/音频流由原生 `AVMuxer` 按时间戳做**无损流拷贝合流**，输出 `merged.mp4`，不需要重新编码，也不依赖 FFmpeg 可执行文件。
- 已验证 B 站视频（含 6P 分 P、3:32 合流视频）解析、下载、合流与带声音播放。
- 统一分享文本/多链接提取：手动输入、粘贴按钮、系统分享冷/热启动、历史重解析、失败重试、批量输入共用同一流程，复用上游 `app.core.links`，支持标题前后文案、中文标点、Emoji、全角/不换行空格、多个链接去重保序；离线提取测试 20 例通过，模拟器已用原始 B 站分享文本、纯链接、粘贴按钮（系统安全控件 `PasteButton`）、系统分享实测。
- 支持粘贴链接解析、下载进度、取消下载；可暂停/继续、失败/取消/中断后重试，并保留已完成字节续传（跨进程继续需原链接仍可解析）。
- 解析结果会保存到解析历史；下载完成后会写入已下载历史。

### 下载与历史管理

- 任务页：活动任务显示实时进度与速度，支持暂停、取消、全部暂停/继续；排队任务可取消排队；暂停/失败/取消/中断任务可继续或重试；超过 100 条时只淘汰可清理终态，不删除活跃/暂停/排队/待恢复任务；重启保留 Queued 顺序与暂停状态。历史任务支持本地播放、系统分享面板、导出/另存为、关联字幕导出、单项删除与清空记录，均在模拟器验证。
- 后台下载：`DownloadService` 接入 Background Tasks Kit `DATA_TRANSFER` 长时任务与 Notification Kit；模拟器实测切入后台后下载持续≥60s 字节增长、通知权限弹窗、进度通知、完成通知及系统传输通知释放；锁屏/进程回收/真机待验。
- 常用视频设置与批量：默认清晰度、仅音频、默认音频质量、自定义保存目录（新完成任务自动另存一份）、多链接批量解析、合集全选/多选批量加入队列；设置已持久化验证，保存目录与真实逐档选档仍待补回归。
- 下载队列：下载进行中可继续解析新链接，解析完成后新任务加入队列，当前下载结束后自动开始下一任务；当前为单下载 worker 串行执行（解析可与下载并行）。
- 历史页：解析记录 / 已下载记录切换、搜索、按上游分区筛选、删除单条记录、清空记录。
- 导出 / 另存为：调用系统文件保存选择器（`DocumentViewPicker`）把沙箱中的成片、字幕或封面复制到用户选择的位置。

### 播放与选集

- 下载结果、任务页和历史详情可打开内嵌 `Video` 播放器播放沙箱成片，支持原生进度、暂停/播放和全屏控件。
- 解析结果为合集/分 P 时显示“选集”入口，通过 `collection_entries` 懒加载列表，可切换到所选分 P 重新解析。
- 顶层播放列表（如 B 站合集）解析后自动打开选集面板，并保留“播放列表”卡片可再次打开。
- UP 主主页等带 `posts` 的播放列表支持“加载更多”，通过 `collection_more` 增量追加并保留已加载条目；已显示“已加载 / 共 N 个”。未登录时点击会显示上游的登录提示。登录后实际翻页尚未验证。

### 首页、设置与系统集成

- 首页：链接输入框、粘贴按钮、卡片式结果、下载按钮、状态提示，底部固定输入区（下载中可暂停/取消，解析中可解析新链接）。
- 抽屉导航：下载、历史记录、设置、新手帮助、上游分区、最近任务。
- 设置页：每个文件连接数、编码偏好（兼容/体积/画质/H.264/H.265/AV1/VP9）、显示 HDR/杜比视界版本、同时下载字幕、外观（跟随系统/浅色/深色）；配置持久化。
- 主题（已在模拟器验证）：全局 DeepSeek 蓝色系资源（浅色/深色），设置页“外观”切换生效，强杀重启后保持，启动恢复主题。
- B 站扫码登录卡：支持生成并显示二维码、轮询等待/扫码状态、刷新二维码、取消和退出登录入口。已实测二维码生成与显示、等待轮询、取消恢复；因没有可扫码的 B 站账号，**登录成功态、退出登录和登录后 UP 主投稿分页尚未真机走通**。
- 封面保存：解析卡片支持通过上游 `cover(key, out_dir)` 获取封面并导出 JPG（已用 B 站视频实测）。
- 字幕文件：下载时会把上游返回的 SRT 字幕（路径/语言/名称）记录到结果卡片与任务记录，可逐个导出（已用 TED 演讲实测简中、英文字幕随视频下载并导出）。
- 分享接收：声明 `ohos.want.action.sendData` + `text/plain`，冷启动（`onCreate`）和热启动（`onNewWant`）均从 Want 参数/URI 提取首个 HTTP 链接，自动填入首页并解析；已验证带标题与尾随中文的分享文本。

## 界面截图

| 首页（浅色） | 设置（深色） | 本地播放（历史截图） |
| --- | --- | --- |
| ![首页浅色](docs/home-light.png) | ![设置深色](docs/settings-dark.png) | ![本地播放](docs/playback.jpg) |

更多截图：[播放列表](docs/playlist.jpg)、[扫码登录界面](docs/qr-login.jpg)。

## 架构

```
ArkUI 页面（entry/src/main/ets/pages/Index.ets）
  └─ NAPI 模块 linkdown（cpp/linkdown_napi.cpp、cpp/remux_napi.cpp）
       ├─ 内嵌 CPython 3.12.16（libpython3.12.so.1.0）
       │    └─ python/bridge.py → 上游 android_bridge → upstream app.core → yt-dlp
       └─ HarmonyOS AVMuxer / AVDemuxer
            └─ 按时间戳读取两条流的样本并无损写入 MP4 容器
```

### 运行库打包方式

- `entry/libs/arm64-v8a/`：`libpython3.12.so.1.0`、OpenSSL、FFI 以及 CPython 的 `lib-dynload/*.so`。
  - 鸿蒙沙箱内无法解压后 `dlopen` 应用目录中的 `.so`，因此扩展模块随 HAP 放在 `libs` 目录。
- `entry/src/main/resources/rawfile/python312.zip`：CPython 标准库、yt-dlp、原项目 Python 包和 `bridge.py`。
  - 首次启动解压到应用 `filesDir/python`，用 `.rev_<PY_REV>` 标记避免重复解压；版本变化只重建运行时目录，不清除应用设置、历史、任务、凭据与下载文件。
- `linkdown_napi.cpp`
  - 提供 `init` 和 `invoke`。
  - 用 `dladdr` 定位模块所在目录并加入 `PYTHONPATH`。
  - 初始化前把 `libpython3.12.so.1.0` 等依赖提升到全局符号表。
- `python/bridge.py`
  - ArkTS 与上游 `android_bridge` 之间的轻量适配层。
  - 通过后台线程和事件队列工作，ArkUI 轮询进度/结果。
- `remux_napi.cpp`
  - 提供 `remux(video, audio, out)`：AVDemuxer 读取视频/音频流，AVMuxer 按 PTS 交错写入。
  - 当前只支持 MP4 容器与流拷贝；失败时保留分离的原始文件。

## 构建与运行

### 环境

- macOS
- DevEco Studio（默认路径 `/Applications/DevEco-Studio.app`）
- HarmonyOS SDK API 26、ohpm、Node.js（随 DevEco 自带）

### 构建 HAP

```bash
tools/build_hap.sh
# 或只输出结果/必要错误（完整日志仍在 .build/logs）：
tools/build_quiet.sh
```

脚本在 `bridge.py` 变化时自动重打 Python 运行时 zip，随后完成依赖安装、`hvigorw` 构建和 HAP 打包。当前环境的 hvigor 打包进程找不到系统 Java，脚本会在 native/ArkTS 编译成功后用 DevEco 自带 JBR 调用 SDK 的 `app_packing_tool.jar` 生成 HAP。完整日志写入 `.build/logs/`（已被 git 忽略）。环境自检：`tools/check_env.sh`。

构建产物：

```
entry/build/default/outputs/default/entry-default-unsigned.hap
```

### 安装到模拟器

```bash
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
tools/install_debug.sh          # 需已有在线的鸿蒙模拟器；会安装并启动应用
# 或手动：
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
$HDC list targets
$HDC -t <serial> install -r entry/build/default/outputs/default/entry-default-unsigned.hap
$HDC -t <serial> shell aa start -b com.videodl.app.ohos -a EntryAbility
```

`dist/` 被 git 忽略，其中的旧本地包不代表最新构建，也不随仓库提供；仓库当前不发布预编译 HAP Release，请以本地重新构建的 `entry/build/default/outputs/default/entry-default-unsigned.hap` 为准（模拟器开发用未签名包）。

真机安装需签名：用 DevEco Studio 打开本目录，在 Signing Configs 中自动签名后运行；或自行生成签名后再安装。

## 当前限制与已知问题

- 当前是开发版，并非完整移植：网盘、Telegram、BT/磁力、直播录制、弹幕、图库/小说、Pixiv、B站完整登录/收藏夹/多来源列表、FFmpeg 转码/剪辑/GIF/字幕压制、原版完整 UI/字号/动效等仍待实现；后台下载与基础通知已接入（模拟器验证，锁屏/进程回收/真机待验收）；完整对照见 [docs/PARITY.md](docs/PARITY.md)，已知问题见 [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md)。
- Go 网盘引擎最小验证：Go 1.27.5 c-shared 可交叉编译 AArch64 库，但模拟器应用内 `dlopen` 因 musl `initial-exec TLS` 失败；纯 Go 静态可执行经 `hdc shell` 可运行，但应用沙箱 `execve` 被拒 `Permission denied (13)`。当前未接入网盘，不改为远程服务器方案；准确记录在 [docs/CONTRACTS.md](docs/CONTRACTS.md) §7。
- 运行中下载一个 worker 串行；重启/跨进程续传依赖重新解析原链接并复用原目录临时文件，受限链接、登录后内容或选项变化可能失败。
- 真机签名安装、后台长时间/锁屏下载、进程回收后的自动恢复、真实登录/实际发送分享、网络切换等尚未验收；模拟器通过不等于真机通过。默认保存目录选择、默认清晰度/仅音频逐档选档未完整模拟器回归，已标“已实现未测试”；已完成文件分享面板与导出已在模拟器验证。
- 项目记忆与接口契约：[AGENTS.md](AGENTS.md)、[docs/STATE.md](docs/STATE.md)、[docs/CONTRACTS.md](docs/CONTRACTS.md)、[docs/BUILD.md](docs/BUILD.md)。

`hdc shell` 的普通 shell 用户无权直接列举应用沙箱文件，可以在应用内复制路径并通过“导出 / 另存为”取出文件。

## 修改 Python 侧

- 可维护源码在 [python/bridge.py](python/bridge.py)。
- 重新打包标准库 zip：

  ```bash
  tools/repack_python_zip.sh
  ```

  脚本直接以现有 `entry/src/main/resources/rawfile/python312.zip` 为基线，仅替换其中的 `bridge.py`，确定性重写 zip，并从 zip 哈希生成 `entry/src/main/resources/rawfile/python_rev.txt` 与 `entry/src/main/ets/generated/PythonRev.ets`。不再依赖 `/tmp/ohos_py_stage` 或手工 stage。
- 修改 `bridge.py` 后无需手动改 `PY_REV`：`tools/build_hap.sh` 会自动检测差异、重打 zip 并生成新版本标记，安装启动后应用按 `.rev_<PY_REV>` 重新解压运行时。
- 运行库来源：ohos-python release 20261218 的 CPython 3.12.16 standalone 包（含 SSL）。依赖通过 pip 以 `--only-binary=:all: --platform any --python-version 3.12` 下载；CA 证书为 certifi 的 `cacert.pem`。
- Android 端专用代码（MediaStore 导出、Kotlin 下载服务等）未在鸿蒙侧运行；当前桥接只走可用的 Python 核心路径。

## 与原版相比仍缺少的能力

当前版本是“核心解析下载 + 常用界面”的移植开发版，**尚未达到原版功能和 UI 交互完全一致**。主要缺口：

- 网盘：百度、夸克、123、UC、迅雷、Mega、PikPak。
- Telegram、BT/磁力、直播录制。
- 神评、弹幕、图库、小说。
- 剪辑/GIF、字幕压制。
- 其他站点 Cookie 导入、评论、代理设置。
- 字号与字体导入、完整视觉对齐与动效（蓝色主题浅/深/跟随系统已模拟器验证；交互动画仅记录待办）、弹幕版、内核在线更新；默认清晰度/仅音频/保存目录为已实现未测试。
- 收藏夹/多来源列表切换、Pixiv 选集、悬浮窗。
- 原版各对话框、底部面板、图标、动效及剩余设置项尚未逐项对齐。
- 原版的 Java/Kotlin 回调（页面抓取、JS 引擎、自定义加解密、MediaStore 落盘等）仍需在鸿蒙侧提供替代实现。

## 开发自检与功能对照

- `python3 tools/test_bridge.py`：离线 Python 桥接契约测试（fake `android_bridge`，18 项）；`python3 tools/test_link_extract.py`：离线链接提取（20 例）；`node tools/test_store.mjs`：任务 store 自动测试（54 assertions，使用 DevEco 内置 Node）。
- `python3 tools/check_parity.py [--extract]`：校验并提取原版 Android → 鸿蒙功能对照表（`docs/PARITY.md`、`docs/parity_inventory.json`）。
- `tools/smoke_test.sh`：先做离线打包/对照表校验，再在有在线模拟器时启动应用做最小进程烟测；无在线设备时返回 2。
- `tools/check_diff.sh`：查看改动面、`git diff --check` 与产物告警。
- 当前有效进度、接口契约、已知问题和构建细节见 `docs/STATE.md`、`docs/CONTRACTS.md`、`docs/KNOWN_ISSUES.md`、`docs/BUILD.md`。

## 许可与声明

- 上游 link-downloader：GPL-3.0
- CPython：PSF License
- yt-dlp：Unlicense
- certifi：MPL-2.0
- OpenSSL：Apache-2.0
- 其余组件见 `notices/` 与各组件 LICENSE。
