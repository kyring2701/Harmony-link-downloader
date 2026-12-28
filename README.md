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
- 支持粘贴链接解析、下载进度、取消下载。
- 解析结果会保存到解析历史；下载完成后会写入已下载历史。

### 下载与历史管理

- 任务页：任务项支持本地播放、导出/另存为、关联字幕导出和单项删除，另有清空全部任务记录；任务记录持久化。
- 历史页：解析记录 / 已下载记录切换、搜索、按上游分区筛选、删除单条记录、清空记录。
- 导出 / 另存为：调用系统文件保存选择器（`DocumentViewPicker`）把沙箱中的成片、字幕或封面复制到用户选择的位置。

### 播放与选集

- 下载结果、任务页和历史详情可打开内嵌 `Video` 播放器播放沙箱成片，支持原生进度、暂停/播放和全屏控件。
- 解析结果为合集/分 P 时显示“选集”入口，通过 `collection_entries` 懒加载列表，可切换到所选分 P 重新解析。
- 顶层播放列表（如 B 站合集）解析后自动打开选集面板，并保留“播放列表”卡片可再次打开。
- UP 主主页等带 `posts` 的播放列表支持“加载更多”，通过 `collection_more` 增量追加并保留已加载条目；已显示“已加载 / 共 N 个”。未登录时点击会显示上游的登录提示。登录后实际翻页尚未验证。

### 首页、设置与系统集成

- 首页：链接输入框、粘贴按钮、卡片式结果、下载按钮、状态提示，底部固定输入区（下载中可取消）。
- 抽屉导航：下载、历史记录、设置、新手帮助、上游分区、最近任务。
- 设置页：每个文件连接数、编码偏好（兼容/体积/画质/H.264/H.265/AV1/VP9）、显示 HDR/杜比视界版本、同时下载字幕；配置持久化。
- B 站扫码登录卡：支持生成并显示二维码、轮询等待/扫码状态、刷新二维码、取消和退出登录入口。已实测二维码生成与显示、等待轮询、取消恢复；因没有可扫码的 B 站账号，**登录成功态、退出登录和登录后 UP 主投稿分页尚未真机走通**。
- 封面保存：解析卡片支持通过上游 `cover(key, out_dir)` 获取封面并导出 JPG（已用 B 站视频实测）。
- 字幕文件：下载时会把上游返回的 SRT 字幕（路径/语言/名称）记录到结果卡片与任务记录，可逐个导出（已用 TED 演讲实测简中、英文字幕随视频下载并导出）。
- 分享接收：声明 `ohos.want.action.sendData` + `text/plain`，冷启动（`onCreate`）和热启动（`onNewWant`）均从 Want 参数/URI 提取首个 HTTP 链接，自动填入首页并解析；已验证带标题与尾随中文的分享文本。

## 界面截图

| 首页 | 本地播放 | 选集 |
| --- | --- | --- |
| ![首页](docs/screenshot.jpg) | ![本地播放](docs/playback.jpg) | ![选集列表](docs/collection.jpg) |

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
  - 首次启动解压到应用 `filesDir/python`，用 `.rev` 版本号避免重复解压。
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
```

脚本依次完成依赖安装、`hvigorw` 构建和 HAP 打包。当前环境的 hvigor 打包进程找不到系统 Java，脚本会在 native/ArkTS 编译成功后用 DevEco 自带 JBR 调用 SDK 的 `app_packing_tool.jar` 生成 HAP。

构建产物：

```
entry/build/default/outputs/default/entry-default-unsigned.hap
```

仓库内已放置一份可直接用于模拟器的未签名安装包：

```
dist/link-downloader-harmonyos-dev-unsigned.hap
```

### 安装到模拟器

```bash
HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
$HDC -t 127.0.0.1:10100 install -r dist/link-downloader-harmonyos-dev-unsigned.hap
$HDC -t 127.0.0.1:10100 shell aa start -b com.videodl.app -a EntryAbility
```

真机安装需签名：用 DevEco Studio 打开本目录，在 Signing Configs 中自动签名后运行；或自行生成签名后再安装。

`hdc shell` 的普通 shell 用户无权直接列举应用沙箱文件，可以在应用内复制路径并通过“导出 / 另存为”取出文件。

## 修改 Python 侧

- 可维护源码在 [python/bridge.py](python/bridge.py)。
- 重新打包标准库 zip：

  ```bash
  tools/repack_python_zip.sh [stage目录]
  ```

  脚本默认使用 `/tmp/ohos_py_stage`，会把仓库的 `bridge.py` 拷入 stage 后重新生成 `entry/src/main/resources/rawfile/python312.zip`。stage 内含上游 Python 核心、依赖包与 CA 证书；换机器重建时需要重新准备 stage（见下）。
- 修改 `bridge.py` 后要同步递增 `entry/src/main/ets/pages/Index.ets` 中的 `PY_REV`，安装后应用才会重新解压运行时。
- 运行库来源：ohos-python release 20261218 的 CPython 3.12.16 standalone 包（含 SSL）。依赖通过 pip 以 `--only-binary=:all: --platform any --python-version 3.12` 下载；CA 证书为 certifi 的 `cacert.pem`。
- Android 端专用代码（MediaStore 导出、Kotlin 下载服务等）未在鸿蒙侧运行；当前桥接只走可用的 Python 核心路径。

## 与原版相比仍缺少的能力

当前版本是“核心解析下载 + 常用界面”的移植开发版，**尚未达到原版功能和 UI 交互完全一致**。主要缺口：

- 网盘：百度、夸克、123、UC、迅雷、Mega、PikPak。
- Telegram、BT/磁力、直播录制。
- 神评、弹幕、图库、小说。
- 剪辑/GIF、字幕压制。
- 其他站点 Cookie 导入、评论、代理设置。
- 主题与字号、默认清晰度、仅音频、弹幕版、文件保存目录、内核在线更新。
- 收藏夹/多来源列表切换与批量下载、Pixiv 选集、后台任务/通知、悬浮窗。
- 原版各对话框、底部面板、图标、动效及剩余设置项尚未逐项对齐。
- 原版的 Java/Kotlin 回调（页面抓取、JS 引擎、自定义加解密、MediaStore 落盘等）仍需在鸿蒙侧提供替代实现。

## 许可与声明

- 上游 link-downloader：GPL-3.0
- CPython：PSF License
- yt-dlp：Unlicense
- certifi：MPL-2.0
- OpenSSL：Apache-2.0
- 其余组件见 `notices/` 与各组件 LICENSE。
