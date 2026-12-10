# engine3d Flutter Scene 三维宿主插件

engine3d 将 Flutter Scene 的实时三维视图接入 Flutter 应用，管理场景从 GPU 初始化到卸载的生命周期。Dart 包名为 `kinetic_engine_3d`，使用 `flutter_scene` 0.24.3。游戏可通过宿主预加载模型和贴图，在逐帧回调中推进场景节点，并用 Flutter Widget 包装视图和叠加 HUD。[包内说明](../../Templates/project/packages/engine3d/README.md) · [宿主源码](../../Templates/project/packages/engine3d/lib/src/scene_host.dart)

## 详细功能

- **初始化与预热。** 先等待 `Scene.initializeStaticResources()`，再调用场景工厂和可选的 `prepareScene(scene)`。准备完成后挂载启用预热的 `SceneView`，加载中显示 `loadingBuilder`。初始化或准备失败时进入错误界面，默认界面带重试按钮。
- **替换及释放。** 改变 `sceneKey` 或使用默认重试按钮会创建新场景。异步初始化使用代次检查，避免旧场景覆盖当前画面。清理依次拆除根节点下的场景内容、调用场景创建时绑定的 `releaseScene`，最后调用 `Scene.dispose()`。替换已挂载场景时，旧资源在该帧视图更新后清理。应用异步加载资源时应在挂载节点前检查自己的资源作用域是否仍存活。
- **帧更新与暂停。** `SceneView` 的最大帧率设置为 60，`onTick` 收到 `Duration` 类型的累计时间及裁剪到 0–0.05 秒的 delta。宿主通过 `TickerMode` 在后台或 `running: false` 时暂停场景视图的 ticker。若玩法需要随暂停冻结计时，可在回调内累计有效 delta 作为自己的模拟时钟。
- **宿主接入。** 输入适配可在同一 tick 中先采样手柄、发布输入帧，再执行业务更新。资源适配可在 `prepareScene` 中创建场景的资源作用域，再在 `releaseScene` 中清理。[GameInput 的 3D 接入设计](../game-input/development-plan.md#3dengine-和-flutter-scene) · [GameAsset 的 3D 接入设计](../game-asset/development-plan.md#3dengine-和-flutter-scene) · [GameNet 的 3D 接入设计](../game-net/development-plan.md#3dengine-和-flutter-scene)

## 公开 API

导入 `package:kinetic_engine_3d/engine_3d.dart`。宿主入口为 `const SceneHost({...})`。下表各项均为命名构造参数和同名只读字段，另可传入 Flutter 的 `key`。

| 参数 | 类型 | 用途 |
| --- | --- | --- |
| `createScene` | `Scene Function()`，必填 | 每次初始化、场景替换或重试时创建一个独立的场景实例。 |
| `prepareScene` | `FutureOr<void> Function(Scene scene)?` | GPU 初始化后、视图显示前准备节点和依赖。 |
| `releaseScene` | `void Function(Scene scene)?` | 场景拆除节点后同步释放应用持有的资源。 |
| `sceneKey` | `Object?` | 值变化时触发场景替换，也可用于从自定义错误界面触发重试。 |
| `camera` | `Camera?` | 为视图指定观察相机。 |
| `onTick` | `SceneTickCallback?` | 接收 `(Duration elapsed, double deltaSeconds)` 并更新玩法与节点。 |
| `running` | `bool`，默认 `true` | 与应用前台状态共同控制场景视图的 ticker。 |
| `loadingBuilder` | `WidgetBuilder?` | 构建 GPU 初始化、场景准备、视图预热期间的占位内容。 |
| `errorBuilder` | `Widget Function(BuildContext, Object)?` | 构建错误画面。自定义后可用外部状态更新 `sceneKey` 重试。 |
| `viewBuilder` | `Widget Function(BuildContext context, Widget view)?` | 包装已就绪的视图，用于加入 HUD 或手势层。 |

公开入口完整转导出 `package:flutter_scene/scene.dart`。下表列出应用常用入口。物理和音频适配包可按需从对应依赖导入。[公开入口源码](../../Templates/project/packages/engine3d/lib/engine_3d.dart) · [依赖声明](../../Templates/project/packages/engine3d/pubspec.yaml)

| 用途 | 常用 API |
| --- | --- |
| 场景、视图和节点 | `Scene`、`SceneGraph`、`SceneView`、`SceneTickCallback`、`Node`。 |
| 模型、网格及纹理 | `loadScene()`、`releaseScene()`、`Node.fromGlbAsset()`、`Node.fromGlbBytes()`、`Mesh`、`MeshComponent`、`Texture2D`、`loadTexture()`。 |
| 相机和光照 | `Camera`、`PerspectiveCamera`、`OrthographicCamera`、`DirectionalLight`、`PointLight`、`SpotLight`。 |
| VegetationStudio 场景光照 | `VegetationSceneLighting.fromJson()`、`loadAsset()`、`applyTo()`、`backgroundColor`。 |
| 材质和动画 | `Material`、`PhysicallyBasedMaterial`、`UnlitMaterial`、`EnvironmentMap`、`Animation`、`AnimationClip`、`AnimationPlayer`。 |

### VegetationStudio 光照导入

`VegetationSceneLighting` 读取 VegetationStudio「场景组装 → 导出 GLB」附带的 `*.lighting.json`，支持版本 `1` 和 sRGB 输出。把它和对应的 GLB 一起登记为 Flutter assets。[光照导入源码](../../Templates/project/packages/engine3d/lib/src/vegetation_scene_lighting.dart)

| API | 用途 |
| --- | --- |
| `VegetationSceneLighting.fromJson(String source)` | 解析 JSON 文本。适用于调用方已经读取文件或从网络获得文本的情况。格式或字段无效时抛出 `FormatException`。 |
| `VegetationSceneLighting.loadAsset(String assetPath, {AssetBundle? bundle})` | 从 Flutter asset 读取并解析 JSON，返回 `Future<VegetationSceneLighting>`。默认使用 `rootBundle`。 |
| `lighting.applyTo(Scene scene)` | 在 GPU 初始化后应用主光、补光、半球环境光、曝光、色调映射和主光阴影。重复调用会替换上一次导入的灯光。 |
| `lighting.backgroundColor` | JSON 中可空的 sRGB 背景色。用 `ColoredBox` 放在透明场景视图后面，保留导出色值。 |

导入时会对齐 GLB 坐标系，将灯色转为线性 RGB，并根据天空色、地面色和半球光方向构建漫反射环境光。`applyTo()` 会替换场景环境光、清除天空盒，并关闭自动曝光。要匹配导出的光照，使用没有额外灯光的场景。

阴影滤波半径和深度偏移会换算为世界单位，阴影范围和软边由 Flutter Scene 的阴影系统计算。原文件的正交阴影视锥、滤波采样和部分阴影强度属于 Three.js 的渲染行为。植被材质和观察相机由 GLB 和应用的场景设置决定。

## 接入示例

```dart
import 'package:kinetic_engine_3d/engine_3d.dart';

SceneHost create3dHost({
  required String levelId,
  required Scene Function() createScene,
  required void Function(double dt) update,
}) =>
    SceneHost(
      sceneKey: levelId,
      createScene: createScene,
      onTick: (_, dt) => update(dt),
    );
```

在 `SceneHost.prepareScene` 中加载 GLB 并应用光照，通过 `viewBuilder` 设置背景色。

```dart
import 'package:flutter/widgets.dart';
import 'package:kinetic_engine_3d/engine_3d.dart';

Future<SceneHost> createVegetationHost(String assetStem) async {
  final lighting = await VegetationSceneLighting.loadAsset(
    '$assetStem.lighting.json',
  );
  return SceneHost(
    sceneKey: assetStem,
    createScene: Scene.new,
    prepareScene: (scene) async {
      final model = await Node.fromGlbAsset('$assetStem.glb');
      if (scene.isDisposed) return;
      lighting.applyTo(scene);
      scene.add(model);
    },
    viewBuilder: (_, view) {
      final color = lighting.backgroundColor;
      return color == null ? view : ColoredBox(color: color, child: view);
    },
  );
}
```

## 目录结构图

```text
Templates/project/packages/engine3d/
├── README.md
├── analysis_options.yaml
├── lib/
│   ├── engine_3d.dart
│   └── src/
│       ├── scene_host.dart
│       └── vegetation_scene_lighting.dart
└── pubspec.yaml
```
