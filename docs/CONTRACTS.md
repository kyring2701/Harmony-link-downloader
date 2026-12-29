# CONTRACTS — 跨层接口与数据协议

## 1. 当前调用链
`entry/src/main/ets/pages/Index.ets` → `services/DownloadService.ets`（调度/后台任务/通知）与 `services/PythonBridge.ets`（类型在 `models/AppModels.ets`）→ NAPI `liblinkdown.so`（`entry/src/main/cpp/linkdown_napi.cpp`、`remux_napi.cpp`）→ 内嵌 CPython 3.12.16 → `python/bridge.py` 的 `invoke()` → 上游 `android_bridge`（`app.core`、`yt-dlp`）。合流直接由 NAPI 调用 HarmonyOS AVDemuxer/AVMuxer，不经过 Python。

## 2. NAPI 接口（liblinkdown.so）
| 导出 | 参数 | 返回 | 说明 |
| --- | --- | --- | --- |
| `init` | `pyHome: string` | string；成功为 `"OK"`，否则错误文本 | 初始化解释器、提升全局符号、设置模块路径 |
| `invoke` | `method: string, argsJson: string` | Python `bridge.invoke` 的 JSON 字符串 | 同步调用；耗时任务在 Python 线程执行后经 `poll` 取事件 |
| `remux` | `videoPath, audioPath, outPath: string` | 由 ArkTS 解释的合流结果 | 原生流拷贝 MP4；失败保留源文件 |

## 3. `python/bridge.py` 方法协议
输入：`invoke(method, args)`，`args` 为 JSON 对象字符串（空/非法按 `{}`）。
通用回复：`{"ok": true, ...}` 或 `{"ok": false, "error": "..."}`；异常文本截断到 900 字符，栈写入 `filesDir/bridge.log`。

| method | 请求字段 | 成功回复 | 失败条件 |
| --- | --- | --- | --- |
| `init` | `files_dir, cache_dir, connections, codec_pref, show_hdr` | `{"ok":true}` | 上游初始化异常；已 ready 时幂等直接返回 |
| `poll` | 无 | `{"ok":true,"events":[...]}`，取空队列 | — |
| `extract_links` | `text` | 成功 `{"ok":true,"urls":string[]}`；失败 `{"ok":false,"urls":[],"error":"中文提示"}` | 复用上游 `app.core.links` 的 `extract_urls/unwrap_links/no_link_reason`；保留 URL 参数/编码/片段，修剪尾部中文标点与空白，相同链接去重保序；`parse/start_extract/download(reparse_url)` 同样先提取首个 URL |
| `pin_task_key` / `unpin_task_key` | `task_id`、`key` / `task_id` | `{"ok":true}` | 活动/排队/暂停任务持有解析 key；淘汰只作用于未 pin key（上限64），防止排队期间 key 被释放 |
| `parse` / `start_extract` | `url`，可选 `request_id` | `{"ok":true}`，结果经 `parsed` 事件返回 | 未 init、已有解析进行中、未识别到链接；可与下载并发（各一个 worker） |
| `download` / `start_download` | `key`（`parse:*`，续传重解析时可为空但需 `reparse_url`）、`index:int`、可选 `out_dir`、`want_subs:bool`、`pick:string`、`task_id`、`reparse_url`、`tag` | `{"ok":true}`，结果经 `download_done` 或暂停时 `paused` 事件返回 | 未 init、已有下载进行中、缺少解析 key/reparse_url |
| `cancel` | 可选 `mode: "pause" \| "cancel"`（默认 cancel） | `{"ok":true}` | 仅置协作取消标志；worker 退出时若 mode=pause 发 `paused`，否则 `download_done`（上游 `cancelled=true`） |
| `status` | 无 | `{"ok":true,"busy":bool,"parse_busy":bool,"download_busy":bool,"keys":int,"ready":bool}` | 未 init 也可查询 |
| `release_keys` | 无 | `{"ok":true}` | 释放缓存的解析结果 key；下载进行中返回错误 |
| `call` | `name`、`args`（对象→kwargs，数组→位置参数） | `{"ok":true,"result":<上游返回值>}` | `android_bridge` 未就绪、未知接口、上游异常 |
| 其他 | — | `{"ok":false,"error":"未知方法"}` | — |

并发模型：解析与下载各自最多一个 worker（`parse_busy` / `download_busy` 独立），因此下载进行中可解析新链接并排队；下载 worker 仍串行。未 pin 的解析 key 上限 64（超出释放最旧，不跨解析清空）；下载任务开始时 pin、结束/暂停/取消/删除时 unpin，pinned key 不计入淘汰上限。`release_keys` 仅释放全部且下载忙时拒绝，当前无调用方。`STATE.cancel/cancel_mode` 由 `_Callback` 读取；启动新 parse/download 前清空取消标志。`_download_worker` 在提交 `reparse_url` 时先 `ab.parse(...)` 重新解析原链接，按 `_pick_restart_index`（优先匹配 `tag`，否则原 `index`）选档，再以原 `out_dir` 调 `ab.download`，从而复用 yt-dlp 临时文件续传。上游回调包括 `ab.init(files,cache)`、`set_media_caps(_MediaCaps)`、`set_connections`、`set_codec_pref`、`set_show_hdr`、`release_result(key)`；`_MediaCaps.container_for(family,w,h,fps,hdr)`：vp9→webm，h264/h265/av1→mp4，其余空串。

## 4. 事件协议（`poll` 返回的 `events`）
| event | 字段 | 说明 |
| --- | --- | --- |
| `progress` | `task_id:string, done:int, total:int, speed:int, stage:string` | 仅下载发送；`on_retry` 以 `done=0,total=0,speed=0,stage=<文本>` 复用；`total=0` 时 UI 不更新百分比/不清零已有进度 |
| `parsed` | `request_id:string, url:string, data:object` | 上游解析 JSON；ArkTS 按 `request_id` 关联请求；读取 `videos/key/playlist/notice/error/body` 等字段 |
| `download_done` | `task_id:string, data:object`（含 `task_dir/key/index`） | UI 读取 `files[]`、`subs[]`、`title`、`note`、`error`、`cancelled`；任务按 `task_id` 更新，不受当前页面解析请求影响；多个文件时对前两个执行原生合流 |
| `paused` | `task_id:string, data:object` | 下载被 `cancel(mode=pause)` 协作暂停；不当作失败，任务状态保留 Paused 并记录已下载字节 |
| `error` | `phase:"parse"\|"download", request_id?/task_id?, message:string` | worker 异常；解析错误只复位解析态，下载错误只标记对应任务 Failed，并推进队列 |

## 5. ArkTS 侧当前行为（P1 拆分进行中）
- `PythonBridge` 方法（签名见 `entry/src/main/ets/services/PythonBridge.ets`）：`initRuntime(pyHome): string`、`initCore(filesDir, cacheDir, connections, codecPref, showHdr): Ack`、`extractLinks(text): ExtractResult`、`parse(url, requestId?)`、`pause()`、`pinKey(taskId,key): Ack`、`unpinKey(taskId): Ack`、`download(...)`（支持 `task_id`、`out_dir`、`want_subs`、`pick`、`reparse_url`、`tag` 等字段）、`cancel(mode?)`、`status(): StatusReply`、`releaseKeys(): Ack`、`poll(): PollReply`、`call(name, argsJson): CallReply`、`callText(name, argsJson): string`、`remux(video, audio, out): string`。JSON 字段与 `linkdown.invoke` 一致；`callText` 把 `ok=false` 转为 `Error(reply.error ?? '接口调用失败')`。Index 不再直接 import `liblinkdown.so`。
- `DownloadService` 接管队列调度、Python `poll` 事件处理、活动任务控制、后台 DATA_TRANSFER 连续任务与通知；Index 保留 `parsing` 与 `@State` 镜像/UI。首次开始下载时 `notificationManager.requestEnableNotification(ctx)`；连续任务 `backgroundTaskManager.startBackgroundRunning(ctx, BackgroundMode.DATA_TRANSFER, wantAgent)`（`module.json5` backgroundModes dataTransfer），完成/暂停/取消/失败释放调用 `stopBackgroundRunning(ctx)`。
- `DownloadService` 接管队列调度、Python `poll` 事件处理、活动任务控制、后台 DATA_TRANSFER 连续任务与通知；Index 保留 `parsing` 与 `@State` 镜像/UI。首次开始下载时 `notificationManager.requestEnableNotification(ctx)`；连续任务 `backgroundTaskManager.startBackgroundRunning(ctx, BackgroundMode.DATA_TRANSFER, wantAgent)`（`module.json5` backgroundModes dataTransfer），完成/暂停/取消/失败释放调用 `stopBackgroundRunning(ctx)`。
- `aboutToAppear` 启动 400ms 的 `setInterval(poll)`；`aboutToDisappear` 清理计时器与二维码计时器。`boot` 顺序：读设置 → 应用主题 → 读任务 + `markInterrupted` → 检查 `.rev_<PY_REV>` 并仅在需要时解压 rawfile zip 到 `filesDir/python` → `PythonBridge.initRuntime` → `initCore` → 历史/登录态/分享文本。
- Index 用 `parsing` 维护解析态，下载态镜像来自 `DownloadService`；全部链接入口经 `submitInput(text, queueWhileParsing=false)` → `extractLinks` 统一提取：单链接走当前解析卡，多链接按原顺序去重并逐个解析/加入队列，单链接失败不阻断其他；手动输入、粘贴按钮、系统分享冷/热启动（`AppStorage('sharedText')`）、历史重解析、失败重试、合集选集共用。`PasteButton` 是系统安全控件（API 26 `READ_PASTEBOARD` 为 system_basic，普通 Button 读剪贴板为空），成功后调用 `pasteAndParse()`。
- 任务记录由 `DownloadStore` 写入 `filesDir/tasks.json`；设置写入 `filesDir/settings.json`（`connections`、`codecPref`、`showHdr`、`wantSubs`、`themeMode`、`saveDir`、`defaultRes`、`audioOnly`、`audioQuality`）；历史同样位于 `filesDir` 根部。
- 统一下载任务（已实现）：`DownloadTask` 状态 `Created/Resolving/Queued/Downloading/Paused/Merging/Exporting/Completed/Failed/Cancelled`；来源 `python/go/system`；字段见 §8。Python 下载器已接入；Go/系统下载器与后台服务未接入。
- `callBridge(name,argsJson)` 保留为页面薄封装，委托 `PythonBridge.callText`；二维码登录轮询等使用该通道。

## 6. 持久化与版本
- `python_rev.txt`（rawfile）与 `entry/src/main/ets/generated/PythonRev.ets`（`export const PY_REV`）由 `tools/repack_python_zip.sh` 基于最终 zip SHA-256 前 12 位生成；当前 `py-91032a6025ca`（以生成的 `PythonRev.ets` 为准）。
- 解压标记：`filesDir/python/.rev_<PY_REV>`；版本变化才清理并重建 `filesDir/python`，绝不触碰 `filesDir` 其他内容。
- `filesDir/bridge.log` 追加式诊断日志；`filesDir/downloads/` 默认下载根目录（可被 `out_dir` 覆盖）。

## 7. Go 引擎可行性结论（2026-12-28）
- 工具链：Go 1.27.5 临时安装在 `.build/toolchains/go-1.27.5`（不入库）；宿主默认无 Go。
- **c-shared 交叉编译可产出原生库**：`GOOS=linux GOARCH=arm64 CGO_ENABLED=1 CC=<OHOS NDK clang wrapper: --target=aarch64-linux-ohos --sysroot=<NDK>/sysroot>` + `go build -buildmode=c-shared` 成功，产物 ELF64 AArch64 DYN，`NEEDED=libc.so`，仅 `BIND_NOW/SYMBOLIC/NODELETE`；导出 `LdProbeAdd/LdProbeHello/LdProbeFree`。含 1 条 TLS 重定位 `R_AARCH64_TLS_TPREL64`（Go runtime `runtime.tlsg/runtime.tls_g`）。
- **鸿蒙 musl 动态加载失败**：在模拟器应用内经 NAPI `dlopen("libldprobe.so")` 失败，精确错误 `Error relocating /data/storage/el1/bundle/libs/arm64/libldprobe.so: : initial-exec TLS resolves to dynamic definition in /data/storage/el1/bundle/libs/arm64/libldprobe.so`。c-archive 静默链接未再尝试（Go 1.27.5 本机交叉 c-archive 产物仅 96B 空归档，`ar t` 仅 `__.SYMDEF SORTED`，退出码 0，未查明原因）。
- **进程替代路线受阻**：纯 Go `CGO_ENABLED=0` 静态可执行文件可经 `hdc shell /data/local/tmp/go_probe_exe` 在模拟器运行（`GOPROBE_EXE ok linux/arm64`），说明内核 syscall ABI 可运行；但由应用沙箱 `fork()+execve()` 启动（无论从 `filesDir` 提取的 rawfile 还是打包在 `libs/arm64` 的 ELF，先 `chmod 0700`）均失败 `EXECVE_ERR 13 Permission denied`。
- **结论/下一步**：当前不可直接以 Go 1.27.5 默认 c-shared 库或子进程嵌入鸿蒙应用；在找到 OHOS musl 兼容的 Go 运行时/TLS 编译方案（或官方工具链支持）前，不继续重复相同尝试，不将网盘引擎改为远程服务器，不重写 Go。C ABI 草案（未来）：`int ldp_call(const char* method, const char* paramsJson, char** outJson, char** err); void ldp_free(char*);` 参数/返回均为 UTF-8 JSON，调用方负责调用 `ldp_free`；具体签名待工具链方案确定后固定。

## 8. 统一下载任务契约（ArkTS）
- 模型：`entry/src/main/ets/models/DownloadTask.ets`。状态 `DownloadTaskState`：`created / resolving / queued / downloading / paused / merging / exporting / completed / failed / cancelled`；来源 `DownloadTaskSource`：`python / go / system`。
- 字段（`DownloadTask extends TaskRec`）：`id, source, state, title, path, status, time, subs, contentType, filename, downloadedBytes, totalBytes, progress(0..100), speedBps, savePath, error, tempFiles[], createdAt, completedAt, paused, resumable`。`title/path/status/time/subs` 保留旧任务页与旧 `tasks.json` 语义（`path` 为换行分隔的本地文件列表，`status` 为中文展示文案）。
- 存储：`entry/src/main/ets/stores/DownloadStore.ets`。`load(rawJson)` 解析旧/新 `tasks.json`，旧记录自动派生 `id/source/state/filename/savePath` 等字段；`list()/recent(n)` 返回副本；`add` 最新在前；超过 100 条仅淘汰可清理终态（完成/失败/取消且 `!paused && !resumable`），绝不删除活跃/Queued/Paused/可恢复任务；`update(id, patch)` 返回**新对象**供 ArkUI `@State` 感知，`patch` 字段可选，`state` 为 `DownloadTaskState`；`removeAt(index)`、`clear()`、`serialize()`（写回 `filesDir/tasks.json`）；`markInterrupted(message)` 跳过 Queued 与 Paused（保留顺序/暂停状态），将其余非终态置为 `Failed`（`status=已中断（应用重启）`、`resumable = sourceUrl.length>0`）并返回是否修改。
- Index 集成：`startDownload` 创建 `Queued` 任务并持久化，调用 `pumpQueue()` 仅在无活动下载时启动队首任务（`startTask`）；`progress` 按 `task_id` 更新 `Downloading` 与字节/速度/进度（约 1.5s 节流写盘，不覆盖排队状态）；`download_done` 成功多文件先 `Merging`，全部成功 `Completed`，合流失败/异常记 `Failed`，`error` 事件标记对应任务 `Failed`，`cancelled=true`（cancel 模式）记 `Cancelled`；`paused` 事件记 `Paused` 并保留字节数；终态/暂停后 `clearActive()` 并 `pumpQueue()`。
- 暂停/恢复/重试：暂停调用 `cancel(mode=pause)`，继续调用 `startTask` 用同 key/outDir 续传；跨进程（重启后继续/重试或失败重试）向 `download` 传 `reparse_url=sourceUrl`、`tag`、`index`、同 `outDir`，bridge 重新解析并按 tag/index 选档；无源链接的记录不显示重试。
- `DownloadStore.markInterrupted(message)` 保留 Queued 原顺序（启动后 `DownloadService.pumpQueue()` 自动恢复执行）与 Paused 暂停；中断的 Downloading/Merging/Exporting/Resolving 标记为可重试的 Failed。Paused 任务点击继续走重解析路径。
- 限制：仅 Python 下载路径已接入；队列串行（同时一个下载 worker，解析可并发）；Go/系统下载器未接入；后台 DATA_TRANSFER 连续任务与基础通知已接入并模拟器验证（Home 后下载持续≥60s 且字节增长、进度/完成通知与系统传输通知释放）；锁屏长时/进程回收自动续跑/真机待验收；`saveDir` 另存与 `exportPath` 持久化、默认清晰度/仅音频真实选档未逐档回归；跨进程续传依赖原链接可重解析且选项匹配 tag/index，不保证受限/登录站点成功。

## 9. R2/8 兼容契约与能力清单
- Python 调用边界：`python/bridge.py` 的 `call` RPC 仅允许 `Capabilities` 清单 `rpcWhitelist` 与既有 `invoke` 顶层业务入口（init/parse/download/cancel/poll 等），不可信参数不能任意调用 Python 内部方法。真实源码契约由 `tools/host_compat.py` 以 AST 校验 `android_bridge`/共享模块等方法名、签名、默认值与私有依赖（`tools/test_contracts.py` 覆盖签名变化与缺失方法）。R3 清单见 `docs/API_INVENTORY.md`（脚本生成）。
- Go 契约：复用 `pan/protocol.json` 与实际 `main.go` 注册表、ArkTS 调用；`setSpeedBudget(speedBudgetKB:number)` 是独立可选扩展，不写入上游 `protocol.json`；未知可选字段安全忽略，缺失/类型错误的必需字段报 `invalid_params`，旧引擎缺少扩展命令降级跳过（`PanService.setSpeedBudgetKB`）。
- 能力描述：`entry/src/main/ets/generated/Capabilities.ets` 为构建期静态清单（`python3 tools/host_compat.py --write`），区分接口存在/依赖可用/鸿蒙可执行/客户端已接入/当前版本允许开放；运行时 `services/Capabilities.ets` 仅读取静态清单与已有 ready 状态，不初始化第二引擎、不高频轮询；旧引擎无能力接口时按协议基线命令保守回退。
- Provider 与设置：`Capabilities.ets` 统一 Provider 描述（ID/名称/图标回退/登录方式/目录/批量/续传/分享/版本要求）；Telegram、UC、迅雷集中暂缓，未知 Provider 默认不开放；设置描述支持 boolean/enum/number/text、默认值/范围/能力条件，当前接入 connections/codecPref/showHdr/speedLimitKB/saveDir 校验。
- 数据兼容：`DownloadStore.ets` 保持旧任务字段，`schemaVersion=2` 包装并幂等迁移旧数组与 v2 数据，保留未知较新版本与损坏内容（只读/备份不覆盖）；`services/TaskCompat.ets` 在服务边界转换 Python/Go 任务状态、进度、文件、重试、登录错误与媒体格式；不重写数据库、不触碰 AssetStore 与 Go 账号数据。

## 10. R4 新增业务桥接（2026-12-29）
- `python/bridge.py` `call` 白名单新增历史/解析记录管理（`history_delete_selected/history_details/history_item/history_move/history_outputs/history_rename/history_targets/parse_move/parse_rename/parsed_details/section_create/section_delete`）及 `help_json/core_info/core_reset`；RPC 线程白名单新增 `logins_check/login_test/cookies_status/cookies_clear/cookies_preview/cookies_accept/site_cookies_save/bili_favorites/core_info/core_latest/core_reset/app_check/comments_fetch/comments_status/comments_cancel/danmaku_prepare`。`comments_fetch` 通过 `_CommentsCallback` 在独立线程上报进度并响应取消；`set_proxy` 注入 Python `Settings.proxy`，参数仅接受 `http://`/`https://`/`socks` 前缀。
- ArkTS 侧 `PythonBridge.setProxy`、`LoginService.callRpcTopic/onGeneric`、`SiteLoginService`、`ContentService` 复用统一 RPC 队列与界面回调；站点 ArkWeb 仅允许对应 HTTPS 官方域名，Cookie 不落日志。
