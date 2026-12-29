# 安心打开（TrustDrop）

[![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?style=flat-square&logo=apple&logoColor=white)](#快速开始)
[![Swift 5](https://img.shields.io/badge/Swift-5-F05138?style=flat-square&logo=swift&logoColor=white)](#构建测试与打包)
[![GitHub release](https://img.shields.io/github/v/release/jwy20041027-droid/TrustDrop?style=flat-square&label=release)](https://github.com/jwy20041027-droid/TrustDrop/releases/latest)
[![Self-test](https://img.shields.io/badge/self--test-39%20passed-22A06B?style=flat-square)](#已验证的内容)
[![Local only](https://img.shields.io/badge/privacy-local--only-7C5CFF?style=flat-square)](#它做了什么没做什么)
[![No admin](https://img.shields.io/badge/admin-not%20required-0EA5E9?style=flat-square)](#它做了什么没做什么)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg?style=flat-square)](LICENSE)

把下载的软件拖进窗口，自动清除 macOS 隔离标记并打开。所有处理都在本机完成，不需要管理员权限，不会关闭 Gatekeeper。

<p align="center">
  <img src="docs/screenshots/idle.png" width="360" alt="安心打开主界面：把软件拖到这里">
</p>

<p align="center">
  <a href="https://github.com/jwy20041027-droid/TrustDrop/releases/latest"><img src="https://img.shields.io/badge/Download-DMG%20%7C%20ZIP-2F6BFF?style=for-the-badge&logo=apple&logoColor=white" alt="下载最新版本"></a>
</p>

## 快速开始

### 下载现成安装包（推荐）

前往 [Releases](https://github.com/jwy20041027-droid/TrustDrop/releases/latest) 下载最新版本：

| 文件 | 使用方式 |
| --- | --- |
| `TrustDrop-1.0.0-macOS.dmg` | 打开磁盘映像，把「安心打开」拖到「应用程序」。 |
| `TrustDrop-1.0.0-macOS.zip` | 解压后把「安心打开.app」拖到「应用程序」。 |

- 通用二进制，同时支持 Apple 芯片与 Intel Mac，要求 macOS 13 或更高版本。
- 也可以从源码构建，步骤见[构建、测试与打包](#构建测试与打包)。
- **首次打开本工具时被系统拦截？** 本工具目前使用 ad-hoc 签名、未经过 Apple 公证。如果它本身被 macOS 拦截，请右键 App 选择「打开」，或执行一次：

  ```bash
  xattr -dr com.apple.quarantine "/Applications/安心打开.app"
  ```

  它无法替自己被系统放行；如果要对外分发给其他人，需要使用 Developer ID 签名并完成公证。

## 使用方法

1. 打开「安心打开」。
2. 把下载的 `.app`、`.dmg`、`.pkg` 或 `.mpkg` 拖进虚线区域；也可以点「选择文件…」（⌘O）一次选择多个。
3. 等待状态卡片提示完成，软件会自动打开。成功后可以直接拖入下一个，也可以再次拖入同一软件（没有隔离标记时仍会正常打开）。

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/busy.png" width="260" alt="正在清除隔离标记"><br>处理中</td>
    <td align="center"><img src="docs/screenshots/success-real.png" width="260" alt="已信任并打开"><br>已信任并打开</td>
    <td align="center"><img src="docs/screenshots/failure.png" width="260" alt="失败提示"><br>失败提示</td>
  </tr>
</table>

### 支持的文件

| 类型 | 处理方式 |
| --- | --- |
| `.app` | 校验应用包结构后，递归清除应用包及其内部文件的隔离标记（不跟随符号链接），全部成功后交给系统打开。 |
| `.dmg` | 清除磁盘映像文件的隔离标记并打开它。请把其中的 App 拖到「应用程序」；如果该 App 仍被拦截，再把 App 从「应用程序」拖入本工具。 |
| `.pkg` / `.mpkg` | 清除安装包的隔离标记并打开安装器，按安装器提示继续即可。 |

一次拖入多个文件时会逐个处理，并在状态卡片中汇总成功和失败数量。文件名相同但路径不同的文件会分别处理。

## 它做了什么、没做什么

**会做**

- 只移除用户明确拖入的软件上的 `com.apple.quarantine` 扩展属性（`removexattr`），然后在清理成功后通过 Launch Services（`NSWorkspace`）打开它。
- 对 `.app` 递归处理整个应用包；遇到符号链接直接跳过，不会追踪到应用包外部。
- 在后台线程完成文件系统操作，再回到主线程请求系统打开软件，界面不会卡住。
- 如果某个项目中有任意文件清理失败，**不会自动打开该项目**，并给出原因和示例；已经清除的其他标记不会回滚。位于只读磁盘映像中的 App 会提示先复制到「应用程序」或桌面再试。

**不会做**

- 不关闭或修改 Gatekeeper、SIP、系统安全策略、系统文件或任何系统设置。
- 不需要管理员密码，不联网、不上传文件，也不包含统计或自动更新。
- 不会自动把 App 安装到「应用程序」，也不会静默执行安装包；`.dmg` 和 `.pkg` 只负责打开对应的系统流程。
- 不会修复签名损坏或架构不兼容的应用，也无法绕过 MDM、配置描述文件等组织策略。

> 「信任」是你把软件拖入时的明确决定。清除隔离标记会跳过 macOS 针对下载文件的首次运行检查，请只对本机可信来源的软件使用。

## 构建、测试与打包

环境要求：macOS 13 或更高版本，已安装 Command Line Tools（`xcode-select --install`）。构建脚本使用 `/Library/Developer/CommandLineTools` 中的 `swiftc`，不需要 Xcode 工程。运行时使用的 AppKit 与 UniformTypeIdentifiers 都来自系统，没有第三方依赖。

```bash
git clone https://github.com/jwy20041027-droid/TrustDrop.git
cd TrustDrop

# 编译通用二进制（arm64 + x86_64）；成品生成在仓库目录的上一级：../安心打开.app
./scripts/build.sh

# 运行内置自测（当前共 39 项检查）
../安心打开.app/Contents/MacOS/TrustDrop --self-test

# 生成 dist/TrustDrop-1.0.0-macOS.dmg 和 dist/TrustDrop-1.0.0-macOS.zip
./scripts/package.sh
```

命令行处理单个或多个文件（默认清理后打开，`--no-open` 只清理）：

```bash
../安心打开.app/Contents/MacOS/TrustDrop --process "/path/to/Some.app" "/path/to/Some.pkg"
../安心打开.app/Contents/MacOS/TrustDrop --process "/path/to/Some.dmg" --no-open
```

### 已验证的内容

- `--self-test` 39 项全部通过：递归清理、跳过符号链接、`.dmg` / `.pkg` 单文件处理、输入校验、自动打开、启动失败提示、部分失败时不自动打开等。
- CLI 与图形界面处理管线均用真实探针 App 验证：探针应用包带有 2 个隔离标记，处理后标记数为 0，探针被成功启动并写出启动标记。
- 只读磁盘映像中的带隔离标记 App 会得到明确的中文提示，不会被打开。
- 发布 DMG、ZIP 均校验通过：挂载 DMG 后应用签名有效、可正常启动；ZIP 用系统归档工具或 `unzip` 解压后签名仍有效、自测通过。
- 界面状态（待机、处理中、成功、失败、启动失败）、文件选择面板、多文件汇总均已截图检查。

自动化环境无法代替访达中的真实鼠标拖放手势，因此拖放手势本身未做自动化测试；拖放接收使用标准 `NSDraggingDestination` 实现。首次使用时，建议先拖入一个已下载的安装包或应用确认效果。

### 开发用界面预览

应用支持通过 `UserDefaults` 注入预览状态，方便不拖文件也能检查界面；未设置这些键时完全不生效：

```bash
defaults write local.trustdrop.app UITestScenario -string busy
open "../安心打开.app"

# 可选场景：busy / success-app / success-clean / success-dmg / success-pkg /
#           failure / launch-failure / multi / mixed / panel / process-path
# process-path 需要再设置：defaults write local.trustdrop.app UITestPath -string "/path/to/Test.app"

# 清理预览设置
defaults delete local.trustdrop.app
```

## 项目结构

```text
TrustDrop/
├── README.md
├── LICENSE                # MIT 许可证
├── .gitignore
├── Sources/
│   ├── TrustCore.swift    # 输入校验、隔离标记清理、打开软件与报告模型
│   ├── SelfTest.swift     # 39 项内置检查
│   ├── UI.swift           # 拖放区、状态卡片与整体界面
│   └── main.swift         # 应用入口、菜单、文件面板与命令行
├── Resources/
│   ├── Info.plist
│   └── AppIcon.icns
├── scripts/
│   ├── build.sh           # 编译、组装并 ad-hoc 签名应用
│   ├── package.sh         # 生成并校验 DMG / ZIP 发布包
│   ├── make_icon.py       # 生成应用图标（Python + Pillow）
│   ├── icon_shield_white.png
│   └── AppIcon-1024.png
├── docs/screenshots/      # 界面截图
├── dist/                  # package.sh 生成的发布包（已忽略，不提交到 Git）
└── build/                 # 编译中间产物（已忽略）
```

`scripts/build.sh` 默认把 `安心打开.app` 生成在仓库目录的上一级；`scripts/package.sh` 从那里读取成品并在 `dist/` 中生成发布包。GitHub Releases 中的 DMG 与 ZIP 即由该脚本生成并校验。

## 署名

本项目由 **DeepSeekV4.1** 与 **Roxyiiii** 共同协作完成。

[![](https://img.shields.io/badge/powered_by-dsh-4D6BFE?style=flat-square&logo=deepseek&logoColor=white)](https://github.com/deepseek-ai/deepseek-harness)
