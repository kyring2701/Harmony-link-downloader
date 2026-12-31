# 更新日志

[下载版本](https://github.com/kyring2701/Harmony-link-downloader/releases) · [已知问题](BUGS.md) · [发布规范](RELEASING.md)

## 未发布

## [v0.8.0-r8.3](https://github.com/kyring2701/Harmony-link-downloader/releases/tag/v0.8.0-r8.3) · 2026-12-31

> 预发布，R8.3 开发轮。未签名 ARM64 包；模拟器仅完成覆盖安装与冷启动验证，限速控件、Tracker 管理与并发总限速尚未实测，详见发布说明与 `docs/R8.3-Full-Review.md`。

### 新增
- 下载设置新增全局限速滑块（0–20480 KB/s，步进 64）、数值输入、KB/s 与 MB/s 单位切换、“不限速”按钮和即时生效提示，保存后立即下发 Python 与 Go 引擎。
- BT / 磁力任务新增按任务 Tracker 管理：多行导入、去空白与去重、仅保留 udp/http/https、上限 100、逐项删除、数量与运行状态提示；保存后对运行中种子热更新并随任务持久化，私有种子不注入公开 Tracker。

### 修复
- 修复双引擎并发时总限速 1 KB/s 被拆成 Go=0（不限速）的问题，自定义非零限速最小为 2 KB/s。
- 修复续传服务测试遗漏 TaskLifecycle 依赖的问题。
- 应用 R8.3 候选补丁：网盘/BT 移除记录误删文件、图集误合流、任务生命周期、网络策略、解析污染、文件菜单等 H01–H30 候选修改（详见 `docs/BUGS.md` 与 `docs/STATE.md`）。

### 改进
- 改进 README 的进度展示，修正下载入口，补充用户反馈表和发布模板。

## [v0.8.0-r8.2](https://github.com/kyring2701/Harmony-link-downloader/releases/tag/v0.8.0-r8.2) · 2026-12-31

> 预发布。网盘和 BT 的“移除记录”有误删文件风险，请先另存副本。

- **新增** 8 种强调色与外观预览。
- **修复** 直链中断后反复重试、切页导致任务误报失败、视频任务进度不刷新、部分失败任务无法移除及重复扩展名。
- **验证** 模拟器覆盖本地 HTTP 直链和 Range 续传。50 项导航中有 10 项具备独立证据。
- **已知问题** Wi-Fi 识别、网盘解析跳页、网页登录、文件菜单和部分控件配色仍需处理。[查看审查报告](R8.2-Full-Review.md)

<details>
<summary>查看历史开发记录与原始测试说明</summary>

## 2026-12-31 01:45 · R8.2 FULL（下载/任务修复、主题强调色与本地回归）

- 时间：2026-12-30 23:44 – 2026-12-31 01:45（Asia/Shanghai；模拟器环境 127.0.0.1:5555，非真机）。
- 修复（P0）：下载中切换页面/进入任务页被 `onPageChanged → loadTasks → markInterrupted` 误标失败；失败/暂停任务被活动任务保护或陈旧 TaskRow 对象阻塞无法移除；服务器忽略 Range 且中途断流时 `bridge_download` 重试预算被递增回调清零导致无限重试与伪进度；完成/失败后删除记录重启不复活，只删记录不删已完成文件。
- 修复（P1/P2）：稳定 key 下任务进度不刷新（`TaskRow` + `@ObjectLink`）；首页输入区过高及解析成功后不收起；解析结果被输入法/导航遮挡；直链重复扩展名 `.mp4.mp4`；OLED 设置不生效/与深色相同；8 个主题强调色（默认 DeepSeek 深蓝）覆盖导航/按钮/进度/开关/链接/选择态，重启持久化；导航与操作图标随主题着色、统一线性资源；外观页真实界面预览与白勾选中态。
- 改动：`patches/0004-bridge-download.patch`（唯一受控补丁，12 轮/180s 瞬态预算 + 重复扩展名收敛）、`tools/upstream.py` 多补丁按目标串行回放、`tools/notices.py`/`release_check.py` Python 3.9 宿主兼容；UI 改动见 `entry/src/main/ets/{pages/Index.ets,pages/r8/*,components/**,utils/Theme.ets,models/AppModels.ets,services/TaskLifecycle.ets}` 与 base/dark 主题 SVG。
- 验证：最终未签名 ARM64 HAP 70,135,697 bytes，SHA-256 `6ac8ef9e6012a48cc006fb243b84eb89ada34d6d6fd80ebfa85ade58cc44b680`；`upstream.py verify --hap` OK；`test_upstream.py` 26/26；`test_r82_retry.py` 1/1；`test_r82_filename.py` 4/4；`test_task_lifecycle.mjs` 44 assertions；本地 HTTP 矩阵 10 类（5 成功大小/SHA-256 全匹配；404/403/429/500/503 正确报错且不建任务）；暂停 1,742,848 bytes → 真实 HTTP 206 Range 续传 → 2,097,152 bytes 且 SHA-256 匹配；主题 11/11（深色/OLED 像素差异、8 色切换、重启/恢复默认）；343 步混合导航压力 49 轮存活且 UI 正常。
- 未完成：页面级可中断侧滑返回/回弹、底部面板拖拽、原生玻璃模糊与材质透射、减少动态效果/玻璃偏好、录屏与连续关键帧、FPS/冷热启动首帧性能、300+ 全功能混合交互、网盘/BT/登录、文件/播放器/图集、真实 B 站及清晰度/选集/仅音频在最终 HAP 回归；50 项导航仅 10 项有独立证据；`Index.ets` 未拆解；`test_consistency.py` 在 Python 3.9.6 宿主仍余 10 个环境错误（9×上游 PEP 701 f-string + 缺 yt-dlp）。详见 `docs/R8.2-Full-Review.md`。

## 2026-12-30 23:05 · R8.1 UI DESIGN OVERHAUL（商业级界面重构）

- 时间：2026-12-30 23:05（Asia/Shanghai）
- 修改文件：`entry/src/main/ets/components/navigation/{BottomNav,MiniTaskBar}.ets`、`entry/src/main/ets/components/ui/{Controls,Icon,SettingsWidgets,TaskCard,VideoCard}.ets`、`entry/src/main/ets/design/Tokens.ets`、`entry/src/main/ets/pages/Index.ets`、`entry/src/main/ets/pages/r8/{HomePage,TasksPage,FilesPage,SettingsPage}.ets`、base/dark `color.json`、4 个 `*_active.svg`、`docs/STATE.md`。
- 设计：四入口悬浮胶囊导航（品牌蓝选中线稿 + 跟手拖拽指示器）；下载首页单一输入面/三快捷入口/真实解析结果；任务页连续列表 + 轻量状态筛选 + 长按多选；文件页真实本地文件连续列表 + 分类/搜索/长按多选 + 底部操作面板 + 临时文件过滤；我的页四分组设置并显示当前值；网盘旧页去除嵌套小卡/emoji/长说明；播放器与图集/合集统一深色覆盖层及 Checkbox。
- 交互修复：保留解析输入；新增清晰度底部选择面板并接通选择/返回；MiniTaskBar 避免遮挡首页下载按钮（文件/我的显示，首页以导航任务点提示）；危险删除二次确认区分记录与本地文件。
- 验证：模拟器实拍首页/任务/文件/我的（浅色、深色、OLED、大字号）、清晰度面板、文件操作面板、删除确认、播放器、网盘、任务详情；真实 B 站视频 360P/1080P 下载完成与文件落盘；35 项导航矩阵 21 通过/14 未执行；静态与契约测试、`test_bridge.py` 43、resume policy 37、resume service 43、store 54、r6 20 通过；`test_consistency` 1 项环境依赖错误；冷启动 1.70–1.77s、热启动 0.76s、空闲 RSS 351 MB、CPU 采样 1.9%。
- 构建：未签名 ARM64 HAP 69,980,720 bytes，SHA-256 `3f88e98103dfeacd9c2203c6bbc86d66368e085e837ccd68d178fa6b892ce492`；`upstream.py verify --hap` 通过。
- 未完成：`Index.ets` 8760 行（较 R8 8610 未降）；任务详情/部分复杂覆盖层沿用旧卡片风格；Range 中断重启续传、网络切换、横竖屏、真实帧时间/掉帧未完成，详见桌面审查包。

> 记录每次提交的时间（Asia/Shanghai）、修改的文件、实现的功能、对应子功能完成进度与项目总进度（以 [README 移植进度](../README.md#移植进度) / [porting_status.json](porting_status.json) 的权威统计为准）。
> 子功能完成进度描述该条目对应功能的完成度；总进度描述整个 Harmony-link-downloader 项目在当时的计划实现进度（同时可在括号注明全功能覆盖率/实测验证率）。

## 2026-12-30 02:10 · R8 视觉、字号/对比度与无障碍增量

- 时间：2026-12-30 02:10（Asia/Shanghai）
- 修改文件：`entry/src/main/ets/pages/Index.ets`、`entry/src/main/resources/base/element/color.json`、`tools/check_theme_contrast.py`、`docs/porting_status.json`、`docs/STATE.md`、`README.md`（自动生成）
- 实现功能：结果/任务页操作区改 Flex 换行避免窄屏挤压；任务标题/状态省略显示；进度条、图集图片增加无障碍文案；设置页开关标签左对齐，说明与仅 Wi-Fi/省流量严格阻断一致；帮助页与旧版移植提示更新；新增 68 组主题对比度 WCAG AA 校验并修正 base 选中背景。
- 验证：`test_bridge.py` 43 checks、`test_r6_features.mjs` 20、`test_resume_service.mjs` 43、`test_resume_policy.mjs` 37、`test_compat.mjs` 215、`test_store.mjs` 54 assertions 全通过；`check_theme_contrast.py` 68 组 AA 通过（base 最低 4.51:1，dark 最低 4.88:1）；`check_parity.py`、`update_progress.py --check`、`upstream.py verify --hap` 通过；HAP 构建并通过模拟器覆盖安装与首页/抽屉/设置页实拍；未重跑真实下载/解析/播放回归，未拍深色/OLED。
- 子功能完成进度：UI-014 部分实现（全局视觉增量修正；未完整验证）
- 总进度：60.1%（项目计划实现进度；全功能覆盖率 58.6%，实测完整验证 32.3%，截至 2026-12-30 02:10 台账 — UI-014 记部分实现，未完整验证）

## 2026-12-30 01:59 · R6 流量策略、字号与图集选图

- 时间：2026-12-30 01:59（Asia/Shanghai）
- 修改文件：`entry/src/main/ets/models/AppModels.ets`、`entry/src/main/ets/models/DownloadTask.ets`、`entry/src/main/ets/services/NetworkPolicy.ets`、`entry/src/main/ets/services/RuntimeCompat.ets`、`entry/src/main/ets/services/PythonBridge.ets`、`entry/src/main/ets/services/DownloadService.ets`、`entry/src/main/ets/stores/DownloadStore.ets`、`entry/src/main/ets/utils/Appearance.ets`、`entry/src/main/ets/utils/Theme.ets`、`entry/src/main/ets/pages/Index.ets`、`entry/src/main/resources/base/element/color.json`、`entry/src/main/resources/dark/element/color.json`、`tools/test_r6_features.mjs`、`tools/test_resume_service.mjs`、`docs/CHANGELOG.md`、`docs/porting_status.json`
- 实现功能：设置页新增仅 Wi-Fi 下载与省流量模式（Network Kit 网络快照、蜂窝/未知网络阻断与提示、网盘批量任务自动暂停、恢复 Wi-Fi 后自动 pump 并继续拦截违规队列）；新增四档字号（0.9/1.0/1.15/1.3）与 OLED 纯黑配色；解析归一化保留 `vd_gallery`，视频卡片新增图集预览/多选/全选，选图随任务持久化并透传给 Python 下载器。
- 验证：`tools/test_r6_features.mjs` 20 assertions、`tools/test_resume_service.mjs` 43 assertions、`tools/test_resume_policy.mjs` 37 assertions、`tools/test_compat.mjs` 215 assertions、`tools/test_store.mjs` 54 assertions、`tools/test_bridge.py` 43 checks 全部通过；`tools/build_quiet.sh` 构建通过。未做模拟器/真机真实网络切换验证。
- 子功能完成进度：SYS-015 60%、UI-008 50%、VID-017 60%
- 总进度：59.6%（项目计划实现进度；全功能覆盖率 58.1%，实测完整验证 32.3%，截至 2026-12-30 01:59 台账）

## 2026-12-30 01:56 · R5.1 恢复闭环与重解析安全

- 时间：2026-12-30 01:56（Asia/Shanghai）
- 修改文件：`python/bridge.py`、`tools/test_bridge.py`、`tools/test_resume_policy.mjs`、`tools/test_resume_service.mjs`、`entry/src/main/ets/models/AppModels.ets`、`entry/src/main/ets/models/DownloadTask.ets`、`entry/src/main/ets/services/DownloadService.ets`、`entry/src/main/ets/services/RuntimeCompat.ets`、`entry/src/main/ets/services/ResumePolicy.ets`、`entry/src/main/ets/services/PythonBridge.ets`、`entry/src/main/ets/stores/DownloadStore.ets`、`README.md`
- 实现功能：重新解析时按稳定作品标识（`video_key`）与原版选项签名确认原视频/原档位，档位变化或无法唯一确认时保留进度并要求重新选择；仅在真实证据下标记续传复用；统一恢复/重解析/直下回退调度，每个动作最多一次，任务入队时保存字幕偏好。
- 验证：`tools/test_bridge.py` 43 checks、`tools/test_resume_policy.mjs` 37 assertions、`tools/test_resume_service.mjs` 37 assertions、`tools/test_compat.mjs` 215 assertions、`tools/test_store.mjs` 54 assertions 全部通过。
- 子功能完成进度：100%
- 总进度：57.9%（项目计划实现进度；全功能覆盖率 56.5%，实测完整验证 32.3%，截至 2026-12-30 01:56 台账）

## 2026-12-30 01:21 · R5 服务层移植深化

- 时间：2026-12-30 01:21（Asia/Shanghai）
- 修改文件：`entry/src/main/ets/services/DownloadService.ets`、`entry/src/main/ets/services/RuntimeCompat.ets`、`entry/src/main/ets/services/Capabilities.ets`、`entry/src/main/ets/services/SiteLoginService.ets`、`entry/src/main/ets/services/ClipService.ets`、`python/bridge.py`、`tools/repack_python_zip.sh`、`tools/test_bridge.py`、`tools/test_compat.mjs` 及相关生成文件
- 实现功能：受控参数透传、续传 token→reparse→fresh 回退、Pan 批量任务方法、运行时能力/站点元数据发现、任务事件归一化，并在 `python_pack` 补打上游 `site_login.py`。
- 子功能完成进度：100%
- 总进度：57.9%（项目计划实现进度；全功能覆盖率 56.5%，实测完整验证 32.3%，截至 2026-12-30 01:56 台账）

## 2026-12-30 01:26 · R5 独立复审报告

- 时间：2026-12-30 01:26（Asia/Shanghai）
- 修改文件：`R5-review.md`、`docs/STATE.md`、`docs/porting_status.json` 及生成文档
- 实现功能：沉淀 R5 复审结论与未闭环缺口（真实续传、真实站点授权、真机专项、媒体裁切），明确后续 R5.1/R6/R8 范围。
- 子功能完成进度：100%
- 总进度：57.9%（项目计划实现进度；全功能覆盖率 56.5%，实测完整验证 32.3%，截至 2026-12-30 01:56 台账）

</details>
