# KNOWN_ISSUES — 已遇问题、原因与处理

当前用户可见问题请先看 [R8.2 缺陷清单](BUGS.md)。下文保留历史排障记录。

## 模拟器 / 设备
- **模拟器启动失败（已解决，勿重复踩坑）**：最初报 `Emulator: Error opening logfile ~/.Huawei/Emulator/deployed/mt/Log//qemu.log: Operation not permitted`（沙箱限制写 `~/.Huawei`；`snapshot invalid` 后自动冷启动属正常）。需要完整主机权限（本会话已切到 danger-full-access）并加载 `harmony-next` 技能用 `hvd_manager.py ... Emulator launch --name mt --image-root ~/Library/Huawei/Sdk --no-wait-target` 启动；启动中 `hvd` 可能报 `stale_hdc_target`，实际常已出现 `127.0.0.1:5555 Connected`，用 `hdc list targets -v` 确认。若报 already running 但无进程，先 `Emulator -stop mt -path ~/.Huawei/Emulator/deployed` 再启动。
- **hdc 只有离线项/多目标**：`hdc list targets` 可能同时列出 `127.0.0.1:10100 Offline` 与 `127.0.0.1:5555 Connected`；脚本须过滤 Offline，命令显式 `-t 127.0.0.1:5555`。无在线目标时 `install_debug.sh`/`smoke_test.sh` 以 exit 2 退出。

## DSH
- **CLI 不能 dump desktop profile 配置**：`dsh --profile desktop --dump-config` 报 `error: profile "desktop" is managed exclusively by the Electron application`。用运行中插件/服务检查、asar 内 bundle 定义、`~/.dsh/profiles/desktop/{package.json,cordis.patch.yml}` 与 `~/.dsh/sessions/.../session.v4.jsonl.zstd` 核查；不要为查看配置改运行方式或重启会话。
- **官方优化组件均已存在**：base/web-app bundle 声明并启用 compaction-basic、tool-result-pruner、token-meter、session-stats、ui-trajectory；profile 无缺失组件，本轮未改 profile，因此无回退备份需求、无需重启。若未来要改 profile，先备份 `cordis.patch.yml`、`package.json`、`pnpm-lock.yaml`。
- **CLI 不在 PATH**：绝对路径 `/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh`。

## 构建 / Python 打包
- **hvigor PackageHap 找不到系统 Java**：`Failed :entry:default@PackageHap`（但 ArkTS/资源/native 已成功）时，`build_hap.sh` 用 `Contents/jbr/Contents/Home/bin/java` 调 SDK `app_packing_tool.jar` 生成 HAP；日志写入 `.build/logs/hvigor-latest.log`。不要因此重装 Java 或清理构建。
- **旧版 Python 打包依赖主机临时目录**：`/tmp/ohos_py_stage` 不可移植且每次要手改 `PY_REV`。已改为从 rawfile zip 确定性替换 `bridge.py`、自动生成 `PY_REV`、`build_hap.sh` 自动触发；自测通过（改 bridge → rev 变化 → 还原后恢复原 rev）。不要回退到 stage 流程。
- **运行时更新不得清用户数据**：启动只重建 `filesDir/python`，marker 为 `.rev_<PY_REV>`；新增清理逻辑前必须确认不触碰 `filesDir` 根部的 settings/tasks/history/凭据/下载。
- **macOS 无 `sha256sum`/`rg`**：脚本优先 `shasum -a 256`（`smoke_test.sh` 已兼容）；检索用 `grep`/`python3`。

## 契约 / 测试
- **Parity 校验要求验证证据**：状态为 `模拟器验证通过` 时测试列必须含“通过”；历史证据写为“历史模拟器验证通过（上一轮记录）”，本轮未复测的新改动保持 `已实现未测试`。每次改完表运行 `python3 tools/check_parity.py`，必要时 `--extract` 更新清单。
- **离线 bridge 测试**：`tools/test_bridge.py` 用 fake `android_bridge/app` 验证协议，不覆盖真实 yt-dlp/网络/CPython GIL；真实运行时问题仍需模拟器日志与设备测试。
- **ArkUI `ForEach` 任务行不刷新**：任务行 key 若只用 `t.id`，对象字段变化（progress/state/status）不会触发该行重建；现用 `id|state|progress|status|downloadedBytes` 组合 key，修改任务行状态展示时保留动态字段。
- **解析与下载必须解耦事件**：`progress`/`paused`/`download_done` 带 `task_id`，`parsed`/解析 `error` 带 `request_id`；下载中并发解析时不能共用单一 busy/taskType，旧事件要按 id/url 忽略。暂停用 `cancel(mode=pause)` 产生 `paused`，不要当作失败；`total=0` 的阶段/重试进度不能清零已有百分比。
- **跨进程续传边界**：`reparse_url` 会重新解析原链接并按 `tag`（退化到 `index`）选择格式、用原 `out_dir` 让 yt-dlp 复用临时文件；原链接失效、受限/登录内容或选项变化会导致失败，这是当前已知限制，不伪造续传成功。

## 其他
- **Go 网盘引擎已进程内接入（历史失败路线勿重复）**：Go 1.27.5 装在 `.build/toolchains/go-1.27.5`。已验证可用路线是原版 Go `pan-engine` 经 `ohos_export.go` + `libpanbridge.so` / `libpanengine.so` 在应用进程内加载，由 `PanService` 驱动，不改上游业务算法；百度公开文件下载、Mega 公共链接、123 解析/列表等已在模拟器形成证据（123 实际下载受配额错误 5113 阻塞）。历史失败路线仍记录如下，供避免重复踩坑：① 直接对默认探测库 `dlopen` 曾因 musl `initial-exec TLS` 报 `Error relocating ...: initial-exec TLS resolves to dynamic definition`；② 纯 Go 静态 ELF 可由 `hdc shell` 运行，但应用沙箱 `fork()+execve()` 返回 `EXECVE_ERR 13 Permission denied`；③ 早先 `-buildmode=c-archive` 仅产出空归档。不要用外部可执行文件替代现有进程内方案；接口与历史细节见 `docs/CONTRACTS.md` §7 与 `docs/STATE.md`。
- **`build_quiet.sh` 退出码 bug（已修）**：原 `if cmd; then ... fi; rc=$?` 在失败分支后 `$?` 为 0，导致构建失败仍返回 0；已改为 `else rc=$?; fi`，实测失败返回 1。
- **用户未跟踪文件**：`移植复盘.txt` 属于用户，保留不动；`dist/` 是 gitignored 的旧本地产物（不含本轮新构建），不要当作最新 HAP 交付。
- **真机安装需签名**：当前构建为 unsigned 模拟器开发包；维护者已确认本次真机测试与模拟器一致；后台长时/锁屏及逐项证据待补。

## 2026-12-28 本轮补充（真实原因与处理）
- **分享文本无法解析（真实用户反馈，已修）**：手动输入、应用内粘贴按钮、历史重解析、失败重试入口此前把整段分享文案（标题+链接+尾随空白/标点）直接传给 `bridge.parse`/上游 `android_bridge.parse`，而 yt-dlp/`app.core` 只接受 URL，故报错；系统分享旧正则还会把紧贴 URL 的 ASCII `)`/`"`/`'` 等合法 URL 字符截掉。修复：`python/bridge.py` 复用上游 `app.core.links` 的 `extract_urls/unwrap_links/no_link_reason`，新增 `extract_links` 并在 `parse/start_extract/download(reparse_url)` 入口统一提取；`PythonBridge.extractLinks` + `Index.submitInput` 统一所有入口（手动输入、粘贴、系统分享冷/热启动、历史、失败重试、批量与合集）；多链接按原顺序去重，逐个解析加入队列，单链接失败不阻断其余；保留 URL 参数/编码/片段，修剪 URL 尾随中文标点与空白，识别不到给中文提示；上游 `app.core.links` 缺失时保留最小回退。不要回退为仅 B 站专用正则或把原始文案直接交给 yt-dlp。
- **普通 Button 粘贴读不到剪贴板**：API 26 中 `@ohos.pasteboard.getDataSync()` 要求 `ohos.permission.READ_PASTEBOARD`（`user_grant / system_basic`），普通 Button 无法申请；改用系统安全控件 `PasteButton`（`PasteIconStyle.LINES`、`PasteDescription.PASTE`），其 `onClick` 返回 `PasteButtonOnClickResult.SUCCESS` 后调用 `pasteAndParse()`；已实测键盘 Ctrl+A/C 复制后点击粘贴按钮能填入分享文案并解析。不要继续尝试普通 Button + `getDataSync` 路线。
- **通知默认未开启**：首次运行通知权限默认关闭，仅调用 `notificationManager.publish` 会失败/通知栏显示“没有通知”。首次开始下载时调用 `notificationManager.requestEnableNotification(ctx)`（系统弹窗点“允许”），之后进度/完成通知成功。通知请求与 `publish` 的 catch 不要写反。
- **后台下载已在模拟器实测（非真机结论）**：`backgroundTaskManager.startBackgroundRunning(ctx, BackgroundMode.DATA_TRANSFER, wantAgent)` 配合 `module.json5` 的 `backgroundModes: ["dataTransfer"]` 后，Home 切后台真实下载 ≥60s 字节持续增长；完成/暂停/取消调用 `stopBackgroundRunning` 释放系统“正在运行数据传输任务”通知。锁屏长时、进程回收自动恢复、真机行为仍需真机验收。
- **`entry/.cxx/.../.ninja_deps`、`.ninja_log` 被 Git 跟踪**：每次构建会修改这两个旧缓存文件；提交前 `git checkout -- entry/.cxx` 还原，不提交缓存变更。
- **任务 Store 自动测试用 Node `.mjs`**：旧 `tools/test_download_store.mts` 的 TS enum 不被 DevEco 内置 Node strip-types 支持，已用纯 JS 的 `tools/test_store.mjs` 替代；不要重跑旧文件。
- **导出/分享真实实测**：模拟器任务页导出 completed 文件，在系统保存面板选 Download 并确认后提示“已导出：big.mp4”，文件在 `/storage/media/100/local/files/Docs/Download/big.mp4`；分享按钮打开系统分享面板（华为分享/复制/保存至图库/添加至中转站），仅验证打开未实际发送。`exportPath` 目前未在 saveAs 后写入任务记录。
- **动画仅记录、本轮未开发**：后续 UI 优化清单：页面进入/退出、侧边抽屉展开收起、底部面板弹出收起、对话框淡入淡出、解析结果卡出现、任务添加/删除、进度平滑变化、加载状态切换、按钮按压反馈、清晰度选择交互、深浅色主题切换、返回手势与页面过渡；参考原版交互与鸿蒙原生动效，自然克制，不重做布局。

## 2026-12-29 R4 第二阶段
- **未签名交付**：仓库无本项目有效签名配置（`signingConfigs: []`），最终 ARM64 HAP 为未签名包；`entry-default-unsigned.hap` 真机不能直接安装或覆盖升级，需使用维护者本地签名配置重新签名后用 `hdc install -r` 覆盖安装。不要卸载已有应用。
- **模拟器本轮仅烟测**：HVD `mt` 覆盖安装并启动成功、旧网盘账号显示正常；新增业务卡片未逐项模拟器交互验证，真实站点授权与下载仍待人工完成。
- **待人工授权与验证**：腾讯元宝登录（视频号解析/下载）、Pixiv 正常登录与私密作品、抖音/B站/YouTube 评论与弹幕真实抓取、B站收藏夹；需用户在应用「设置 → 站点登录与账号状态」中主动完成授权后再验证。
- **未完成项**：仅 Wi-Fi 下载/流量节省策略、字号与昵称头像、公告、应用内更新下载、评论内置阅读器、图库/小说/短剧、历史多选批量操作；弹幕渲染/字幕压制留 R5。
