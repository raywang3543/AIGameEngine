---
name: publish-game
description: 将当前游戏工程作为新游戏发布到 GameService。从策划清单读取名字、描述和类型，为本次发布准备 slug、游戏 ID 和图标，再构建发布、安装图标并归档。
---

# 发布游戏

新建工程和从归档恢复的工程都按以下四步发布。

## 1. 创建发布信息并验收图标

先读取 `project/plans/manifest.json`，核对当前游戏的三项发布信息。

- **名字**取 `title`。
- **描述**取 `originalDescription`。
- **类型**取 `dimension`，支持 `2d` 和 `3d`。

清单缺失或字段无效时，先补齐策划信息。Slug、游戏 ID 和图标使用用户为本次发布指定的内容，其余按下列规则准备。

- **Slug**。为本次发布拟一个唯一的 URL 路径名，以小写字母开头，只使用小写字母、数字和连字符，避开保留路径 `icons`。如遇占用，选一个新的 slug。
- **游戏 ID**。为本次发布生成 UUID，例如运行 `python3 -c 'from uuid import uuid4; print(uuid4())'`，保存生成的值供后续步骤使用。
- **图标**。用内置 ImageGen 生成与本次游戏主题相符的方形透明底图标。将同一张图导出为 `512 × 512` 的 `icon.png` 和 `icon.webp`，放在同一个暂存目录。检查两份文件的外观、尺寸和实际透明度，验收通过后保留该目录供第三步使用。

确定 slug 和游戏 ID 后，在仓库根目录运行以下命令。脚本自动从清单读取上述三项并创建 `project/.build-deployment.json`。

```sh
python3 -B Skills/publish-game/scripts/prepare_release.py "$slug" --game-id "$game_id"
```

在 macOS 上，将 `source_icon` 设为方形源图路径，将 `staging_dir` 设为已创建的暂存目录，再执行：

```sh
sips -s format png -z 512 512 "$source_icon" --out "$staging_dir/icon.png"
cwebp -lossless -exact "$staging_dir/icon.png" -o "$staging_dir/icon.webp"
sips -g pixelWidth -g pixelHeight -g hasAlpha "$staging_dir/icon.png" "$staging_dir/icon.webp"
```

## 2. 构建并发布

用第一步确定的 slug 构建并部署：

```sh
python3 -B Skills/publish-game/scripts/publish_game.py "$slug"
```

脚本读取第一步创建的 `.build-deployment.json`，更新 Web 入口的标题和描述，构建 Flutter Web release，并将产物部署到 `GameService/apps/<slug>/`。在运行中的 GameService 打开 `http://localhost:9000/<slug>/` 确认游戏加载。服务未运行时，使用 `./GameService/start.sh --no-openbrowser` 启动。

## 3. 安装图标

用第一步的 slug 和暂存目录安装验收后的两份图标：

```sh
python3 -B Skills/publish-game/scripts/install_icon.py "$slug" "$staging_dir"
```

图标安装到 `GameService/icons/<slug>/`。在游戏库确认对应卡片已使用本次安装的图标。

## 4. 归档

用第一步的同一个 slug 和游戏 ID 归档：

```sh
python3 -B Skills/publish-game/scripts/archive_game.py "$slug" --game-id "$game_id"
```

脚本核对第一步创建的发布记录，在同一份 `.build-deployment.json` 中填入本步执行时的 UTC 时间 `publishedAt`，并把它移到 `GameService/apps/<slug>/`。其余工程文件归档到 `Templates/product/<slug>/`，同一个游戏 ID 登记到 `Templates/product/index.json`。交付游戏地址、游戏 ID、图标和源码归档路径。步骤失败时报告已完成的步骤和失败原因。
