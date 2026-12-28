# 原版 Android → HarmonyOS 功能对照表

> 本表是开发依据，不是发布声明。状态含义：未实现 / 部分实现 / 已实现未测试 / 模拟器验证通过 / 真机验证通过 / 平台限制 / 外部环境阻塞。
> “模拟器验证通过”只引用本轮之前已经记录的模拟器证据（见 README 与仓库历史），本轮尚未重新跑模拟器；本轮新增或修改的能力一律标为“已实现未测试”，直到重新验证。
> 每个模块对应的原始符号、桥接方法、设置键、Go 方法清单由 `tools/check_parity.py --extract` 自动提取到 `docs/parity_inventory.json`，请按需读取，不要整份加载。
> 表字段：唯一功能ID | 所属模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖模块 | 实现状态 | 测试状态 | 优先级 | 已知限制。

## UI 与交互

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| UI-001 | 首页/链接输入/解析结果/抽屉导航 | android/app/src/main/java/com/videodl/app/HomeUi.kt | entry/src/main/ets/pages/Index.ets:homeContent | ArkUI；PythonBridge | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：基础链接解析 | 高 | 仅基础卡片与抽屉；缺完整 ResultList/MenuItem |
| UI-002 | 视频卡片/清晰度选择 | android/app/src/main/java/com/videodl/app/VideoCardUi.kt | entry/src/main/ets/pages/Index.ets:videoCard | ArkUI；PythonBridge | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站/直链清晰度 | 高 | 缺 DetailsSheet；标签与操作不完整 |
| UI-003 | 任务页/任务卡片/操作 | android/app/src/main/java/com/videodl/app/TasksUi.kt | entry/src/main/ets/pages/Index.ets:tasksPage | ArkUI；tasks.json | 部分实现 | 2026-12-28 模拟器验证：活动任务进度/暂停/取消，排队任务取消，暂停任务继续，失败/取消/中断任务重试，删除与清空记录 | 高 | 缺重命名/移动/批量操作/完整任务操作菜单 |
| UI-004 | 历史页/搜索/筛选/删除 | android/app/src/main/java/com/videodl/app/HistoryUi.kt | entry/src/main/ets/pages/Index.ets:historyPage | Python history*/parse* | 部分实现 | 历史模拟器冒烟：列表/搜索/删除 | 中 | 缺分组重命名移动、多选批量、SectionDialog |
| UI-005 | 历史分组/重命名/移动/多选 | android/app/src/main/java/com/videodl/app/HistoryUi.kt | — | Python history*/parse* | 未实现 | 未测试 | 中 | Python 侧接口已有，Harmony UI 未接 |
| UI-006 | 设置页基础项（连接数/编码/HDR/字幕） | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage | Python set_*；Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：设置项持久化 | 高 | 仅已列选项；其余见后续行 |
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
| VID-001 | 普通直链解析下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp；NAPI | 模拟器验证通过 | 2026-12-28 模拟器验证：限速本地 HTTP mp4 下载/暂停/继续/取消/重试全部成功；另 B站 mov_bbb 直链正常；契约 13 项通过 | 高 | 单活动 Python worker；解析可与下载并发；Go/系统下载器未接入 |
| VID-002 | B站解析/下载/合流/播放 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp；AVMuxer | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站下载并播放 | 高 | 登录态高清晰度未全验证 |
| VID-003 | B站分P/合集 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python collection* | 部分实现 | 历史模拟器冒烟：部分合集/分P | 高 | 登录后翻页与完整列表未验证 |
| VID-004 | yt-dlp 其他站点解析 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | entry/src/main/ets/pages/Index.ets | Python；yt-dlp | 部分实现 | 历史模拟器冒烟：TED 解析 | 高 | 未逐站核验，站点差异能力未补齐 |
| VID-005 | TED 字幕下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；yt-dlp | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：TED 字幕 | 中 | 仅验证 TED；其他站点字幕策略未全接 |
| VID-006 | 封面保存 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets | Python；Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：封面保存 | 中 | 需显式操作；设置开关未全接 |
| VID-007 | 清晰度选择/编码偏好 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | entry/src/main/ets/pages/Index.ets:settingsPage | Python set_codec_pref/set_show_hdr | 部分实现 | 历史模拟器冒烟：设置持久化 | 高 | 缺默认清晰度/仅音频/完整格式选择 |
| VID-008 | 默认清晰度设置 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | — | 未实现 | 未测试 | 中 | 设置项尚未移植 |
| VID-009 | 仅音频 | android/app/src/main/java/com/videodl/app/MainViewModel.kt | — | Python；FFmpeg/Media Kit | 未实现 | 未测试 | 高 | 无音频选项与后处理 |
| VID-010 | 多站点字幕下载 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；yt-dlp | 部分实现 | 历史模拟器冒烟：TED 字幕通过 | 高 | B站及其他站点字幕未逐项验证 |
| VID-011 | 批量下载/多任务并发 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；任务队列 | 部分实现 | 2026-12-28 模拟器验证：下载中解析新链接并加入队列，当前任务结束后下一任务自动开始；队列串行且跨重启保留 | 高 | 未实现原版批量勾选与真正并行；Go/系统下载器未接入 |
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
| PAN-001 | 百度网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine；百度驱动 | 未实现 | 未测试 | 高 | 未集成 Go 引擎 |
| PAN-002 | 夸克网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine；夸克驱动 | 未实现 | 未测试 | 高 | 未集成 Go 引擎 |
| PAN-003 | 123 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine | 未实现 | 未测试 | 中 | 未集成 Go 引擎 |
| PAN-004 | UC 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine | 未实现 | 未测试 | 中 | 未集成 Go 引擎 |
| PAN-005 | 迅雷网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine；迅雷驱动 | 未实现 | 未测试 | 中 | 未集成 Go 引擎与网页登录 |
| PAN-006 | Mega 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine | 未实现 | 未测试 | 中 | 未集成 Go 引擎 |
| PAN-007 | PikPak 网盘解析/下载 | android/app/src/main/java/com/videodl/app/PanModel.kt | — | Go pan-engine；PikPak 驱动 | 未实现 | 未测试 | 中 | 未集成 Go 引擎 |
| PAN-008 | 网盘账号/扫码/验证码/Captcha | android/app/src/main/java/com/videodl/app/PanUi.kt | — | Go pan-engine | 未实现 | 未测试 | 高 | 无账号管理与验证码交互 |
| PAN-009 | 网盘目录树/批量任务/传输队列 | android/app/src/main/java/com/videodl/app/PanTransfers.kt | — | Go pan-engine | 未实现 | 未测试 | 高 | 无目录选择、批量、队列 UI |
| PAN-010 | Go 引擎本地集成（PanEngine） | android/app/src/main/java/com/videodl/app/PanEngine.kt | — | Go；C ABI/NAPI | 未实现 | 未测试 | 高 | 无本机 Go 工具链；P1 可行性待验证 |
| PAN-011 | 网盘网页登录与 Android 回调替代 | android/app/src/main/java/com/videodl/app/UcLoginActivity.kt | — | ArkWeb | 未实现 | 未测试 | 中 | 原 Android WebView 回调尚未替代 |
| PAN-012 | 迅雷/BT/磁力任务入口 | android/app/src/main/java/com/videodl/app/TorrentImport.kt | — | Go pan-engine | 未实现 | 未测试 | 中 | 见 DL 模块 |

## Telegram / BT / 磁力

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| DL-001 | Telegram 账号/扫码/验证码登录 | android/app/src/main/java/com/videodl/app/TgUi.kt | — | Go pan-engine；Telegram 驱动 | 未实现 | 未测试 | 中 | 无 Telegram 引擎接入 |
| DL-002 | Telegram 对话/频道浏览与下载 | android/app/src/main/java/com/videodl/app/TgModel.kt | — | Go pan-engine；Telegram 驱动 | 未实现 | 未测试 | 中 | 无列表/选择/下载 UI |
| DL-003 | BT 种子导入与下载 | android/app/src/main/java/com/videodl/app/TorrentImport.kt | — | Go pan-engine；torrent 驱动 | 未实现 | 未测试 | 低 | 未集成 torrent 依赖与导入 |
| DL-004 | 磁力链接识别与下载 | android/app/src/main/java/com/videodl/app/PanUi.kt | — | Go pan-engine | 未实现 | 未测试 | 低 | 未接 saveMagnet 等命令 |

## 媒体处理

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| MED-001 | 原生音视频合流（AVMuxer） | android/app/src/main/java/com/videodl/app/Muxer.kt | entry/src/main/cpp/remux_napi.cpp；entry/src/main/ets/pages/Index.ets | AVMuxer；NAPI；C++ | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：B站合流播放 | 高 | 仅已验证常见 H.264/AAC 路径 |
| MED-002 | 原生解复用/媒体探测（AVDemuxer） | android/app/src/main/java/com/videodl/app/MediaCaps.kt | entry/src/main/cpp/remux_napi.cpp | AVDemuxer；NAPI | 已实现未测试 | 本轮未复测 | 高 | 多编码/损坏文件覆盖不足 |
| MED-003 | 长视频/音画同步/多编码/异常中止 | android/app/src/main/java/com/videodl/app/Muxer.kt | entry/src/main/cpp/remux_napi.cpp | AVMuxer；FFmpeg | 部分实现 | 未系统测试 | 中 | 大文件、中断释放、异常输入未验收 |
| MED-004 | 音频提取 | android/app/src/main/java/com/videodl/app/Clip.kt | — | Media Kit；FFmpeg | 未实现 | 未测试 | 高 | 无仅音频后处理 |
| MED-005 | 视频剪辑/裁切 | android/app/src/main/java/com/videodl/app/ClipUi.kt | — | FFmpeg；Media Kit | 未实现 | 未测试 | 中 | 无剪辑 UI 与处理 |
| MED-006 | GIF 制作 | android/app/src/main/java/com/videodl/app/GifMaker.kt | — | FFmpeg | 未实现 | 未测试 | 低 | 无 GIF 面板与编码 |
| MED-007 | 字幕压制 | android/app/src/main/java/com/videodl/app/DanmakuBurner.kt | — | FFmpeg | 未实现 | 未测试 | 低 | 无字幕/弹幕烧录 |
| MED-008 | 复杂格式转换/转码 | android/app/src/main/java/com/videodl/app/Ffmpeg.kt | — | FFmpeg | 未实现 | 未测试 | 中 | 仅在原生接口不足时评估引入 |
| MED-009 | HDR/杜比视界处理 | android/app/src/main/java/com/videodl/app/DolbyVision.kt | — | Media Kit | 未实现 | 未测试 | 低 | showHdr 仅传参，无 HDR 后处理 |
| MED-010 | 弹幕 GL 渲染 | android/app/src/main/java/com/videodl/app/DanmakuGl.kt | — | OpenGL；ArkUI | 未实现 | 未测试 | 低 | 无弹幕渲染器 |
| MED-011 | 封面/头像裁剪编辑 | android/app/src/main/java/com/videodl/app/AvatarEditor.kt | — | Image Kit | 未实现 | 未测试 | 低 | 无裁剪/缩放界面 |
| MED-012 | 输出临时文件清理与失败恢复 | android/app/src/main/java/com/videodl/app/VideoJobs.kt | — | 文件系统；任务持久化 | 未实现 | 未测试 | 中 | 清理与恢复策略未建立 |
| MED-013 | 视频后处理管线（VideoJobs） | android/app/src/main/java/com/videodl/app/VideoJobs.kt | entry/src/main/ets/pages/Index.ets | AVMuxer；Python | 部分实现 | 历史模拟器冒烟：合流通过 | 高 | 音频提取/剪辑/GIF/压制等未接 |

## 系统、数据与其他原版功能

| ID | 模块 | 原版源码位置 | 鸿蒙实现位置 | 依赖 | 状态 | 测试 | 优先级 | 限制 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SYS-001 | 历史记录/设置持久化 | android/app/src/main/java/com/videodl/app/Storage.kt | entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：设置与历史读写 | 高 | 文本 JSON；缺迁移与损坏恢复 |
| SYS-002 | 任务列表持久化 tasks.json | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/stores/DownloadStore.ets；entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 2026-12-28 模拟器测试通过：旧任务迁移；新任务进度落盘；暂停状态跨重启保留；下载中强杀重启显示「已中断（应用重启）」并可重试续传完成 | 中 | 最多 100 条；旧记录补默认字段；跨进程暂停续传依赖重新解析原链接 |
| SYS-003 | Python 运行时打包与自动资源版本 | android/app/src/main/java/com/videodl/app/AppInit.kt | tools/repack_python_zip.sh；entry/src/main/ets/generated/PythonRev.ets；entry/src/main/ets/pages/Index.ets | Python zip；ArkTS | 模拟器验证通过 | 2026-12-28 模拟器验证通过：首次安装解压至 filesDir/python 并完成 CPython 初始化；强杀重启命中 .rev_py-5a873f056d6e，用户数据保留 | 高 | 后续升级旧资源清理需随版本回归 |
| SYS-004 | 统一下载任务模型/服务分层 | android/app/src/main/java/com/videodl/app/DownloadService.kt | entry/src/main/ets/models/DownloadTask.ets；entry/src/main/ets/stores/DownloadStore.ets；entry/src/main/ets/services/PythonBridge.ets；entry/src/main/ets/pages/Index.ets | ArkTS；Python；Go；系统下载 | 部分实现 | 2026-12-28 模拟器端到端验证：统一模型/store 驱动排队/解析/下载/合流/完成/暂停/取消/失败/重试；旧任务迁移正常 | 高 | 仅 Python 接入；调度逻辑仍在 Index.ets；Go/系统下载器与后台服务未接入 |
| SYS-005 | 暂停/恢复/断点续传/取消 | android/app/src/main/python/bridge_resume.py | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python resume；NAPI | 模拟器验证通过 | 2026-12-28 模拟器测试通过：下载中暂停→继续按已完成字节续传；强杀重启后暂停任务继续并从 12.1MB 续传完成；取消→重试从临时文件续传完成 | 高 | 单 worker；跨进程走重新解析+tag/index 匹配+同 outDir 复用临时文件；链接失效/选项变化/受限站点未全验 |
| SYS-006 | 断网恢复/链接过期/重试 | android/app/src/main/java/com/videodl/app/NetGuard.kt | entry/src/main/ets/pages/Index.ets；python/bridge.py | Python；Network Kit | 部分实现 | 2026-12-28 模拟器验证：失败/取消/中断后手动重试可重新解析并复用临时文件；取消与失败统一进入任务状态 | 高 | 断网自动暂停恢复、链接过期自动换源、自动重试策略未实现 |
| SYS-007 | 后台下载/长时任务/锁屏 | android/app/src/main/java/com/videodl/app/DownloadService.kt | — | Background Tasks Kit | 未实现 | 未测试 | 高 | 真机后台能力需真机验收 |
| SYS-008 | 下载通知/进度通知 | android/app/src/main/java/com/videodl/app/DownloadService.kt | — | Notification Kit | 未实现 | 未测试 | 中 | 无下载通知 |
| SYS-009 | 进程退出/重启后任务恢复 | android/app/src/main/java/com/videodl/app/DownloadRepo.kt | entry/src/main/ets/stores/DownloadStore.ets | 后台任务；持久化 | 部分实现 | 2026-12-28 模拟器验证：下载中强杀→重启标记已中断→手动重试复用原 outDir 临时文件续传完成；暂停任务重启后可继续 | 高 | 无后台长时任务/系统调度自动续跑；被杀瞬间下载停止，需用户打开应用重试 |
| SYS-010 | 保存目录/默认保存位置设置 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | DocumentViewPicker | 未实现 | 未测试 | 中 | 仅导出可用；目录选择缺失 |
| SYS-011 | 文件导出（DocumentViewPicker） | android/app/src/main/java/com/videodl/app/Cloud.kt | entry/src/main/ets/pages/Index.ets | Core File Kit | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：导出 | 高 | 仅单文件导出 |
| SYS-012 | 系统分享接收 | android/app/src/main/java/com/videodl/app/MainActivity.kt | entry/src/main/ets/entryability/EntryAbility.ets | Want；UIAbility | 模拟器验证通过 | 历史模拟器验证通过（上一轮记录）：文本链接分享 | 中 | 仅文本；无多文件/流式分享 |
| SYS-013 | 安全凭据存储 | android/app/src/main/java/com/videodl/app/SecureStore.kt | — | Harmony Keystore/HUKS | 未实现 | 未测试 | 高 | Cookie/凭据未使用安全存储 |
| SYS-014 | 网络代理设置 | android/app/src/main/java/com/videodl/app/NetGuard.kt | — | Python；Network Kit | 未实现 | 未测试 | 中 | 无代理配置 |
| SYS-015 | 流量节省/仅 Wi-Fi/电池优化 | android/app/src/main/java/com/videodl/app/SettingsUi.kt | — | Network Kit | 未实现 | 未测试 | 低 | 无计费网络限制与电池提示 |
| SYS-016 | 内核更新/重置 | android/app/src/main/java/com/videodl/app/CoreUpdateModel.kt | python/bridge.py | Python core_* | 未实现 | 未测试 | 中 | Python 侧方法未接 UI |
| SYS-017 | 应用版本与更新 | android/app/src/main/java/com/videodl/app/AppUpdate.kt | — | 应用市场；安装包 | 未实现 | 未测试 | 低 | 无更新检查与下载 |
| SYS-018 | 谷歌云盘备份上传 | android/app/src/main/java/com/videodl/app/Cloud.kt | — | Python；Google OAuth | 未实现 | 未测试 | 低 | 无云盘队列/登录；不改变本地下载路线 |
| SYS-019 | 原版 AI 助手等其他功能 | app/ai_assistant.py | — | Python | 未实现 | 未测试 | 低 | 未接原版 AI 助手入口 |
| SYS-020 | 崩溃日志/公告/反馈 | android/app/src/main/java/com/videodl/app/CrashLog.kt | — | 文件；网络 | 未实现 | 未测试 | 低 | 无崩溃日志与反馈 UI |
