# 规划 Flutter 本地插件

## 选包规则

先根据问卷和 `game-design.md` 确定所需包，再在 `Templates/project/packages/` 读取实际的 `pubspec.yaml` 和说明，核对 Dart 包名与依赖。

| 选用条件 | 模板目录与 Dart 包名 |
| --- | --- |
| 每个游戏必选 | `GameAsset`（`game_asset`）提供资源加载，`GameAudio`（`game_audio`）提供音频，`GameInput`（`game_input`）提供输入适配。 |
| 问卷的游戏维度 | 只选一个宿主。选 2D 时使用 `engine2d`（`kinetic_engine_2d`），选 3D 时使用 `engine3d`（`kinetic_engine_3d`）。 |
| 问卷的游玩模式 | 局域网联机加入 `GameNet`（`game_net`）。采用仓库自带 WebRTC 路线时同时加入 `GameNet/flutter_adapter`（`game_net_flutter`）。 |
| Agent 按玩法判断 | 需要逐关配置数据时选用 `GameConfig`（`game_config`），其他玩法按配置需求选用。需要行为树协调智能体决策时选用 `GameAI`（`game_ai`）。 |

插件用途在 `plugin-plan.md` 关联到具体功能。开发计划引用该清单，并记录 Web 手柄、指针与触屏、房间信令及多客户端同步等适用的接入和验收要求。鼠标指针交互由 Flutter 或引擎宿主接入。

局域网默认采用仓库的 GameNet WebRTC 路线。定人数前查阅 [GameNet 能力](../../../Books/packages/GameNet.md) 和[信令启动说明](../../../Templates/project/packages/GameNet/README.md#启动信令)。该路线支持 2–4 人。开发计划写清信令由谁运行、怎么启动、客户端如何访问，以及 Web 同源或跨源配置。给出按目标人数建房、加入、同步及断线恢复的验收。超出默认能力时，登记可行的替代路线和已有的 Web 传输与容量依据。涉及替换房间层时写清替换边界和验证。仍待用户决定或核心能力未确认时，将其记为待办并随计划交付。

## 交接清单

从模板包的 `pubspec.yaml` 读取 Dart 包名和已知的本地间接依赖。已有游戏工程时，还可从 `project/game/pubspec.yaml` 和 `project/packages/` 了解现有依赖。

`plugin-plan.md` 只保留一张表，固定三列「包名」「用途」「依赖」。把本游戏实际需要的全部本地插件及本地间接依赖列全，每个包一行。表格行以竖线开头，首栏先填写 `pubspec.yaml` 中的 Dart 包名，可给包名添加链接，链接须从最终的 `project/plans/` 指向该目录的 `pubspec.yaml`，随后用「（目录 `GameNet/flutter_adapter`）」这样的格式注明相对模板目录。无依赖写“无”。用途写明功能及作为直接依赖或间接依赖的理由。依赖按清单的 `dependencies` 核对，标注本地路径依赖与 SDK 或包管理器解析的依赖。逐层核对所需的本地依赖。

例如计划使用 `game_audio` 时，在依赖一栏注明其本地依赖 `game_asset`，并为 `game_asset` 单列一行。开发计划链接此清单，并记录已有包、待核实的来源或 Web 能力，以及接入和验收要求。插件复制、`pubspec.yaml` 修改和依赖解析均交给后续「计划实现」技能。

## 可选专项计划

以 `plugin-plan.md` 首栏的独立包条目决定交付范围。列有 `game_config` 时交付[配置计划](plan-contract.md#config-planmd)，列有 `game_ai` 时交付[行为树 AI 计划](plan-contract.md#ai-planmd)。未列入的包跳过对应计划。
