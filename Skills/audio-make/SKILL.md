---
name: audio-make
description: 当用户提出作曲需求（如写旋律、发展动机、编写新声部或创作游戏 BGM），先按 references/original-composition.md 采用 music-composition-skills 的流程填写 ARR-SPEC，再由 Agent 写成 MusicXML 或 ABC，用 pipeline.py --input 校验、出谱和渲染。支持按关键词从 music21 内置曲库或 thesession.org 检索现有曲谱，用 music21 做二次创作（移调/变速/换拍/截取/换乐器、和声编配、旋律变奏、前奏尾奏与组曲拼接），用 scoreproof 修复并生成校验报告与 SVG 五线谱，再用 tinysoundfont 渲染 WAV、lameenc 编码 MP3。交付最终 MusicXML、SVG、WAV、MIDI、MP3 和 Report.md，中间产物自动清理。用户提到乐谱、五线谱、ABC、MusicXML、MIDI、MP3、WAV、配伴奏、移调、改编、导出音频与谱面、爱尔兰民间音乐、thesession、music21、scoreproof，或者给出 .abc/.musicxml 文件要求“转成音频和谱面”时，也使用本技能。用户说“从技能的曲库中寻找乐谱”时，按 music21 内置曲库处理，检索时用 --source corpus。
---

# 乐谱管线（audio-make）

把「一段音乐描述或一份乐谱」变成 6 类交付文件：**最终 MusicXML 乐谱 + SVG 五线谱 + WAV + MIDI + MP3 + Report.md**。
中间产物（原始谱、编曲谱、修复谱、各步 JSON 报告）在管线结束前自动清理，交付目录不留冗余。

## 管线

本地乐谱可以由 Agent 按描述写出、从用户提供的文件读取，或由 `fetch_score.py` 按关键词从曲库获取。

```
                本地乐谱
                    │
                    ▼
             compose.py（二次创作，music21）
                    │  .arranged.musicxml
                    ▼
        repair_render.py（scoreproof：修复 + 报告 + SVG）
                    │  .repaired.musicxml + .svg + 报告
                    ▼
        render_audio.py（MIDI → tinysoundfont → WAV → lameenc → MP3）
                    │
                    ▼
        pipeline.py 收尾规整（finalize_output）：
          修复谱定名 <name>.musicxml、报告定名 Report.md、清理中间产物、校验 6 类文件
```

音频始终基于**修复后**的乐谱渲染，因此听到的内容与谱面一致；交付目录里这份谱就是 `<name>.musicxml`。

## 可移植性

整套管线**只依赖 Python 解释器与 pip 包**，不调用 fluidsynth、ffmpeg、brew 等任何命令行程序，
也不读取 `~/Library`、`~/.fluidsynth`、`/usr/share/sounds` 之类的本机路径（音色库只认技能目录或 `MSP_SOUNDFONT`）：

| 环节 | 实现 | 说明 |
| --- | --- | --- |
| WAV | `tinysoundfont` | 进程内加载 SoundFont 并按 MIDI 事件时间渲染 |
| MP3 | `lameenc` | 进程内把 PCM 编码成 MP3；不可用时回退 `pydub` + `imageio-ffmpeg` 自带二进制 |
| 音色库 | `assets/soundfonts/basic/GeneralUser-GS.sf2` | 技能默认库，随技能目录迁移；缺失时 `setup_env.py` 自动下载；进阶库放 `assets/soundfonts/advanced/` 按需指定 |

换到另一台机器只需要：拷贝技能目录 → `python3 scripts/setup_env.py` → `python3 scripts/env_check.py`。
`.venv` 含绝对路径、不要一起拷贝，让 `setup_env.py` 在新机器上重建。

## 运行前先确认虚拟环境（每次执行脚本前）

任何脚本启动时都会做一次运行时自检（`ensure_runtime()`）：当前解释器缺依赖就自动切到技能自带的 `.venv`；
但 **`.venv` 不存在时它只报错退出（退出码 2），不会自动重建**。所以执行任何脚本前，先确认 `.venv` 在不在，
不在就先重建，再跑脚本：

```bash
test -x .venv/bin/python || python3 scripts/setup_env.py   # 没有 .venv 就先重建（约 1–2 分钟）
python3 scripts/env_check.py                               # 可选：确认解释器、依赖、引擎、音色库都就绪
```

看到 `运行环境不满足要求 … 请先执行一次环境准备` 就是这个情况：先跑 `setup_env.py`，再重跑原来的脚本。
`.venv` 含绝对路径，换机器、被删除或从别处拷来后都不可用——不要恢复旧目录，直接重建。
默认音色库在 `assets/soundfonts/basic/GeneralUser-GS.sf2`（进阶库在 `assets/soundfonts/advanced/`）、不属于 `.venv`，重建时会自动检测并跳过下载。

## 首次使用

```bash
python3 scripts/setup_env.py     # 建 .venv（Python 3.12）+ 装 pip 依赖 + 下载音色库到 assets/soundfonts/basic/
python3 scripts/env_check.py --full   # 自检：解释器、依赖、WAV 引擎、音色库、MP3 编码器、曲库、API
```

所有脚本都可以直接用 `python3 scripts/xxx.py` 调用：脚本检测到依赖缺失时会自动切换到技能自带的 `.venv`。**不要**用系统 Python 直接 `import music21`——scoreproof 与 music21 ≥10 都需要 Python ≥3.12。

默认用 Python 3.12 建环境（`setup_env.py --python 3.13` 可改）。虚拟环境**一律用 Python 标准库 `venv` 在技能目录内创建、依赖用 `pip` 安装**，不需要 `uv`。
3.13/3.14 也能跑，但 pydub 0.25.1 在 3.13+ 上需要 `audioop` 垫片，`requirements.txt` 已按版本声明 `audioop-lts`，无需额外处理。

## 检索来源约定

用户说“从技能的曲库中寻找乐谱”时，一律按 **music21 内置曲库**处理，检索时显式传 `--source corpus`。
这是调用方的约定，脚本本身不会识别这句话，仍需要这个参数才生效。

## 从描述创作原创乐谱

1. 新写旋律、发展已有动机或为配乐编写新声部时，动笔前先读作曲工作流。按立意、曲式、主题发展、旋律与和声、配器、出谱的顺序完成 `ARR-SPEC`，再把逐音符的源谱写入 `Tools/Agent/`。多声部用 MusicXML，单声部可用 ABC。详见[原创作曲流程](references/original-composition.md)。
2. 将写好的源谱交给 `pipeline.py --input`，沿用 `audio-make` 的修复、出谱和音频渲染。需要脚本代做变奏或快速伴奏时按曲目选用二次创作参数，并在渲染后对照 `ARR-SPEC` 核对结果。见[二次创作参数](references/compose-ops.md)。
3. 核对最终乐谱和音频。循环 BGM 检查实际 WAV 时长和首尾衔接，有游戏播放环境时用实际交付格式试听。交付报告记录旋律和编配来源、主要创作决定与实际使用的音色库。

已有乐谱只需转换、移调、变速、换乐器或应用已有编配参数时，直接走 `--input`。用户要求寻找现有曲目时用 `--query`。

在技能目录执行，例如将已写好的多声部源谱交给管线处理。

```bash
python3 scripts/pipeline.py --input ../../Tools/Agent/original.musicxml --name original
```

## 三种用法

```bash
# 1) 本地乐谱（.abc / .musicxml / .mxl / .mid）→ output/my-tune/
python3 scripts/pipeline.py --input tune.abc --name my-tune

# 2) 关键词检索（默认先 thesession.org，再 music21 曲库）→ output/<曲名>/
python3 scripts/pipeline.py --query "drowsy maggie" --source session
python3 scripts/pipeline.py --query "bach" --source corpus --limit 5 --pick 0

# 3) 先看候选再决定（不写任何文件）
python3 scripts/pipeline.py --query "cooley's" --list

# 换输出根目录（子目录规则不变）：--out-dir ~/Music/scores
# 排查问题时保留中间产物：--keep-intermediates（默认清理）
```

常用组合：

```bash
# 移到 A 大调 + 分解和弦伴奏 + 前奏尾奏，并额外导出 PNG 便于目视检查
python3 scripts/pipeline.py --input tune.abc \
  --to-key "A major" --harmonize arpeggio --intro 1 --outro 1 --png

# 截取 1-8 小节、换成小提琴、加快速度
python3 scripts/pipeline.py --input tune.abc \
  --bars 1-8 --instrument Violin --tempo 132

# 两首拼成组曲
python3 scripts/pipeline.py --input a.abc --append b.abc --suite-title "Set"
```

分步执行时用单步脚本：`fetch_score.py`（取谱）、`compose.py`（二次创作）、`repair_render.py`（修复 + SVG + 报告）、`render_audio.py`（MIDI/WAV/MP3）。每个脚本都支持 `--json` 便于程序化处理，`--help` 查看全部参数。
**单步脚本的产物是中间态，规整只由 `pipeline.py` 保证**：调试时把它们的 `--out-dir` 指到临时目录，
不要指向交付目录，否则会重新引入中间文件。

## 游戏 BGM：音色库选型与响度统一

制作游戏背景音乐时，音色库决定听感与风格，且不同库的原始响度差异很大，必须做归一化处理。

### 按游戏类型选音色库

| 游戏类型 / 场景 | 推荐音色库 | 理由 |
| --- | --- | --- |
| 通用、多风格、不知道选哪个 | `FluidR3 GM`（~148 MB，MIT） | 钢琴温暖、弦乐丰富、各乐器平衡，最全能 |
| 复古 / 像素 / 8-16bit 怀旧 | `TimGM6mb`（6 MB）、SC-55 类 SF2 | 体积小、老式音源质感 |
| 日系 JRPG / 动漫 / J-POP | `SGM_V2_01.sf2`（~97 MB） | 日系流行与游戏音色调校 |
| 摇滚 / 动作 / 射击 | `Arachno SoundFont - Version 1.0.sf2`（~148 MB） | 动态硬朗，源自经典游戏 MIDI 音源 |
| 史诗 / 奇幻 / 管弦大编制 | `Timbres of Heaven`（~430 MB）、`MuseScore General` | 细节最丰富，弦乐与管弦乐突出 |
| 资源紧张 / 快速迭代 | `GeneralUser-GS.sf2`（~31 MB，技能默认） | 加载快、GS 布局变奏多 |

音色库放在 `assets/soundfonts/`，分两级目录：

- `assets/soundfonts/basic/` —— 基础版，只放技能默认库 `GeneralUser-GS.sf2`（**不传参数时的默认选择**）
- `assets/soundfonts/advanced/` —— 进阶版，放 `FluidR3_GM_GS`、`TimGM6mb`、`SGM_V2_01`、`Arachno` 等进阶库，**不会自动启用**

用 `--soundfont "assets/soundfonts/advanced/<文件名>.sf2"` 指定；文件名含空格要加引号，也可只传裸文件名（如 `--soundfont TimGM6mb.sf2`，按进阶版→基础版顺序查找）。也可用 `MSP_SOUNDFONT` 环境变量批量切换。**注意：把文件放进 `advanced/` 不会自动切换**——默认始终用 `basic/` 下的 `GeneralUser-GS.sf2`，必须显式传参或走下面的 manifest 推断。切换范围仅限 `.sf2` / `.sf3`；Kontakt、SFZ 等专有格式不支持。

### 从项目 manifest 自动推断（推荐）

制作游戏 BGM 时，用 `--manifest` 指向项目的 `project/plans/manifest.json`，技能会按它自动决定音色库和归一化目标，无需每次手敲参数：

```bash
python3 scripts/pipeline.py --input level1.mid --name level1 \
  --manifest ../../project/plans/manifest.json
```

manifest 里可写显式字段（最高优先级，供人工或上游 Agent 定稿）：

```json
"audio": {
  "soundfont": "TimGM6mb.sf2",
  "normalizeTo": 0.89
}
```

未写 `audio` 字段时按项目标签自动推断：`artStyle` 优先于 `genre`，例如 `pixel` → `TimGM6mb`、`anime` → `SGM_V2_01`、`action`/`shooter` → `Arachno`、`rpg` → `SGM_V2_01`、`casual`/`puzzle` → `GeneralUser-GS`；命中标签即套用归一化 `0.89`。标签推断出的音色库文件必须在 `assets/soundfonts/` 的某一级目录中存在，否则回退到默认库。

**优先级（高 → 低）**：命令行 `--soundfont` / `--normalize-to` > manifest `audio` 显式字段 > manifest 标签推断 > `MSP_SOUNDFONT` 环境变量 > 技能默认库 `basic/GeneralUser-GS.sf2`。报告 `audio.engine.soundfont_source` / `normalize_source` 记录本次的值来自哪一层，便于核对。

### 响度归一化

不同音色库原始峰值差异可达 7 倍（实测 SGM_V2_01 峰值 0.067、Arachno 0.468）。直接用会导致游戏里不同关卡的 BGM 忽大忽小。用 `--normalize-to` 把 WAV 峰值统一到同一水平：

```bash
# 所有 BGM 统一归一化到 0.89（留 11% headroom 防削波）
python3 scripts/pipeline.py --input level1.mid --name level1 \
  --soundfont "assets/soundfonts/advanced/SGM_V2_01.sf2" \
  --normalize-to 0.89 --tail-seconds 0
```

- 取值 `0~1`，推荐 `0.89`；默认 `0` 表示不归一化，保持原行为。
- 报告 `audio.wav.peak_before` / `peak` 记录归一化前后峰值，`audio.engine.normalize_to` 记录目标值。
- 归一化在 WAV 写出前完成，MP3 由该 WAV 编码，因此两种产物响度一致。
- `--gain` 是合成器增益（影响整体音量与动态），`--normalize-to` 是输出峰值对齐（只缩放最终波形），两者可同时使用；统一响度用后者，不要靠手动调 gain。
- 若曲子含 `--fade-out-ms`，淡出在归一化之后作用于 MP3，不影响已写出的 WAV 峰值。
- BGM 循环用 `--tail-seconds 0`（技能默认已关），保证时长等于乐谱时值、可无缝 loop。

## 二次创作参数（速查）

| 类别 | 参数 | 说明 |
| --- | --- | --- |
| 基础 | `--transpose +2` / `--to-key "G major"` / `--octave -1` | 移调（半音、音程名或目标调） |
| 基础 | `--tempo 132` / `--tempo-scale 1.15` | 设定或按比例调整速度 |
| 基础 | `--meter 3/4` | 换拍并重划小节（音高时值不变） |
| 基础 | `--bars 1-8` | 截取小节（`5-`、`-16` 亦可） |
| 基础 | `--instrument Violin` | 更换乐器（`--instrument-part N` 只改一个声部） |
| 和声 | `--harmonize block\|arpeggio\|alberti\|waltz\|bass` | 配和弦标记 + 伴奏声部 |
| 和声 | `--chord-per-bar 2` / `--accompaniment-instrument "Acoustic Guitar"` | 和弦密度与伴奏乐器 |
| 变奏 | `--vary ornament\|rhythm\|motif\|octave`（可重复） | 邻音装饰 / 节奏加密 / 主题变形 / 八度叠奏 |
| 变奏 | `--vary-density 0.4` / `--seed 42` | 密度与随机种子（同种子结果可复现） |
| 变奏 | `--motif-bars 2` / `--motif-transforms sequence,inversion,retrograde` | 动机长度与变形序列 |
| 结构 | `--intro N` / `--outro N` | 前奏 / 尾奏小节数 |
| 结构 | `--form AABA --section-bars 4` / `--sections "1-8,9-16"` | 段落重排与重复 |
| 结构 | `--append b.abc c.abc --suite-title "Set"` | 拼接成组曲 |

操作按固定顺序应用：`append → sections → meter → transpose → tempo → instrument → vary → harmonize → intro → outro`。顺序影响结果（例如先截取再移调，和先移调再截取得到的日志不同）。完整语义、限制与例子见 `references/compose-ops.md`。

## 产物（交付目录只保留 6 类文件）

`--out-dir` 根目录（默认 `./output`）下会得到 `<name>/` 子目录。管线结束前会做一次「规整」：
把修复后的乐谱定名为 `<name>.musicxml`、报告定名为 `Report.md`，**清理全部中间产物**。
单页谱面时目录里恰好是下面 6 个文件：

| 文件 | 内容 |
| --- | --- |
| `<name>.musicxml` | 最终乐谱（scoreproof 修复后；音频与谱面的共同来源） |
| `<name>.svg` | 五线谱（Verovio 雕刻；多页时每页一个 SVG，见下方说明） |
| `<name>.wav` | tinysoundfont 渲染的音频（16-bit 立体声，默认无额外尾音，便于 BGM 无缝循环） |
| `<name>.mid` | MIDI（由最终乐谱经 scoreproof 校验转换） |
| `<name>.mp3` | lameenc 编码的 MP3（默认 192k；`--mp3-encoder ffmpeg` 可改走 pydub + ffmpeg） |
| `Report.md` | 完整报告：来源、创作记录、修复项、置信度、音频参数、产物清单 |

**多页谱面是唯一例外**：SVG 按页拆成多个文件（`<name>.svg`、`<name>-2.svg` …），其余 5 类各 1 个，
报告「产物清单」会逐页列出。这是谱面完整性的要求，不视为多余产物。

**被清理的中间产物**：`<name>.source.abc/.musicxml`（原始谱）、`<name>.arranged.musicxml`（编曲谱）、
`<name>.repaired.musicxml`（修复谱，已定名为 `<name>.musicxml`）、`<name>.repair.json` / `.audio.json` /
`.report.json` / `.repair.md` / `.compose.json`（各步报告）、`--png` 生成的 PNG 预览。
需要排查问题时加 `--keep-intermediates` 保留它们（此时仍会额外生成 `<name>.musicxml` 与 `Report.md`）。

**报告里的路径是相对报告文件的**：`Report.md` 里所有路径都相对**报告文件所在目录**书写
（同一目录的产物就是纯文件名），并且只指向这 6 类交付文件，不会出现已清理中间文件的死链。
所以把整个输出目录复制或移动到别处，产物路径依然有效。
两点例外：输入谱与音色库如果在输出目录之外，会写成 `../…` 形式——只移动输出目录时这两条会失效，需要时用 `--out-dir` 重新生成。
终端摘要与 `--json` 仍打印绝对路径，便于直接打开。

**每首音乐一个目录**：默认输出根目录是 `./output`，每次生成都会在根目录下建一个以音乐名为名的子目录
（`output/<name>/`），该曲的全部交付文件与报告都放在里面——多次生成不会互相覆盖，整首曲子可以连同报告一起移动或删除。
`--out-dir` 改的是**根目录**，子目录规则不变。

**输出目录就是最终目录**：`--out-dir` 直接指向你要交付的根目录（默认 `./output`），不要先在临时目录生成再复制。

## 交付前必须确认

1. **6 类交付文件齐全**：`pipeline.py` 结束时会自检（清理中间产物后逐个校验存在且非空），缺文件会直接报错；不要在它报错后仍然声称完成。单页谱面时目录里恰好 6 个文件；多页谱面时 SVG 会多出几页，见「产物」章节。
2. **SVG 是真谱面**：`Report.md` 的「五线谱（SVG）」章节必须显示"谱面内容校验：通过"。想亲眼确认就加 `--png --keep-intermediates` 导出 PNG 预览并打开查看（这两个参数会临时打破"只留 6 个文件"的规范，检查完删掉 PNG 即可）。
3. **报告里的置信度与复检**：关注 `Report.md`（或 `--json` 输出）里的 `repair.confidence`（`exact`/`high`/`medium`/`low`）、`note_recall`，
   以及 `repair.summary.issues`（修复前）与 `issues_after`（修复后复检）。置信度低于 `high`、
   或复检后仍有问题时，要在回复里说明。
4. **音频时长可能长于谱面时值**：MIDI 导出会**展开反复记号**，所以带 `|:` `:|` 的曲子音频会按反复次数变长，
   这是正确行为，不要当成错误。
5. **速度**：检索得到的谱会按曲式补一个惯用速度（`Q:`）；本地谱若没标速度，音频按 120 BPM 渲染，
   报告会提示，可用 `--tempo` 覆盖。
6. **和声编配是启发式的**：`--harmonize` 用规则选和弦，不是人工校对。交付时必须说明这一点，建议用户听一遍。
7. **来源与权利**：thesession.org 与 music21 曲库的曲目版权各自独立，公开发布前提醒用户确认权利状况。
8. **音频引擎**：`Report.md` 的「音频」章节（或 `--json` 的 `audio.engine`）记录实际使用的 WAV 引擎（tinysoundfont）、MP3 编码器（lameenc 或 pydub+ffmpeg）与音色库路径；若 MP3 回退到了 ffmpeg，要在回复里说明。
9. **报告路径**：`Report.md` 里的路径相对报告文件所在目录，且只指向 6 类交付文件；交付前确认产物路径能在报告旁边解析到（`../…` 形式的输入谱/音色库除外）。若发现报告里是绝对路径，说明用的是旧版本脚本，重跑即可。

## 已知坑（都已在脚本内处理）

- **音色库再分发条款未确认**：GeneralUser GS 仓库里没有 LICENSE 文件，所以技能不随仓库分发该文件，而是由 `setup_env.py` 按需下载到 `assets/soundfonts/basic/`。要把音色库一起打包给别人时，先自行确认授权。
- **MP3 编码有回退链**：默认 `lameenc`（纯库、无子进程）；它不可用时自动改用 `pydub` + ffmpeg，ffmpeg 优先取 `imageio-ffmpeg` 自带二进制，其次才是系统 PATH。任何一条路径都要求产出非空文件，否则直接报错，不会静默失败。
- **系统 ffmpeg 可能损坏**：本机就出现过 `libx265.215.dylib` 缺失导致 ffmpeg 崩溃。脚本会实际执行 `-version` 探测；因为默认走 lameenc，这条路径平时用不到。
- **尾音**：默认不渲染额外尾音（`--tail-seconds 0`），WAV 时长与乐谱时值一致，便于 BGM 无缝循环。需要释音自然衰减时显式加 `--tail-seconds 1~2`，此时 WAV 会比乐谱时值略长。
- **扁平声部导出 MusicXML 会让长度翻倍**：所有合成声部（伴奏等）在导出前统一 `makeMeasures`；重建声部时保持原有结构风格，避免“小节 + 扁平元素”混合。
- **thesession 的 ABC 只有正文**：拍号由曲式推断、调性字段（`Edorian`、`Dmajor`）需要转成 ABC 的 `K:` 写法，
  速度按曲式补 `Q:`（如 jig 用 `Q:3/8=116`），规则见 `references/thesession-api.md`。推断不出时会在报告里给出警告。
- **修复后会再校验一次**：报告里同时给出修复前后的校验问题数；复检仍有问题时不要声称“已修好”。
- **music21 曲库首次检索较慢**：要建立索引，第一次可能要几十秒。
- **music21 曲库条目不能一律 `corpus.parse(path)`**：部分条目要用检索结果自带的 `parse()`，脚本已按此处理。

排错细节见 `references/troubleshooting.md`；scoreproof 的接口与报告字段见 `references/scoreproof.md`。

## 目录

```
audio-make/
├── SKILL.md
├── requirements.txt
├── scripts/
│   ├── msp_common.py      # 运行时自举、scoreproof 调用、音色库/编码器解析
│   ├── setup_env.py       # 一次性环境准备（建 venv + 装依赖 + 下载音色库）
│   ├── env_check.py       # 依赖自检
│   ├── fetch_score.py     # 检索与取谱
│   ├── compose.py         # 二次创作
│   ├── repair_render.py   # scoreproof 修复 + 报告 + SVG
│   ├── render_audio.py    # MIDI → WAV（tinysoundfont）→ MP3（lameenc）
│   └── pipeline.py        # 一键编排（主入口）
├── assets/
│   └── soundfonts/
│       ├── basic/
│       │   └── GeneralUser-GS.sf2 # 技能默认库，setup_env.py 按需下载，不随仓库分发
│       └── advanced/              # 进阶库：FluidR3_GM_GS / TimGM6mb / SGM_V2_01 / Arachno，按需指定
├── references/
│   ├── compose-ops.md     # 二次创作参数完整说明
│   ├── original-composition.md # 原创作曲流程与本地出谱交接
│   ├── music-composition-skills/ # 作曲子技能、ARR-SPEC 模板与参考资料
│   ├── scoreproof.md      # scoreproof 接口与报告字段
│   ├── thesession-api.md  # API 结构与 ABC 头合成规则
│   └── troubleshooting.md # 环境与常见故障
├── examples/
│   └── drowsy-maggie.abc  # 可直接用于自测的示例
└── output/                # 交付产物（默认根目录；每首音乐一个子目录 output/<name>/，内含 6 类交付文件）
```
