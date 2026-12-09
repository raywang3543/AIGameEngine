# kinetic_engine_3d

通过 `package:kinetic_engine_3d/engine_3d.dart` 使用 `SceneHost` 和 Flutter Scene 的场景、模型、相机、材质、灯光 API。运行时依赖为 Flutter 和 `flutter_scene`。构造向量、矩阵等数值时，应用可直接声明和导入 `vector_math`。

`SceneHost` 管理 GPU 初始化、预热、加载和场景释放。修改 `sceneKey` 可替换场景或重试，自带的错误界面也提供重试按钮。通过 `onTick(elapsed, dt)` 在场景 tick 中更新节点，`dt` 的上限为 0.05 秒。切到后台或设置 `running: false` 会暂停渲染。

`prepareScene(scene)` 在 GPU 初始化之后、视图显示之前执行。`releaseScene(scene)` 在场景节点断开之后、`Scene.dispose()` 之前执行，包括准备失败和场景被替换的情况。应用可以用 `viewBuilder` 包装就绪的场景视图。

模板的 [输入适配](../../apps/game/lib/game_input.dart) 在同一场景 tick 中先采样手柄并发布输入帧，再调用应用的 tick 回调。模板的 [3D 资源适配](../../apps/game/lib/game_assets.dart) 可为每个场景加载并管理 GameAsset 中的模型、贴图和材质。异步加载后应在将节点附加到场景之前检查资源作用域是否已释放。

通过 MiniTest 的 3D 资源页验证实际渲染、场景替换和资源释放。
