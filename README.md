# PicNest

<img src="Resources/PicNest-preview.png" width="128" alt="PicNest 图标" />

用于七牛云与 Markdown 笔记的 macOS 原生图床工具。SwiftUI + AppKit，无第三方运行时依赖。首次使用需自行填写 Bucket、区域、访问域名及密钥，不预填个人域名；上传请求固定使用七牛 HTTPS 接口。

从 [GitHub Releases](https://github.com/leafhao/PicNest/releases/latest) 下载通用 DMG，打开后将 PicNest 拖入「应用程序」。同一个安装包适用于 Apple 芯片和 Intel Mac，最低要求 macOS 13。标有 `unnotarized` 的安装包未经 Apple 公证，首次运行时 macOS 可能要求手动批准。

## 开始使用

1. 打开 `PicNest.app`，点击左下角「设置」。
2. 填写 Bucket、存储区域、AccessKey、SecretKey。确认访问域名和目录前缀。
3. 点击「保存并测试连接」，确认上传一张由 App 生成的小图。测试会分别检查上传与域名访问。测试图保留在 `notes/leafimage-test/年/月/` 下；应用不执行云端删除。
4. 按 `⌃⇧⌘4` 截图到剪贴板，切到 PicNest 主窗口按 `⌘V` 即可上传。成功后在 Obsidian 中粘贴 Markdown。也可在任意应用中使用全局快捷键 `⇧⌘P` 上传。

也可在 Finder 中复制图片后按上传快捷键，或拖入主窗口、点击「选择文件」。一次最多 100 张，单张最大 50 MB。队列顺序上传；批量完成后按选择顺序复制成功项，失败项可单独重试。

菜单栏中可以上传剪贴板、选择文件和复制最近链接。关闭窗口不会退出 App。全局快捷键可在设置中录制；注册冲突会显示错误。开机启动和系统通知需要在设置中主动开启。启用开机启动后系统可能要求在「登录项」中允许。

「设置 → 通用 → 在 Dock 中显示」可即时切换并自动记住。关闭后不显示 Dock 图标，也不出现在 ⌘Tab 中；下次启动仅驻留菜单栏，不自动弹出主窗口。菜单栏仍可打开主窗口、迷你窗口和设置，上传与全局快捷键照常可用。重新打开此开关可恢复 Dock 图标。首次使用默认显示 Dock，显示偏好独立保存在 UserDefaults，无需先配置七牛或保存连接设置。

此开关控制应用的运行图标。若之前被固定到 Dock 或留在「最近使用的应用」区域，系统保存的快捷入口可能仍在；可右键该图标，在「选项」中选择「从 Dock 中移除」。无需关闭系统的整个最近应用功能。PicNest 不自动修改用户的 Dock 排列。

主窗口的 `⌘V` 与「编辑 → 粘贴」均支持截图和 Finder 中复制的图片文件。搜索框、设置页及密钥输入框仍使用系统文字粘贴；若光标在搜索框中，先点击上传区域再粘贴上传。

## 迷你窗口

点击主窗口右上角的迷你窗口按钮，或在菜单栏面板选择「迷你窗口」，也可按 `⌘2`。迷你窗口独立留在桌面上，默认置顶；点图钉可取消置顶，位置和置顶偏好会记住。

- 支持拖放、`⌘V`、上传剪贴板和选择图片。
- 显示当前上传进度，可取消当前任务、重试最近失败的任务。
- 显示最近上传的缩略图，一键复制链接。
- 点右上角展开按钮或按 `⌘1` 返回主窗口。切换视图或关闭窗口都不会停止上传，队列和历史完全共用。
- 普通错误直接在迷你窗口内显示；缺少七牛配置时打开主窗口的设置。

`⌘1` / `⌘2` 是应用内快捷键。全局上传仍使用设置中的快捷键，默认 `⇧⌘P`。

## 功能与行为

- 原图上传；可选最长边限制、JPEG 压缩。HEIC、TIFF、BMP 转为 PNG，GIF/动画保持原字节；不把透明 PNG 转成 JPEG。
- 支持 Markdown、URL、HTML；原文件名作为图片说明，对路径和特殊字符正确转义。
- 采用 `目录/年/月/UUID.扩展名`，上传凭证限定对象且 `insertOnly=1`，不覆盖云端现有文件。
- 历史记录可搜索、多选复制、浏览器打开；右键可「使用当前域名复制」。历史保留原来的 Bucket、Key 和域名。
- 「移除本地记录」不删除云端图片，也不修改笔记。
- 失败与取消的任务保留待上传副本。正常重试使用相同 Key；如果之前服务端实际已收完，七牛会返回已存在，可选择「新建副本重试」。这可能保留两个云端副本，但不会覆盖已有图片。
- 重启后，未完成任务标记为待手动重试，不自动发送。成功上传且历史落盘后清理原始待上传副本，保留缩略图。

第一版要求图片可通过配置的 HTTP 或 HTTPS 域名公开访问。HTTPS 模式要求有效证书，不跳过证书校验；HTTP 仅用于兼容公开图片链接。证书修好后可在设置中切换到 HTTPS，右键历史记录使用当前域名复制。暂不提供私有空间签名下载、云端列表/删除、多云服务、笔记扫描、Obsidian 内直接粘贴自动上传。默认图片处理关闭时，原图片元数据也会保留。

## 名称与图标

0.1.7 起更名为 PicNest。图标由单张照片卡片和一条承托弧线构成，呼应“图片的小窝”；菜单栏采用相同轮廓的单色版。应用名称、窗口、通知及安装包同步更新。数据目录和源码模块名保留旧名称以兼容既有文件。个人旧版安装若有不同的应用身份，可通过不进入版本控制的 `.local-build.plist` 指定 `BundleIdentifier` 和 `KeychainService`，保留既有偏好与钥匙串条目。安装脚本备份并替换旧的 LeafImage.app，仅保留 PicNest.app 安装入口。

## 数据与凭据

本地数据目录：`~/Library/Application Support/LeafImage/`

| 文件或目录 | 用途 |
| --- | --- |
| `settings.json` | 非敏感配置 |
| `history.json` | 上传任务与历史 |
| `Staging/` | 待上传、失败和取消任务的图片副本 |
| `Thumbnails/` | 本地缩略图 |

凭据存储于 macOS 钥匙串，服务名默认由应用 bundle identifier 派生，不写入上述 JSON。图片从本机直接上传到所选七牛区域，不经过额外服务器。配置、图片和历史不包含遥测上传。读取历史失败时会停止写入，以保留原文件供恢复。

启动和打开设置不会读取密钥。上传时授权成功后，密钥仅在本次进程内缓存，批量上传不会每张都读钥匙串；并发请求合并为一次读取，拒绝授权后也不会自动反复弹框。读取在后台执行，窗口保持响应。设置中的密钥字段默认留空，已有密钥时留空保存会保留原值；修改时须同时填写两项。

系统钥匙串授权框中的密码由 macOS 验证，通常是 Mac 登录密码，PicNest 不会收到或发送该密码。从旧临时签名迁移后，第一次读取旧密钥仍可能需要系统授权；「允许」为单次授权，「始终允许」可记住这个 App 身份。没有改为明文文件存储，也没有扩大钥匙串访问权限。

## 构建与安装

要求 macOS 13+、Swift 6 工具链。此版本在 Apple Silicon / macOS 27.0.1 上验证。构建脚本优先使用 `/Applications/Xcode.app` 的工具链；新 SDK 的 SwiftUI 宏需要完整 Xcode。

```sh
./test.sh
./build.sh
./build.sh --install
```

产物在 `build/PicNest.app`。安装到 `/Applications/PicNest.app`；若应用已存在，安装脚本先备份到 `build/previous/`。安装前需退出正在运行的 PicNest。

从 0.1.5 起使用本机 Apple Development 证书签名，并在 `.signing-identity` 中记住证书指纹（不含私钥，且不加入版本控制）。构建脚本接受 `PICNEST_SIGN_IDENTITY`（兼容 `LEAFIMAGE_SIGN_IDENTITY`）；找不到证书时会停止，不再静默回退到每次构建身份变化的 ad-hoc 签名。克隆仓库后需使用自己的有效开发签名身份，图标由源码自动生成。这是开发签名，不含 Developer ID 公证；分发给其他 Mac 前应使用正式分发签名、公证流程。源码支持按主机架构编译，当前已在 arm64 上验证。

## 打包与发布

运行 `./scripts/package-dmg.sh` 可生成通用 DMG 及 SHA-256 校验文件，产物位于 `build/distribution/`。分发构建使用仓库中的通用应用 ID，忽略本机的身份覆盖和开发证书。

推送到 `main` 后，GitHub Actions 会在对应运行的 Artifacts 中提供 DMG。发布新版本时，更新 `Info.plist` 中的版本和构建号，提交后推送与版本一致的标签（如 `v0.1.9`）。标签工作流完成后会创建 GitHub Release，并上传 DMG 和校验文件。

自动构建使用临时签名。已有用于公开分发的 Developer ID Application 证书与 `notarytool` 钥匙串配置时，运行打包脚本前设置 `PICNEST_DEVELOPER_ID` 和 `PICNEST_NOTARY_PROFILE`，脚本会签名、公证并附上公证票据。

## 模块

| 模块 | 职责 |
| --- | --- |
| `LeafImageCore/Models.swift` | 配置、历史、命名与链接格式 |
| `LeafImageCore/Qiniu.swift` | HMAC-SHA1 上传凭证、multipart 上传、进度和访问检查 |
| `LeafImageCore/ImageProcessor.swift` | 格式识别、转换、缩略图、缩放与压缩 |
| `LeafImageCore/Repository.swift` | 原子持久化、待上传文件与恢复 |
| `LeafImage/AppModel.swift` | 队列、批次、重试、取消、剪贴板与应用状态 |
| `LeafImage/SystemServices.swift` | 钥匙串、全局快捷键、图片输入 |
| `LeafImage/Views.swift` | 主窗口与菜单栏 |
| `LeafImage/SettingsView.swift` | 设置与快捷键录制 |
| `LeafImage/LeafImageApp.swift` | 窗口生命周期与应用菜单 |

自动化测试覆盖独立 HMAC 测试向量、路径编码、Markdown/HTML 转义、配置校验、二进制表单、持久化恢复、透明图片缩放、GIF 保真，以及模拟 HTTP 上传成功、异常响应和域名访问失败。真实七牛账号的连通性需填写有效凭据后通过 App 的测试上传验证。

七牛协议依据：[上传凭证](https://developer.qiniu.com/kodo/manual/upload-token)、[上传策略](https://developer.qiniu.com/kodo/manual/put-policy)、[直传文件](https://developer.qiniu.com/kodo/api/upload)、[区域端点](https://developer.qiniu.com/kodo/1671/region-endpoint-fq)。

## 仓库隐私边界

示例及测试仅使用 `example.com` 域名与虚构凭据。实际 Bucket、访问域名、密钥、个人签名身份和本机路径不得写入源码、文档、提交说明或发布附件。用户配置保存在本机；`.local-build.plist`、`.signing-identity`、构建产物及日志均被 Git 忽略。个人签名安装包可能包含证书身份信息，不作为仓库附件发布。提交使用 GitHub 提供的 noreply 邮箱。
