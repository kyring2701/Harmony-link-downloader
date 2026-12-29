# Harmony-link-downloader R5 交付与复审报告

> 面向独立代码审查者。所有结论区分本地实测、模拟器实测、未验证与外部阻塞；本轮停止于 R5，不进入 R6。

## 版本与范围

- 仓库：https://github.com/kyring2701/Harmony-link-downloader
- 分支：`main`；开工 HEAD：`c0866741ceb81b09568667e8f5501499211774a1`（审计参考基线）；本轮代码提交：`6b1582ba9c6764721880321657f98ace71cff9e2`（`feat(r5): deepen service porting and runtime metadata discovery`，32 个文件）。报告另以文档提交保存，提交号见最终回复。
- Compare：https://github.com/kyring2701/Harmony-link-downloader/compare/c086674...6b1582b
- 上游锁：`upstream.lock.json` 基线 `a5bdd54ce74774f7bcad5afd86db3117f0cf4d49`，既有 3 个受控补丁未新增、未删改；本轮上游业务源码修改 0 行。范围：A–E 95 项在 R5 范围内，F 6 项沿用暂缓（清单总 101 项，统一编号与进度见 `docs/FEATURES.md`、`docs/API_INVENTORY.md`、`docs/porting_status.json`）。
- 工作树剩余：预先存在且未纳入提交的未跟踪文件 `docs/AUDIT_2026-12-30.md`、`移植复盘.txt` 保持不变；`entry/.cxx` 跟踪文件已恢复 HEAD，未跟踪 CMake 缓存已从该目录清理，构建产物/日志/HAP/签名均未提交。本地证据：`.build/logs/r5_final_tests.log`、`.build/logs/r5_regress.log`、`.build/logs/smoke_r5.log`、`.build/logs/hvigor-latest.log`、`.build/logs/r5_push.log`、`.build/r5_layout.json`、`.build/r5_settings3.json`、`.build/r5_login_cards.png`。
- Actions：运行 [52573874804](https://github.com/kyring2701/Harmony-link-downloader/actions/runs/52573874804)（workflow「检查」），对应提交 `6b1582b`；报告生成时状态为 `in_progress/queued`（结论以最终回复与运行页为准）。该仓库 CI 运行上游 `tools/release_check.py` 的 Windows/Linux/Android/Go 检查，**不构建 ArkTS/鸿蒙 HAP**；鸿蒙侧只由下列本地构建、测试与模拟器证据覆盖。

## 工程判断

本轮把后续页面可消费的共享能力集中到服务层，未重写 R1–R4 成果、未改 UI 视觉、未升级上游：

- **直接复用原版（原样调用）**：`android_bridge.py` → `bridge_parse.parse`/`bridge_download.download`/`bridge_resume.video_resume_token,video_resume`/`bridge_clip.clip_*`/`bridge_login.*`/`bridge_history.*` 等上游函数；`app/site_login.py` 只读取 `SITES/status()` 元数据（不移植执行代码）；Go `pan-engine`/`manager.go` 原样；原生 AVMuxer/MediaService 路径未改。
- **轻量适配**：`python/bridge.py` 增加通用参数校验（`PARSE_ARGS`/`DOWNLOAD_ARGS`/`RESUME_ARGS`/`RESUME_TOKEN_ARGS`/`CLIP_*`）、受控 worker 与 RPC 顶层转发；`PythonBridge.ets` 透传到现有 NAPI `linkdown.invoke`；`PanService.ets` 薄包装 Go 方法并归一化返回值。
- **鸿蒙本地实现（保留理由/差异/回退）**：`RuntimeCompat.ets`/`TaskCompat.ets` 的跨引擎字段归一化与任务边界统一（保留旧字段别名、未知字段保留、旧任务缺 token 时回退重解析）；`ClipService.ets` 的流选择、2 MiB 分块读取、错误 JSON 与整段回退、`processRange` 契约（尚未接真实 MediaKit 裁切/UI）；`SiteLoginService.ets` 保留编译期站点快照作为运行时元数据不可用时的回退。回退方式：`resetRuntimeMetadata()`/`Capabilities.resetRuntime()` 恢复内置快照；`resumeMode` 显式区分 `fresh/resuming/resumed/reparse`；代码可整体 revert 提交 `6b1582b`（无破坏性迁移，`DownloadStore` 兼容旧 schema）。
- **替换的旧逻辑**：playlet/private_pick 由固定空值改为按请求可选透传；SiteLoginService 固定站点列表改为优先 `runtime_caps/login_sites` 动态元数据并保留内置回退；DownloadService 恢复优先 token→重解析 URL→fresh。行为差异仅在新增字段与恢复标记，旧调用参数仍可用。
- **受控补丁清单**（均沿用既有，无新增）：`fastdl-ohos-speed-limit`（目标 `app/fastdl.py`，基线 `a5bdd54ce747`，原因/测试/移除条件见锁文件与对应 `.patch`）；`pan-engine-ohos-speed-limit`（`pan/cmd/pan-engine/main.go`）；`queue-ohos-speed-limit`（`pan/internal/queue/manager.go`）。
- **需上游修正的精确缺口**：上游共享树存在 `app/site_login.py`，但上游 Android `build.gradle.kts` 的同步 Python include 列表未包含它，导致首次打包后模拟器日志 `login_sites=0 source=builtin`。本轮替代方案：`tools/python_pack.py:257-265` 原样补入该文件（非上游补丁、不改 Gradle/上游源码，校验 symlink 和 Python 3.12 语法，缺文件时安全跳过）；移除条件：上游同步清单纳入 `app/site_login.py` 后删除该补打包块。该缺口已加入 `test_bridge.py` 的 zip 内字节一致性断言。

## 复用明细

> 路径相对仓库根；行号为提交 `6b1582b` 的最终行号。未列出的 R1–R4 既有链路仍以 `docs/API_INVENTORY.md` 为准；本表只列本轮新增/变更及需要明确边界的关联项。状态不以“有方法/有白名单”等同页面实测。

| 关联 ID | 原版符号与位置 | 桥/服务方法与生产调用者（相对路径:行） | 测试与结果 | 状态/未完成原因 |
|---|---|---|---|---|
| VID-018, VID-019, SYS-004 | `bridge_parse.parse` (`android/app/src/main/python/bridge_parse.py:24`)、`bridge_download.download` (`bridge_download.py:15`) | 参数校验 `python/bridge.py:56-81`，worker `python/bridge.py:714,756`；RPC 分发 `python/bridge.py:994`；`PythonBridge.parse()` `entry/src/main/ets/services/PythonBridge.ets:92` 传 `playlet/private_pick`；下载服务经 `DownloadService.enqueue/resume` | `test_bridge.py` 30 checks 通过 | playlet/private_pick 已从固定空值改为可选透传并通过契约；**无短剧/小说独立 UI**，真实站点未验 |
| SYS-005, SYS-009, MED-012 | `bridge_resume.video_resume_token` (`bridge_resume.py:20`)、`video_resume` (`:131`) | `python/bridge.py:80,1076-1080`；`PythonBridge.resumeToken/resumeDownload` (`PythonBridge.ets:159,173`)；`DownloadService` 恢复顺序与 `resumeMode` (`DownloadService.ets:111,135,593,729-833`)；任务字段 `models/DownloadTask.ets`、`stores/DownloadStore.ets:166` | `test_bridge.py:373-430` 覆盖 token/clip 参数与错误；`test_store.mjs` 54 assertions 通过（v2 迁移/未知版本隔离）；模拟器覆盖安装启动正常 | token 优先、旧任务回退 `reparse`、无 token 走 fresh 已具备；**R5 未做真实断网/杀进程后的字节级续传传输验证** |
| VID-019, VID-021, VID-027 | `app/site_login.py:30-40` 的 `Site`/`SITES` 与 `:132 status()` | `python/bridge.py:930-971,1014-1017` 暴露 `login_sites/runtime_caps`；`PythonBridge.loginSites/runtimeCaps` (`PythonBridge.ets:228,237`)；启动接线 `Index.ets:471-482`；`Capabilities.attachRuntime/runtimeMethodAllowed/runtimeLoginSites/resetRuntime/fallbackRuntime` (`Capabilities.ets:517-611`)；`SiteLoginService.applyMetadata/specs/source/spec/hostAllowed/buildCookiesJson` (`SiteLoginService.ets:104,193-252`) | `test_bridge.py:432-448` 元数据无 Cookie、2 站点 mock、runtime caps 通过；`test_compat.mjs` N/O 段 215 assertions 通过；`tools/python_pack.py:257-265` zip 一致性断言；模拟器实测 `login_sites=14 source=app.site_login`，设置页显示动态站点卡片 | 元数据已在生产启动路径接入并模拟器实测；**真实站点授权、退出、账号隔离、Cookie 导入/导出 UI 与新 `cookies_import` 路径未在 R5 实测** |
| MED-005 | `bridge_clip.clip_prepare/read/error/close` (`android/app/src/main/python/bridge_clip.py:16,146,151,157`) | `python/bridge.py:74-81,896-925,1102-1115`；`PythonBridge.clipPrepare/clipRead/clipError/clipClose` (`PythonBridge.ets:188-222`)；`ClipService` (`ClipService.ets:47,161,169,213`)；由 `DownloadService.clip` 持有 (`DownloadService.ets:82`) | `test_bridge.py:412-430` 覆盖分块上限/越界/错误 JSON/关闭；`test_compat.mjs:486-510` 覆盖准备事件、错误字符串、整段回退；构建通过 | **服务层可用但无页面调用者**；`processRange` 仅契约/范围入口，未接真实 MediaKit 裁切；MIME/大文件实机切割未验，按清单需要 R6 平台实现，不能宣称剪辑完成 |
| PAN-009, PAN-011 | `pan/cmd/pan-engine/main.go:324,333,336,343,346,384,390,396,524` 及 `queue/manager.go:422,460,565,574` | `PanService` 新接线 `openShare/listTree/downloadNote/stageNote/addShareTasks/pauseMany/resumeMany/removeMany` (`PanService.ets:496,509,515,525,557,589,602,607`)；`PanBridge` 参数/回复透传；`TaskCompat.normalizePanTask` (`TaskCompat.ets:182`)；`RuntimeCompat.normalizePan*` (`RuntimeCompat.ets:705-1106`) | `test_compat.mjs` 对 Pan 归一化/迟到事件/批量删除报告断言通过；Go `TestNativeEventPipe*` 通过（`pan/cmd/pan-engine`，离线 `GOPROXY=off`）；构建通过 | `saveMagnet`/`closeShare`/`setSpeedBudget` 保留 Go 方法未扩展页面；**`pauseMany/resumeMany/removeMany` 仅服务层可调用，Index 页面未新增批量操作入口**；真实 Go 网盘队列/Provider 未在 R5 实测，批量方法与 `downloadNote/stageNote` 等实际语义未实网验证 |
| SYS-004, SYS-006, UI-003 | 任务/进度/错误来自 Python/Go 既有事件 | `RuntimeCompat.normalizePythonEvent/normalizePythonDownload/normalizePythonPollReply` (`RuntimeCompat.ets:565,577,675`)；`TaskCompat.TaskBoundary/normalizePythonTaskView` (`TaskCompat.ets:12,307`)；`DownloadService` 消费 (`DownloadService.ets:94,176,192,392`)；`PanService` 消费 (`PanService.ets:119,155,441`) | `test_compat.mjs` 215 assertions（迟到事件、未知事件、旧字段、取消别名、无效状态）；`test_store` 54 | 契约与本地回归通过；未做真实多任务并发/新事件顺序的长时运行验证 |
| MED-005, 既有媒体链 | FFmpeg/AVMuxer 未改 | `MediaService.process` (`MediaService.ets:51`) 仍为原实现；`ClipService.processRange` (`ClipService.ets:213`) 只提供范围契约 | 构建通过；原有媒体测试非本轮全部重跑 | 真实编解码器/滤镜能力映射与裁切流程未新增；R5 未验证实际媒体裁切，不暴露假成功 UI |
| 既有 A 类评论/弹幕/登录等 | `bridge_comments.comments_fetch`、`bridge_extras.danmaku_prepare`、`bridge_login.*`、`bridge_history.*`、`bridge_updates.*` 等 | R4 的 `python/bridge.py` 受控白名单与 `PythonBridge`/`Index.ets` 调用保持；本轮未删除或重写 | `test_bridge` 30 checks；`host_compat --check` Python 74 methods/Go 55 methods 通过 | 真实站点评论/弹幕/登录/应用更新未在 R5 复验；`set_page_fetcher/set_js_engine`、`cloud_bridge` 属依赖 ArkWeb/回调设备能力，未接入 |

**明确边界**：仅白名单/方法存在但未接生产页面的项包括 `cookies_import` 独立路径 UI、Pan 批量操作方法页内入口、`ClipService` 页面/真实裁切；`app_check/app_download` 不当作鸿蒙更新（沿用 `core_info/latest/update/reset`，真实内核替换未复验）。本地测试桩只证明 `python/bridge.py` 参数/事件契约；微服务启动与设置页站点卡片来自模拟器真实截图/日志。

## 兼容性证据

- **同协议新站点**：`test_compat.mjs:397-415` 动态 `applyMetadata` 注入 `newsite.example`（含子域合法/仿冒域拒绝/坏 JSON 保留旧值/空列表拒绝/回退内置）；模拟器实机（HVD）看到 14 站点动态元数据与卡片渲染，源码未改页面。
- **新选项/未知展示字段**：`test_compat.mjs:428-500` 以 `parseParams` 扩展 `future_flag/future-choice-8k`、未知顶层/视频/选项嵌套字段保留、未知事件容忍、`resume_ready` 归一化；`Capabilities.runtimeMethodAllowed` 仍限制未知方法，不反射执行任意调用。
- **登录元数据**：`test_bridge.py:432-448` 用 mock `app.site_login` 返回 2 站点，断言无 Cookie 字段、`source=app.site_login`、runtime caps；`test_compat.mjs` 验证内置回退与域校验。
- **旧版本缺字段/迁移**：`test_store.mjs` 54 assertions 覆盖 v1→v2 迁移、未知 schema 版本与损坏数据保留；旧任务缺 `resumeToken` 时 `DownloadService` 使用 `reparse` 回退，`test_compat` 的旧字段/缺字段用例通过。
- **不兼容版本降级**：`test_compat.mjs` 断言 schemaVersion=2/`protocol:future` 的 runtime 被拒绝并保持 builtin，失败 runtime 不 attach；未知上游枚举/字段容忍并保留原值。
- **补丁冲突与同步**：`test_upstream.py` 26 tests 在隔离副本演练同步/补丁冲突检测通过（178.359s）；`upstream.py verify --hap` 通过，锁文件/打包产物一致。无需手工更新页面的场景为新增普通选项、站点元数据与未知展示字段；仍手工更新：新增平台动作/新协议字段需要更新 `bridge.py` 参数 schema 或 runtime 白名单（不反射执行）。

## 质量与构建

### 测试命令与结果（本地实测）

| 层级 | 命令 | 结果 |
|---|---|---|
| 静态/契约 | `python3 tools/host_compat.py --check` | OK：Python 74 methods、Go 55、ArkTS calls python=43/rpc=16/go=32 |
| 静态/进度 | `python3 tools/update_progress.py --check`；`python3 tools/check_parity.py` | 通过：93 rows/6 groups；未实现 19、部分实现 43、已实现未测试 1、模拟器验证通过 30、真机 0 |
| 自动化 | `python3 tools/test_bridge.py` | OK: 30 checks passed |
| 自动化 | `node tools/test_compat.mjs` | PASS: 215 assertions |
| 自动化 | `node tools/test_store.mjs` | PASS: 54 assertions |
| 自动化 | `python3 tools/test_contracts.py` | Ran 8 tests, OK |
| 自动化 | `python3 tools/test_upstream.py` | Ran 26 tests in 178.359s, OK（隔离副本） |
| 回归（普通解析/资产/限速/Go） | `python3 tools/test_link_extract.py`；`node tools/test_asset_key.mjs`；`python3.13 tools/test_speed_limit.py`（缓存 yt_dlp）；`go test ./cmd/pan-engine -run TestNativeEventPipe -count=1`（GOPROXY=off） | link_extract 20 cases OK；asset_key 33 assertions PASS；speed_limit OK（global yt-dlp cap/direct bypass/connection restore）；Go test OK（0.882s） |
| 打包校验 | `python3 tools/upstream.py verify --hap`；`shasum -a 256`；`tools/build_quiet.sh` | 通过；HAP SHA256 见下 |
| 打包/产物 | `python3 tools/test_bridge.py` 包含 zip 断言 | `python312.zip` 含 `app/site_login.py` 与工作树字节一致、含当前 `bridge.py` |

说明：首次直接以系统 Python 3.9 运行 `test_speed_limit.py` 因缺 `yt_dlp`/版本不支持失败；换用本机 Python 3.13 与已有 uv 缓存依赖后通过。首次 Go 命令误选 `./internal/queue` 无匹配测试；改 `./cmd/pan-engine -run TestNativeEventPipe` 离线通过。均非代码失败。无跳过测试；`docs/FEATURES.md` 中“未实现/部分实现”是范围状态，不是跳过用例。

### 模拟器、真机、实网

- **模拟器**：现有 HVD `mt`（API 26）`127.0.0.1:5555`，`hdc install -r` 覆盖安装未卸载清数据；应用启动 pid 4650；`tools/smoke_test.sh` 通过（`.build/logs/smoke_r5.log`）；hilog 实测 `[startup] runtime_caps=1 login_sites=14 source=app.site_login`、`python_ready_ms=1503`、`pan_ready ok=1`；设置页实际渲染站点登录卡片，覆盖安装后原 123 云盘已保存账号仍在；证据 `.build/r5_login_cards.png`、`.build/r5_layout.json`、`.build/r5_settings3.json`。
- **真机**：未执行（沿用项目本轮条件，非代码失败）。
- **实网站点/真实下载/评论/弹幕/代理/内核更新**：R5 未执行端到端复验；`set_proxy` 仅 R4 桥接既有，真实代理部分失败与多引擎混合限速预算未验证。限速回归仅证明原 yt-dlp 全局上限、直连绕过、连接恢复。
- **续传/重下区别证据**：`DownloadService.ets:729-833` 先取 `resumeToken`，有 token 调用 `resumeDownload` 并写 `resuming/resumed`，失败/无 token 且 `reparseUrl` 可用时写 `reparse` 重解析，均不可用走 fresh；`DownloadTask`/`DownloadStore` 保留字段并兼容旧任务。证据为代码+契约测试+store 迁移测试，**非实网字节续传实测**。批量任务影响范围：`pauseMany/resumeMany/removeMany` 只走 `PanService` 服务层，报告/归一化测试通过，页面与真实 Go 队列未验。
- **构建产物**：`entry/build/default/outputs/default/entry-default-unsigned.hap`，ARM64 未签名，67,584,274 bytes，SHA-256 `7ac624179cf094912019566572e9250f4ab0ad338f75501e3961bf368892a781`；PY_REV `py-53553be63565`；对应源码 `6b1582b`；`tools/build_quiet.sh` 成功，`upstream.py verify --hap` 通过（baseline_files=322, patches=3, zip/HAP rev 一致）。说明：最终构建后仅更新文档/测试报告，不改变 HAP 源码内容。

## 成本复盘

采集来源：`acp_cache` 会话账本（写入报告前测量）、工具日志时间、Git 提交时间、`.build/logs` 本地日志。费用无单价依据，金额/币种标未知，不推算。

| 指标 | 实测/说明 |
|---|---|
| 会话 Token（截至报告前） | 363 次请求；累计 input 47.99M tok，其中 cached 46.90M tok（命中 97.7%）；output 176.0K tok；未命中 1.09M = 新内容 556.1K + 压缩重付 526.9K + 上游 TTL/窗口 8,453 tok |
| 上下文压缩 | 38 次 fold；累计 gross saved 98.43M tok，压缩重付 526.9K + 摘要成本 18.8K，净节省约 +97.88M tok（31 次已回本，7 次尚未回本）；本会话 1 次 reasoning effort 切换重付 2,838 tok，模型切换 0 次 |
| 耗时 | 会话开始 2026-12-30 00:47:03（+08），代码提交 01:21:22，报告生成约 01:25；约 38 分钟（含工具等待） |
| 自动化测试 | 最终全量离线套件 1 轮（test_upstream 约 178s）；另有针对性的 bridge/compat/store/contracts 迭代与最终回归套件；精确重复次数未单独埋点 |
| 构建 | 多次增量/全量 `tools/build_quiet.sh`（失败修复后重编译，精确次数与单次时长未保留；最终日志 `hvigor-latest.log`/`build-quiet-latest.log`），未改上游，未重新编译 Go 原生库（Go 源码未改） |
| 模拟器 | 1 次 HVD 启动与覆盖安装、1 次 smoke/设置页截图；HVD 启动器因离线旧端口 10100 返回 stale_hdc_target，设备 5555 实际在线，未额外重装 |
| 实际费用/币种 | 未知（无计费单价依据，未自行购买/升级） |

**最大三处消耗与可省步骤**：(1) 大范围源码/生成物检索与早期长输出造成上下文体积大，压缩重付 526.9K tok——后续应坚持先 `rg` 目标文件、排除 `generated/Capabilities.ets` 等大生成物，批量小范围读取；(2) `test_upstream.py` 全量 26 项重跑耗时约 178s——代码只动 `python_pack.py`/bridge 等时，可先跑受影响单测，最终阶段再全量确认，减少中间重复全量；(3) 多次读取/构建以修复 ArkTS 24 个类型错误及日志排查——下次修改前先做类型级静态检查/契约生成，再集中一次构建。无效重试：系统 Python 缺依赖与 Go 包选择各 1 次（已定位修正），其余无重复盲跑全量。

## 待裁决事项（未自行判定可进入 R6）

**仍属 R5 缺口（需补修或明确验收条件）**

1. **真实续传与旧任务回退**：代码/契约已接但未做真实网络中断、进程重启、字节一致性与重复写入验证（当前仅 mock/迁移测试）。最短复现：准备可控慢速下载→中途杀进程→重启恢复，比较文件大小/哈希与 `resumeMode` 日志；影响 SYS-005/SYS-009/MED-012。建议补设备网络中断测试与日志断言。
2. **真实站点登录/Cookie 独立行为**：模拟器只证明 14 站点元数据加载与显示；账号隔离、退出、过期/域/路径/Secure 属性、`cookies_import` 独立路径、B 站扫码、腾讯元宝/视频号、Pixiv 私密、微博/小红书/抖音/Reddit 授权未复验；缺实现还是缺账号/链接需分开记录（当前是外部账号/真机验证与 R5 未测，不宣称已通过）。最短复现：测试账号逐站点登录→保存→检查→退出→解析私有内容。
3. **Batch Pan 真实语义与页面影响**：`pauseMany/resumeMany/removeMany` 仅服务层新增，未接页面；真实 123/百度/夸克 Provider 的批量任务、分享明细、代理部分失败、混合限速预算未验。建议隔离测试账号完成批量暂停/恢复/删除及混合限速预算验证，再决定页面暴露方式。
4. **媒体能力与裁剪**：`ClipService` 已接生产服务持有者但无页面/真实 MediaKit 裁切；真实 FFmpeg/AVMuxer 编解码器滤镜能力映射、进度/取消、音频/流复制/时间区间未在 R5 全部实跑。最短复现：固定样本定义 prepare→read→processRange 输出校验；后续 R6 补真实裁切 UI/MediaKit 与能力表。
5. **评论/弹幕/代理/内核/云能力**：R4 既有桥接未在 R5 做真实站点复验；`set_page_fetcher/set_js_engine` 需 ArkWeb/JS 引擎资源，`cloud_bridge` 需回调环境，`core_update` 需资源/校验依赖；`app_check/app_download` 明确不移植为鸿蒙升级。建议列为 R6 平台集成清单并给可验证输入输出。
6. **真实测试覆盖与 CI 缺口**：本地真机为 0、实网未复验；GitHub CI 仅覆盖上游 PC/Android/Go，鸿蒙构建/单测没有 CI 覆盖（仅本地命令）。需裁决是否增加鸿蒙自托管或发布前手动检查清单。

**自然属于 R6 的平台任务（不阻塞 R5 服务层复用验收）**

- 剪辑页/真实 MediaKit 裁切或原生转码管线 UI；短剧/小说/private_pick 输入与回退展示；完整站点登录/Cookie 导入导出 UI 与账号切换；评论/弹幕原生阅读器；历史多选批量；仅 Wi‑Fi/流量节省、字号/昵称头像、公告、完整应用内更新、Telegram（沿用暂缓）。上述均未在 R5 开工，不得将服务层白名单/契约测试当成页面完成。

**外部阻塞（无法自行解除）**

- 真机专项（锁屏/进程回收后台、网络切换、功耗、通知可视化）需真机与维护者配合；百度/夸克/123 真实账号刷新、扫码与真实网盘链接需用户参与/测试账号；PikPak 需代理与登录；部分真实站点授权需账号。HVD 启动器 stale 旧离线端口提示为模拟器工具环境问题，不影响 5555 模拟器安装验证但需初始化脚本修复。CI 结果以 GitHub 运行页为准；若排队/受限，本地证据不替代远端结论。
