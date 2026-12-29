# BUILD — 构建、运行与测试

## 环境
- macOS，DevEco Studio 默认 `/Applications/DevEco-Studio.app`（可用 `DEVECO_STUDIO_HOME` 指向 `.../Contents` 覆盖）。
- SDK API 26（`Contents/sdk/default/openharmony`）、内置 JBR、hvigor、ohpm、Node.js、NDK clang；主机 `python3`、`unzip`、`zip`；git。
- 自检：`tools/check_env.sh`（只读；无在线设备只报告 INFO，不失败；缺主机 Go 仅 WARN）。

## 构建
```bash
tools/build_quiet.sh        # 默认：只打印结果/产物大小，失败打印前几条错误
tools/build_hap.sh          # 直接构建；保留完整日志路径提示
```
- 产物：`entry/build/default/outputs/default/entry-default-unsigned.hap`（未签名，模拟器开发包）。
- 日志：`.build/logs/hvigor-latest.log`（完整 hvigor 输出）、`.build/logs/build-quiet-latest.log`、`.build/logs/python-repack.log`、`.build/logs/ohpm.log`；`.build/` 已被 `.gitignore` 忽略，不提交。
- `build_hap.sh` 在编译成功后若 `PackageHap` 因 hvigor 找不到系统 Java 失败，使用 DevEco JBR 直接运行 `app_packing_tool.jar` 完成打包；不要移除该兜底。
- `dist/link-downloader-harmonyos-dev-unsigned.hap` 是本地旧版包且被 git 忽略，不代表最新构建；交付前如需更新应主动重新生成并说明。

## Python 运行时打包
- 运行时 zip：`entry/src/main/resources/rawfile/python312.zip`（约 7.0 MB，含 CPython 3.12 标准库、yt-dlp、第三方包与 CA；与 `entry/libs/arm64-v8a` 原生库同为必保资产）。`tools/build_hap.sh` 每次通过 `tools/repack_python_zip.sh` 调用 `tools/python_pack.py`；输入哈希一致时跳过，无源码变化不改写 ZIP 二进制。
- 管理范围：静态解析 `android/app/build.gradle.kts` 中 `syncPythonCore` 的显式共享文件、`app/` 下 `core/*.py` 通配规则、字体与声明资源、整个 Android Python Bridge 源目录、`python/bridge.py`、`app/_bundled.py`；依赖版本与 `upstream.lock.json`、Gradle 声明须一致，并做 Python 3.12 语法检查（不执行 Gradle/不重建 CPython）。
- 实现：仅替换此前记录在 ZIP 内 `lib/python3.12/site-packages/.ohos_managed.json` 清单中的受管条目，保留运行时/第三方内容；固定时间戳与顺序、去重、临时文件原子替换并校验 SHA-256；自动维护 `python_rev.txt` 与 `PythonRev.ets`。清单缺失/格式异常/文件缺失/规则异常直接报错；首次启动仍只替换 `filesDir/python`，不触碰根部用户数据。
- 手动：`tools/repack_python_zip.sh`（`--check` 仅校验，`--verify-hap <hap>` 校验包内 `resources/rawfile/python312.zip` 与 `python_rev.txt` 是否与目标一致，`--print-rev`）。

## 上游同步、补丁与 Go 兼容
- 版本锁定与同步：`python3 tools/upstream.py check | verify | sync --dry-run | sync --commit <SHA>`；仅自动同步普通共享 Python、Android Bridge、Go Provider/业务逻辑；补丁命中自动重生成 3 个受控补丁（`patches/`），其他变化/冲突/依赖变化/许可等阻断并整体回滚。详见 `docs/UPSTREAM.md`。
- Go 构建：`tools/build_pan_engine.sh` 先调用 `tools/pan_build_cache.py guard-go`，未来超出已隔离验证范围的 Go 版本声明直接阻止；缓存键覆盖 `pan/` 源码、`go.mod/go.sum/vendor`、工具链与构建脚本/参数/补丁，命中仍校验目标与清单 SHA-256。清单在 `.build/ohos-pan-build/<key>.sha256`。

## 离线测试
```bash
python3 tools/test_bridge.py      # fake android_bridge 验证 JSON 协议/事件/取消/错误处理（18 项，通过）
python3 tools/test_link_extract.py # 离线链接提取 20 例（通过）
/Applications/DevEco-Studio.app/Contents/tools/node/bin/node tools/test_store.mjs  # 任务 store 自动测试 54 assertions（通过）
python3 tools/check_parity.py     # 校验 PARITY.md 与提取计数
python3 tools/test_upstream.py    # 离线同步/打包/补丁/Go 缓存 21 项（临时目录，不动真实工作区）
python3 tools/check_parity.py --extract   # 同步 docs/parity_inventory.json
tools/check_diff.sh               # git 改动面、diff --check、危险产物警告
tools/smoke_test.sh               # 先离线校验（parity/zip/PY_REV），再视设备情况启动
```
`smoke_test.sh` 退出码：0 通过；1 失败；2 无在线 hdc 目标（离线检查已通过）。不要将其当作完整功能回归。

## 模拟器后台下载验收（本轮实测记录）
- 本地限速 HTTP 测试服务（host 端口 8765，约 930KB/s，140MiB mp4），模拟器解析并下载 `http://<host-ip>:8765/big.mp4`；首次请求通知授权时在系统弹窗点允许。
- `uitest uiInput keyEvent Home` 切到桌面保持 >60s，用 `hdc shell wc -c /data/app/el2/100/base/com.videodl.app/haps/entry/files/downloads/<task>/big.mp4.mp4.part` 采样（本轮两次：23.4→93.4MB、32.6→92.3MB）；重进应用恢复进度并完成。
- 通知栏：`hdc shell uitest uiInput swipe 660 5 660 1500 400`。设备测试数据/日志在 `.build/logs/`，不提交。

## 安装与设备测试（当前阶段：模拟器）
- 需先启动 DevEco 模拟器；用 `tools/check_env.sh` 确认 `INFO hdc online`。
- `tools/install_debug.sh [target]`：默认取第一个在线 hdc 目标，安装 `entry/build/.../entry-default-unsigned.hap` 并 `aa start -b com.videodl.app -a EntryAbility`；无在线目标返回 2。
- 手动等价命令：
  ```bash
  HDC=/Applications/DevEco-Studio.app/Contents/sdk/default/openharmony/toolchains/hdc
  "$HDC" list targets
  "$HDC" -t <serial> install -r entry/build/default/outputs/default/entry-default-unsigned.hap
  "$HDC" -t <serial> shell aa start -b com.videodl.app -a EntryAbility
  ```
- 真机需签名。2026-12-29，项目维护者反馈已完成真机测试，本次测试范围内结果与模拟器一致。尚未提供逐项用例、机型及日志，因此逐项真机验证数量仍按已有证据统计。

## DSH 环境（只读核查结论）
- DSH `0.4.0-rc.1`，profile `desktop`（`~/.dsh/profiles/desktop`）；CLI：`/Applications/DeepSeek Harness.app/Contents/Resources/runtime/cli/bin/dsh`（不在 PATH）。
- 官方 compaction-basic、tool-result-pruner、token-meter、session-stats、ui-trajectory 已由基础 bundle/当前会话加载；未改 profile、无待重启配置。不要把 `@deepseek-ai/*` 重复安装为插件。
