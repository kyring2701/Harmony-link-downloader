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
- 源文件：`python/bridge.py`；运行时 zip：`entry/src/main/resources/rawfile/python312.zip`（约 7.0 MB，含 CPython 标准库、yt-dlp、上游 Python 包与 CA；与 `entry/libs/arm64-v8a` 原生库同为必保资产）。
- `tools/build_hap.sh` 会比较 zip 内 `lib/python3.12/site-packages/bridge.py` 与仓库源文件；不同或生成文件缺失时自动调用 `tools/repack_python_zip.sh`。
- 手动重打：`tools/repack_python_zip.sh`。脚本仅依赖现有 rawfile zip + 主机 `python3`，确定性重写并输出 `python_rev.txt`、`entry/src/main/ets/generated/PythonRev.ets`；不再使用 `/tmp/ohos_py_stage`，也不需手工改版本。
- 首次启动/版本变化：仅重新解压 `filesDir/python` 并写 `.rev_<PY_REV>`；`filesDir` 根的设置、历史、任务、凭据、下载文件保持不变。当前 rev 为 `py-91032a6025ca`（以 `PythonRev.ets` 为准）。

## 离线测试
```bash
python3 tools/test_bridge.py      # fake android_bridge 验证 JSON 协议/事件/取消/错误处理（18 项，通过）
python3 tools/test_link_extract.py # 离线链接提取 20 例（通过）
/Applications/DevEco-Studio.app/Contents/tools/node/bin/node tools/test_store.mjs  # 任务 store 自动测试 54 assertions（通过）
python3 tools/check_parity.py     # 校验 PARITY.md 与提取计数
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
