# R3 可复用接口清单（脚本生成）

生成：`python3 tools/host_compat.py --write`；来源为真实上游 AST、Go 命令注册表与 ArkTS 调用点。

## Python（android_bridge / 关键共享模块）

| 方法 | 源文件 | 签名 | ArkTS 调用 | 限制 |
|---|---|---|---|---|
| `DownloadManager._build_opts` | `app/core/manager.py` | `(self, task, logger)` | 否 | 内部/补丁依赖 |
| `DownloadManager._extract_audio` | `app/core/manager.py` | `(self, task, source)` | 否 | 内部/补丁依赖 |
| `_phone_options` | `android/app/src/main/python/bridge_formats.py` | `(info)` | 否 | 内部/补丁依赖 |
| `bili_logout` | `android/app/src/main/python/bridge_login.py` | `()` | 是 | 已调用 |
| `bili_status` | `android/app/src/main/python/bridge_login.py` | `()` | 是 | 已调用 |
| `collection_entries` | `android/app/src/main/python/bridge_parse.py` | `(key)` | 是 | 已调用 |
| `collection_more` | `android/app/src/main/python/bridge_parse.py` | `(key, source, cursor, urls)` | 是 | 已调用 |
| `comments_fetch` | `android/app/src/main/python/bridge_comments.py` | `(url, opts_json, out_root, callback, yt_key='')` | 否 | 未接入 |
| `cover` | `android/app/src/main/python/bridge_extras.py` | `(key, out_dir, callback=None)` | 是 | 已调用 |
| `direct_media_url` | `android/app/src/main/python/android_bridge.py` | `(key, choice)` | 否 | 未接入 |
| `download` | `android/app/src/main/python/bridge_download.py` | `(key, index, out_dir, callback, want_subs=True, pick='')` | 是 | 已调用 |
| `fastdl.set_rate_limit` | `app/fastdl.py` | `(bytes_per_sec)` | 否 | 内部/补丁依赖 |
| `history_add` | `android/app/src/main/python/bridge_history.py` | `(key, index, uri, size, suffix='', outputs='')` | 否 | 未接入 |
| `history_clear` | `android/app/src/main/python/bridge_history.py` | `()` | 是 | 已调用 |
| `history_delete` | `android/app/src/main/python/bridge_history.py` | `(row_id)` | 是 | 已调用 |
| `history_list` | `android/app/src/main/python/bridge_history.py` | `(search='', section=-1, limit=500)` | 是 | 已调用 |
| `history_sections` | `android/app/src/main/python/bridge_history.py` | `()` | 是 | 已调用 |
| `init` | `android/app/src/main/python/android_bridge.py` | `(files_dir, cache_dir, crypto=None)` | 是 | 已调用 |
| `parse` | `android/app/src/main/python/bridge_parse.py` | `(url, probe=True, note=None, playlet='', private_pick='')` | 是 | 已调用 |
| `parse_clear` | `android/app/src/main/python/bridge_history.py` | `(kind='')` | 是 | 已调用 |
| `parse_counts` | `android/app/src/main/python/bridge_history.py` | `()` | 是 | 已调用 |
| `parse_delete` | `android/app/src/main/python/bridge_history.py` | `(row_id)` | 是 | 已调用 |
| `parse_list` | `android/app/src/main/python/bridge_history.py` | `(search='', kind='', section=-1, limit=500)` | 是 | 已调用 |
| `preload` | `android/app/src/main/python/android_bridge.py` | `()` | 否 | 未接入 |
| `qr_poll` | `android/app/src/main/python/bridge_login.py` | `()` | 是 | 已调用 |
| `qr_start` | `android/app/src/main/python/bridge_login.py` | `(out_png)` | 是 | 已调用 |
| `release_result` | `android/app/src/main/python/android_bridge.py` | `(key)` | 否 | 未接入 |
| `retain_result` | `android/app/src/main/python/android_bridge.py` | `(key)` | 否 | 未接入 |
| `set_codec_pref` | `android/app/src/main/python/android_bridge.py` | `(pref)` | 是 | 已调用 |
| `set_connections` | `android/app/src/main/python/android_bridge.py` | `(n)` | 是 | 已调用 |
| `set_media_caps` | `android/app/src/main/python/android_bridge.py` | `(caps)` | 否 | 未接入 |
| `set_show_hdr` | `android/app/src/main/python/android_bridge.py` | `(on)` | 是 | 已调用 |

## Go（pan-engine 命令）

| 命令 | 源文件 | ArkTS 调用 | 能力/限制 |
|---|---|---|---|
| `accounts` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `addShareTasks` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `cancel` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `cancelCaptcha` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `clearCompleted` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `closeShare` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `debugStacks` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `detect` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `downloadNote` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `getSettings` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `listDir` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `listTasks` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `listTree` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `loginToken` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `logout` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `openShare` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `pause` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `pauseAll` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `pauseMany` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `pendingCaptchas` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `ping` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `pollQR` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `refreshAccount` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `refreshCaptcha` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `removeMany` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `resume` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `resumeAll` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `resumeMany` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `retryFailed` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `saveMagnet` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `saveSettings` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `setSpeedBudget` | `pan/cmd/pan-engine/main.go` | 是 | 可选扩展；旧引擎缺失时降级，不进 protocol.json |
| `shutdown` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `stageNote` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎 |
| `startQR` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `submitCaptcha` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |
| `tgCancelLogin` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgClose` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgConfig` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgDetect` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgDialogs` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgDownload` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgLoginQR` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgLoginState` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgLogout` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgOpen` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgPassword` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgResendCode` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgScan` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgSendCode` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgSetApi` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgSignIn` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgStatus` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `tgThumbs` | `pan/cmd/pan-engine/main.go` | 否 | 协议基线；需 Go 1.1.0 引擎；Telegram 暂缓开放 |
| `xunleiWebReply` | `pan/cmd/pan-engine/main.go` | 是 | 协议基线；需 Go 1.1.0 引擎 |

## 能力与 Provider 摘要

- Python 可用：`true`；白名单：DownloadManager._build_opts, DownloadManager._extract_audio, _phone_options, bili_logout, bili_status, collection_entries, collection_more, comments_fetch, cover, direct_media_url, download, fastdl.set_rate_limit, history_add, history_clear, history_delete, history_list, history_sections, init, parse, parse_clear, parse_counts, parse_delete, parse_list, preload, qr_poll, qr_start, release_result, retain_result, set_codec_pref, set_connections, set_media_caps, set_show_hdr
- Go 可用：`true`；protocol 版本：`1.1.0`；基线命令 54 个，扩展 setSpeedBudget
- Provider 开放：baidu, direct, mega, pan123, pikpak, quark, torrent；暂缓：telegram, uc, xunlei；未知 Provider 默认不开放
- 运行时检查：`Capabilities` 读取生成清单；仅桥接 ready 后使用，不启动引擎初始化，不高频轮询。
