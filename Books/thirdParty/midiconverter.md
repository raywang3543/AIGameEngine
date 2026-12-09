# MidiConverter 乐谱转 MIDI 工具

`ThirdParty/MidiConverter` 是一个纯前端工具：上传 MusicXML（`.xml`、`.musicxml`、`.mxl`）或 ABC 记谱（`.abc`）乐谱，在浏览器内解析、校验并导出标准 MIDI 文件，同时提供钢琴卷帘和即时试听。同一份页面既可以作为网页服务访问，也可以用 Electron 桌面客户端打开。包版本为 1.0.0（`private`，ESM），技术栈是 Vite 8 + TypeScript 5.9 + musicxml-io + Tone.js，桌面外壳用 Electron 45。页面标注“纯本地 · 不上传文件”，解析、试听、导出全部在本地完成，没有后端、CLI 或 MCP 服务。[页面入口](../../ThirdParty/MidiConverter/index.html) · [包定义](../../ThirdParty/MidiConverter/package.json) · [全部逻辑](../../ThirdParty/MidiConverter/src/main.ts) · [桌面外壳](../../ThirdParty/MidiConverter/electron/main.cjs)

## 项目功能与作用

| 能力 | 行为 | 实现位置 |
| --- | --- | --- |
| 乐谱解析 | 按**文件内容**识别，不看扩展名：ZIP 魔数（`PK\x03\x04`）按 `.mxl` 压缩包走 `parseAuto(Uint8Array)`；含 `score-partwise` / `score-timewise` 根元素按 MusicXML 文本走 `parseAuto(text)`；出现 `X:`（允许前置 BOM、空行与 `%` 注释）或 `K:` 字段按 ABC 走 `parseAbc`；都不匹配时交给 `parseAuto` 报出明确错误。单个文件上限 25 MB。 | [src/main.ts](../../ThirdParty/MidiConverter/src/main.ts) `parseFile` / `loadFile` |
| 乐谱信息 | 显示标题（`workTitle`、`movementTitle`，都没有时为“未命名乐谱”）、声部数、小节数、音符数、时长和识别出的格式。 | `loadFile` |
| 结构校验 | 调用 `validate(score)`，分三档提示：错误（`errors`，红色）、提示（`warnings`，黄色）、通过（“乐谱结构校验通过。”）。**存在错误时停止导出**：下载按钮禁用、导出区显示“校验未通过，已停止导出”，但仍可试听和查看卷帘；只有警告时照常导出。解析出的音符数为 0 时同样停止导出，导出区显示“没有可导出的音符”。 | `loadFile` |
| MIDI 导出 | `exportMidiWithTimingMap(score, { defaultTempo: 120 })` 生成 SMF Type 1、默认 480 TPQ 的 MIDI 字节，以及 MIDI 时间 ↔ 小节/拍的时间映射 sidecar。 | `loadFile` |
| 即时试听 | 用 `@tonejs/midi` 读回刚导出的字节，再用 Tone.js 合成播放，所以“听到的就是导出的 MIDI 本身”。旋律轨用 `PolySynth`（最多 64 复音），打击乐轨用 `MembraneSynth`。 | `ensureSynths` / `buildSchedule` |
| 播放控制 | 播放/暂停、停止、进度条拖动跳转、倍速（0.5×、0.75×、1×、1.25×、1.5×、2×）、音色（柔和钢琴、圆润、管风琴、电子）、音量。播到结尾自动停止并回到 0:00。 | `togglePlay` / `stopPlayback` / 事件区 |
| 钢琴卷帘 | 两层 Canvas：底层画音符（音域按乐谱实际音高自适应，打击乐轨半透明），上层画播放头；按设备像素比缩放，窗口变化时重绘。 | `drawRoll` / `drawPlayhead` |
| 下载 | 把导出的字节包成 `audio/midi` Blob 触发下载，文件名为源文件名去掉扩展名后加 `.mid`（没有源名时退回标题或 `score`）。校验有错误时按钮禁用，点击也不会触发下载。 | 下载事件 |

导出与试听的几个关键细节：

- **倍速不改变导出文件。** 倍速在排程时把每个音符的时间与时值除以 `rate`（`note.time / rate`），导出的 MIDI 仍是原速；切换倍速会重建排程并按乐谱时间恢复播放位置。
- **时长取两者较大值。** 页面时长用 `max(sidecar.durationSec, midi.duration)`，避免 `@tonejs/midi` 自己的速度映射与导出时间线不一致。
- **sidecar 只用于页面，没有导出。** `TimingSidecar`（含 `durationSec`、`ticksPerQuarterNote`、按小节与速度变化生成的 `breakpoints`、以及延音/渐慢等 `expressions`）当前只用来算时长，页面上没有下载它的入口。
- **打击乐识别依赖导出结果。** 是否走鼓合成器取决于 `@tonejs/midi` 解析出的 `track.instrument.percussion`；鼓音符时值上限 0.3 秒，力度下限 0.05。
- **卷帘音域自适应。** 音域取乐谱中最低与最高音符，两侧各留 2 个半音，跨度不足 24 个半音时向两侧补足，并限制在 MIDI 0–127；没有音符时回退到 A0–C8。横向参考线画在每个 C 上，音符高度固定为画布高度的约 1/88（最小 1.5 像素），只有宽度随时值变化。
- **校验错误只挡导出，不挡试听。** 有错误时仍会生成 MIDI 并可播放、查看卷帘，方便对照问题；下载按钮禁用，导出区文案改为“校验未通过，已停止导出”。
- **空乐谱不会导出。** 音符数为 0 时（例如正文里恰好出现 `K:` 行的普通文本被识别成 ABC）同样禁用下载，提示“乐谱中没有任何音符，已停止导出”，避免得到一份空 MIDI。

## 启动方式

源码环境需要 **Node.js 20.19+ 或 22.12+**（Vite 8 的要求；musicxml-io 自身要求 20.12+）和 npm。以下命令在 `ThirdParty/MidiConverter` 目录内执行。

```bash
cd ThirdParty/MidiConverter
npm ci
```

| 入口 | 命令 | 说明 |
| --- | --- | --- |
| 桌面客户端 | `bash start-client.sh`（或 `npm run client`） | Electron 窗口，通过自定义协议 `midi-converter://app/` 直接读取 `dist/`：**不占用端口，也不需要先启动网页服务**。脚本会检查依赖、源码比 `dist/` 新时自动重新构建，再拉起 Electron；额外参数原样传给 Electron。 |
| 网页服务 | `bash start-service.sh [端口]` | 默认端口 7002。脚本先探测该端口是否已运行本服务（已运行则提示并退出），再按需安装依赖、构建，最后 `vite preview --host 127.0.0.1 --port <端口> --strictPort`。 |
| 网页开发 | `npm run dev` | Vite 开发服务器，固定监听 `127.0.0.1:7001`。 |
| 构建 | `npm run build` | 先 `tsc --noEmit` 做严格类型检查，再 `vite build` 输出到 `dist/`。当前产物为 `index.html` 5.91 KB、CSS 5.40 KB、JS 398.85 KB（gzip 109.76 KB）。 |
| 网页预览 | `npm run preview` | 预览 `dist/`，固定监听 `127.0.0.1:7002`；与 `start-service.sh` 等价，只是没有探测与自动构建。 |
| 客户端联调 | `npm run client:dev` | 需要先启动 `npm run dev`，客户端改为加载 `http://127.0.0.1:7001`，改源码即时生效。 |

两点注意：

- **端口固定且不顺延。** `vite.config.ts` 把开发端口设为 7001、预览端口设为 7002，并开启 `strictPort`：端口被占用时直接报错退出，不会自动换到别的端口。7001–7008 是仓库里四个第三方项目统一分配的端口段，MidiConverter 占 7001 和 7002；桌面客户端不占端口。
- **不能直接双击 `dist/index.html`。** 构建产物用绝对路径 `/assets/...` 引用脚本和样式，且是 `type="module"`，`file://` 下无法加载，必须经 HTTP 服务或桌面客户端访问。

## 使用方法

1. 打开页面，把乐谱拖进上传区，或点击上传区（也可用键盘 Enter/空格）选择文件。文件选择框只列出 `.xml`、`.musicxml`、`.mxl`、`.abc`，但格式按内容识别，拖入其他扩展名的有效乐谱同样能解析；内容既不是 MusicXML 也不是 ABC 时直接报解析失败。
2. 查看“2. 乐谱信息”里的标题、声部、小节、音符、时长、格式，以及下方的校验提示。红色提示表示结构有错误或没有任何音符，此时不能导出，需要先修正乐谱；黄色提示只是警告，可以照常导出。
3. 在“3. 试听与导出”里点击播放试听。拖动进度条松手后跳转到对应位置；改倍速、音色、音量立即生效，播放中改倍速会从当前乐谱位置继续。点击“更换文件”可换一份乐谱。
4. 点击 **下载 MIDI 文件** 保存 `.mid`。导出区会显示标题、文件大小和音轨数；校验未通过时按钮为禁用状态。

解析失败时页面会显示“解析失败：<解析器英文错误>。请确认文件是有效的 MusicXML 或 ABC 乐谱。”，同时隐藏信息卡和播放器。

## 代码结构

页面逻辑集中在 `src/main.ts`（520 行），桌面外壳是一个独立的 Electron 主进程文件。

| 文件 | 行数 | 作用 |
| --- | --- | --- |
| `index.html` | 123 | 页面骨架：三张卡片（上传、乐谱信息、试听与导出）、控件与无障碍标签。 |
| `src/main.ts` | 520 | 全部逻辑，依次是 DOM 取值、状态、文件加载（内容识别、校验、导出）、播放调度、钢琴卷帘、事件绑定。 |
| `src/style.css` | 180 | 深色主题与响应式布局（宽度 ≤ 640px 时信息网格变两列、导出区改为纵向）；`[hidden]` 规则保证隐藏元素不被自身的 `display` 覆盖。 |
| `vite.config.ts` | 8 | 固定开发端口 7001、预览端口 7002，并开启 `strictPort`。 |
| `electron/main.cjs` | 189 | 桌面外壳：注册 `midi-converter://app/` 协议读取 `dist/`（带 CSP，只允许读取 `dist/` 内的文件）、窗口与中文菜单、单实例、外部链接交给系统浏览器；设置 `ELECTRON_DEV_URL` 时改为加载开发服务器。 |
| `start-client.sh` | 28 | 启动桌面客户端：检查依赖、源码比 `dist/` 新时重新构建、拉起 Electron。 |
| `start-service.sh` | 43 | 启动网页服务：端口校验、运行探测、按需构建、`vite preview`。 |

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
