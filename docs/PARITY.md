# 原版 Android → HarmonyOS 功能对照表

> 本表是开发依据，不是发布声明。状态含义：未实现 / 部分实现 / 已实现未测试 / 模拟器验证通过 / 真机验证通过 / 平台限制 / 外部环境阻塞。
> “模拟器验证通过”只引用本轮之前已经记录的模拟器证据（见 README 与仓库历史），本轮尚未重新跑模拟器；本轮新增或修改的能力一律标为“已实现未测试”，直到重新验证。
> 每个模块对应的原始符号、桥接方法、设置键、Go 方法清单由 `tools/check_parity.py --extract` 自动提取到 `docs/parity_inventory.json`，请按需读取，不要整份加载。
> 表字段：唯一功能ID | 所属模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖模块 | 实现状态 | 测试状态 | 优先级 | 已知限制。

## UI 与交互

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| UI-001 | 首页/链接输入/解析结果/抽屉导航 | android/app/src/main/java/com/videodl/app/HomeUi.kt | entry/src/main/ets/pages/Index.ets:homeContent | ArkUI；PythonBridge | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：基础链接解析；2026-12-28 通过：原始分享文本/纯链接/安全控件粘贴按钮/冷热分享/批量多链接提取与解析一致（离线 20 例通过；批量 2/2 成功） | 高 | 仅基础卡片与抽屉；缺完整 ResultList/MenuItem |
| UI-002 | 视频卡片/清晰度选择 | android/app/src/main/java/com/videodl/app/VideoCardUi.kt | entry/src/main/ets/pages/Index.ets:videoCard | ArkUI；PythonBridge | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站/直链清晰度 | 高 | 缺 DetailsSheet；标签与操作不完整 |
| UI-003 | 任务页/任务卡片/操作 | android/app/src/main/java/com/videodl/app/TasksUi.kt | entry/src/main/ets/pages/Index.ets:tasksPage | ArkUI；tasks.json | 部分实现 | 2026-12-28 通过：活动任务进度/暂停/取消，排队取消，暂停继续，失败/取消/中断重试，删除与清空；完成态打开/分享面板/导出/全部暂停继续均模拟器验证通过 | 高 | 缺重命名/移动/批量操作/完整任务操作菜单 |
| UI-004 | 历史页/搜索/筛选/删除 | android/app/src/main/java/com/videodl/app/HistoryUi.kt | entry/src/main/ets/pages/Index.ets:historyPage | Python history*/parse* | 部分实现 | 历史模拟器冒烟：列表/搜索/删除 | 中 | 缺分组重命名移动、多选批量、SectionDialog |
| UI-005 | 历史分组/重命名/移动/多选 | android/app/src/main/java/com/videodl/app/HistoryUi.kt | — | Python history*/parse* | 未实现 | 未测试 | 中 | Python 侧接口已有，Harmony UI 未接 |
| UI-006 | 设置页基础项（连接数/编码/HDR/字幕） | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage | Python set_*；Core File Kit；Go pan-engine | 模拟器验证通过 | 2026-12-29 通过：设置持久化与重启保留（含 256 KB/s 重启恢复）；默认清晰度/仅音频/音频质量实际选档并下载验证；真实系统 DOWNLOAD 目录选择、授权恢复、自动导出、重名去重、手动另存为/打开/分享通过；本轮模拟器 Python 实测 256 KB/s M4A 253.5 KiB/s、1 MB/s M4A 980.8 KiB/s、视频 1003.7 KiB/s；跨引擎完整限速矩阵未完成 | 高 | 限速分引擎协调已接入（Python 动态 ratelimit + Go 运行时预算），Python+Go/BT/多任务实测待补 |
| UI-007 | 外观主题（跟随系统/浅色/深色） | android/app/src/main/java/com/videodl/app/Theme.kt | entry/src/main/ets/utils/Theme.ets；entry/src/main/ets/pages/Index.ets:settingsPage；entry/src/main/ets/entryability/EntryAbility.ets | ArkUI 资源；ApplicationContext | 模拟器验证通过 | 2026-12-28 模拟器验证通过：模拟器安装运行，浅色/深色切换与强杀重启持久化（.build/logs/home-light.png、settings-dark.png、home-dark.png）；含跟随系统选项 | 高 | DeepSeek 蓝主题已适配；完整字号设置尚未实现 |
| UI-008 | 字体导入/字号/侧栏字号 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | Font Kit；文件选择 | 未实现 | 未测试 | 中 | 无导入字体与字号缩放 |
| UI-009 | 帮助页/引导/Tour | android/app/src/main/java/com/videodl/app/HelpUi.kt | entry/src/main/ets/pages/Index.ets:helpPage | ArkUI | 部分实现 | 未测试 | 低 | 仅静态文本；无 HelpScreen/TourDialog |
| UI-010 | 视频详情/选集/合集面板 | android/app/src/main/java/com/videodl/app/DetailsUi.kt | entry/src/main/ets/pages/Index.ets:videoCard | Python collection* | 部分实现 | 历史模拟器冒烟：部分合集/分P | 高 | 无 DetailsSheet/完整选集分页 |
| UI-011 | 解析/下载操作菜单/重命名/移动/批量 | android/app/src/main/java/com/videodl/app/HomeUi.kt | — | ArkUI；Python parse_* | 未实现 | 未测试 | 中 | ResultList/ParseMenu/文件夹移动均缺 |
| UI-012 | 底部面板与全局对话框 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | ArkUI | 未实现 | 未测试 | 中 | 更新/通知/电池/Cookie/重命名/剪辑等弹窗均缺 |
| UI-013 | 账号资料/头像/昵称/头像编辑 | android/app/src/main/java/com/videodl/app/AvatarEditor.kt | — | Image Kit | 未实现 | 未测试 | 低 | 无头像裁剪与资料设置 |
| UI-014 | 全局视觉/图标/字体/动效对齐 | android/app/src/main/java/com/videodl/app/Ui.kt | entry/src/main/ets/utils/Theme.ets | ArkUI | 未实现 | 未测试 | 中 | 仅完成主题 token 初版，未逐页视觉对齐 |
| UI-015 | 安全区域/键盘/返回手势/系统栏适配 | android/app/src/main/java/com/videodl/app/MainActivity.kt | entry/src/main/ets/entryability/EntryAbility.ets | ArkUI 窗口能力 | 部分实现 | 未验证 | 中 | 主题已接入；交互适配待测 |
| UI-016 | 二维码扫描相机界面 | android/app/src/main/java/com/videodl/app/QrUi.kt | — | Camera Kit | 未实现 | 未测试 | 低 | 扫码登录替代流程待做 |
| UI-017 | 公告/反馈/崩溃日志入口 | android/app/src/main/java/com/videodl/app/FeedbackNotice.kt | — | 文件/网络 | 未实现 | 未测试 | 低 | 无公告、反馈与崩溃日志 UI |

## 视频解析与下载

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| VID-001 | 普通直链解析下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp；NAPI | 模拟器验证通过 | 2026-12-28 通过：契约 18 项；限速本地 HTTP mp4 前台下载/暂停/继续/取消/重试正常；两轮 Home 后后台下载≥60s 文件增长并完成（真机锁屏待验） | 高 | 单活动 Python worker；解析可与下载并发；Go/系统下载器未接入 |
| VID-002 | B站解析/下载/合流/播放 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp；AVMuxer | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站下载并播放 | 高 | 登录态高清晰度未全验证 |
| VID-003 | B站分P/合集 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python collection* | 部分实现 | 历史模拟器冒烟：部分合集/分P | 高 | 登录后翻页与完整列表未验证 |
| VID-004 | yt-dlp 其他站点解析 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp | 部分实现 | 历史模拟器冒烟：TED 解析 | 高 | 未逐站核验，站点差异能力未补齐 |
| VID-005 | TED 字幕下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；yt-dlp | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：TED 字幕 | 中 | 仅验证 TED；其他站点字幕策略未全接 |
| VID-006 | 封面保存 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets | Python；Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：封面保存 | 中 | 需显式操作；设置开关未全接 |
| VID-007 | 清晰度选择/编码偏好 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage；services/VideoFormatPolicy.ets | Python；yt-dlp；原版桥接 choice | 部分实现 | 2026-12-29 通过：设置持久化；B站真实解析后结果卡展示 1080P/720P/480P/360P 与三档仅音频，手动切换及默认选档一致；720P 实际产物 1280×720；编码偏好设置项保留 | 高 | 不移植 FFmpeg 转码后处理；各站点编码偏好行为未逐项验证 |
| VID-008 | 默认清晰度设置 | 默认清晰度设置 | entry/src/main/ets/pages/Index.ets:settingsPage；services/VideoFormatPolicy.ets | ArkTS；DownloadService；yt-dlp choice | 模拟器验证通过 | 2026-12-29 通过：设置持久化与重启保留；默认 720P 对真实 B站解析结果选中 720P 档（不高于目标高度最高档），实际下载产物为 1280×720 H.264+AAC；默认自动/回退逻辑由 VideoFormatPolicy 实现 | 中 | 其他站点分辨率命名与不存在档位回退未逐站实测 |
| VID-009 | 仅音频 | 仅音频 | entry/src/main/ets/pages/Index.ets:settingsPage；services/VideoFormatPolicy.ets | Python；yt-dlp 原版音频格式 | 模拟器验证通过 | 2026-12-29 通过：仅音频默认开启并持久化；真实 B站 196/129/66 kbps 三档可选；196 kbps 与 66 kbps 实际下载导出完成，MP4 atom 校验仅 soun/mp4a 音轨、无视频轨；选档失败不回退下载完整视频 | 高 | 仅音频流复用原版；已接入进程内 FFmpeg 提取 M4A/MP3/FLAC |
| VID-010 | 多站点字幕下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；yt-dlp | 部分实现 | 历史模拟器冒烟：TED 字幕通过 | 高 | B站及其他站点字幕未逐项验证 |
| VID-011 | 批量下载/多任务并发 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；任务队列 | 部分实现 | 2026-12-28 通过：多链接批量解析 2/2、合集多选批量入队、下载中解析新链接入队、队列串行且跨重启保留 | 高 | 未实现原版批量勾选与真正并行；Go/系统下载器未接入 |
| VID-012 | 收藏夹 | android/app/src/main/java/com/videodl/app/PyBridge.kt | — | Python bili_favorites | 未实现 | 未测试 | 中 | 桥接方法未接 UI |
| VID-013 | 多来源列表/投稿分页 | android/app/src/main/java/com/videodl/app/HistoryModel.kt | — | Python collection_more | 未实现 | 未测试 | 中 | 仅单层合集入口 |
| VID-014 | 直播录制 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | — | Python；yt-dlp | 未实现 | 未测试 | 中 | 无直播检测/录制流程 |
| VID-015 | 弹幕下载/渲染 | android/app/src/main/java/com/videodl/app/DanmakuGl.kt | — | Python danmaku_prepare；OpenGL | 未实现 | 未测试 | 低 | 无弹幕桥接与渲染 |
| VID-016 | 神评/评论抓取与查看 | android/app/src/main/java/com/videodl/app/CommentUi.kt | — | Python comments_fetch | 未实现 | 未测试 | 低 | 无评论查看器与抓取 |
| VID-017 | 图库/图片预览 | android/app/src/main/java/com/videodl/app/GalleryUi.kt | — | Python gallery_name | 未实现 | 未测试 | 低 | 无图库页面与保存流程 |
| VID-018 | 小说/短剧/playlet 分支 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | — | Python parse | 未实现 | 未测试 | 低 | 未接 playlet/private_pick 参数与 UI |
| VID-019 | Pixiv 登录与解析 | android/app/src/main/java/com/videodl/app/LoginModel.kt | — | Python pixiv_verify_private | 未实现 | 未测试 | 中 | 无私密内容校验与登录 |
| VID-020 | 网页媒体嗅探/JS 引擎/ArkWeb | android/app/src/main/java/com/videodl/app/JsEngine.kt | — | ArkWeb；JavaScript 桥 | 未实现 | 未测试 | 中 | 未实现网页嗅探与 JS 回调替代 |
| VID-021 | 站点登录与 Cookie 管理 | android/app/src/main/java/com/videodl/app/SiteLoginActivity.kt | — | Python login*/cookies* | 未实现 | 未测试 | 高 | 仅 B站扫码部分流程；其他站点导入导出缺失 |
| VID-022 | 原生视频播放 | android/app/src/main/java/com/videodl/app/VideoCardUi.kt | entry/src/main/ets/pages/Index.ets | ArkUI Video | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：合流后播放 | 中 | 仅本地/已导出文件播放 |
| VID-023 | B站扫码登录完整流程 | android/app/src/main/java/com/videodl/app/BiliLoginActivity.kt | entry/src/main/ets/pages/Index.ets | Python qr_start/qr_poll/bili_status | 部分实现 | 历史模拟器冒烟：部分流程 | 高 | 完整扫码、过期刷新与持久化待验证 |
| VID-024 | 播放列表/合集加载更多 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python collection_more | 部分实现 | 历史未验证登录后翻页 | 低 | 有加载逻辑但未回归 |
| VID-025 | 视频详情/封面/字幕查看 | android/app/src/main/java/com/videodl/app/DetailsUi.kt | — | — | 未实现 | 未测试 | 低 | 详情页与输出查看缺失 |

## 网盘

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| PAN-001 | 百度网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/baidu | Go pan-engine；百度驱动 | 模拟器验证通过 | 2026-12-29 通过：账号登录与覆盖安装保留；公开分享目录解析→选 666.zip→下载完成→应用 MD5 完整性校验通过（150 B，MD5 6aba7b710fb46b051a28fb8627361155，host 校验一致）；Go 引擎注册/目录/批量入口保持 | 高 | 本次验证为已登录账号下载；扫码/验证码等路径未在本轮重测 |
| PAN-002 | 夸克网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/quark | Go pan-engine；夸克驱动 | 部分实现 | 2026-12-28 更新：原版扫码登录入口接通；统一文件浏览、提取码、多选与批量任务入口复用；修复一次性票据被并发轮询误判失效及主线程冻结导致的刷新慢；真实账号登录/下载待用户复验 | 高 | 依赖真实授权账号与网络 |
| PAN-003 | 123 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/pan123 | Go pan-engine | 部分实现 | 2026-12-29：真实账号登录并覆盖安装保留；公开分享解析与目录列表通过（559.7 MB）；下载被 123 侧配额拦截：自用下载流量不足 5113（分享者与账号流量耗尽），外部阻塞，未取得实际文件 | 中 | 等待 123 账号有可用下载流量后复验；分享过期/提取码/新域名链接兼容性样本失败 |
| PAN-004 | UC 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/uc | Go pan-engine | 部分实现 | 2026-12-28 晚：按用户要求暂缓，移除鸿蒙侧 UC 登录入口、账号卡片、首页识别与网页回调；原版 Go Provider 保留编译注册不改；待用户后续要求再恢复与验证 | 中 | 用户要求暂缓 |
| PAN-005 | 迅雷网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/xunlei | Go pan-engine；迅雷驱动 | 部分实现 | 2026-12-28 晚：按用户要求暂缓，移除鸿蒙侧迅雷登录入口、账号卡片、首页识别与隐藏 ArkWeb；原版 Go Provider 保留编译注册不改；待用户后续要求再恢复与验证 | 中 | 用户要求暂缓 |
| PAN-006 | Mega 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/mega | Go pan-engine | 模拟器验证通过 | 2026-12-28 正式 HAP 模拟器验证通过：首页识别真实 Mega→正式网盘页真实列表→UI 加入任务→实时进度→暂停/恢复/取消清理→完成 Mega MAC 校验→后台 5s 完成→重启任务同步→打开/导出 | 中 | 仅公开分享；真机/大文件弱网待验 |
| PAN-007 | PikPak 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | entry/src/main/ets/services/PanService.ets；pan/internal/provider/pikpak | Go pan-engine；PikPak 驱动 | 部分实现 | 2026-12-28 更新：原版 startQR/pollQR 入口与 ArkWeb 授权链接（link/link2）打开已接；修复打开授权浮层清掉二维码 id 导致轮询失效；模拟器点击登录 UI 保持响应并成功打开 mypikpak.com 授权页，关闭后正常回到账号页；真实授权与下载待用户验证 | 中 | 依赖代理与真实授权账号 |
| PAN-008 | 网盘账号/扫码/验证码/Captcha | android/app/src/main/java/com/videodl/app/PanUi.kt | entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets；services/LoginService.ets | Go pan-engine | 部分实现 | 2026-12-29 通过：网盘/BT 账号区迁入设置页，显示百度/夸克/123/Mega/PikPak 状态并隐藏 UC/迅雷；覆盖安装后 123/百度/夸克仍为“已保存登录信息（待联网校验）”；startQR/pollQR 按会话 generation 防旧结果覆盖；百度“网页登录 / 手动粘贴凭证”弹窗实测正常；PikPak 网页登录按钮与说明显示 | 高 | 真实账号重新扫码/刷新/失效/退出及真实网盘下载仍需用户与合法测试链接，本轮未做 |
| PAN-009 | 网盘目录树/批量任务/传输队列 | android/app/src/main/java/com/videodl/app/PanTransfers.kt | entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets | Go pan-engine | 部分实现 | 2026-12-28 更新：目录列表/多级展开折叠/返回上级/单选多选全选/批量加入任务/统一任务页进度/暂停恢复取消/重启后展示均已接入；BT 磁力与本地 .torrent 真实传输/校验/5 分钟后台已验证；其余网盘真实账号下载待用户验证 | 高 | 依赖真实授权账号 |
| PAN-010 | Go 引擎本地集成（PanEngine） | android/app/src/main/java/com/videodl/app/PanEngine.kt | entry/src/main/ets/services/PanBridge.ets；entry/src/main/ets/services/PanService.ets；entry/src/main/cpp/pan_napi.cpp；pan/cmd/pan-engine/native_event_pipe.go | Go；C ABI/NAPI | 模拟器验证通过 | 2026-12-29 通过：libpanbridge+libpanengine 与 CPython 同进程；冷启动自动启动服务、设置页账号/BT 入口整合；Baidu 真实网盘任务完成后端下载与 MD5 校验；运行时速度预算接口已接入但 Python+Go 并发总限速未完成实测 | 高 | Go/Python 双引擎并发完整限速矩阵待补 |
| PAN-011 | 网盘网页登录与 Android 回调替代 | android/app/src/main/java/com/videodl/app/UcLoginActivity.kt | entry/src/main/ets/services/PanService.ets；entry/src/main/ets/pages/Index.ets | ArkWeb；手动网页凭证 | 部分实现 | 2026-12-29 通过：网盘账号与登录迁入设置页；百度/夸克/123 提供“网页登录 / 手动粘贴凭证”及原库对应帮助，模拟器实测百度弹窗；PikPak 保留应用内网页授权入口；UC/迅雷网页登录入口继续暂缓并隐藏；B 站扫码轮询改为后台 RPC，正式 HAP 点击生成二维码时上游返回网络重试错误，界面保持响应、无冻结/崩溃 | 中 | PikPak 真实授权依赖代理与用户；网页凭证真实提交/刷新与下载需用户授权环境复验；真实 B 站扫码需用户参与；UC/迅雷暂缓 |
| PAN-012 | 迅雷/BT/磁力任务入口 | android/app/src/main/java/com/videodl/app/TorrentImport.kt | pan/cmd/pan-engine/ohos_export.go；entry/src/main/ets/pages/Index.ets | Go pan-engine | 模拟器验证通过 | 2026-12-29 通过：网盘/BT 磁力/种子入口统一迁入设置页，删除侧边抽屉网盘分区入口；首页磁力识别与加入任务保留，设置页显示磁力/种子入口与“内置 BT 解析组件”说明，服务自动启动，不再显示 Go/引擎/启用按钮；此前真实 Sintel 磁力/本地 .torrent 传输、校验、暂停恢复取消与后台/重启验证通过；迅雷入口隐藏 | 中 | 迅雷按用户要求暂缓；BT/磁力本轮未重复长时间大文件下载，Go 限速同步未做真实 BT 限速回归 |

## Telegram / BT / 磁力

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DL-001 | Telegram 账号/扫码/验证码登录 | android/app/src/main/java/com/videodl/app/TgUi.kt | — | Go pan-engine；Telegram 驱动 | 未实现 | 用户要求暂缓：保留原版 Telegram 依赖/注册/接口，不开发页面、不调研登录、不测试；不影响本轮验收 | 中 | 无 Telegram 引擎接入 |
| DL-002 | Telegram 对话/频道浏览与下载 | android/app/src/main/java/com/videodl/app/TgModel.kt | — | Go pan-engine；Telegram 驱动 | 未实现 | 用户要求暂缓：保留原版 Telegram 依赖/注册/接口，不开发页面、不调研登录、不测试；不影响本轮验收 | 中 | 无列表/选择/下载 UI |
| DL-003 | BT 种子导入与下载 | android/app/src/main/java/com/videodl/app/TorrentImport.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/PanService.ets；pan/cmd/pan-engine/ohos_export.go | Go pan-engine；torrent 驱动 | 模拟器验证通过 | 2026-12-28 正式 HAP 模拟器验证：系统文件选择器选择本地 sintel.torrent（webtorrent.io 公开授权）→应用沙箱导入路径→原版 Go 引擎解析列出 11 文件/123.3 MB→勾选 poster.jpg 下载完成并显示“完整性校验通过：BT 分块哈希”→打开/分享/导出入口可用；BT 真实传输、暂停恢复取消、后台及重启恢复另经磁力链路验证通过 | 低 |  |
| DL-004 | 磁力链接识别与下载 | android/app/src/main/java/com/videodl/app/PanUi.kt | entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/PanService.ets；pan/cmd/pan-engine/ohos_export.go | Go pan-engine；torrent 驱动 | 模拟器验证通过 | 2026-12-28 正式 HAP 模拟器验证：真实 Sintel 磁力元数据→11 文件列表/大小→单选/全选→加入统一任务→真实数据传输（~12 MB/s）→完成并“BT 分块哈希”校验通过→暂停/继续/取消清理；另以 256 KB/s 限速任务 Home 退后台持续 5 分钟，1.8→78.2 MB（约 213 KB/s、22 连接），随后取消并清理 | 低 |  |

## 媒体处理

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MED-001 | 原生音视频合流（AVMuxer） | android/app/src/main/java/com/videodl/app/Muxer.kt | entry/src/main/cpp/remux_napi.cpp；entry/src/main/ets/pages/Index.ets | AVMuxer；NAPI；C++ | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站合流播放 | 高 | 仅已验证常见 H.264/AAC 路径 |
| MED-002 | 原生解复用/媒体探测（AVDemuxer） | android/app/src/main/java/com/videodl/app/MediaCaps.kt | entry/src/main/cpp/remux_napi.cpp | AVDemuxer；NAPI | 已实现未测试 | 本轮未复测 | 高 | 多编码/损坏文件覆盖不足 |
| MED-003 | 长视频/音画同步/多编码/异常中止 | android/app/src/main/java/com/videodl/app/Muxer.kt | entry/src/main/cpp/remux_napi.cpp | AVMuxer；FFmpeg | 部分实现 | 未系统测试 | 中 | 大文件、中断释放、异常输入未验收 |
| MED-004 | 音频提取 | android/app/src/main/java/com/videodl/app/Clip.kt | entry/src/main/ets/services/MediaService.ets；entry/src/main/cpp/ffmpegwrap_napi.cpp | FFmpeg；NAPI；文件系统 | 模拟器验证通过 | 2026-12-29 通过：进程内 FFmpeg 7.1.1 提取 M4A（AAC copy）与 MP3（libmp3lame）；正式 HAP 真实任务 source.mp4→M4A 96,951 B（已提取音频，播放通过）、MP3 146,137 B（已转换音频），host FFmpeg 解码校验通过；FLAC 提取在设备自测通过 | 高 | 不依赖外部可执行文件；非 AAC 的 M4A 明确提示并保留原文件 |
| MED-005 | 视频剪辑/裁切 | android/app/src/main/java/com/videodl/app/ClipUi.kt | — | FFmpeg；Media Kit | 未实现 | 未测试 | 中 | 无剪辑 UI 与处理 |
| MED-006 | GIF 制作 | android/app/src/main/java/com/videodl/app/GifMaker.kt | — | FFmpeg | 未实现 | 未测试 | 低 | 无 GIF 面板与编码 |
| MED-007 | 字幕压制 | android/app/src/main/java/com/videodl/app/DanmakuBurner.kt | — | FFmpeg | 未实现 | 未测试 | 低 | 无字幕/弹幕烧录 |
| MED-008 | 复杂格式转换/转码 | android/app/src/main/java/com/videodl/app/Ffmpeg.kt | entry/src/main/ets/services/MediaService.ets；entry/src/main/cpp/ffmpegwrap_napi.cpp | FFmpeg；NAPI；文件系统 | 部分实现 | 2026-12-29：进程内 FFmpeg 封装层支持 MP4/MKV/MOV/MP3/ADTS/FLAC/OGG/Opus/WAV/MPEGTS stream copy 与音频封装；未提供通用视频转码/剪辑 UI | 中 | 视频保持 stream copy，不默认重编码 |
| MED-009 | HDR/杜比视界处理 | android/app/src/main/java/com/videodl/app/DolbyVision.kt | — | Media Kit | 未实现 | 未测试 | 低 | showHdr 仅传参，无 HDR 后处理 |
| MED-010 | 弹幕 GL 渲染 | android/app/src/main/java/com/videodl/app/DanmakuGl.kt | — | OpenGL；ArkUI | 未实现 | 未测试 | 低 | 无弹幕渲染器 |
| MED-011 | 封面/头像裁剪编辑 | android/app/src/main/java/com/videodl/app/AvatarEditor.kt | — | Image Kit | 未实现 | 未测试 | 低 | 无裁剪/缩放界面 |
| MED-012 | 输出临时文件清理与失败恢复 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/services/MediaService.ets；entry/src/main/ets/services/DownloadService.ets | 文件系统；任务模型 | 部分实现 | 2026-12-29：媒体输出写 .part 后原子改名，失败保留源文件；设备自测覆盖取消清理；正式 HAP 处理任务取消路径代码已接入，未完成独立 UI 取消/失败清理验收 | 中 | 取消/失败清理已接入，系统化异常覆盖仍待补 |
| MED-013 | 视频后处理管线（VideoJobs） | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/pages/Index.ets | AVMuxer；Python | 模拟器验证通过 | 2026-12-29：DownloadService 接入 MediaService（FFmpeg NAPI）；真实 HAP 完成 B站 1080P 合流、抖音下载、M4A/MP3 音频提取；合流后播放与系统导出、音频提取播放通过；进度/取消/重试/终态清理接入原 TaskStore 模型 | 高 | 剪辑/GIF/字幕压制/通用转码未接 |

## 系统、数据与其他原版功能

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-001 | 历史记录/设置持久化 | android/app/src/main/java/com/videodl/app/Storage.kt | entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：设置与历史读写 | 高 | 文本 JSON；缺迁移与损坏恢复 |
| SYS-002 | 任务列表持久化 tasks.json | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/stores/DownloadStore.ets；entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 2026-12-28 通过：旧任务迁移、暂停/中断重启保留、强杀可重试续传；超过100条仅淘汰可清理终态，活跃/暂停/排队/待恢复不删（54 assertions 通过） | 中 | 上限100条终态；跨进程续传依赖重新解析原链接 |
| SYS-003 | Python 运行时打包与自动资源版本 | android/app/src/main/java/com/videodl/app/AppInit.kt | tools/repack_python_zip.sh；entry/src/main/ets/generated/PythonRev.ets；entry/src/main/ets/pages/Index.ets | Python zip；ArkTS | 模拟器验证通过 | 2026-12-28 模拟器验证通过：首次安装解压至 filesDir/python 并完成 CPython 初始化；强杀重启命中 .rev_py-5a873f056d6e，用户数据保留 | 高 | 后续升级旧资源清理需随版本回归 |
| SYS-004 | 统一下载任务模型/服务分层 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/models/DownloadTask.ets；entry/src/main/ets/stores/DownloadStore.ets；entry/src/main/ets/services/PythonBridge.ets；entry/src/main/ets/pages/Index.ets；entry/src/main/ets/services/DownloadService.ets | ArkTS；Python；Go；Background Tasks Kit | 部分实现 | 2026-12-28 通过：统一模型/store 驱动排队/解析/下载/暂停/取消/重试；DownloadService 接管队列/事件/后台任务/通知 | 高 | 仅 Python 下载器接入；Go/系统下载器未接入；UI 仍保留状态镜像 |
| SYS-005 | 暂停/恢复/断点续传/取消 | android/app/src/main/python/bridge_resume.py | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python resume；NAPI | 模拟器验证通过 | 2026-12-28 模拟器测试通过：下载中暂停→继续按已完成字节续传；强杀重启后暂停任务继续并从 12.1MB 续传完成；取消→重试从临时文件续传完成 | 高 | 单 worker；跨进程走重新解析+tag/index 匹配+同 outDir 复用临时文件；链接失效/选项变化/受限站点未全验 |
| SYS-006 | 断网恢复/链接过期/重试 | android/app/src/main/java/com/videodl/app/NetGuard.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；Network Kit | 部分实现 | 2026-12-28 模拟器验证：失败/取消/中断后手动重试可重新解析并复用临时文件；取消与失败统一进入任务状态 | 高 | 断网自动暂停恢复、链接过期自动换源、自动重试策略未实现 |
| SYS-007 | 后台下载/长时任务/锁屏 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/services/DownloadService.ets；entry/src/main/module.json5 | Background Tasks Kit；Notification Kit | 模拟器验证通过 | 2026-12-28 通过：Python 路径 Home 后后台连续下载≥60s 字节 23.4→93.4MB、32.6→92.3MB；Go BT 路径 256 KB/s 限速 Sintel.mp4 后台持续 5 分钟 1.8→78.2MB、213.5 KB/s、22 连接，任务页保持 DATA_TRANSFER 连续任务；锁屏/真机待验收 | 高 | 锁屏/进程回收/真机未验收；依赖后台任务与通知授权 |
| SYS-008 | 下载通知/进度通知 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/services/DownloadService.ets | Notification Kit | 模拟器验证通过 | 2026-12-28 通过：首次通知授权弹窗；进度通知（18.1MB/140MB）与完成通知实测；完成后传输通知释放 | 中 | 仅基础进度/完成文本通知 |
| SYS-009 | 进程退出/重启后任务恢复 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/stores/DownloadStore.ets | 后台任务；持久化 | 部分实现 | 2026-12-28 通过：强杀重启标记中断可重试续传；暂停保留；Queued 重启保留顺序恢复执行（单测54 assertions） | 高 | 被杀瞬间下载停止；进程回收自动续跑/锁屏后台续跑待真机验证 |
| SYS-010 | 保存目录/默认保存位置设置 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage；services/ExportService.ets；services/PanExportService.ets | DocumentViewPicker；Core File Kit；fileShare | 模拟器验证通过 | 2026-12-29 通过：真实系统目录选择（DOWNLOAD 模式）、本地路径探针、授权持久化与重启恢复；新完成任务自动异步导出至所选目录；Python/Go 共用 ExportService；重名追加 `(1)` 不覆盖；导出失败保留沙盒原文件可重试；手动另存为/打开/分享在正式 HAP 实测通过；exportPath 记录实际 URI | 中 | 空间不足/目录中途被撤销仅做错误提示路径，未逐项注入故障；系统手动另存为重名确认由 DocumentSavePicker 负责 |
| SYS-011 | 文件导出（DocumentViewPicker）/已完成文件打开与分享 | android/app/src/main/java/com/videodl/app/Cloud.kt | entry/src/main/ets/pages/Index.ets；services/DownloadService.ets | Core File Kit；Share Kit | 模拟器验证通过 | 历史通过：导出；2026-12-28 通过：导出 big.mp4 至 Download（已导出：big.mp4）；系统分享面板打开验证；已完成文件打开 | 高 | 仅单文件导出；分享面板已打开但未实际发送 |
| SYS-012 | 系统分享接收 | android/app/src/main/java/com/videodl/app/MainActivity.kt | entry/src/main/ets/entryability/EntryAbility.ets | Want；UIAbility | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：文本链接分享 | 中 | 仅文本；无多文件/流式分享 |
| SYS-013 | 安全凭据存储 | android/app/src/main/java/com/videodl/app/SecureStore.kt | entry/src/main/ets/services/AssetKeyPolicy.ets；services/PanService.ets | Harmony AssetStore | 部分实现 | 2026-12-29 通过：Go 引擎主密钥使用 AssetStore，`tools/test_asset_key.mjs` 33 条自动断言覆盖已有账号时密钥读取失败/暂时不可访问/密钥缺失/格式异常、旧 account.key 迁移与失败回退、并发冲突、首次安装；覆盖安装后已有账号保持可读且不生成覆盖 | 高 | Python 站点 Cookie 仍由原版运行目录保存；真实用户数据未做破坏性故障注入 |
| SYS-014 | 网络代理设置 | android/app/src/main/java/com/videodl/app/NetGuard.kt | — | Python；Network Kit | 未实现 | 未测试 | 中 | 无代理配置 |
| SYS-015 | 流量节省/仅 Wi-Fi/电池优化 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | Network Kit | 未实现 | 未测试 | 低 | 无计费网络限制与电池提示 |
| SYS-016 | 内核更新/重置 | android/app/src/main/java/com/videodl/app/CoreUpdateModel.kt | python/bridge.py | Python core_* | 未实现 | 未测试 | 中 | Python 侧方法未接 UI |
| SYS-017 | 应用版本与更新 | android/app/src/main/java/com/videodl/app/AppUpdate.kt | — | 应用市场；安装包 | 未实现 | 未测试 | 低 | 无更新检查与下载 |
| SYS-018 | 谷歌云盘备份上传 | android/app/src/main/java/com/videodl/app/Cloud.kt | — | Python；Google OAuth | 未实现 | 未测试 | 低 | 无云盘队列/登录；不改变本地下载路线 |
| SYS-019 | 原版 AI 助手等其他功能 | app/ai_assistant.py | — | Python | 未实现 | 未测试 | 低 | 未接原版 AI 助手入口 |
| SYS-020 | 崩溃日志/公告/反馈 | android/app/src/main/java/com/videodl/app/CrashLog.kt | — | 文件；网络 | 未实现 | 未测试 | 低 | 无崩溃日志与反馈 UI |
