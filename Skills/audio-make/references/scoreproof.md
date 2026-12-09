# scoreproof 接口与报告字段

scoreproof（PyPI `scoreproof`，本技能锁定 `0.2.0`）负责三件事：**修复导出瑕疵**、**逐音符校验**、**出谱面**。
它依赖 `music21>=10`、`verovio`、`typst`、`pretty_midi`，因此需要 Python ≥3.12。

> 注意：包的模块 `__version__` 与 `--version` 输出为 `0.1.0`，而 PyPI 发行版是 `0.2.0`。
> 报告里的版本号取自发行版元数据（`importlib.metadata`），以它为准。

## 命令行

脚本通过 `[sys.executable, "-m", "scoreproof", ...]` 调用，保证与技能同一个环境。

```bash
scoreproof validate  tune.abc --json          # 找问题：小节不闭合、音域越界、导出瑕疵
scoreproof convert   tune.abc out.musicxml    # 转换并逐音符校验
scoreproof convert   tune.abc --to midi
scoreproof render    out.musicxml --to svg -o out.svg --page-size a4 --json
scoreproof render    out.musicxml --to png -o out.png
scoreproof render    out.musicxml --to wav -o preview.wav    # 内置音频预览（本技能不用它出 WAV）
scoreproof inspect   out.musicxml --bars 1-8
scoreproof transpose out.musicxml --key "Bb major"
scoreproof extract   score.mxl --each-part
scoreproof formats                                    # 各格式无法承载的内容
```

要点：

- **SVG/PNG/PDF/WAV 只能走 CLI `render`**。Python API 的 `convert()` 只支持
  `musicxml, mxl, midi, abc, mei, humdrum`，传 `to="svg"` 会抛 `ScoreError: Unknown format 'svg'`。
- `render --json` 返回 `{"output", "pages", "files": [...]}`，多页时 `files` 会有多项。
- 结果默认写在输入旁边的新文件名；只有显式给出输出路径才会覆盖。脚本在转换前会先删掉旧文件，避免歧义。
- 任何命令加 `--json` 即可得到机器可读输出。

## Python API

```python
from scoreproof import convert, load, detect_format, FORMATS

result = convert("song.musicxml", "song.mid")
data = result.to_dict()      # 脚本用的就是这份字典
```

`convert(source, destination=None, to=None, source_format=None) -> ConversionResult`，
`ConversionResult` 公开 `software` 与 `to_dict()`。

## `to_dict()` 字段（报告的数据来源）

| 字段 | 含义 |
| --- | --- |
| `confidence` | `exact` / `high` / `medium` / `low` |
| `note_recall` / `note_precision` | 逐音符回读比对结果，1.0 表示无损 |
| `fixes` | 应用的修复规则：`[{rule, count, description}]` |
| `expected_losses` | 目标格式无法承载的内容（如 MIDI 丢歌词、和弦标记、力度、连线、排版） |
| `irregular_bars` | 不规则小节 |
| `warnings` | 警告 |
| `source` / `result` | 规模对比：`parts, measures, notes, duration, lyrics, chord_symbols, dynamics, tempos` |
| `software` | 底层 music21 版本 |

`validate --json` 返回 `{"file", "status", "issues": [{severity, check, detail, count}]}`，
`status` 常见为 `clean` 或 `repaired`。

## 本技能里的用法

`scripts/repair_render.py` 的顺序（以下是**单步脚本的中间产物命名**；`pipeline.py` 收尾会把修复谱定名为
`<name>.musicxml`、报告定名为 `Report.md` 并清理其余中间文件，见 SKILL.md「产物」）：

1. `validate --json` → 记录问题；
2. `convert()` → `<name>.repaired.musicxml`（同时拿到逐音符校验结果）；
3. `render --to svg` → `<name>.svg`（必要时加 `--to png` 预览）；
4. 校验 SVG 含 `<svg` 且含 `<path`/`<g`，否则直接报错，不把空谱面当成功交付；
5. 写出 `<name>.repair.json` 与 Markdown 片段。

音频阶段（`scripts/render_audio.py`）用同一个 `convert()` 把修复后的 MusicXML 转成 MIDI，
所以 MIDI 的 `confidence` 也记录在 `<name>.audio.json` 里。

修复完成后会对 `<name>.repaired.musicxml` **再跑一次** `validate --json`（报告里的 `validate_after`），
并给出修复前后的问题数对比（`summary.issues` / `summary.issues_after`）。复检仍有问题时不要声称“已修好”。

管线进入 scoreproof 之前会先落一份规范化 MusicXML（补齐声部名与空小节），
这样占位声部名（`"MusicXML Part"`）不会每次都触发一条修复项。

**MIDI 导出会展开反复记号**：带 `|:` `:|` 的谱子，音符数与时长都会按反复次数增加，
这与谱面一致，属于正确行为。

## 能力边界

- 不支持 Sibelius / Dorico / Finale / MuseScore 的原生文件，需先导出 MusicXML。
- MIDI 无法承载和弦标记、歌词、排版等信息，`expected_losses` 会如实列出——这是格式限制，不是错误。
- 官方还提供托管 MCP 端点与网页上传；本技能**只使用本地包**，不外发用户乐谱。
