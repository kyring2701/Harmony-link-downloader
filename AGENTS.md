# AGENTS.md — Harmony-link-downloader

## 项目与路线
HarmonyOS NEXT 原生移植（ArkUI/ArkTS + C++ NAPI），目标是完整对齐原版而非 MVP。
稳定路线：`Index.ets → liblinkdown.so（init/invoke/remux）→ 内嵌 CPython 3.12.16 → python/bridge.py → 上游 android_bridge/app.core/yt-dlp`；无损合流用原生 AVMuxer/AVDemuxer，Go 网盘引擎经 `libpanbridge.so → libpanengine.so` 进程内加载，媒体处理经 `libffmpegwrap.so → libffmpegcore.so`（FFmpeg 7.1.1 + LAME）进程内调用。
不要：用 ArkTS 重写 yt-dlp、替换或删除已验证的运行时/原生库、用 FFmpeg 重做已可用的无损合流、假设 Linux ARM64 Go 二进制可直接跑鸿蒙、擅自改为远程服务器下载。

## 开始工作
1. 先读本文件与 `docs/STATE.md`；其余文档只按模块读取，禁止全量加载。
2. 基线自检：`python3 tools/check_parity.py`、`tools/build_quiet.sh`（日志在 `.build/logs`）、`python3 tools/test_bridge.py`。设备烟测：`tools/smoke_test.sh`（exit 2 = 无在线设备，不是代码失败）。
3. 改完独立模块即更新 `docs/STATE.md`；功能状态只能依据真实证据更新到唯一权威源 `docs/porting_status.json`（`docs/PARITY.md` 已改为生成物）。

## 进度数据与 README（单源）
- 功能状态、计划范围、阻塞与验证证据只维护 `docs/porting_status.json`；禁止手改 `docs/PARITY.md`、`README.md` 的 `STATS`/`FEATURES` 生成区块与 `docs/assets/*.svg`。
- 详细功能表自动生成到 `docs/FEATURES.md`，README 仅保留概要和进度；详细历史保存在 `docs/PROJECT_DETAILS.md`。修改后运行 `python3 tools/update_progress.py` 重新生成，并运行 `python3 tools/update_progress.py --check` 与 `python3 tools/check_parity.py`。实现状态与验证状态分开记账，部分验证不计入实际验证通过率分子；公式与状态枚举以 JSON 内 `formulas`/`status_legend` 为准。
- README 修改必须保留 `<!-- STATS:START -->`、`<!-- STATS:END -->`、`<!-- FEATURES:START -->`、`<!-- FEATURES:END -->` 四个标记且各仅一个；发布资产不得提交 HAP 到 Git，只在 GitHub Release 上传并附校验和。

## 硬约束
- 不改写 Git 历史、不强推、不覆盖用户未提交文件（如 `移植复盘.txt`）；日志/HAP/缓存/签名/凭据不提交；保留许可证与第三方声明。
- 运行时/用户数据：只替换 `filesDir/python`，绝不清理 `filesDir` 根部的设置、历史、任务、凭据、下载文件。`bridge.py` 由 `tools/repack_python_zip.sh` 确定性打包进 rawfile zip，`PY_REV` 自动生成在 `entry/src/main/ets/generated/PythonRev.ets`，禁止硬编码或依赖 `/tmp/ohos_py_stage`。
- 主题只使用 `base` 与 `dark` 的 `ds_*` 颜色资源，保持 DeepSeek 蓝、语义色与第三方品牌色；不做无关重设计。
- 验证诚实：状态枚举为 未实现/部分实现/已实现未测试/模拟器验证通过/真机验证通过/平台限制/外部环境阻塞。空 UI 不算实现，模拟器通过不等于真机通过。

## Token 与成本
先 grep/符号定位再按需读区间；不读二进制、构建产物、完整依赖/日志/大 JSON；大输出落 `.build/logs`，只回摘要；不默认派生子代理重读仓库；不做无新证据的重复尝试。

## 版本与审查
更新用户日志、上传日志或发布前先读 docs/RELEASING.md。用户变化写入 docs/CHANGELOG.md，工程证据写入 docs/STATE.md，发布正文复制 docs/RELEASE_TEMPLATE.md 并填入实际数据。检查 docs/BUGS.md 的文件与流量风险，未实测项不标通过。保留既有发布记录，不自动公开发布。
