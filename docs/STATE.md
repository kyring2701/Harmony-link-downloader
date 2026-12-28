# STATE — 2026-12-28（本轮）

## 环境与基线
- 仓库 `/Users/jikaiyue/Documents/linkdown`，分支 `main`，L6 起点 `f0bf3e5`；`移植复盘.txt` 为用户文件，保留且不提交。
- 模拟器 `127.0.0.1:5555`（HVD `mt`，API 26）；构建 `tools/build_quiet.sh`，安装 `tools/install_debug.sh 127.0.0.1:5555`；日志在 `.build/logs/`（不提交）。
- 运行时：`Index.ets → services/PythonBridge.ets + DownloadService.ets → liblinkdown.so → CPython 3.12.16 → python/bridge.py → 上游 android_bridge/app.core/yt-dlp`；合流用原生 AVMuxer/AVDemuxer；Go 引擎尚未接入正式应用（L5/L6 隔离验证见下，TLS/dlopen 与沙箱 execve 限制见 CONTRACTS §7）。

## 本轮已完成并验证
- **任务管理修复**：`DownloadStore.add` 超 100 条只淘汰可清理终态（不删活跃/暂停/排队/待恢复）；`markInterrupted` 保留 Queued 顺序、Paused 暂停、非终态可恢复；`tools/test_store.mjs`（54 assertions）通过。Python `parse` key 上限 64 释放最旧，`PythonBridge.pinKey/unpinKey` 保护活动/排队任务 key。
- **后台下载**：新增 `services/DownloadService.ets`（队列调度、事件处理、活动任务、DATA_TRANSFER 连续任务、通知、保存目录自动另存、导出文件）；`tools/build_quiet.sh` 与 `tools/install_debug.sh` 成功（HAP ~29.10MB）。模拟器实测：Home 后后台下载≥60s 字节持续增长（23.4→93.4MB、32.6→92.3MB），重进前台恢复进度并完成；通知授权弹窗、进度通知与完成通知、DATA_TRANSFER 系统通知验证通过；完成后系统任务通知释放。锁屏/进程回收/真机待验收。
- **常用视频功能**：默认清晰度、仅音频、默认音频质量、自定义保存目录（设置项/持久化/UI + 流水线接入）；多链接批量解析（模拟器 2/2 成功）；合集多选/全选批量加入现有队列；任务页全部暂停/继续；已完成文件系统打开、分享面板、导出（`Download/big.mp4`，提示“已导出：big.mp4”）。
- **分享文本/多链接提取**：复用上游 `app.core.links`（`extract_urls`/`unwrap_links`/`no_link_reason`），`python/bridge.py` 统一提取（`extract_links`、parse/reparse 入口），`PythonBridge.extractLinks` + `Index.submitInput` 统一所有入口（手动输入/粘贴按钮/系统分享冷热启动/历史重解析/失败重试/批量/合集）。根因：手动/粘贴/历史把整段分享文案原样传给下游，上游解析只认 URL；系统分享旧正则丢 URL 尾字符。修复：保留 URL 参数/编码/片段，仅修剪尾部中文标点/空白；识别不到给出中文提示；`PasteButton` 安全控件解决 API 26 `READ_PASTEBOARD` 权限（system_basic 普通按钮不可用）。离线 20 例通过；模拟器原文分享文本、纯链接、粘贴按钮、冷热分享解析一致；B站原始文本解析到 BV 链接并成功得到视频结果（非下载）。
- **主题**：DeepSeek 蓝浅/深色已在模拟器验证，深色持久化重启正常；`themeMode` 当前继承设备保存值。
- **Go 内核 L5（隔离实验，正式应用未改）**：`experiments/ohos-go-probe` 用 `star4277/ohos-go` `v1.26.5-beta1`（commit `19667c7abfc332f848b5bd1f293e4aeb0e9991a9`，BSD-3-Clause）编译的最小 `c-shared` 库，在模拟器 `com.example.goohosverify` HAP 进程内经 NAPI 实际加载并调用；字符串传递/释放、重复调用、4 个 C++ 线程、8 个 goroutine、HTTPS 200、应用沙箱文件读写通过，逐字节复用原版 `pan/internal/share/{detect,share}.go`（`PROBE_RESULT=PASS`）。
- **Go 内核 L6（原版 pan-engine 真实复用，模拟器验证通过，正式应用未改）**：`experiments/ohos-pan-l6` 保持同一 OHOS Go 1.26.5 工具链，隔离副本生成 vendor 并仅降低副本 go 指令元数据后编译原版 `./cmd/pan-engine`（`internal/provider/...` 等全部包 rc=0，10 个注册 provider 均编译/注册）。新增 `pan/cmd/pan-engine/ohos_export.go` 复用原版 command server/methods/bridge/JSON 协议与事件，经 NAPI `init/invoke/pollEvents/shutdown` 在 `com.example.panohosl6` HAP 进程内运行。真实公开 Mega 链接：detect/openShare/listDir 返回 6,423,678 字节文件，原版下载引擎进度 318 次，pause 后稳定（downloaded=181248、部分文件存在），resume 继续，completed 后 `verified=Mega MAC`、`.pandl` 清理、SHA-256 `bd4eff...7acd` 与主机基准一致；第二任务 removeMany(deleteFile=true) 返回 partial deleted 且临时/最终文件均清理。**限制**：同一工具链未升级到 Go 1.27；其他需登录 provider（baidu/pan123/pikpak/quark/uc/xunlei）、Telegram（缺凭据）和 torrent（未做真实 swarm/DHT）仅编译/注册，未逐项真机/网络验证；仅模拟器、未接入正式应用。脚本 `experiments/ohos-pan-l6/scripts/{build,run_emulator_l6,setup_toolchain}.sh`，详见该目录 README。

## 当前产物与测试
- 最新 HAP：`entry/build/default/outputs/default/entry-default-unsigned.hap`；PY_REV `py-91032a6025ca`。
- `python3 tools/test_bridge.py` → 18 checks pass；`python3 tools/test_link_extract.py` → 20 cases pass；`node tools/test_store.mjs` → 54 assertions pass；`python3 tools/check_parity.py` 通过。
- 模拟器设备内测试任务（big 完成任务、Big Buck Bunny 等）与导出文件仅在设备沙箱；设置恢复为 `defaultRes=0/audioOnly=false/audioQuality=best/wantSubs=true`。

## 下一步
1. 文档/README 同步提交；真机验收（签名、后台长时/锁屏、进程回收、真实登录/分享、后台大文件/多任务/网络切换、功耗）。
2. 剩余 P2-P4：L6 已验证原版 Go `pan-engine` Mega 真实链路；后续再做正式应用接入设计与开关、其他网盘登录/Cookie/凭据验证、Telegram/BT 真实传输验证及 Go/系统下载器接入评估；直播/弹幕/图库/小说/Pixiv、FFmpeg 高级媒体处理、原版完整 UI/字号/图标与动效（本轮仅记录动画待办：页面/抽屉/底部面板/对话框/卡片增删/进度平滑/按钮反馈/主题切换/返回手势过渡，未开发）。
3. 已知限制：多链接批量解析为解析全部并加入当前队列（非并行 worker）；默认保存目录/真实视频选档未逐档回归；`exportPath` 暂未落盘。
