# 乐谱转换工具

`ThirdParty/MidiConverter` 是一个纯本地工具：上传 MusicXML（`.xml`、`.musicxml`、`.mxl`）或 ABC 记谱（`.abc`）乐谱，在浏览器内解析、校验、编辑并导出标准 MIDI 文件，同时提供钢琴卷帘和即时试听。同一份页面既可以作为网页服务访问，也可以用 Electron 桌面客户端打开，还能通过 MCP 服务交给 AI 客户端调用。包版本为 1.0.0（`private`，ESM），技术栈是 Vite 8 + TypeScript 5.9 + musicxml-io + Tone.js，桌面外壳用 Electron 45。解析、编辑、试听、导出全部在本地完成，没有后端或联网服务；MCP 服务是本机 stdio 进程，同样不上传任何数据。[页面入口](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/index.html) · [包定义](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/package.json) · [页面逻辑](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/src/main.ts) · [编辑操作](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/src/editor-ops.ts) · [桌面外壳](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/electron/main.cjs) · [MCP 工具](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/mcp/index.ts)

## 项目功能与作用

| 能力 | 行为 | 实现位置 |
| --- | --- | --- |
| 乐谱解析 | 按**文件内容**识别，不看扩展名：ZIP 魔数（`PK\x03\x04`）按 `.mxl` 压缩包走 `parseAuto(Uint8Array)`；含 `score-partwise` / `score-timewise` 根元素按 MusicXML 文本走 `parseAuto(text)`；出现 `X:`（允许前置 BOM、空行与 `%` 注释）或 `K:` 字段按 ABC 走 `parseAbc`；都不匹配时交给 `parseAuto` 报出明确错误。单个文件上限 25 MB。 | [src/main.ts](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/src/main.ts) `parseFile` / `loadFile` |
| 乐谱信息 | 文件栏显示乐谱标题与文件名，播放器显示时长。「进阶工具」中的「乐谱详情」显示声部数、小节数、音符数和识别出的格式。 | `refreshDerived` |
| 结构校验 | 结构错误和空乐谱提示显示在导出按钮下方。结构错误会禁用 MIDI 导出，空乐谱会禁用两个导出按钮。非阻断提示出现在「进阶工具」。 | `refreshDerived` |
| MIDI 导出 | `exportMidiWithTimingMap(score, { defaultTempo: 120 })` 生成 SMF Type 1、默认 480 TPQ 的 MIDI 字节，以及 MIDI 时间 ↔ 小节/拍的时间映射 sidecar。 | `loadFile` |
| 即时试听 | 用 `@tonejs/midi` 读回刚导出的字节，再用 Tone.js 合成播放，所以“听到的就是导出的 MIDI 本身”。旋律轨用 `PolySynth`（最多 64 复音），打击乐轨用 `MembraneSynth`。 | `ensureSynths` / `buildSchedule` |
| 播放控制 | 播放/暂停、停止、进度条拖动跳转、倍速（0.5×、0.75×、1×、1.25×、1.5×、2×）、音色（柔和钢琴、圆润、管风琴、电子）、音量。播到结尾自动停止并回到 0:00。 | `togglePlay` / `stopPlayback` / 事件区 |
| 钢琴卷帘 | 两层 Canvas：底层画音符（音域按乐谱实际音高自适应，打击乐轨半透明），上层画播放头；按设备像素比缩放，窗口变化时重绘。 | `drawRoll` / `drawPlayhead` |
| 乐谱编辑 | 8 组共 88 个数据化编辑操作（`src/editor-ops.ts`）：选择声部 / 小节 / 音符 / 音高后填参数执行。每次编辑压入撤销栈、标记脏状态并整体重算校验、MIDI、信息与卷帘；Ctrl/Cmd+Z 可撤销。 | `applyEdit` / `refreshDerived` |
| 下载 | **导出 MIDI**：把导出的字节包成 `audio/midi` Blob 触发下载，文件名为源文件名去掉扩展名后加 `.mid`（没有源名时退回标题或 `score`），校验有错误时按钮禁用。**导出乐谱**：把当前（含编辑结果）Score 按原格式或选定格式序列化后下载，与 MIDI 走同一套 Blob + `a.download` 路径；因为浏览器拿不到源文件路径，不写回原文件，由用户下载后自行替换。 | 下载事件 / `serializeCurrent` / `downloadScore` |

导出与试听的几个关键细节：

- **倍速不改变导出文件。** 倍速在排程时把每个音符的时间与时值除以 `rate`（`note.time / rate`），导出的 MIDI 仍是原速；切换倍速会重建排程并按乐谱时间恢复播放位置。
- **时长取两者较大值。** 页面时长用 `max(sidecar.durationSec, midi.duration)`，避免 `@tonejs/midi` 自己的速度映射与导出时间线不一致。
- **sidecar 只用于页面，没有导出。** `TimingSidecar`（含 `durationSec`、`ticksPerQuarterNote`、按小节与速度变化生成的 `breakpoints`、以及延音/渐慢等 `expressions`）当前只用来算时长，页面上没有下载它的入口。
- **打击乐识别依赖导出结果。** 是否走鼓合成器取决于 `@tonejs/midi` 解析出的 `track.instrument.percussion`；鼓音符时值上限 0.3 秒，力度下限 0.05。
- **卷帘音域自适应。** 音域取乐谱中最低与最高音符，两侧各留 2 个半音，跨度不足 24 个半音时向两侧补足，并限制在 MIDI 0–127；没有音符时回退到 A0–C8。横向参考线画在每个 C 上，音符高度固定为画布高度的约 1/88（最小 1.5 像素），只有宽度随时值变化。
- **校验错误只挡导出，不挡试听。** 有错误时仍会生成 MIDI 并可播放、查看卷帘，方便对照问题；MIDI 导出按钮禁用，导出区显示校验错误。
- **空乐谱不会导出。** 音符数为 0 时（例如正文里恰好出现 `K:` 行的普通文本被识别成 ABC）同样禁用下载，提示“乐谱没有音符，无法导出”，避免得到一份空 MIDI。

## 启动方式

网页与桌面端需要 **Node.js 20.19+ 或 22.12+**（Vite 8 的要求；musicxml-io 自身要求 20.12+）和 npm；**MCP 服务因为使用 `module.registerHooks`（Node.js 22.15.0 / 23.5.0 加入），额外要求 Node.js 22.15+**，本机验证环境为 22.23.4。以下命令在 `ThirdParty/MidiConverter` 目录内执行。

```bash
cd ThirdParty/MidiConverter
npm ci
```

| 入口 | 命令 | 说明 |
| --- | --- | --- |
| 桌面客户端 | `bash start-client.sh`（或 `npm run client`） | Electron 窗口，通过自定义协议 `midi-converter://app/` 直接读取 `dist/`：**不占用端口，也不需要先启动网页服务**。脚本会检查依赖、源码比 `dist/` 新时自动重新构建，再拉起 Electron；额外参数原样传给 Electron。 |
| 网页服务 | `bash start-service.sh [端口]` | 默认端口 7002。脚本先探测该端口是否已运行本服务（已运行则提示并退出），再按需安装依赖、构建，最后 `vite preview --host 127.0.0.1 --port <端口> --strictPort`。 |
| 网页开发 | `npm run dev` | Vite 开发服务器，固定监听 `127.0.0.1:7001`。 |
| 构建 | `npm run build` | 先 `tsc --noEmit` 做严格类型检查，再 `vite build` 输出到 `dist/`。 |
| 网页预览 | `npm run preview` | 预览 `dist/`，固定监听 `127.0.0.1:7002`；与 `start-service.sh` 等价，只是没有探测与自动构建。 |
| 客户端联调 | `npm run client:dev` | 需要先启动 `npm run dev`，客户端改为加载 `http://127.0.0.1:7001`，改源码即时生效。 |
| MCP 服务 | `npm run mcp` | 启动 stdio 模式的 MCP 服务（`node mcp/server.mjs`）。由 MCP 客户端通过标准输入输出拉起，手动直接运行只会等待 stdin 上的 JSON-RPC；详见[「MCP 支持与调用方法」](#mcp-支持与调用方法)。 |
| MCP 自检 | `npm run mcp:test` | 运行 `mcp/test.mjs` 的 7 项端到端测试，包含真实子进程的 stdio 客户端连接。 |

两点注意：

- **端口固定且不顺延。** `vite.config.ts` 把开发端口设为 7001、预览端口设为 7002，并开启 `strictPort`：端口被占用时直接报错退出，不会自动换到别的端口。7001–7008 是仓库里四个第三方项目统一分配的端口段，MidiConverter 占 7001 和 7002；桌面客户端不占端口。
- **不能直接双击 `dist/index.html`。** 构建产物用绝对路径 `/assets/...` 引用脚本和样式，且是 `type="module"`，`file://` 下无法加载，必须经 HTTP 服务或桌面客户端访问。

## 使用方法

1. 点击「导入乐谱」或把文件拖进导入区。文件选择框支持 `.xml`、`.musicxml`、`.mxl`、`.abc`。拖入文件时，程序按内容识别格式。
2. 点击「导出 MIDI」下载 `.mid`，或点击「导出乐谱」按原格式下载当前乐谱。也可以先播放试听，通过进度条跳转。
3. 展开「进阶工具」可调整试听倍速、音色和音量，查看乐谱详情，或选择目标后执行编辑操作。Ctrl/Cmd+Z 可撤销。编辑完成后可指定格式并点击「导出修改后的乐谱」。
4. 点击「更换乐谱」或把新文件拖进文件栏，即可导入另一份乐谱。

解析失败时，页面会恢复导入入口并提示检查文件格式。

## MCP 支持与调用方法

MCP 服务按 `ThirdParty/BehaviorTrees` 的分层方式实现：**纯逻辑核心 → 官方 SDK 工具注册 → esbuild 内存打包的 stdio 启动器**。它让 AI 客户端（Claude Desktop、WorkBuddy、ChatGPT 等）读取、校验、编辑和转换乐谱，并生成可在本地编辑器打开的链接。服务仍然完全本地：不监听端口、不联网、不需要账号。

### 组成与运行

| 文件 | 作用 |
| --- | --- |
| [mcp/core.ts](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/mcp/core.ts) | 纯逻辑层：乐谱解析（按内容识别 xml/mxl/abc）、`validate` 校验、信息统计、四格式转换、编辑操作清单与执行、分享链接的 `deflateRaw` + base64url 编码。 |
| [mcp/index.ts](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/mcp/index.ts) | 用 `@modelcontextprotocol/server` 的 `McpServer` 注册 7 个工具；参数用 zod 校验，带 `annotations` 与 `instructions`。 |
| [mcp/server.mjs](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/mcp/server.mjs) | stdio 入口：esbuild 把 `mcp/index.ts` 及其依赖的 `src/editor-ops.ts` 打包进内存，用 `module.registerHooks` 加载后交给 `serveStdio`；不写磁盘、无需预先构建，同时导出 `loadMcpEntry` 供测试复用。 |
| [mcp/test.mjs](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/mcp/test.mjs) | 7 项端到端测试（`node:test`），含真实子进程的 `StdioClientTransport` 连接。 |
| [mcp/mcp.json](https://github.com/raywang3543/MidiConverter/blob/f135291f671776a5ffefc099fc929b846d504c9c/mcp/mcp.json) | 客户端配置示例。 |

服务是**无状态**的：每次调用都在参数里带乐谱，返回新乐谱或数据，不保存会话、不写回用户原文件。运行前不需要启动网页服务，也不需要 `npm run build`。

```bash
cd ThirdParty/MidiConverter
npm ci              # 首次需要，安装 MCP SDK 等依赖
npm run mcp:test    # 7 项端到端自检（当前全部通过）
npm run mcp         # 由 MCP 客户端拉起；手动运行会等待 stdin 上的 JSON-RPC
```

### 客户端配置

`mcp/mcp.json` 可合并到客户端配置（例如 WorkBuddy 的 `~/.workbuddy/mcp.json`）：

```json
{
  "mcpServers": {
    "midiconverter": {
      "command": "node",
      "args": ["/path/to/AIGameEngine/ThirdParty/MidiConverter/mcp/server.mjs"]
    }
  }
}
```

`args` 中的绝对路径按实际仓库位置替换；配置后需在客户端的自定义连接器里“信任”该服务才会生效。用 `command: "node"` 时要保证 `node` 在 PATH 中且版本 ≥ 22.15。

### 工具一览

所有工具都以 JSON 文本返回；文本格式（xml / abc）同时给 `text` 与 `base64`，二进制（midi / mxl）只给 `base64`。

| 工具 | 作用 | 主要参数 |
| --- | --- | --- |
| `validate_score` | 解析并校验，返回 `valid`、`exportable`、声部/小节/音符数及全部 errors / warnings / infos | 乐谱来源 |
| `score_info` | 概览：标题、格式、各声部 id 与名称、小节数、音符数、估算时长 | 乐谱来源 |
| `convert_score` | 转出 MIDI、MusicXML、压缩 MXL 或 ABC，返回字节数、base64 与时长 | 乐谱来源 + `to`（`midi` \| `xml` \| `mxl` \| `abc`） |
| `list_operations` | 列出编辑器全部 88 个编辑操作（分 8 组），含每个操作的 `id`、`needs` 与字段定义 | 无 |
| `apply_operation` | 执行一个编辑操作，返回编辑后的乐谱（原格式）、所用上下文与校验结果 | 乐谱来源 + `opId` + `values` + `context` |
| `create_editor_link` | 生成带 `#score=` 的本地编辑器链接 | 乐谱来源 + `baseUrl` |
| `get_example` | 返回内置 ABC 示例（`scale` / `twinkle` / `canon`），省略 `id` 时列出清单 | `id`（可选） |

**乐谱来源**是三个互斥参数，恰好给一个：`score`（MusicXML / ABC 文本）、`path`（本地文件路径，支持 `.mxl`）、`base64`（文件内容，适合二进制 `.mxl`）。单个输入上限 25 MB。

`apply_operation` 的 `values` 按 `list_operations` 返回的字段 `key` 组织；`context` 可指定 `partIndex` / `measureIndex` / `noteIndex` / `voice` / `staff` / `position` / `pitch`，省略时默认取第 0 声部第 0 小节的第一个音符（该小节无音符时 `noteIndex` 为 -1）。`needs` 为 `note` 的操作必须能定位到音符。

### 典型调用流程

`get_example`（或用户提供的乐谱）→ `validate_score` 确认无错误 → `score_info` 了解结构 → `list_operations` 找到操作 id 与参数 → `apply_operation` 执行编辑，把返回的 `score` 当作下一次调用的乐谱来源 → `convert_score`（`to: "midi"`）取回 base64 MIDI，或 `create_editor_link` 生成可打开的链接。

例如「全曲移调 +2 半音」：

```json
{
  "name": "apply_operation",
  "arguments": {
    "score": "X:1\nT:Scale\nM:4/4\nK:C\nC D E F|G A B c|",
    "opId": "transpose",
    "values": { "semitones": 2 }
  }
}
```

再把返回的 `score` 传给 `convert_score` 的 `score` 参数、`to` 设为 `"midi"`，即可得到 `base64` 字段（解码后是标准 SMF，文件头为 `MThd`）。

### 分享链接

`create_editor_link` 把乐谱序列化后经 `deflateRaw` 压缩、base64url 编码放进 URL fragment（`#score=...`），**数据只存在于链接里，不上传服务器**。`src/main.ts` 用 `DecompressionStream('deflate-raw')` 解码并装载，同时监听 `hashchange`，因此在同一页面里改链接也能重新载入。

- 网页端：`baseUrl` 默认 `http://127.0.0.1:7002`，需先运行 `bash start-service.sh`。
- 桌面端：传 `midi-converter://app/`；`electron/main.cjs` 的 `second-instance` 会接收带 `#score=` 的链接并交给窗口。
- 链接超过约 30000 字符时工具会返回 `warning`，因为部分聊天应用会截断长链接。

### 约束

- `apply_operation` 与 `convert_score` 都不改动原文件；编辑结果需要调用方自行保存，或在编辑器里用下载按钮导出。
- 转换输出由**目标格式**决定，与输入格式无关；`mxl` 作为输入时只能走 `path` 或 `base64`。
- MCP 侧不提供试听与钢琴卷帘，这些仍属于页面功能；校验有错误时 MCP 仍可导出（与页面“停止导出”的策略不同），调用方应自行检查 `validate_score` 的 `valid` / `exportable`。

## 代码结构

页面逻辑主要在 `src/main.ts`（998 行），88 个编辑操作的数据定义在 `src/editor-ops.ts`（859 行），MCP 服务是独立的 `mcp/` 目录（与页面共用 `editor-ops.ts`），桌面外壳是一个独立的 Electron 主进程文件。

| 文件 | 行数 | 作用 |
| --- | --- | --- |
| `index.html` | 170 | 页面骨架：四张卡片（上传、乐谱信息、编辑曲谱、试听与导出）、控件与无障碍标签。 |
| `src/main.ts` | 998 | 页面逻辑：DOM 取值、状态、文件装载（内容识别、校验、MIDI 导出）、编辑面板与撤销栈、播放调度、钢琴卷帘、`#score=` 分享链接载入、事件绑定。 |
| `src/editor-ops.ts` | 859 | 数据化定义 8 组共 88 个乐谱编辑操作（字段元数据、前置条件 `needs`、`OperationResult` / `Score` 归一化），供页面与 MCP 共用。 |
| `src/style.css` | 266 | 深色主题与响应式布局（宽度 ≤ 640px 时信息网格变两列、导出区改为纵向）；`[hidden]` 规则保证隐藏元素不被自身的 `display` 覆盖。 |
| `vite.config.ts` | 8 | 固定开发端口 7001、预览端口 7002，并开启 `strictPort`。 |
| `electron/main.cjs` | 193 | 桌面外壳：注册 `midi-converter://app/` 协议读取 `dist/`（带 CSP，只允许读取 `dist/` 内的文件）、窗口与中文菜单、单实例、外部链接交给系统浏览器、接收 `second-instance` 带 `#score=` 的分享链接；设置 `ELECTRON_DEV_URL` 时改为加载开发服务器。 |
| `start-client.sh` | 28 | 启动桌面客户端：检查依赖、源码比 `dist/` 新时重新构建、拉起 Electron。 |
| `start-service.sh` | 43 | 启动网页服务：端口校验、运行探测、按需构建、`vite preview`。 |
| `mcp/core.ts` | 363 | MCP 纯逻辑层：解析、校验、信息、四格式转换、编辑操作清单与执行、分享链接编码。 |
| `mcp/index.ts` | 189 | 注册 7 个 MCP 工具（McpServer + zod + annotations）。 |
| `mcp/server.mjs` | 52 | stdio 启动器：esbuild 内存打包 + `module.registerHooks` + `serveStdio`。 |
| `mcp/test.mjs` | 122 | 7 项端到端测试，含真实 stdio 客户端连接。 |
| `mcp/mcp.json` | 8 | MCP 客户端配置示例。 |

桌面外壳的几点实现细节：

- **不占端口。** 页面通过自定义协议从本地文件读取，`registerSchemesAsPrivileged` 必须在 `app.whenReady()` 之前调用，协议才会被当作标准、安全的来源。
- **CSP 放行 blob:。** 响应头带 `Content-Security-Policy`，其中 `script-src` 与 `worker-src` 都包含 `blob:`——Tone.js 会从 blob 创建 Worker 和 AudioWorklet 模块，不放行会导致播放进度停住。
- **默认隔离。** 窗口使用 `contextIsolation: true`、`nodeIntegration: false`、`sandbox: true`，不加载 preload；页面内外的导航与新窗口一律拦截，只有 `http(s)` 链接交给系统浏览器打开。

## 依赖

| 包 | 版本 | 用途 |
| --- | --- | --- |
| `musicxml-io` | 0.14.0 | 解析 MusicXML / `.mxl` / ABC，结构校验，导出 MIDI 与时间映射。MIT 许可。 |
| `@tonejs/midi` | 2.0.28 | 读回导出的 MIDI 字节，提供音轨、音符时间与时值，用于试听和卷帘。 |
| `tone` | 15.1.22 | Web Audio 合成器与 Transport 调度。 |
| `typescript` | 5.9.3 | 严格模式类型检查（`strict`、`noUnusedLocals`、`noUnusedParameters`）。 |
| `vite` | 8.4.2 | 开发服务器与生产构建。 |
| `electron` | 45.6.1 | 桌面客户端外壳（devDependency）。 |
| `@modelcontextprotocol/server` | ^2.5.0 | MCP 服务端 SDK：`McpServer`、`serveStdio`、内存传输。 |
| `@modelcontextprotocol/node` | ^2.1.2 | MCP SDK 的 Node 运行时适配。 |
| `zod` | ^4.6.7 | MCP 工具输入 schema 校验。 |
| `@modelcontextprotocol/client` | ^2.5.0 | MCP 客户端（devDependency，仅 `mcp:test` 使用）。 |
| `esbuild` | ^0.28.2 | 启动时在内存中打包 MCP 入口（devDependency）。 |
