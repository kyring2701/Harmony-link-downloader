# STATE — 2026-12-28（正式接入 Go 网盘引擎）

## 环境与基线
- 仓库 `/Users/jikaiyue/Documents/linkdown`，分支 `main`，L6 起点 `0426546`；`移植复盘.txt` 为用户文件，保留且不提交。
- 模拟器 `127.0.0.1:5555`（API 26）；构建 `tools/build_quiet.sh`，Go 增量构建 `tools/build_pan_engine.sh`，安装 `tools/install_debug.sh 127.0.0.1:5555`；日志在 `.build/logs/`（不提交）。
- 正式应用同进程双内核：`Index.ets → PythonBridge/DownloadService → liblinkdown.so → CPython 3.12.16 → python/bridge.py → 上游 android_bridge/app.core/yt-dlp`；`Index.ets → PanService/PanBridge → libpanbridge.so（pan_napi.cpp）→ libpanengine.so（原版 Go pan-engine，ohosnapi）`。合流继续使用 AVMuxer/AVDemuxer。

## 本轮已完成并验证（模拟器）
- **正式 HAP 接入 Go**：最小化复用 L6 NAPI（`pan_napi.cpp`、`types/libpanbridge`、`tools/build_pan_engine.sh`，隔离构建副本，不修改上游 `go.mod`/原版业务包），`entry/libs/arm64-v8a/libpanengine.so` 随 HAP 打包；Go 引擎按需 `init/invoke/pollEvents/shutdown`，AssetStore 生成 32 字节安装级密钥经 `PAN_ENGINE_KEY` 交给原版 `account.Protector`，失败时回退沙箱 `account.key`；`EntryAbility.onDestroy` 释放引擎。正式 HAP 63,252,719 字节（接入前文档记录 ~29.10MB，+34.15MB）。
- **Mega 真实链路（正式 UI）**：真实公开 Mega 分享在首页自动识别并进入网盘页；`detect/openShare/listDir` 显示真实文件列表（6.1MB EPUB）；用户通过正式 UI 选中并批量加入下载任务；任务页实时显示 Go 进度/速度/大小；暂停、继续、取消并清理、删除任务与文件、完成后打开预览、导出/另存为（异步复制，已导出文件）均验证；完成后原版 `Mega MAC` 校验通过；网络/错误重试入口由原版事件驱动。
- **任务生命周与共存**：Go 队列持久化，应用重启后自动重新同步任务并显示完成结果与校验；下载中按 Home 退后台 5 秒后返回，任务已完成且校验通过；Python 直链解析/下载在最终 HAP 正常完成，并与 Go 任务同进程执行、互不停止（独立任务来源前缀 `py-` / Go 任务 ID，统一任务页展示，后台连续任务按两类活跃状态共同判断）。
- **事件队列/导出加固**：`ohos_export.go` 对 `nativeEventPipe` 增加 512 条积压上限、单次 drain 256 条，积压时按任务合并 progress 但保留全部非进度关键事件；手动导出改为异步 `fs.copyFile` 且不对目标预先 TRUNC，失败关闭 fd 并提示存储/目标错误；Python 自动另存继续用 `uniqueExportName` 自动追加 (1)/(2) 防覆盖。
- **原版命令复用**：正式 UI 已调用 `detect/openShare/listDir/addShareTasks/closeShare/listTasks/getSettings/accounts/startQR/pollQR/logout/refreshAccount/pause/pauseAll/resume/resumeAll/removeMany/clearCompleted/retryFailed/submitCaptcha/cancelCaptcha/pendingCaptchas`；原版业务源码修改 0 行（仅 `pan/cmd/pan-engine/ohos_export.go` 移植/事件桥接层改动）。
- **Provider 状态**：Mega 模拟器真实解析/浏览/下载/暂停恢复/校验/清理/后台/重启验证通过；baidu、pan123、quark、uc、xunlei、pikpak 已在 Go 引擎编译注册并显示账号状态，原版扫码/授权登录命令入口已接 UI（`startQR/pollQR/logout/refreshAccount`），真实账号登录与下载未验证（需授权账号）；Telegram/BT 保留原版注册与命令接口，正式 UI 的文件列表/选择/实际下载/Telegram 登录浏览未接入未测试。首页视频/普通直链继续走 Python，网盘域名与 magnet/.torrent 走 Go detect；磁力/种子完整选择下载 UI 待接。

## 当前产物与测试
- 最新 HAP：`entry/build/default/outputs/default/entry-default-unsigned.hap`（63,252,719 bytes）；PY_REV `py-91032a6025ca`。
- `python3 tools/check_parity.py` 通过（91 rows/6 groups）；`python3 tools/test_bridge.py` 18 checks pass。
- 模拟器设备内保留 Python 已完成任务与 Go 已完成任务/文件（测试用）；日志/截图/临时 UI dump 不入库。

## 下一步
1. 真机验收（签名、后台长时/锁屏/进程回收、真实登录/分享、后台大文件/多任务/网络切换、功耗、通知权限与完成通知可视化确认）。
2. 其他网盘真实账号扫码与下载验证、凭据保护去留/回退可观测性。
3. 磁力/本地种子文件列表与选择、BT 真实下载、Telegram 登录及文件浏览；原版剩余 UI/设置/视频高级能力。
4. 已知限制：Go 官方工具链停在 1.26.5-beta1；Mega 外的网盘未做完整真实链路验证；Python 自动另存的 1MB 分块复制仍为同步执行（仅导出新增唯一文件名场景），手动导出已异步。
