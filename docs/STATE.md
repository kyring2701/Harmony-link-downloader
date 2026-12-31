# 开发状态

## 2026-12-31 · R8.3 限速控件与 BT Tracker 管理

- **下载设置限速**：`DownloadsSettingsPage.ets` 由 8 档下拉改为滑块（0–20480 KB/s，步进 64）+ 数值输入 + KB/s / MB/s 切换 + 不限速按钮 + 应用；`Index.ets` 新增 `panChangeSpeedKB(kb)`，校验 `Capabilities.settingAccepts('speedLimitKB', kb)`（0–1048576）后写入、持久化 `PanSettings` 并立即 `syncSpeedBudget(true)` 下发两引擎；修复双引擎并发时总限速 1 KB/s 被拆成 Go=0（不限速）的问题（最小自定义值 2 KB/s）。`SettingsPage.ets` 透传 `onSpeedLimit`。
- **BT Tracker 管理**：Go 队列新增 `Task.Trackers` / `TaskView.Trackers` 与 `TrackerSetter` 接口（`pan/internal/queue/trackers.go`，`NormalizeTrackers` 支持多行/逗号、去空白、仅保留 udp/http/https、去重、上限 100、`SetTaskTrackers` 落盘）；`pan/internal/provider/torrent/torrent.go` 的 `taskSource` 携带 Trackers，`Manager` 维护运行中种子句柄 `live`，`applyLiveTrackers` 用种子自身 Tracker + 用户 Tracker + 公开列表（私有种子不加公开）经 `t.ModifyTrackers` 热更新；`pan/cmd/pan-engine/main.go` 新增 `setTrackers` 方法。ArkTS 侧 `PanModels.ets`/`TaskCompat.ets`/`PanService.ets` 接通，`Index.ets` 的 BT 任务卡新增 Tracker 面板（多行草稿、保存并应用、逐项删除、数量徽标与状态）。
- **构建与自动化验证**：`python3 tools/host_compat.py --check` OK（Go methods 57）；Go `go build ./internal/queue/ ./internal/provider/torrent/ ./cmd/pan-engine/` 通过；新增 `pan/internal/queue/trackers_test.go` 3 项测试通过；`tools/build_quiet.sh` 成功，HAP `entry/build/default/outputs/default/entry-default-unsigned.hap` 70,234,166 bytes；`update_progress.py --check`、`check_parity.py` 通过；node 测试（artifacts 24、asset_key 33、compat 215、r6 27、resume_policy 37、resume_service 52、store 54、task_lifecycle 44）与 python 测试（bridge 43、r82_retry、r82_filename、contracts）全部通过。
- **模拟器验证**：HVD `mt`（API 26，ARM64）冷启动后 `127.0.0.1:5555` 在线，新 HAP `install -r` 覆盖安装成功并启动（pid 4352），首页布局含“下载/历史/粘贴/解析”。**仅做了安装与启动验证**：限速滑块/数值输入、Tracker 面板与运行中热更新的模拟器端交互与真实下载回归尚未逐项实测，不能视为已验证通过。
- **未完成**：H01–H30 的逐项修复与回归未在本轮逐一重新核验，仍以 [BUGS.md](BUGS.md) 为准。

## 2026-12-31 · R8.2 发布后复查

版本基线 8f81f0c。当前优先排查 [H01–H04](BUGS.md)，尤其是移除记录请求同时删除成品。进度台账更新于 12 月 30 日，仅调整展示，不改变功能评分。补齐续传测试依赖。后续按[发布规范](RELEASING.md)记录证据。

## 历史基线

### STATE — 2026-12-29（基线 7f80bbd：FFmpeg 原生正式集成 + 媒体处理 + 全局限速/下载验收）

> **2026-12-31 R8.2 FULL（模拟器实机验证，非真机）**：修复用户反馈的下载与任务控制链问题：下载中切任务页不再触发 `markInterrupted` 误标失败；失败/暂停任务可从更多菜单移除且重启不复活（仅删记录不删已完成文件）；Python 受控补丁 `patches/0004-bridge-download.patch` 为忽略 Range 的中途断流增加 12 轮/180 秒收敛预算并消除直链重复扩展名（`.mp4.mp4` → `.mp4`）；`TaskRow` + `@ObjectLink` 让任务进度原地实时刷新；解析输入区成功后收起，结果与下载操作不被键盘/导航遮挡。主题新增 8 个持久化强调色（默认 DeepSeek 蓝）、真实纯黑 OLED 主背景/表面层级、导航选中态按强调色切换及统一线性图标，外观页以真实导航/按钮/进度/开关/文字预览替代大色块。验证（最终安装 HAP，SHA-256 `6ac8ef9e6012a48cc006fb243b84eb89ada34d6d6fd80ebfa85ade58cc44b680`，70,135,697 bytes）：`upstream.py verify --hap` 通过（patches=4，zip/HAP `py-f20ca05ad21b`）；`test_upstream.py` 26/26；`test_r82_retry.py` 1/1、`test_r82_filename.py` 4/4、`test_task_lifecycle.mjs` 44 assertions；本地 HTTP 下载矩阵 10 类场景（5 个成功样本文件大小/SHA-256/任务增量 1 全部通过，404/403/429/500/503 显示明确错误且不建任务）；真实暂停 1,742,848 bytes 稳定 → 恢复实测 HTTP 206 Range 分段 → 完成 2,097,152 bytes，SHA-256 `3c631228…3bebb56372` 与 fixture 一致，最终名 `pausesafe.mp4`；主题脚本 11/11（浅色/深色/OLED 像素差异、8 强调色切换、重启持久化、恢复默认）；343 步混合导航压力 49 轮全部存活且预期 UI 正常。**未完成/未覆盖（不得视为通过）**：页面级可中断侧滑返回与回弹、可拖动底部面板、原生玻璃模糊/HdsTabs 材质透射、减少动态效果与玻璃偏好开关、录屏/连续关键帧、FPS/冷热启动首帧性能、300+ 全功能混合交互、50 项导航中仅 10 项有独立证据（T01–T04/T10/T12/T15/T21/T23/T35）；网盘/BT/登录、文件/播放器/图集、真实 B 站及仅音频/清晰度/选集均未在最终 HAP 回归；宿主机 Python 3.9 的 `test_consistency.py` 仍有 10 个环境错误（9×上游 PEP 701 f-string + 缺 yt-dlp）。`Index.ets` 未瘦身（本轮重构前 8760 行，修改后行数见 R8.2 报告）；未改上游主版本，仅维护 `patches/0004-bridge-download.patch`。详见 `docs/R8.2-Full-Review.md`、`remaining.md` 与最新 Release。

> **2026-12-30 R8.1 UI DESIGN OVERHAUL（模拟器实拍 + 真实验证）**：重构四个一级页面与悬浮导航：下载（标题/自然输入面/三快捷入口/真实解析结果/清晰度底部面板）、任务（连续列表/轻量筛选/长按多选/唯一高频操作）、文件（真实本地文件连续列表/分类/搜索/长按多选/底部操作面板，过滤 `.part/.vstate` 临时文件）、我的（系统设置式四分组并显示当前值）；统一线性图标与选中态品牌蓝资源，修复 `Icon` fillColor 导致开放路径被填成黑块的问题；MiniTaskBar 仅在文件/我的显示，首页使用导航任务点提示，避免遮挡解析结果与下载按钮。真实 B 站公开视频解析成功，修复解析后清空输入（现保留输入）、补齐清晰度底部面板打开/选择/返回，并实测 360P 与 1080P 下载完成；实拍浅色/深色/OLED/大字号。验证：`check_parity.py`、`check_theme_contrast.py`（68 对 AA）、`update_progress.py --check`、`test_bridge.py` 43、`test_contracts.py` 8、`test_resume_policy.mjs` 37、`test_resume_service.mjs` 43、`test_store.mjs` 54、`test_r6_features.mjs` 20 全通过，`test_consistency.py` 51/52（1 项因 bundled Python 无 yt-dlp metadata 的环境错误）。最终 HAP 69,980,720 bytes，SHA-256 `3f88e98103dfeacd9c2203c6bbc86d66368e085e837ccd68d178fa6b892ce492`，`upstream.py verify --hap` 通过（`py-fe175f94e56c`）。**未完成**：`Index.ets` 仍为 8760 行（基线 8610，未瘦身，旧网盘/登录/图集/合集/播放器 builder 仍在 Index）；任务详情仍沿用旧卡片风格，网盘业务页仅做样式清理；35 项导航矩阵实测 21 项通过、14 项因无网盘/登录/图片夹具或无法安全自动化未执行；真实 Range 中断重启续传、网络切换、横竖屏、帧时间/掉帧未测；详见桌面 `R8.1-Design-Review.md`。

> **2026-12-30 R8-FULL 原生 UI 重构轮（连续自主开发）**：建立 `design/Tokens.ets`、`design/Format.ets` 与 24 个品牌 SVG 图标（base/dark 各 24）；新增 `components/ui` 6 个复用组件与 `components/navigation/BottomNav.ets`；新增 `pages/r8` 16 个独立页面（Home/Tasks/TaskDetail/Files/History/Favorites/MediaTools/Settings 及下载/网络/存储/外观/内核/账号/帮助/关于），由 `Index.ets` 统一导航壳接入；首页、任务、文件、历史、收藏、媒体工具、设置各页及子页已真实运行/截图验收；真实 B 站公开视频解析成功并实测 360P 下载启动、任务页进度刷新、暂停（修复 ForEach Key 不随动态字段更新问题）、继续、离开任务页返回后继续下载；修复清晰度底部面板布局与底部导航遮挡、核心设置版本刷新、修复浅色对比度（34 组 base 最低 4.81:1、dark 4.69:1 AA）。验证：`check_parity.py`/`update_progress.py --check` 通过，`test_bridge.py` 43、resume policy 37、resume service 43、compat 215、store 54、r6 20 断言全部通过；最终未签名 ARM64 HAP 69,939,840 bytes，SHA-256 `0300fc0359a6a21c5a070654a1a769fc23c515ad61490eaff16a3ae7485e4b00`；`upstream.py verify --hap` 通过（`py-fe175f94e56c`），覆盖安装 127.0.0.1:5555 启动成功。**未完成/未通过**：`Index.ets` 行数未下降（7675→8610，旧网盘/登录/播放器/图集/评论/合集弹层 builder 仍在 Index，尚未达到实质瘦身）；网盘文件夹、登录页、播放器全屏、图集预览、评论、确认框取消等未在新 UI 下逐项验证；T01–T25 仅部分手工验证（详见 `.build/r8-full/navigation-tests.json`）；未做性能基准/录屏/真机验证。本轮不等同于 R8-FULL 全部完成。

> 2026-12-29，项目维护者反馈已完成真机测试，本次测试范围内结果与模拟器一致。尚未提供逐项用例、机型及日志，因此逐项真机验证数量仍按已有证据统计。

> **2026-12-30 凌晨 R8 视觉与无障碍增量轮（夜间连续开发）**：在 `Index.ets` 修正结果卡片、任务页动作区小屏挤压（改 Flex 换行），任务标题/状态限制行数并省略，进度条/图集图片补充无障碍文案；设置页开关标签对齐，仅 Wi-Fi 说明与省流量严格阻断语义同步实际行为；新增 `tools/check_theme_contrast.py`（base 34 组最低 4.51:1、dark 34 组最低 4.88:1，全部 AA），调整 base `ds_selected_bg`。自动化：`test_bridge.py` 43、`test_resume_policy.mjs` 37、`test_resume_service.mjs` 43、`test_compat.mjs` 215、`test_store.mjs` 54、`test_r6_features.mjs` 20 assertions 全部通过；`check_parity.py`、`update_progress.py --check` 通过。构建：`tools/build_quiet.sh` 通过，未签名 ARM64 HAP 67,678,728 bytes，SHA-256 `e84566b71ed7d72f05113275c0650428f237ec70f432b268c251932a35cc7bcf`，`upstream.py verify --hap` 通过（zip/HAP `py-fe175f94e56c`）。模拟器：HVD `mt` 在 `127.0.0.1:5555` 在线，`install -r` 覆盖安装后原登录配置保留；实拍首页、导航抽屉、设置外观/网络页，修复开关标签居中、省流量说明与实现不一致及旧版移植提示；未清数据，未重跑真实下载/解析/播放回归，未拍深色/OLED。R8 仅增量视觉与无障碍修正，未完成全局页面拆解与完整视觉重构，UI-014 记部分实现/未完整验证。详见 `docs/CHANGELOG.md`。

> **2026-12-30 凌晨 R5.1 恢复闭环（夜间连续开发）**：新增纯策略 `entry/src/main/ets/services/ResumePolicy.ets` 与服务层单点调度：恢复启动仅一处决策，每次尝试最多启动一次（busy 重排队、rejected 按 token→重新解析→失败单步推进），任务入队持久化 `videoKey/title/platform/uploader/duration/wantSubs` 并在重启后沿用原偏好。`python/bridge.py` 重新解析按稳定 `video_key` 与原版选项签名精确匹配，无法唯一确认时保留进度并回报 `reselect` 要求重选；续传结果仅在真实证据下标记 `resumed_bytes/new_directory/resumed_existing/redownloaded/unknown`。测试：`test_bridge.py` 43 checks、`test_resume_policy.mjs` 37、`test_resume_service.mjs` 37、`test_compat.mjs` 215、`test_store.mjs` 54 assertions 全通过；`update_progress.py --check`、`check_parity.py` 通过。本轮无在线 hdc 设备，R5.1 以主机契约/服务层测试为证据，未重跑模拟器真实中断续传；真机/真实站点仍待补证。详见 `docs/CHANGELOG.md`。

> **2026-12-30 凌晨 R6 流量/字号/图集轮（夜间连续开发）**：新增 `NetworkPolicy.ets`（仅 Wi-Fi 与省流量：蜂窝/未知网络阻断新任务、提示、网盘批量任务自动暂停、恢复 Wi-Fi 后自动 pump；设置持久化），`Appearance.ets` 四档字号经 `setFontSizeScale` 应用与 OLED 纯黑主题；`RuntimeCompat.normalizeGallery` 与 parse 显式保留 `vd_gallery`，视频卡片新增图集预览/多选/全选，选中图片以 `pick` 随任务持久化并透传 Python bridge 下载/重解析。新增 `tools/test_r6_features.mjs` 20 assertions；`test_resume_service.mjs` 扩至 43、`test_resume_policy.mjs` 37、`test_compat.mjs` 215、`test_store.mjs` 54、`test_bridge.py` 43 全部通过；`build_quiet.sh` 构建通过（`entry-default-unsigned.hap` 67,673,215 bytes），`update_progress.py --check` 与 `check_parity.py` 通过。台账 SYS-006/SYS-015/UI-008/VID-017 以部分实现记，计划实现进度 59.6%、全功能覆盖率 58.1%、实测完整验证 32.3%；本轮无在线 hdc 设备，以上为离线/构建证据，未做真实网络切换与图集下载的模拟器/真机验证。详见 `docs/CHANGELOG.md`。


> **2026-12-29 发布整理轮（仅文档、工具与 README；业务源码修改 0 行）**：当前业务基线为 `91617b0`。新增权威进度数据 `docs/porting_status.json`（93 条：原 91 条 + 上游已有但旧表遗漏的抖音 `VID-026`、微信视频号 `VID-027`）与生成脚本 `tools/update_progress.py`，统一生成 `docs/PARITY.md`、`docs/assets/porting-progress.svg`、`docs/assets/module-progress.svg` 以及 README 的看板/完整功能表；`--check` 校验生成物一致性，`tools/check_parity.py` 通过 93 行。当前功能数口径：完整实现 31 / 部分实现 27 / 未实现 35（含主动暂缓 4 项），计划实现进度 48.9%（43.5/89），原版全功能覆盖率 47.8%（44.5/93），实际验证通过率 32.3%（30/93，仅模拟器完整端到端验证计入，真机完整验证 0 项）。HAP 沿用 `91617b0` 构建产物 `entry/build/default/outputs/default/entry-default-unsigned.hap`：67,051,183 bytes，SHA-256 `517439464c10f748d22d35f4fd934204860718c58154009895f53417ab80b662`；已覆盖安装 `127.0.0.1:5555`，进程启动成功，沙箱设置/历史/任务/账号数据目录保留。发布说明与下载见 README 的安装与使用；未新增设备功能验证，不改变本文下方既有证据结论。

## R1/8 架构轮（2026-12-29：版本同步、确定性打包、Go 兼容与补丁管理；不新增业务功能）
- 新增 `tools/upstream.py` + `upstream.lock.json`（锁定已验证上游 `a5bdd54ce74774f7bcad5afd86db3117f0cf4d49`、322 个受管文件哈希、Python 依赖 2026.12.12/0.9.0、Go 工具链与 3 个补丁）；`check/sync --dry-run/verify/sync --commit <SHA>` 支持分类、阻断、临时目录验证、保护文件/本地修改、失败回滚与机器报告 `.build/reports/upstream-sync.json`。
- 三个鸿蒙限速差异落为受控补丁 `patches/0001-fastdl-ohos-speed-limit.patch`（app/fastdl.py）、`0002-pan-engine-ohos-speed-limit.patch`（pan/cmd/pan-engine/main.go）、`0003-queue-ohos-speed-limit.patch`（pan/internal/queue/manager.go），可在干净上游基线重放；冲突阻断不覆盖。
- `tools/python_pack.py` 静态解析 Gradle `syncPythonCore`；管理共享 Python/通配 core/*.py、Bridge 源目录、资源/字体、`python/bridge.py`、`app/_bundled.py`；依赖与 Python 3.12 语法校验，ZIP 内受管清单 `.ohos_managed.json`，保留未管理运行时/第三方内容；哈希无变化跳过，相同输入 ZIP/rev 确定；`tools/repack_python_zip.sh` 与 `tools/build_hap.sh` 已接入。CPython 运行时未改，仍为 3.12.16。
- `tools/pan_build_cache.py` 接入 `build_pan_engine.sh`：缓存键覆盖源码、mod/sum/vendor、工具链、脚本、构建参数、补丁与配置；命中仍校验目标 SHA-256；当前 `go 1.27.0` 隔离兼容变通保留，超范围版本声明明确阻止。TLS、FFmpeg 与既有下载/限速算法未改。
- 验证：`tools/check_parity.py` 93 行通过；`update_progress.py --check` 通过；`test_bridge.py` 21 项通过；`test_upstream.py` 21 项全部通过（临时目录）；`tools/build_quiet.sh` 正式 HAP 构建成功（67,054,989 bytes），`upstream.py verify --hap` 通过（zip/HAP 均为 `py-f3243bf8a186`）；`build_pan_engine.sh` 首次按键重建一次后再次执行缓存命中；无在线 hdc 目标，模拟器/真机本轮烟测未执行（`smoke_test.sh` exit 2，离线检查通过）。业务实现/验证通过率未因架构轮上调。
- 接口/维护说明：`docs/UPSTREAM.md`；构建与打包：`docs/BUILD.md`。R2 复用 `upstream.py`（同步/分类/补丁）、`python_pack.py`（Gradle 解析/确定性打包/verify_hap）、`pan_build_cache.py`（Go 缓存键/清单/版本守卫）。

## 上一轮结果（基线 7f80bbd）
- **进程内 FFmpeg 正式集成（模拟器 L1–L6 分项验证）**：FFmpeg 7.1.1（LGPL-2.1-or-later，无 GPL/nonfree）+ LAME 3.100（LGPL-2.0-or-later，仅 libmp3lame）由 `tools/ohos_ffmpeg/build.sh` 用 OHOS NDK clang 交叉编译，静态链接为 `entry/src/main/cpp/libs/arm64-v8a/libffmpegcore.so`（约 3.3 MB），经 `ffmpegwrap_napi.cpp` / `MediaService.ets` 接入 `DownloadService`；不依赖外部可执行文件、不默认转码。
- **媒体处理验证**：真实生成测试媒体与本轮真实下载媒体均通过 FFmpeg 完整解码校验：B 站 1080P H.264+AAC 合流产物 1920×1080 / 24fps / 3:28.11 / AAC 48 kHz 立体声（42.4 MB），抖音 1080×1920 / 60fps / 10.05s（18.6 MB）；仅音频提取 M4A（AAC copy）、MP3（libmp3lame）及常用封装（MP4/MKV/MOV/MP3/ADTS/FLAC/OGG/Opus/WAV/MPEGTS；视频 stream copy）已接入，输出原子写入 `.part` 后改名、失败保留原下载文件；在正式 HAP 上完成 `source.mp4` → M4A（`已提取音频`，96,951 bytes）与 MP3（`已转换音频`，146,137 bytes）真实任务，M4A 在任务页播放验证；B 站合流产物已验证播放及“导出 / 另存为”保存到系统 Download，重名保护沿用既有导出逻辑。剪辑/GIF/字幕压制/弹幕烧录/通用视频转码不在本轮实现范围。
- **全局限速（部分验证，用户叫停完整矩阵）**：Python 侧对活动下载器动态改写 `params['ratelimit']` 并同步 FastDownloader 令牌桶；Go 侧新增运行时 `setSpeedBudgetKB` 且不落盘，由首页 `syncSpeedBudget` 按活动任务把总限速拆分给 Python/Go，解除限速恢复原连接数偏好。host `tools/test_speed_fastdl.py` 通过（256 KiB/s 实测 256.0/255.9，1024 KiB/s 实测 1023.9/1023.4，1024→256→不限速动态切换 1020→315→瞬时恢复）；模拟器 Python 实测 M4A 256 KB/s 为 253.5 KiB/s、M4A 1 MB/s 为 980.8 KiB/s、视频 1 MB/s 为 1003.7 KiB/s。**未完成**：Python+Go 同时下载、多任务并发、BT 限速、处理中动态改限速、强杀重启恢复的完整实测；`tools/test_speed_limit.py` 在本机因缺 host `yt_dlp` 未能运行。不能据此宣称全引擎叠加超限已消除。
- **下载平台验收（模拟器正式 HAP）**：B 站公开视频解析/下载/AVMuxer 合流/系统导出/完整解码通过；抖音公开视频解析/下载/完整解码通过；百度网盘（账号登录后）公开分享目录解析→选择 `666.zip`→下载完成→应用 MD5 校验通过，沙箱文件 150 B、MD5 `6aba7b710fb46b051a28fb8627361155` 与拉取到 host 的文件一致；123 云盘公开分享链接解析与目录列表通过（559.7 MB），下载失败为 123 账号/分享者自用下载流量耗尽（错误码 5113），属外部配额阻塞；视频号解析失败：需先登录腾讯元宝，当前 Harmony UI 未接入元宝网页登录（错误文案提到的「登录元宝」按钮不存在），列为缺口。
- **输入框修复（模拟器验证通过）**：解析成功清空输入框，连续解析 B 站、抖音无需重启，第二次不会拼接旧 URL；清空后从解析结果下载抖音，任务 `sourceUrl` 仍正确。
- **构建**：最新 HAP `entry/build/default/outputs/default/entry-default-unsigned.hap` 为 67,051,183 bytes（baseline 63,482,904 bytes 起净增约 3.57 MB；含 `libffmpegcore.so` 及 Python 修正），已覆盖安装到 `127.0.0.1:5555`，账号与任务数据保留。模拟器当前进程（Python+Go 已启动、空闲）RSS 337,880 KB、CPU 3%；冷启动分阶段耗时/轮询频率未做完整基准。
- **自动测试**：`check_parity.py` 通过（91 行）；`test_bridge.py` 21 项通过；`test_speed_fastdl.py` 通过；`smoke_test.sh` 进程存活通过（布局文案 WARN）；Go `go test` 因 vendor/modules.txt 与 go.mod 不一致未直接运行（`tools/build_pan_engine.sh` 构建通过并被装载，Baidu 下载已在模拟器通过）。
- **新增/修改文件**：`tools/ohos_ffmpeg/`、`entry/src/main/cpp/ffmpegwrap_napi.cpp`、`entry/src/main/cpp/types/libffmpegwrap/`、`entry/src/main/cpp/libs/arm64-v8a/libffmpegcore.so`、`MediaService.ets`、`tools/test_speed_fastdl.py`；桥接/Go 限速预算/`DownloadService`/`Index.ets`/`python/bridge.py`/`app/fastdl.py`/`repack_python_zip.sh`；`AppScope/app.json5` bundle 改为 `com.videodl.app.ohos` 便于与 Android 版共存，应用名保持鸿蒙测试版命名。

## 上一轮记录（历史，部分状态已被上节替代）

## 环境与基线
- 仓库 `/Users/jikaiyue/Documents/linkdown`，分支 `main`，本轮基线 `b6f4637aa2295b7e83f4ed7ebee5247e81a23cba`；`移植复盘.txt` 为用户文件，保留且不提交；`entry/.cxx/` 构建缓存不入库。
- 模拟器 `127.0.0.1:5555`（API 26，ARM64，带窗口 GUI 运行，保持已保存应用数据与账号）；构建 `tools/build_quiet.sh`，Go 增量 `tools/build_pan_engine.sh`；日志在 `.build/logs/`（不提交）。
- 正式应用同进程双内核：`Index.ets → PythonBridge/DownloadService → liblinkdown.so → CPython 3.12.16 → python/bridge.py → 上游 android_bridge/app.core/yt-dlp`；`Index.ets → PanService/PanBridge → libpanbridge.so → libpanengine.so（原版 Go pan-engine，ohosnapi）`。原版 Go 业务包修改 0 行；仅桥接事件层 `pan/cmd/pan-engine/ohos_export.go` 拆分到 `native_event_pipe.go`（不改上游业务算法）。

## 本轮已完成（实现/自动测试/模拟器验证分别标注）
- **登录与主线程稳定性（模拟器验证通过）**：
  - B 站二维码/状态改走 `python/bridge.py` 后台 RPC 队列 + `LoginService.ets` 定时取结果，`qr_start/qr_poll/bili_status/bili_logout` 不再在 ArkUI 主线程同步执行。自动测试覆盖 RPC 契约；模拟器点击“生成登录二维码”后上游返回“网络异常，正在重试… 查询登录状态失败: 请稍后重试”，界面保持可操作、无主线程冻结/崩溃。真实扫码登录需用户参与。
  - 同一二维码禁止并发轮询；关闭、离开设置页、进入后台停止定时器；旧请求以 generation 校验丢弃，不覆盖新登录态；网络异常/超时转中文提示并结束轮询。
  - 网盘轮询增加会话 generation/并发保护，旧 Provider 请求或旧成功刷新不能覆盖新会话；页面/后台生命周期只在设置页运行。
- **Go 事件队列（自动压力测试通过；软上限如实记录）**：
  - 新增 `pan/cmd/pan-engine/native_event_pipe.go` 与 `native_event_pipe_test.go`，8 项压力测试覆盖大量 progress/非 progress、混合关键事件与终态顺序、暂停/恢复/重试、消费端长期停止后恢复、阈值淘汰、progress 合并 CPU 路径。
  - `nativeMaxPendingLines=512` 合并阈值、`nativeMaxDrainLines=256`、`nativeHardPendingLines=16384` 为**软积压阈值，非严格硬上限**。超限仅淘汰最旧 `progress/addProgress/listProgress/cleanupWarning`；命令回复、终态快照、error/fatal/captcha 等关键事件永不丢弃。纯关键事件积压可超过 16384 并记录日志，换取生产者不阻塞、协议不损坏；这是已记录风险。progress 仅在积压≥512 且新增 progress≥64 时合并，避免逐事件全量 JSON 解析。
- **AssetStore 密钥策略（自动测试通过）**：
  - 抽取 `services/AssetKeyPolicy.ets`，`PanService` 复用。覆盖已有账号时密钥读取失败/暂时不可访问/密钥缺失/长度异常（拒绝初始化、绝不生成覆盖）、旧 `account.key` 迁移与迁移写失败继续用旧密钥、并发创建冲突、首次安装失败回退；`tools/test_asset_key.mjs` 33 assertions，全部内存 fake，不接触真实账号。
- **视频下载与选档（模拟器 + 真实公开素材验证）**：
  - 新增 `services/VideoFormatPolicy.ets`：默认最高/指定清晰度（1080/720/480/360）选档与音频质量选择集中管理；仅音频选档失败明确报错，不回退下载完整视频。
  - 真实 B 站分享文本解析通过（含标题/时长/清晰度/编码/码率/大小/合集 98/98）；720P 默认选档实际下载产物为 1280×720 `avc1`+`mp4a`（`.build/video-test.mp4`，25,143,350 bytes）；仅音频 196/129/66 kbps 均完成，196k 文件 MP4 atom 校验仅 `soun/mp4a` 无视频轨；`choice` 持久化并在重启重试路径继续传递。
  - 设置中的默认清晰度与仅音频设置强杀重启后保留。
- **导出/目录/文件管理（模拟器验证通过）**：
  - 新增 `services/ExportService.ets`，Python 与 Go 下载完成导出/手动另存为共用；`fs.copyFile` 原生异步 Promise，不阻塞主线程；失败时保留沙盒原文件并提示可重试。
  - 系统目录选择使用 `DocumentSaveOptions.pickerMode=DOWNLOAD`（API 12 手机不支持 FOLDER 选目录模式），取得持久授权目录并以本地路径做写探针/重名校验；目录 URI 持久化到设置，覆盖安装/强杀重启后仍有效。
  - 重名自动追加 ` (1)` 等后缀，已验证同名音频生成 `(1).m4a` 不覆盖旧文件；手动“导出 / 另存为”用系统保存面板，重名由系统确认；完成后“打开”进入原生播放（3:33 正常播放）、“分享”系统面板显示 25.14 MB、“另存为”保存到 Download 根目录成功。
  - 下载卡片明确写“删除记录（保留文件）”：删除任务记录不删沙盒文件或已导出的副本。
- **设置页整合（用户最新要求，模拟器验证通过）**：
  - 删除侧边抽屉“网盘 / BT”独立入口，网盘/BT 全部移入设置页；首页/任务页“去登录”跳设置。
  - 设置页保留完整账号与登录区并过滤 UC/迅雷；网盘分区历史筛选不再显示 UC/迅雷/Telegram；上游 Go 10 Provider 编译注册不变。
  - 参照原版 Android 设置，百度/夸克/123 提供“网页登录 / 手动粘贴凭证”及对应帮助（BDUSS/STOKEN、drive-pc Cookie、authorToken），PikPak 保留应用内网页授权并显示“网页登录”按钮；模拟器实测弹窗文案与取消正常。
  - 覆盖安装后 123/百度/夸克账号仍显示“已保存登录信息（待联网校验）”，未被卸载/清空/退出；UC/迅雷卡片已隐藏。
- **全局下载限速与界面清理（模拟器验证通过）**：
  - 设置页顶部新增“下载限速”（不限速 / 256 KB/s / 512 KB/s / 1 / 2 / 5 / 10 / 20 MB/s），`settings.json` 持久化 `speedLimitKB`，强杀重启后保留；界面说明视频、网盘、磁力与种子任务统一使用该限速，新开始的任务生效。
  - 视频 Python 路径新增 `set_speed_limit`：通过 yt-dlp `ratelimit` 注入、禁用 `_is_direct` 直通并把并发连接压到 1；关闭限速时恢复用户连接数偏好。设置变更同时调用 `PanService.saveSettings` 把 `speedLimitKB` 写入 Go 设置对象（`pan-engine/settings.json` 回读受应用沙箱权限限制，未直接验证该字段）。
  - 正式 HAP 实测：在设置页选择 256 KB/s 后下载 B 站 66 kbps 音频（1,756,819 bytes），从开始下载到完成 7.72 s（约 234 KB/s 有效吞吐，符合 256 KB/s 上限）；重启后 256 KB/s 设置保留。
  - 网盘服务不再显示“Go 引擎 / 启用网盘 / 就绪版本”卡片和按钮，应用冷启动自动拉起服务（`pan-native.log` 由 1346→1519 bytes 更新）；设置页仍显示 123/百度/夸克已保存账号并保留“刷新账号”“重新登录”“退出”，刷新后账号列表仍在且无 UC/迅雷入口；用户可见文案中的 Go/引擎/内核字样已改为“解析服务/网盘服务/内置 BT 解析组件”。
  - 自动导出提示与任务卡片将导出 URI 解码为可读相对路径（如 `Download/com.videodl.app/【沉浸式开箱】华为nova_也阔了_？ (2).m4a`），`exportPath` 仍保存完整 URI；新增同名导出 `(2).m4a` 实测不覆盖旧文件。

## 当前产物与测试
- 最新 HAP：`entry/build/default/outputs/default/entry-default-unsigned.hap`（63,482,904 bytes），已覆盖安装至 `127.0.0.1:5555` 并验证；PY_REV 见 `entry/src/main/ets/generated/PythonRev.ets`。
- 自动测试：`tools/test_bridge.py` 21 checks；`tools/test_speed_limit.py` 通过（限速注入/直通禁用/连接恢复/全局同步）；`tools/test_link_extract.py` 20 cases（含真实 B站分享文本/纯 URL/中文标点/Unicode 空白/多链接/重复/长查询）；`tools/test_store.mjs` 54 assertions；`tools/test_asset_key.mjs` 33 assertions；Go `TestNativeEventPipe` 8 tests PASS；`tools/check_parity.py` 91 rows/6 groups 通过；`tools/build_quiet.sh` 通过。

## 仍未完成/阻塞（需用户或外部条件）
1. 真机专项回归（锁屏/进程回收后台、网络切换、功耗、通知可视化）；维护者已确认本次真机测试与模拟器一致，逐项证据待补。
2. 百度/夸克/123 真实账号刷新、扫码复验、提取码、目录浏览、真实网盘下载与重启恢复：已有账号可显示，但缺少用户指定的合法测试链接/需要用户参与扫码；本轮未做云端写操作。
3. PikPak 真实授权（需代理与用户登录）、Mega 公开链接回归（本轮无新测试链接；上一轮模拟器通过）；UC/迅雷按用户要求暂缓，不测试。
4. 原版未移植高级能力（完整转码/剪辑、视频嗅探、字幕全面支持等）不在本轮范围。

## R2/8 增量（上游同步、兼容层、能力与真实契约）
- 上游同步：新增 `tools/upstream.py status`（只读 `git ls-remote` 最新 main + 分类/dry-run，网络失败明确 NOT up to date）；`sync` 默认 dry-run 解析最新，正式写入必须显式 `--commit SHA`；统一保护未提交/暂存/删除/重命名/未跟踪/类型冲突，无关修改不阻塞；事务备份实际修改路径、失败回滚并校验，恢复失败不吞异常，支持中断事务识别；dry-run 与正式同步共用 Python 3.12 语法/依赖/路径/补丁/本地修改预检；Gradle 依赖一致性覆盖 yt-dlp、yt-dlp-ejs、requests、segno、mutagen。`tools/test_upstream.py` 26 项通过。
- 兼容层：`python/bridge.py` 保留业务调用白名单；
`tools/host_compat.py` 静态扫描 Python AST 与 Go 命令/协议，生成 `entry/src/main/ets/generated/Capabilities.ets` 与 `docs/API_INVENTORY.md`；`services/Capabilities.ets` 提供五维能力、Provider 开放策略（Telegram/UC/迅雷暂缓、未知默认不开放）与轻量设置描述；`services/PanService.ets` 接入 Provider 策略与旧引擎 `setSpeedBudget` 降级；`services/TaskCompat.ets` 在服务边界统一 Python/Go 任务状态、进度、错误与媒体格式；`DownloadStore.ets` 增加 schemaVersion=2 幂等迁移并保留未知较新版本/损坏数据。`tools/test_contracts.py` 8 项、`tools/test_compat.mjs` 89 assertions、`tools/test_store.mjs` 54 assertions、`tools/test_bridge.py` 通过。
- GitHub Actions：新增 `.github/workflows/upstream-check.yml`（每日 + workflow_dispatch，contents: read，无密钥、无构建，只读静态分类并写 Job Summary）。
- 设备：本轮尚未执行 HAP/模拟器/真机烟测（以最终验证记录为准）。

## R3/8 增量（R2 兼容层/能力清单/数据模型正式接入业务服务与现有 UI）
- 新增 `services/RuntimeCompat.ets`：集中完成 Python 原始返回值/事件、Go 命令回复/异步事件、视频解析与格式、下载任务状态、网盘文件、Provider/账户、错误信息、媒体处理结果到稳定内部模型的转换；处理缺失可选字段、未知新增字段、null/空值、未知枚举、历史别名（如 `canceled`→`cancelled`）、旧协议、错误字段类型、迟到事件与单引擎初始化失败；不兼容关键字段返回明确错误。`PythonBridge`、`PanBridge`、`DownloadService`、`PanService`、`TaskCompat`、`VideoFormatPolicy`、`Capabilities` 与 `Index.ets` 仅做接线与展示，不新增无调用空壳。
- 能力清单驱动正式 UI：视频格式/清晰度及音频质量选项、下载方式/后处理可用能力、Provider 列表与已有登录方式、暂停/恢复/取消/重试任务能力、普通设置项描述均消费 `Capabilities`/解析结果/任务能力边界；上游动态数据决定可用能力，本平台白名单决定展示（Telegram/UC/迅雷维持禁用，未知 Provider 默认不开放）。
- 自动测试：`tools/test_compat.mjs` 扩展至 151 assertions（含 A–L 场景与旧任务迁移/未知版本/损坏数据隔离）；`test_contracts.py` 8、`test_upstream.py` 26、`test_store.mjs` 54、`test_bridge.py` 21、`host_compat.py --check`、`upstream.py verify`、`check_parity.py` 93 行、`update_progress.py --check` 全通过。
- 构建与模拟器：`tools/build_quiet.sh` 增量构建成功；最终 HAP 67,246,882 bytes，SHA-256 `6bdbd3f3bb3b47d5f568daa3e83b29024c8e61bab7f0af7910eaea75b6f6e1a4`，`upstream.py verify --hap` 通过（zip/HAP `py-288997517540`）。已有 HVD `mt` 启动后覆盖安装 `127.0.0.1:5555`；旧 5 条任务、history.db、settings.json（含 saveDir/限速/字幕/编码等旧值）、downloads 目录及 pan-engine/accounts.dat 均保留；强杀重启后仍保留。正式 UI 实测首页解析 B 站公开视频显示 720P H.264 格式选项，添加下载后显示进度/暂停/取消，取消并删除新增测试记录，回到原 5 条任务；设置页显示原登录账号且无 UC/迅雷/Telegram 入口。Index.ets 由 5,844 行增至 5,910 行；上游业务源码修改 0 行。
- R2 遗留：`.github/workflows/upstream-check.yml` 因 R2 尚未推送而无实际运行记录；本轮 GitHub 网络不可用，无法推送或手动触发。`upstream.py` status/latest/check/verify/sync --dry-run 已按离线/只读路径验证，未更新上游业务版本。
- R4 候选：`python3 tools/r4_plan.py` 从权威功能清单生成 `docs/R4_PLAN.md`（63 项未完成/未完整验证功能，分 6 类）。

## R4/8 第二阶段增量（业务功能集中移植，2026-12-29）
- 代码：`python/bridge.py` 扩展受控白名单与 RPC 顶层调用，接入 `logins_check/login_test/cookies_* /site_cookies_save/bili_favorites/core_info/core_latest/core_reset/app_check/help_json/comments_*/danmaku_prepare` 及后台评论线程与取消状态；新增 `set_proxy` 将代理同步到 Python `Settings.proxy`。`tools/host_compat.py` 同步签名契约并重新生成 `services/Capabilities.ets` 与 `docs/API_INVENTORY.md`（60 个 Python 方法、55 个 Go 方法，`--check` 通过）。上游业务源码修改 0 行。
- 新增 `services/SiteLoginService.ets`（腾讯元宝/Pixiv/抖音登录元数据、域名白名单、Cookie 头合并）与 `services/ContentService.ets`（评论抓取选项/结果文件/进度解析）；`LoginService` 增加通用主题回调；`Index.ets` 接入站点登录/状态/检查/退出、视频卡片评论与弹幕入口、评论抓取进度/取消/导出、历史行内重命名与移动分组、代理设置、内核检查/重置、应用更新检查、帮助/反馈与脱敏日志导出，全部复用现有 Bridge、下载、导出、设置和能力清单。
- 验证：`tools/build_quiet.sh` 成功（未签名 ARM64 HAP 67,476,988 bytes）；`test_contracts.py` 8、`test_bridge.py` 21、`test_compat.mjs` 165 assertions、`test_store.mjs` 54 assertions、`host_compat.py --check`、`upstream.py verify`、`check_parity.py`、`update_progress.py --check` 通过。功能统计：计划内 56.7%，全量 55.4%，完整验证 32.3%（部分实现 41、未实现 21、已实现未测试 1、模拟器验证通过 30）。
- 设备：本轮成功启动现有 HVD `mt`（`127.0.0.1:5555`），未签名 HAP 覆盖安装成功、应用启动正常（`[startup] python_ready_ms≈1700，pan_ready ok=1`），设置页加载并显示原有 123 云盘已保存账号；本轮新增设置卡片随页面构建但未逐项滚动/交互验证。未执行真实站点授权/评论/弹幕/代理/内核更新与全局限速矩阵实测。无项目专用签名材料，仅输出未签名 HAP（不可直接真机安装）；桌面交付目录保留同名 unsigned 包与 SHA256。
- 已知缺口：腾讯元宝/视频号、Pixiv 私密内容、评论/弹幕真实站点与下载未验证；图库批量保存、小说/短剧、评论原生阅读器、历史多选批量、仅 Wi-Fi/流量节省、字号/昵称头像、公告、完整应用内更新与 Telegram 未完成。

## R5/8 增量（服务层深入移植与上游对齐，2026-12-30）
- 复用边界：上游业务源码修改 0 行。`python/bridge.py` 扩展通用参数协议 PARSE_ARGS/DOWNLOAD_ARGS/RESUME_ARGS/RESUME_TOKEN_ARGS/CLIP_* 与 RPC_ARG_SCHEMAS，保留旧调用；新增 resume_token、resume_download、clip_prepare/read/error/close、login_sites、runtime_caps；新增 `tools/python_pack.py` 对上游 `app/site_login.py` 的原样补打包（上游 Gradle include 列表尚未列出该文件，属上游同步风险，已在报告中记录）。
- 服务与模型：`DownloadService` 接入 token→reparse_url→fresh 恢复顺序与 resumeMode；`PanService` 新增任务边界/批量暂停恢复取消/分享明细接口；`ClipService` 提供选流、Base64 分块读取、错误 JSON、关闭与 processRange 契约；`Capabilities`/`SiteLoginService` 接入 runtime_caps/login_sites 运行时发现并保留编译期回退；`RuntimeCompat` 增加字段化任务事件归一化；`AppModels`/`PanModels`/`DownloadTask`/`DownloadStore` 扩展兼容字段。
- 自动测试：`tools/test_bridge.py` 30 checks、`tools/test_compat.mjs` 215 assertions、`tools/test_store.mjs` 54、`tools/test_contracts.py` 8、`tools/test_upstream.py` 26、`tools/host_compat.py --check`、`tools/upstream.py verify`、`tools/check_parity.py`、`tools/update_progress.py --check` 全通过；test_upstream 隔离副本同步/补丁冲突检测保持通过。
- 构建与模拟器：`tools/build_quiet.sh` 成功；最终 HAP `entry/build/default/outputs/default/entry-default-unsigned.hap`（67,584,274 bytes，SHA-256 `7ac624179cf094912019566572e9250f4ab0ad338f75501e3961bf368892a781`），`tools/upstream.py verify --hap` 通过（commit a5bdd54ce747，baseline_files=322，patches=3，zip/HAP `py-53553be63565`）。已有 HVD `mt` 启动，`127.0.0.1:5555` 覆盖安装（`install -r`，未卸载清数据）成功，pid 4650，`tools/smoke_test.sh` 通过；启动日志 `runtime_caps=1 login_sites=14 source=app.site_login`、`python_ready_ms=1503`、`pan_ready ok=1`，设置页实际渲染运行时站点登录卡片（含腾讯元宝/抖音/微博/小红书/Reddit 等），覆盖安装后原 123 云盘已保存账号数据仍在。证据：`.build/logs/smoke_r5.log`、`.build/r5_settings3.json`、`.build/r5_login_cards.png`。
- R5 未完成/边界：真实网络中断续传、Go 网盘真实批量任务、真实站点授权/Cookie 导入、实网评论/弹幕与代理未复验；剪辑 UI 与真实 MediaKit 裁切、短剧/小说独立 UI 按 R5 要求留待 R6；未在真机执行。HVD 启动器因旧离线端口 10100 返回 stale_hdc_target，但 5555 在线可用并完成全部模拟器验证。
