---
name: plan-game
description: 在 SakuraGame 的 Web 游戏工程中通过问卷新建或全面重做游戏计划，也可按修改范围或具体需求更新已有计划。可按题号、题名或自然语言修改已有计划的一项问卷答案。按需输出配置和行为树 AI 计划。
---

# 制作游戏计划

以 `project/game/` 为 Flutter Web 应用的目标目录，在 `project/plans/` 创建或更新计划文档，目录缺失时创建。已有工程时用实际文件补充现状，新建工程时按目标目录规划。工作区改动限于计划文档、参考说明和策划效果图。插件接入、开发和运行验证交给后续的「计划实现」技能。

## 选择工作流

新建或修改计划时，`manifest.json` 的 `inputMethods` 中每一种输入方式都必须能独立完成游戏界面提供的全部操作。按[界面操作映射](references/plan-contract.md#界面操作映射)写明操作路径，并将逐种输入验证列入硬验收。

先根据用户的请求选择流程。

- 新建、全面重做或补全计划时，执行下文的「逐题收集」和「定计划并交接」。
- 能按题号、题名或描述定位到一项已有问卷答案时，直接进入[单项修改](references/questionnaire-edit.md#确认是哪一项)。明确要求单项修改但目标题目、新答案或原计划有缺失时，在该分支内补齐必要信息。
- 用户想修改当前游戏但未说明范围时，先问[修改范围多选题](references/questionnaire-edit.md#选择修改范围)。已经说明要改哪些方面或已给出具体要求时，带入已有信息，只补问必要的细节，再修改受影响的计划内容。

从 `remake-game` 进入时，上述各分支都要在交付前执行[重做游戏时更新效果图](references/art-references.md#重做游戏时更新效果图)。即使只改一项问卷答案，也要按新版规划生成主要场景的参考图。

## 逐题收集

1. 读取 [问卷题干与答案归一](references/intake.md) 及 [选项表](references/options.json)。已有计划时读取 `manifest.json` 和受影响的文档，继承仍成立的答案与手工内容。
2. 带入用户已经给出的答案并覆盖问卷九项。问到未答题时按顺序逐字使用固定题干，列全选项，标出推荐项并提供「其他（手动输入）」。第 9 题按[输入方式多选规则](references/intake.md#输入方式多选)提问，一次收集所有选中的输入方式。明确无法满足用户需求时，当场按[手动答案处理规则](references/intake.md#手动答案处理)说明限制和可行选项，询问用户如何取舍。记录用户原意、方案假设和需要在实现阶段落实的事项。
3. 固定目标平台为 Web。视角、核心循环和局域网具体玩法由已有需求推导。用户没指定时作出合理取舍并记录为方案假设，不把它们加成固定问卷。

## 定计划并交接

在本节的完整策划流程中，写计划文件前先逐份阅读 [`Books/packages/`](../../Books/packages/) 下所有插件的说明文档。以这些说明作为选包、确定复用接口和写明主应用接入职责的依据。

开发计划优先复用插件已提供的能力。只有现有接口满足不了具体需求时，才在主应用规划补充实现，并写明缺口和补充范围。按[开发计划契约](references/plan-contract.md#development-planmd)记录分工。

按[音频计划规则](references/audio-planning.md)优先安排接入用户提供的音频。需要用下列 MCP 制作资产时，从 [`Books/thirdParty/`](../../Books/thirdParty/) 阅读对应工具说明，再对照当前 MCP 工具清单，按实际支持的能力和产出格式制定计划。

| 创建的产物 | MCP 使用规则 |
| --- | --- |
| 新制音效 | 默认使用 [PlinkFX MCP](../../Books/thirdParty/plinkfx.md) 导出 WAV。 |
| 3D 场景环境 | 需要新建时查阅 [Vegetation Studio](../../Books/thirdParty/foliage-mass-prototype.md) 说明，适合的部分优先使用该 MCP。 |
| AI 行为树文件 | 使用 [Behavior Trees MCP](../../Books/thirdParty/behaviortrees.md)。 |

当次无法确认 MCP 的连接状态或某项能力时，依据本地说明继续写计划，并把对应事项标为待核实。正式素材制作、行为树导出和场景搭建在实现阶段执行。

1. 执行 [策划工作流](references/design-workflow.md)，按 [文件生成顺序](references/design-workflow.md#文件生成顺序) 安排前置文档和可并行任务。先锁定 Brief，再确定操作与镜头、核心循环、调研和验收需求。按游戏需要使用本技能的玩法、美术、音频和验收规则。
2. 按 [产物契约](references/plan-contract.md) 把上述决定写入清单和策划。用稳定的功能编号关联玩法、模块、配置、资源和验收。美术参考按 [美术参考流程](references/art-references.md) 登记，需求有变更时同步更新受影响的文档。
3. 按 [插件清单规则](references/plugins.md) 只读检查模板包和现有游戏依赖，在 `plugin-plan.md` 列全当前游戏需要的本地包，包括工程中已有的包。开发计划直接链接该清单，记录接入步骤和待核实的 Web 能力。
4. 直接写入 `manifest.json`、`game-design.md`、`plugin-plan.md`、`development-plan.md`、`art-plan.md`、`audio-plan.md` 及[适用的专项计划](references/plugins.md#可选专项计划)。以目标文件为索引写全[专项计划](references/plan-contract.md#专项计划的完整性)。更新时按[文件交付](references/plan-contract.md#文件交付)修改受影响的文件，保留仍适用的手工内容。

交付计划目录、关键假设、引用来源及待接入和待核实的事项。插件复制、依赖配置修改、依赖解析、业务代码、正式素材、运行配置和音乐制作均由后续流程执行。
