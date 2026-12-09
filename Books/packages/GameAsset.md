# GameAsset 游戏资源插件

GameAsset 为 Flutter 游戏提供统一的资源路径、包资源读取、图片缓存、Shader 管理和共享界面主题。包名为 `game_asset`。Flame 和 Flutter Scene 可以共用素材目录和资源引用，由各引擎解释精灵、图集、模型、贴图和材质。[公开入口源码](../../Templates/project/packages/GameAsset/lib/game_asset.dart) · [开发计划](../game-asset/development-plan.md)

## 详细功能

### 素材组织与打包

素材放在生成工程的 `packages/GameAsset/assets/`。普通文件登记在本包 `pubspec.yaml` 的 `flutter.assets`，Flutter 片元 Shader 逐个登记在 `flutter.shaders`，字体字族与字重登记在 `flutter.fonts`。模板提供占位目录，实际打包范围取决于资源声明。[包内说明](../../Templates/project/packages/GameAsset/README.md)

| 资源范围 | 类别和目录 |
| --- | --- |
| 公共素材 | `sharedImage` → `shared/images`，`audio` → `shared/audio`，`font` → `shared/fonts`。 |
| 二维素材 | `sprite` → `2d/sprites`，`atlas` → `2d/atlases`，`animation2d` → `2d/animations`，`shader2d` → `2d/shaders`。 |
| 三维素材 | `model3d` → `3d/models`，`texture3d` → `3d/textures`，`material3d` → `3d/materials`。 |

`AssetRef` 接受类别下的相对路径，可以包含子目录。例如 `AssetRef(AssetCategory.model3d, 'levels/start.glb')` 对应包内路径 `assets/3d/models/levels/start.glb`，完整 Flutter 资源键为 `packages/game_asset/assets/3d/models/levels/start.glb`。空路径段、`.`、`..`、绝对路径、URI、反斜杠、控制字符和 `.gitkeep` 会触发 `ArgumentError`。[路径源码](../../Templates/project/packages/GameAsset/lib/src/asset_paths.dart)

### 加载、缓存与资源所有权

- **通用读取。** 从 `AssetBundle` 读取二进制或 UTF-8 文本，或创建支持 Flutter 分辨率变体的 `AssetImage`。普通读取错误包含资源键和原始异常，便于上层定位和重试。
- **解码图片。** 缓存按完整资源键合并并发请求，解码并缓存首帧 `ui.Image`。图片由缓存持有，使用方借用到清理为止。清理期间迟到的解码结果会释放，失败的加载可以重试。Flutter Widget 可使用 `imageProvider()`，由 Flutter 管理对应图片。
- **编译与实例化 Shader。** 程序按资源键共享，加载失败的缓存项被淘汰。每次创建获得独立的 Shader 实例，可设置各自的 uniforms，由指定的 `ResourceScope` 释放。
- **管理场景资源。** `ResourceScope` 按对象身份去重，逆序执行同步清理。游戏可在场景退出时先解除节点和组件对资源的引用，再清理作用域。Flutter Scene 的模型和贴图解码、GameAudio 的播放器及音源各由对应的调用方管理。[资源生命周期验收](../game-asset/acceptance.md)
- **统一界面样式。** `GameTheme` 提供以 `0xFF168374` 为种子色的深色主题和 8.0 的间距。传入已注册的字族名可绑定本包字体，缺字由 Flutter 回退。

## 公开 API

导入 `package:game_asset/game_asset.dart`。

| 类型 | 签名或成员 | 用途 |
| --- | --- | --- |
| `AssetCategory` | 各资源类别、`directory`、`isImage` | 查询相对目录和图片能力。公共图片、精灵、图集、3D 贴图的 `isImage` 为真。 |
| `AssetRef` | `AssetRef(category, relativePath)`、`category`、`relativePath`、`packageName`、`packagePath`、`bundleKey` | 校验路径并生成 Flutter 包资源键。 |
| `GameAssets` | `GameAssets({AssetBundle? bundle})` | 绑定指定资源包，默认使用 `rootBundle`。 |
| `GameAssets` | `Future<ByteData> loadBytes(AssetRef ref)`、`Future<String> loadText(AssetRef ref)` | 通过完整资源键读取字节或文本。文本读取关闭 bundle 字符串缓存。 |
| `GameAssets` | `AssetImage imageProvider(AssetRef ref)` | 创建图片提供者。资源类别须满足 `isImage`。 |
| `AssetLoadException` | `const AssetLoadException(String key, Object cause)`、`key`、`cause` | 提供加载失败的资源键及底层原因。 |
| `GameImageCache` | `GameImageCache({AssetBundle? bundle})`、`Future<ui.Image> load(AssetRef ref)`、`length` | 以可选 bundle 解码和缓存图片，`length` 为当前已解码项数。 |
| `GameImageCache` | `clear()`、`dispose()` | 释放已解码图片并使在途结果作废。`clear()` 后可重新加载，`dispose()` 后加载会返回错误。 |
| `ProgramLoader` | `Future<ui.FragmentProgram> Function(String asset)` | 为 `ShaderLibrary` 注入片元程序加载器，默认使用 `ui.FragmentProgram.fromAsset`。 |
| `ShaderLibrary` | `ShaderLibrary({ProgramLoader? loader})`、`cachedProgramCount`、`clear()` | 管理程序缓存。计数包含正在加载的条目，清空会使等待创建中的请求失效，已交给作用域的 Shader 由该作用域清理。 |
| `ShaderLibrary` | `load(String asset)`、`loadAsset(AssetRef ref)` | 异步取得共享的 `ui.FragmentProgram`。前者接受完整资源键，后者要求 `shader2d` 引用。 |
| `ShaderLibrary` | `create(String asset, ResourceScope owner)`、`createAsset(AssetRef ref, ResourceScope owner)` | 异步创建独立的 `ui.FragmentShader`。加载完成时检查缓存条目和所有者仍然有效。 |
| `ResourceScope` | `ResourceScope()`、`T own<T extends Object>(T value, void Function(T) release)`、`isDisposed` | 登记并返回对象。同一实例保留首次登记。已销毁时传入的对象会立即清理，随后抛出 `StateError`。 |
| `ResourceScope` | `dispose()` | 幂等地逆序释放。遇到异常继续清理，最后重新抛出首个异常及其堆栈。 |
| `GameTheme` | `static ThemeData build({String? fontFamily})`、`spacing` | 创建 Flutter 主题。提供字体时会设置 GameAsset 的包字族。 |

## 接入示例

```dart
import 'package:flutter/material.dart';
import 'package:game_asset/game_asset.dart';

Widget buildPanel(GameAssets assets) {
  final panel = AssetRef(AssetCategory.sharedImage, 'ui/panel.png');
  return Image(image: assets.imageProvider(panel));
}

final gameTheme = GameTheme.build();
```

上述图片应先加入 GameAsset 的 `flutter.assets`。可将 `gameTheme` 传给应用的 `MaterialApp.theme`。

## 目录结构图

```text
Templates/project/packages/GameAsset/
├── README.md
├── analysis_options.yaml
├── assets/
│   ├── 2d/
│   │   ├── animations/
│   │   │   └── .gitkeep
│   │   ├── atlases/
│   │   │   └── .gitkeep
│   │   ├── shaders/
│   │   │   └── .gitkeep
│   │   └── sprites/
│   │       └── .gitkeep
│   ├── 3d/
│   │   ├── materials/
│   │   │   └── .gitkeep
│   │   ├── models/
│   │   │   └── .gitkeep
│   │   └── textures/
│   │       └── .gitkeep
│   └── shared/
│       ├── audio/
│       │   └── .gitkeep
│       ├── fonts/
│       │   └── .gitkeep
│       └── images/
│           └── .gitkeep
├── lib/
│   ├── game_asset.dart
│   └── src/
│       ├── asset_paths.dart
│       ├── game_assets.dart
│       ├── game_image_cache.dart
│       ├── resource_scope.dart
│       ├── shader_library.dart
│       └── styles/
│           ├── .gitkeep
│           └── game_theme.dart
└── pubspec.yaml
```
