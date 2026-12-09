# 资源制作与接入

## 配乐和音效

- **复用音频。** 按 `audio-plan.md` 的来源和用途接入已有文件。用户提供的 WAV、MP3 或 OGG 优先使用，可直接解码时保留原格式并跳过生成。目标平台确需转换时，从源文件转换为可播放的副本并保留原件。实施时新增或替换用户指定的音频，或因转换改变目标文件名时，同步更新 `audio-plan.md`、`asset-scope.audio` 和受影响的开发说明。
- **新制配乐。** 按场景、听感、时长和循环要求制作，沿用项目已有命名。有其他已确认的制作方式或目标格式时按计划执行。先按游戏类型与听感，在 audio-make 的 SKILL.md『游戏 BGM：音色库选型与响度统一』中确定 `--soundfont` 与 `--normalize-to`，再运行管线；若 `project/plans/manifest.json` 已写明 `audio` 配置，则用 `--manifest` 传入让技能自动选库与归一化，无需手敲这两个参数。默认在 [audio-make 技能目录](../../audio-make/SKILL.md)运行其乐谱管线，使用该目录下 `output/<曲名>/<曲名>.mp3` 作为要接入的背景音乐。
- **新制音效。** 有其他已确认的制作方式和目标格式时按计划执行。默认按提示词用 PlinkFX MCP 的 `list_sounds` 查找预设。匹配时把预设 ID 直接传给 `render_sound`。接近时用 `show_sound` 读取配方，按提示词调整后再用 `render_sound` 导出 WAV。找不到合适的预设时，新建合成配方后导出。渲染时按目标文件名指定工具能访问的绝对输出路径，以工具返回的路径为准。遇到失真、截尾等问题或需要核对约定的技术指标时，使用 `check_sound` 排查。工具参数见 [PlinkFX](../../../Books/thirdParty/plinkfx.md)。
- **保存和复制。** 将要接入的音乐和音效先保存到 `project/audios/`，再复制到 `project/packages/GameAsset/assets/shared/audio/`。可按项目约定使用 `music/` 和 `sfx/` 子目录。
- **登记和接入。** 在 GameAsset 的 `pubspec.yaml` 中通过 `flutter.assets` 登记实际子目录或文件，用 `AssetRef(AssetCategory.audio, ...)` 引用相对路径。配乐用 `MusicCue` 登记，音效用 `SoundCue` 登记，按目录 ID 播放。按 [GameAudio 规则](../../../Books/packages/GameAudio.md) 核对 Web 的 SoLoud 初始化、在真实用户手势中启用音频、静音回退和重开时的播放实例生命周期。在对应游戏场景中试听配乐并核对循环，在游戏中触发并试听音效。

## 美术资产

按 `art-plan.md` 的统一美术方向、资产表与参考编号确定资产规格。将复用或制作的资产文件先保存到 `project/arts/`，再复制到 `project/packages/GameAsset/assets/`。2D 精灵、图集、动画与 Shader 按 [GameAsset 规则](../../../Books/packages/GameAsset.md) 放入各自类别，通用图片和字体归共享目录，3D 模型、贴图和材质按类别存放。3D 独立模型按资产表直接复用、转换或制作后导出 `.glb`，采用程序化建模时也以 GLB 文件接入游戏。2D 计划指定用 Dart 绘制时，将成品代码先保存到 `project/arts/`，再复制到 GameAsset 的 `lib/` 及适当子目录，并提供可引用的入口。

按文件类型登记 `flutter.assets`、`flutter.shaders` 或 `flutter.fonts`。在实际画幅和游戏镜头中检查比例、轮廓、透明边缘、材质及识别度。

## 3D 场景

按场景需求组织地形、摆放、光照、镜头参考和玩法所需的出生点、可行走区域与碰撞。将场景 `.glb`、光照 `.json` 及运行所需的配套文件先保存到 `project/arts/` 下的场景目录，再复制到 GameAsset，保留场景文件之间的相对路径。新场景可放在 `project/packages/GameAsset/assets/3d/models/scenes/<场景名>/`。

需要新建场景环境时，读取 [Vegetation Studio MCP 工具与导出指南](../../../Books/thirdParty/foliage-mass-prototype.md)，适合的部分优先使用它。采用该工具时，按当前 MCP 工作流切换至 Scene Studio，按玩法布置场景，检查关键视角和模型预算。以 `scene_export_glb` 导出场景并记录 GLB 路径。需要光照时设置 `includeLighting: true`，从同一次导出结果记录 `lightingPath` 并确认两个文件有效。

在 GameAsset 的 `flutter.assets` 登记场景副本的实际目录或文件，用 GameAsset 的资源键加载。根据 [3D 引擎规则](../../../Books/packages/engine3d.md) 映射光的类型、位置、颜色和强度，并核对 GLB 尺寸、坐标系和材质。光照 JSON 含 Three.js 设置时，按目标引擎支持的字段显式转换。在真实游戏相机中验证模型和光照，以及玩家能走到、碰到和看见的内容。

## 行为树

按 `ai-plan.md` 定义优先级、分支中断与恢复、默认行为和可观察的触发结果。调用 Behavior Trees MCP 的 `list_node_types`，可用 `get_example` 核对模板。用计划定义 Behavior3 树，声明自定义节点类别与属性，提交 `validate_tree` 并处理诊断。需要转换时用 `convert_tree` 的 `behavior3` 输出。将验证通过的 JSON 及计划所需的 AI 资源文件先保存到 `project/AIs/`，再复制到 `project/packages/GameAI/assets/AI/`。工具接口见 [Behavior Trees](../../../Books/thirdParty/behaviortrees.md)。

按 [GameAI 包文档](../../../Books/packages/GameAI.md) 在应用的 `flutter.assets` 登记实际的 `packages/game_ai/assets/AI/<文件>.json`。用 `Behavior3TreeDefinition` 验证运行时可加载，为每种自定义节点名注册相符的工厂。每个角色实例化独立树和黑板，由宿主推进 `tick()`，需要随游戏暂停的计时由游戏时钟驱动。用玩家可观察的行为验证分支切换与默认行为。
