# 原创作曲与出谱

从描述作曲、发展已有动机或编写新声部时，按 `music-composition-skills` 的顺序完成作曲，再把源谱交给本技能的本地管线。先读工作流的阶段表、子技能边界表和规格自查表，再按任务选择其余子技能。[作曲工作流](music-composition-skills/mc-workflow/SKILL.md)

## 立意与编配

从模板建立 `Tools/Agent/<曲名>.arr-spec.yaml`，沿用已有字段。已有游戏音频规划时，从该曲的使用场景、预期效果、长度和循环要求起步。已有旋律或参照曲时，记录来源和具体要保留或借鉴的音乐特征。[ARR-SPEC 模板](music-composition-skills/mc-workflow/ARR-SPEC.template.yaml) · [字段规范](music-composition-skills/mc-workflow/ARR-SPEC.schema.md)

| 阶段 | 在本项目中的做法 | 参考 |
| --- | --- | --- |
| S0 立意 | 写清音乐的主要任务、听众或玩家在哪听、情绪怎样变化。用参照描述节奏、织体或配器等具体特点。 | [作曲工作流](music-composition-skills/mc-workflow/SKILL.md) |
| S1 曲式 | 定调性、拍号、速度、目标时长和各段的起始小节及长度。循环曲同时写清预定的循环范围和首尾如何衔接。 | [曲式](music-composition-skills/mc-form/SKILL.md) · [编曲结构](music-composition-skills/mc-arrangement-arch/SKILL.md) |
| S2a 主题发展 | 先写可辨认的短动机，再说明各段如何重复、变化、对比或再现。可在 `material.motif_abc` 记下原始动机。 | [乐思发展](music-composition-skills/mc-development/SKILL.md) |
| S2b 旋律、和声与节奏 | 写主旋律和节奏，注明和弦在小节中的位置，同时填写和声级数和和弦名称。按需要设计对位、低音走向或转调。 | [旋律](music-composition-skills/mc-melody/SKILL.md) · [和声](music-composition-skills/mc-harmony/SKILL.md) · [节奏](music-composition-skills/mc-rhythm-groove/SKILL.md) |
| S3 配器 | 确定各声部的乐器、音区、分工和进退小节。根据段落功能安排留白和密度变化。涉及特定风格时按工作流选对应的 `mc-style-*`。 | [配器](music-composition-skills/mc-orchestration/SKILL.md) · [织体](music-composition-skills/mc-texture-layering/SKILL.md) · [节奏组](music-composition-skills/mc-rhythm-section/SKILL.md) |
| S4 演唱与混音意图 | 明确可写进乐谱的力度、重音和奏法。纯器乐将 `vocal` 留空。若项目需要歌词或人声，按实际需求填写演唱意图，录唱需求按项目约定处理。 | [混音意图](music-composition-skills/mc-mix-intent/SKILL.md) · [演唱设计](music-composition-skills/mc-vocal-direction/SKILL.md) |

## 写成源谱（S5）

1. 按上游工作流 §3.0 自查，把适用项的结果填入 `checks.self_audit`，把有理由的偏离填入 `checks.exemptions`。例如器乐循环可以按场景保留规整小节和稳定调性，本地渲染使用乐谱相关的检查项。混音意图中需要专门音源或控制器的部分，按实际渲染能力确认。
2. 按 `mc-symbolic-score` 把定稿的音乐决定写成音符、时值、休止和乐器声部。多声部用 `music21` 写入 MusicXML，逐声部按小节组织并对齐。单声部可用 ABC，写齐标题、拍号、速度、调号和单位时值。要听到和声时，把和弦展开成实际发声的伴奏音符。将源谱保存为 `Tools/Agent/<曲名>.musicxml` 或 `.abc`。[符号乐谱输出](music-composition-skills/mc-symbolic-score/SKILL.md)
3. 出谱后回读源谱，对照 `ARR-SPEC` 检查调拍速度、总小节数、和弦、段落边界、声部数和进退场。源谱是本地管线的输入，`ARR-SPEC` 是创作记录和验收依据。

## 本地渲染与验收（S6–S7）

在 `Skills/audio-make/` 中执行本技能的本地渲染，选择适合项目的音色库与输出路径。游戏 BGM 有项目 manifest 时可用 `--manifest`。定稿的和声与配器随源谱交接，`--harmonize`、`--vary` 等参数用于已计划由管线完成的变换。[audio-make 主流程](../SKILL.md#从描述创作原创乐谱)

```bash
python3 scripts/pipeline.py --input ../../Tools/Agent/original.musicxml --name original
```

渲染后把修复版 MusicXML、MIDI 和音频与规格核对，按本技能确认谱面及六类产物，再试听主题辨识度、配器平衡和段落变化。循环曲用 `--tail-seconds 0`，核对实测时长，并连续播放检查首尾过渡。有偏差时更新源谱，涉及创作决定时同步更新规格，然后重新渲染。在管线生成的 `Report.md` 中补记创作来源、实际采用的音乐决定及验收结果，并核对报告里的实际音色库。

原始作曲资料按用户提供的目录收录，文件与上游提交 `e283141babb8806f2798d5fd2d9e833e75c1bd26` 一致。授权与第三方引用说明见随附文件。[上游来源](https://github.com/jtydhr88/music-composition-skills/tree/e283141babb8806f2798d5fd2d9e833e75c1bd26) · [LICENSE](music-composition-skills/LICENSE) · [NOTICE](music-composition-skills/NOTICE)
