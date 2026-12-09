# engine2d Flame 二维宿主插件

engine2d 将 Flame 游戏挂载到 Flutter Widget 树，并提供按名称切换 `World` 的场景路由。Dart 包名为 `kinetic_engine_2d`，宿主建立在 Flame 1.38.2 上。游戏代码负责场景规则、输入绑定和资源接入。[包内说明](../../Templates/project/packages/engine2d/README.md) · [依赖声明](../../Templates/project/packages/engine2d/pubspec.yaml)

## 详细功能

- **挂载 Flutter 视图。** `EngineHost` 在 Widget 的状态初始化时调用 `createGame`，再把同一实例交给 `GameWidget`。默认加载视图为深色背景，初始化失败时显示异常信息。需要重建游戏实例时，以新 Widget key 重建宿主状态。
- **按名称替换场景。** 应用可以提供从场景 ID 到 `World` 工厂的映射，`EngineGame.onLoad()` 安装 Flame 的 `RouterComponent`。有场景映射时必须提供可用的初始 ID。路由使用 `maintainState: false`。切换前触发 `onSceneChanging()`，应用可以借此清理即将退出的场景资源或引用。空映射时可在 `EngineGame` 子类中直接组织 Flame 场景。
- **联动焦点和前后台。** 指针按下或抬起时宿主请求游戏焦点。应用处于 `resumed` 且游戏拥有主焦点时，`onHostActiveChanged(true)` 通知游戏。应用可以覆盖回调以挂起输入或提交中立网络输入，默认回调为空。宿主卸载时移除焦点与生命周期监听，游戏的 `onDispose()` 调用 `dispose()` 和 Flame 父类钩子。[GameInput 的 Flame 接入设计](../game-input/development-plan.md#2dengine-和-flame) · [GameAsset 的 Flame 接入设计](../game-asset/development-plan.md#2dengine-和-flame) · [GameNet 的 Flame 接入设计](../game-net/development-plan.md#2dengine-和-flame)
- **图集默认使用双线性采样。** `EngineGame` 在绘制图集子区域和批量图集时，将绘制参数中的 `FilterQuality.none` 替换为 `atlasFilterQuality`，默认值为 `FilterQuality.low`。`Paint` 上的 `low`、`medium` 或 `high` 优先生效。需要沿用 Flame 的最近邻默认值时，从 `dart:ui` 导入 `FilterQuality`，并传入 `atlasFilterQuality: FilterQuality.none`。[图集采样源码](../../Templates/project/packages/engine2d/lib/src/atlas_sampling_canvas.dart)

## 公开 API

导入 `package:kinetic_engine_2d/engine_2d.dart`。

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `EngineHost` | `const EngineHost({Key? key, required EngineGame Function() createGame})`、`createGame` | Flutter 宿主 Widget。接收游戏实例工厂并管理输入焦点。 |
| `EngineGame` | `EngineGame({Map<String, World Function()> scenes = const {}, String? initialScene, Color background = const Color(0xFF101418), FilterQuality atlasFilterQuality = FilterQuality.low})` | 配置命名场景、启动场景、默认背景和图集采样。非法初始场景抛出 `ArgumentError`。 |
| `EngineGame` | `background`、`backgroundColor()` | 读取背景设置，供 Flame 绘制视图背景。 |
| `EngineGame` | `Future<void> onLoad()`、`void onDispose()` | Flame 的加载和清理钩子。子类覆写时调用父类实现以保留路由初始化及清理流程。 |
| `EngineGame` | `void switchScene(String id)` | 替换当前命名场景。未知 ID 抛出 `ArgumentError`，路由尚未加载时抛出 `StateError`。 |
| `EngineGame` | `void onSceneChanging()` | 受保护的子类钩子，在路由替换之前同步执行。 |
| `EngineGame` | `void onHostActiveChanged(bool active)` | 在宿主同步前台和焦点状态时通知游戏，可用于清空玩法输入。 |

公开入口还转导出 Flame 的下列类型。[公开入口源码](../../Templates/project/packages/engine2d/lib/engine_2d.dart)

| 用途 | API |
| --- | --- |
| 世界、组件和相机 | `World`、`Component`、`PositionComponent`、`CameraComponent`、`Vector2`。 |
| 精灵及逐帧动画 | `Sprite`、`SpriteAnimation`、`SpriteAnimationTicker`、`SpriteComponent`、`SpriteAnimationComponent`。 |
| 场景与键盘事件 | `RouterComponent`、`WorldRoute`、`KeyboardEvents`。 |
| 碰撞、命中框和射线检测 | `HasCollisionDetection` 及 Flame `collisions.dart` 的完整公开导出，例如 `CollisionCallbacks`、`CircleHitbox`、`RectangleHitbox`、`PolygonHitbox`、`HasQuadTreeCollisionDetection`、`RaycastResult`。 |

## 接入示例

```dart
import 'package:kinetic_engine_2d/engine_2d.dart';

EngineHost create2dHost() => EngineHost(
  createGame: () => EngineGame(
    scenes: {'menu': () => World(), 'level': () => World()},
    initialScene: 'menu',
  ),
);
```

场景工厂应返回新 `World`。在加载完成后的菜单事件或游戏逻辑中调用 `game.switchScene('level')`。[游戏源码](../../Templates/project/packages/engine2d/lib/src/engine_game.dart) · [宿主源码](../../Templates/project/packages/engine2d/lib/src/engine_host.dart)

## 目录结构图

```text
Templates/project/packages/engine2d/
├── README.md
├── analysis_options.yaml
├── lib/
│   ├── engine_2d.dart
│   └── src/
│       ├── atlas_sampling_canvas.dart
│       ├── engine_game.dart
│       └── engine_host.dart
└── pubspec.yaml
```
