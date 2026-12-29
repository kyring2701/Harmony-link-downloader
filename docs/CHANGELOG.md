# 更新日志

> 记录每次提交的时间（Asia/Shanghai）、修改的文件、实现的功能、对应子功能完成进度与项目总进度（以 [README 移植进度](../README.md#移植进度) / [porting_status.json](porting_status.json) 的权威统计为准）。
> 子功能完成进度描述该条目对应功能的完成度；总进度描述整个 Harmony-link-downloader 项目在当时的计划实现进度（同时可在括号注明全功能覆盖率/实测验证率）。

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
