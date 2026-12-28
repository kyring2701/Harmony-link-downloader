# L6：原版 pan-engine 在 HarmonyOS HAP 进程内复用验证

本目录是隔离的 L6 验证工程，不修改正式应用。它把原版 `pan/cmd/pan-engine` 的完整命令服务、队列、下载引擎和 provider 编译为 `libpanengine.so`（c-shared），再经 C++ NAPI 桥接在 HAP 进程内加载和调用。正式应用的 ArkTS、CPython、`liblinkdown.so` 均未改动。

## 设备端已验证结果

环境：HarmonyOS 模拟器 `127.0.0.1:5555`（API 26，arm64），HAP `com.example.panohosl6`，`EntryAbility` 进程内运行，`engineVersion=1.1.0`。

真实公开 Mega 资源：`https://mega.nz/file/2IBEFaqT#cC8wP0RewD4PnZhNz_geTYd7rWeI0NcglmKCvNwvZ4w`

- 原版命令分发经 `libpanl6napi.so` 的 `init` / `invoke(json)` / `pollEvents` / `shutdown` 真实调用；`PanInit` 返回 ready，`PanInvoke` 依次调用了原版 `getSettings`、`saveSettings`、`detect`、`openShare`、`listDir`、`addShareTasks`、`pause`、`resume`、`removeMany`。JSON 参数、返回值和事件协议保持原版。
- `detect` 返回 Mega 分享 `2IBEFaqT`；`openShare` 和 `listDir` 返回真实文件 `Kotkin_Stalin-Stiven-Kotkin-_2_Stalin-Tom-2-V-predchuvstvii-Gitlera-1929-1941.826349.fb2.epub`，大小 `6,423,678` 字节。
- 原版下载引擎在应用私有目录下载完成：`pause` 后状态 `paused`、速度 0、`downloaded=181248` 保持不变，临时文件 `.pandl` 存在；`resume` 后进度重新增长（`246410`）；最终状态 `completed`，`verified=Mega MAC`。
- 落盘文件大小 `6,423,678` 字节；ArkTS 读取沙箱文件计算的 SHA-256 为 `bd4effafd253e6760a553c3db36145fd276838f19fd08121763ba9df0be37acd`，与主机原版引擎基准及设备端结果一致；完成后 `.pandl` 已消失。
- 第二个真实任务收到进度后调用 `removeMany(deleteFile=true)`，返回 `deleted=1` 且 `items[0].kind=partial`、`status=deleted`，收到 `tasks.removed` 事件，取消目录中临时文件和最终文件均不存在。
- 设备报告：`status=PASS`，`progressEvents=318`，`errors=[]`（单次模拟器运行；一次重跑曾遇到 `openShare` 网络超时，再次运行通过）。

以上是模拟器 HAP 进程内的真实调用证据，不等同于真机、压力测试或正式应用接入完成。

## 架构与复用边界

- `libpanl6napi.so`（`entry/src/main/cpp/napi_init.cpp`）通过 `dlopen`/`dlsym` 加载 `libpanengine.so`，只做字符串传递和互斥串行调用，不包含网盘业务逻辑。
- `pan/cmd/pan-engine/ohos_export.go` 是原版模块唯一新增的 Go 文件（`//go:build ohosnapi`）。它复用原 `methods`、`server`、`bridge`、`writer` 及全部事件/命令实现；用 `io.Pipe` 替代 stdin/stdout，并原样返回/转发 JSON 行。没有改动原版 `main.go`、`methods` 表、命令名称或协议。
- 原版 `cmd/pan-engine` 与 `internal/core`、`internal/queue`、`internal/engine`、`internal/share`、`internal/provider/...` 源码未改；`go.mod`、业务 Go 源码在原仓库中均未改动。
- HarmonyOS 无 DPAPI/Windows 密钥存储，`ohos_export.go` 在没有 `PAN_ENGINE_KEY` 时于应用私有 `dataDir` 生成随机 32 字节 `account.key`（0600），用原版 `account.NewKeyProtector`（AES-256-GCM）加密账号；这是包装层平台适配，未替换原账号体系。
- 隔离构建副本把 `go.mod` 的 `go 1.27.0` 和 `vendor/modules.txt` 中高于 1.26.5 的依赖 `go` 指令降到 `go 1.26.0`，以适配当前 OHOS Go 1.26.5；这些修改只发生在 `.build/go-feasibility/pan-vendor/pan`，不提交也不改原 `pan/`。未删除任何上游功能源码。

## 工具链与 TLS

- 工具链：`https://github.com/star4277/ohos-go`，标签 `v1.26.5-beta1`，提交 `19667c7abfc332f848b5bd1f293e4aeb0e9991a9`，报告版本 `go1.26.5 darwin/arm64`；源码许可证 BSD-3-Clause（见 `third_party/go-LICENSE.txt`）。宿主仅用于 `go mod vendor` 的 Go 1.27.5 位于 `.build/toolchains/go-1.27.5`，未替换全局 Go。
- 旧失败路线：普通 Go 交叉编译的 shared library 在设备加载时报 `initial-exec TLS resolves to dynamic definition`。本路线用 OHOS 适配工具链 + `CGO_CFLAGS/CGO_CXXFLAGS=-O2 -g -ftls-model=global-dynamic`、`CGO_LDFLAGS=-Wl,-z,lazy` 和 `-linkmode external -extldflags "-Wl,-z,lazy"` 构建；产物 `libpanengine.so` 经 `llvm-readelf -r` 检查有 `R_AARCH64_TLSDESC` 重定位 1 个、旧 `R_AARCH64_TLS_TPREL64` 0 个，并在 HAP 内成功加载。未改动 Go 运行时/TLS 源码，也未尝试绕过应用沙箱或 execve 限制。

## 构建与复现

工具链与宿主 Go 不在仓库内，可设置 `OHOS_GOROOT`、`HOST_GOROOT` 或使用默认 `.build` 路径。`setup_toolchain.sh` 可按固定提交/标签重建 OHOS 工具链（需已有 Go 1.27.5 自举工具链）；本机复现直接执行：

```bash
cd "$(git rev-parse --show-toplevel)"
# 可选：工具链缺失时重建到 .build（脚本不会改全局 Go）
# experiments/ohos-pan-l6/scripts/setup_toolchain.sh

experiments/ohos-pan-l6/scripts/build.sh
experiments/ohos-pan-l6/scripts/run_emulator_l6.sh
```

`build.sh` 会校验 OHOS Go 版本/提交，在隔离目录同步 `pan/`、执行宿主 `go mod vendor`、降低副本元数据、用 OHOS 工具链构建 `libpanengine.so`，再调用 hvigor 生成未签名调试 HAP。构建日志和产物留在 `.build/go-feasibility/`（不提交）。`run_emulator_l6.sh` 安装启动 HAP、从 hilog 分片重组 `l6-result.json`，要求 `DEVICE_L6_PASS` 并以退出码反映结果。运行需要模拟器在线（`HDC_TARGET` 默认 `127.0.0.1:5555`）及网络访问 Mega；依赖/工具链需预先就绪。

## Provider / 依赖兼容情况（OHOS 编译均通过）

交叉编译 `./internal/provider/... ./internal/engine/... ./internal/share/... ./internal/queue/... ./internal/core/... ./cmd/pan-engine` 全部通过（rc=0），HAP 运行到 `ready` 说明 core 注册全部注册 provider 成功。

| 模块 | 编译/注册 | 本轮运行验证 |
| --- | --- | --- |
| `mega` | 通过 | 真实分享识别、列表、下载、进度、暂停/恢复、校验、取消清理全部通过（无需登录） |
| `direct` | 通过 | 未单独实测 |
| `baidu`、`pan123`、`pikpak`、`quark`、`uc`、`xunlei` | 通过 | 需要账号/登录/Cookie或平台登录流程，本轮未用真实账号验证 |
| `telegram` | 通过 | gotd 依赖编译/注册通过；需要 API 凭据与账号，未做真实登录/传输验证 |
| `torrent` | 通过 | anacrolix/torrent 依赖编译/注册通过；未做真实 BT swarm/DHT 传输验证 |
| `staging` | 通过（内部 staging 辅助包，不是用户注册 provider） | 不适用 |

原生 TLS/NAPI 与 Mega 之外的功能（Telegram 登录、BT UDP/DHT/NAT、网盘账号登录与转存）尚未逐项做设备端测试，不能据此宣称全部兼容已通过。正式应用尚未接入此实验库。

## 本轮原版业务源码修改量

- 新增包装文件：`pan/cmd/pan-engine/ohos_export.go`（C ABI/NAPI 桥接与私有目录密钥保护），未修改任何既有 `pan/**/*.go` 文件。
- 未修改 `pan/go.mod`、`pan/internal/**`、原版协议或 provider 源码。
- 实验应用外壳/NAPI 封装/TypeScript 页面仅存在于本隔离目录。
