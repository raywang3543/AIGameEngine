# AIGameEngine 环境版本清单

2026-12-10 核对

## Web 游戏开发与游戏库

- 建议使用 **Flutter SDK stable 3.47.5**（自带 Dart 3.13.4）。游戏模板和 `GameClient` 均要求 Dart `>=3.13.4 <4.0.0`，`GameClient` 的依赖锁文件还要求 Flutter `>=3.47.0`。选择 Flutter 版本时需同时满足 Dart 约束。依据 `Templates/project/game/pubspec.yaml` 和 `GameClient/project/pubspec.lock`。
- 建议使用 **Python 3.12.x**，本机为 3.12.16。新建、重做和发布脚本通过 `python3` 执行。`audio-make` 要求 Python 3.12 或更高版本，使用该技能时还需安装其 Python 依赖。依据 `Skills/audio-make/requirements.txt`。
- 建议使用 **Node.js 24.x** 并配套 npm，本机为 Node.js 24.22.1 和 npm 11.19.1。`GameService` 未声明单独的最低 Node.js 版本。若本地启动 BehaviorTrees 网页编辑器，其启动脚本要求 Node.js 24.x，并需安装 `pnpm`，该工具的 `package.json` 声明 `pnpm@10.30.1`。依据 `GameService/package.json`、`ThirdParty/BehaviorTrees/start-service.sh` 和 `ThirdParty/BehaviorTrees/package.json`。

只部署已构建的 Web 游戏时，服务器准备 Node.js 和 `GameService` 的 npm 依赖即可。开发和试玩时准备浏览器。

## Android 客户端构建

- 安装 **Android SDK Platform API 36**（`android-36`）、Build-Tools 36.0.0 和 NDK 28.2.13676358。`GameClient` 从 Flutter SDK 读取 Android API 和 NDK 版本。Flutter 3.47.5 对应 `compileSdk=36`、`targetSdk=36`、`minSdk=24`。
- **JDK 最低为 17**，建议使用 JDK 21，本机为 OpenJDK 21.0.10。项目使用 AGP 9.1.0 和 Gradle Wrapper 9.3.1，Java 和 Kotlin 的编译目标均为 17。依据 `GameClient/project/android/` 中的 Gradle 配置及 [AGP 9.1 兼容表](https://developer.android.com/build/releases/agp-9-1-0-release-notes)。

## iOS 和 macOS 客户端构建

- 使用 Xcode 27.2 时，开发机须为 Apple 芯片 Mac，系统满足 **macOS Tahoe 26.6 或更高版本**。本机为 macOS 27.2.1。见 [Xcode 系统要求](https://developer.apple.com/xcode/system-requirements)和 [Xcode 27 发布说明](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)。
- 建议使用 **Xcode 27.2**，本机为 27.2（27B52），随附 iOS 和 macOS 27.2 SDK。仓库未锁定 Xcode 的最低版本。`GameClient` 工程设置的应用部署目标为 iOS 15.0 和 macOS 12.0。依据 `GameClient/project/ios/` 和 `GameClient/project/macos/` 中的 Xcode 工程配置及 [Xcode 27.2 发布说明](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes)。

## 核验范围

版本来自仓库配置、本机工具输出和官方兼容表。`flutter doctor -v` 的 Android 工具链检查通过，Xcode 检测到 27.2，但未能读取已安装的模拟器运行环境。本次未构建客户端。
