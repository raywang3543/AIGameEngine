# 二次创作参数完整说明

所有操作在 `scripts/compose.py` 中实现，`pipeline.py` 直接透传同名参数。
操作按固定顺序应用，顺序本身就是语义的一部分：

```
append → sections → meter → transpose → tempo → instrument → vary → harmonize → intro → outro
```

例如「先截取 1-8 小节再移调」与「先移调再截取」得到的日志不同；`--append` 必须最先执行，
因为它决定了后续所有操作处理的材料。

每个操作都会往创作日志里写一条记录，最终进入 `<name>.report.md` 的「二次创作」章节。

---

## 基础变换

| 参数 | 取值 | 行为与限制 |
| --- | --- | --- |
| `--transpose` | `+2`、`-3`、`M2`、`P5` | 纯数字按半音处理，其余按 music21 音程名。移调后同步更新调号。 |
| `--to-key` | `"G major"`、`"E minor"`、`"Bb"` | 先识别原调（谱面显式调号优先，否则 `analyze('key')`），再移到目标调。**必须加引号**（含空格）。识别不出原调时会报错，改用 `--transpose`。 |
| `--octave` | `1`、`-1` | 整体八度移动。 |
| `--tempo` | BPM 数字 | 写入 MetronomeMark，并清除原有速度标记。 |
| `--tempo-scale` | `1.15` | 按比例缩放现有速度；谱面没有速度标记时以 120 为基准。 |
| `--meter` | `3/4`、`6/8` | **保持音高与时值不变，只按新拍号重划小节**；跨小节的音会被拆分并加连音线。不会把节奏型改写成新拍子的 idiomatic 写法。 |
| `--bars` | `1-8`、`5-`、`-16`、`8` | 截取小节（1 起始闭区间）。超出乐曲范围会报错。 |
| `--instrument` | `Violin`、`Flute`、`Acoustic Guitar`、`Violoncello` … | 用 `music21.instrument.fromString` 解析；不认识的名字会直接报错并给出示例。 |
| `--instrument-part` | 声部序号（从 0 开始） | 只更换一个声部，默认全部。 |

## 和声编配

| 参数 | 取值 | 行为 |
| --- | --- | --- |
| `--harmonize` | `block` / `arpeggio` / `alberti` / `waltz` / `bass` | 分析旋律 → 写和弦标记（ChordSymbol）→ 生成伴奏声部 |
| `--chord-per-bar` | 正整数，默认 1 | 每小节划分几个和弦 |
| `--accompaniment-instrument` | 乐器名，默认 `Acoustic Guitar` | 伴奏声部乐器；不可用时回退到吉他 |

选和弦的规则（`choose_chord`）：对 12 个根音 × 5 种和弦（大、小、减、属七、小七）打分——
命中旋律音 +3、未命中 −1.5、根音在调内 +1、和弦音全在调内 +0.8、强拍音作根音 +0.6、
延续上一个和弦 +0.2、结尾落在主和弦 +2、七和弦 −0.4，取最高分。

音区与谱号：`block` / `waltz` / `bass` 用低音区（E2–D3）并配低音谱号；
`arpeggio` / `alberti` 留在中音区（G3–G4）并配高音谱号，避免谱面出现大量加线。

**这是启发式规则，不是人工校对。** 交付时必须说明，并建议用户听一遍。

## 旋律变奏

| 参数 | 取值 | 行为 |
| --- | --- | --- |
| `--vary` | `ornament` / `rhythm` / `motif` / `octave`，可重复 | 见下 |
| `--vary-density` | 0–1，默认 0.5 | 命中概率（`ornament` / `rhythm`） |
| `--seed` | 整数，默认 42 | 随机种子，同种子结果完全可复现 |
| `--motif-bars` | 默认 2 | 取前几小节作动机 |
| `--motif-transforms` | `sequence,inversion,retrograde` | 依次追加的变奏段 |
| `--doubling-octave` | 默认 `1` | 叠奏方向 |
| `--doubling-instrument` | 默认 `Flute` | 叠奏声部乐器 |

- `ornament`：把时值 ≥1 拍的长音替换成「调内邻音 + 本音」，在 MIDI 里能听见。
- `rhythm`：把长音拆成两个同音反复（节奏加密）。
- `motif`：取动机后按 `sequence`（调内音级移位）、`inversion`（以首音为轴镜像）、`retrograde`（逆行）
  生成变奏段，追加到旋律声部末尾，其余声部补休止保持对齐。
- `octave`：复制旋律声部并移八度，作为新声部加入。

## 结构改编

| 参数 | 取值 | 行为 |
| --- | --- | --- |
| `--intro` | 小节数 | 主和弦分解（8 分音符），末音落在主音；其余声部补休止 |
| `--outro` | 小节数 | 下行分解 + 末小节主和弦（带延长记号）；其余声部补休止 |
| `--form` + `--section-bars` | `AABA` + `4` | 把乐曲按固定小节数切成 A/B/C… 段，再按字母序列重排，并写入段落标记 |
| `--sections` | `"1-8,9-16,1-8"` | 直接给段落区间，最灵活 |
| `--append` | 一个或多个乐谱文件 | 拼成组曲；按声部序号合并，声部数不足的段落补休止 |
| `--suite-title` | 文本 | 组曲标题 |

前奏、尾奏、动机变奏都只写入旋律声部（其余声部补休止），这样各声部时值始终对齐。

---

## 组合示例

```bash
# 3/4 华尔兹编配（先换拍，再按新拍号配伴奏）
python3 scripts/pipeline.py --input tune.abc --meter 3/4 --harmonize waltz

# AABA 曲式 + 主题变奏 + 分解和弦
python3 scripts/pipeline.py --input tune.abc \
  --form AABA --section-bars 4 --vary motif --harmonize arpeggio

# 移调 + 装饰 + 前后奏，导出 PNG 预览
python3 scripts/pipeline.py --input tune.abc \
  --transpose +2 --vary ornament --vary-density 0.4 --intro 2 --outro 2 --png
```

## 实现上的注意点

- 合成声部（伴奏等）在导出前统一 `makeMeasures`：**扁平声部直接写 MusicXML 会在往返后长度翻倍**。
- 重建声部时保持原声部结构风格（小节或扁平），不产生「小节 + 扁平元素」混合结构。
- 声部标识只沿用非数字 id，避免 music21 的「可能被误认为内存地址」警告。
