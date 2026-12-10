# AIGameEngine 项目协作指南

## 通用约定

- 从仓库根目录开始工作。修改前查看目标目录的现有代码、文档和适用的 `AGENTS.md`，沿用项目已有的命名、结构和工具。
- 保留用户已有的改动。将变更限制在当前任务范围内，优先复用现有模板、插件和脚本。
- 调用项目技能前，先阅读 `Skills/<技能名>/SKILL.md` 及当前步骤引用的说明。使用插件或第三方工具时，查阅 `Books/` 下对应的文档。
- 运行或构建前，先查阅仓库根目录的 [Requirements.md](Requirements.md)，确认当前任务所需的工具版本。
- 根据改动运行相关检查。游戏按 `project/plans/` 中的验收要求验证，游戏库和客户端按各模块的说明验证。交付时说明改动、验证结果和未验证事项。
- 构建命令和验收细节以各自的技能及其引用的文档为准。

## 主要目录

| 路径 | 用途 |
| --- | --- |
| `Tools/Agent/` | 存放 AI 生成的临时和中间过程文件。正式产物放到对应模块或技能指定的目录。 |
| `Books/` | 存放第三方工具和项目插件的使用说明，分别位于 `Books/thirdParty/` 和 `Books/packages/`。 |
| `Skills/` | 存放项目技能及其配套脚本和参考资料。 |
| `Tools/` | 存放项目工具。BehaviorTrees、MidiConverter、PlinkFX 和 VegetationStudio 通过 Git 子模块接入。 |
| `GameService/` | 游戏库网页和已发布 Web 游戏的服务目录。 |
| `GameClient/` | 客户端工程目录。客户端通过 WebView 打开 `GameService/` 提供的游戏库网页。 |
| `Templates/` | 存放创建游戏所需的模板工程和配套资源。`Templates/product/` 存放已发布游戏的工程归档，供重做流程使用。 |

当前游戏的工作目录为 `project/`，其中 `project/game/` 是游戏应用，`project/plans/` 存放游戏规划文件。

## 游戏技能启动流程

### 启动范围与工作目录保护

- 用户明确要求新建或重做游戏时，启动对应的完整流程。用户只要求修改规划、实现某项功能或验收时，执行对应技能，在该步骤交付后结束。
- `create-game` 和 `remake-game` 都会替换 `project/`，该目录已被 Git 忽略。运行前先检查现有工程是否有需要保留的内容。如有，说明替换的影响，等待用户确认处理方式后再运行。

### 新建游戏

1. 调用 [create-game](Skills/create-game/SKILL.md)，从模板创建游戏工程目录。
2. 调用 [plan-game](Skills/plan-game/SKILL.md) 的创建流程，在 `project/plans/` 编写游戏规划文件。交付规划后暂停，等待用户确认或反馈。
3. 用户确认继续后，调用 [implement-game](Skills/implement-game/SKILL.md)，按已确认的规划制作游戏。
4. 实现完成后，调用 [review-game](Skills/review-game/SKILL.md) 检查游戏功能并交付验收结论。暂停并等待用户确认或反馈。
5. 验收通过且用户确认发布后，调用 [publish-game](Skills/publish-game/SKILL.md) 完成发布。

### 重做游戏

1. 调用 [remake-game](Skills/remake-game/SKILL.md)，按用户提供的原作 `gameId`，将对应已发布游戏的归档工程复制到 `project/`。用户尚未提供 ID 时，先请用户补充。
2. 调用 [plan-game](Skills/plan-game/SKILL.md) 的修改流程，根据用户要求更新原有规划文件。交付修改后的规划后暂停，等待用户确认或反馈。
3. 用户确认继续后，调用 [implement-game](Skills/implement-game/SKILL.md)，按已确认的规划制作游戏。
4. 实现完成后，调用 [review-game](Skills/review-game/SKILL.md) 检查游戏功能并交付验收结论。暂停并等待用户确认或反馈。
5. 验收通过且用户确认发布后，调用 [publish-game](Skills/publish-game/SKILL.md) 完成发布。

### 用户反馈、复验与发布条件

- 规划交付后，用户提出修改时，按反馈更新规划，再交付并等待确认。收到明确同意后进入实现。
- 验收交付后，用户提出修改时，回到对应的策划或实现步骤。涉及规划变更时，先重新确认规划。修改完成后重新验收并交付最新结论，验收通过后再次等待发布确认。
- 验收结论为「阻断」或「待验证」时，说明具体问题或证据缺口。修复或补验后重新交付结论，待当前版本验收通过且用户确认发布后，再进入发布。
