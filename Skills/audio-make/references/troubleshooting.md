# 排错

先跑自检，多数问题在这里就能定位：

```bash
python3 scripts/env_check.py --full
```

`FAIL` 是阻塞项（流程会失败），`WARN` 是非阻塞项（只影响部分来源）。

## 环境

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `运行环境不满足要求` | 用系统 Python（可能是 3.9）且没有 `.venv`；脚本只报错退出（退出码 2），**不会自动重建** | 先 `python3 scripts/setup_env.py` 重建环境，再重跑原来的脚本 |
| `scoreproof` / `music21` 装不上 | Python < 3.12 | `setup_env.py` 会找 >= 3.12 的解释器，用标准库 `venv` + `pip` 建环境（不需要 uv）；不要用系统 pip |
| `未找到 GM 音色库` | `assets/soundfonts/` 下没有 `.sf2/.sf3` | `python3 scripts/setup_env.py`（自动下载到技能目录），或 `export MSP_SOUNDFONT=/path/to.sf2` |
| `tinysoundfont 不可用` | 依赖没装全 | `python3 scripts/setup_env.py` |
| `MP3 编码失败` | lameenc 不可用且找不到可用 ffmpeg | `python3 scripts/setup_env.py`；或 `pip install imageio-ffmpeg`；或 `export MSP_FFMPEG=/path/to/ffmpeg` |
| 换机器后脚本报缺依赖 | 把旧机器的 `.venv` 一起拷过来了（含绝对路径） | 删掉 `.venv`，在新机器上跑 `python3 scripts/setup_env.py` |
| 首次检索 music21 曲库很慢 | 需要建立曲库索引 | 正常，第一次几十秒；之后有缓存 |
| 报告里的路径是 `../…` 或打不开 | 报告路径相对报告文件所在目录；输入谱/音色库在输出目录之外时会写成 `../…` | 只移动输出目录会让这两条失效；用 `--out-dir` 指向最终目录重新生成即可 |
| 报告里出现绝对路径 | 用了旧版本脚本 | 升级后重跑；现在的报告一律写相对路径 |

## 导出与渲染

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| 生成的 WAV/MP3 缺失或为 0 字节 | 渲染或编码失败被忽略 | 脚本对 WAV、MP3 都检查文件存在且非空，失败会抛错并带上原因 |
| MP3 时长比 WAV 略长 | LAME 编码器会补帧 | 正常（几十毫秒），不要当成错误 |
| WAV 比乐谱时值长 | MIDI 导出会展开反复记号（`|:` `:|`），或显式设了 `--tail-seconds > 0` | 正常行为；默认尾音为 0，需要关掉时确认该参数为 0 |
| 音频没有声音（峰值接近 0） | 音色库与 MIDI 通道不匹配，或 `--gain` 太小 | 换 `assets/soundfonts/` 下的标准 GM 音色库；调大 `--gain` |
| SVG 是空的或没有谱面 | 渲染失败被当成成功 | 脚本校验 `<svg` 与 `<path`/`<g>`，不通过直接报错；加 `--png` 可目视确认 |
| `ScoreError: Unknown format 'svg'` | 用了 Python API 的 `convert(..., to="svg")` | SVG/PNG/WAV 只能走 CLI `scoreproof render` |
| 乐谱长度翻倍、声部错位 | 扁平声部直接写 MusicXML | 脚本在导出前统一 `makeMeasures`，并保持声部结构风格一致 |
| 伴奏声部没有内容 | 重建声部时只复制了小节、丢掉扁平音符 | 已修为统一复制所有顶层元素；如自行改脚本请注意这一点 |
| 音频比谱面时值长、音符数翻倍 | MIDI 导出会展开反复记号（`|:` `:|`） | 正常行为，谱面上能看到反复线；不要当成错误 |
| 音频听起来偏慢 | 谱面没有速度标记，按 120 BPM 渲染；6/8 曲目尤其明显 | 检索得到的谱已按曲式补 `Q:`；本地谱加 `--tempo` |
| 修复后复检仍有问题 | 源谱本身有不规则小节等情况 | 报告的 `issues_after` 会列出；确认可接受后再交付 |
| 每次都报 `name_parts` 修复项 | 声部名是占位名 `"MusicXML Part"` | 管线已先补齐声部名；自行拼装流程时注意 |
| `ModuleNotFoundError: No module named 'pyaudioop'` | Python 3.13+ 移除了标准库 `audioop`，而 pydub 0.25.1 未声明任何依赖 | `requirements.txt` 已加 `audioop-lts; python_version >= "3.13"`；用 3.12 时不会触发 |
| 长谱 SVG 只有 1 页但很高 | Verovio 的 SVG 输出不分页，PNG/PDF 才按页面分页 | 内容完整（可数 `<g class="measure">` 与乐谱小节数核对）；需要分页打印请用 PNG/PDF |

## 检索

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `Could not find a work that met this criterion` | 用 `corpus.parse(path)` 解析检索条目 | 已改为优先使用检索结果自带的 `entry.parse()` |
| `未检索到…相关的曲目` | 关键词太窄或来源不对 | `--list` 看候选；换 `--source session` / `corpus`；或用 `--type` 放宽 |
| thesession 报 `未知曲式 … 拍号按 4/4 推断` | 曲式不在映射表里 | 人工确认拍号后，用 `--meter` 覆盖 |
| `--setting` 超出范围 | 该曲目的 setting 数量有限 | 先看详情里的 `settings` 数量 |

## 创作

| 现象 | 原因 | 处理 |
| --- | --- | --- |
| `--to-key` 报 `is not a supported accidental type` | 值含空格未加引号，或格式不对 | 用 `--to-key "G major"`；也可用 `--transpose` |
| `--form` 报错 | 没给 `--section-bars` | 两者必须同时给出，或改用 `--sections` |
| `--meter` 后节奏听起来别扭 | 换拍只重划小节，不改写节奏型 | 属于预期行为；需要 idiomatic 改写请人工处理 |
| 和弦听起来不理想 | 选和弦是启发式规则 | 调整 `--chord-per-bar`、换伴奏型，或人工改和弦 |

## 仍然失败时

保留 `--json` 输出与 `Report.md`，并加 `--keep-intermediates` 留住中间产物
（`<name>.repair.json` / `.audio.json` / `.source.abc` / `.arranged.musicxml` / `.repaired.musicxml` 等）。
它们记录了每一步的实际参数与 scoreproof 的校验结果，比终端摘要更适合定位问题。
