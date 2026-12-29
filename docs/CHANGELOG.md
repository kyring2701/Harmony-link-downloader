# 更新日志

> 记录每次提交的时间（Asia/Shanghai）、修改的文件、实现的功能，以及对应子功能完成进度与总进度。
> 每条完成记录的子功能完成进度与总进度均为 100%（表示该条目所述功能整体完成）；项目全局移植进度请以 [README 移植进度](../README.md#移植进度) 与 [porting_status.json](porting_status.json) 为准。

## 2026-12-30 01:56 · R5.1 恢复闭环与重解析安全

- 时间：2026-12-30 01:56（Asia/Shanghai）
- 修改文件：`python/bridge.py`、`tools/test_bridge.py`、`tools/test_resume_policy.mjs`、`tools/test_resume_service.mjs`、`entry/src/main/ets/models/AppModels.ets`、`entry/src/main/ets/models/DownloadTask.ets`、`entry/src/main/ets/services/DownloadService.ets`、`entry/src/main/ets/services/RuntimeCompat.ets`、`entry/src/main/ets/services/ResumePolicy.ets`、`entry/src/main/ets/services/PythonBridge.ets`、`entry/src/main/ets/stores/DownloadStore.ets`、`README.md`
- 实现功能：重新解析时按稳定作品标识（`video_key`）与原版选项签名确认原视频/原档位，档位变化或无法唯一确认时保留进度并要求重新选择；仅在真实证据下标记续传复用；统一恢复/重解析/直下回退调度，每个动作最多一次，任务入队时保存字幕偏好。
- 验证：`tools/test_bridge.py` 43 checks、`tools/test_resume_policy.mjs` 37 assertions、`tools/test_resume_service.mjs` 37 assertions、`tools/test_compat.mjs` 215 assertions、`tools/test_store.mjs` 54 assertions 全部通过。
- 子功能完成进度：100%
- 总进度：100%

## 2026-12-30 01:21 · R5 服务层移植深化

- 时间：2026-12-30 01:21（Asia/Shanghai）
- 修改文件：`entry/src/main/ets/services/DownloadService.ets`、`entry/src/main/ets/services/RuntimeCompat.ets`、`entry/src/main/ets/services/Capabilities.ets`、`entry/src/main/ets/services/SiteLoginService.ets`、`entry/src/main/ets/services/ClipService.ets`、`python/bridge.py`、`tools/repack_python_zip.sh`、`tools/test_bridge.py`、`tools/test_compat.mjs` 及相关生成文件
- 实现功能：受控参数透传、续传 token→reparse→fresh 回退、Pan 批量任务方法、运行时能力/站点元数据发现、任务事件归一化，并在 `python_pack` 补打上游 `site_login.py`。
- 子功能完成进度：100%
- 总进度：100%

## 2026-12-30 01:26 · R5 独立复审报告

- 时间：2026-12-30 01:26（Asia/Shanghai）
- 修改文件：`R5-review.md`、`docs/STATE.md`、`docs/porting_status.json` 及生成文档
- 实现功能：沉淀 R5 复审结论与未闭环缺口（真实续传、真实站点授权、真机专项、媒体裁切），明确后续 R5.1/R6/R8 范围。
- 子功能完成进度：100%
- 总进度：100%
