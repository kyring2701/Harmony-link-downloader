# UPSTREAM — R1/8 上游同步、打包与补丁接口

## 锁定版本
- 上游 `https://github.com/MoyerZhang-Claude/link-downloader`，基线 commit 与文件 SHA-256 在 `upstream.lock.json`（schema 1）；只记录已验证基线，不用远端 HEAD 充当已集成版本。受管范围：Gradle `syncPythonCore` 解析出的共享 Python/资源、整个 Android Bridge 源目录、`pan/` 非鸿蒙 Go 文件。`ohos_export.go`、`native_event_pipe*.go` 永远列为保护文件。
- 补丁：`patches/0001-*fastdl*`、`0002-*pan-engine*`、`0003-*queue*`，针对干净上游基线以 `git apply --check`/三方合入生成；`sync` 遇到命中补丁的上游修改时，先将工作区补丁用三方合并重放到新上游内容，再重新生成补丁并更新版本/哈希；冲突即中止、不写任何文件。

## 命令与接口
```bash
python3 tools/upstream.py lock [--commit SHA] [--upstream-repo PATH]  # 重建锁定基线（仅基线同步后）
python3 tools/upstream.py check    # 基线/工作区漂移、补丁可重放、依赖一致性（不写文件）
python3 tools/upstream.py verify   # check + ZIP/依赖/rev 校验；可加 --hap 校验包内 Python 资源
python3 tools/upstream.py status [--json]  # 只读获取上游最新 main + 只读分类/dry-run；网络失败不报告已是最新
python3 tools/upstream.py sync --dry-run  # 解析最新 main，仅预检与计划，不写源码/锁文件
python3 tools/upstream.py sync --commit <SHA> [--upstream-repo PATH] [--report PATH]  # 正式写入需显式目标 SHA
```
- `sync` 默认先 `git fetch` 上游；在临时目录构建新树并以 `git apply` 验证/重放补丁，全部通过后才写工作区；写锁文件前任何失败都会用备份回滚已写文件，不使用 `git reset --hard/clean`。返回码非 0 表示阻断（`blockers` 列出类别/路径/原因），机器报告默认写 `.build/reports/upstream-sync.json`。
- 分类：`shared_python`、`android_bridge`、`go_provider_logic` 自动同步；`ohos_patch_hit` 重建补丁；`go_protocol`、`go_dependencies_toolchain`、`python_dependencies`、`license`、`unknown`、`local_modification`、`patch_conflict`、`protected_path` 阻断；`ohos_protected`、`android_desktop_ui_reference`、`build_script` 跳过并记录；无变化返回 `actions=[]` 且不改锁文件/工作区。
- 保护：`README.md/AGENTS.md/docs/.github/.gitignore/签名凭据/原生库/鸿蒙构建脚本`、`python/bridge.py`、`app/fastdl.py`、`app/_bundled.py`、3 个鸿蒙 Go 文件及未知路径不覆盖；本地修改受管文件相对锁基线视为 `local_modification` 阻断；拒绝绝对路径、`..`、越界符号链接与异常 mode。
- Python：`tools/python_pack.py [--check|--verify-hap PATH|--print-rev]`；Gradle 规则异常/空清单/必要文件缺失/依赖不一致/语法不兼容 3.12 报错退出非 0。`PY_REV` 取确定性 ZIP 与受管清单摘要，`python_rev.txt` 与 `PythonRev.ets` 同步。
- Go：`tools/pan_build_cache.py key|check|write-manifest|guard-go`；当前已验证变通：仅对 `pan/go.mod` 为 `go 1.27.0` 的隔离副本把 `go`/`toolchain` 声明降到工具链实际版本并用 `-mod=vendor` 构建（不改上游真实声明）；`go 1.28+` 一律阻止并报 `exceed verified range`，需先在隔离副本验证后再扩展 `pan_build_cache.py` 的兼容映射。TLS 处理保持现状。
- 测试：`python3 tools/test_upstream.py`（26 项，临时目录；覆盖最新版本检测/网络失败、本地删除/暂存/补丁保护、dry-run 与正式预检一致、回滚失败与中断恢复、模拟更新与不兼容阻断、无更新幂等、规则异常、幂等、HAP 资源校验）。

## R2 可直接复用
- `tools/upstream.py`：`check_report/sync/ensure_commit/shared_files_at/apply_patch_to_content`；`tools/python_pack.py`：`parse_gradle/pack/compute_plan/verify_zip/verify_hap`；`tools/pan_build_cache.py`：`compute_key/check_cache/write_manifest/guard_go`。
- 新增受管范围时先更新 `python_pack` 映射/测试并执行 `upstream.py lock`；不要手改 `upstream.lock.json` 的基线哈希。

- R2 保护/事务补充：统一保护同步路径的未提交/暂存/删除/重命名/未跟踪/类型冲突，无关修改不阻塞；事务只备份实际修改路径到 `.build` 事务目录并保留元数据，失败回滚并校验，恢复失败明确报告不吞异常，启动识别上次中断事务；禁止 `reset --hard/clean`。Gradle 依赖一致性校验 requests/segno/mutagen/yt-dlp/yt-dlp-ejs。
- GitHub Actions：`.github/workflows/upstream-check.yml` 每日 + 手动触发，只读最新 main 并用静态分类写 Job Summary（版本、分类、协议变化、补丁风险、阻塞），不执行上游代码、不自动合并/推送/发布、无额外密钥、不依赖 DevEco/NDK/Go/HAP。
- 兼容/契约：`tools/host_compat.py --write` 生成 `entry/src/main/ets/generated/Capabilities.ets` 与 `docs/API_INVENTORY.md`；`tools/test_contracts.py`（8 项）离线校验 Python AST 签名/缺失方法与 Go 协议/扩展/未知字段。
