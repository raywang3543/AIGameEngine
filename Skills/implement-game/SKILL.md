---
name: implement-game
description: 按 AIGameEngine 已有的 game-design、manifest 和专项计划实现可玩的 Flutter Web 游戏，从复制插件、制作并接入配置和资源到完成开发和验收。用于「实现游戏」「按计划开发游戏」或继续实现已策划的游戏。
---

# 实现游戏

在 AIGameEngine 工作区执行。按以下 1–10 步完成现有计划，确认每步的产物可接入后再推进。按计划保留已确认的需求和验收门槛。新增的复制、生成、转换和校验脚本一律用 Python，可直接调用 Flutter、Dart 和 MCP 工具。游戏运行时代码及程序化资产按工程约定使用 Dart。

下文的计划文件统一从 `project/plans/` 读取。

先读取 `project/plans/plugin-plan.md`，进入适用的资源步骤时按需创建当前工程下的目录。只有清单列有 `game_asset` 时才创建 `project/audios/` 和 `project/arts/`，列有 `game_config` 时才创建 `project/configs/`，列有 `game_ai` 时才创建 `project/AIs/`。先将本次计划要接入的文件保存到对应目录，再复制到 `project/packages/` 中对应的插件，保留源文件。更新时先改源文件，再复制更新对应的插件副本。资源登记与运行时加载使用插件内的副本。

## 执行顺序

1. **读取计划并开始实现。** 直接读 `project/plans/game-design.md`、`project/plans/manifest.json`、适用的专项计划与本地引用，按计划中的游戏维度、平台、玩法、输入、锁定需求和验收编号推进。以 `project/game/pubspec.yaml` 和应用入口为工程接入点。使用 GameConfig 时按配置计划重建全部配置和关卡。局域网按计划中的传输方式、信令和目标人数实现，采用替代路线时使用计划内的能力依据。读取未决事项，先推进已有明确设计的部分。
2. **补齐所需插件。** 运行[插件复制脚本](references/packages.md)。脚本按 `project/plans/plugin-plan.md` 将本地缺失的插件从 `Templates/project/packages/` 复制到 `project/packages/`，跳过已存在的目标包，保留清单外的本地包。随后配置应用与各包的依赖和适用的 Dart workspace。
3. **制作配置表。** 清单列有 `game_config` 时，按 `config-plan.md` 的完整数据在 `project/configs/` 重新生成全部配置文件，逐关核对 ID 和数据，检查字段、类型、单位、边界、主键和引用。按[配置接入规则](references/config.md)复制到 `project/packages/GameConfig/assets/configs/`，运行 `python3 Skills/implement-game/scripts/prepare_config.py --project project` 校验 JSON 并更新资产登记。没有该插件时跳过。
4. **接入或制作背景音乐。** 清单列有 `game_asset` 时，按 `audio-plan.md` 优先接入用户提供的 WAV、MP3 或 OGG。需新制时，默认采用 `audio-make` 在技能 `output/` 目录下生成的 MP3。按[配乐和音效](references/assets.md#配乐和音效)将音频保存到 `project/audios/`，再复制到 `project/packages/GameAsset/assets/shared/audio/`，登记并在游戏中试听。没有该插件或计划明确无配乐时跳过。
5. **接入或制作音效。** 清单列有 `game_asset` 时，按 `audio-plan.md` 复用已有音效。需新制且未指定其他方式时，用 PlinkFX MCP 查找预设并导出 WAV。先保存到 `project/audios/`，再按[配乐和音效](references/assets.md#配乐和音效)复制到 `project/packages/GameAsset/assets/shared/audio/`，登记并在游戏中触发试听。没有该插件或计划明确无音效时跳过。
6. **制作美术资产。** 清单列有 `game_asset` 时，按 `art-plan.md` 的统一美术方向和规格制作资产文件或生成 Dart 资源代码。先保存到 `project/arts/`，再按[美术资产规则](references/assets.md#美术资产)复制到 `project/packages/GameAsset/`，确认资源键或 Dart 导出可用。没有该插件时跳过。
7. **接入 3D 场景。** `manifest.json` 的 `dimension` 为 `3d` 且插件清单列有 `game_asset` 时，按 `art-plan.md` 组织场景。需要新建时，参考 [Vegetation Studio MCP 说明](../../Books/thirdParty/foliage-mass-prototype.md)，适合的部分优先使用该工具。将场景 `.glb` 和所需的同次导出光照 `.json` 等文件先保存到 `project/arts/`，再按 [3D 场景接入](references/assets.md#3d-场景)复制到 `project/packages/GameAsset/` 并验证运行时加载。2D 游戏或清单未列出该插件时跳过本步。
8. **制作 AI 行为树。** 清单列有 `game_ai` 时，按 `ai-plan.md` 使用 Behavior Trees MCP 制作、校验和导出 Behavior3 JSON。将行为树及计划所需的 AI 资源文件先保存到 `project/AIs/`，再按[行为树接入](references/assets.md#行为树)复制到 `project/packages/GameAI/assets/AI/`，登记应用资源与运行时节点。没有该插件时跳过。
9. **开发游戏。** 按 `development-plan.md` 的模块、实现顺序和入口，在 Flutter 应用目录 `project/game/` 完成开发。让真实游戏流程调用前面生成的配置、配乐、音效、美术、场景和 AI 产物中适用的部分。用实际运行验证加载与生命周期，按项目计划处理失败、暂停、重开、离焦及联机同步。
10. **校验、修正并验收。** 按 `development-plan.md` 和 `game-design.md` 的[验收流程](references/acceptance.md)执行构建、测试、浏览器试玩和适用的实机验证。修复问题后复测对应条目和受影响的流程，直至所有必需验收通过。缺少可以取得的证据时继续验证。真正受工具、设备或用户决策阻塞时，报告具体未通过项及原因，保留实际完成的产物与证据。

专项步骤按本次完整插件清单和对应计划执行。插件接入后，按计划制作或接入所需的配置、行为树及资源。有产出要求的步骤遇到 MCP 或输入缺失时，先恢复连接或补足已有上下文能确定的信息，再记录仍然存在的阻塞。
