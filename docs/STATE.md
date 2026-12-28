# STATE — 2026-12-28（本轮结束）

## 基线与环境
- 仓库 `/Users/jikaiyue/Documents/linkdown`，分支 `main`，起点 `5405fc6`；用户未跟踪的 `移植复盘.txt` 不动、不提交。
- macOS arm64 + DevEco Studio（SDK API 26、JBR、hvigor、ohpm、NDK）；`tools/check_env.sh` 通过；宿主默认无 Go（临时工具链在 `.build/toolchains/go-1.27.5`，不入库）。
- 模拟器 `127.0.0.1:5555`（HVD `mt`，HarmonyOS 7.0.0 / API 26）；`hdc list targets` 过滤 Offline。
- DSH 0.4.0-rc.1 profile `desktop`：官方 compaction-basic、tool-result-pruner、token-meter、session-stats、ui-trajectory 已加载；本轮未改 profile。

## 已完成并验证
- **P0 完成**：
  - DeepSeek 蓝主题：`base`/`dark` `ds_*` 颜色资源（Index 已去硬编码），设置「外观」跟随系统/浅色/深色并持久化，启动恢复；模拟器实测切换、强杀重启保持、首页“就绪”。
  - Python 自动打包：`tools/repack_python_zip.sh` 从 rawfile zip 确定性替换 `bridge.py`，自动生成 `PY_REV`（当前 `py-0395bab9137a`）；`build_hap.sh` 自动触发；仅重建 `filesDir/python`，不动用户数据。
  - 自动化：`tools/check_env.sh`、`build_hap.sh`、`build_quiet.sh`、`install_debug.sh`、`smoke_test.sh`、`test_bridge.py`（契约 13 项通过）、`check_parity.py`、`check_diff.sh`；`.build/logs/` 汇总日志不入库。
  - 项目记忆：`AGENTS.md`、`docs/{STATE,PARITY,CONTRACTS,BUILD,KNOWN_ISSUES}.md`、`docs/parity_inventory.json`（91 行：未实现 57 / 部分实现 17 / 已实现未测试 1 / 模拟器验证通过 16 / 真机 0）。
- **P1 完成项**：
  - `models/AppModels.ets`（共享 UI/桥接模型）、`services/PythonBridge.ets`（NAPI 封装）、`models/DownloadTask.ets`（10 状态/3 来源统一任务）、`stores/DownloadStore.ets`（tasks.json 持久化/迁移/100 条上限）；Index 不再直接 import `liblinkdown.so`。
  - 统一下载任务端到端：并发解析 + 串行下载队列（下载中点解析可入队，当前任务结束后自动开下一任务）；任务实时进度/状态刷新；暂停/继续、取消、取消排队、失败/取消/中断重试、删除、清空；进度约 1.5s 节流落盘。
  - 暂停/恢复：同进程走 `cancel(mode=pause)` + 重新下载同 key/outDir 续传；跨进程暂停或强杀后重试走 `reparse_url` 重新解析原链接、按 tag/index 选档、复用原 outDir 临时文件（实测 12.1MB 起续传完成）。
  - 模拟器实测：本地限速 HTTP mp4 解析/下载/暂停/继续/取消/重试、队列自动推进、强杀重启后任务保留（下载中任务标记「已中断（应用重启）」）并重试续传成功；旧任务记录迁移正常。
- **Go 引擎可行性**：已做最小实测并记录于 `docs/CONTRACTS.md` §7 / `KNOWN_ISSUES.md`。Go 1.27.5 c-shared 可交叉编出 AArch64 库，但应用内 `dlopen` 因 musl `initial-exec TLS resolves to dynamic definition` 失败；静态 Go 可执行可经 `hdc shell` 运行但应用沙箱 `execve` 报 `Permission denied (13)`。暂无 OHOS musl/TLS 兼容工具链，不重复相同路线。

## 当前产物
- 最新 HAP：`entry/build/default/outputs/default/entry-default-unsigned.hap`（约 28.96MB，模拟器可安装运行；未签名）。
- 模拟器端应用数据保留（含本轮合成测试任务/历史，仅设备沙箱）。

## 下一步（P1 剩余 → P2）
1. 将队列/恢复/业务调度从 `Index.ets`（约 3092 行）拆到 `services/DownloadService.ets` 等，补对应契约测试。
2. 验证/实现系统后台下载能力（request.agent/dataTransfer、长时任务、通知；模拟器受限则标记并继续）及后台锁屏真机验收清单。
3. Go 引擎待 OHOS musl 兼容 Go 工具链/TLS 方案；不重复已失败尝试；网盘功能按 Python/Go 边界评估。
4. P2：常用网盘、下载管理完善、登录/Cookie/安全凭据、批量下载、保存目录、默认清晰度、仅音频等按 `docs/PARITY.md` 推进。
