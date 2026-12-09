# GameAsset

在游戏的 `packages/GameAsset/` 存放公共图片、音频、字体、2D 精灵、图集、帧动画、片元 Shader、3D 模型、贴图和材质。共享 Flutter 主题放在 `lib/src/styles/`，通过 `package:game_asset/game_asset.dart` 访问。

```dart
final assets = GameAssets();
final panel = AssetRef(AssetCategory.sharedImage, 'ui/panel.png');
final panelImage = assets.imageProvider(panel);
final theme = GameTheme.build();
```

`packagePath` 是包内路径，`bundleKey` 是 Flutter 的完整包资源键。根应用也可使用包资源键交给接受 Flutter 资源路径的库。`loadBytes(ref)` 返回 `ByteData`，`loadText(ref)` 读取 UTF-8。两者可注入 `AssetBundle`，读取失败抛出带资源键和原始异常的 `AssetLoadException`，可在资源恢复后重试。`imageProvider(ref)` 使用 Flutter 的图片变体选择。

将实际使用的文件逐个登记在这个包的 `pubspec.yaml`。一般素材用 `flutter.assets`，每个 Flutter 片元程序用 `flutter.shaders`，字体字族与字重用 `flutter.fonts`。用目录声明时，目录内应全为运行时所需文件。将已声明的字族名传给 `GameTheme.build(fontFamily: 'MyGameFont')`，应用的根主题可供菜单与 HUD 共用。字体缺字时走 Flutter 的回退流程。包资源与声明规则见 [Flutter 资源文档](https://docs.flutter.dev/ui/assets/assets-and-images)。

`GameImageCache.load(ref)` 合并同一资源键的并发读取和解码，失败后可重新加载。图片可借用到缓存清理为止。`ShaderLibrary.createAsset(ref, scope)` 使用包内片元程序创建独立 Shader 实例，由传入的 `ResourceScope` 释放。2D 应用可使用 [Flame 资源适配](../../apps/game/lib/game_assets.dart) 将缓存与场景资源接到宿主生命周期。

Flutter Scene 自行解码模型、材质与贴图，3D 宿主退出时断开渲染引用。Flutter 管理 Widget 图片与字体。应用音频层负责播放、停止和等待播放器释放。

`ResourceScope.own(value, release)` 按实例登记同步清理，`dispose()` 逆序执行并且幂等。即使回调失败，其余回调也会执行，首个异常连同堆栈重新抛出。
