# SakuraGame 部署说明

按本文可在 macOS 或 Linux 上启动 GameService，将已构建的 Web 游戏放入游戏库，并从浏览器或 GameClient 游玩。命令默认从 SakuraGame 仓库根目录运行。

## 1. 准备目标环境

开始前确认目标机器、部署目录、要部署的 Git 提交或标签，以及玩家从哪里访问。只启动空游戏库时，到第 3 步即可。要交付可玩的游戏，还需要已发布产物的位置和游戏的 slug。远程部署时，执行者需要能登录目标机器并写入部署目录。

安装 Git 和 Node.js，按 [Requirements.md](Requirements.md) 选择 Node.js 24.x 并配套 npm。可从 [Node.js 官方下载页](https://nodejs.org/en/download) 选择对应操作系统和架构的安装包。仅托管已构建的 Web 游戏时，在服务端安装 GameService 的 npm 依赖即可。构建游戏、执行发布脚本或打包客户端时，再按环境清单准备相应工具。

## 2. 获取项目并安装依赖

在目标机器上进入部署目录的上一级，运行以下命令。已有工作副本时直接进入仓库根目录。如指定了版本，在安装依赖前检出对应提交或标签。

```sh
git clone https://github.com/raywang3543/SakuraGame.git
cd SakuraGame
git rev-parse HEAD
npm --prefix GameService install --omit=dev
mkdir -p GameService/apps
```

记录 `git rev-parse HEAD` 的输出，便于后续更新和回滚。`GameService/apps/` 受 Git 忽略，干净检出后需要创建此目录或恢复已有产物。需要完整开发工程和配套工具时，按 [README 的克隆说明](README.md#克隆完整项目) 初始化子模块。

## 3. 启动 GameService

```sh
./GameService/start.sh --no-openbrowser
```

服务在前台运行，访问日志和错误显示在启动终端，按 `Ctrl+C` 停止。默认端口为 `9000`，启动时会打印实际监听地址。若端口已被占用，服务会尝试下一个端口。以日志中的实际端口为准，并相应调整浏览器地址、客户端或代理配置。

- **服务器本机**使用 `http://127.0.0.1:9000/`。
- **同一局域网内的设备**使用 `http://服务器局域网IP:9000/`。将 IP 和端口替换为目标机器的实际值，并确认设备能访问该端口。
- **需要持续运行时**，由目标系统的服务管理器运行同一脚本。使用仓库中的绝对脚本路径，确保服务账号能找到 `node` 并读取游戏产物，保留标准输出和错误日志。需要开机自启时在服务管理器里启用。
- **提供公网访问时**，配置域名和 HTTPS，由反向代理将站点根路径转发给 GameService，保留 `/<slug>/`、`/icons/` 和 `/_portal/` 资源路径。公网入口仅提供浏览和游玩所需的 `GET` 和 `HEAD`，局域网游戏删除入口留在管理网络。部署记录里写明实际域名、上游端口和日志位置。

## 4. 同步已有游戏或发布新游戏

从原服务器或发布包按 slug 复制游戏目录、图标和发布记录。游戏目录里应直接包含 `index.html`，连同资源子目录一起复制。保留隐藏的 `.build-deployment.json`，游戏库会读取其中的类型、游戏 ID 和发布时间。

| 内容 | 目标位置 |
| --- | --- |
| Flutter Web 构建产物，含原有的 `.build-deployment.json` | `GameService/apps/<slug>/` |
| 游戏图标，如 `icon.webp` 和 `icon.png` | `GameService/icons/<slug>/` |
| 需要支持重做时的源码归档和索引 | `Templates/product/<slug>/` 和 `Templates/product/index.json` |

首次部署时，假设已将发布包解压到 `/path/to/release`，且发布包中的 `apps/` 和 `icons/` 按 slug 存放。将示例路径和 slug 换成实际值，从仓库根目录运行下面的复制命令。

```sh
release_dir=/path/to/release
game_slug=example-game
mkdir -p "GameService/apps/$game_slug"
cp -R "$release_dir/apps/$game_slug/." "GameService/apps/$game_slug/"
if [ -d "$release_dir/icons/$game_slug" ]; then
  mkdir -p "GameService/icons/$game_slug"
  cp -R "$release_dir/icons/$game_slug/." "GameService/icons/$game_slug/"
fi
```

复制完成后刷新游戏库。游戏访问路径是 `/<slug>/`，应与构建产物的 Web base href 一致。迁移时沿用原 slug。要从 `project/` 构建新游戏，按仓库的验收和发布流程完成构建、图标安装和归档。[项目协作指南](AGENTS.md) · [游戏发布流程](Skills/publish-game/SKILL.md)

游戏依赖多人联机时，还要按该游戏的配置部署信令服务，并从两个玩家设备确认能建房和加入。使用仓库自带的信令时，参考 [GameNet](Templates/project/packages/GameNet/README.md)。

## 5. 连接 GameClient

在 Android、iOS 或 macOS 客户端打开右下角「设置」，填入服务的 IP 或主机名及端口。以同一局域网内的 Android 真机为例，服务器地址为 `192.168.1.10:9000` 时，主机填 `192.168.1.10`，端口填 `9000`。`10.0.2.2` 是项目给 Android 模拟器预设的宿主机地址。

需要预设完整服务地址时，构建时传入 `--dart-define=GAME_SERVICE_URL=<服务首页完整 URL>`。客户端优先使用设备上已保存的服务器设置，设置窗口可以更改主机和端口。需要预设 HTTPS 时，在构建参数中填写 `https://` 开头的 URL。

Android APK 使用已有签名时，将签名配置放在 `GameClient/Build/key.properties`，其中 `storeFile` 的相对路径以该目录为基准。从仓库根目录运行 `./GameClient/Build/build-android.sh`，脚本将产物复制到 `GameClient/Build/app-release.apk`。若要自定义默认服务地址，可在 `GameClient/project/` 直接运行 `flutter build apk --release --dart-define=GAME_SERVICE_URL=http://192.168.1.10:9000/`，产物位于该 Flutter 工程的 `build/app/outputs/flutter-apk/app-release.apk`。构建工具版本见 [Requirements.md](Requirements.md)。

## 6. 交付前检查

1. 从玩家实际使用的网络打开游戏库首页。空库部署应显示空状态，带游戏部署应显示预期的游戏卡片、图标和分类。
2. 从卡片进入游戏，再直接打开 `/<slug>/`，确认页面和资源加载并实际走通一轮核心玩法。
3. 若交付 GameClient，从目标设备打开同一游戏库并进入游戏。若要求服务开机自启，在目标机器重启后确认可再次访问。
4. 记录实际服务地址、部署提交、已部署的游戏 slug，以及交付范围内的检查结果。

## 7. 更新、回滚与排错

- **更新前**记录现有代码提交、启动方式和地址。在部署目录外保留同一版本的 `GameService/apps/` 和 `GameService/icons/`，包括隐藏发布记录。也保存该次安装生成的 `GameService/package-lock.json`，它受 Git 忽略。支持重做时，同时备份 `Templates/product/` 和其中的索引。
- **更新时**先准备新版本的代码、依赖和完整游戏目录，再切换服务或替换对应 slug 的目录。沿用已有 slug 时，整目录替换可以避免混入旧版资源。更新后按第 6 节检查。
- **回滚时**停止当前服务，恢复上一版代码、游戏产物、图标和所需归档。将保存的锁文件放回 `GameService/`，运行 `npm --prefix GameService ci --omit=dev` 恢复依赖，再用原配置启动。从玩家使用的网络复验。

| 现象 | 检查位置 |
| --- | --- |
| 服务启动失败 | 确认 `node` 在运行账号的 `PATH` 中，依赖已安装，且 `GameService/apps/` 存在。查看启动日志。 |
| `9000` 无法访问或打开了其他服务 | 从启动日志确认 GameService 的实际端口，核对代理和客户端地址。 |
| 首页没有预期的游戏 | 确认 `GameService/apps/<slug>/index.html` 存在，且 slug 对应的是普通目录。缺少类型时检查 `.build-deployment.json`。 |
| 卡片显示默认图标 | 确认游戏和图标目录使用相同的 slug，并检查 `GameService/icons/<slug>/` 中的文件名。 |
| 游戏页面打开但资源加载失败 | 检查 `index.html` 的 base href 是否为 `/<slug>/`，确认资源已完整同步，代理保留了请求路径。 |
| 本机能打开，真机连不上 | 在真机浏览器先打开服务地址，核对局域网 IP、实际端口、客户端已保存的设置及目标机器的网络访问规则。 |

游戏库目录和资源路径详见 [GameService README](GameService/README.md)。
