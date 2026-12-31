# 版本发布与记录

[用户更新日志](CHANGELOG.md) · [缺陷清单](BUGS.md) · [发布正文模板](RELEASE_TEMPLATE.md) · [开发状态](STATE.md)

## 三种记录各写什么

| 位置 | 面向谁 | 写法 |
| --- | --- | --- |
| README | 首次使用者 | 下载、当前风险、安装、进度。入口使用 Releases 列表，当前版本链接使用确切标签。 |
| CHANGELOG | 升级用户 | 日期倒序，每版一个标题。按新增、改进、修复、已知问题分组，删除空组。保留历史记录。 |
| STATE 与审查包 | 维护者 | 环境、基线、变更、复现、证据、未测项、阻塞和下一步。完整运行日志单独脱敏归档。 |

开发阶段写在“未发布”。发布时替换为 `## [vX.Y.Z-beta.N](对应标签链接) · YYYY-MM-DD`，另起空的未发布区。日期统一北京时间。正式版本用 vX.Y.Z，预发布用 alpha、beta 或 rc 加递增序号，已有 R 系列标签保持原样。R8.3 等开发轮次放在备注。提交采用 `fix(files): 正确报告删除失败` 这类短标题，正文关联问题号、测试结果和兼容影响。

## 发布顺序

1. 固定候选提交。只凭本轮证据更新 porting_status.json。退化项注明回归和旧证据，不用点击次数替代独立用例。运行下方检查。
2. 用最终 HAP 复测文件保留、图集、限网和恢复。未排除数据丢失风险时先保留草稿。CI 成功不能代替设备验收。
3. 从 [模板](RELEASE_TEMPLATE.md) 复制正文到 GitHub Release 草稿，标题使用 `Harmony Link Downloader vX.Y.Z-beta.N · 主要变化`。写清适配架构、签名、升级风险、证据和限制。预发布勾选 Pre-release。仅在受托发布时公开。
4. 同一目录放下表前三件资产。将 TAG 设为实际标签，在干净的资产目录生成清单。校验文件本身不参与求和。上传后重新下载并校验。已发布的二进制如有变化，另发版本。
5. 回查标签提交、下载链接、文件大小与校验值。README、日志与 Release 一致后关闭对应问题。历史长日志留在原位置供追溯。

| 资产命名 | 用途 |
| --- | --- |
| Harmony-link-downloader-${TAG}-arm64-unsigned.hap | 安装包，签名版按实际情况替换 unsigned |
| Review-${TAG}.md | 验收摘要 |
| Review-${TAG}.zip | 脱敏证据 |
| SHA256SUMS.txt | 上述三件资产的校验值 |

```sh
python3 tools/update_progress.py
python3 tools/update_progress.py --check
python3 tools/check_parity.py
python3 tools/test_bridge.py
node tools/test_resume_service.mjs
git diff --check
```

```sh
# 已进入独立的发布目录，TAG 为实际标签
: "${TAG:?请先设置版本标签}"
shasum -a 256 "Harmony-link-downloader-${TAG}-arm64-unsigned.hap" "Review-${TAG}.md" "Review-${TAG}.zip" > SHA256SUMS.txt &&
shasum -a 256 -c SHA256SUMS.txt
```

## 检查安装包

从仓库根目录运行以下命令。HAP、TAG、PREVIOUS_CODE、SHA256 分别为实际包路径、标签、上一公开版的 versionCode 和已发布的校验值。发布前尚无校验值时省略最后一个参数。R8.2 读取到的版本码为 1000000。

```sh
python3 tools/check_harmony_hap.py "$HAP" --tag "$TAG" --previous-code "$PREVIOUS_CODE" --sha256 "$SHA256"
```

脚本检查包内版本、版本码、网络权限和摘要。另行核对签名、架构、构建模式、关于页和升级安装。发现不一致时修复源配置并重新构建。

## 上传日志与审查包

- 问题反馈使用 [Bug 表单](../.github/ISSUE_TEMPLATE/bug.yml)。只上传复现前后必要片段。公开提交前手动检查截图、录屏与压缩包内所有文件。
- 日志以 UTF-8 JSONL 保存，文件名为 `YYYYMMDD-HHmm-模块-用例ID.log`。每条保留带时区的时间、级别、模块、匿名任务编号、动作、状态变化、错误码与耗时。例子如下。

```json
{"time":"2026-12-31T10:03:12+08:00","level":"INFO","module":"pan","task":"T02","event":"pause","before":"running","after":"paused","reason":"network","code":0,"ms":86}
```

- 证据包包含 summary.md、cases.csv、remaining.md、logs/、screenshots/、recordings/。每行用例记录 ID、构建、设备类别、前置、操作、期望、实测、结论和相对证据路径。结论使用通过、失败、阻塞、未测。动画需视频或关键帧。重试属于同一用例。
- 不公开邮箱、手机号、账号、Cookie、令牌、二维码、验证码、完整链接、私有 Tracker、个人路径、设备序列号及签名材料。不能脱敏就只交文字摘要。HAP、原始日志及审查包不进源码 Git。
