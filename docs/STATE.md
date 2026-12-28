# STATE — 2026-12-28（剩余网盘适配 + BT/磁力 + 稳定性加固）

## 环境与基线
- 仓库 `/Users/jikaiyue/Documents/linkdown`，分支 `main`，起点 `c05f458`；`移植复盘.txt` 为用户文件，保留且不提交；`entry/.cxx/` 构建缓存不入库。
- 模拟器 `127.0.0.1:5555`（API 26，ARM64，带窗口 GUI 运行）；构建 `tools/build_quiet.sh`，Go 增量构建 `tools/build_pan_engine.sh`，安装 `tools/install_debug.sh`；日志在 `.build/logs/`（不提交）。
- 模拟器 userdata 分区约 5.7GB，BT 会按文件大小预分配磁盘；禁止再下载数 GB 测试种子。若启动报 `00801007 剩余磁盘空间不足1GB`：结束 Emulator 进程 → 删除 `~/.Huawei/Emulator/deployed/mt/userdata.img.qcow2`、`cache.img.qcow2` → 清理 `hardware-qemu.ini` 中陈旧 `freedisk=` 行 → `Emulator -start mt`（带 GUI）冷启动约 40 秒，再 `tools/install_debug.sh`。
- 正式应用同进程双内核保持不变：`Index.ets → PythonBridge/DownloadService → liblinkdown.so → CPython 3.12.16 → python/bridge.py → 上游 android_bridge/app.core/yt-dlp`；`Index.ets → PanService/PanBridge → libpanbridge.so → libpanengine.so（原版 Go pan-engine，ohosnapi）`。原版 Go 业务包修改 0 行（仅 `pan/cmd/pan-engine/ohos_export.go` 桥接事件层 +54/-1）。

## 本轮已完成并验证（模拟器）
- **剩余网盘适配（复用同一登录/浏览器框架）**：
  - 扫码类：百度、夸克、123、PikPak 复用 Go 原版 `startQR/pollQR`（PikPak 按原版 link/link2 用 ArkWeb 打开授权页），统一二维码卡片展示与失效刷新；统一账号管理（状态/登录/退出/刷新账号/持久化由 Go `accounts.dat` 负责）。
  - 网页类：UC 用 ArkWeb 打开 `drive.uc.cn`（仅放行 uc.cn 域、隔离会话），按原版读取 `__pus/__puus` Cookie 后 `loginToken("uc", ...)`；迅雷用 ArkWeb 打开 `pan.xunlei.com`，检测登录态生成随机 profile 标识调用 `loginToken("xunlei", ...)`，Go 发出的 `xunleiWeb` 请求由隐藏 ArkWeb + `xunlei_web.js` 执行并 `xunleiWebReply` 回复（含 cancel/forget/超时/网络错误）。
  - 统一分享浏览器：提取码输入与错误提示（可重新输入/刷新）、分享打开、多层目录进入/返回上级/展开折叠、文件与文件夹多选/全选/取消全选、大小/总大小、批量 `addShareTasks`；百度/夸克/123/UC/迅雷/PikPak/Mega 共用组件，仅差异走 provider 配置。Go 引擎全部原版 10 个 Provider 编译注册不变。
  - 真实账号验证：详见本轮验收记录；模拟器重置后登录态从零开始，真实扫码/授权需用户参与，未验证项在 PARITY 中标明。
- **BT/磁力（复用原版 Go torrent Provider，未改协议/算法）**：
  - 首页识别 `magnet:`/`.torrent`/网盘域名；磁力经 Go `detect → openShare` 获取元数据并显示 11 项 Sintel 文件（名称/大小/总大小/目录展开折叠/单选/多选/全选）；加入统一任务队列后展示实时进度/速度/连接数/剩余时间，支持暂停/恢复/取消并清理、完整性校验（BT 分块哈希）、重启任务恢复、后台下载、完成后打开/导出。
  - 本地 `.torrent` 走系统文件选择器（DocumentViewPicker）读取并交给原版 Go 引擎（与磁力同一 `detect/openShare` 入口）；手动选择验证状态见 PARITY。
  - 实测：Sintel 官方种子（123.3MB/11 文件）满速完成下载并通过“BT 分块哈希”校验；限速/后台验证见下。
- **工程风险修复**：
  - Go 事件队列（`ohos_export.go`）：保留 `nativeMaxPendingLines=512` 合并阈值与 `nativeMaxDrainLines=256`；合并 progress 时按任务去重取最新，并放回第一条 progress 原位置，不越过其后产生的 `tasks` 终态快照；新增硬上限 `nativeHardPendingLines=16384`，超限仅淘汰最旧 progress → 其次 `addProgress/listProgress/cleanupWarning`，回复/终态/error/fatal/captcha/xunleiWeb 等关键事件永不丢弃；极端全关键事件积压记录日志并保留；`drain()` 余量复制到新 slice 释放已消费字符串。`PanService` 额外拒绝终态任务的迟到/旧进度覆盖。
  - AssetStore 密钥（`PanService.loadOrCreateKey/queryMasterKey`）：区分 AssetStore 有 32 字节密钥（使用）、密钥不存在（有旧沙箱 `account.key` 则校验并迁移到 AssetStore，保持旧账号可解密；无旧数据无账号才生成并保存）、暂时不可访问/已有账号但密钥缺失/已保存密钥长度异常（抛错停止初始化，绝不生成不同密钥覆盖）；迁移/写入失败仍沿用旧沙箱密钥约定；不打印密钥/账号。
  - 后台与冷启动：冷启动读取 Go `tasks.json` 摘要，仅存在 queued/running/paused 未完成任务时才按需启动 Go 引擎；已完成记录在打开任务页时由引擎同步展示；统一后台连续任务按 Python 活跃 + Go running/queued 共同判断，任一完成/取消只重新评估，不停止其他仍活跃的后台任务。
- **长时后台下载**：Sintel 官方种子 Sintel.mp4（123.3MB）设 256 KB/s，加入统一任务后按 Home 退后台；自 23:00:52 起持续后台 5 分钟，前台核验为 78.2 MB / 123.3 MB、213.5 KB/s、剩余 3 分 35 秒、22 连接、状态下载中（起跑时 1.8 MB，期间应用持续后台无交互），随后取消并删除任务与文件清理；现已恢复“不限速”。
- **本地 .torrent 手动验证**：系统文件选择器（浏览→我的手机→Download）选中 sintel.torrent 后，应用导入 `/data/storage/el2/base/haps/entry/files/torrents/import-…`，Go 引擎解析并展示 Sintel 11 项/123.3 MB；复用统一选择/下载/校验链路。
- **UI**：保持 DeepSeek 蓝主题与原版布局复用；网盘引擎卡片新增“下载限速（网盘/种子共用）”（不限速/256 KB/s/512 KB/s/1 MB/s/2 MB/s/5 MB/s/10 MB/s/20 MB/s，对应 `saveSettings.speedLimitKB`）。未做 UI 重绘、过渡动画、FFmpeg 高级功能；Telegram 保留原版依赖/注册/接口，用户要求暂缓，不开发/调研/测试。

## 当前产物与测试
- 最新 HAP：`entry/build/default/outputs/default/entry-default-unsigned.hap`（63,386,388 bytes，含 Go 事件队列修复与限速设置）；PY_REV 见 `entry/src/main/ets/generated/PythonRev.ets`。
- `python3 tools/check_parity.py` 通过（91 rows/6 groups）；`python3 tools/test_bridge.py` 18 checks pass；Go 引擎增量构建与 `tools/build_quiet.sh` 通过。
- Go 引擎经 `tools/build_pan_engine.sh` 增量构建通过（宿主 Go 单测未新增/未运行，事件队列修复以代码审阅+模拟器集成验证为准）。

## 下一步（真机/用户参与）
1. 真机验收（签名、锁屏/进程回收后台、网络切换、功耗、通知权限与通知可视化）。
2. 需要用户授权账号的验收：百度/夸克/123/UC/迅雷/PikPak 真实扫码或网页登录、失效退出、分享提取码、目录浏览与下载；模拟器网络无法直连的平台除外。
3. 本地 `.torrent` 系统文件选择器手动选择若未完成实测，用合法小种子补验。
4. 已知限制：Go 官方工具链停在 1.26.5-beta1；Python 自动另存 1MB 同步复制仍存在（手动导出已异步）；BT 无节点时等待元数据受超时与用户取消保护。
