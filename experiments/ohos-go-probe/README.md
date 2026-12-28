# OpenHarmony Go 原生库可行性探针

这是一个隔离的最小验证工程，不修改正式应用的 ArkTS、CPython 或 `liblinkdown.so`。

## 已验证结果

在 HarmonyOS 模拟器（API 26.0.0，arm64，`127.0.0.1:5555`）的
`com.example.goohosverify` HAP 应用进程内，ArkTS 通过 NAPI 调用
`libprobenapi.so`，后者 `dlopen` 并调用 `libgoohosprobe.so`：

- `dlopen(RTLD_NOW | RTLD_LOCAL)` 成功，10 个 C ABI 符号全部解析。
- `GoProbeAdd` 1000 次、不同线程调用、`GoProbeCounter` 从 4 个 C++ 线程
  并发调用 2000 次均正确。
- UTF-8 字符串往返（中文与 emoji）成功；5000 次 2048 字节分配/回传后经
  `GoProbeFree` 释放，未崩溃。
- 8 个 Go goroutine、每个 2000 次原子累加，总数 16000。
- Go `net/http` 对 `https://example.com/` 的 HTTPS GET 返回 HTTP 200。
- Go 在应用 `filesDir` 内写入、读回、比对并删除文件成功。
- 直接复用原版 `pan/internal/share/detect.go` 与 `share.go`（未修改），
  `share.Detect` 实际返回了 torrent、quark、baidu 三条有效结果。
- 设备日志最终行为 `PROBE_RESULT=PASS`。

以上是模拟器单次运行证据，不等同于真机验证或长时间稳定性测试。

## 工具链

- 源码：`https://github.com/star4277/ohos-go`，标签 `v1.26.5-beta1`，
  提交 `19667c7abfc332f848b5bd1f293e4aeb0e9991a9`。
- 许可证：Go 项目 BSD-3-Clause（见 `third_party/go-LICENSE.txt`）。
- 自举编译器：项目本地 `.build/toolchains/go-1.27.5`（Go 1.27.5 darwin/arm64）。
- 产物报告：`go version go1.26.5 darwin/arm64`；目标 `GOOS=openharmony GOARCH=arm64`；
  运行时在 HAP 内报告 `runtime=linux/arm64`，与 OHOS Go 端口逻辑一致。
- 本机全局 Go 环境未改变。工具链检出位置由 `OHOS_GOROOT` 指定，默认是
  `.build/go-feasibility/toolchains/ohos-go-1.26.5`。

## 复现构建

```bash
cd "$(git rev-parse --show-toplevel)"
experiments/ohos-go-probe/scripts/build.sh
experiments/ohos-go-probe/scripts/run_emulator_probe.sh
```

运行脚本要求模拟器已启动并连接 `127.0.0.1:5555`，可用 `HDC_TARGET` 覆盖。
HAP 是模拟器可安装的未签名 debug HAP。

Go 库关键构建参数：

```text
CGO_ENABLED=1 GOOS=openharmony GOARCH=arm64
CGO_CFLAGS="-O2 -g -ftls-model=global-dynamic"
CGO_LDFLAGS="-Wl,-z,lazy"
go build -buildmode=c-shared -trimpath \
  -ldflags='-s -w -checklinkname=0 -linkmode external -extldflags "-Wl,-z,lazy"' \
  -o libgoohosprobe.so .
```

CC/CXX 是 DevEco SDK 的
`aarch64-unknown-linux-ohos-clang` / `aarch64-unknown-linux-ohos-clang++`。
完整的局部环境变量见 `scripts/build.sh`。

与旧失败路线的区别：探针产物经 `llvm-readelf` 检查有 `R_AARCH64_TLSDESC`
重定位，没有旧的 `R_AARCH64_TLS_TPREL64`（initial-exec）重定位。旧失败是
普通 Go 1.27.5 目标产物在设备 musl 动态加载时无法解析 initial-exec TLS；
本次改用针对 OpenHarmony 适配过的 Go 源码。

## 原版业务源码边界

`entry/src/main/cpp/go/share/detect.go` 与 `share.go` 是从
`pan/internal/share/` 逐字节复制的原版文件。构建脚本用 `cmp` 强制校验
二者未改动。其余 Go 包装代码只负责把 C ABI 调用转给 `share.Detect`。
`stage.go` 需要 `pan/internal/engine`，未包含在这个最小探针中。

## 后续（L6 已接续）

- 本文 L5 只覆盖最小探针。L6 在 `../ohos-pan-l6` 保持同一 Go 1.26.5 OHOS 工具链，
  通过隔离副本 vendor 与 go 指令元数据适配，完整编译原版 `pan-engine` 并在模拟器 HAP
  进程内完成原版 Mega 分享识别、下载、进度、暂停/恢复、`Mega MAC`/SHA-256 校验和取消清理；
  详见 [L6 README](../ohos-pan-l6/README.md)。
- 尚未覆盖：真机、签名发布包、长时间压力测试、需登录的其他 provider、Telegram 真实登录、
  BT 真实 swarm/DHT 传输及正式应用接入。
