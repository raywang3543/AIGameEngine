# thesession.org API 与 ABC 头合成

The Session 提供只读 API，无需鉴权。文档：<https://thesession.org/api/>

## 端点

| 用途 | 请求 |
| --- | --- |
| 检索曲目 | `GET https://thesession.org/tunes/search?q=<关键词>&format=json&perpage=50&page=1` |
| 曲目详情（含所有 setting） | `GET https://thesession.org/tunes/<id>?format=json` |

`perpage` 最大 50；`page` 翻页。脚本一次取一页并按 `--limit` 截断。

## 检索响应

```json
{
  "q": "cooley's", "total": 10, "pages": 4,
  "tunes": [
    {"id": 1, "name": "Cooley's", "alias": null, "type": "reel",
     "url": "https://thesession.org/tunes/1",
     "member": {"id": 1, "name": null, "url": "..."}}
  ]
}
```

`type` 是曲式（`reel`、`jig`、`hornpipe`、`waltz`、`slip jig`、`polka`、`air` …）。
`--type` 过滤在客户端完成（API 的检索参数不稳定，客户端过滤更可靠）。

## 详情响应

```json
{
  "id": 27, "name": "Drowsy Maggie", "type": "reel",
  "aliases": ["Drowsey Maggie", "..."],
  "settings": [
    {"id": 27, "key": "Edorian",
     "abc": "|:E2BE dEBE|...|",
     "url": "https://thesession.org/tunes/27#setting27",
     "member": {"name": "Jeremy"}, "date": "..."}
  ]
}
```

**关键点：`abc` 只有正文**，没有 `X:/T:/M:/L:/K:` 头。脚本按下面的规则合成头后再交给 music21。

## ABC 头合成规则

```
X:1
T:<name>
M:<由 type 推断>
L:1/8
Q:<由 type 推断>
K:<由 settings[].key 转写>
```

### 速度（type → Q:）

API 不给速度，而谱面没有 `MetronomeMark` 时 music21/scoreproof 会按 120 BPM 渲染，
对 6/8、9/8 曲目明显偏慢，因此按曲式补一个惯用速度：

| type | Q: | type | Q: |
| --- | --- | --- | --- |
| reel / march / barndance / fling / country dance / swing / tune / polka / waltz / mazurka | `1/4=120` | jig / slide / slip jig | `3/8=116` |
| hornpipe / set dance | `1/4=108` | quadrille | `3/8=112` |
| strathspey | `1/4=96` | air | `1/4=72` |
| highland | `1/4=112` | slow air | `1/4=66` |
| carol | `1/4=96` | song / ballad | `1/4=76` |
| 其它未知 | `1/4=120` | | |

实测 `Q:3/8=116` 会被 music21 解析为「附点四分 = 116」，导出 MIDI 时换算成四分 = 174。
需要其它速度时用 `--tempo` 覆盖。music21 曲库与本地谱不补速度，报告会在未标注时提示。

### 拍号（type → M:）

| type | M: | type | M: |
| --- | --- | --- | --- |
| reel / hornpipe / strathspey / march / barndance / highland / fling / set dance / country dance / air / slow air / song / ballad / swing / carol / tune | `4/4` | jig / slide / quadrille | `6/8` |
| polka | `2/4` | slip jig | `9/8` |
| waltz / mazurka | `3/4` | 其它未知 | `4/4`（并给出警告） |

### 调性（key → K:）

`key` 形如 `Edorian`、`Dmajor`、`Amixolydian`、`Gminor`、`Bb`。
用正则 `^([A-G][b#]?)(.*)$` 拆成主音与调式，再映射：

`major/maj` → `major`，`minor/min/m` → `minor`，`dorian`、`mixolydian`、`phrygian`、`lydian`、
`locrian`、`aeolian`、`ionian` 原样保留，空串按 `major`；未知调式按 `major` 并给出警告。
例如 `Edorian` → `K:E dorian`。

### 正文里的 `!`

API 返回的正文用 `!` 作换行标记（如 `...:|! d2fd ...`）。music21 的 ABC 解析器能容忍它，
实测 `Drowsy Maggie`（87 音符、12 小节）解析正常，无需清洗。

### 正文自带的字段行（重要）

有些 setting 的正文**开头就带字段行**，而且因为整段被 `!` 连成一行，它会和合成的头挤在一起，例如
`Cooley's` 的某个 setting：

```
K:Cmin! |:F|CGGC G2 CG|...
```

如果直接拼在合成的 `K:E minor` 后面，music21 会把第二个 `K:` 之后的**全部内容**当成调性字段吞掉，
解析出 **0 个音符却不报错**——谱面、音频都变成空的，报告却显示 `clean` / `exact`。

`fetch_score.py` 的 `split_leading_fields()` 处理这一点：

1. 按 `!` 切段，取出开头形如 `X:`/`T:`/`M:`/`L:`/`Q:`/`K:` 的字段段；
2. 与合成头同名的字段**以正文为准**（正文是贡献者实际写的记谱，接口的 `key` 字段有时不一致），
   并在报告的注意事项里写明，例如「正文自带 K:Cmin，以正文为准（接口字段为 E minor）」；
3. 其它字段（`C:`、`R:`、`N:` 等）插到 `K:` 之前保留；`X:` 一律用合成的 `X:1`；
4. 剩余正文原样拼接（**不**把 `!` 换成换行，避免破坏 `!trill!` 这类装饰记号）。

另外 `materialise()` 增加了零音符保护：解析后一个音符都没有时直接报错，
不再让空谱静默走完整个管线。本地输入同理，`pipeline.py` 在读入后会检查音符数。

## 礼仪与权利

- 脚本带 `User-Agent`、30 秒超时，取完详情后 `sleep 0.4s`；不要并发刷接口。
- 需要全量数据时用官方 GitHub 数据转储，而不是遍历 API。
- 曲目由社区贡献，**版权各自独立**。公开发布或再分发前必须确认权利状况，报告里会带这条提示。

## 检索策略

`--source auto`（默认）先查 thesession.org，再补 music21 曲库：民间曲目更贴近「找一首曲子」的诉求，
而 music21 曲库偏古典与文献。候选列表里带 `source` 字段，`--pick` 在合并后的列表里按序号选择。
