# 原版 Android → HarmonyOS 功能对照表

> **本文件由 `tools/update_progress.py` 根据 `docs/porting_status.json` 自动生成，请勿手工编辑。**
> 状态含义：未实现 / 部分实现 / 已实现未测试 / 模拟器验证通过 / 真机验证通过 / 平台限制 / 外部环境阻塞。
> 实现状态与验证状态分开记账：部分实现即使有局部模拟器验证，仍记为“部分实现”；“已实现未测试”表示代码已完成但缺少端到端证据；“模拟器验证通过”仅代表模拟器，不等同于真机。
> 每个模块对应的原始符号、桥接方法、设置键、Go 方法清单由 `tools/check_parity.py --extract` 提取到 `docs/parity_inventory.json`，请按需读取。
> 真机测试总览：2026-12-29 · 项目维护者实测反馈：本次测试范围内结果与模拟器一致。尚未提供逐项用例、机型及日志，因此逐项真机验证数量仍按已有证据统计。
> 表字段：唯一功能ID | 所属模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖模块 | 实现状态 | 测试证据 | 优先级 | 已知限制。

## 基础运行环境

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PAN-010 | 基础运行环境 | android/app/src/main/java/com/videodl/app/PanEngine.kt | entry/src/main/ets/services/PanBridge.ets；entry/src/main/ets/services/PanService.ets；entry/src/main/cpp/pan_napi.cpp；pan/cmd/pan-engine/native_event_pipe.go | Go；C ABI/NAPI | 模拟器验证通过 | 2026-12-29 通过：libpanbridge+libpanengine 与 CPython 同进程；冷启动自动启动服务、设置页账号/BT 入口整合；Baidu 真实网盘任务完成后端下载与 MD5 校验；运行时速度预算接口已接入但 Python+Go 并发总限速未完成实测 | 高 | Go/Python 双引擎并发完整限速矩阵待补 |
| SYS-003 | 基础运行环境 | android/app/src/main/java/com/videodl/app/AppInit.kt | tools/repack_python_zip.sh；entry/src/main/ets/generated/PythonRev.ets；entry/src/main/ets/pages/Index.ets | Python zip；ArkTS | 模拟器验证通过 | 2026-12-28 模拟器验证通过：首次安装解压至 filesDir/python 并完成 CPython 初始化；强杀重启命中 .rev_py-5a873f056d6e，用户数据保留 | 高 | 后续升级旧资源清理需随版本回归 |

## 视频链接解析

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| UI-001 | 视频链接解析 | android/app/src/main/java/com/videodl/app/HomeUi.kt | entry/src/main/ets/pages/Index.ets:homeContent | ArkUI；PythonBridge | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：基础链接解析；2026-12-28 通过：原始分享文本/纯链接/安全控件粘贴按钮/冷热分享/批量多链接提取与解析一致（离线 20 例通过；批量 2/2 成功） | 高 | 仅基础卡片与抽屉；缺完整 ResultList/MenuItem |
| VID-004 | 视频链接解析 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp | 部分实现 | 历史模拟器冒烟：TED 解析 | 高 | 未逐站核验，站点差异能力未补齐 |
| VID-019 | 视频链接解析 | android/app/src/main/java/com/videodl/app/LoginModel.kt | python/bridge.py；app/site_login.py（仅打包复用，不改源码）；entry/src/main/ets/services/SiteLoginService.ets；entry/src/main/ets/pages/Index.ets | Python pixiv_verify_private | 部分实现 | 2026-12-29 R4 第二阶段：新增站点登录页 ArkWeb（pixiv.net 域名限制）、Cookie 保存/校验/退出及 Pixiv 桥接复用；离线构建/单测通过，未上模拟器；2026-12-30 R5：Pixiv/站点登录元数据改由运行时 app.site_login 提供，模拟器启动确认 14 个站点规格加载；private_pick 透传；真实账号私密解析未复验 | 中 | 未完成实际账号私密内容解析与图库批量保存验证 |
| VID-020 | 视频链接解析 | android/app/src/main/java/com/videodl/app/JsEngine.kt | — | ArkWeb；JavaScript 桥 | 未实现 | 未测试 | 中 | 未实现网页嗅探与 JS 回调替代 |
| VID-027 | 视频链接解析 | android/app/src/main/java/com/videodl/app/SiteLoginActivity.kt | entry/src/main/ets/services/SiteLoginService.ets；entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；腾讯元宝登录 | 部分实现 | 2026-12-29 R4 第二阶段：新增视频卡片元宝登录入口、官方授权 ArkWeb（腾讯域名白名单）、Cookie 保存与登录校验/退出，复用重新解析与统一下载；离线构建/单测通过，未上模拟器 | 中 | [阻塞] 待用户主动完成腾讯元宝授权后验证视频号端到端；待用户在应用内完成腾讯元宝登录并在模拟器验证视频号解析/下载 |

## 视频下载

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DL-001 | 视频下载 | android/app/src/main/java/com/videodl/app/TgUi.kt | — | Go pan-engine；Telegram 驱动 | 未实现 | 用户要求暂缓：保留原版 Telegram 依赖/注册/接口，不开发页面、不调研登录、不测试；不影响本轮验收 | 中 | ⏸️ 主动暂缓（不纳入当前计划进度）。无 Telegram 引擎接入 |
| DL-002 | 视频下载 | android/app/src/main/java/com/videodl/app/TgModel.kt | — | Go pan-engine；Telegram 驱动 | 未实现 | 用户要求暂缓：保留原版 Telegram 依赖/注册/接口，不开发页面、不调研登录、不测试；不影响本轮验收 | 中 | ⏸️ 主动暂缓（不纳入当前计划进度）。无列表/选择/下载 UI |
| VID-001 | 视频下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp；NAPI | 模拟器验证通过 | 2026-12-28 通过：契约 18 项；限速本地 HTTP mp4 前台下载/暂停/继续/取消/重试正常；两轮 Home 后后台下载≥60s 文件增长并完成（真机锁屏待验） | 高 | 单活动 Python worker；解析可与下载并发；Go/系统下载器未接入 |
| VID-002 | 视频下载 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp；AVMuxer | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站下载并播放 | 高 | 登录态高清晰度未全验证 |
| VID-003 | 视频下载 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python collection* | 部分实现 | 历史模拟器冒烟：部分合集/分P | 高 | 登录后翻页与完整列表未验证 |
| VID-005 | 视频下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；yt-dlp | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：TED 字幕 | 中 | 仅验证 TED；其他站点字幕策略未全接 |
| VID-007 | 视频下载 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage；services/VideoFormatPolicy.ets | Python；yt-dlp；原版桥接 choice | 部分实现 | 2026-12-29 通过：设置持久化；B站真实解析后结果卡展示 1080P/720P/480P/360P 与三档仅音频，手动切换及默认选档一致；720P 实际产物 1280×720；编码偏好设置项保留；2026-12-29 R3：格式/清晰度选项统一经 RuntimeCompat→VideoFormatPolicy 映射展示，正式 UI 实测解析 B 站视频并显示“720P 准高清 · H.264 · 940 kbps · 23.9 MB” | 高 | 不移植 FFmpeg 转码后处理；各站点编码偏好行为未逐项验证 |
| VID-009 | 视频下载 | 仅音频 | entry/src/main/ets/pages/Index.ets:settingsPage；services/VideoFormatPolicy.ets | Python；yt-dlp 原版音频格式 | 模拟器验证通过 | 2026-12-29 通过：仅音频默认开启并持久化；真实 B站 196/129/66 kbps 三档可选；196 kbps 与 66 kbps 实际下载导出完成，MP4 atom 校验仅 soun/mp4a 音轨、无视频轨；选档失败不回退下载完整视频 | 高 | 仅音频流复用原版；已接入进程内 FFmpeg 提取 M4A/MP3/FLAC |
| VID-010 | 视频下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；yt-dlp | 部分实现 | 历史模拟器冒烟：TED 字幕通过 | 高 | B站及其他站点字幕未逐项验证 |
| VID-013 | 视频下载 | android/app/src/main/java/com/videodl/app/HistoryModel.kt | — | Python collection_more | 未实现 | 未测试 | 中 | 仅单层合集入口 |
| VID-014 | 视频下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | — | Python；yt-dlp | 未实现 | 未测试 | 中 | 无直播检测/录制流程 |
| VID-015 | 视频下载 | android/app/src/main/java/com/videodl/app/DanmakuGl.kt | python/bridge.py；entry/src/main/ets/services/ContentService.ets；entry/src/main/ets/pages/Index.ets | Python danmaku_prepare；OpenGL | 部分实现 | 2026-12-29 R4 第二阶段：桥接 danmaku_prepare 已接入，视频卡片可保存弹幕 XML；渲染/烧录按要求留 R5；离线构建/单测通过，未上模拟器 | 低 | 仅弹幕数据保存，无渲染与逐站点实网验证 |
| VID-018 | 视频下载 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | python/bridge.py；entry/src/main/ets/services/PythonBridge.ets | Python parse | 部分实现 | 未测试；2026-12-30 R5：parse/download/resume 的 playlet/private_pick 由固定空值改为可选参数透传，支持 probe/private_pick 参数校验并兼容旧调用；test_bridge 30 checks 通过；短剧/小说独立 UI 未开发 | 低 | 无 playlet/private_pick 用户界面；仅参数与桥接层透传，未实网验证 |
| VID-024 | 视频下载 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python collection_more | 部分实现 | 历史未验证登录后翻页 | 低 | 有加载逻辑但未回归 |
| VID-026 | 视频下载 | app/core/links.py | python/bridge.py | Python；yt-dlp；原版 bridge | 模拟器验证通过 | 2026-12-29 正式 HAP 模拟器验证：公开抖音分享链接解析→下载→1080×1920 / 60 fps / 10.05 s / 18.6 MB，FFmpeg 完整解码通过 | 高 | 仅验证公开单视频链接；登录、合集/短剧分集与复杂分享文本待补 |

## 网盘下载

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PAN-001 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/baidu | Go pan-engine；百度驱动 | 模拟器验证通过 | 2026-12-29 通过：账号登录与覆盖安装保留；公开分享目录解析→选 666.zip→下载完成→应用 MD5 完整性校验通过（150 B，MD5 6aba7b710fb46b051a28fb8627361155，host 校验一致）；Go 引擎注册/目录/批量入口保持 | 高 | 本次验证为已登录账号下载；扫码/验证码等路径未在本轮重测 |
| PAN-002 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/quark | Go pan-engine；夸克驱动 | 部分实现 | 2026-12-28 更新：原版扫码登录入口接通；统一文件浏览、提取码、多选与批量任务入口复用；修复一次性票据被并发轮询误判失效及主线程冻结导致的刷新慢；真实账号登录/下载待用户复验 | 高 | 依赖真实授权账号与网络 |
| PAN-003 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/pan123 | Go pan-engine | 部分实现 | 2026-12-29：真实账号登录并覆盖安装保留；公开分享解析与目录列表通过（559.7 MB）；下载被 123 侧配额拦截：自用下载流量不足 5113（分享者与账号流量耗尽），外部阻塞，未取得实际文件 | 中 | [阻塞] 123 云盘自用下载流量不足（错误码 5113）；解析与目录列表已验证，实际下载待配额恢复后复验；等待 123 账号有可用下载流量后复验；分享过期/提取码/新域名链接兼容性样本失败 |
| PAN-004 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/uc | Go pan-engine | 部分实现 | 2026-12-28 晚：按用户要求暂缓，移除鸿蒙侧 UC 登录入口、账号卡片、首页识别与网页回调；原版 Go Provider 保留编译注册不改；待用户后续要求再恢复与验证 | 中 | ⏸️ 主动暂缓（不纳入当前计划进度）。用户要求暂缓 |
| PAN-005 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/xunlei | Go pan-engine；迅雷驱动 | 部分实现 | 2026-12-28 晚：按用户要求暂缓，移除鸿蒙侧迅雷登录入口、账号卡片、首页识别与隐藏 ArkWeb；原版 Go Provider 保留编译注册不改；待用户后续要求再恢复与验证 | 中 | ⏸️ 主动暂缓（不纳入当前计划进度）。用户要求暂缓 |
| PAN-006 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/mega | Go pan-engine | 模拟器验证通过 | 2026-12-28 正式 HAP 模拟器验证通过：首页识别真实 Mega→正式网盘页真实列表→UI 加入任务→实时进度→暂停/恢复/取消清理→完成 Mega MAC 校验→后台 5s 完成→重启任务同步→打开/导出 | 中 | 仅公开分享；真机/大文件弱网待验 |
| PAN-007 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/pikpak | Go pan-engine；PikPak 驱动 | 部分实现 | 2026-12-28 更新：原版 startQR/pollQR 入口与 ArkWeb 授权链接（link/link2）打开已接；修复打开授权浮层清掉二维码 id 导致轮询失效；模拟器点击登录 UI 保持响应并成功打开 mypikpak.com 授权页，关闭后正常回到账号页；真实授权与下载待用户验证 | 中 | [阻塞] 依赖代理与真实授权账号；授权入口已接，真实下载待在用户环境验收；依赖代理与真实授权账号 |
| PAN-009 | 网盘下载 | android/app/src/main/java/com/videodl/app/PanTransfers.kt | entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets | Go pan-engine | 部分实现 | 2026-12-28 更新：目录列表/多级展开折叠/返回上级/单选多选全选/批量加入任务/统一任务页进度/暂停恢复取消/重启后展示均已接入；BT 磁力与本地 .torrent 真实传输/校验/5 分钟后台已验证；其余网盘真实账号下载待用户验证 | 高 | 依赖真实授权账号 |

## BT / 磁力

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DL-003 | BT / 磁力 | android/app/src/main/java/com/videodl/app/TorrentImport.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/PanService.ets；pan/cmd/pan-engine/ohos_export.go | Go pan-engine；torrent 驱动 | 模拟器验证通过 | 2026-12-28 正式 HAP 模拟器验证：系统文件选择器选择本地 sintel.torrent（webtorrent.io 公开授权）→应用沙箱导入路径→原版 Go 引擎解析列出 11 文件/123.3 MB→勾选 poster.jpg 下载完成并显示“完整性校验通过：BT 分块哈希”→打开/分享/导出入口可用；BT 真实传输、暂停恢复取消、后台及重启恢复另经磁力链路验证通过 | 低 | 模拟器核心流程已验证；真机、异常与边界场景待验收 |
| DL-004 | BT / 磁力 | android/app/src/main/java/com/videodl/app/PanUi.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/PanService.ets；pan/cmd/pan-engine/ohos_export.go | Go pan-engine；torrent 驱动 | 模拟器验证通过 | 2026-12-28 正式 HAP 模拟器验证：真实 Sintel 磁力元数据→11 文件列表/大小→单选/全选→加入统一任务→真实数据传输（~12 MB/s）→完成并“BT 分块哈希”校验通过→暂停/继续/取消清理；另以 256 KB/s 限速任务 Home 退后台持续 5 分钟，1.8→78.2 MB（约 213 KB/s、22 连接），随后取消并清理 | 低 | 模拟器核心流程已验证；真机、异常与边界场景待验收 |
| PAN-012 | BT / 磁力 | android/app/src/main/java/com/videodl/app/TorrentImport.kt | pan/cmd/pan-engine/ohos_export.go；entry/src/main/ets/pages/Index.ets | Go pan-engine | 模拟器验证通过 | 2026-12-29 通过：网盘/BT 磁力/种子入口统一迁入设置页，删除侧边抽屉网盘分区入口；首页磁力识别与加入任务保留，设置页显示磁力/种子入口与“内置 BT 解析组件”说明，服务自动启动，不再显示 Go/引擎/启用按钮；此前真实 Sintel 磁力/本地 .torrent 传输、校验、暂停恢复取消与后台/重启验证通过；迅雷入口隐藏 | 中 | 迅雷按用户要求暂缓；BT/磁力本轮未重复长时间大文件下载，Go 限速同步未做真实 BT 限速回归 |

## 账号与登录

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PAN-008 | 账号与登录 | android/app/src/main/java/com/videodl/app/PanUi.kt | entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets；services/LoginService.ets | Go pan-engine | 部分实现 | 2026-12-29 通过：网盘/BT 账号区迁入设置页，显示百度/夸克/123/Mega/PikPak 状态并隐藏 UC/迅雷；覆盖安装后 123/百度/夸克仍为“已保存登录信息（待联网校验）”；startQR/pollQR 按会话 generation 防旧结果覆盖；百度“网页登录 / 手动粘贴凭证”弹窗实测正常；PikPak 网页登录按钮与说明显示；2026-12-29 R3：Provider 列表/名称/登录方式由五维能力清单驱动渲染，设置页实测仅显示允许的 123/百度/夸克/Mega/PikPak，已保存账号保留，UC/迅雷/Telegram 不出现 | 高 | 真实账号重新扫码/刷新/失效/退出及真实网盘下载仍需用户与合法测试链接，本轮未做 |
| PAN-011 | 账号与登录 | android/app/src/main/java/com/videodl/app/UcLoginActivity.kt | entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets | ArkWeb；手动网页凭证 | 部分实现 | 2026-12-29 通过：网盘账号与登录迁入设置页；百度/夸克/123 提供“网页登录 / 手动粘贴凭证”及原库对应帮助，模拟器实测百度弹窗；PikPak 保留应用内网页授权入口；UC/迅雷网页登录入口继续暂缓并隐藏；B 站扫码轮询改为后台 RPC，正式 HAP 点击生成二维码时上游返回网络重试错误，界面保持响应、无冻结/崩溃 | 中 | PikPak 真实授权依赖代理与用户；网页凭证真实提交/刷新与下载需用户授权环境复验；真实 B 站扫码需用户参与；UC/迅雷暂缓 |
| SYS-013 | 账号与登录 | android/app/src/main/java/com/videodl/app/SecureStore.kt | entry/src/main/ets/services/AssetKeyPolicy.ets；services/PanService.ets | Harmony AssetStore | 部分实现 | 2026-12-29 通过：Go 引擎主密钥使用 AssetStore，`tools/test_asset_key.mjs` 33 条自动断言覆盖已有账号时密钥读取失败/暂时不可访问/密钥缺失/格式异常、旧 account.key 迁移与失败回退、并发冲突、首次安装；覆盖安装后已有账号保持可读且不生成覆盖 | 高 | Python 站点 Cookie 仍由原版运行目录保存；真实用户数据未做破坏性故障注入 |
| UI-016 | 账号与登录 | android/app/src/main/java/com/videodl/app/QrUi.kt | — | Camera Kit | 未实现 | 未测试 | 低 | 扫码登录替代流程待做 |
| VID-021 | 账号与登录 | android/app/src/main/java/com/videodl/app/SiteLoginActivity.kt | python/bridge.py；tools/python_pack.py；entry/src/main/ets/services/SiteLoginService.ets；entry/src/main/ets/services/Capabilities.ets；entry/src/main/ets/services/PythonBridge.ets；entry/src/main/ets/pages/Index.ets | Python login*/cookies* | 部分实现 | 2026-12-29 R4 第二阶段：通用站点登录：腾讯元宝/Pixiv/抖音入口、登录态读取、有效性检查、重新授权与退出；Cookie 仅沙箱保存；离线构建/单测通过，未上模拟器；2026-12-30 R5：新增 runtime_caps/login_sites 运行时发现，SiteLoginService 动态应用 app.site_login 元数据并保留编译期回退；python_pack 补打上游 app/site_login.py；模拟器启动日志 runtime_caps=1 login_sites=14 source=app.site_login，设置页实际显示动态站点卡片；原 123 云盘账号数据覆盖安装保留 | 高 | 未做 Cookie 导入导出界面与真实站点授权/解析；模拟器仅验证元数据加载与展示 |
| VID-023 | 账号与登录 | android/app/src/main/java/com/videodl/app/BiliLoginActivity.kt | entry/src/main/ets/pages/Index.ets | Python qr_start/qr_poll/bili_status | 部分实现 | 历史模拟器冒烟：部分流程 | 高 | 完整扫码、过期刷新与持久化待验证 |

## 下载任务管理

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-002 | 下载任务管理 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/stores/DownloadStore.ets；entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 2026-12-28 通过：旧任务迁移、暂停/中断重启保留、强杀可重试续传；超过100条仅淘汰可清理终态，活跃/暂停/排队/待恢复不删（54 assertions 通过） | 中 | 上限100条终态；跨进程续传依赖重新解析原链接 |
| SYS-004 | 下载任务管理 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/models/DownloadTask.ets；entry/src/main/ets/stores/DownloadStore.ets；entry/src/main/ets/services/DownloadService.ets；entry/src/main/ets/services/RuntimeCompat.ets；entry/src/main/ets/services/PythonBridge.ets；entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets | ArkTS；Python；Go；Background Tasks Kit | 部分实现 | 2026-12-28 通过：统一模型/store 驱动排队/解析/下载/暂停/取消/重试；DownloadService 接管队列/事件/后台任务/通知；2026-12-29 R3：RuntimeCompat 在 PythonBridge/PanBridge/DownloadService/PanService 边界实际接入解析/事件/任务/文件/账户/错误/媒体结果转换，兼容缺失字段、未知字段、null/未知枚举/历史别名与迟到事件；不兼容协议显式报错；终态不被迟到进度覆盖；2026-12-30 R5：新增 TaskBoundary Python/Go 路由与 RuntimeCompat 字段化任务事件（排队/开始/进度/暂停/完成/失败/取消/迟到事件保护）；DownloadStore 任务增加 resumeMode/resumeToken/reparseUrl 并兼容旧任务；test_compat 215 assertions、test_store 54 通过；模拟器启动/安装验证通过，未实网长任务复验；2026-12-30 R5.1：新增 ResumePolicy 纯策略与 DownloadService 单点调度，下载事件携带真实 resumeMode/reselect 并经 RuntimeCompat 透传，服务级测试 37 assertions 覆盖重复派发/回退/迟到事件 | 高 | 仅 Python 下载器接入；Go/系统下载器未接入；UI 仍保留状态镜像 |
| SYS-005 | 下载任务管理 | android/app/src/main/python/bridge_resume.py | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python resume；NAPI | 模拟器验证通过 | 2026-12-28 模拟器测试通过：下载中暂停→继续按已完成字节续传；强杀重启后暂停任务继续并从 12.1MB 续传完成；取消→重试从临时文件续传完成；2026-12-30 R5：python/bridge resume_token 通用化（video_resume_token/choice 透传），DownloadService 恢复顺序 token→reparse_url→fresh，区分 fresh/resuming/resumed/reparse 并保留手动选择；test_bridge 30 checks 通过；模拟器覆盖安装启动正常，未重跑真实中断续传传输；2026-12-30 R5.1：恢复仅由 ResumePolicy 单一决策，每次尝试最多启动一次（busy 重排队不前移、rejected 按 token→restart→fail 单步推进），记录真实续传证据 new_directory/resumed_bytes/resumed_existing/redownloaded/unknown，reselect 静默换档阻断；test_bridge 43、test_resume_policy 37、test_resume_service 37、test_compat 215、test_store 54 assertions 全通过（主机/契约层，未重跑实网中断传输） | 高 | 单 worker；本机无在线模拟器/真机，仅完成主机契约与服务层断言；真实 Range/断网/过期/后端拒绝及后台续跑未复验 |
| SYS-006 | 下载任务管理 | android/app/src/main/java/com/videodl/app/NetGuard.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/DownloadService.ets；entry/src/main/ets/services/NetworkPolicy.ets；python/bridge.py | Python；Network Kit | 部分实现 | 2026-12-28 模拟器验证：失败/取消/中断后手动重试可重新解析并复用临时文件；2026-12-30 R6 接入仅 Wi-Fi 阻断、网盘批量任务暂停、恢复后自动 pump（离线单测+ArkTS 构建通过，未做模拟器/真机网络切换） | 高 | 仅 Wi-Fi 模式下新下载阻断与网盘批量任务暂停/恢复已接入（进行中的 Python 下载不会被策略中断自动暂停）；未配置仅 Wi-Fi 时的断网自动暂停、链接过期自动换源、自动重试策略未实现 |
| UI-003 | 下载任务管理 | android/app/src/main/java/com/videodl/app/TasksUi.kt | entry/src/main/ets/pages/Index.ets:tasksPage | ArkUI；tasks.json | 部分实现 | 2026-12-28 通过：活动任务进度/暂停/取消，排队取消，暂停继续，失败/取消/中断重试，删除与清空；完成态打开/分享面板/导出/全部暂停继续均模拟器验证通过；2026-12-29 R3：任务操作能力由清单驱动，暂停/恢复/取消/重试入口按可用能力显示；正式 UI 实测解析→下载→取消→删除记录（保留文件）及重启后旧任务保留 | 高 | 缺重命名/移动/批量操作/完整任务操作菜单 |
| VID-011 | 下载任务管理 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；任务队列 | 部分实现 | 2026-12-28 通过：多链接批量解析 2/2、合集多选批量入队、下载中解析新链接入队、队列串行且跨重启保留 | 高 | 未实现原版批量勾选与真正并行；Go/系统下载器未接入 |

## 后台下载与恢复

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-007 | 后台下载与恢复 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/services/DownloadService.ets；entry/src/main/module.json5 | Background Tasks Kit；Notification Kit | 模拟器验证通过 | 2026-12-28 通过：Python 路径 Home 后后台连续下载≥60s 字节 23.4→93.4MB、32.6→92.3MB；Go BT 路径 256 KB/s 限速 Sintel.mp4 后台持续 5 分钟 1.8→78.2MB、213.5 KB/s、22 连接，任务页保持 DATA_TRANSFER 连续任务；锁屏/真机待验收 | 高 | 锁屏/进程回收/真机未验收；依赖后台任务与通知授权 |
| SYS-008 | 后台下载与恢复 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/services/DownloadService.ets | Notification Kit | 模拟器验证通过 | 2026-12-28 通过：首次通知授权弹窗；进度通知（18.1MB/140MB）与完成通知实测；完成后传输通知释放 | 中 | 仅基础进度/完成文本通知 |
| SYS-009 | 后台下载与恢复 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/stores/DownloadStore.ets | 后台任务；持久化 | 部分实现 | ；2026-12-30 R5.1 已通过服务层/存储层测试 | 高 | 被杀瞬间下载停止；进程回收自动续跑/锁屏后台续跑待真机验证 |

## 文件管理与导出

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-001 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/Storage.kt | entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：设置与历史读写 | 高 | 文本 JSON；缺迁移与损坏恢复 |
| SYS-010 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage；services/ExportService.ets；services/PanExportService.ets | DocumentViewPicker；Core File Kit；fileShare | 模拟器验证通过 | 2026-12-29 通过：真实系统目录选择（DOWNLOAD 模式）、本地路径探针、授权持久化与重启恢复；新完成任务自动异步导出至所选目录；Python/Go 共用 ExportService；重名追加 `(1)` 不覆盖；导出失败保留沙盒原文件可重试；手动另存为/打开/分享在正式 HAP 实测通过；exportPath 记录实际 URI | 中 | 空间不足/目录中途被撤销仅做错误提示路径，未逐项注入故障；系统手动另存为重名确认由 DocumentSavePicker 负责 |
| SYS-011 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/Cloud.kt | entry/src/main/ets/pages/Index.ets；services/DownloadService.ets | Core File Kit；Share Kit | 模拟器验证通过 | 历史通过：导出；2026-12-28 通过：导出 big.mp4 至 Download（已导出：big.mp4）；系统分享面板打开验证；已完成文件打开 | 高 | 仅单文件导出；分享面板已打开但未实际发送 |
| SYS-012 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/MainActivity.kt | entry/src/main/ets/entryability/EntryAbility.ets | Want；UIAbility | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：文本链接分享 | 中 | 仅文本；无多文件/流式分享 |
| SYS-018 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/Cloud.kt | — | Python；Google OAuth | 未实现 | 未测试 | 低 | 无云盘队列/登录；不改变本地下载路线 |
| UI-004 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/HistoryUi.kt | entry/src/main/ets/pages/Index.ets:historyPage | Python history*/parse* | 部分实现 | 历史模拟器冒烟：列表/搜索/删除 | 中 | 缺分组重命名移动、多选批量、SectionDialog |
| UI-005 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/HistoryUi.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python history*/parse* | 部分实现 | 2026-12-29 R4 第二阶段：历史解析/下载记录新增行内重命名与移动到分组/移出分组，复用现有分组与搜索；离线构建/单测通过，未上模拟器 | 中 | 历史批量多选操作未完成，未做模拟器验证 |
| VID-006 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets | Python；Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：封面保存 | 中 | 需显式操作；设置开关未全接 |
| VID-012 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/PyBridge.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python bili_favorites | 部分实现 | 2026-12-29 R4 第二阶段：设置页可调用 bili_favorites 并把返回的收藏夹/合集/稍后再看打开到统一合集列表；离线构建/单测通过，未上模拟器 | 中 | 未做收藏/取消收藏及实网账号验证 |
| VID-017 | 文件管理与导出 | android/app/src/main/java/com/videodl/app/GalleryUi.kt | entry/src/main/ets/services/RuntimeCompat.ets；entry/src/main/ets/services/DownloadService.ets；entry/src/main/ets/pages/Index.ets | Python gallery_name | 部分实现 | 2026-12-30 R6：RuntimeCompat.normalizeGallery/parse 保留 vd_gallery、任务保存 pick、详情页图集预览/选择/全选与下载参数透传；20 条离线断言与 R6 服务 43 条断言通过、ArkTS 构建通过；未做真实站点图集下载模拟器/真机验证 | 低 | 图集预览与选图已接入，无独立图库页面/保存管理；未实网验证 |

## FFmpeg 与媒体处理

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MED-001 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/Muxer.kt | entry/src/main/cpp/remux_napi.cpp；entry/src/main/ets/pages/Index.ets | AVMuxer；NAPI；C++ | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站合流播放 | 高 | 仅已验证常见 H.264/AAC 路径 |
| MED-002 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/MediaCaps.kt | entry/src/main/cpp/remux_napi.cpp | AVDemuxer；NAPI | 已实现未测试 | 本轮未复测 | 高 | 多编码/损坏文件覆盖不足 |
| MED-003 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/Muxer.kt | entry/src/main/cpp/remux_napi.cpp | AVMuxer；FFmpeg | 部分实现 | 未系统测试 | 中 | 大文件、中断释放、异常输入未验收 |
| MED-004 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/Clip.kt | entry/src/main/ets/services/MediaService.ets；entry/src/main/cpp/ffmpegwrap_napi.cpp | FFmpeg；NAPI；文件系统 | 模拟器验证通过 | 2026-12-29 通过：进程内 FFmpeg 7.1.1 提取 M4A（AAC copy）与 MP3（libmp3lame）；正式 HAP 真实任务 source.mp4→M4A 96,951 B（已提取音频，播放通过）、MP3 146,137 B（已转换音频），host FFmpeg 解码校验通过；FLAC 提取在设备自测通过 | 高 | 不依赖外部可执行文件；非 AAC 的 M4A 明确提示并保留原文件 |
| MED-005 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/ClipUi.kt | python/bridge.py；entry/src/main/ets/services/ClipService.ets；entry/src/main/ets/services/PythonBridge.ets | FFmpeg；Media Kit | 部分实现 | 未测试；2026-12-30 R5：新增 bridge clip_prepare/clip_read(Base64 分块上限 2MiB)/clip_error/clip_close 与 ClipService，支持选择流、读取错误 JSON 与整段回退、processRange 契约；test_bridge 30、test_compat 215 通过；剪辑 UI 与真实 MediaKit 裁切未接入（按 R5 要求留待 R6） | 中 | 无剪辑 UI 与真实裁切；仅桥接/服务契约与区间处理入口，未上真机实网验证 |
| MED-006 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/GifMaker.kt | — | FFmpeg | 未实现 | 未测试 | 低 | 无 GIF 面板与编码 |
| MED-007 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/DanmakuBurner.kt | — | FFmpeg | 未实现 | 未测试 | 低 | 无字幕/弹幕烧录 |
| MED-008 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/Ffmpeg.kt | entry/src/main/ets/services/MediaService.ets；entry/src/main/cpp/ffmpegwrap_napi.cpp | FFmpeg；NAPI；文件系统 | 部分实现 | 2026-12-29：进程内 FFmpeg 封装层支持 MP4/MKV/MOV/MP3/ADTS/FLAC/OGG/Opus/WAV/MPEGTS stream copy 与音频封装；未提供通用视频转码/剪辑 UI | 中 | 视频保持 stream copy，不默认重编码 |
| MED-009 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/DolbyVision.kt | — | Media Kit | 未实现 | 未测试 | 低 | showHdr 仅传参，无 HDR 后处理 |
| MED-010 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/DanmakuGl.kt | — | OpenGL；ArkUI | 未实现 | 未测试 | 低 | 无弹幕渲染器 |
| MED-011 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/AvatarEditor.kt | — | Image Kit | 未实现 | 未测试 | 低 | 无裁剪/缩放界面 |
| MED-012 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/services/MediaService.ets；entry/src/main/ets/services/DownloadService.ets | 文件系统；任务模型 | 部分实现 | 2026-12-29：媒体输出写 .part 后原子改名，失败保留源文件；设备自测覆盖取消清理；正式 HAP 处理任务取消路径代码已接入，未完成独立 UI 取消/失败清理验收 | 中 | 取消/失败清理已接入，系统化异常覆盖仍待补 |
| MED-013 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/pages/Index.ets | AVMuxer；Python | 模拟器验证通过 | 2026-12-29：DownloadService 接入 MediaService（FFmpeg NAPI）；真实 HAP 完成 B站 1080P 合流、抖音下载、M4A/MP3 音频提取；合流后播放与系统导出、音频提取播放通过；进度/取消/重试/终态清理接入原 TaskStore 模型 | 高 | 剪辑/GIF/字幕压制/通用转码未接 |
| VID-022 | FFmpeg 与媒体处理 | android/app/src/main/java/com/videodl/app/VideoCardUi.kt | entry/src/main/ets/pages/Index.ets | ArkUI Video | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：合流后播放 | 中 | 仅本地/已导出文件播放 |

## 设置与个性化

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-014 | 设置与个性化 | android/app/src/main/java/com/videodl/app/NetGuard.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/PythonBridge.ets；python/bridge.py | Python；Network Kit | 部分实现 | 2026-12-29 R4 第二阶段：新增代理设置界面与持久化；set_proxy 注入 Python Settings.proxy 并同步 Go 网盘引擎设置；离线构建/单测通过，未上模拟器 | 中 | 未进行真实代理链路验证与仅对部分引擎生效说明 |
| SYS-015 | 设置与个性化 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/services/NetworkPolicy.ets；entry/src/main/ets/services/DownloadService.ets；entry/src/main/ets/pages/Index.ets | Network Kit | 部分实现 | 2026-12-30 R6：NetworkPolicy/currentNetworkSnapshot、仅 Wi-Fi 下载（阻断蜂窝/未知网络并提示）、省流量模式（仅 Wi-Fi 下允许视频与图集）、设置持久化、服务阻断/恢复 pump；20 条离线断言通过、ArkTS 构建通过；未做真实网络切换模拟器/真机验证，无电池优化提示 | 低 | 仅 Wi-Fi 与省流量设置/调度已实现；未实现电池优化提示与系统省电策略适配；未做真实计费网络验证 |
| SYS-016 | 设置与个性化 | android/app/src/main/java/com/videodl/app/CoreUpdateModel.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python core_* | 部分实现 | 2026-12-29 R4 第二阶段：设置页接入 core_info/core_latest/core_reset 与随包内核重置确认；离线构建/单测通过，未上模拟器 | 中 | 未在模拟器验证真实内核更新下载与重置 |
| SYS-017 | 设置与个性化 | android/app/src/main/java/com/videodl/app/AppUpdate.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | 应用市场；安装包 | 部分实现 | 2026-12-29 R4 第二阶段：设置页接入 app_check 与应用版本检查结果展示；版本号与发布页入口；离线构建/单测通过，未上模拟器 | 低 | 未接入应用内直接下载安装及发布页跳转验证 |
| UI-006 | 设置与个性化 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage | Python set_*；Core File Kit；Go pan-engine | 模拟器验证通过 | 2026-12-29 通过：设置持久化与重启保留（含 256 KB/s 重启恢复）；默认清晰度/仅音频/音频质量实际选档并下载验证；真实系统 DOWNLOAD 目录选择、授权恢复、自动导出、重名去重、手动另存为/打开/分享通过；本轮模拟器 Python 实测 256 KB/s M4A 253.5 KiB/s、1 MB/s M4A 980.8 KiB/s、视频 1003.7 KiB/s；跨引擎完整限速矩阵未完成；2026-12-29 R3：普通设置项由能力清单动态描述（连接数/编码/HDR/字幕/默认清晰度/音频质量/保存目录/限速），正式 UI 覆盖安装后旧值保留 | 高 | 限速分引擎协调已接入（Python 动态 ratelimit + Go 运行时预算），Python+Go/BT/多任务实测待补 |
| UI-007 | 设置与个性化 | android/app/src/main/java/com/videodl/app/Theme.kt | entry/src/main/ets/utils/Theme.ets；entry/src/main/ets/pages/Index.ets:settingsPage；entry/src/main/ets/entryability/EntryAbility.ets | ArkUI 资源；ApplicationContext | 模拟器验证通过 | 2026-12-28 模拟器验证通过：模拟器安装运行，浅色/深色切换与强杀重启持久化（.build/logs/home-light.png、settings-dark.png、home-dark.png）；含跟随系统选项 | 高 | DeepSeek 蓝主题已适配；完整字号设置尚未实现 |
| UI-008 | 设置与个性化 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/utils/Appearance.ets；entry/src/main/ets/utils/Theme.ets；entry/src/main/ets/pages/Index.ets | Font Kit；文件选择 | 部分实现 | 2026-12-30 R6：Appearance 字号档位（0.9/1.0/1.15/1.3）与 normalizeFontScale、设置页字号切换并 setFontSizeScale 生效；部分离线断言通过、ArkTS 构建通过；未做模拟器/真机视觉验证；无导入字体与独立侧栏字号 | 中 | 字号档位已实现；未实现导入字体、独立侧栏字号与逐页视觉验证 |
| UI-013 | 设置与个性化 | android/app/src/main/java/com/videodl/app/AvatarEditor.kt | — | Image Kit | 未实现 | 未测试 | 低 | 无头像裁剪与资料设置 |
| VID-008 | 设置与个性化 | 默认清晰度设置 | entry/src/main/ets/pages/Index.ets:settingsPage；services/VideoFormatPolicy.ets | ArkTS；DownloadService；yt-dlp choice | 模拟器验证通过 | 2026-12-29 通过：设置持久化与重启保留；默认 720P 对真实 B站解析结果选中 720P 档（不高于目标高度最高档），实际下载产物为 1280×720 H.264+AAC；默认自动/回退逻辑由 VideoFormatPolicy 实现 | 中 | 其他站点分辨率命名与不存在档位回退未逐站实测 |

## UI 与交互动效

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-019 | UI 与交互动效 | app/ai_assistant.py | — | Python | 未实现 | 未测试 | 低 | 未接原版 AI 助手入口 |
| SYS-020 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/CrashLog.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | 文件；网络 | 部分实现 | 2026-12-29 R4 第二阶段：帮助页加载原版提示与反馈入口；本地诊断日志脱敏后经系统文件授权导出；离线构建/单测通过，未上模拟器 | 低 | 公告页与崩溃自动捕获未实现 |
| UI-002 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/VideoCardUi.kt | entry/src/main/ets/pages/Index.ets:videoCard | ArkUI；PythonBridge | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站/直链清晰度 | 高 | 缺 DetailsSheet；标签与操作不完整 |
| UI-009 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/HelpUi.kt | entry/src/main/ets/pages/Index.ets:helpPage | ArkUI | 部分实现 | 未测试 | 低 | 仅静态文本；无 HelpScreen/TourDialog |
| UI-010 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/DetailsUi.kt | entry/src/main/ets/pages/Index.ets:videoCard | Python collection* | 部分实现 | 历史模拟器冒烟：部分合集/分P | 高 | 无 DetailsSheet/完整选集分页 |
| UI-011 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/HomeUi.kt | entry/src/main/ets/pages/Index.ets | ArkUI；Python parse_* | 部分实现 | 2026-12-29 R4 第二阶段：视频记录行内重命名、移动分组及评论/弹幕/元宝登录操作入口；离线构建/单测通过，未上模拟器 | 中 | 未完成批量操作全覆盖与模拟器验证 |
| UI-012 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | ArkUI | 未实现 | 未测试 | 中 | 更新/通知/电池/Cookie/重命名/剪辑等弹窗均缺 |
| UI-014 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/Ui.kt | entry/src/main/ets/pages/Index.ets, entry/src/main/ets/utils/Theme.ets, tools/check_theme_contrast.py | ArkUI | 部分实现 | R8 局部：模拟器实拍首页/抽屉/设置（1320×2232），开关与动作区换行/对齐/无障碍文案修正，68 组 WCAG AA 对比度校验通过 | 中 | 仅增量优化，未做全局页面拆解、完整玻璃化与图标动效体系；深色/OLED 实拍及真实下载回归未完成；无独立布局自动化测试 |
| UI-015 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/MainActivity.kt | entry/src/main/ets/entryability/EntryAbility.ets | ArkUI 窗口能力 | 部分实现 | 未验证 | 中 | 主题已接入；交互适配待测 |
| UI-017 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/FeedbackNotice.kt | entry/src/main/ets/pages/Index.ets | 文件/网络 | 部分实现 | 2026-12-29 R4 第二阶段：帮助页接入原版帮助提示、QQ/反馈链接与诊断日志导出入口；离线构建/单测通过，未上模拟器 | 低 | 公告页未实现，未做模拟器验证 |
| VID-016 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/CommentUi.kt | python/bridge.py；entry/src/main/ets/services/ContentService.ets；entry/src/main/ets/pages/Index.ets | Python comments_fetch | 部分实现 | 2026-12-29 R4 第二阶段：comments_fetch/status/cancel 已接入 RPC 队列与进度展示、HTML/Excel/CSV 导出与失效登录提示；离线构建/单测通过，未上模拟器 | 低 | 尚未内置评论阅读器与图片下载实网验证 |
| VID-025 | UI 与交互动效 | android/app/src/main/java/com/videodl/app/DetailsUi.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/ExportService.ets | — | 部分实现 | 2026-12-29 R4 第二阶段：已支持封面另存、字幕文件导出与视频元数据卡片展示；离线构建/单测通过，未上模拟器 | 低 | 缺少完整详情页、字幕在线预览与逐站点实网验证 |
