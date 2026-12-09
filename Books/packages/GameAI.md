# GameAI 行为树插件

GameAI 为 NPC、敌人和其他自主角色运行行为树。它是纯 Dart 包，包名为 `game_ai`，依赖 `behavior_tree`。Flame 和 Flutter Scene 可以共用同一份树定义，各宿主在自己的更新回调内驱动树，角色移动、感知和战斗由游戏注册的节点实现。[公开入口源码](../../Templates/project/packages/GameAI/lib/game_ai.dart) · [Behavior3 接入说明](../game-ai/behavior3.md)

## 详细功能

- **导入编辑器导出的 JSON。** 支持 Behavior3 单树和项目导出。项目只有一棵树时默认使用该树，多树项目默认使用导出文件的 `selectedTree`，也可传入 `treeId`。解析从根节点遍历，检查缺失引用、循环、重复引用及已知节点类别的子节点数量。树级自定义模板覆盖项目级同名模板，节点自己的属性覆盖模板属性。
- **每个角色独立执行。** 同一份定义可反复实例化。每次都会新建节点，并默认分配新的黑板。节点工厂以导出的 `name` 注册，可读取只读属性、黑板和按导出顺序排列的子节点。同名工厂可以覆盖内置节点。无法匹配到工厂或内置节点时，实例化抛出 `FormatException`。
- **按游戏帧推进。** 调用 `tick()` 推进一次根节点。省略时钟时使用单调秒表。传入累计游戏时间可让定时节点随游戏暂停。反应式父节点跳过仍在运行的分支后，再次进入该分支时会重置其执行状态。显式调用 `reset()` 会重置节点和计数，保留黑板内容。[导入和实例化源码](../../Templates/project/packages/GameAI/lib/src/behavior3_tree.dart) · [执行源码](../../Templates/project/packages/GameAI/lib/src/game_behavior_tree.dart)

### Behavior3 内置节点

| 类别 | 导出名称 | 执行规则 |
| --- | --- | --- |
| 组合 | `Sequence`、`Priority` | 顺序执行或从高优先级分支开始选择。Priority 映射到 Dart 的 `Selector`。 |
| 记忆组合 | `MemSequence`、`MemPriority` | 下一帧从仍在运行的子节点继续。组合得出最终结果后，下次从头开始。 |
| 装饰 | `Inverter`、`Limiter` | 前者交换成功和失败。后者按最终完成次数累计，达到 `maxLoop` 后返回失败，默认上限为 1。 |
| 装饰 | `MaxTime` | 子节点运行时长超过 `maxTime` 毫秒时重置子节点并返回失败，默认时长为 0。 |
| 重复 | `Repeater`、`RepeatUntilFailure`、`RepeatUntilSuccess` | 每次 tick 最多推进一次尝试。按指定结果或 `maxLoop` 结束。默认 `-1` 表示不限次数。 |
| 叶节点 | `Succeeder`、`Failer`、`Runner`、`Wait`、`Error` | 前三项分别返回成功、失败或运行中。Wait 等待 `milliseconds` 毫秒，默认 0。Error 抛出含节点 ID 的 `StateError`。 |

[内置节点源码](../../Templates/project/packages/GameAI/lib/src/behavior3_nodes.dart)

## 公开 API

导入 `package:game_ai/game_ai.dart`。

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `Behavior3TreeDefinition` | `parse(String json, {String? treeId})` | 从 JSON 字符串创建不可变定义。 |
| `Behavior3TreeDefinition` | `load(String path, {required Future<String> Function(String path) readText, String? treeId})` | 用调用方提供的读取函数加载后解析，可接 Flutter 资产包或其他文本来源。 |
| `Behavior3TreeDefinition` | `instantiate({Map<String, Behavior3NodeFactory> customNodes = const {}, Blackboard? blackboard, Duration Function()? elapsed})` → `GameBehaviorTree` | 为单个角色创建执行实例。传入黑板时使用该实例。时钟应单调递增。 |
| `Behavior3NodeFactory` | `BaseNode Function(Behavior3NodeContext node)` | 每次调用应创建新的运行时节点。组合或装饰节点可接入 `node.children`。 |
| `Behavior3NodeContext` | `id`、`name`、`properties`、`children`、`blackboard` | 为工厂提供节点标识、合并后的属性、已创建的子节点与角色黑板。 |
| `GameBehaviorTree` | `GameBehaviorTree({required BaseNode root, Blackboard? blackboard})` | 包装手写 Dart 根节点，使子树可访问该树的黑板。 |
| `GameBehaviorTree` | `tick()`、`status`、`blackboard`、`reset()` | 推进并返回根节点状态、读取根状态或角色黑板、重置执行。主动重置前应等待未完成的 `AsyncTask`。 |

公开入口还转导出以下 `behavior_tree` 类型。

| 类型 | 用途 |
| --- | --- |
| `BaseNode`、`NodeInterface` | 实现自定义节点，可读取或更新 `status` 并实现 `tick()`、`reset()`。 |
| `NodeStatus` | `notStarted`、`running`、`success`、`failure`。 |
| `Blackboard`、`BlackboardProvider` | 树内共享状态与提供者契约。黑板支持 `get<T>()`、`set<T>()`、`has()`、`remove()`、`clear()`、`copy()` 以及键和数量查询。 |
| `Task`、`TaskCallback` | 执行同步动作并直接返回 `NodeStatus`。 |
| `Condition`、`ConditionCallback` | 以布尔结果映射为成功或失败。 |
| `AsyncTask`、`AsyncTaskCallback` | 执行返回 `Future<NodeStatus>` 的任务，等待期间报告 `running`。 |
| `Sequence`、`Selector`、`Inverter`、`Limiter` | 在 Dart 中声明顺序、选择、结果反转和 tick 次数限制。Dart 的 `Limiter` 按 tick 计数，导入的同名节点按完成次数计数。 |

## 接入示例

将 Behavior3 导出的 JSON 放在 [GameAI 包的 `assets/AI/` 目录](../../Templates/project/packages/GameAI/assets/AI/)。以 `patrol.json` 为例，在 Flutter 应用的 `pubspec.yaml` 中将 `packages/game_ai/assets/AI/patrol.json` 加入 `flutter.assets`，再通过 `rootBundle.loadString` 读取。

```dart
import 'package:flutter/services.dart';
import 'package:game_ai/game_ai.dart';

Future<Behavior3TreeDefinition> loadPatrolDefinition() =>
    Behavior3TreeDefinition.load(
      'packages/game_ai/assets/AI/patrol.json',
      readText: rootBundle.loadString,
    );

GameBehaviorTree makePatrolTree(
  Behavior3TreeDefinition definition,
  NodeStatus Function() updatePatrol,
  Duration Function() gameTime,
) =>
    definition.instantiate(
      customNodes: {'Patrol': (_) => Task(updatePatrol)},
      elapsed: gameTime,
    );
```

每个角色创建一棵树，然后在 Flame `update(dt)` 或 `SceneHost.onTick` 中调用 `tick()`。[巡检机器人示例](../game-ai/demo/patrol_robot.json) · [验证记录](../game-ai/demo/verification.md)

## 目录结构图

```text
Templates/project/packages/GameAI/
├── analysis_options.yaml
├── assets/
│   └── AI/
├── lib/
│   ├── game_ai.dart
│   └── src/
│       ├── behavior3_nodes.dart
│       ├── behavior3_tree.dart
│       └── game_behavior_tree.dart
└── pubspec.yaml
```
