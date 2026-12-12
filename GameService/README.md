## 使用node搭建静态资源服务器

### 当前项目的 Web 目录

`start.sh` 使用本地 FileServer 源码，以脚本旁的 `apps/` 为网站根目录，默认端口为 `9000`。可从任意工作目录调用该脚本。

```text
apps/
└── tetris-web/       # 俄罗斯方块 Web 发布文件
    ├── index.html
    ├── main.dart.js
    ├── assets/
    └── canvaskit/
```

在本目录运行 `./start.sh` 启动服务；使用 `./start.sh --no-openbrowser` 可关闭自动打开浏览器。

游戏地址为 `http://服务器局域网IP:9000/tetris-web/`。发布当前游戏时，按 [publish-game 技能](../Skills/publish-game/SKILL.md) 准备发布信息、构建、安装图标和归档。

### 可扩展游戏库

`start.sh` 启用 `--portal`，根目录显示电视版游戏库。游戏按最近一次成功发布时间倒序排列，全部放在同一个滚动网格中。布局随当前可见的游戏数量调整。单款游戏以横幅展示封面、简介和操作，两三款游戏使用大卡片。四款及以上时，当前结果中最近发布的游戏在首位展示简介和操作，其余游戏使用紧凑卡片。宽屏恰有四款时，首张横幅占满一行，下方三款并排。竖屏视口中，首页会旋转整个界面以保持横向布局。搜索和 2D/3D 分类覆盖全部游戏，支持键盘和浏览器可识别的标准手柄。无 JavaScript 时仍能直接访问全部游戏。

构建发布到 `apps/<游戏名>/` 后刷新首页即可看到新游戏。每次请求自动读取含 `index.html` 的真实子目录，跳过隐藏目录、暂存目录、符号链接及非游戏文件夹。标题和描述取自游戏 HTML，类型读取归档时移入发布目录的 `.build-deployment.json`。缺少类型的游戏显示在“全部游戏”。

排序优先读取 `.build-deployment.json` 中的 UTC `publishedAt`，新游戏使用第 4 步归档时的时间。发布记录没有有效时间字段时，使用记录文件的修改时间；没有记录时使用 `index.html` 的修改时间。同一时间按目录名稳定排序。

图标按项目名放置，页面直接读取：

```text
icons/
├── site/          # 网站标识、favicon、未知游戏的默认图标
├── snake-web/
│   ├── icon.webp  # 优先使用，512×512，透明底
│   └── icon.png   # PNG 原版
├── tetris-web/
└── physics-lab/
```

新增游戏图标放入 `icons/<游戏名>/`，支持 `icon.webp`、`icon.png`、`icon.svg`、`icon.jpg`，按此顺序选择。访问地址为 `/icons/<游戏名>/icon.webp`；缺少图标时使用 `/icons/site/icon.webp`。运行图标不放在 `apps/`，重新构建发布不会覆盖它们。

网站 CSS/JS/本地标题字体在 `public/portal/`，通过 `/_portal/` 提供；图标合集可从 `/_portal/icons.zip` 下载。标题字体 Noto Sans SC Black 使用 SIL OFL，许可随资源发布为 `/_portal/OFL.txt`。

游戏路径继续沿用原地址；`/icons/`、`/_portal/` 是首页资源保留前缀。直接运行通用 `server` 时不启用游戏库，需显式传 `--portal`。

本模块检查：在 `GameService/` 运行 `node --test src/game-library.test.js src/portal.test.js`。

### 安装

```bash
npm install yumu-static-server -g
```

### 使用

```bash
server  # 会在当前目录下启动一个静态资源服务器，本地源码默认端口为9000

server -p[port] 3000  # 会在当前目录下启动一个静态资源服务器，端口为3000

server -i[index] index.html  # 设置文件夹在默认加载的文件

server -c[charset] UTF-8  # 设置文件默认加载的字符编码

server -cors  # 开启文件跨域

server -h[https]  # 开启https服务

server --openindex  # 是否打开默认页面

server --no-openbrowser  # 关闭自动打开浏览器
```

### 基本功能

1. 启动静态资源服务器
2. 端口可配置
3. 字符编码可配置
4. 文件夹下默认加载文件可配置
5. 是否跨域可配置
6. 开启https服务

### TODO

- [x] 引入handlerbars编译模板
- [x] 支持文件是否跨域
- [x] 支持https服务
