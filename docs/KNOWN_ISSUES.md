# KNOWN_ISSUES — 已遇问题、原因与处理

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
- **Go 引擎暂不可按默认 c-shared/子进程嵌入（已实测）**：Go 1.27.5 装在 `.build/toolchains/go-1.27.5`。① `GOOS=linux GOARCH=arm64 CGO_ENABLED=1 CC=<NDK clang --target=aarch64-linux-ohos --sysroot=...> go build -buildmode=c-shared` 可产出 ELF64 AArch64 DYN（仅 NEEDED `libc.so`），但应用内 NAPI `dlopen` 报 `Error relocating .../libldprobe.so: : initial-exec TLS resolves to dynamic definition in .../libldprobe.so`（musl 不支持动态加载模块的 initial-exec TLS；Go runtime 有 `R_AARCH64_TLS_TPREL64`）。② 纯 Go `CGO_ENABLED=0` 静态 ELF 经 `hdc shell /data/local/tmp/go_probe_exe` 可运行（`GOPROBE_EXE ok linux/arm64`），但应用沙箱 `fork()+execve()`（`filesDir` 提取或 bundled `libs/arm64`，chmod 0700）均 `EXECVE_ERR 13 Permission denied`。③ 本机交叉 `-buildmode=c-archive` 退出 0 但只生成 96B 空归档（仅 `__.SYMDEF SORTED`），未查明，暂不依赖。不要重复无变化方案；待 OHOS 兼容 Go 工具链/TLS 方案；完整记录在 `docs/CONTRACTS.md` §7。
- **`build_quiet.sh` 退出码 bug（已修）**：原 `if cmd; then ... fi; rc=$?` 在失败分支后 `$?` 为 0，导致构建失败仍返回 0；已改为 `else rc=$?; fi`，实测失败返回 1。
- **用户未跟踪文件**：`移植复盘.txt` 属于用户，保留不动；`dist/` 是 gitignored 的旧本地产物（不含本轮新构建），不要当作最新 HAP 交付。
- **真机安装需签名**：当前构建为 unsigned 模拟器开发包；签名、真机回归、后台长时/锁屏等留待 P5 真机验收。
